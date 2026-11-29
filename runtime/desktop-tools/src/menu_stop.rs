//! Explicit menu-only close-and-stop orchestration. No wait under the desktop lock.
use crate::{
    Result,
    core::{CliCore, SessionId},
    desktop::{Action, Desktop},
    native::{Hyprctl, Native},
    storage::LockedStore,
    workspace::Controller,
};
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use std::{
    path::Path,
    process::Command,
    time::{Duration, Instant},
};

#[derive(Debug, PartialEq, Eq, PartialOrd, Ord, Serialize, Deserialize)]
struct Window {
    address: String,
    pid: i64,
    workspace: i64,
    name: String,
}
fn windows(rows: Vec<Value>) -> Result<Vec<Window>> {
    if rows.len() > 64 {
        return Err("Too many windows for a single close request".into());
    }
    let mut result = Vec::new();
    for row in rows {
        let address = row["address"]
            .as_str()
            .filter(|a| {
                a.strip_prefix("0x").is_some_and(|s| {
                    !s.is_empty() && s.len() <= 16 && s.bytes().all(|b| b.is_ascii_hexdigit())
                })
            })
            .ok_or("Invalid window address")?;
        let pid = row["pid"]
            .as_i64()
            .filter(|p| *p > 0)
            .ok_or("Invalid window process identity")?;
        let workspace = row["workspace"]["id"]
            .as_i64()
            .ok_or("Invalid window workspace")?;
        let name = row["workspace"]["name"]
            .as_str()
            .filter(|s| s.len() <= 128)
            .ok_or("Invalid workspace name")?;
        result.push(Window {
            address: address.into(),
            pid,
            workspace,
            name: name.into(),
        });
    }
    result.sort();
    if result.windows(2).any(|p| p[0].address == p[1].address) {
        return Err("Duplicate window identity".into());
    }
    Ok(result)
}
fn close_code(windows: &[Window]) -> String {
    let mut pre =
        String::from("if #hl.get_monitors() ~= 1 then error('Monitor context changed') end; ");
    let mut send = String::new();
    for w in windows {
        // Fixed-width decimal escapes preserve literal UTF-8 in Lua.
        let name: String = w.name.bytes().map(|b| format!("\\{b:03}")).collect();
        let selector = format!("\"address:{}\"", w.address);
        let guard = format!(
            "do local w=hl.get_window({selector}); if not w or not w.mapped or w.pid ~= {} or not w.workspace or w.workspace.id ~= {} or w.workspace.name ~= \"{name}\" then error('Window changed; no retry') end; ",
            w.pid, w.workspace
        );
        pre.push_str(&format!("{guard}end; "));
        send.push_str(&format!(
            "{guard}hl.dispatch(hl.dsp.window.close({{window={selector}}})); end; "
        ));
    }
    pre + &send
}
pub fn run(runtime: &Path, binary: &Path, args: &[String]) -> Result<Value> {
    let (id, token) = match args {
        [id] => (id, None),
        [id, token] if token.len() <= 65536 => (id, Some(token)),
        _ => return Err("Invalid menu-stop request".into()),
    };
    let id = SessionId::try_from(id.clone())?;
    let open = || -> Result<_> {
        Ok(Desktop {
            workspace: Controller {
                native: Hyprctl,
                store: LockedStore::open(runtime)?,
            },
            core: CliCore {
                binary: binary.to_owned(),
            },
        })
    };
    let captured = {
        let mut d = open()?;
        let current = windows(d.menu_stop_clients(&id)?)?;
        let encoded = serde_json::to_string(&current).map_err(|e| e.to_string())?;
        match token {
            None if current.is_empty() => return d.invoke(Action::Stop(id)),
            None => return Ok(json!({"confirmation":encoded,"count":current.len(),"id":id.0})),
            Some(t) if *t != encoded || current.is_empty() => {
                return Err("Windows changed; choose Stop again to review the session".into());
            }
            _ => {}
        }
        d.workspace.native.ctl(&["eval", &close_code(&current)])?;
        current
    };
    let deadline = Instant::now() + Duration::from_secs(10);
    loop {
        let remaining = deadline.saturating_duration_since(Instant::now());
        if remaining.is_zero() {
            return Err(
                "Session left open: finish saving or closing its remaining windows, then try again"
                    .into(),
            );
        }
        let out = crate::process::run(
            Command::new("hyprctl").args(["clients", "-j"]),
            None,
            true,
            Some(remaining),
        )?;
        if !out.status.success() {
            return Err("Window closure could not be confirmed; session left open".into());
        }
        let rows: Vec<Value> = serde_json::from_slice(&out.stdout)
            .map_err(|_| "Invalid client snapshot; session left open")?;
        if !rows.iter().any(|row| {
            captured
                .iter()
                .any(|w| row["address"].as_str() == Some(&w.address))
        }) {
            break;
        }
        std::thread::sleep(remaining.min(Duration::from_millis(100)));
    }
    // Reacquire and use the unchanged protected stop (including last-session,
    // fresh ownership/client checks and confirmed survivor selection).
    open()?.invoke(Action::Stop(id))
}

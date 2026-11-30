//! Ordered per-owner workspace policy. No core lifecycle request is made here.
use crate::{
    Result,
    native::{self, Native},
    state::{self, MAX_ID, State},
    storage::Store,
};
use serde_json::{Value, json};
use std::collections::BTreeSet;

#[derive(Clone, Debug, PartialEq)]
pub enum Action {
    Cycle,
    CreateEmpty,
    CreateEmptyAndLaunch,
    IsolateOrPrevious,
    MoveNext,
    Cleanup,
    Snapshot,
    BarSnapshot,
    BarFocus(i64, i64),
    BarScratchpad(i64, usize),
    Migrate,
    Closed(i64),
    FocusWorkspace(i64),
}
impl Action {
    pub fn parse(args: &[String]) -> Result<Self> {
        match args {
            [name, source, target] if name == "bar-focus" || name == "bar-scratchpad" => {
                let source = source.parse::<i64>().ok().filter(|id| (1..=MAX_ID).contains(id)).ok_or("invalid source workspace")?;
                let target = target.parse::<i64>().ok().filter(|id| (1..=MAX_ID).contains(id)).ok_or("invalid bar target")?;
                if name == "bar-focus" { return Ok(Self::BarFocus(source, target)); }
                if !(1..=5).contains(&target) { return Err("invalid scratchpad slot".into()); }
                Ok(Self::BarScratchpad(source, target as usize))
            },
            [name] if name == "bar-snapshot" => Ok(Self::BarSnapshot),
            [name]=>match name.as_str() {"cycle"=>Ok(Self::Cycle),"create-empty"=>Ok(Self::CreateEmpty),"create-empty-and-launch"=>Ok(Self::CreateEmptyAndLaunch),"isolate-or-previous"=>Ok(Self::IsolateOrPrevious),"move-next"=>Ok(Self::MoveNext),"cleanup"=>Ok(Self::Cleanup),"snapshot"=>Ok(Self::Snapshot),"migrate"=>Ok(Self::Migrate),_=>Err("unknown workspace command".into())},
            [name,id] if !id.is_empty() && id.bytes().all(|c|c.is_ascii_digit()) => {
                let id=id.parse::<i64>().map_err(|_|"workspace argument out of range")?;
                match name.as_str(){"closed"=>Ok(Self::Closed(id)),"focus-workspace"=>Ok(Self::FocusWorkspace(id)),_=>Err("unknown workspace command".into())}
            },
            _=>Err("usage: workspace-controller cycle|create-empty|create-empty-and-launch|isolate-or-previous|move-next|cleanup|snapshot|migrate|closed ID|focus-workspace ID".into())
        }
    }
}
fn array(value: Value) -> Result<Vec<Value>> {
    value
        .as_array()
        .cloned()
        .ok_or("invalid native array".into())
}
fn id(value: &Value) -> Result<i64> {
    value
        .get("id")
        .and_then(Value::as_i64)
        .ok_or("missing native workspace ID".into())
}
fn client_ws(value: &Value) -> i64 {
    value
        .get("workspace")
        .and_then(|v| v.get("id"))
        .and_then(Value::as_i64)
        .unwrap_or(0)
}

pub struct Controller<N: Native, S: Store> {
    pub native: N,
    pub store: S,
}
impl<N: Native, S: Store> Controller<N, S> {
    pub fn active(&mut self) -> Result<i64> {
        id(&self.native.query("activeworkspace")?)
    }
    pub(crate) fn existing(&mut self) -> Result<BTreeSet<i64>> {
        let ids: BTreeSet<i64> = array(self.native.query("workspaces")?)?
            .iter()
            // Hyprland 0.57 omits numeric IDs on special workspaces.
            .filter(|ws| ws["type"].as_str() != Some("special"))
            .map(id)
            .filter(|v| !matches!(v,Ok(n) if *n<=0))
            .collect::<Result<_>>()?;
        if ids.iter().any(|id| *id > MAX_ID) {
            return Err("native workspace ID limit exceeded".into());
        }
        Ok(ids)
    }
    fn occupied(&mut self) -> Result<BTreeSet<i64>> {
        Ok(array(self.native.query("clients")?)?
            .iter()
            .map(client_ws)
            .filter(|ws| *ws > 0)
            .collect())
    }
    fn visible(&mut self) -> Result<BTreeSet<i64>> {
        let mut visible: BTreeSet<_> = array(self.native.query("monitors")?)?
            .iter()
            .filter_map(|v| {
                v.get("activeWorkspace")
                    .and_then(|v| v.get("id"))
                    .and_then(Value::as_i64)
            })
            .collect();
        visible.insert(self.active()?);
        visible.remove(&0);
        Ok(visible)
    }
    pub fn read_state(&mut self) -> Result<State> {
        let existing = self.existing()?;
        let mut state = state::project(self.store.read()?, &existing)?;
        for ws in existing
            .iter()
            .filter(|ws| !state.order.contains(ws))
            .copied()
            .collect::<Vec<_>>()
        {
            state.order.push(ws);
            state.owners.insert(ws.to_string(), "neutral".into());
        }
        state.next_id = state.next_id.max(existing.last().copied().unwrap_or(0) + 1);
        state.validate()?;
        Ok(state)
    }
    pub fn load(&mut self) -> Result<State> {
        let state = self.read_state()?;
        self.store.save(&state)?;
        Ok(state)
    }
    pub fn cleanup(&mut self, state: &mut State) -> Result<()> {
        let mut keep = self.occupied()?;
        keep.extend(self.visible()?);
        state.order.retain(|ws| keep.contains(ws));
        state
            .owners
            .retain(|ws, _| state.order.iter().any(|id| id.to_string() == *ws));
        state
            .preferred
            .retain(|_, ws| keep.contains(ws) && state.owners.contains_key(&ws.to_string()));
        self.store.save(state)
    }
    pub fn fresh_workspace(
        &mut self,
        state: &mut State,
        owner: &str,
        after: Option<i64>,
    ) -> Result<i64> {
        let existing = self.existing()?;
        let maximum = existing
            .iter()
            .chain(state.order.iter())
            .copied()
            .max()
            .unwrap_or(0);
        let ws = state.next_id.max(maximum + 1);
        if ws > MAX_ID {
            return Err("workspace ID limit exceeded".into());
        }
        let index = after
            .and_then(|a| state.order.iter().position(|ws| *ws == a))
            .map(|i| i + 1)
            .unwrap_or(state.order.len());
        state.next_id = ws + 1;
        state.order.insert(index, ws);
        state.owners.insert(ws.to_string(), owner.into());
        Ok(ws)
    }
    fn discard_reservation(&mut self, state: &mut State, ws: i64) -> Result<()> {
        state.order.retain(|id| *id != ws);
        state.owners.remove(&ws.to_string());
        state.preferred.retain(|_, id| *id != ws);
        self.store.save(state)
    }
    pub fn select(
        &mut self,
        state: &mut State,
        ws: i64,
        fresh: bool,
        cleanup_after: bool,
    ) -> Result<()> {
        self.select_mode(state, ws, fresh, cleanup_after, false)
    }
    pub fn select_session(
        &mut self,
        state: &mut State,
        ws: i64,
        fresh: bool,
        cleanup_after: bool,
    ) -> Result<()> {
        self.select_mode(state, ws, fresh, cleanup_after, true)
    }
    fn select_mode(
        &mut self,
        state: &mut State,
        ws: i64,
        fresh: bool,
        cleanup_after: bool,
        session: bool,
    ) -> Result<()> {
        state.preferred.insert(state.owner(ws).into(), ws);
        self.store.save(state)?;
        let expression = if session {
            native::session_focus(ws, fresh)
        } else {
            native::focus(ws, fresh)
        };
        if let Err(e) = self.native.ctl(&[
            if fresh || session { "eval" } else { "dispatch" },
            &expression,
        ]) {
            if fresh {
                self.discard_reservation(state, ws)
                    .map_err(|cleanup| format!("{e}; reservation save failed: {cleanup}"))?;
            }
            return Err(e);
        }
        if cleanup_after {
            self.cleanup(state)?;
        }
        Ok(())
    }
    pub fn cycle(&mut self, state: &mut State) -> Result<()> {
        let current = self.active()?;
        if current <= 0 {
            return Ok(());
        }
        self.cleanup(state)?;
        let targets: Vec<_> = state
            .order
            .iter()
            .copied()
            .filter(|ws| state.owner(*ws) == state.owner(current))
            .collect();
        if let Some(index) = targets.iter().position(|ws| *ws == current) {
            self.select(state, targets[(index + 1) % targets.len()], false, true)?;
        }
        Ok(())
    }
    /// Always allocate, including from an empty source; unlike legacy Tab navigation.
    pub fn create_for_launch(
        &mut self,
        state: &mut State,
        source: i64,
        owner: &str,
    ) -> Result<i64> {
        if self.active()? != source || state.owner(source) != owner {
            return Err("source workspace/context changed before creation".into());
        }
        let monitors = array(self.native.query("monitors")?)?;
        if monitors.len() != 1 || monitors[0]["specialWorkspace"]["name"].as_str() != Some("") {
            return Err("new-workspace launch requires one ordinary monitor".into());
        }
        self.cleanup(state)?;
        let ws = self.fresh_workspace(state, owner, Some(source))?;
        state.preferred.insert(owner.into(), ws);
        self.store.save(state)?;
        let expression = format!(
            "local source=hl.get_active_workspace(); local special=hl.get_active_special_workspace(); if not source or source.id ~= {source} or (special and special.id ~= 0) or #hl.get_monitors() ~= 1 then error(\"source workspace changed before creation\") end; {}",
            native::focus(ws, true)
        );
        if let Err(error) = self.native.ctl(&["eval", &expression]) {
            self.discard_reservation(state, ws)
                .map_err(|e| format!("{error}; reservation save failed: {e}"))?;
            return Err(error);
        }
        self.cleanup(state)?;
        self.native.ctl(&["eval", &native::confirm_empty(ws)])?;
        Ok(ws)
    }
    pub fn create_empty(&mut self, state: &mut State) -> Result<()> {
        self.create_empty_result(state, false).map(|_| ())
    }
    fn create_empty_result(&mut self, state: &mut State, confirm: bool) -> Result<Option<Value>> {
        let current = self.active()?;
        if current <= 0 {
            return Ok(None);
        }
        self.cleanup(state)?;
        if !self.occupied()?.contains(&current) {
            let index = state
                .order
                .iter()
                .position(|ws| *ws == current)
                .ok_or("current workspace is not registered")?;
            if let Some(previous) = state.order[..index]
                .iter()
                .rev()
                .find(|ws| state.owner(**ws) == state.owner(current))
                .copied()
            {
                self.select(state, previous, false, true)?;
            }
            return Ok(None);
        }
        let owner = state.owner(current).to_owned();
        let ws = self.fresh_workspace(state, &owner, Some(current))?;
        self.select(state, ws, true, true)?;
        if confirm {
            self.native.ctl(&["eval", &native::confirm_empty(ws)])?;
        }
        Ok(Some(json!({"workspace_id":ws,"owner":owner})))
    }
    fn movement_source(&mut self, state: &mut State) -> Result<Option<(i64, String)>> {
        let client = self.native.query("activewindow")?;
        let ws = client_ws(&client);
        let address = client.get("address").and_then(Value::as_str).unwrap_or("");
        if ws <= 0 || address.is_empty() {
            return Ok(None);
        }
        self.cleanup(state)?;
        Ok(Some((ws, address.into())))
    }
    fn transfer(
        &mut self,
        state: &mut State,
        source: i64,
        address: &str,
        target: i64,
        fresh: bool,
    ) -> Result<()> {
        if source == target || state.owner(source) != state.owner(target) {
            return Err("unsafe workspace transfer".into());
        }
        self.transfer_guarded(state, source, address, target, fresh, None)
    }
    fn transfer_guarded(
        &mut self,
        state: &mut State,
        source: i64,
        address: &str,
        target: i64,
        fresh: bool,
        shared: Option<bool>,
    ) -> Result<()> {
        if source == target || state.owner(source) != state.owner(target) {
            return Err("unsafe workspace transfer".into());
        }
        state.preferred.insert(state.owner(target).into(), target);
        self.store.save(state)?;
        let result = native::move_window(target, address, fresh).and_then(|expression| {
            if let Some(shared) = shared {
                let body = if fresh { expression } else { format!("if not hl.get_workspace({target}) then error(\"missing target\") end; hl.dispatch({expression})") };
                let comparison = if shared { "<= 1" } else { "~= 1" };
                let code = format!("local source=hl.get_workspace({source}); local active=hl.get_active_workspace(); local window=hl.get_window(\"address:{address}\"); if not source or not active or active.id ~= {source} or not window or not window.workspace or window.workspace.id ~= {source} or #hl.get_workspace_windows({source}) {comparison} then error(\"movement source/count changed\") end; {body}");
                self.native.ctl(&["eval", &code])
            } else {
                self.native.ctl(&[if fresh { "eval" } else { "dispatch" }, &expression])
            }
        });
        if let Err(e) = result {
            if fresh {
                self.discard_reservation(state, target)
                    .map_err(|cleanup| format!("{e}; reservation save failed: {cleanup}"))?;
            }
            return Err(e);
        }
        self.cleanup(state)
    }
    pub fn isolate_or_previous(&mut self, state: &mut State) -> Result<()> {
        let Some((ws, address)) = self.movement_source(state)? else {
            return Ok(());
        };
        let count = array(self.native.query("clients")?)?
            .iter()
            .filter(|v| client_ws(v) == ws)
            .count();
        if count > 1 {
            let owner = state.owner(ws).to_owned();
            let target = self.fresh_workspace(state, &owner, Some(ws))?;
            return self.transfer(state, ws, &address, target, true);
        }
        let occupied = self.occupied()?;
        let index = state
            .order
            .iter()
            .position(|id| *id == ws)
            .ok_or("source workspace is not registered")?;
        if let Some(target) = state.order[..index]
            .iter()
            .rev()
            .find(|target| occupied.contains(target) && state.owner(**target) == state.owner(ws))
            .copied()
        {
            self.transfer(state, ws, &address, target, false)?;
        }
        Ok(())
    }
    pub fn move_next(&mut self, state: &mut State) -> Result<()> {
        let monitors = array(self.native.query("monitors")?)?;
        let monitor = monitors
            .iter()
            .find(|m| m["focused"].as_bool() == Some(true))
            .or_else(|| {
                if monitors.len() == 1 {
                    monitors.first()
                } else {
                    None
                }
            })
            .ok_or("cannot determine focused monitor")?;
        let special = monitor["specialWorkspace"]["name"].as_str().unwrap_or("");
        if !special.is_empty() {
            if monitors.len() != 1 {
                return Err("scratchpad transfer requires one monitor".into());
            }
            let target = id(&monitor["activeWorkspace"])?;
            let client = self.native.query("activewindow")?;
            if client["workspace"]["name"].as_str() != Some(special) {
                return Ok(());
            }
            let Some(address) = client["address"].as_str().filter(|a| !a.is_empty()) else {
                return Ok(());
            };
            let code = native::scratchpad_to_current(target, special, address)?;
            self.native.ctl(&["eval", &code])?;
            return Ok(());
        }
        let Some((ws, address)) = self.movement_source(state)? else {
            return Ok(());
        };
        let targets: Vec<_> = state
            .order
            .iter()
            .copied()
            .filter(|id| state.owner(*id) == state.owner(ws))
            .collect();
        let index = targets
            .iter()
            .position(|id| *id == ws)
            .ok_or("source workspace is not registered")?;
        if let Some(target) = targets.get(index + 1) {
            self.transfer(state, ws, &address, *target, false)?;
        } else {
            let count = array(self.native.query("clients")?)?
                .iter()
                .filter(|client| client_ws(client) == ws)
                .count();
            if count > 1 {
                let owner = state.owner(ws).to_owned();
                let target = self.fresh_workspace(state, &owner, Some(ws))?;
                self.transfer_guarded(state, ws, &address, target, true, Some(true))?;
            } else if count == 1 && targets.len() > 1 {
                self.transfer_guarded(state, ws, &address, targets[0], false, Some(false))?;
            }
        }
        Ok(())
    }
    pub fn closed(&mut self, state: &mut State, ws: i64) -> Result<()> {
        self.closed_event(state, ws, None)
    }
    pub fn closed_event(&mut self, state: &mut State, ws: i64, epoch: Option<u64>) -> Result<()> {
        if ws <= 0 || !state.owners.contains_key(&ws.to_string()) {
            return Ok(());
        }
        let occupied = self.occupied()?;
        if occupied.contains(&ws) {
            return Ok(());
        }
        let candidates: Vec<_> = state
            .order
            .iter()
            .copied()
            .filter(|id| occupied.contains(id) && state.owner(*id) == state.owner(ws))
            .collect();
        if self.active()? == ws && !candidates.is_empty() {
            let index = state
                .order
                .iter()
                .position(|id| *id == ws)
                .ok_or("closed workspace missing")?;
            let previous = state.order[..index]
                .iter()
                .rev()
                .find(|id| candidates.contains(id))
                .copied();
            let target = previous.unwrap_or(candidates[0]);
            if let Some(epoch) = epoch {
                self.native.ctl(&["eval", &format!(
                    "if _G.__workflow_navigation_epoch ~= {epoch} then error(\"stale close event\") end; local w=hl.get_active_workspace(); local sp=hl.get_active_special_workspace(); if not w or w.id ~= {ws} or (sp and sp.id ~= 0) or #hl.get_monitors() ~= 1 or #hl.get_workspace_windows({ws}) ~= 0 or not hl.get_workspace({target}) or #hl.get_workspace_windows({target}) == 0 then error(\"close context changed\") end; hl.dispatch(hl.dsp.focus({{ workspace = {target} }}))"
                )])?;
                state.preferred.insert(state.owner(target).into(), target);
                self.cleanup(state)
            } else {
                self.select(state, target, false, true)
            }
        } else {
            self.cleanup(state)
        }
    }
    pub fn snapshot(&mut self) -> Result<Value> {
        let state = self.read_state()?;
        let current = self.active()?;
        let mut keep = self.occupied()?;
        keep.extend(self.visible()?);
        let rows: Vec<_> = state
            .order
            .iter()
            .filter(|id| keep.contains(id) && state.owner(**id) == state.owner(current))
            .enumerate()
            .map(|(i, id)| json!({"id":id,"name":(i+1).to_string()}))
            .collect();
        Ok(json!({"active_workspace_id":current,"workspaces":rows}))
    }
    fn numbered_scratchpad(owner: &str, slot: usize) -> Result<String> {
        let suffix = ["ai", "notes", "tasks", "4", "5"]
            .get(slot.wrapping_sub(1))
            .ok_or("invalid scratchpad slot")?;
        if owner == "neutral" {
            Ok(format!("special:session-{suffix}"))
        } else if owner.len() == 36
            && owner.bytes().enumerate().all(|(i, b)| {
                if [8, 13, 18, 23].contains(&i) {
                    b == b'-'
                } else {
                    b.is_ascii_digit() || (b'a'..=b'f').contains(&b)
                }
            })
        {
            Ok(format!("special:sm-{owner}-{suffix}"))
        } else {
            Err("invalid scratchpad owner".into())
        }
    }

    fn bar_snapshot(&mut self) -> Result<Value> {
        let state = self.read_state()?;
        let monitors = array(self.native.query("monitors")?)?;
        let monitor = monitors
            .iter()
            .find(|m| m["focused"].as_bool() == Some(true))
            .or_else(|| {
                if monitors.len() == 1 {
                    monitors.first()
                } else {
                    None
                }
            })
            .ok_or("missing focused monitor")?;
        let current = id(&monitor["activeWorkspace"])?;
        let special = monitor["specialWorkspace"]["name"].as_str().unwrap_or("");
        let clients = array(self.native.query("clients")?)?;
        let owner = state.owner(current);
        let workspaces: Vec<_> = state
            .order
            .iter()
            .filter(|ws| {
                state.owner(**ws) == owner
                    && (monitors
                        .iter()
                        .any(|m| m["activeWorkspace"]["id"].as_i64() == Some(**ws))
                        || clients.iter().any(|c| client_ws(c) == **ws))
            })
            .map(|ws| json!({"id":ws}))
            .collect();
        let mut scratchpads = Vec::new();
        for slot in 1..=5 {
            let name = Self::numbered_scratchpad(owner, slot)?;
            if clients
                .iter()
                .any(|c| c["workspace"]["name"].as_str() == Some(&name))
            {
                scratchpads.push(json!({"slot":slot,"active":special==name}));
            }
        }
        Ok(
            json!({"active_workspace_id":current,"special_visible":!special.is_empty(),"workspaces":workspaces,"scratchpads":scratchpads}),
        )
    }

    fn bar_select(&mut self, source: i64, target: i64, scratchpad: bool) -> Result<()> {
        let mut state = self.read_state()?;
        let owner = state.owner(source);
        let guard = format!(
            "local active=hl.get_active_workspace(); if #hl.get_monitors() ~= 1 or not active or active.id ~= {source} then error('workspace context changed') end; "
        );
        let command = if scratchpad {
            let name = Self::numbered_scratchpad(owner, target as usize)?;
            let suffix = &name[8..];
            format!(
                "{guard} local ws=hl.get_workspace(\"{name}\"); if not ws or #hl.get_workspace_windows(ws.id)==0 then return end; hl.dispatch(hl.dsp.workspace.toggle_special(\"{suffix}\"))"
            )
        } else {
            if !state.order.contains(&target) || state.owner(target) != owner {
                return Ok(());
            }
            format!(
                "{guard} if not hl.get_workspace({target}) then return end; local sp=hl.get_active_special_workspace(); if sp and sp.name:match('^special:[%w_:%-]+$') then hl.dispatch(hl.dsp.workspace.toggle_special(sp.name:sub(9))) elseif sp and sp.id~=0 then error('invalid scratchpad') end; if {target}~={source} then hl.dispatch(hl.dsp.focus({{workspace={target}}})) end"
            )
        };
        self.native.ctl(&["eval", &command])?;
        if !scratchpad && self.active()? == target {
            state
                .preferred
                .insert(state.owner(target).to_owned(), target);
            self.cleanup(&mut state)?;
        }
        Ok(())
    }
    pub fn dismiss_scratchpad(&mut self) -> Result<bool> {
        let monitors = array(self.native.query("monitors")?)?;
        let monitor = monitors
            .iter()
            .find(|m| m.get("focused").and_then(Value::as_bool) == Some(true))
            .or_else(|| {
                if monitors.len() == 1 {
                    monitors.first()
                } else {
                    None
                }
            })
            .ok_or("cannot determine focused monitor; refusing navigation")?;
        let name = monitor
            .get("specialWorkspace")
            .and_then(|v| v.get("name"))
            .and_then(Value::as_str)
            .unwrap_or("");
        if name.is_empty() {
            return Ok(false);
        }
        let suffix = name
            .strip_prefix("special:")
            .filter(|s| {
                !s.is_empty()
                    && s.len() <= 100
                    && s.bytes()
                        .all(|c| c.is_ascii_alphanumeric() || c == b'_' || c == b'-')
            })
            .ok_or("unsafe special workspace name; refusing navigation")?;
        self.native.ctl(&[
            "dispatch",
            &format!("hl.dsp.workspace.toggle_special(\"{suffix}\")"),
        ])?;
        Ok(true)
    }
    /// Caller owns the workspace lock. No nested process acquires that lock.
    pub fn run(&mut self, action: Action) -> Result<Option<Value>> {
        if matches!(
            action,
            Action::Cycle
                | Action::CreateEmpty
                | Action::CreateEmptyAndLaunch
                | Action::FocusWorkspace(_)
        ) && self.dismiss_scratchpad()?
        {
            return Ok(None);
        }
        if action == Action::Snapshot {
            return self.snapshot().map(Some);
        }
        match action {
            Action::BarSnapshot => return self.bar_snapshot().map(Some),
            Action::BarFocus(source, target) => {
                return self.bar_select(source, target, false).map(|()| None);
            }
            Action::BarScratchpad(source, slot) => {
                return self.bar_select(source, slot as i64, true).map(|()| None);
            }
            _ => {}
        }
        let mut state = self.load()?;
        match action {
            Action::Cycle => self.cycle(&mut state)?,
            Action::CreateEmpty => self.create_empty(&mut state)?,
            Action::CreateEmptyAndLaunch => return self.create_empty_result(&mut state, true),
            Action::IsolateOrPrevious => self.isolate_or_previous(&mut state)?,
            Action::MoveNext => self.move_next(&mut state)?,
            Action::Cleanup => self.cleanup(&mut state)?,
            Action::Closed(ws) => self.closed(&mut state, ws)?,
            Action::FocusWorkspace(ws) => {
                self.cleanup(&mut state)?;
                let active = self.active()?;
                if state.order.contains(&ws) && state.owner(ws) == state.owner(active) {
                    self.select(&mut state, ws, false, true)?;
                }
            }
            Action::Migrate => {}
            Action::Snapshot
            | Action::BarSnapshot
            | Action::BarFocus(..)
            | Action::BarScratchpad(..) => unreachable!(),
        }
        Ok(None)
    }
}

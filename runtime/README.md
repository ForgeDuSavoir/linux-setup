# Desktop and media runtime

This Cargo workspace contains the native helpers used by `linux-setup`. It does not build the [Session Manager core](https://github.com/ForgeDuSavoir/session-manager). The core owns logical sessions and their lifecycle; the desktop helpers implement Hyprland workspace ownership, graphical actions, and contextual launching on top of its protocol.

| Crate | Responsibility |
| --- | --- |
| [`desktop-tools`](desktop-tools/) | Workspace, session, and startup controllers; contextual file, Obsidian and Pi launchers; notification helper |
| [`photocraft-thumbnail`](photocraft-thumbnail/) | [PhotoCraft thumbnail extraction](R6-thumbnail.md) |
| [`filmcraft-desktop-audio`](filmcraft-desktop-audio/) | [FilmCraft desktop-audio import](R7-filmcraft.md) |

## Desktop behavior

- [Workspace navigation and ownership](../configs/hypr/workspace-navigation.md), [window movement](shift-s.md), and [close-event handling](close-events.md).
- [New-workspace launches](new-workspace-launch.md), [contextual shortcuts](context-shortcuts.md), [file manager](session-files.md), [Obsidian](session-obsidian.md), and [Pi](R5-pi.md).
- [Session chooser at login](../configs/session-manager/session-startup.md), [empty-session replacement](empty-session-replacement.md), and [close and stop from the menu](menu-stop.md).
- [Contextual notifications](../configs/session-manager/notification-context.md), [attention navigation](session-attention.md), and [animations](context-animations.md).

Workspace IDs are opaque; explicit order and ownership, not ID arithmetic, determine navigation. The unowned desktop is distinct from any UUID-backed Neutral session. A status snapshot does not publish ownership metadata, though it can open or create the runtime directory and lock. Mutating requests are not replayed if their result is uncertain.

## Build and test

Use the pinned Rust toolchain in [`rust-toolchain.toml`](rust-toolchain.toml). From the repository root:

```sh
bash runtime/check.sh
```

The suite checks formatting, Clippy, the locked offline release build, and native and integration behavior. Desktop fixtures use private HOME/XDG state, fake compositor calls, and an isolated core where required. The private core tests use a protocol-v3 binary, not the running service. Media fixtures use generated inputs. Do not use mutating desktop commands against a live session as a development test.

The [migration test reference](../tools/runtime-migration/README.md) describes the frozen compatibility fixtures and measurement methodology. Its synthetic results do not predict interactive Hyprland latency.

## Installation and recovery

Use the [desktop deployment procedure](R8-deployment.md) to stage, apply, or explicitly restore a compatible set of native helpers and Lua/QML configuration. Staging does not activate anything. A full graphical activation can restart Quickshell and discard its in-memory notification history; the reduced modes are documented separately. Do not copy an individual desktop executable over a managed entry point.

Standalone helper installation and recovery are documented with each component: [`agora-notify`](R4-notify.md), [`session-pi`](R5-pi.md), [PhotoCraft thumbnail](R6-thumbnail.md), and [FilmCraft desktop audio](R7-filmcraft.md).

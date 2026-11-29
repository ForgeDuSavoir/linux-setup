# Neutral sessions and protocol v3

The [Session Manager core](https://github.com/ForgeDuSavoir/session-manager) defines the wire protocol and state format. This guide covers the downstream desktop behavior and how to upgrade an existing v2 installation.

## Neutral and unowned contexts

- The session menu lists the built-in Neutral source alongside projects. With no search filter, Neutral comes first; a name filter applies to all sources. A project named Neutral remains distinct from the built-in source.
- Each started Neutral instance has its own UUID, workspaces, scoped scratchpads and notification attention, just like a project session. The bar shows actual sessions in opening order, not a placeholder for the unowned desktop.
- **Deselect session** returns to the unowned desktop without stopping anything. The internal `neutral` owner token and `special:session-*` scratchpads belong to this unowned context, not to a Neutral UUID. Scoped instances use `special:sm-<UUID>-<slot>`; `special:global` stays shared.
- Neutral and unowned Pi launches use the configured default directory. Project launches resolve the recorded project and fail if it is unavailable. Neutral application discovery uses installed entries, not project overrides.
- Notifications for Neutral UUIDs use `session:<UUID>`. The bare `neutral` hint still denotes the unowned desktop. See [notification context](notification-context.md).

A [new Hyprland login](session-startup.md) starts with no selected or open logical sessions and offers the chooser once. It does not create a Neutral session automatically. Same-login reloads do not reset sessions. For Stop behavior and protections, see [close and stop from the menu](../../runtime/menu-stop.md).

## Installation safety

Use the [pinned core installer](../../packages/productivity/session-manager/install_session_manager.sh), not a neighboring development checkout. Install matching protocol-v3 clients. The session and shell installers check the installed executable's protocol, refuse a remaining v2 socket and check the executable inode of a known running service. If they cannot inspect the known service, they refuse rather than assuming it is stopped. The checks do not stop services or remove sockets.

Desktop ownership metadata has its own schema, separate from core state. See [workspace navigation](../hypr/workspace-navigation.md) for the legacy ownership projection. Do not assign existing unowned windows to a new session during installation.

## Upgrade an existing v2 installation

1. Plan a controlled interruption of the known user service and its clients. Back up configuration, binaries, core state and desktop ownership metadata; record session identities, opening order and active role for comparison. Restarting Quickshell discards its in-memory notification history.
2. Stop the known request producers and the v2 user service. Install the pinned v3 binary. While the service is stopped, explicitly run `~/.local/bin/session-manager migrate --from-v2`. Keep the v2 files. If the result is uncertain, inspect it before proceeding; do not retry or force a reimport automatically.
3. Install compatible desktop helpers and shell configuration together using the [deployment procedure](../../runtime/R8-deployment.md). Start the v3 service and verify session identity/order, active role and workspace ownership with read-only checks. Do not point the old executable at stale v2 state after v3 has advanced.

A fresh install does not need the v2 migration. The installers do not automatically migrate core state, launch applications or move windows.

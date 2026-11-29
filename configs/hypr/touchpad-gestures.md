# Touchpad gestures

[`files/inputs.lua`](files/inputs.lua) defines no compositor swipe or pinch shortcuts. Standard scrolling, clickfinger and typing suppression remain configured. Applications can still handle their own gestures. Use [workspace navigation](workspace-navigation.md) to stay within the displayed session's workspaces.

Apply just the input settings on an existing native setup with `python3 runtime/install_desktop.py --apply --inputs-only` from the repository root. This reloads Hyprland without restarting Quickshell. See the [deployment guide](../../runtime/R8-deployment.md) for restore. `bash runtime/check.sh` includes the Lua input recorder and isolated apply/restore checks.

# Application scaling

[`install_app_scaling.sh`](install_app_scaling.sh) adds application-specific launchers in `~/.local/bin` while keeping Hyprland's `xwayland.force_zero_scaling` setting. It does not set scaling variables for the whole desktop.

| Application | Launcher environment |
| --- | --- |
| ArtCraft | `WINIT_X11_SCALE_FACTOR=1.5` for Winit under X11/XWayland; no Wayland scaling override |
| Steam | `STEAM_FORCE_DESKTOPUI_SCALING=1.5` for the Steam UI, without setting GDK, Qt, or Winit scaling for games |
| VLC, if installed | Qt/XWayland via `QT_QPA_PLATFORM=xcb`, `QT_SCALE_FACTOR=1.5`, `QT_AUTO_SCREEN_SCALE_FACTOR=0`, and `QT_SCREEN_SCALE_FACTORS=1` |

The user desktop entries keep the system entries' labels, MIME associations and actions, but route their commands through the launchers. For terminal commands, `~/.local/bin` must precede `/usr/bin` in `PATH`. Calling the binary under `/usr/bin` directly bypasses the override.

## Apply VLC scaling only

```sh
bash configs/app_scaling/install_app_scaling.sh --vlc-only
```

This installs the VLC launcher link, updates the shared launcher and writes a VLC desktop entry without rewriting other entries. It refuses to overwrite an unmanaged personal launcher or desktop entry. Fully quit VLC, including any tray instance, before reopening it: an existing process retains its environment and can reuse its window. The fixed scaling factor does not adapt to individual screens. No Hyprland reload is needed.

Run `bash configs/app_scaling/test_app_scaling.sh` for isolated launcher and desktop-entry checks. The suite uses fake applications and does not launch VLC or Steam.

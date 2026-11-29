# Window animations

[`files/visuals.lua`](files/visuals.lua) uses full **popin** for `windowsIn` and `windowsOut`: windows expand from the center on open and contract toward it on close. Hyprland clamps the smallest geometry to 5×5 pixels. Both use speed 3 (about 300 ms) and the `windowEase` curve without overshoot. Geometry animation is separate from opacity and fade settings.

For [workspace, session and scratchpad transitions](../../runtime/context-animations.md), see the context animation guide. To apply visual settings without restarting Quickshell, run `python3 runtime/install_desktop.py --apply --visuals-only` from the repository root on an existing native setup. The [deployment guide](../../runtime/R8-deployment.md) covers restore. `bash runtime/check.sh` includes Lua checks for the settings.

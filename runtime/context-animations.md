# Workspace / session / scratchpad animations

Ordinary workspace changes use **slidevert**. Session transitions use **fade** without movement. Both use speed 5 and the `wind` curve. Scratchpads use `slidefadevert top` on entry and `slidefadevert bottom` on exit, so they enter from above and retract upward. Both use speed 3 (about 300 ms) and the `scratchpadEase` ease-out curve.

`visuals.lua` defines the ordinary baseline once as
`_G.__workflow_workspace_animation` and applies it with hl.animation. Session focus
uses Controller::select_session and native::session_focus, not shortcut-specific
wrappers. It preserves reservation/collision/owner/store/failure behavior and runs
one Lua evaluation: protected temporary fade -> synchronous focus dispatch ->
restore baseline -> propagate errors. Baseline speed/curve/enabled are read from
the shared table, not duplicated per action. A 5/wind/slidevert fallback only
supports older configs lacking the table. No timers, animation-completion waits,
background restoring process or extra config IPC under the metadata lock.

Affected semantic routes: desktop Start/Switch/Deactivate (including menu, strip
and F1) and active-session stop survivor selection. Inactive stop does not focus.
Ordinary cycle/new-workspace/move/fallback-after-window-close retain default
slidevert. Special hide before switching uses its independent style. No session
lifecycle/notification/workspace ownership policy changed.

Hyprland initializes the transition synchronously at dispatch, so restoring the baseline style does not change the animation already in progress. Interactive navigation outside the desktop session actions uses the normal workspace style.

## Installation and tests

Apply the [visuals-only update](R8-deployment.md) with `python3 runtime/install_desktop.py --apply --visuals-only`. `bash runtime/check.sh` exercises the animation settings and generated Lua with synthetic dispatch success, failure and collision. No live focus or Quickshell restart is needed for the tests.

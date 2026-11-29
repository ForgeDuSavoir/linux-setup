# Workspace close-wait regression fixture

The frozen Python fixture polls for the whole workspace to become empty while holding the desktop lock. A remaining window can cause 40 sleeps of 50 ms each, even though no cleanup is needed. This reproduces a reference defect, not a behavior that the current controller must preserve.

From the repository root, run `python3 tools/runtime-migration/benchmark.py --samples 3` to reproduce it with synthetic native tools and a private lock. Requested sleep time is not a production latency measurement. For the current address-scoped settlement and contention tests, see [close-event handling](../../runtime/close-events.md).

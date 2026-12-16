# Patched copy of flutter_foreground_task 11.0.3

Vendored so one bug can be fixed without waiting for an upstream release. **Nothing else is changed**: to
upgrade, copy the new upstream version over this directory and re-apply the patch below (diff against
`flutter_foreground_task-<version>` in the pub cache to see the drift).

## The patch

`ios/.../SwiftFlutterForegroundTaskPlugin.swift`, `applicationWillTerminate`: `sleep(5)` → `sleep(1)`.

Upstream gives the Dart task 5 s to run `onDestroy` ("chance to handle onDestroy before app terminates"), but
5 s is exactly the budget iOS grants a process that will not terminate, so the app was killed as
`0x8BADF00D` — recorded as a crash, and frozen on screen for 5 s — every time the user swiped it away while a
ride or a followed trip kept the service running. `Runner-2026-12-16-164418.ips` (build 16, iPhone 17 Pro Max)
shows the main thread in `sleep` under `-[FlutterPluginAppLifeCycleDelegate handleWillTerminate:]`.

One second still carries `onDestroy` (it clears the live card, releases location and ends the Live Activity),
and the timing fits: `ios/Runner/AppDelegate.swift` ends the local Live Activity first (up to 2 s), then the
plugin waits 1 s — 3 s in total, under the 5 s watchdog.

`test/ios_terminate_guard_test.dart` fails if this copy is dropped for the published plugin, or if any
dependency's termination hook waits more than a second.

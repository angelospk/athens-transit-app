# Phone feedback review ledger

App issue: #71. Web counterpart: angelospk/staseis-map#91.

## Bridge review

| ID | Severity | Disposition | Evidence |
| --- | --- | --- | --- |
| R1 | important | fixed | Widget pushes carry a request token and selected-line snapshot; delayed obsolete push regression passes. |
| R2 | important | fixed | Current-minute confirmation is Now (null departure), not an expiring timestamp. Picker-to-request regression covers delayed rebuild; both new regressions fail with an expiring timestamp and pass with Now. |
| R3 | important | fixed | StopBoard drops failed individual lines and fixes older than 120 seconds; unrelated healthy boards stay online. |
| R4 | important | fixed | Return centres latest fix and invalidates camera memo; regression passes. |

Bridge round 2 confirmed R1/R3/R4. It identified the remaining R2 second-boundary case, addressed by the Now choice. No third review round.

## CodeRabbit

| ID | Severity | Disposition | Reason / evidence |
| --- | --- | --- | --- |
| CR1 | question | disagreed | Android enables core-library desugaring with desugar_jdk_libs 2.1.5, including java.time; debug build passed. |
| CR2 | nit | disagreed | athensInstant production caller constructs UTC wall fields; a local DateTime caller is unsupported. |
| CR3 | minor | fixed | Legacy widget selection is pinned to the first favourite before adding another. |
| CR4 | important | fixed | Board offline state uses its own watched lines, not global hub offline state. |
| CR5 | nit | declined | Optional public-code lookup can delay loading within its bounded timeout. Follow-up: load it independently if measured latency warrants it. |
| CR6 | question | disagreed | Timetable StopBoard rows are emitted with scheduled=true and native HH:mm; unit coverage includes future scheduled departures. Android runtime proof remains pending. |
| CR7 | minor | fixed | Cache expiration uses the same strict past boundary as request rejection. |
| CR8 | important | fixed | Same as R2: current-minute confirmation stays Now. |
| CR9 | minor | fixed | Search state synchronises after city-reset clears the query. |
| CR10 | minor | fixed | StopPanel clears old public code when its stop changes. |
| CR11 | important | fixed | Same as R4. |
| CR12 | important | fixed | Manual action checks the displayed leg and phase before advancing; stale action regression passes. |
| CR13 | important | fixed | Arrival summary reloads on stop/hub/line changes and ignores old completion; red/green lifecycle regression passes. |

## Verification

- Full app suite after the last Now-choice fix: 1,219 passed.
- Flutter analyze: no issues.
- Android debug build passed after the final Dart review fixes.
- After explicit approval of tool/e2e.sh, all 11 relevant Android scenarios passed with video recording: favourites/widget selection, Volos direct/transfer follow offline, map focus, trip state/Next/mute, rail restore, changing rail delay, planner/exit, live rail planner, fast place search, place routing, city switch.
- The first batch ended with signal 143 after seven passing scenarios. The four remaining/retried scenarios completed with runner exit 0. No emulator remained in adb devices after cleanup.
- Two scenario fixes: wait for the RadioListTile collection before selecting its last item; answer the existing map metro.json request in the Volos fake backend. Both scenarios passed after these changes. App source did not change during this validation.
- Logs: /tmp/feedback-android-e2e.log and /tmp/feedback-android-e2e-retry.log. Recordings: build/e2e-video/. Short inspected showcase: build/feedback-showcase/.
- Fresh analyze after scenario fixes: no issues. git diff --check passed.
- Changes remain uncommitted on feedback-71-android-validation. Latest instruction permits isolated E2E/video only: no main push, deployment, or Mi 8 changes in this validation.
- New web feedback scenarios failed 4/4 against baseline; final local suite passed 25 E2E. Web CI/deployment for 94ee395 passed (one scenario retried).

#!/usr/bin/env bash
# Opens a release APK on the running emulator and fails if the app dies at launch, which
# neither the unit tests nor a successful build can show.
#   tool/release_smoke.sh <apk> <package>
set -euo pipefail
apk=$1 pkg=$2

adb install -r "$apk"
for run in 1 2 3; do
  adb logcat -b all -c || true
  adb shell am force-stop "$pkg"
  adb shell monkey -p "$pkg" -c android.intent.category.LAUNCHER 1 >/dev/null
  sleep 15
  crash=$(adb logcat -b crash -d)
  if ! adb shell pidof "$pkg" >/dev/null || grep -qF "Process: $pkg" <<<"$crash"; then
    echo "::error::$pkg crashed at launch $run of 3"
    tail -60 <<<"$crash"
    exit 1
  fi
  echo "launch $run of 3: alive"
done

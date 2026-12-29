#!/usr/bin/env bash
# Fast checks shared by pull requests and local pre-push runs.
set -euo pipefail
cd "$(dirname "$0")/.."

flutter pub get --enforce-lockfile
python3 tool/generate_fixtures.py integration_test/fixtures.g.dart

# The repository predates the current Dart formatter. Checking only changed files
# prevents old formatting noise from hiding a new formatting regression.
base="${GITHUB_BASE_SHA:-}"
if [ -z "$base" ]; then
  base="$(git merge-base HEAD origin/main 2>/dev/null || true)"
fi
if [ -n "$base" ]; then
  mapfile -t dart_files < <(git diff --name-only --diff-filter=ACMRTUXB "$base"...HEAD -- '*.dart')
else
  mapfile -t dart_files < <(git diff --name-only --diff-filter=ACMRTUXB HEAD^ HEAD -- '*.dart')
fi
if [ "${#dart_files[@]}" -gt 0 ]; then
  dart format --output=none --set-exit-if-changed "${dart_files[@]}"
fi

# Warnings are regressions. Existing informational style findings remain visible
# until they are cleaned up deliberately.
flutter analyze --no-fatal-infos --fatal-warnings lib test integration_test
flutter test --no-pub
python3 tool/check_assets.py
python3 tool/check_workflow_pins.py

# Keep the generated integration fixture deterministic without needing an emulator.
tmp_a="$(mktemp)"
tmp_b="$(mktemp)"
trap 'rm -f "$tmp_a" "$tmp_b"' EXIT
python3 tool/generate_fixtures.py "$tmp_a"
python3 tool/generate_fixtures.py "$tmp_b"
cmp -s "$tmp_a" "$tmp_b"

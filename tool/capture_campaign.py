#!/usr/bin/env python3
"""Capture full-resolution Android PNGs through the existing isolated E2E runner.

Uses the same app flows as line_test.dart/planner_test.dart. Synthetic data only.
The runner owns and shuts down the emulator it boots. Does not use a phone.
"""
import pathlib
import re
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parents[1]
OUT = ROOT / 'docs/store/launch-2026-12/campaign/raw'
ADB = pathlib.Path.home() / 'Android/Sdk/platform-tools/adb'


def insert(source, before, name):
    if source.count(before) != 1:
        raise SystemExit(f'Capture anchor changed: {name}; update this script.')
    return source.replace(before, f"      await campaignCapture(t, '{name}');\n" + before)



def generated():
    line = (ROOT / 'integration_test/line_test.dart').read_text()
    line = insert(line, "      final bus = await busRow", 'line')
    line = insert(line, "      expect(find.descendant", 'buses')
    line = insert(line, "      expect(find.text('αργεί 2′'), findsOneWidget);", 'vehicle')
    planner = (ROOT / 'integration_test/planner_test.dart').read_text()
    for anchor, name in [('      // 7C:', 'planner'), ('      // Its steps:', 'timeline'),
                         ('      // Scroll down', 'steps'), ('      // Open «Όλα', 'follow')]:
        planner = insert(planner, anchor, name)
    return {name: source.replace("import 'harness.dart';", "import 'harness.dart';\nimport 'campaign_capture.dart';")
            for name, source in {'campaign_line.dart': line, 'campaign_planner.dart': planner}.items()}


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    transient = []
    try:
        for name, source in generated().items():
            path = ROOT / 'integration_test' / name
            if path.exists():
                raise SystemExit(f'Refusing to overwrite {path}')
            path.write_text(source)
            transient.append(path)
        targets = [str(p.relative_to(ROOT)) for p in transient]
        targets.append('integration_test/campaign_stop.dart')
        with (OUT.parent / 'capture.log').open('w') as log:
            process = subprocess.Popen(['tool/e2e.sh', *targets], cwd=ROOT, text=True,
                                       stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
            try:
                for line in process.stdout:
                    log.write(line)
                    log.flush()
                    match = re.search(r'CAMPAIGN_CAPTURE (\w+)', line)
                    if not match:
                        continue
                    devices = subprocess.check_output([str(ADB), 'devices'], text=True)
                    serial = re.findall(r'^(emulator-\d+)\s+device$', devices, re.M)
                    if len(serial) != 1:
                        raise RuntimeError('Expected exactly one emulator; no phone will be used.')
                    with (OUT / f'{match[1]}.png').open('wb') as screenshot:
                        subprocess.run([str(ADB), '-s', serial[0], 'exec-out', 'screencap', '-p'],
                                       stdout=screenshot, check=True, timeout=20)
                    print(f'Captured {match[1]}', flush=True)
                return process.wait()
            finally:
                if process.poll() is None:
                    process.terminate()
                    process.wait(timeout=30)
    finally:
        for path in transient:
            path.unlink(missing_ok=True)


if __name__ == '__main__':
    sys.exit(main())

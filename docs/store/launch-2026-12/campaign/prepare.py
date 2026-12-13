#!/usr/bin/env python3
"""Copy the selected full-resolution captures and record their provenance."""
import hashlib
import json
from pathlib import Path
import shutil
import struct

ROOT = Path(__file__).resolve().parent
selected = {'map': 'buses', 'stop': 'stop', 'plan': 'planner', 'follow': 'follow', 'steps': 'steps'}
for target, source in selected.items():
    shutil.copyfile(ROOT / 'raw' / f'{source}.png', ROOT.parent / 'screenshots' / f'{target}.png')
manifest = []
for path in sorted((ROOT / 'raw').glob('*.png')):
    data = path.read_bytes()
    if data[:8] != b'\x89PNG\r\n\x1a\n':
        raise ValueError(f'Not a PNG: {path}')
    width, height = struct.unpack('>II', data[16:24])
    web = path.name.startswith('web-')
    manifest.append({
        'image': f'raw/{path.name}', 'width': width, 'height': height,
        'sha256': hashlib.sha256(data).hexdigest(),
        'source': 'https://staseis.gr/athens/line/oasa-040' if web else 'Android emulator qa36, E2E fake backend',
        'synthetic': not web, 'captured_date': '2026-12-13',
    })
(ROOT / 'manifest.json').write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + '\n')
(ROOT.parent / 'screenshots/sources.json').write_text(json.dumps([
    {'image': f'{target}.png', 'capture': f'../campaign/raw/{source}.png',
     'sha256': hashlib.sha256((ROOT / 'raw' / f'{source}.png').read_bytes()).hexdigest()}
    for target, source in selected.items()
], ensure_ascii=False, indent=2) + '\n')
print(f'Prepared {len(selected)} store captures and {len(manifest)} source records.')

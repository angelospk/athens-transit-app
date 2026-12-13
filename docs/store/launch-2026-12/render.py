#!/usr/bin/env python3
"""Render Android marketing screenshots from committed, real app frames. No server."""
import pathlib
import shutil
import subprocess
import tempfile

root = pathlib.Path(__file__).resolve().parent
chrome = shutil.which('google-chrome')
if not chrome:
    raise SystemExit('Install google-chrome to render the store screenshots.')
for lang in ('el', 'en'):
    target = root.parent / 'screenshots' / 'play' / lang
    target.mkdir(parents=True, exist_ok=True)
    for slide in range(1, 6):
        output = target / f'{slide:02}.png'
        with tempfile.TemporaryDirectory(prefix='staseis-store-') as profile:
            subprocess.run([
                chrome, '--headless=new', '--disable-gpu', '--hide-scrollbars',
                '--force-device-scale-factor=1', '--window-size=1080,1920',
                '--virtual-time-budget=2000', f'--user-data-dir={profile}',
                f'--screenshot={output}',
                f'{(root / "slides.html").as_uri()}?lang={lang}&s={slide}',
            ], check=True, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, timeout=30)
        # Chrome writes RGBA; stores get an explicit RGB PNG without alpha.
        with tempfile.TemporaryDirectory(prefix='staseis-rgb-') as temporary:
            rgb = pathlib.Path(temporary) / 'rgb.png'
            subprocess.run(['ffmpeg', '-loglevel', 'error', '-y', '-i', str(output),
                            '-pix_fmt', 'rgb24', str(rgb)], check=True, timeout=30)
            shutil.copyfile(rgb, output)
        print(output.relative_to(root.parent))

"""Assemble the screens workflow's baseline from the planned captures and any deliberately skipped parts."""
import json
import shutil
import subprocess
import sys
from pathlib import Path

from PIL import Image


def collect(before, parts, after, planned):
    scripts = Path(__file__).resolve().parent
    scenes = subprocess.check_output([scripts / 'stage', 'list'], text=True).splitlines()
    pages = subprocess.check_output([scripts / 'sim', 'pages'], text=True).splitlines()
    if not scenes or not pages:
        sys.exit('No stage scenes or app pages found')
    looks = ('light', 'dark')
    expected = {look: [f'{scene}-{look}' for scene in scenes] for look in looks}
    expected['app'] = [f'app-{page}{end}-{look}' for page in pages for end in ('', '-end') for look in looks]
    if not planned or not set(planned) <= expected.keys():
        sys.exit(f'Invalid capture plan: {planned}')

    kept = 0
    after.mkdir()
    for part, screens in expected.items():
        source = parts / f'shot-{part}' if part in planned else before
        if part not in planned:
            kept += len(screens)
        for screen in screens:
            png = source / f'{screen}.png'
            with Image.open(png, formats=['PNG']) as image:
                image.load()
            shutil.copyfile(png, after / png.name)
            if part != 'app':
                outline = source / f'{screen}.json'
                elements = json.loads(outline.read_text())
                if not elements or not elements[0]['frame'][2]:
                    sys.exit(f'Missing window frame in {outline}')
                shutil.copyfile(outline, after / outline.name)
    return kept


if __name__ == '__main__':
    print(collect(*map(Path, sys.argv[1:4]), json.loads(sys.argv[4])))

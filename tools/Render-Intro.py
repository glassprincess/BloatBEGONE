"""Render exported Get-XXIntroFrames JSON into the README demo. Requires Pillow."""
import argparse
import json
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('frames', type=Path)
parser.add_argument('--font', default='C:/Windows/Fonts/consola.ttf')
args = parser.parse_args()
root = Path(__file__).resolve().parents[1]
project = root.name
frames = json.loads(args.frames.read_text(encoding='utf-8-sig'))
font = ImageFont.truetype(args.font, 16)
size = (1280, 800)
line_height = 18

def render(text, centered=False):
    lines = text.split('\n')
    image = Image.new('L', size, 0)
    draw = ImageDraw.Draw(image)
    left = (size[0] - max(map(len, lines)) * font.getlength('M')) / 2 if centered else 20
    top = (size[1] - len(lines) * line_height) / 2 if centered else 20
    for row, line in enumerate(lines):
        draw.text((left, top + row * line_height), line, font=font, fill=211)
    return image

banner = (root / 'assets/banner.txt').read_text(encoding='utf-8-sig').rstrip()
if project == 'STOPtelemetry':
    menu = '\n' + banner + '\n  ' + '-' * 52 + '\n'
    menu += '\n'.join(f'  [{key}]  {label}' for key, label in [
        (1, 'Start STOPtelemetry script'), (2, 'Check status'),
        (3, 'Create backup'), (4, 'Restore backup'), (0, 'Exit')])
    menu += '\n  ' + '-' * 52 + '\n  Baseline: not created\n'
    menu += '  %LOCALAPPDATA%\\STOPtelemetry\\state.json\n\nSelect:'
else:
    menu = banner + '\n\n' + '\n'.join(f'  {key}  {label}' for key, label in [
        (1, 'Start BloatBEGONE script'), (2, 'Check status'),
        (3, 'Create backup'), (4, 'Restore backup'), (0, 'Exit')]) + '\n\nSelect:'
images = [render(frame['Text'], centered=True) for frame in frames]
images.append(render(menu))
durations = [frame['DurationMs'] for frame in frames] + [1800]
output = root / 'assets/intro.gif'
images[0].save(output, save_all=True, append_images=images[1:], duration=durations,
               loop=0, optimize=True, disposal=2)
images[63].save(args.frames.with_suffix('.png'))
images[-1].save(args.frames.with_name(args.frames.stem + '-menu.png'))
print(f'{output}: {len(images)} source frames, {sum(durations)} ms')

"""Render the band's drummer, glaze the backing plate and build all Finder icon sizes."""

import argparse
from pathlib import Path
import subprocess

import numpy as np
from PIL import Image, ImageFilter


ROOT = Path(__file__).resolve().parents[2]
SIZE = 2048


def render(executable, folder):
    subprocess.run([str(executable), '--mascot', '--transparent', '--from', '20.217',
                    '--render', str(folder), '--width', str(SIZE), '--height', str(SIZE),
                    '--lenses', '-0.67,2.22,0.5,-0.51,1.964,-1.5,0.805'], check=True, cwd=ROOT)
    return Image.open(folder / '000-20.217.png').convert('RGBA')


def swatch(mask):
    return Image.fromarray(np.uint8(np.clip(mask*255, 0, 255)))


def plate(portrait, start, glow, foot):
    pixels = np.linspace(-1, 1, SIZE, dtype=np.float32)
    horizontal, vertical = np.meshgrid(pixels, pixels)
    edge = np.abs(horizontal)**4.75 + np.abs(vertical)**4.75
    mask = swatch((1-edge)*220)
    haze = swatch(np.exp(-1.4*(horizontal**2+(vertical-.13)**2)))
    tilt = swatch(.61*(vertical+.87)+.1*horizontal)
    base = Image.new('RGBA', portrait.size, start)
    base.paste(foot, mask=tilt)
    base.paste(glow, mask=haze)
    shade = Image.new('RGBA', portrait.size, '#140d36')
    shade.putalpha(portrait.getchannel('A').filter(ImageFilter.GaussianBlur(46)).point(lambda value: value*.54))
    base.alpha_composite(shade, (8, 52))
    base.alpha_composite(portrait)
    base.paste('#f3fdff', mask=swatch(np.clip(edge, 0, 1)**42 * (.2-.2*vertical)))
    base.putalpha(mask)
    result = Image.new('RGBA', (int(SIZE*1.242),)*2)
    margin = (result.width-SIZE)//2
    shadow = Image.new('RGBA', portrait.size, '#15082c')
    shadow.putalpha(mask.point(lambda value: value*.34))
    result.alpha_composite(shadow, (margin, margin+39))
    result = result.filter(ImageFilter.GaussianBlur(39))
    result.alpha_composite(base, (margin, margin))
    return result


def build(executable):
    folder = ROOT / '.work/identity'
    folder.mkdir(parents=True, exist_ok=True)
    portrait = render(executable.resolve(), folder)
    blue = plate(portrait, '#3896aa', '#64e9e1', '#183855')
    red = plate(portrait, '#8b2549', '#ff783f', '#41182f')
    violet = plate(portrait, '#5044a3', '#dd9dff', '#261f46')
    samples = Image.new('RGBA', (900, 300), '#f6f1de')
    for index, tile in enumerate([blue, red, violet]):
        samples.alpha_composite(tile.resize((300, 300), Image.Resampling.LANCZOS), (index*300, 0))
    samples.save(folder / 'swatches.png')
    iconset = folder / 'Encore.iconset'
    iconset.mkdir(exist_ok=True)
    for size in [16, 32, 128, 256, 512]:
        for scale, suffix in [(1, ''), (2, '@2x')]:
            pixels = size*scale
            tile = blue.resize((pixels, pixels), Image.Resampling.LANCZOS)
            tile.save(iconset / f'icon_{size}x{size}{suffix}.png')
    subprocess.run(['iconutil', '-c', 'icns', str(iconset), '-o', str(ROOT / 'Resources/Encore.icns')], check=True)


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('executable', type=Path, nargs='?', default=ROOT / 'dist/ENCORE.app/Contents/MacOS/Encore')
    build(parser.parse_args().executable)

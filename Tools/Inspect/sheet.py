import argparse
from pathlib import Path

from PIL import Image, ImageOps


def sheet(paths, output, columns, width, gray):
    with Image.open(paths[0]) as first:
        height = round(first.height * width / first.width)
    rows = (len(paths) + columns - 1) // columns
    strip = Image.new('RGB', (width*columns, height*rows), '#13121d')
    for index, path in enumerate(paths):
        with Image.open(path) as source:
            frame = ImageOps.fit(source, (width, height), Image.Resampling.LANCZOS)
            strip.paste(frame, (index % columns * width, index // columns * height))
    if gray:
        strip = ImageOps.grayscale(strip)
    strip.save(output)


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('paths', type=Path, nargs='+')
    parser.add_argument('-o', '--output', type=Path, default=Path('.work/strip.png'))
    parser.add_argument('-c', '--columns', type=int, default=3)
    parser.add_argument('-w', '--width', type=int, default=480)
    parser.add_argument('--gray', action='store_true')
    arguments = parser.parse_args()
    sheet(**vars(arguments))

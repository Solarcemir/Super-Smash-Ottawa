"""Combine screenshots into one labeled grid image.

Usage: python -I tools/contact_sheet.py OUT.png [--cols 2] [--width 960] IN1.png IN2.png ...
Labels are the file names (without extension).
"""
import argparse
import os

from PIL import Image, ImageDraw


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("out")
    ap.add_argument("inputs", nargs="+")
    ap.add_argument("--cols", type=int, default=2)
    ap.add_argument("--width", type=int, default=960)
    a = ap.parse_args()

    tiles = []
    for path in a.inputs:
        im = Image.open(path).convert("RGB")
        h = round(im.height * a.width / im.width)
        im = im.resize((a.width, h), Image.LANCZOS)
        d = ImageDraw.Draw(im)
        label = os.path.splitext(os.path.basename(path))[0]
        d.rectangle([0, 0, 8 + 7 * len(label), 20], fill=(0, 0, 0))
        d.text((4, 4), label, fill=(255, 255, 0))
        tiles.append(im)

    cols = min(a.cols, len(tiles))
    rows = (len(tiles) + cols - 1) // cols
    th = max(t.height for t in tiles)
    sheet = Image.new("RGB", (cols * a.width + (cols - 1) * 4, rows * th + (rows - 1) * 4), (20, 20, 20))
    for i, t in enumerate(tiles):
        sheet.paste(t, ((i % cols) * (a.width + 4), (i // cols) * (th + 4)))
    sheet.save(a.out)
    print(f"saved {a.out} {sheet.size}")


if __name__ == "__main__":
    main()

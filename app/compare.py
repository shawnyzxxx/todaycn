"""Fixed yardstick for the TodayCN rebuild. Rules are frozen.

reference : capture/window.png, client area = inset 8 left / 0 top / 8 right / 8 bottom
rebuild   : app/shots/out.png, same inset
both rescaled to 1200x800, then compared channel by channel.
Output is exactly three lines: mean= / worst= / size=
"""
import os

from PIL import Image, ImageChops

RES = getattr(Image, "Resampling", Image)
TW, TH = 1200, 800
GRID = 8

HERE = os.path.dirname(os.path.abspath(__file__))
REF = os.path.join(HERE, "..", "capture", "window.png")
MINE = os.path.join(HERE, "shots", "out.png")


def client_crop(im):
    w, h = im.size
    return im.crop((8, 0, w - 8, h - 8))


def mean_of(img):
    bands = img.split()
    n = img.size[0] * img.size[1] * len(bands)
    if n == 0:
        return 0.0
    total = 0
    for band in bands:
        hist = band.histogram()
        total += sum(i * c for i, c in enumerate(hist))
    return total / n


def main():
    ref = Image.open(REF).convert("RGB")
    mine = Image.open(MINE).convert("RGB")

    ref_c = client_crop(ref).resize((TW, TH), RES.BILINEAR)
    mine_c = client_crop(mine).resize((TW, TH), RES.BILINEAR)
    diff = ImageChops.difference(ref_c, mine_c)

    mean = mean_of(diff)

    cw = TW // GRID
    ch = TH // GRID
    worst = -1.0
    worst_at = (0, 0)
    for gy in range(GRID):
        for gx in range(GRID):
            cell = diff.crop((gx * cw, gy * ch, (gx + 1) * cw, (gy + 1) * ch))
            v = mean_of(cell)
            if v > worst:
                worst = v
                worst_at = (gx, gy)

    print("mean=%.2f" % mean)
    print("worst=%.2f at (%d,%d)" % (worst, worst_at[0], worst_at[1]))
    print(
        "size=ref %dx%d mine %dx%d -> %dx%d"
        % (ref.size[0], ref.size[1], mine.size[0], mine.size[1], TW, TH)
    )


main()

"""Turns the two crescent pictures into game files.

  python3 make_crescent.py <band on flat green .png> <pop still on black .jpg> <Media folder>

sb_ui_crescent.tga  1024 x 512, the band cut out of the green (alpha), centred
sb_ui_pop.tga       256 x 256, the ring of light, drawn as added light (black = nothing)

The plate positions in Dashboard.lua (CRESCENT) are pixels of sb_ui_crescent:
a new band picture needs them measured again.
"""
import sys
import numpy as np, cv2
from PIL import Image

Image.MAX_IMAGE_PIXELS = None


def band(src, out):
    im = np.asarray(Image.open(src).convert("RGB")).astype(np.float32)
    r, g, b = im[..., 0], im[..., 1], im[..., 2]
    key = g - np.maximum(r, b)                          # how green a pixel is
    a = np.clip(1 - (key - 40) / 90, 0, 1)
    a = cv2.GaussianBlur(a, (0, 0), 0.8)
    a = np.clip((a - 0.5) * 2.2 + 0.5, 0, 1)
    ys, xs = np.nonzero(a > 0.5)
    if len(xs) == 0:
        raise SystemExit("no band found: is the background flat green?")
    x0, x1, y0, y1 = xs.min(), xs.max(), ys.min(), ys.max()
    rgb = np.dstack([r, np.minimum(g, np.maximum(r, b)), b])     # no green fringe
    w, h = x1 - x0 + 1, y1 - y0 + 1
    W = int(max(w, 2 * h) * 1.03)
    H = W // 2
    left, top = (x0 + x1) // 2 - W // 2, y0 - (H - h) // 2
    if left < 0 or top < 0 or left + W > im.shape[1] or top + H > im.shape[0]:
        raise SystemExit("the band is too close to the edge of the picture")
    crop = np.dstack([rgb, a * 255])[top:top + H, left:left + W]
    res = cv2.resize(crop, (1024, 512), interpolation=cv2.INTER_AREA)
    res[..., :3] *= (res[..., 3:] > 8)
    Image.fromarray(np.clip(res, 0, 255).astype(np.uint8), "RGBA").save(out)


def pop(src, out):
    im = np.asarray(Image.open(src).convert("RGB")).astype(np.float32)
    ys, xs = np.nonzero(im.max(2) > 60)
    if len(xs) == 0:
        raise SystemExit("the pop picture is all black")
    cx, cy = int(xs.mean()), int(ys.mean())
    R = int(np.percentile(np.hypot(xs - cx, ys - cy), 99.5) * 1.08)
    pad = np.zeros((2 * R, 2 * R, 3), np.float32)
    y0, x0 = cy - R, cx - R
    sy0, sx0 = max(0, y0), max(0, x0)
    sy1, sx1 = min(im.shape[0], cy + R), min(im.shape[1], cx + R)
    pad[sy0 - y0:sy1 - y0, sx0 - x0:sx1 - x0] = im[sy0:sy1, sx0:sx1]
    res = cv2.resize(pad, (256, 256), interpolation=cv2.INTER_AREA)
    yy, xx = np.mgrid[0:256, 0:256]
    d = np.hypot(xx - 127.5, yy - 127.5) / 127.5
    res *= np.clip((1 - d) / 0.12, 0, 1)[..., None]              # soft round edge
    res = np.clip(res - 6, 0, 255) * 255 / 249                   # true black where the clip was almost black
    Image.fromarray(np.dstack([res, res.max(2)]).astype(np.uint8), "RGBA").save(out)


if __name__ == "__main__":
    if len(sys.argv) != 4:
        raise SystemExit(__doc__)
    band(sys.argv[1], sys.argv[3].rstrip("/\\") + "/sb_ui_crescent.tga")
    pop(sys.argv[2], sys.argv[3].rstrip("/\\") + "/sb_ui_pop.tga")

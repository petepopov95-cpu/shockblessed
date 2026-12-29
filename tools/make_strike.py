"""Turn a clip (light on black) into a strike sheet: 32 frames of 256 px (SB_CELL), 8 x 4,
2048 x 1024, 32-bit TGA for additive drawing.
usage: make_strike.py <clip> <out.tga> <start s> <end s> [left|right|all] [preview.png] [cap px]"""
import subprocess, sys, tempfile, os, glob
from PIL import Image, ImageChops
clip, out, t0, t1 = sys.argv[1], sys.argv[2], float(sys.argv[3]), float(sys.argv[4])
side = sys.argv[5] if len(sys.argv) > 5 else "all"
prev = sys.argv[6] if len(sys.argv) > 6 else None
cap = float(sys.argv[7]) if len(sys.argv) > 7 else None   # most pixels from the middle to the edge of the cut
N, CELL, COLS = 32, int(os.environ.get("SB_CELL", "256")), 8
if t1 <= t0: sys.exit("end must be after start")
with tempfile.TemporaryDirectory() as d:
    fps = N / (t1 - t0)
    r = subprocess.run(["ffmpeg", "-v", "error", "-y", "-ss", str(t0), "-t", str(t1 - t0), "-i", clip,
                        "-vf", f"fps={fps}", "-frames:v", str(N), os.path.join(d, "f%03d.png")])
    files = sorted(glob.glob(os.path.join(d, "f*.png")))
    if r.returncode or len(files) < N // 2: sys.exit(f"ffmpeg gave {len(files)} frames")
    frames = [Image.open(f).convert("RGB") for f in files]
while len(frames) < N: frames.append(Image.new("RGB", frames[0].size))
W, H = frames[0].size
if side == "left": frames = [f.crop((0, 0, W // 2, H)) for f in frames]
elif side == "right": frames = [f.crop((W // 2, 0, W, H)) for f in frames]
W, H = frames[0].size
# black haze out: everything under 10 of 255 becomes 0
lut = [0 if v < 10 else int((v - 10) * 255 / 245) for v in range(256)] * 3
frames = [f.point(lut) for f in frames]
peak = frames[0]
for f in frames[1:]: peak = ImageChops.lighter(peak, f)
box = peak.convert("L").point(lambda v: 255 if v > 40 else 0).getbbox()
if not box: sys.exit("the clip is black in that window")
cx, cy = (box[0] + box[2]) / 2, (box[1] + box[3]) / 2
half = max(box[2] - box[0], box[3] - box[1]) / 2 * 1.08
if cap: half = min(half, cap)
sheet = Image.new("RGBA", (CELL * COLS, CELL * (N // COLS)), (0, 0, 0, 255))
for i, f in enumerate(frames):
    sq = Image.new("RGB", (int(half * 2), int(half * 2)))
    sq.paste(f, (int(half - cx), int(half - cy)))
    sq = sq.resize((CELL, CELL), Image.LANCZOS)
    k = min(1, (N - i) / 6)                       # the last frames fade out
    if k < 1: sq = sq.point(lambda v: int(v * k))
    # a soft round edge, so a cut-off piece never shows as a straight line
    sheet.paste(sq, ((i % COLS) * CELL, (i // COLS) * CELL))
edge = Image.radial_gradient("L").resize((CELL, CELL)).point(lambda v: 255 if v < 135 else max(0, int(255 * (178 - v) / 43)))
for i in range(N):
    x, y = (i % COLS) * CELL, (i // COLS) * CELL
    cell = sheet.crop((x, y, x + CELL, y + CELL)).convert("RGB")
    cell = ImageChops.multiply(cell, Image.merge("RGB", (edge, edge, edge)))
    sheet.paste(cell, (x, y))
sheet.save(out, compression=None)
if prev: sheet.convert("RGB").save(prev)
print(out, sheet.size, "crop", [int(v) for v in (cx - half, cy - half, cx + half, cy + half)], "of", (W, H))

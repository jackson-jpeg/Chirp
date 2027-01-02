#!/usr/bin/env python3
"""One frame a second from both phones, Maya's above Jon's, at the same moment, with the walk's marks.
Usage: sheet.py <A.mp4> <B.mp4> <start A> <start B> <out folder> [walk.txt]
  <start X>   wall clock (epoch seconds) of that recording's first frame
Writes sheet-1.jpg, sheet-2.jpg, ... 12 seconds across, 2 rows a sheet."""
import glob, os, subprocess, sys, tempfile, time
from PIL import Image, ImageDraw, ImageFont
a, b, sa, sb, out = sys.argv[1], sys.argv[2], float(sys.argv[3]), float(sys.argv[4]), sys.argv[5]
marks = []
if len(sys.argv) > 6:
    for l in open(sys.argv[6]):
        p = l.strip().split(" ", 3)
        if len(p) == 4 and p[0] == "FLOCKWALK": marks.append((float(p[2]), p[1], p[3].replace("MARK ", "")))
W, H, PER, ROWS = 200, 434, 12, 2
font = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", 13)
def length(f): return float(subprocess.check_output(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", f]))
t0, t1 = max(sa, sb), min(sa + length(a), sb + length(b))
assert t1 > t0, "the two recordings never overlap: check the start times"
tmp = tempfile.mkdtemp()
def frames(f, start, tag):
    # Every second shows the last picture taken before it. The simulator's recorder can step its clock back once;
    # what it lost is exactly the error of everything after it, so it is added again (checked 2027-01-02: step 9.73 s,
    # error 9.68 and 9.71 s against the voice log).
    times = [float(x.split(",")[0]) for x in subprocess.check_output(["ffprobe", "-v", "error", "-select_streams", "v",
             "-show_entries", "frame=best_effort_timestamp_time", "-of", "csv=p=0", f], text=True).split()]
    lost = 0.0; raw = times[:]
    for k in range(1, len(raw)):
        if raw[k] < raw[k - 1] - 0.5: lost += raw[k - 1] - raw[k]; print(f"{f}: clock stepped back {raw[k - 1] - raw[k]:.2f} s")
        times[k] = raw[k] + lost
    want, k = {}, 0
    for n in range(int(t1 - t0) + 1):
        while k + 1 < len(times) and start + times[k + 1] <= t0 + n: k += 1
        want.setdefault(k, []).append(n)
    subprocess.check_call(["ffmpeg", "-v", "error", "-threads", "2", "-i", f, "-vf", f"settb=1/25,setpts=N,scale={W}:{H}", "-r", "25",
                           "-q:v", "3", f"{tmp}/{tag}%05d.jpg"])
    made = sorted(glob.glob(f"{tmp}/{tag}*.jpg"))
    assert len(made) - len(times) in (0, 1), (len(made), len(times))   # -r may repeat the last picture once
    return [made[k] for k, ns in want.items() for _ in ns]
A, B = frames(a, sa, "a"), frames(b, sb, "b")
n = min(len(A), len(B), int(t1 - t0) + 1); os.makedirs(out, exist_ok=True)
block = 2 * H + 62
for s in range(0, n, PER * ROWS):
    im = Image.new("RGB", (PER * (W + 6) + 6, ROWS * block), "white"); d = ImageDraw.Draw(im)
    for k in range(s, min(n, s + PER * ROWS)):
        x, y = 6 + (k - s) % PER * (W + 6), (k - s) // PER * block
        now = t0 + k
        d.text((x, y + 3), f"{k} s  " + time.strftime("%H:%M:%S", time.gmtime(now)), fill="black", font=font)
        here = [f"{r}: {m}" for t, r, m in marks if now <= t < now + 1]
        for i, m in enumerate(here[:2]): d.text((x, y + 19 + 15 * i), m[:25], fill="#b00020", font=font)
        im.paste(Image.open(A[k]), (x, y + 52)); im.paste(Image.open(B[k]), (x, y + 56 + H))
    im.save(f"{out}/sheet-{s // (PER * ROWS) + 1}.jpg", quality=82)
print(f"{n} seconds, {(n - 1) // (PER * ROWS) + 1} sheets in {out}")

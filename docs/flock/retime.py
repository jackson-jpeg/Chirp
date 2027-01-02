#!/usr/bin/env python3
"""retime.py <in.mp4> <first frame at, epoch s> <out.mp4> <from> <to>: a steady 30 pictures a second in wall-clock time.

The simulator's recorder can step its clock back once (2027-01-02, phone A: 42.24 s, then 34.23 s). <first frame at> is
the value that makes the part AFTER the step right: take it from a known moment (the talk button turning gray against
the first "voice" line in sounds-A.txt). Pictures before the last step back are left out.
"""
import subprocess, sys
f, start, out, a, b = sys.argv[1], float(sys.argv[2]), sys.argv[3], float(sys.argv[4]), float(sys.argv[5])
t = [float(x.split(",")[0]) for x in subprocess.check_output(["ffprobe", "-v", "error", "-select_streams", "v", "-show_entries",
     "frame=best_effort_timestamp_time", "-of", "csv=p=0", f], text=True).split()]
steps = [k for k in range(1, len(t)) if t[k] < t[k - 1] - 0.5]
for k in steps: print(f"{f}: clock steps back {t[k-1]:.2f} -> {t[k]:.2f} s at picture {k}")
k = steps[-1] if steps else 0
W, H = 660, 1434; size = W * H * 3 // 2
r = subprocess.Popen(["ffmpeg", "-v", "error", "-threads", "2", "-i", f, "-vf", f"settb=1/25,setpts=N,scale={W}:{H},format=yuv420p",
                      "-r", "25", "-f", "rawvideo", "-"], stdout=subprocess.PIPE)
w = subprocess.Popen(["ffmpeg", "-v", "error", "-y", "-f", "rawvideo", "-pix_fmt", "yuv420p", "-s", f"{W}x{H}", "-r", "30", "-i", "-",
                      "-threads", "2", "-preset", "veryfast", "-crf", "18", "-pix_fmt", "yuv420p", out], stdin=subprocess.PIPE)
for _ in range(k): r.stdout.read(size)
pic, n = r.stdout.read(size), 0
while a + n / 30 < b:
    while k + 1 < len(t) and start + t[k + 1] <= a + n / 30:
        new = r.stdout.read(size)
        if len(new) < size: break
        pic, k = new, k + 1
    w.stdin.write(pic); n += 1
w.stdin.close(); w.wait(); r.kill()
print(f"{out}: {n / 30:.1f} s from {a}")

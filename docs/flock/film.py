#!/usr/bin/env python3
"""Cuts the flock's 15 second film from two recordings of scripts/walk/two-flock.sh.

The simulator's recording has no sound, so the track is laid from what the phones logged:
  - the voice is Maya's own playback, sample for sample (voice-A.pcm), at the moments it played;
  - the chirps are the app's (ChirpCore ChirpSound, ported in docs/find-films/song.py), at the
    moments the app started them.
Usage: film.py <dir> <out.mp4> <start A> <start B> <cut>...
  <dir>       A.mp4 B.mp4 sounds-A.txt voice-A.pcm
  <start X>   wall clock (epoch seconds) of recording X's first frame
  <cut>       from:to:caption, wall clock seconds
"""
import importlib.util, math, struct, subprocess, sys, wave
from pathlib import Path
here = Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location("song", here.parent / "find-films" / "song.py")
song = importlib.util.module_from_spec(spec); spec.loader.exec_module(song)
R = song.RATE
d, out, sa, sb = Path(sys.argv[1]), sys.argv[2], float(sys.argv[3]), float(sys.argv[4])
cuts = [(float(a), float(b), c) for a, b, c in (x.split(":", 2) for x in sys.argv[5:])]
FONT = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"

# Everything Maya's phone played, against the wall clock.
events, frames, at = [], [], 0
pcm = (d / "voice-A.pcm").read_bytes() if (d / "voice-A.pcm").exists() else b""
for line in (d / "sounds-A.txt").read_text().splitlines():
    t, what, n = line.split()
    t, n = float(t), int(n)
    if what == "voice":
        frames.append((t, pcm[at:at + n])); at += n
    else:
        leaving = what == "leave"
        events.append((t, [(0.45 if leaving else 0.7) * x for x in song.call(n, 1 if leaving else 2, 0.82 if leaving else 1.0)]))
# A turn's frames play back to back from its first one.
run_t, run = None, []
def close():
    if run:
        up = []
        for i in range(int(len(run) * R / 16000)):
            p = i * 16000 / R; k = int(p); a = run[k]; b = run[min(k + 1, len(run) - 1)]
            up.append((a + (b - a) * (p - k)) / 32768)
        events.append((run_t, up))
last = None
for t, b in frames:
    s = struct.unpack(f"<{len(b) // 2}h", b)
    if last is None or t - last > 0.5:
        close(); run_t, run = t, []
    run += s; last = t
close()

total = sum(b - a for a, b, _ in cuts)
track, base = [0.0] * int(total * R), 0.0
for a, b, _ in cuts:
    for t, s in events:
        for k, x in enumerate(s):
            w = t + k / R
            if a <= w < b:
                i = int((base + w - a) * R)
                if i < len(track): track[i] += x
    base += b - a
wav = d / "track.wav"
with wave.open(str(wav), "wb") as w:
    w.setnchannels(1); w.setsampwidth(2); w.setframerate(R)
    w.writeframes(b"".join(struct.pack("<h", int(max(-1, min(1, x)) * 32767)) for x in track))

# Each cut opens both recordings at its own moment: reading them whole for every cut took many minutes.
f, inputs = [], []
for i, (a, b, cap) in enumerate(cuts):
    for name, n, s in (("A", 0, sa), ("B", 1, sb)):
        inputs += ["-ss", f"{a - s:.3f}", "-t", f"{b - a:.3f}", "-i", d / f"{name}.mp4"]
        f.append(f"[{2 * i + n}:v]setpts=PTS-STARTPTS,fps=30,scale=530:-2[{name}{i}]")
    cap = cap.replace("'", "\u2019").replace(":", "\\:")
    f.append(f"[A{i}][B{i}]hstack,pad=1080:ih+110:10:100:0xDCEFFA,drawtext=fontfile={FONT}:text='{cap}':fontcolor=0x14233F:fontsize=30:x=(w-tw)/2:y=36,setsar=1[c{i}]")
f.append("".join(f"[c{i}]" for i in range(len(cuts))) + f"concat=n={len(cuts)}:v=1[v]")
subprocess.run(["ffmpeg", "-y", "-loglevel", "error", *inputs, "-i", wav, "-filter_complex", ";".join(f),
                "-map", "[v]", "-map", f"{2 * len(cuts)}:a", "-c:v", "libx264", "-crf", "20", "-pix_fmt", "yuv420p", "-c:a", "aac", "-b:a", "160k", "-shortest", out], check=True)
print(f"wrote {out}, {total:.1f} s, {len(events)} sounds")

#!/usr/bin/env python3
"""Find 2.1's warmer song, as the phone plays it: Maya's chirp (Wren) at far off,
20, 10, 5 and 2 meters, six seconds each with a second of quiet between.

A line-for-line port of ChirpCore ChirpSound.samples/call and of
FindBird.song (interval, calls, pitch), with FindCenter's loop timing
(the whole call plays, then `interval` seconds of quiet).
Usage: song.py [out.wav]"""
import math, struct, sys, wave

RATE = 44_100
# FindBird.song: (interval s, calls, pitch), far off to almost there.
BANDS = [("far off", 2.4, 1, 1.0), ("20 m", 1.4, 1, 1.06), ("10 m", 0.8, 2, 1.12),
         ("5 m", 0.35, 2, 1.19), ("2 m", 0.12, 3, 1.26)]

def notes(chirp):
    if chirp == 0:
        return [(3200, 4300, 0.07, 0, 0, 0.045), (3400, 4600, 0.08, 0, 0, 0)]
    if chirp == 1:
        return [(2500, 3300, 0.11, 28, 120, 0), (3300, 2800, 0.12, 28, 120, 0)]
    return [(4700 - i * 150, 4700 - i * 150 - 500, 0.035, 0, 0, 0.022 if i < 4 else 0) for i in range(5)]

def samples(chirp, pitch):
    out, phase = [], 0.0
    for f, t2, secs, vhz, vdep, gap in notes(chirp):
        n = int(secs * RATE)
        for i in range(n):
            t = i / RATE
            p = i / max(1, n - 1)
            hz = pitch * (f + (t2 - f) * p + vdep * math.sin(2 * math.pi * vhz * t))
            phase += 2 * math.pi * hz / RATE
            s = (math.sin(phase) + 0.25 * math.sin(2 * phase)) / 1.25
            out.append(0.7 * math.sin(math.pi * p) * s)
        out += [0.0] * int(gap * RATE)
    return out

def call(chirp, calls, pitch):
    one, gap, out = samples(chirp, pitch), [0.0] * int(0.06 * RATE), []
    for i in range(max(1, calls)):
        out += one + (gap if i < calls - 1 else [])
    return out

def main():
    path = sys.argv[1] if len(sys.argv) > 1 else "find-warmer-song.wav"
    track = [0.0] * int(6 * 5 * RATE + 4 * RATE + RATE)
    at = 0.5
    for name, interval, calls, pitch in BANDS:
        c = [0.7 * x for x in call(2, calls, pitch)]   # player volume 0.7
        t, end = at, at + 6
        while t < end:
            i = int(t * RATE)
            for k, x in enumerate(c):
                if i + k < len(track): track[i + k] += x
            t += len(c) / RATE + interval
        at = end + 1
    with wave.open(path, "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(RATE)
        w.writeframes(b"".join(struct.pack("<h", int(max(-1, min(1, x)) * 32767)) for x in track))
    print("wrote", path, f"{len(track) / RATE:.1f} s:", ", then ".join(b[0] for b in BANDS))

if __name__ == "__main__":
    main()

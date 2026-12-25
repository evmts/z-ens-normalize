#!/usr/bin/env python3
"""Render the captioned, silent videos: python3 render.py [state|product|engineering ...] [--out DIR]"""
import argparse
import subprocess
from pathlib import Path

import scenes
from kit import FPS, H, W, cues

HERE = Path(__file__).resolve().parent


def stamp(t):
    ms = round(t * 1000)
    return f"{ms // 3600000:02}:{ms // 60000 % 60:02}:{ms // 1000 % 60:02}.{ms % 1000:03}"


def write_vtt(name, seq):
    body = "\n\n".join(f"{stamp(a)} --> {stamp(b)}\n{s}" for a, b, s in cues(seq))
    (HERE / "captions" / f"{name}.vtt").write_text(f"WEBVTT\n\n{body}\n", encoding="utf-8")


def frames(seq):
    """Yield (scene, time in scene) for every output frame, on one global clock."""
    total = round(sum(s.dur for s in seq) * FPS)
    start, i = 0.0, 0
    for n in range(total):
        t = n / FPS
        while i + 1 < len(seq) and t >= start + seq[i].dur - 1e-9:
            start += seq[i].dur
            i += 1
        yield seq[i], t - start


def render(name, seq, out):
    path = out / f"{name}.mp4"
    cmd = ["ffmpeg", "-y", "-v", "error", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{W}x{H}", "-r", str(FPS),
           "-i", "-", "-an", "-c:v", "libx264", "-preset", "medium", "-crf", "18", "-pix_fmt", "yuv420p",
           "-threads", "1", "-x264-params", "threads=1", "-movflags", "+faststart", str(path)]
    p = subprocess.Popen(cmd, stdin=subprocess.PIPE)
    for scene, t in frames(seq):
        c = scene.frame(t)
        p.stdin.write(c.im.tobytes())
    p.stdin.close()
    if p.wait():
        raise SystemExit(f"ffmpeg failed for {name}")
    print(path, f"{sum(s.dur for s in seq):.1f}s")


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("names", nargs="*", default=[])
    ap.add_argument("--out", type=Path, default=HERE / "out")
    ap.add_argument("--captions-only", action="store_true")
    args = ap.parse_args()
    args.out.mkdir(parents=True, exist_ok=True)
    for name in args.names or list(scenes.VIDEOS):
        write_vtt(name, scenes.VIDEOS[name])
        if not args.captions_only:
            render(name, scenes.VIDEOS[name], args.out)

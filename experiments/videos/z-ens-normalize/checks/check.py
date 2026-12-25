#!/usr/bin/env python3
"""Check layout, captions, data and (if rendered) the MP4s.

python3 checks/check.py [--out DIR] [--source PATH_TO_REPO_CHECKOUT]
"""
import argparse
import json
import re
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(HERE))
import scenes  # noqa: E402
from kit import CAP_Y, FPS, H, W, cues  # noqa: E402

fails = []


def check(ok, msg):
    print("ok  " if ok else "FAIL", msg)
    if not ok:
        fails.append(msg)


def layout(name, seq):
    """No text outside the margins, under the caption band, or on other text."""
    bad = set()
    for n, s in enumerate(seq):
        for step in range(int(s.dur * 2) + 1):
            boxes = s.frame(min(step / 2, s.dur - 0.01)).boxes
            for i, ((l, t, r, b), text) in enumerate(boxes):
                if l < 60 or t < 20 or r > W - 60 or b > CAP_Y - 6:
                    bad.add(f"scene {n} outside: {text!r}")
                for (l2, t2, r2, b2), other in boxes[i + 1:]:
                    if min(r, r2) - max(l, l2) > 1 and min(b, b2) - max(t, t2) > 1:
                        bad.add(f"scene {n} overlap: {text!r} / {other!r}")
    check(not bad, f"{name}: text inside margins, no overlaps {sorted(bad) or ''}")


def captions(name, seq):
    want, total = cues(seq), sum(s.dur for s in seq)
    stamps = re.findall(r"(\d+):(\d+):([\d.]+) --> (\d+):(\d+):([\d.]+)\n(.+)", (HERE / f"captions/{name}.vtt").read_text(encoding="utf-8"))
    got = [(int(a) * 3600 + int(b) * 60 + float(c), int(d) * 3600 + int(e) * 60 + float(f), s) for a, b, c, d, e, f, s in stamps]
    same = len(got) == len(want) and all(abs(x[0] - y[0]) < .002 and abs(x[1] - y[1]) < .002 and x[2] == y[2] for x, y in zip(got, want))
    check(same, f"{name}: sidecar matches the burned-in captions ({len(got)} cues)")
    gaps = all(abs(a[1] - b[0]) < .002 for a, b in zip(got, got[1:]))
    check(gaps and got[0][0] == 0 and abs(got[-1][1] - total) < .002, f"{name}: captions cover 0 to {total:.2f}s without gaps")
    rate = max(len(s) / (b - a) for a, b, s in got)
    check(rate <= 17, f"{name}: fastest caption {rate:.1f} characters/s")
    check(45 <= total <= 90, f"{name}: planned length {total:.1f}s")


def movie(name, seq, path):
    p = json.loads(subprocess.check_output(["ffprobe", "-v", "error", "-count_frames", "-show_streams", "-show_format", "-of", "json", path]))
    v, total = p["streams"], sum(s.dur for s in seq)
    check(len(v) == 1 and v[0]["codec_type"] == "video", f"{name}.mp4: one video stream, no audio")
    s = v[0]
    check((s["width"], s["height"], s["r_frame_rate"], s["pix_fmt"]) == (W, H, f"{FPS}/1", "yuv420p"), f"{name}.mp4: {s['width']}x{s['height']} {s['r_frame_rate']} {s['codec_name']}")
    check(abs(float(p["format"]["duration"]) - total) < .1 and int(s["nb_read_frames"]) == round(total * FPS), f"{name}.mp4: {float(p['format']['duration']):.2f}s, {s['nb_read_frames']} frames decoded")


def data(source):
    f, t = scenes.F, scenes.TRACE
    x = f["fixtures"]
    check(x["valid"] + x["error"] == x["total"], "facts: fixture split adds up")
    check(t["probe_matches"] and t["normalize"] == "caf\u00e9.eth", "trace: probe equals the real normalize()")
    check("5 cases as expected, no leaks" in scenes.RUN, "product: recorded run succeeded")
    test = (HERE / "data/test-run.txt").read_text()
    check(f"Passed: {x['total']}\n" in test and "Failed: 0\n" in test, "tests: recorded fixture run has no failures")
    if source:
        zig = (source / "src/ensip15/ensip15.zig").read_text(encoding="utf-8").splitlines()
        check(all(zig[n - 1].strip() == s.strip() for n, s in json.loads((HERE / "data/excerpt.json").read_text())), "excerpt: matches source at the cited lines")
        refs = {488: "fn transform(", 559: "fn outputTokenize(", 837: "fn checkValidLabel(", 889: "fn determineGroup(", 1052: "fn utf8ToUtf32(", 1069: "fn utf32ToUtf8("}
        root = (source / "src/root.zig").read_text().splitlines()
        check(all(s in zig[n - 1] for n, s in refs.items()) and "fn shared" in root[158] and "fn normalize" in root[203], "excerpt: cited line numbers are right")
        cases = json.loads((source / "test-data/ensip15-tests.json").read_text(encoding="utf-8"))[1:]
        err = sum(bool(c.get("error")) for c in cases)
        check((len(cases), err) == (x["total"], x["error"]), "facts: fixture counts match the test file")


ap = argparse.ArgumentParser()
ap.add_argument("--out", type=Path, default=HERE / "out")
ap.add_argument("--source", type=Path)
a = ap.parse_args()
data(a.source)
for name, seq in scenes.VIDEOS.items():
    layout(name, seq)
    captions(name, seq)
    if (a.out / f"{name}.mp4").exists():
        movie(name, seq, str(a.out / f"{name}.mp4"))
    else:
        print("skip", f"{name}.mp4 not rendered")
sys.exit(bool(fails))

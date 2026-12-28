# z-ens-normalize videos

Three silent, captioned 1280x720, 24 fps videos about `evmts/z-ens-normalize` at
`2c1c284c753ffbe874ecbb48eb54ac7e81a8616b`: `state`, `product` and `engineering`.

## Render and check

```sh
python3 render.py                 # all three, into out/
python3 render.py state           # one
python3 checks/check.py --source /path/to/z-ens-normalize   # --source is optional
```

`render.py` rewrites `captions/*.vtt` from the same list it burns into the picture.
The checks cover text bounds and overlaps, caption timing, recorded data, source line
numbers and, once rendered, each MP4's streams, size, frame count and duration.

Needs Python 3, Pillow and ffmpeg with libx264 (used: Python 3.13.18, Pillow 13.0.0, ffmpeg 6.1.1),
plus Inter and JetBrains Mono, or DejaVu as a fallback. Rerun the checks if you use the
fallback, because text widths change.

## Files

- `kit.py` drawing and caption timing; `scenes.py` all scenes and captions
- `example/` the tutorial program shown in the product video
- `trace/` prints the values shown in the engineering video
- `data/` figures and captured output; `CITATIONS.md` where each came from

## Refresh the recorded data (zig 0.16.0)

```sh
(cd example && zig build run) 2> data/product-run.txt
(cd trace && zig build run) 2> data/trace.json
# in a z-ens-normalize checkout:
zig build bench -Doptimize=ReleaseFast 2> bench.txt     # copy to data/bench.txt
zig build test -Doptimize=ReleaseSafe --summary all
```

Figures in `data/facts.json` are a dated snapshot; update them and `CITATIONS.md` together.
If you move to another commit, update `data/excerpt.json` and the line numbers too;
`checks/check.py --source` reports any that no longer match.

Generated and not part of the source: `out/`, `__pycache__/`, `.zig-cache/`, `zig-pkg/`.

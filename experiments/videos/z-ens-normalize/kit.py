"""Drawing kit: palette, fonts, timing and bounds-tracked text. Original work."""
from functools import lru_cache
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

W, H, FPS = 1280, 720, 24
SAFE_X, CAP_Y = 64, 624  # content stays inside SAFE_X margins and above CAP_Y
BG, PANEL, LINE = "#191919", "#242424", "#4a4a4a"
INK, MUTE = "#efefef", "#a8a8a8"
BLUE, ORANGE, AQUA, GOOD, BAD = "#338ced", "#e76624", "#00a888", "#0aac23", "#ec5a5b"

FONTS = {
    "sans": ["opentype/inter/Inter-Regular.otf", "truetype/dejavu/DejaVuSans.ttf"],
    "bold": ["opentype/inter/Inter-SemiBold.otf", "truetype/dejavu/DejaVuSans-Bold.ttf"],
    "mono": ["truetype/jetbrains-mono/JetBrainsMono-Regular.ttf", "truetype/dejavu/DejaVuSansMono.ttf"],
    "monob": ["truetype/jetbrains-mono/JetBrainsMono-Bold.ttf", "truetype/dejavu/DejaVuSansMono-Bold.ttf"],
}


@lru_cache(None)
def font(face, size):
    for rel in FONTS[face]:
        path = Path("/usr/share/fonts") / rel
        if path.exists():
            # Basic layout keeps one glyph per character in code (no ligatures).
            return ImageFont.truetype(str(path), size, layout_engine=ImageFont.Layout.BASIC)
    raise SystemExit(f"no font for {face}; install Inter/JetBrains Mono or DejaVu")


@lru_cache(None)
def width(s, face, size):
    return font(face, size).getlength(s)


def ease(x):
    x = max(0.0, min(1.0, x))
    return 1 - (1 - x) ** 3


@lru_cache(4096)
def _mix(a, b, k):
    pa, pb = (tuple(int(c[i:i + 2], 16) for i in (1, 3, 5)) for c in (a, b))
    return "#%02x%02x%02x" % tuple(round(x + (y - x) * k) for x, y in zip(pa, pb))


def mix(a, b, k):
    return _mix(a, b, round(k, 2))


class Canvas:
    """One frame. `t` is seconds into the scene; `at` is when an element appears."""

    def __init__(self, t):
        self.t = t
        self.im = Image.new("RGB", (W, H), BG)
        self.d = ImageDraw.Draw(self.im)
        self.boxes = []  # (bbox, string) for the clipping and overlap checks

    def k(self, at, dur=0.5):
        return ease((self.t - at) / dur)

    def text(self, x, y, s, size=24, color=INK, face="sans", at=0, anchor="la", on=BG):
        k = self.k(at)
        if k <= 0 or not s:
            return
        f = font(face, size)
        self.d.text((x, y), s, font=f, fill=mix(on, color, k), anchor=anchor)
        self.boxes.append((self.d.textbbox((x, y), s, font=f, anchor=anchor), s))

    def box(self, x, y, w, h, fill=PANEL, outline=None, at=0, r=8, width=2):
        k = self.k(at)
        if k > 0:
            self.d.rounded_rectangle((x, y, x + w, y + h), r, fill=mix(BG, fill, k),
                                     outline=mix(BG, outline, k) if outline else None, width=width)

    def arrow(self, x1, y1, x2, y2, color=MUTE, at=0, dur=0.5):
        """Straight horizontal or vertical arrow that grows toward its head."""
        k = self.k(at, dur)
        if k <= 0:
            return
        x, y = x1 + (x2 - x1) * k, y1 + (y2 - y1) * k
        self.d.line((x1, y1, x, y), fill=color, width=3)
        sx, sy = (x2 > x1) - (x2 < x1), (y2 > y1) - (y2 < y1)
        self.d.polygon([(x + sx * 2, y + sy * 2), (x - sx * 11 - sy * 7, y - sy * 11 - sx * 7),
                        (x - sx * 11 + sy * 7, y - sy * 11 + sx * 7)], fill=color)

    def bar(self, x, y, w, h, color, at=0):
        """Horizontal bar growing from its baseline."""
        w = w * self.k(at, 0.9)
        if w >= 1:
            self.d.rounded_rectangle((x, y, x + w, y + h), min(4, w / 2), fill=color)
            if w > 8:
                self.d.rectangle((x, y, x + 4, y + h), fill=color)

    def title(self, s, sub=None):
        self.text(SAFE_X, 44, s, 38, face="bold")
        if sub:
            self.text(SAFE_X, 96, sub, 22, MUTE, at=0.2)

    def code(self, x, y, lines, at=0, size=20, lead=30, hot=(), start=None, w=None, step=0.0):
        """Code panel. `start` shows real line numbers; `hot` = [(index, time)] highlights."""
        w = w or W - 2 * SAFE_X
        self.box(x, y, w, lead * len(lines) + 28, at=at)
        for i, s in enumerate(lines):
            ty, la = y + 14 + i * lead, at + 0.15 + i * step
            on = PANEL
            for hi, ht in hot:
                if hi == i and self.t >= ht:
                    on = mix(PANEL, "#0f4a96", self.k(ht))
                    self.d.rectangle((x + 6, ty - 2, x + w - 6, ty + lead - 4), fill=on)
            tx = x + 18
            if start is not None:
                self.text(tx, ty, f"{start + i:>4}", size, "#8c8c8c", "mono", la, on=on)
                tx += int(width("0", "mono", size) * 6)
            body = s.lstrip(" ")
            tx += width("0", "mono", size) * (len(s) - len(body))
            code, sep, note = body.partition("//")
            if sep and not code.endswith(":"):
                self.text(tx, ty, code.rstrip(), size, INK, "mono", la, on=on)
                self.text(tx + width("0", "mono", size) * len(code), ty, sep + note, size, MUTE, "mono", la, on=on)
            else:
                self.text(tx, ty, body, size, INK, "mono", la, on=on)

    def source(self, s, at=0.4):
        self.text(SAFE_X, 588, s, 17, MUTE, at=at)

    def caption(self, s):
        self.d.rectangle((0, CAP_Y, W, H), fill="#0d0d0d")
        lines = wrap(s, 26, W - 160)
        assert len(lines) <= 2, f"caption too long: {s}"
        y = CAP_Y + (H - CAP_Y) / 2 - 17 * (len(lines) - 1)
        for i, ln in enumerate(lines):
            self.d.text((W / 2, y + i * 34), ln, font=font("sans", 26), fill="#ffffff", anchor="mm")


def wrap(s, size, maxw):
    lines, cur = [], ""
    for word in s.split():
        trial = f"{cur} {word}".strip()
        if width(trial, "sans", size) > maxw:
            lines.append(cur)
            cur = word
        else:
            cur = trial
    return lines + [cur]


class Scene:
    """draw(canvas) plus captions; each caption is held long enough to read."""

    def __init__(self, draw, *captions):
        self.draw, self.captions = draw, captions
        self.durs = [max(3.2, round(len(c) / 16.5 + 0.9, 2)) for c in captions]
        self.dur = sum(self.durs)

    def frame(self, t):
        c = Canvas(t)
        self.draw(c)
        acc = 0
        for text, d in zip(self.captions, self.durs):
            acc += d
            if t < acc or text is self.captions[-1]:
                c.caption(text)
                break
        return c


def cues(scenes):
    t, out = 0.0, []
    for s in scenes:
        for text, d in zip(s.captions, s.durs):
            out.append((t, t + d, text))
            t += d
    return out

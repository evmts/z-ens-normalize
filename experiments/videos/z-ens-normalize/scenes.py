"""Scene source for the three videos. Every number comes from data/."""
import json
import re
from pathlib import Path

from kit import (AQUA, BAD, BG, BLUE, GOOD, INK, LINE, MUTE, ORANGE, PANEL, SAFE_X, Scene, width)

DATA = Path(__file__).resolve().parent / "data"
F = json.loads((DATA / "facts.json").read_text())
TRACE = json.loads((DATA / "trace.json").read_text())
RUN = (DATA / "product-run.txt").read_text(encoding="utf-8").splitlines()
BENCH = [(m[1], float(m[2])) for m in re.finditer(r"^(\S+/\S+)\s+p50=\s*([\d.]+)", (DATA / "bench.txt").read_text(), re.M)]
FX, SNAP = F["fixtures"], F["snapshots"]
SHA = F["repo_sha"][:7]
X = SAFE_X


def opening(kicker, title, sub):
    def draw(c):
        c.text(X, 150, kicker, 24, BLUE, "bold")
        c.text(X, 200, "z-ens-normalize", 68, face="bold", at=0.2)
        for i, s in enumerate(title):
            c.text(X, 304 + i * 46, s, 34, at=0.6)
        c.box(X, 420, 72, 5, BLUE, at=1.0, r=2)
        c.text(X, 450, sub, 22, MUTE, at=1.0)
    return draw


# ---------------------------------------------------------------- State
def st_conform(c):
    c.title("Same tests as the reference", "Official ENSIP-15 cases in test-data/ensip15-tests.json")
    c.text(X, 160, f"{FX['total']:,}", 84, face="bold", at=0.2)
    c.text(X + 330, 210, "names, each with one required answer", 26, MUTE, at=0.4)
    full, y = 1152, 296
    a = full * FX["valid"] / FX["total"]
    c.bar(X, y, a - 2, 64, BLUE, 0.6)
    c.bar(X + a, y, full - a, 64, ORANGE, 1.0)
    c.text(X, y + 80, f"{FX['valid']:,} must normalize", 26, at=1.0)
    c.text(X + a, y + 80, f"{FX['error']:,} must be rejected", 26, at=1.4)
    c.text(X, 452, "Fixture file is byte-identical in this repo and in adraffy/ens-normalize.js", 24, at=4.6)
    c.text(X, 492, f"Our run at {SHA}: every case passed, 0 failures", 24, at=8.6)
    c.source(f"Sources: repo {SHA} (18 Dec 2026); ens-normalize.js 0ac72cf (8 Dec 2026); local zig 0.16.0 run, 25 Dec 2026")


def st_users(c):
    c.title("One confirmed downstream user", "evmts/voltaire, a sibling project in the same organization")
    for y, name, dep, note, col, at in (
            (170, "Voltaire, Zig package", "z-ens-normalize", "pinned to commit 13d4a04 (24 Nov 2026)", BLUE, 0.4),
            (340, "Voltaire, TypeScript package", "@adraffy/ens-normalize", "the JavaScript reference library", ORANGE, 4.4)):
        c.box(X, y, 440, 110, at=at)
        c.text(X + 24, y + 38, name, 26, face="bold", at=at, on=PANEL)
        c.arrow(X + 456, y + 55, X + 620, y + 55, col, at + 0.4)
        c.box(X + 640, y, 512, 110, outline=col, at=at + 0.8)
        c.text(X + 664, y + 22, dep, 26, face="bold", at=at + 0.8, on=PANEL)
        c.text(X + 664, y + 64, note, 20, MUTE, at=at + 0.8, on=PANEL)
    c.text(X, 490, f"@tevm/voltaire on npm: {F['npm_voltaire']['monthly']:,} downloads a month. Not z-ens-normalize usage.", 24, at=8.8)
    c.source("Sources: voltaire 2337cfa build.zig.zon:53 and Ens/wasm.mdx (19 Dec 2026); npm registry search, 25 Dec 2026")


def st_ports(c):
    c.title("The field: one standard, many languages", "ENSIP-15 libraries and what their registries report")
    cols = (X + 20, X + 190, X + 590)
    for x, s in zip(cols, ("Language", "Package", "Registry figure")):
        c.text(x, 146, s, 20, MUTE)
    rows = [
        ("JavaScript", "@adraffy/ens-normalize", f"{F['npm_js']['monthly'] / 1e6:.1f} million downloads a month"),
        ("Rust", "ens-normalize-rs", f"{F['crates']['total']:,} downloads, all time"),
        ("Python", "ens-normalize", "Downloads unavailable (PyPI reports none)"),
        ("Go", "go-ens-normalize", "Downloads unavailable (Go proxy)"),
        ("Zig", "z-ens-normalize", "Downloads unavailable (no Zig registry)"),
    ]
    for i, r in enumerate(rows):
        y, at = 180 + i * 62, 0.3 + i * 0.35
        us = r[0] == "Zig"
        c.box(X, y, 1152, 54, outline=BLUE if us else None, at=at)
        for x, s in zip(cols, r):
            c.text(x, y + 14, s, 22, MUTE if "unavailable" in s else INK, "bold" if us and x == cols[1] else "sans", at, on=PANEL)
    c.text(X, 508, "ethers 6.18.0 depends on the JavaScript library directly; viem 2.58.15 does through ox.", 22, at=5.2)
    c.text(X, 540, "Different counters and time windows: do not add or rank them.", 22, MUTE, at=5.6)
    c.source("Sources: registry.npmjs.org, crates.io API, pypi.org JSON, proxy.golang.org, all read 25 Dec 2026")


def st_growth(c):
    old, new = SNAP["13d4a04"], SNAP["2c1c284"]
    c.title("What grew in 24 days: verification", "Lines of code in two dated snapshots")
    c.box(X, 142, 18, 18, "#6b6b6b", r=3)
    c.text(X + 28, 138, "24 Nov 2026 (13d4a04, Voltaire's pin)", 20)
    c.box(X + 440, 142, 18, 18, BLUE, r=3)
    c.text(X + 468, 138, f"18 Dec 2026 ({SHA}, main)", 20)
    scale = 840 / 4000
    for i, (key, lab) in enumerate((("src_zig", "Library (Zig)"), ("tests", "Tests"), ("lean", "Proofs (Lean 4)"))):
        y, at = 196 + i * 116, 0.6 + i * 0.5
        c.text(X, y + 24, lab, 24, at=at)
        for j, (v, col) in enumerate(((old[key], "#6b6b6b"), (new[key], BLUE))):
            c.bar(X + 210, y + j * 40, v * scale, 38, col, at + j * 0.3)
            c.text(X + 222 + v * scale, y + j * 40 + 5, f"{v:,}", 22, at=at + 0.6 + j * 0.3)
    c.d.line((X + 208, 190, X + 208, 512), fill=LINE, width=2)
    c.source("Source: line counts of src/*.zig, tests/* and formal/*.lean in the GitHub archives of both commits")


def st_unknown(c):
    c.title("What we could not measure", "Shown as unavailable, not estimated")
    why = ("GitHub's API refused this session", "GitHub's API refused this session", "Zig packages are fetched by URL, with no public counter", "No primary source found")
    for i, (s, w) in enumerate(zip(F["unavailable"], why)):
        y, at = 160 + i * 98, 0.3 + i * 0.4
        c.box(X, y, 1152, 82, at=at)
        c.text(X + 24, y + 26, s, 24, face="bold", at=at, on=PANEL)
        c.text(X + 530, y + 14, "Unavailable", 22, ORANGE, "bold", at, on=PANEL)
        c.text(X + 530, y + 45, w, 19, MUTE, at=at, on=PANEL)
    c.source("Checked 25 Dec 2026")


def closing(lines, src):
    def draw(c):
        c.title(lines[0])
        for i, (head, body) in enumerate(lines[1:]):
            y, at = 150 + i * 134, 0.3 + i * 0.9
            c.box(X, y, 6, 96, BLUE, at=at, r=2)
            c.text(X + 28, y + 8, head, 30, face="bold", at=at)
            c.text(X + 28, y + 54, body, 23, MUTE, at=at)
        c.source(src)
    return draw


STATE = [
    Scene(opening("STATE OF THE PROJECT", ["A Zig library that turns any spelling of an ENS name", "into the one spelling every app must agree on"], "Facts as of 25 December 2026"),
          "z-ens-normalize cleans up Ethereum Name Service names, in Zig.",
          "How well tested is it, who uses it, and what else is out there?"),
    Scene(st_conform,
          "ENSIP-15 is the naming standard. It ships 38,613 test names.",
          "This repo carries the same test file as the JavaScript reference library.",
          "We ran the full suite on the current main commit. Every case passed."),
    Scene(st_users,
          "We confirmed one user: Voltaire, whose Zig package pins this library.",
          "Voltaire's TypeScript package uses the JavaScript library instead.",
          "So Voltaire's npm downloads say nothing about use of this code."),
    Scene(st_ports,
          "The JavaScript reference library has 37.3 million npm downloads a month.",
          "Ethereum toolkits such as ethers and viem pull it in.",
          "The reference project's README lists z-ens-normalize as the Zig option."),
    Scene(st_growth,
          "Recent growth went into checking the code, not enlarging it.",
          "Tests grew by half, and 923 lines of formal proofs were added.",
          "The library itself grew by only 64 lines."),
    Scene(st_unknown,
          "Some adoption figures have no source we could read, so we leave them blank.",
          "Stars, CI results, downloads and user numbers are all marked unavailable."),
    Scene(closing(["Where it stands",
                   ("Correctness: strong evidence", "38,613 official names pass, on the same data as the reference."),
                   ("Adoption: early", "One confirmed downstream project, from the same organization."),
                   ("Next useful signal", "A user outside evmts, or Voltaire moving its pin to current main.")],
                  "Full citations: CITATIONS.md in this bundle"),
          "Strong evidence that it is correct. Early evidence that it is used.",
          "The next useful sign would be a user outside its own organization."),
]


# ---------------------------------------------------------------- Product
def pr_problem(c):
    c.title("Two spellings that look the same", "Both read as café.eth on screen, but the bytes differ")
    rows = (("typed with a combining accent", "cafe\u0301.eth", BAD, 0.4), ("typed with a single é", "caf\u00e9.eth", GOOD, 1.0))
    for i, (lab, s, col, at) in enumerate(rows):
        y = 160 + i * 178
        c.box(X, y, 1152, 156, at=at)
        c.text(X + 24, y + 16, lab, 21, MUTE, at=at, on=PANEL)
        c.text(X + 24, y + 64, s.replace("e\u0301", "\u00e9"), 42, face="bold", at=at, on=PANEL)
        x = X + 330
        for b in s.encode():
            hot = b > 127 or (i == 0 and s.encode().index(0xCC) - 1 == (x - X - 330) // 66)
            c.box(x, y + 60, 60, 52, BG, col if hot else LINE, at=at + 0.3)
            c.text(x + 30, y + 86, f"{b:02x}", 24, INK, "mono", at + 0.3, "mm")
            x += 66
    c.text(X, 530, "ENS looks names up by hash. Different bytes mean a different name.", 25, at=4.2)


def pr_dep(c):
    zon = (DATA.parent / "example/build.zig.zon").read_text().splitlines()
    i = next(n for n, s in enumerate(zon) if ".z_ens_normalize" in s)
    c.title("1. Add the library", "example/build.zig.zon")
    url = re.search(r'"(.*/)(\w{40})(.*)"', zon[i + 1])
    digest = re.search(r'"(.*)"', zon[i + 2])[1]
    c.code(X, 140, ["zig fetch --save=z_ens_normalize \\", f"  {url[1]}", f"  {url[2]}{url[3]}"], size=21)
    c.text(X, 282, "It adds this entry, with the commit in the URL and a hash of the contents:", 23, MUTE, at=3.4)
    c.code(X, 320, [".z_ens_normalize = .{", f'    .url = ".../archive/{url[2]}{url[3]}",', f'    .hash = "{digest}",', "},"], at=3.6, size=19, hot=((2, 5.0),))
    c.text(X, 492, "In our sandbox the direct download was cut off. We ran zig fetch on the same", 21, MUTE, at=8.0)
    c.text(X, 522, "commit's archive instead, then wrote the entry by hand with the hash it printed.", 21, MUTE, at=8.0)
    c.source(f"zig 0.16.0; z-ens-normalize {SHA}")


def pr_build(c):
    src = (DATA.parent / "example/build.zig").read_text().splitlines()
    i = next(n for n, s in enumerate(src) if "b.dependency" in s)
    j = next(n for n, s in enumerate(src) if "addImport" in s)
    c.title("2. Import it in build.zig", "Two statements connect the package to your program")
    c.code(X, 150, [s[4:] for s in src[i:i + 4]], start=i + 1, size=21, lead=34)
    c.code(X, 352, [src[j][4:]], start=j + 1, at=2.6, size=21, lead=34)
    c.text(X, 440, "The name in quotes is what @import uses in the next step.", 24, MUTE, at=3.4)
    c.source("example/build.zig in this bundle")


def pr_code(c):
    src = (DATA.parent / "example/src/main.zig").read_text().splitlines()
    i = next(n for n, s in enumerate(src) if "for (cases)" in s)
    c.title("3. Call normalize", "You pass an allocator and a name. You get new bytes, or a named error.")
    c.code(X, 140, [s[4:] for s in src[i:i + 13]], start=i + 1, size=18, lead=31,
           hot=((1, 1.5), (2, 5.2), (10, 9.4)))
    c.source("example/src/main.zig in this bundle")


def pr_run(c):
    c.title("4. Run it", "Real output from our run, 25 Dec 2026")
    c.box(X, 150, 1152, 380, "#0d0d0d", LINE)
    cmd = "$ zig build run"
    c.text(X + 28, 176, cmd[:max(0, int((c.t - 0.4) * 14))], 24, INK, "mono", on="#0d0d0d")
    for i, s in enumerate(RUN):
        tag, at = s[:4], 2.2 + i * 0.55
        y = 232 + i * 46
        col = GOOD if tag == "ok  " else ORANGE if tag == "deny" else INK
        s = s.replace("e\u0301", "\u00e9")
        if tag in ("ok  ", "deny"):
            c.text(X + 28, y, tag.strip(), 24, col, "monob", at, on="#0d0d0d")
            s = s[5:]
            c.text(X + 116, y, s, 24, INK, "mono", at, on="#0d0d0d")
        else:
            c.text(X + 28, y, s, 24, INK, "monob", at, on="#0d0d0d")
    c.source("data/product-run.txt; zig 0.16.0, Debug build. The accent is drawn combined here.")


def pr_check(c):
    c.title("5. How to tell it worked", "The program checks these itself and fails if one is wrong")
    items = (("Right bytes", "Nick.ETH becomes nick.eth, compared byte for byte"),
             ("Stable", "Normalizing the result again changes nothing"),
             ("Bad names refused", "a..eth gives EmptyLabel, not a cleaned-up guess"),
             ("Memory returned", "The debug allocator reports no leaks"))
    for i, (h, b) in enumerate(items):
        y, at = 150 + i * 102, 0.4 + i * 1.3
        c.box(X, y, 1152, 86, at=at)
        k = c.k(at + 0.3)
        if k > 0:
            c.d.line([(X + 30, y + 44), (X + 42, y + 56), (X + 42 + 22 * k, y + 56 - 28 * k)], fill=GOOD, width=5)
        c.text(X + 90, y + 28, h, 26, face="bold", at=at, on=PANEL)
        c.text(X + 390, y + 30, b, 23, MUTE, at=at, on=PANEL)


def pr_beauty(c):
    c.title("Two outputs, two jobs", "Never hash the display form")
    for x, h, fn, out, use, col, at in (
            (X, "For lookups", 'normalize("Nick.ETH")', "nick.eth", "Hash it, store it, compare it", BLUE, 0.3),
            (X + 588, "For people", 'beautify("\u03be.eth")', "\u039e.eth", "Show it on screen", AQUA, 3.6)):
        c.box(x, 160, 564, 330, outline=col, at=at)
        c.text(x + 30, 184, h, 24, MUTE, at=at, on=PANEL)
        c.text(x + 30, 232, fn, 26, INK, "mono", at, on=PANEL)
        c.arrow(x + 60, 282, x + 60, 330, col, at + 0.5)
        c.text(x + 30, 350, out, 48, face="bold", at=at + 0.9, on=PANEL)
        c.text(x + 30, 430, use, 24, at=at + 0.9, on=PANEL)
    c.source(f"Output of examples/example.zig at {SHA}; checked by zig build skill, 25 Dec 2026")


PRODUCT = [
    Scene(opening("TUTORIAL", ["Clean up an ENS name from your own Zig program,", "and prove that it worked"], "The project supports Zig 0.15.1 and later. We ran 0.16.0."),
          "Let's normalize an ENS name in a small Zig program."),
    Scene(pr_problem,
          "These two names look alike, but one stores its accent separately.",
          "ENS hashes the bytes, so an app must pick one spelling first."),
    Scene(pr_dep,
          "Fetch the library at an exact commit.",
          "Zig records the address and a content hash, so the code cannot change silently.",
          "Our sandbox cut off the direct download, so we used the same commit's archive."),
    Scene(pr_build,
          "In build.zig, load the dependency.",
          "Then make it available to your program under a name you choose."),
    Scene(pr_code,
          "Call normalize with an allocator and the name.",
          "On success you own the returned bytes, so free them when done.",
          "On failure you get a specific error and nothing to free."),
    Scene(pr_run,
          "Run it. Two names normalize, and three bad names are refused.",
          "Each refusal says which rule was broken."),
    Scene(pr_check,
          "Don't trust the printout alone. The program tests its own results.",
          "It exits with an error if any of these four checks fails."),
    Scene(pr_beauty,
          "Use normalize for anything you hash, store or compare.",
          "Use beautify only for display. Here it swaps in the capital Greek Xi."),
]


# ---------------------------------------------------------------- Engineering
L0 = TRACE["labels"][0]


def cp_cell(c, x, y, cp, col=LINE, at=0, w=104):
    n = int(cp[2:], 16)
    c.box(x, y, w, 96, PANEL, col, at=at)
    if n == 0x301:
        # Draw the combining acute on a dotted circle, as Unicode charts do.
        c.text(x + w / 2, y + 36, "\u25cc", 34, MUTE, "mono", at, "mm", on=PANEL)
        if c.k(at) > 0:
            c.d.line((x + w / 2 - 3, y + 18, x + w / 2 + 6, y + 8), fill=INK, width=4)
    else:
        c.text(x + w / 2, y + 36, chr(n), 38, INK, "monob", at, "mm", on=PANEL)
    c.text(x + w / 2, y + 78, cp, 17, MUTE, "mono", at, "mm", on=PANEL)


def en_map(c):
    c.title("The route through the source", f'normalize("Cafe\u00b4.ETH"), line numbers at {SHA}')
    steps = (("normalize", "root.zig:204", "public entry"), ("shared", "root.zig:159", "tables, loaded once"),
             ("transform", "ensip15.zig:488", "runs the pipeline"))
    for i, (n, f, note) in enumerate(steps):
        x, at = X + i * 400, 0.3 + i * 0.7
        c.box(x, 146, 352, 112, outline=BLUE if i == 2 else None, at=at)
        c.text(x + 20, 158, n, 24, INK, "monob", at, on=PANEL)
        c.text(x + 20, 192, f, 18, MUTE, "mono", at, on=PANEL)
        c.text(x + 20, 222, note, 20, MUTE, at=at, on=PANEL)
        if i < 2:
            c.arrow(x + 356, 202, x + 394, 202, at=at + 0.4)
    c.text(X, 300, "transform repeats these steps for each label between the dots", 23, MUTE, at=4.4)
    inner = (("utf8ToUtf32", "line 1052", "bytes to", "code points"), ("outputTokenize", "line 559", "map, find emoji,", "compose"),
             ("checkValidLabel", "line 837", "apply the", "naming rules"), ("utf32ToUtf8", "line 1069", "back to bytes", ""))
    for i, (n, f, a, b) in enumerate(inner):
        x, at = X + i * 294, 4.6 + i * 0.6
        c.box(x, 344, 270, 158, at=at)
        c.text(x + 16, 358, n, 22, INK, "monob", at, on=PANEL)
        c.text(x + 16, 392, f, 18, MUTE, "mono", at, on=PANEL)
        c.text(x + 16, 428, a, 20, MUTE, at=at, on=PANEL)
        c.text(x + 16, 456, b, 20, MUTE, at=at, on=PANEL)
        if i < 3:
            c.arrow(x + 272, 423, x + 291, 423, at=at + 0.4)
    c.text(X, 530, "Then utils.join puts the dots back.", 23, at=8.2)
    c.source(f"src/root.zig and src/ensip15/ensip15.zig at {SHA}")


def en_code(c):
    c.title("The loop at the center", "src/ensip15/ensip15.zig, selected lines, original line numbers")
    rows = json.loads((DATA / "excerpt.json").read_text())
    c.box(X, 146, 1152, 372)
    for i, (n, s) in enumerate(rows):
        y, on = 166 + i * 40, PANEL
        for idx, ht in ((1, 3.6), (6, 8.2)):
            if idx == i and c.t >= ht:
                on = "#0f3158"
                c.d.rectangle((X + 6, y - 5, X + 1146, y + 31), fill=on)
        c.text(X + 18, y, f"{n}", 20, "#8c8c8c", "mono", 0.2, on=on)
        c.text(X + 80 + (len(s) - len(s.lstrip())) * 12, y, s.lstrip(), 20, INK, "mono", 0.2, on=on)
    c.source(f"Real project code at {SHA}")


def en_tokens(c):
    c.title("Label one: five code points become four", "outputTokenize, ensip15.zig:559, then nf.nfc")
    rows = [("input", [s["cp"] for s in L0["steps"]]), ("mapped", L0["buf"]), ("composed", L0["nfc"])]
    for r, (lab, cps) in enumerate(rows):
        y, at = 146 + r * 146, (0.3, 3.8, 7.6)[r]
        c.text(X, y + 32, lab, 25, MUTE, at=at)
        for i, cp in enumerate(cps):
            changed = (r == 1 and i == 0) or (r == 2 and i == len(cps) - 1)
            src = (r == 0 and i == 0 and c.t > 3.8) or (r == 1 and i >= 3 and c.t > 7.6)
            cp_cell(c, X + 170 + i * 126, y, cp, AQUA if changed else ORANGE if src else LINE, at + i * 0.08)
        if r:
            c.arrow(X + 222 + (0 if r == 1 else 378), y - 44, X + 222 + (0 if r == 1 else 378), y - 8, AQUA, at)
    c.text(X + 830, 304, "mapping table:", 22, MUTE, at=3.8)
    c.text(X + 830, 334, "C becomes c", 25, at=3.8)
    c.text(X + 830, 450, "NFC composition:", 22, MUTE, at=7.6)
    c.text(X + 830, 480, "e + accent becomes é", 25, at=7.6)
    c.source("Values from trace/ (data/trace.json), read out of the library's own tables on 25 Dec 2026")


def en_groups(c):
    rows = L0["groups"]
    total = TRACE["group_count"]
    c.title("Which writing system is this?", "determineGroup, ensip15.zig:889. Script groups still possible after each letter")
    scale = 760 / total
    data = [("start", total)] + [(chr(int(g["cp"][2:], 16)), g["left"]) for g in rows]
    for i, (lab, v) in enumerate(data):
        y, at = 150 + i * 72, 0.3 + i * 0.7
        c.text(X + 90, y + 10, lab, 27, INK, "monob" if i else "sans", at, "ra")
        c.bar(X + 110, y, v * scale, 48, BLUE, at)
        c.text(X + 124 + v * scale, y + 9, f"{v}" + (f"  {rows[-1]['first']}" if v == 1 else ""), 25, at=at + 0.5)
    c.d.line((X + 108, 144, X + 108, 144 + 72 * len(data)), fill=LINE, width=2)
    c.source("Values from trace/ (data/trace.json). If no group survives, the name is rejected.")


def en_lanes(c):
    c.title("Label two takes the short route", "checkValidLabel, ensip15.zig:837")
    lanes = ((160, "caf\u00e9", ("has non-ASCII", "marks + joiners", "script group", "look-alikes"), BLUE, 0.3),
             (360, "eth", ("all ASCII", "hyphen check"), AQUA, 4.6))
    for y, lab, st, col, at in lanes:
        c.box(X, y, 170, 110, outline=col, at=at)
        c.text(X + 85, y + 55, lab, 34, INK, "monob", at, "mm", on=PANEL)
        for i, s in enumerate(st):
            x, a = X + 214 + i * 238, at + 0.5 + i * 0.5
            c.arrow(x - 40, y + 55, x - 6, y + 55, col, a)
            c.box(x, y, 194, 110, at=a + 0.2)
            c.text(x + 97, y + 55, s, 21, INK, at=a + 0.2, anchor="mm", on=PANEL)
        c.text(X, y + 126, "valid", 24, col, "bold", at + 0.8 + len(st) * 0.5)
    c.text(X + 690, 395, "Pure ASCII cannot mix scripts, so the", 23, MUTE, at=6.4)
    c.text(X + 690, 427, "costly checks are skipped.", 23, MUTE, at=6.4)
    c.source("The empty-label and underscore checks run first for both labels.")


def en_bench(c):
    want = [("normalize/ascii-short", "Nick.ETH"), ("normalize/ascii-multilabel", "4 ASCII labels"),
            ("normalize/unicode-combining", "Our request: café.eth"), ("normalize/emoji-mixed", "Emoji and letters"),
            ("normalize/invalid-ext", "Rejected: ab--invalid.eth")]
    b = dict(BENCH)
    c.title("What the long route costs", "Median time per call, warm, in microseconds")
    top = max(b[k] for k, _ in want)
    for i, (k, lab) in enumerate(want):
        y, at = 150 + i * 76, 0.3 + i * 0.35
        c.text(X, y + 11, lab, 23, at=at)
        w = b[k] / top * 700
        c.bar(X + 330, y, w, 48, BLUE if "combining" in k else "#6b6b6b", at)
        c.text(X + 344 + w, y + 9, f"{b[k] / 1000:.2f}", 25, at=at + 0.5)
    c.d.line((X + 328, 144, X + 328, 526), fill=LINE, width=2)
    c.text(X, 546, "One run on a busy shared machine: compare the shapes, not the absolute times.", 21, MUTE, at=1.5)
    c.source("zig build bench -Doptimize=ReleaseFast, zig 0.16.0, 25 Dec 2026 (data/bench.txt)")


def _bench_line():
    b = dict(BENCH)
    r = b["normalize/unicode-combining"] / b["normalize/ascii-short"]
    return f"Our accented name takes about {r:.1f} times as long as plain Nick.ETH."


def _group_line():
    g = L0["groups"]
    return (f"The letter c leaves {g[0]['left']} of {TRACE['group_count']} groups. The accented "
            f"{chr(int(g[-1]['cp'][2:], 16))} leaves only {g[-1]['first']}.")


ENGINEERING = [
    Scene(opening("ENGINEERING", ["Follow one name through the code:", "Cafe\u00b4.ETH goes in, caf\u00e9.eth comes out"], f"Source at commit {SHA}, 18 December 2026"),
          "Let's follow one request, a name with a separate accent, through the source."),
    Scene(en_map,
          "The public function borrows one shared set of tables, then calls transform.",
          "Transform splits the name at its dots and runs four steps on each label."),
    Scene(en_code,
          "Here is that loop in the real source.",
          "Scratch memory comes from an arena that is reset after every label.",
          "Only the final bytes use the caller's allocator, so one free is enough."),
    Scene(en_tokens,
          "The first label arrives as five code points.",
          "A lookup table maps the capital C to lowercase.",
          "Then Unicode composition joins the e and its accent into one character."),
    Scene(en_groups,
          "Next, the validator works out which script the label is written in.",
          _group_line()),
    Scene(en_lanes,
          "The accented label goes through every rule, including look-alike detection.",
          "The label eth is plain ASCII, so it returns early."),
    Scene(en_bench, _bench_line(),
          "Plain ASCII names skip composition and the script checks. This one cannot."),
    Scene(closing(["The answer",
                   (f"{TRACE['normalize']}", f"{TRACE['input_bytes']} bytes in, {TRACE['output_bytes']} bytes out. The real normalize() and our table probe agree."),
                   ("One pipeline", "beautify runs the same steps with display forms of emoji and Xi."),
                   ("Checks before output", "A label that breaks a rule returns an error and no bytes.")],
                  "trace/src/main.zig in this bundle reproduces the values"),
          "Both labels pass, the dots go back in, and the caller gets caf\u00e9.eth.",
          "Had either label broken a rule, the caller would get an error instead."),
]

VIDEOS = {"state": STATE, "product": PRODUCT, "engineering": ENGINEERING}

# Architecture — z-ens-normalize

`z-ens-normalize` implements [ENSIP-15](https://docs.ens.domains/ensip/15) (ENS Name Normalization) and Unicode 17.0.0 Normalization Forms (NFC/NFD) in zero-dependency Zig, exposing native Zig, C FFI, and WebAssembly (freestanding and WASI) targets.

## 1. End-to-End ENSIP-15 Pipeline

Both `normalize()` and `beautify()` execute `Ensip15.transform()` (`src/ensip15/ensip15.zig`):

```text
UTF-8 input
  │
  ▼
utils.split(".") ───────────────────────────────────────► []const []const u8 (labels)
  │
  ▼  (per label, scoped to a retained-capacity ArenaAllocator)
utf8ToUtf32 ────────────────────────────────────────────► []u21 (strict UTF-8 validation)
  │
  ▼
outputTokenize (greedy emoji trie + mapped/ignored) ────► []OutputToken (Text | Emoji)
  │  ├─ Emoji tokens ──► normalized (no FE0F) or beautified (with FE0F)
  │  └─ Text tokens  ──► NF.nfc() (Unicode 17.0.0 canonical composition)
  │
  ▼
flattenTokens ──────────────────────────────────────────► []u21
  │
  ▼
checkValidLabel:
  1. EmptyLabel            (cps.len == 0)
  2. checkLeadingUnderscore (/^_*[^_]*$/)
  3. ASCII fast-path       (!has_emoji && isAscii -> checkLabelExtension -> _ASCII)
  4. Emoji-only fast-path  (has_emoji && non_emoji.len == 0 -> _EMOJI)
  5. checkCombiningMarks   (CMLeading, CMAfterEmoji)
  6. checkFenced           (e.g. U+2019: FencedLeading, FencedAdjacent, FencedTrailing)
  7. determineGroup        (script group intersection -> IllegalMixture / DisallowedCharacter)
  8. checkGroup            (NFD + NSMDuplicate / NSMExcessive when !cm_whitelisted)
  9. checkWhole            (whole-script confusable complement intersection)
  │
  ▼  (beautify only, when group != _GREEK)
U+03BE (ξ) -> U+039E (Ξ)
  │
  ▼
utf32ToUtf8 (caller allocator) ─────────────────────────► normalized label
  │
  ▼
utils.join(".") ────────────────────────────────────────► caller-owned UTF-8 result
```

### Memory & Concurrency Model

- **Zero runtime I/O**: `src/ensip15/spec.bin` and `src/nf/nf.bin` are embedded via `@embedFile` and decoded lazily on first use.
- **Lock-free singleton (`src/root.zig`)**: `shared()` uses an atomic tri-state `OnceState` (`uninit -> busy -> ready`) with acquire/release ordering instead of OS mutexes so `wasm32-freestanding` builds cleanly without libc or threads.
- **Per-label arena**: All transient label buffers (UTF-32 codepoints, token slices, NFC scratch, unique-rune sets, group intersection scratch) are allocated from a single `ArenaAllocator` that resets with `.retain_capacity` between labels. Only the final UTF-8 slices use the caller allocator.
- **OOM safety**: `errdefer` chains guarantee zero leaks if any allocation fails mid-pipeline (exhaustively tested with `std.testing.checkAllAllocationFailures`).

## 2. Unicode Normalization (`src/nf/nf.zig`)

`NF` implements Unicode 17.0.0 canonical decomposition (`nfd`) and composition (`nfc`):

1. **ASCII fast path**: Any codepoint slice with all `cp < 0x80` returns an immediate duplicate (ASCII is closed under NFC/NFD).
2. **Algorithmic Hangul**: Syllables `U+AC00..U+D7A3` (`S0..S1`) decompose into `[L, V]` or `[L, V, T]` jamo and recompose pair-wise (`L+V -> LV`, `LV+T -> LVT`) without table storage.
3. **Table decomposition & packed canonical ordering**: Recursive decomposition reads `decomps` (decoded from `nf.bin`) and packs `[CC: 8 bits][CP: 24 bits]` into a single `i32`. `Packer.fixOrder` performs an insertion sort on non-zero combining classes (`CC > 0`) preserving relative order for equal classes.
4. **Canonical composition**: `composedFromPacked` tracks the current starter (`prevCp`, `prevCc`) and blocked combining marks (`stack`), composing unblocked pairs via `composePair` while respecting composition exclusions (`exclusions`).

## 3. Compressed Binary Tables (`src/util/`)

- **`decoder.zig`**: Bit-level unsigned integer decoder (`ReadUnsigned`, `ReadUnique`, `ReadSortedUnique`, `ReadUnsortedDeltas`, `ReadString`) supporting delta/run-length encodings used by `spec.bin` and `nf.bin`. `assertEOF()` enforces exact stream consumption.
- **`runeset.zig`**: Compact sorted `[]const u21` set with binary-search membership (`contains`).

## 4. C ABI & WebAssembly (`src/root_c.zig`, `include/z_ens_normalize.h`)

### Allocator Selection

- `wasm32-freestanding`: `std.heap.wasm_allocator` (zero OS dependencies).
- Native release builds: `std.heap.smp_allocator` (lock-free multi-threaded throughput).
- Native debug builds: `std.heap.DebugAllocator` (leak detection on `zens_deinit()`).

### Panic Handling

`src/root_c.zig` replaces Zig's default panic handler in ReleaseFast and ReleaseSmall, except on Windows. The default handler symbolizes a stack trace, which links the DWARF and object-file readers and, since Zig 0.16, all of `std.Io.Threaded`. The replacement prints `panic: <message>` through libc and aborts, or traps in the WebAssembly modules, which do not link libc. The WASI module therefore has no imports in these modes, and `tests/wasm_test.mjs` instantiates one without any. Debug and ReleaseSafe keep the default handler. Zig programs that import `src/root.zig` choose their own.

### ABI Surface

| Symbol | Purpose |
| --- | --- |
| `zens_init` / `zens_deinit` | Optional initialization and debug allocator teardown |
| `zens_normalize` / `zens_beautify` | By-value `ZensResult` API for native C callers |
| `zens_free` | Frees `ZensResult.data` returned by `zens_normalize`/`zens_beautify` |
| `zens_error_message` | Maps `ZensErrorCode` to a static NUL-terminated string |
| `zens_alloc` / `zens_dealloc` | Host-managed linear memory buffers for WASM callers |
| `zens_normalize_into` / `zens_beautify_into` | Pointer-out variants compatible with `wasm32` C ABI |
| `zens_free_result` | Frees `result->data` from `_into` calls |

Empty successful outputs return `data = NULL, len = 0, error_code = ZENS_SUCCESS` (no allocation needed). Negative `error_code` values map 1-to-1 to `Error` variants.

## 5. Verification Strategy

| Pillar | Artifacts & Commands |
| --- | --- |
| Conformance tests | `zig build test` — 38,613 ENSIP-15 + 40,068 Unicode NF fixtures + concurrent singleton init |
| Native fuzzing & OOM | `zig build fuzz` — `std.testing.fuzz` targets for ENSIP-15 & NF + 4,096 PRNG + allocation failure checks |
| Formal verification | `cd formal && lake build` — Lean 4 proofs (`EnsNormFormal.lean`, 0 `sorry`, 0 custom axioms) covering dot-splitting/joining bijection, ASCII lowercasing & separator preservation, leading-underscore/label-extension/fenced automata, compositional pipeline idempotence, all 11,172 Hangul roundtrips, and script-group intersection soundness |
| Benchmarks | `zig build bench -Doptimize=ReleaseFast` — Zig & C ABI throughput and p50/p95/p99 latency across ASCII, Unicode, emoji, invalid inputs, and NF |
| Cross-boundary e2e | `zig build e2e` — C static library (`tests/c_api_test.c`) and Node.js freestanding WASM (`tests/wasm_test.mjs`) |

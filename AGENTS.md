# AGENTS.md — evmts/z-ens-normalize

Zero-dependency Zig implementation of [ENSIP-15](https://docs.ens.domains/ensip/15) (ENS Name Normalization Standard) and Unicode 17.0.0 NFC/NFD, with C FFI, freestanding/WASI WebAssembly builds, Lean 4 formal proofs, fuzzing, and benchmarks.

## Version Control

- Use **Jujutsu (`jj`)** rather than invoking `git` directly.
- Default branch: `main`.

## Toolchain & Compatibility Matrix

- **Zig**: CI builds and tests across **0.15.1, 0.15.2, 0.16.0, and 0.17.1** on Linux and macOS. Keep all Zig code in `build.zig`, `src/`, and `tests/` compatible across that full range:
  - Avoid `@cImport` (removed in Zig 0.17).
  - Avoid `std.fs.cwd()` / `std.once` / `std.time.Timer` (changed/removed across 0.15 -> 0.17); use embedded `@embedFile`, atomic guards, and `std.c.clock_gettime` where libc is linked.
  - Guard `std.testing.fuzz` callbacks with `@hasDecl(std.testing, "Smith")` so both pre-0.17 (`[]const u8`) and 0.17+ (`*std.testing.Smith`) APIs compile cleanly.
  - Format with `zig fmt` and verify with `zig fmt --check build.zig build.zig.zon src tests` (CI checks formatting on Zig 0.15.1).
- **Lean 4**: Formal proofs live in `formal/` pinned via `formal/lean-toolchain` (`leanprover/lean4:v4.35.0`). Zero `sorry` and zero custom axioms are permitted.
- **Node.js**: Required for `zig build e2e` (`tests/wasm_test.mjs`) and `examples/example_node.mjs`.

## Verification Commands

Run before committing or pushing:

```sh
zig fmt --check build.zig build.zig.zon src tests
zig build install c-lib wasm-all copy-test-data
zig build test --summary all
zig build fuzz --summary all
zig build e2e --summary all
zig build bench -Doptimize=ReleaseFast --summary all
(cd formal && lake build && python3 check_proofs.py)
```

For fast local iteration on the 78,681 conformance fixtures, pass `-Doptimize=ReleaseSafe`.

## Code & Memory Rules

- **Explicit allocators**: Public Zig APIs accept `std.mem.Allocator` and return caller-owned slices. Never leak on error paths (verified by `std.testing.checkAllAllocationFailures` in `tests/fuzz_test.zig`).
- **Per-label arena**: `Ensip15.transform` isolates per-label intermediates inside a retained-capacity `ArenaAllocator`; only final UTF-8 output escapes using the caller allocator.
- **Freestanding WASM**: `src/root_c.zig` must remain compatible with `wasm32-freestanding` (no OS threads/mutexes in `src/root.zig`; use the atomic tri-state `callOnce` guard and `std.heap.wasm_allocator`).
- **Conformance suites**: `tests/ensip15_test.zig` (38,613 cases) and `tests/nf_test.zig` (40,068 cases) must enforce 0 failures (`expectEqual(..., failed_tests)`). Do not weaken or skip fixture assertions.
- **Embedded binaries**: `src/ensip15/spec.bin` and `src/nf/nf.bin` are compressed tables from `adraffy/go-ens-normalize`; `Decoder.assertEOF()` guarantees exact consumption during initialization.

## Layout

- `src/root.zig` — Public Zig API (`normalize`, `beautify`, `shared`, `Ensip15`, `NF`, `Error`).
- `src/root_c.zig` + `include/z_ens_normalize.h` — C FFI and WASM ABI (`zens_*`).
- `src/ensip15/` — ENSIP-15 pipeline, validation rules, binary init, and `spec.bin`.
- `src/nf/` — Unicode 17.0.0 NFC/NFD normalizer and `nf.bin`.
- `src/util/` — Bit-packed `Decoder` and sorted-slice `RuneSet`.
- `tests/` — Conformance (`ensip15_test.zig`, `nf_test.zig`), concurrency (`init_test.zig`), native fuzzing & OOM (`fuzz_test.zig`), benchmarks (`bench.zig`, `benchmark.c`), and C/WASM e2e (`c_api_test.c`, `wasm_test.mjs`).
- `skills/z-ens-normalize/SKILL.md` — Agent skill. It shows `examples/example.zig` and `examples/minimal.c` unchanged with their output; `zig build skill` (`tests/skill_test.mjs`, part of `zig build e2e`) fails when the skill, the examples, the `Error` set or the header disagree. Edit the example file and the skill together.
- `formal/` — Lean 4 formal specification (`EnsNormFormal.lean`).
- `docs/architecture.md` — Deep-dive pipeline, NFC/NFD, C ABI, WASM, and formal verification architecture.

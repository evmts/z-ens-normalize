# Daily Repository Gardening — `evmts/z-ens-normalize`

Act as the autonomous maintainer of `evmts/z-ens-normalize` (pure-Zig ENSIP-15 / Unicode 17.0.0 ENS name normalization with C ABI and WASM exports). Work end-to-end on a clean isolated `jj` checkout rooted at `main@origin`.

## Canonical Daily Gardening Checklist

1. **Remove Dead Code & Clean Up Loose Ends**
   - Audit `src/`, `tests/`, `include/`, `examples/`, `build.zig`, and `build.zig.zon` for unused types/helpers, memory leaks on OOM paths (`defer`/`errdefer`), and packaging drift (`build.zig.zon` `.paths`).
   - **CRITICAL ZIG FORMATTING NOTE:** Preserve Zig `0.15.1`–`0.17.1` cross-version compatibility! Do NOT blindly reformat with Zig `0.17.1` (`zig fmt` in 0.17.1 rewrites `@intFromEnum`/`@enumFromInt` to `@backingInt`/`@fromBackingInt`, breaking Zig `0.15.x` CI legs). Check `zig fmt --check` under Zig 0.15.x.

2. **Handle Unblocked Open Issues & PRs**
   - Triage open PRs and issues (`gh pr list`, `gh issue list`).
   - Merge verified, safe PRs once the full multi-Zig CI matrix is green; close obsolete PRs with clear technical rationale.

3. **Strictly Verify Docs, README, Examples & Header Accuracy**
   - Verify `README.md`, `include/z_ens_normalize.h`, `src/root.zig` doc examples, and `examples/example_node.mjs` match actual Zig, C ABI, and WASM exports with zero broken links or wrong casts.

4. **Add Useful Tests & Conformance / Fuzz / Property Verification**
   - Keep **100% enforced conformance assertions** active in `tests/ensip15_test.zig` (38,613 ENSIP-15 cases) and `tests/nf_test.zig` (40,068 Unicode NFC/NFD cases) — never swallow `NF.init` errors or comment out failure counts.
   - Strengthen `tests/fuzz_test.zig` (idempotence of `normalize`/`beautify`, UTF-8 validity, OOM cleanup via `checkAllAllocationFailures`, Unicode NF algebraic laws), `tests/c_api_test.c` (NULL/embedded-NUL/error-code edge cases), and `tests/wasm_test.mjs`.

5. **Repo-Specific Gardening Tasks (`evmts/z-ens-normalize`)**
   - Watch upstream `adraffy/go-ens-normalize` and `adraffy/ens-normalize.js` releases for new Unicode/CLDR/ENSIP-15 versions affecting `spec.bin`, `nf.bin`, `ensip15-tests.json`, and `nf-tests.json`.
   - Keep `zig build install c-lib wasm-all copy-test-data`, `zig build test`, `zig build fuzz`, `zig build e2e`, `zig build bench`, and `node examples/example_node.mjs` green across the full Linux + macOS Zig `0.15.1`–`0.17.1` matrix.

6. **Flag Major Issues & Blockers Clearly**
   - Flag upstream ENSIP-15/Unicode spec bumps, new Zig compiler breaking changes, or macOS SDK/Xcode CI runner regressions.

## Graduated Deterministic Smithers Cloud Workflows

The following recurring check has already graduated into a deterministic Smithers Cloud workflow in `.smithers/workflows/` (scheduled in `.smithers/factory.json`):

- **`gardening`** (`.smithers/workflows/gardening.ts`) — Daily at `20 7 * * *` (`America/Los_Angeles`) + manual trigger. Verifies prompt/manifest hygiene, conformance-assertion & docs link guards, and runs the Zig build/test/fuzz/e2e suite when `zig` is installed in the sandbox.

# z-ens-normalize

> Zero-dependency Zig implementation of [ENSIP-15](https://docs.ens.domains/ensip/15): ENS Name Normalization Standard

[![CI](https://github.com/evmts/z-ens-normalize/actions/workflows/ci.yml/badge.svg)](https://github.com/evmts/z-ens-normalize/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT)

A complete port of [go-ens-normalize](https://github.com/adraffy/go-ens-normalize) to Zig, providing ENS (Ethereum Name Service) domain name normalization according to ENSIP-15 specification.

## Features

- **Zero Dependencies** - No external packages required
- **100% ENSIP-15 Compliant** - Passes all official validation tests
- **Embedded Data** - Compressed specification data built into the binary
- **Thread-Safe** - Lazily initialized shared instance
- **Memory Efficient** - Explicit allocator parameters for full control
- **Unicode 17.0.0** - Latest Unicode standard support
- **C FFI Compatible** - Full C bindings for interoperability
- **WebAssembly Ready** - Browser and Node.js WASM support

## Installation

From a Zig project with a `build.zig.zon`, add the dependency with Zig's package manager:

```sh
zig fetch --save=z_ens_normalize https://github.com/evmts/z-ens-normalize/archive/refs/heads/main.tar.gz
```

Use a commit archive URL to pin a particular revision.

### In your build.zig

```zig
const ens = b.dependency("z_ens_normalize", .{
    .target = target,
    .optimize = optimize,
});

exe.root_module.addImport("z_ens_normalize", ens.module("z_ens_normalize"));
```

## Use from a coding agent

[`skills/z-ens-normalize/SKILL.md`](skills/z-ens-normalize/SKILL.md) teaches a coding agent when to normalize an ENS name, how to call the library from Zig, C and WebAssembly, and what each error means. Install it into Claude Code, Codex, Cursor or any agent the [skills CLI](https://github.com/vercel-labs/skills) supports:

```sh
npx skills add evmts/z-ens-normalize
```

The skill also ships in the Zig package, at `skills/z-ens-normalize/SKILL.md` under the fetched dependency. There is no MCP server and no command-line tool: the library is two pure functions, and an agent uses it by writing code that calls them.

`zig build skill` builds and runs the two examples the skill shows (`examples/example.zig` and `examples/minimal.c`) and fails when their output, the error table or a C symbol in the skill differs from the code. `zig build e2e` includes it.

## Quick Start

```zig
const std = @import("std");
const ens = @import("z_ens_normalize");

pub fn main() !void {
    var gpa: std.heap.DebugAllocator(.{}) = .{};
    defer _ = gpa.deinit();
    const allocator = gpa.allocator();

    // Normalize a name
    const normalized = try ens.normalize(allocator, "Nick.ETH");
    defer allocator.free(normalized);
    std.debug.print("Normalized: {s}\n", .{normalized});
    // Output: "nick.eth"

    // Beautify a name (preserves emoji presentation)
    const beautified = try ens.beautify(allocator, "🚀RaFFY🚴‍♂️.eTh");
    defer allocator.free(beautified);
    std.debug.print("Beautified: {s}\n", .{beautified});
    // Output: "🚀️raffy🚴‍♂️.eth"
}
```

## API Reference

### Convenience Functions

These functions use a thread-safe singleton instance initialized lazily on first use:

#### `normalize(allocator: Allocator, name: []const u8) ![]u8`

Normalizes an ENS name according to ENSIP-15 specification.

**Parameters:**
- `allocator` - Memory allocator for the result
- `name` - Input name as UTF-8 bytes

**Returns:** Normalized name (caller owns memory, must free)

**Example:**
```zig
const result = try ens.normalize(allocator, "VITALIK.eth");
defer allocator.free(result);
// result: "vitalik.eth"
```

#### `beautify(allocator: Allocator, name: []const u8) ![]u8`

Beautifies an ENS name with visual enhancements while maintaining normalization.

**Differences from normalize():**
- Preserves FE0F variation selectors for emoji presentation
- Converts lowercase Greek xi (ξ) to uppercase Xi (Ξ) in non-Greek labels
- More visually appealing for UI display

**Example:**
```zig
const result = try ens.beautify(allocator, "🏴‍☠️nick.eth");
defer allocator.free(result);
// result: "🏴‍☠️nick.eth" (with proper emoji presentation)
```

### Instance Methods

For more control, you can use the singleton directly or create your own instance:

#### `shared() *const Ensip15`

Returns a borrowed, read-only pointer to the lazily initialized singleton. The
shared instance lives for the lifetime of the process.

```zig
const instance = ens.shared();
const result = try instance.normalize(allocator, "test.eth");
defer allocator.free(result);
```

#### `Ensip15.init(allocator: Allocator) !Ensip15`

Creates an owned normalizer instance. Call `deinit()` before destroying its
allocator. Free each returned name with the allocator passed to the operation.

```zig
var normalizer = try ens.Ensip15.init(allocator);
defer normalizer.deinit();

const result = try normalizer.normalize(allocator, "test.eth");
defer allocator.free(result);
```

### Error Handling

All normalization functions return errors for invalid input:

```zig
const result = ens.normalize(allocator, "invalid..name") catch |err| {
    switch (err) {
        error.EmptyLabel => std.debug.print("Label cannot be empty\n", .{}),
        error.InvalidUtf8 => std.debug.print("Input is not valid UTF-8\n", .{}),
        else => {},
    }
    return err;
};
defer allocator.free(result);
```

### Error Types

The library defines the following error types:

- `InvalidLabelExtension` - Label has `--` at positions 2-3 (e.g., "ab--test")
- `IllegalMixture` - Mixed scripts not allowed together
- `WholeConfusable` - Label looks like a different script
- `LeadingUnderscore` - Underscore appears after label start
- `FencedLeading` - Fenced character such as U+2019 at label start
- `FencedAdjacent` - Adjacent fenced characters
- `FencedTrailing` - Fenced character such as U+2019 at label end
- `DisallowedCharacter` - Character not allowed in ENS names
- `EmptyLabel` - Zero-length label
- `CMLeading` - Combining mark at label start
- `CMAfterEmoji` - Combining mark after emoji
- `NSMDuplicate` - Duplicate non-spacing marks
- `NSMExcessive` - Too many non-spacing marks
- `OutOfMemory` - Allocation failure
- `InvalidUtf8` - Invalid UTF-8 encoding

## Unicode Normalization

The library also exposes Unicode normalization functions:

```zig
var nf = try ens.NF.init(allocator);
defer nf.deinit(allocator);

// NFC (Canonical Composition)
const composed = try nf.nfc(allocator, &[_]u21{ 0x61, 0x300 }); // "à"
defer allocator.free(composed);

// NFD (Canonical Decomposition)
const decomposed = try nf.nfd(allocator, &[_]u21{ 0xE0 }); // "a" + "̀"
defer allocator.free(decomposed);
```

## Verification, Fuzzing & Benchmarks

The Cloudflare Linux verification run used the checked-in ENSIP-15 and Unicode fixtures. The Lean oracle compares the ASCII label rules with the compiled Zig WebAssembly implementation.

| Gate | Verified coverage |
| --- | --- |
| Conformance | 38,613 ENSIP-15 cases and 40,068 NFC/NFD checks passed. |
| Formal verification | Lean 4.35.0 audited 37 public theorems across 2 proof modules. The build treats warnings as errors. |
| SMT | Z3 found no counterexample in 4 models covering Hangul, label-extension bounds and C/WASM buffer lengths. The runner checked 6 source pins and rejected a mutated allocation expression. |
| Memory | 11 production source and ABI entries matched the ownership inventory in [MEMORY.md](MEMORY.md). Allocation-failure sweeps cover table construction, normalization and beautification. |
| Fuzzing | The Zig/Lean differential run agreed on 8,200 ASCII names, including 1,981 rejections. Concurrent workers checked 8,192 UTF-8 mutations for normalization and beautification agreement. |
| Benchmarks | 9 interleaved Zig workloads compare each result or error with its expected value. The harness reports p50, p95, p99 and IQR over 200 batches of 64 calls in release mode. A separate C executable checks 30,000 warm normalizations. |

In the Zig 0.15.2 ReleaseSafe run, warm normalization of `Nick.ETH` took 960.5 ns at p50, 1,796.3 ns at p95 and 2,513.1 ns at p99, with an IQR of 395.5 ns. These timings include output validation and release.

Run from the repository root with Zig, Lean, Node.js, Python and Z3 on the path.

```sh
zig fmt --check build.zig build.zig.zon src tests
zig build install c-lib wasm-all copy-test-data
zig build test fuzz e2e -Doptimize=ReleaseSafe --summary all
zig build bench -Doptimize=ReleaseFast --summary all
(cd formal && lake build)
python3 formal/check_proofs.py
python3 verify/smt/run_smt_suite.py --check --self-test
python3 scripts/check-memory-audit.py
node tests/lean_differential.mjs zig-out/bin/z_ens_normalize.wasm
```

The differential test sends 8,200 newline-terminated names and a final
`A.ETH` without a trailing newline. The [Lean oracle](formal/AsciiOracle.lean)
must return `+a.eth` for that final name. The leading `+` marks success,
including the empty name. A single `-` marks rejection.

See [docs/architecture.md](docs/architecture.md) for the full pipeline, NFC/NFD, C ABI, and
WebAssembly design, and [AGENTS.md](AGENTS.md) for contributor/agent conventions.

## C FFI Bindings

The library provides a complete C API for interoperability with C/C++ and other languages.

### Building C Library

```bash
# Build C FFI library
zig build c-lib

# Output: zig-out/lib/libz_ens_normalize_c.a
# Header: zig-out/include/z_ens_normalize.h
```

### C API Usage

```c
#include <stdio.h>
#include "z_ens_normalize.h"

int main(void) {
    // Initialize library (optional)
    zens_init();

    // Normalize a name
    ZensResult result = zens_normalize((const uint8_t *)"Nick.ETH", 0);
    if (result.error_code == ZENS_SUCCESS) {
        printf("Normalized: %.*s\n", (int)result.len, result.data);
        zens_free(result);
    } else {
        printf("Error: %s\n", zens_error_message(result.error_code));
    }

    // Cleanup (optional)
    zens_deinit();
    return 0;
}
```

### Compiling C Programs

```bash
# Using GCC
gcc your_program.c -I./zig-out/include -L./zig-out/lib -lz_ens_normalize_c -o your_program

# Using Clang
clang your_program.c -I./zig-out/include -L./zig-out/lib -lz_ens_normalize_c -o your_program
```

### C API Reference

#### Functions

**`int32_t zens_init(void)`**
- Initialize the library (optional but recommended)
- Returns 0 on success

**`void zens_deinit(void)`**
- Call after all users of the C API are finished and all results and buffers are freed. The shared ENS tables live for the process lifetime.

**`ZensResult zens_normalize(const uint8_t *input, size_t input_len)`**
- Normalize an ENS name
- Supply an exact byte length for a sized buffer. Pass 0 for a NUL-terminated string, including the empty string.
- On success, `data` contains exactly `len` bytes of UTF-8, or is NULL for empty output. On failure, `data` is NULL and `len` is 0.

**`ZensResult zens_beautify(const uint8_t *input, size_t input_len)`**
- Beautify an ENS name with visual enhancements
- Same parameters as `zens_normalize()`

**`void zens_free(ZensResult result)`**
- Free memory allocated by normalize/beautify
- Must be called for successful results

**`const char* zens_error_message(int32_t error_code)`**
- Get human-readable error message
- Returns static string (do not free)

**Buffer helpers (for WASM hosts, usable from C too):**

**`uint8_t* zens_alloc(size_t len)`** / **`void zens_dealloc(uint8_t *ptr, size_t len)`**
- Allocate/free a buffer owned by the library's allocator. Pass the original allocation length to `zens_dealloc`.

**`void zens_normalize_into(ZensResult *result, const uint8_t *input, size_t input_len)`**
**`void zens_beautify_into(ZensResult *result, const uint8_t *input, size_t input_len)`**
- Pointer-based variants (a by-value `ZensResult` return does not cross the wasm C ABI)

**`void zens_free_result(const ZensResult *result)`**
- Free the data of a result produced by the `_into` variants

#### Error Codes

```c
typedef enum {
    ZENS_SUCCESS = 0,
    ZENS_ERROR_OUT_OF_MEMORY = -1,
    ZENS_ERROR_INVALID_UTF8 = -2,
    ZENS_ERROR_INVALID_LABEL_EXTENSION = -3,
    ZENS_ERROR_ILLEGAL_MIXTURE = -4,
    ZENS_ERROR_WHOLE_CONFUSABLE = -5,
    ZENS_ERROR_LEADING_UNDERSCORE = -6,
    ZENS_ERROR_DISALLOWED_CHARACTER = -10,
    ZENS_ERROR_EMPTY_LABEL = -11,
    // ... more error codes
} ZensErrorCode;
```

See `include/z_ens_normalize.h` for complete API documentation.

## WebAssembly

The library can be compiled to WebAssembly for use in browsers and Node.js.

### Building WebAssembly

```bash
# Build for browsers/Node.js (freestanding)
zig build wasm
# Output: zig-out/bin/z_ens_normalize.wasm

# Build with WASI support
zig build wasi
# Output: zig-out/bin/z_ens_normalize_wasi.wasm
# Add -Doptimize=ReleaseSmall or ReleaseFast for a module without WASI imports

# Build both
zig build wasm-all
```

### Browser Usage

```html
<!DOCTYPE html>
<html>
<body>
    <script type="module">
        // Load WASM module
        const response = await fetch('z_ens_normalize.wasm');
        const bytes = await response.arrayBuffer();
        const { instance } = await WebAssembly.instantiate(bytes, {});

        // Initialize
        instance.exports.zens_init();

        // Helper to encode string
        const encoder = new TextEncoder();
        const decoder = new TextDecoder();
        function normalize(name) {
            const bytes = encoder.encode(name);
            const ptr = instance.exports.zens_alloc(bytes.length + 1);
            new Uint8Array(instance.exports.memory.buffer, ptr, bytes.length).set(bytes);
            new Uint8Array(instance.exports.memory.buffer, ptr + bytes.length, 1)[0] = 0;

            // ZensResult on wasm32: data (u32), len (u32), error_code (i32)
            const resultPtr = instance.exports.zens_alloc(12);
            instance.exports.zens_normalize_into(resultPtr, ptr, bytes.length);

            const view = new DataView(instance.exports.memory.buffer);
            const dataPtr = view.getUint32(resultPtr, true);
            const dataLen = view.getUint32(resultPtr + 4, true);
            const errorCode = view.getInt32(resultPtr + 8, true);
            let text = null;
            if (errorCode === 0) {
                text = decoder.decode(new Uint8Array(instance.exports.memory.buffer, dataPtr, dataLen).slice());
                instance.exports.zens_free_result(resultPtr);
            }
            instance.exports.zens_dealloc(resultPtr, 12);
            instance.exports.zens_dealloc(ptr, bytes.length + 1);
            return text;
        }

        console.log(normalize("Nick.ETH")); // "nick.eth"
    </script>
</body>
</html>
```

### Node.js Usage

```javascript
import { readFile } from 'fs/promises';

// Load WASM
const wasmBuffer = await readFile('z_ens_normalize.wasm');
const { instance } = await WebAssembly.instantiate(wasmBuffer, {});

// Initialize
instance.exports.zens_init();

// Use normalize/beautify functions (see examples/example_node.mjs)
```

### WASM Examples

Complete examples are provided in the `examples/` directory:

- **`examples/example.html`** - Browser example with interactive UI
- **`examples/example_node.mjs`** - Node.js example with ES modules
- **`examples/example.c`** - C API example

Run the examples:

```bash
# C example
zig build c-lib
gcc examples/example.c -I./zig-out/include -L./zig-out/lib -lz_ens_normalize_c -o example
./example

# Node.js example
zig build wasm
node examples/example_node.mjs

# Browser example
zig build wasm
# Serve repository root with HTTP server
python3 -m http.server 8000
# Open http://localhost:8000/examples/example.html
```

## Build Process

### Standard Build

```bash
# Build library
zig build

# Run tests
zig build test

# Build with optimizations
zig build -Doptimize=ReleaseFast
```

### Cross-Compilation

```bash
# Build for specific target
zig build -Dtarget=x86_64-linux

# Build for the host and print the build summary
zig build --summary all
```

### All Build Targets

```bash
zig build              # Default library
zig build test         # Run tests
zig build c-lib        # C FFI library
zig build skill        # Agent skill examples and tables
zig build wasm         # WebAssembly (freestanding)
zig build wasi         # WebAssembly (WASI)
zig build wasm-all     # All WASM variants
```

### Development Workflow

1. **Stage the checked-in test data:**
   ```bash
   # Copy local JSON fixtures into zig-out/test-data/
   zig build copy-test-data
   ```

2. **Run tests:**
   ```bash
   zig build test
   ```

3. **Build library:**
   ```bash
   zig build
   # Output: zig-out/lib/libz_ens_normalize.a
   ```

## Architecture

### Directory Structure

```
z-ens-normalize/
├── src/
│   ├── root.zig              # Public Zig API & singleton
│   ├── root_c.zig            # C FFI bindings
│   ├── ensip15/
│   │   ├── ensip15.zig       # Main normalization logic
│   │   ├── init.zig          # Data initialization
│   │   ├── types.zig         # Core data structures
│   │   ├── errors.zig        # Error definitions
│   │   ├── utils.zig         # Helper utilities
│   │   └── spec.bin          # Embedded ENSIP-15 data
│   ├── nf/
│   │   ├── nf.zig            # Unicode normalization
│   │   └── nf.bin            # Embedded normalization data
│   └── util/
│       ├── decoder.zig       # Binary data decoder
│       └── runeset.zig       # Efficient rune set
├── include/
│   └── z_ens_normalize.h     # C API header
├── skills/
│   └── z-ens-normalize/
│       └── SKILL.md          # Agent skill (Zig, C, WASM usage and errors)
├── examples/
│   ├── example.zig           # Zig example shown in the agent skill
│   ├── minimal.c             # C example shown in the agent skill
│   ├── example.c             # C API example
│   ├── example.html          # Browser WASM example
│   └── example_node.mjs      # Node.js WASM example
├── tests/
│   ├── ensip15_test.zig      # ENSIP-15 conformance test suite (38,613 cases)
│   ├── nf_test.zig           # Unicode NFC/NFD conformance suite (40,068 cases)
│   ├── init_test.zig         # Concurrent singleton initialization tests
│   ├── fuzz_test.zig         # Native std.testing.fuzz, PRNG & OOM cleanup tests
│   ├── bench.zig             # Zig ENSIP-15 & NF throughput/latency benchmarks
│   ├── c_api_test.c          # C ABI integration tests
│   ├── wasm_test.mjs         # Node.js freestanding WASM integration tests
│   ├── skill_test.mjs        # Runs the agent skill's examples and checks its tables
│   └── benchmark.c           # C ABI cold/warm latency benchmark
├── formal/
│   ├── EnsNormFormal.lean    # Lean 4 proofs (0 sorry, 0 custom axioms)
│   ├── lakefile.toml         # Lake project configuration
│   └── lean-toolchain        # Pinned Lean 4 toolchain
├── docs/
│   └── architecture.md       # Pipeline, NFC/NFD, C ABI & WASM architecture
├── test-data/
│   ├── ensip15-tests.json    # ENSIP-15 test cases
│   └── nf-tests.json         # NF test cases
├── AGENTS.md                 # Coding, verification, and jj conventions
├── build.zig                 # Build configuration
└── README.md                 # This file
```

### Development Process

This library was developed using **AI-assisted implementation** with [Claude Code](https://claude.com/claude-code), following a structured, multi-phase approach:

#### Context & Specifications

- **`.claude/commands/ens.md`** - Complete ENS specification context including ENSIP-1 (ENS Protocol) and ENSIP-15 (Name Normalization) standards
- **`prompts/`** - 19 detailed implementation guides (tasks 01-19) providing step-by-step instructions for porting each component from the Go reference implementation

#### Implementation Strategy

The development followed a **staged approach** outlined in `prompts/00-meta-guide.md`:

**Stage 1: Skeleton Setup** (Tasks 01-19)
- Created project structure with all type definitions and function signatures
- Stubbed all logic with `@panic("TODO")` to achieve compilation
- Result: `zig build` succeeds, tests exist but fail

**Stage 2: Implementation** (Dependency order)
- Implemented actual logic following the Go reference implementation
- Three parallel phases:
  - **Phase 1 (Foundation)**: 8 concurrent tasks - decoder, runeset, types, binaries, test data
  - **Phase 2 (Core)**: 8 concurrent tasks - NF initialization, normalization, ENSIP15 validation
  - **Phase 3 (Tests)**: 3 concurrent tasks - test infrastructure for NF and ENSIP15
- Result: `zig build test` shows 100% pass rate

#### Key Implementation Guides

Each prompt file in `prompts/` includes:
- Complete Go reference code to port
- Zig type mappings and patterns
- Step-by-step implementation guidance
- Success criteria checklist
- Validation commands

Example tasks:
- `01-util-decoder.md` - Binary data decoder for compressed spec files
- `09-nf-init.md` - Unicode normalization data initialization
- `13-ensip15-normalize.md` - Core ENSIP-15 normalization pipeline
- `18-ensip15-tests.md` - Comprehensive validation test suite

This approach enabled systematic development with clear milestones, parallel workstreams, and automated validation at each stage.

### Memory Management

The library follows Zig best practices for memory management:

- **Explicit Allocators** - All allocation-requiring functions take `Allocator` parameter
- **Caller Owns Memory** - Functions return owned slices that must be freed
- **No Hidden Allocations** - No global allocator usage
- **Zero-Copy Initialization** - Embedded data is referenced, not copied

Example memory pattern:
```zig
// Caller provides allocator and owns result
const result = try ens.normalize(allocator, "test.eth");
defer allocator.free(result); // Caller frees memory

// Internal operations use the provided allocator
// No global state or hidden allocations
```

## Performance

The library is designed for efficiency:

- **Compressed Data** - Spec data is bit-packed and compressed
- **Embedded Binary** - No file I/O at runtime
- **Lazy Initialization** - Singleton initialized only when first used
- **Zero-Copy Where Possible** - References embedded data directly

## Compatibility

- **Zig versions tested in CI** — 0.15.1, 0.15.2, 0.16.0, and 0.17.1
- **Unicode Version:** 17.0.0 (CLDR 47)
- **ENSIP-15:** Final specification
- **Reference Implementation:** [go-ens-normalize](https://github.com/adraffy/go-ens-normalize) v0.1.1

## Contributing

Contributions are welcome! This implementation aims to maintain 100% compatibility with the reference Go implementation.

### Development Guidelines

1. Run the checks listed in [Verification, Fuzzing & Benchmarks](#verification-fuzzing--benchmarks) before submitting a pull request.
2. Follow Zig style conventions
3. Add tests for new functionality
4. Update documentation as needed

## License

MIT License - see LICENSE file for details

## Credits

- **Reference Implementation:** [adraffy/go-ens-normalize](https://github.com/adraffy/go-ens-normalize)
- **JavaScript Reference:** [adraffy/ens-normalize.js](https://github.com/adraffy/ens-normalize.js)
- **ENSIP-15 Specification:** [ENS Improvement Proposals](https://docs.ens.domains/ensip/15)
- **Zig Port:** William Cory

## Resources

- [ENSIP-15 Specification](https://docs.ens.domains/ensip/15)
- [ENS Documentation](https://docs.ens.domains/)
- [Unicode Technical Report #15](https://unicode.org/reports/tr15/) (Normalization Forms)
- [Unicode Technical Report #46](https://unicode.org/reports/tr46/) (IDNA Compatibility)
- [Zig Language Reference](https://ziglang.org/documentation/master/)

## Support

- **Issues:** [GitHub Issues](https://github.com/evmts/z-ens-normalize/issues)
- **ENS Discord:** [discord.gg/ensdomains](https://discord.gg/ensdomains)

---

Built with [Zig](https://ziglang.org/) 🦎

## Testing the examples

The Wasm result decoder throws a `TypeError` for truncated UTF-8, such as bytes `E2 82`. It preserves a leading U+FEFF and accepts an explicitly encoded U+FFFD replacement character.

Run `zig build test e2e --summary all` with Node.js and Zig installed. The [WebAssembly test](tests/wasm_test.mjs) checks that `Nick.ETH` normalizes to `nick.eth`, an empty name stays empty, and `a..eth` returns error code `-11`. The [ENSIP-15](tests/ensip15_test.zig) and [Unicode](tests/nf_test.zig) tests use the fixtures in this repository.

Update the affected pages in the same change as a [linked test](.smithers/doc-tests.json). [Smithers dependency checks](https://github.com/smithersai/action/blob/201f5da6e2334d60b13ad220f33c391a5403cbab/docs/impact.md)

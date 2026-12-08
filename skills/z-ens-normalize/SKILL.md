---
name: z-ens-normalize
description: Normalize, validate and beautify ENS names (ENSIP-15) offline with evmts/z-ens-normalize from Zig, C or WebAssembly. Use when Zig, C or WASM code takes an ENS name from a user, before computing a namehash or comparing two names, when checking if a name such as "Nick.ETH" is valid, or when choosing between the canonical form and the display form of a name.
---

# z-ens-normalize

`z-ens-normalize` is a Zig library that implements [ENSIP-15](https://docs.ens.domains/ensip/15), the ENS name normalization standard, with Unicode 17.0.0 tables built into the binary. It has no dependencies, reads no files and makes no network call. It also builds as a C static library and as a WebAssembly module.

Use it instead of lowercasing. `toLowerCase` accepts names that ENS rejects, such as `a_b.eth` and labels that mix scripts to imitate another name, and it does not fold emoji or Unicode forms the way ENS does. Two names resolve to the same ENS record only when their normalized forms are byte-equal.

There is no MCP server and no command-line tool. The library is two pure functions, so an agent uses it by writing and building code that calls them.

## The two functions

| Function | Returns | Use it for |
| --- | --- | --- |
| `normalize` | The canonical form: `Nick.ETH` becomes `nick.eth`. | Hashing (namehash, labelhash), storage, lookup and equality. |
| `beautify` | The display form of the same name: `ξ.eth` becomes `Ξ.eth`, and emoji keep their presentation selector. | Showing a name to a person. Never hash it. |

Both return an error for a name that ENSIP-15 rejects. A name is already normalized when `normalize` returns the same bytes it was given.

## Zig

Zig 0.15.1 or newer. Add the package to a project that has a `build.zig.zon`:

```sh
zig fetch --save=z_ens_normalize https://github.com/evmts/z-ens-normalize/archive/refs/heads/main.tar.gz
```

To pin a revision, replace `refs/heads/main` with a commit SHA. There are no tagged releases.

In `build.zig`, import the module into your executable or library:

```zig
const ens = b.dependency("z_ens_normalize", .{ .target = target, .optimize = optimize });
exe.root_module.addImport("z_ens_normalize", ens.module("z_ens_normalize"));
```

`examples/example.zig`:

```zig
const std = @import("std");
const ens = @import("z_ens_normalize");

pub fn main() !void {
    var gpa: std.heap.DebugAllocator(.{}) = .{};
    defer _ = gpa.deinit();
    const allocator = gpa.allocator();

    // normalize returns the canonical form. Hash, store and compare this one.
    const normalized = try ens.normalize(allocator, "Nick.ETH");
    defer allocator.free(normalized);
    std.debug.print("normalize: {s}\n", .{normalized});

    // beautify returns the display form. Show it; never hash it.
    const display = try ens.beautify(allocator, "ξ.eth");
    defer allocator.free(display);
    std.debug.print("beautify: {s}\n", .{display});

    // A name is already normalized when normalize returns the same bytes.
    std.debug.print("already normalized: {}\n", .{std.mem.eql(u8, normalized, "nick.eth")});

    // An invalid name returns a member of ens.Error and allocates nothing.
    for ([_][]const u8{ "a..eth", "ab--test.eth", "a_b.eth", "test@example.eth" }) |name| {
        if (ens.normalize(allocator, name)) |out| {
            allocator.free(out);
        } else |err| {
            std.debug.print("{s}: {s}\n", .{ name, @errorName(err) });
        }
    }
}
```

```text
normalize: nick.eth
beautify: Ξ.eth
already normalized: true
a..eth: EmptyLabel
ab--test.eth: InvalidLabelExtension
a_b.eth: LeadingUnderscore
test@example.eth: DisallowedCharacter
```

- Every result is allocated with the allocator you pass. Free it with the same allocator.
- `ens.normalize` and `ens.beautify` use a shared instance that is built on the first call and is safe to call from several threads.
- For an instance you own, use `var n = try ens.Ensip15.init(allocator); defer n.deinit();` and call `n.normalize(allocator, name)`.
- The input must be UTF-8. Other bytes return `error.InvalidUtf8`.

## C

Build the static library and header from a checkout:

```sh
zig build c-lib -Doptimize=ReleaseFast
cc examples/minimal.c -Izig-out/include -Lzig-out/lib -lz_ens_normalize_c -o minimal
./minimal
```

`examples/minimal.c`:

```c
#include <stdio.h>
#include "z_ens_normalize.h"

static void show(const char *label, ZensResult result) {
    if (result.error_code == ZENS_SUCCESS) {
        printf("%s: %.*s\n", label, (int)result.len, (const char *)result.data);
        zens_free(result);
    } else {
        printf("%s: %d %s\n", label, (int)result.error_code,
               zens_error_message(result.error_code));
    }
}

int main(void) {
    show("normalize", zens_normalize((const uint8_t *)"Nick.ETH", 0));
    show("beautify", zens_beautify((const uint8_t *)"ξ.eth", 0));
    show("invalid", zens_normalize((const uint8_t *)"a..eth", 0));
    return 0;
}
```

```text
normalize: nick.eth
beautify: Ξ.eth
invalid: -11 Empty label
```

- Pass `0` as the length for a NUL-terminated string, or the exact byte length for a sized buffer.
- On success `data` holds `len` bytes of UTF-8 with no NUL terminator. Print it with `%.*s`, as above.
- Call `zens_free` on every successful result. On an error `data` is `NULL` and `len` is `0`.
- `zens_init` and `zens_deinit` are optional. The first call builds the tables.
- `zens_error_message` returns a static string. Do not free it.

## WebAssembly

```sh
zig build wasm -Doptimize=ReleaseSmall
node examples/example_node.mjs
```

The module is `zig-out/bin/z_ens_normalize.wasm`. It needs no imports. A struct cannot be returned by value across the WASM boundary, so a host uses the pointer variants:

1. Copy the UTF-8 input into a buffer from `zens_alloc`.
2. Allocate 12 bytes for the result with `zens_alloc`, then call `zens_normalize_into` or `zens_beautify_into` with the result pointer, the input pointer and the input length.
3. Read the result as three little-endian 32-bit values: data pointer, length, error code.
4. Copy the output out of WASM memory, then call `zens_free_result` on the result and `zens_dealloc` on both buffers with their original lengths.

`tests/wasm_transform.mjs` is a working 35-line host that does these steps.

## Errors

| Zig error | C code | Meaning |
| --- | --- | --- |
| `OutOfMemory` | `-1` | An allocation failed. |
| `InvalidUtf8` | `-2` | The input is not valid UTF-8. |
| `InvalidLabelExtension` | `-3` | An ASCII label has `--` as its third and fourth characters, such as `ab--test`. |
| `IllegalMixture` | `-4` | A label mixes scripts that may not appear together. |
| `WholeConfusable` | `-5` | A label looks the same as a label in another script. |
| `LeadingUnderscore` | `-6` | An underscore appears after the start of a label. `_a` is valid; `a_b` is not. |
| `FencedLeading` | `-7` | A label starts with a fenced character, such as an apostrophe. |
| `FencedAdjacent` | `-8` | Two fenced characters are next to each other. |
| `FencedTrailing` | `-9` | A label ends with a fenced character. |
| `DisallowedCharacter` | `-10` | A character is not allowed in an ENS name, such as `@` or a space. |
| `EmptyLabel` | `-11` | A label has no characters, as in `a..eth`. |
| `CMLeading` | `-12` | A label starts with a combining mark. |
| `CMAfterEmoji` | `-13` | A combining mark follows an emoji. |
| `NSMDuplicate` | `-14` | The same non-spacing mark repeats on one base character. |
| `NSMExcessive` | `-15` | One base character carries too many non-spacing marks. |

In C, any other failure is `-99`. Report the error to the user. Do not "fix" a rejected name by deleting characters: the result is a different name.

## Rules

- Normalize at the boundary, once, and pass the normalized bytes on. Hashing an input that was not normalized gives a node that no resolver knows.
- Compare names by comparing their normalized forms.
- Treat a rejected name as invalid input. Confusable and mixed-script errors exist to stop one name from imitating another.
- Normalization does not check that a name is registered or that it resolves. It only decides what the canonical spelling is.

# Memory ownership audit

The registry covers the public C header and every production Zig file under `src/`. Each fingerprint covers the complete sequence of production tokens. A changed allocator, slice length, indirect helper call, error path or C/WASM export triggers review even when call counts stay constant. Operation counts index the direct allocation, container growth, transfer and cleanup calls. The checker excludes Zig test blocks, comments and formatting from Zig fingerprints and hashes the public C header verbatim. Run `python3 scripts/check-memory-audit.py` to verify the registry. Use `--inventory` to inspect the replacement rows after reviewing a change.

## Evidence

- **[ARG]** The ownership arguments below describe allocator pairing, borrowed data and cleanup on failure.
- **[FUZZ]** `tests/fuzz_test.zig` exercises normalize, beautify and Unicode normalization with the leak-checking allocator. Allocation-failure sweeps exercise successful and invalid names. The allocation-failure sweep in `src/ensip15/init.zig` decodes small tables and constructs an emoji trie with failure injected at each allocation.
- **[TEST]** `tests/c_api_test.c` and `tests/wasm_test.mjs` call the exported ABI. The owned-context teardown test in `src/ensip15/ensip15.zig` uses a leak-detecting allocator. `tests/init_test.zig` exercises concurrent singleton publication.
- **[FV]** Source-pinned arithmetic proofs cover specific model invariants. The ownership arguments and allocator tests provide the evidence for heap lifetimes.

## Ownership by source

**src/util/decoder.zig.** The input buffer is borrowed. The decoder owns its magic table until deinit. Array readers transfer one slice to the caller. ReadUnique owns its initial array through decoding of both run tables and any failed resize. On successful resize only the resized slice escapes. ReadString frees its decoded codepoints and relinquishes its growable UTF-8 buffer to the caller.

**src/util/runeset.zig.** Sets built by fromInts and filter own their backing slices. When needed, fromInts sorts its own copy in place. Their owners call deinit with the creating allocator. fromSlice borrows sorted immutable storage and its caller manages that lifetime. toArray creates an independent copy.

**src/nf/nf.zig.** An NF owns the version string, rune sets, ranks, decomposition slices and nested recomposition maps. Initialization transfers each decomposition on successful map insertion. Subsequent recomposition failures unwind through the table. Decomposition and composition own their work lists, stack and packed output independently. NFC and NFD transfer a fresh slice even for ASCII input.

**src/ensip15/types.zig.** OutputToken and EmojiSequence describe slices whose lifetimes are managed by the creating pipeline or specification table. Emoji trie nodes borrow the sequence table. Each populated child map slot owns one initialized child. A failed child allocation removes the reserved slot before recursive cleanup visits the map.

**src/ensip15/init.zig.** Named characters transfer their strings on insertion. Mapped rows track both initialized and transferred prefixes so cleanup frees only initialized, locally owned rows. Groups adopt both sets and their names on append. Emoji recursion transfers nested slices together after successful appendSlice. Whole records own both rune sets and each per-key complement array. Confusable index values borrow the whole's storage. Temporary extents own their group and codepoint maps. Emoji tree construction reserves room before iterating a slice of the same growing node list. Its root owns all partially constructed children on error.

**src/ensip15/ensip15.zig.** The owned context retains its allocator and releases each table through deinit. Synthetic groups own their allocated records, ASCII owns its filtered primary set, and Latin/Greek point into the group array. Initialization stages register cleanup as ownership becomes available. The transform arena owns codepoints, tokens, normalization and validation scratch for one label. It resets after encoding into the caller allocator. Each appended encoded label is freed after joining. Only the joined output escapes. Group intersection and whole-confusable checks retain pointers to immutable tables for the duration of the call.

**src/ensip15/utils.zig.** The caller owns the display helper results. Allocation failure tests cover intermediate lists and both returned buffers. split allocates the outer list of borrowed name slices. join and flattenTokens allocate contiguous copies. Formatting helpers grow the caller's list or transfer their own output with toOwnedSlice. uniqueRunes owns its temporary membership map and transfers the ordered output.

**src/root.zig and src/ensip15/errors.zig.** A process-lifetime arena owns the shared context. The thread winning callOnce populates it before publishing the ready state. Convenience functions borrow this context and allocate each result through the caller allocator. Error declarations carry no storage ownership.

**src/root_c.zig and include/z_ens_normalize.h.** zens_init selects the global allocator. zens_deinit requires all clients quiescent and all outstanding buffers released. zens_normalize and zens_beautify borrow input through the call. For a zero length the pointer must address a NUL-terminated buffer. Success transfers a single pointer/length pair, or null/zero for empty output. Errors return null/zero. zens_free consumes that pair exactly once through the matching global allocator. zens_alloc and zens_dealloc use identical minimum allocation lengths, including zero requests. The caller supplies writable result storage for zens_normalize_into and zens_beautify_into. zens_free_result releases the result payload, and the caller releases its own struct storage. zens_error_message returns a borrowed static C string. The release panic handler writes a borrowed message and allocates nothing.

## Source registry

| Source | SHA-256 | Direct calls | Exported functions |
| --- | --- | --- | --- |
| `src/ensip15/ensip15.zig` | `c079b416a143649e79d84ae2d859a894a9b919df7cc4d8ba971b1d2fe296bb55` | alloc×2, append×8, appendAssumeCapacity×1, appendSlice×3, create×3, deinit×48, destroy×6, dupe×1, ensureTotalCapacity×1, ensureTotalCapacityPrecise×1, free×36, put×6, reset×1, toOwnedSlice×4 | — |
| `src/ensip15/errors.zig` | `8b2ec55f08f07ebeb0cbcfe8024c43c92788cbd313df5272e51f86a6bede92d4` | — | — |
| `src/ensip15/init.zig` | `d4f22b8232cfee43a8f123b1bc75e3bd35a1a62af36d494ef24f7d9aa30b5aab` | alloc×4, append×6, appendAssumeCapacity×2, appendSlice×3, create×2, deinit×26, destroy×3, dupe×1, ensureUnusedCapacity×2, free×27, put×8, toOwnedSlice×4 | — |
| `src/ensip15/types.zig` | `4e4bc588b326f1d34075e7619d1f2816f12630f65db889675e53ed50e5cc2274` | create×1, getOrPut×1 | — |
| `src/ensip15/utils.zig` | `48b15ae38b8f25d17351e5b04dd9db9bda2c1fd6285ac490e9ca683d2232354c` | alloc×5, append×7, appendSlice×2, deinit×5, free×7, getOrPut×1, print×1, toOwnedSlice×4 | — |
| `src/nf/nf.zig` | `7f4ffa968b1aec7fd23be9dc805934ed5207dd39e43077e9b5845aba531ae2cf` | alloc×3, append×8, appendSlice×3, deinit×17, dupe×2, ensureTotalCapacity×2, free×16, getOrPut×1, put×4, toOwnedSlice×2 | — |
| `src/root.zig` | `cef69c2578131ce09172415220ea5561ab7f946a5c2721e1344bf0dbc2b7ce54` | — | — |
| `src/root_c.zig` | `595c881ae9316366838b60c952c102054ec2347c36bff26564bb798462d7a099` | alloc×1, deinit×1, free×4 | zens_init, zens_deinit, zens_normalize, zens_beautify, zens_free, zens_error_message, zens_alloc, zens_dealloc, zens_normalize_into, zens_beautify_into, zens_free_result |
| `src/util/decoder.zig` | `0cb4511555b63ba075056d1afcabba8d169d5229d31b36408c1457e4e69cf839` | alloc×1, append×1, appendSlice×1, deinit×2, free×5, realloc×1, toOwnedSlice×2 | — |
| `src/util/runeset.zig` | `aac5a7584aeb28a60c2117c8480a15daf935a70777deef4b21fc12cb8e13f298` | alloc×1, append×1, deinit×1, dupe×1, free×1, toOwnedSlice×1 | — |
| `include/z_ens_normalize.h` | `82c2ae447848a0b57930586068c9d543c6c2d81f5cbc5e54c1cd3225c7c4029a` | C declarations | — |

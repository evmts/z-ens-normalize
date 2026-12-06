const std = @import("std");
const ens = @import("z_ens_normalize");
const allocator = std.testing.allocator;

const seed_corpus = [_][]const u8{
    "",
    ".",
    "..",
    ".eth",
    "eth.",
    "Nick.ETH",
    "Sub.Domain.Vitalik.ETH",
    "xn--test.eth",
    "ab--cd.eth",
    "_leading.eth",
    "__ok.eth",
    "bad_underscore.eth",
    "trailing_.eth",
    "Cafe\u{0301}.ETH",
    "caf\u{00e9}.eth",
    "\u{200d}a.eth",
    "a\u{200d}\u{200d}b.eth",
    "a\u{200d}.eth",
    "\u{0301}a.eth",
    "🚀\u{0301}.eth",
    "e\u{0301}\u{0301}.eth",
    "e\u{0300}\u{0301}\u{0302}\u{0303}\u{0304}.eth",
    "\u{0430}.eth", // Cyrillic whole-script confusable
    "a\u{0430}.eth", // Latin + Cyrillic illegal mixture
    "🏴‍☠️.ξ.eth",
    "🚀RaFFY🚴‍♂️.eTh",
    "한글.eth",
    "\u{00ad}.eth",
    "a\xe2\x82", // truncated UTF-8
    "\xff\xfe\xfd", // invalid UTF-8 bytes
    "a\xc0\xaf.eth", // overlong UTF-8
};

fn checkName(input: []const u8) !void {
    const normalized = ens.normalize(allocator, input) catch |err| {
        if (err == error.OutOfMemory) return err;
        try std.testing.expectError(err, ens.beautify(allocator, input));
        return;
    };
    defer allocator.free(normalized);
    try std.testing.expect(std.unicode.utf8ValidateSlice(normalized));

    // Dot separator count is preserved across valid normalization.
    try std.testing.expectEqual(
        std.mem.count(u8, input, "."),
        std.mem.count(u8, normalized, "."),
    );

    // normalize is idempotent: normalize(normalize(x)) == normalize(x)
    const repeated = try ens.normalize(allocator, normalized);
    defer allocator.free(repeated);
    try std.testing.expectEqualStrings(normalized, repeated);

    const beautiful = try ens.beautify(allocator, input);
    defer allocator.free(beautiful);
    try std.testing.expect(std.unicode.utf8ValidateSlice(beautiful));

    // beautify is idempotent: beautify(beautify(x)) == beautify(x)
    const rebeautified = try ens.beautify(allocator, beautiful);
    defer allocator.free(rebeautified);
    try std.testing.expectEqualStrings(beautiful, rebeautified);

    // normalize(beautify(x)) == normalize(x)
    const canonical = try ens.normalize(allocator, beautiful);
    defer allocator.free(canonical);
    try std.testing.expectEqualStrings(normalized, canonical);
}

fn checkNFBytes(nf: *const ens.NF, raw: []const u8) !void {
    var cps_buf: [64]u21 = undefined;
    var n: usize = 0;
    var i: usize = 0;
    while (i + 2 < raw.len and n < cps_buf.len) : (i += 3) {
        const raw_cp: u24 = (@as(u24, raw[i]) << 16) | (@as(u24, raw[i + 1]) << 8) | @as(u24, raw[i + 2]);
        const bounded: u21 = @intCast(raw_cp % 0x110000);
        // Skip UTF-16 surrogate range U+D800..U+DFFF (not valid Unicode scalar values).
        if (bounded >= 0xD800 and bounded <= 0xDFFF) continue;
        cps_buf[n] = bounded;
        n += 1;
    }
    const cps = cps_buf[0..n];

    const nfc1 = try nf.nfc(allocator, cps);
    defer allocator.free(nfc1);
    const nfd1 = try nf.nfd(allocator, cps);
    defer allocator.free(nfd1);

    const nfc2 = try nf.nfc(allocator, nfc1);
    defer allocator.free(nfc2);
    try std.testing.expectEqualSlices(u21, nfc1, nfc2);

    const nfd2 = try nf.nfd(allocator, nfd1);
    defer allocator.free(nfd2);
    try std.testing.expectEqualSlices(u21, nfd1, nfd2);

    const nfc_of_nfd = try nf.nfc(allocator, nfd1);
    defer allocator.free(nfc_of_nfd);
    try std.testing.expectEqualSlices(u21, nfc1, nfc_of_nfd);

    const nfd_of_nfc = try nf.nfd(allocator, nfc1);
    defer allocator.free(nfd_of_nfc);
    try std.testing.expectEqualSlices(u21, nfd1, nfd_of_nfc);
}

test "native std.testing.fuzz target for ENSIP-15 normalize and beautify" {
    if (comptime @hasDecl(std.testing, "Smith")) {
        const Harness = struct {
            fn testOne(_: void, smith: *std.testing.Smith) anyerror!void {
                var buf: [128]u8 = undefined;
                const len = smith.sliceWithHash(&buf, 0x454e5331);
                try checkName(buf[0..len]);
            }
        };
        try std.testing.fuzz({}, Harness.testOne, .{ .corpus = &seed_corpus });
    } else {
        const Harness = struct {
            fn testOne(_: void, input: []const u8) anyerror!void {
                try checkName(input);
            }
        };
        try std.testing.fuzz({}, Harness.testOne, .{ .corpus = &seed_corpus });
    }
}

test "native std.testing.fuzz target for Unicode NF algebraic laws" {
    var nf = try ens.NF.init(allocator);
    defer nf.deinit(allocator);

    const nf_corpus = [_][]const u8{
        "",
        "\x00\x00a\x00\x03\x01",
        "\x00\x00\xe9\x00\xac\x00\x00\x11\x00\x00\x11\x61\x00\x11\xa8",
        "\x00\x09\x58\x00\x1e\x0b\x00\x03\x23\x00\x03\x08",
    };

    if (comptime @hasDecl(std.testing, "Smith")) {
        const Harness = struct {
            fn testOne(ctx: *const ens.NF, smith: *std.testing.Smith) anyerror!void {
                var buf: [192]u8 = undefined;
                const len = smith.sliceWithHash(&buf, 0x4e463031);
                try checkNFBytes(ctx, buf[0..len]);
            }
        };
        try std.testing.fuzz(&nf, Harness.testOne, .{ .corpus = &nf_corpus });
    } else {
        const Harness = struct {
            fn testOne(ctx: *const ens.NF, input: []const u8) anyerror!void {
                try checkNFBytes(ctx, input);
            }
        };
        try std.testing.fuzz(&nf, Harness.testOne, .{ .corpus = &nf_corpus });
    }
}

test "normalization properties over generated ENS labels and arbitrary bytes" {
    const fragments = [_][]const u8{ "ABC", "0", "-", "_", ".", "eth", "é", "e\u{301}", "ξ", "Ξ", "α", "猫", "🏴‍☠️", "\u{200d}", "\u{00ad}" };
    var prng = std.Random.DefaultPrng.init(0x454e5349503135);
    const random = prng.random();
    var buffer: [128]u8 = undefined;

    for (0..4096) |_| {
        const raw = buffer[0..random.intRangeAtMost(usize, 0, buffer.len)];
        random.bytes(raw);
        try checkName(raw);

        var len: usize = 0;
        for (0..random.intRangeAtMost(usize, 0, 8)) |_| {
            const fragment = fragments[random.uintLessThan(usize, fragments.len)];
            @memcpy(buffer[len..][0..fragment.len], fragment);
            len += fragment.len;
        }
        try checkName(buffer[0..len]);
    }
}

test "Unicode NF algebraic laws (idempotence and cross-form equivalence)" {
    var nf = try ens.NF.init(allocator);
    defer nf.deinit(allocator);

    const alphabet = [_]u21{
        'a',    'e',    'o',    'u',
        0x0300, 0x0301, 0x0308, 0x0323,
        0x00E9, 0x1E0B, 0xAC00, 0xAC01,
        0x1100, 0x1161, 0x11A8, 0x0958,
    };

    var prng = std.Random.DefaultPrng.init(0x4e4654455354);
    const random = prng.random();
    var input_buf: [16]u21 = undefined;

    for (0..512) |_| {
        const n = random.intRangeAtMost(usize, 0, input_buf.len);
        for (0..n) |i| {
            input_buf[i] = alphabet[random.uintLessThan(usize, alphabet.len)];
        }
        const cps = input_buf[0..n];

        const nfc1 = try nf.nfc(allocator, cps);
        defer allocator.free(nfc1);
        const nfd1 = try nf.nfd(allocator, cps);
        defer allocator.free(nfd1);

        // Idempotence: NFC(NFC(x)) == NFC(x) and NFD(NFD(x)) == NFD(x)
        const nfc2 = try nf.nfc(allocator, nfc1);
        defer allocator.free(nfc2);
        try std.testing.expectEqualSlices(u21, nfc1, nfc2);

        const nfd2 = try nf.nfd(allocator, nfd1);
        defer allocator.free(nfd2);
        try std.testing.expectEqualSlices(u21, nfd1, nfd2);

        // Cross-form equivalence: NFC(NFD(x)) == NFC(x) and NFD(NFC(x)) == NFD(x)
        const nfc_of_nfd = try nf.nfc(allocator, nfd1);
        defer allocator.free(nfc_of_nfd);
        try std.testing.expectEqualSlices(u21, nfc1, nfc_of_nfd);

        const nfd_of_nfc = try nf.nfd(allocator, nfc1);
        defer allocator.free(nfd_of_nfc);
        try std.testing.expectEqualSlices(u21, nfd1, nfd_of_nfc);
    }
}

test "normalization and beautification clean up after allocation failure" {
    _ = ens.shared();
    try std.testing.checkAllAllocationFailures(allocator, normalizeWithAllocator, .{});
    try std.testing.checkAllAllocationFailures(allocator, beautifyWithAllocator, .{});
    try std.testing.checkAllAllocationFailures(allocator, invalidNameWithAllocator, .{});
}

fn normalizeWithAllocator(test_allocator: std.mem.Allocator) !void {
    const result = try ens.normalize(test_allocator, "🏴‍☠️.café.eth");
    defer test_allocator.free(result);
    try std.testing.expectEqualStrings("🏴‍☠.café.eth", result);
}

fn beautifyWithAllocator(test_allocator: std.mem.Allocator) !void {
    const result = try ens.beautify(test_allocator, "🏴‍☠.ξ.eth");
    defer test_allocator.free(result);
    try std.testing.expectEqualStrings("🏴‍☠️.Ξ.eth", result);
}

fn invalidNameWithAllocator(test_allocator: std.mem.Allocator) !void {
    const res = ens.normalize(test_allocator, "caf\u{00e9}.ab--cd.eth");
    if (res) |out| {
        test_allocator.free(out);
        return error.TestUnexpectedResult;
    } else |err| {
        if (err == error.OutOfMemory) return error.OutOfMemory;
        try std.testing.expectEqual(error.InvalidLabelExtension, err);
    }
}

test "truncated UTF-8 returns a validation error" {
    try std.testing.expectError(error.InvalidUtf8, ens.normalize(allocator, "a\xe2\x82"));
}

const HavocWorker = struct {
    seed: u64,
    failure: ?anyerror = null,
    completed: usize = 0,

    fn run(worker: *HavocWorker) void {
        var prng = std.Random.DefaultPrng.init(worker.seed);
        const random = prng.random();
        var bytes: [128]u8 = undefined;
        for (0..2048) |_| {
            const seed = seed_corpus[random.uintLessThan(usize, seed_corpus.len)];
            @memcpy(bytes[0..seed.len], seed);
            const index = random.uintLessThan(usize, seed.len + 1);
            bytes[index] = random.int(u8);
            checkName(bytes[0..@max(index + 1, seed.len)]) catch |err| {
                worker.failure = err;
                return;
            };
            worker.completed += 1;
        }
    }
};

test "concurrent seeded UTF-8 mutations" {
    var workers: [4]HavocWorker = undefined;
    var threads: [workers.len]std.Thread = undefined;
    var spawned: usize = 0;
    errdefer for (threads[0..spawned]) |thread| thread.join();
    for (&workers, &threads, 0..) |*worker, *thread, i| {
        worker.* = .{ .seed = 0x454e5300 + i };
        thread.* = try std.Thread.spawn(.{}, HavocWorker.run, .{worker});
        spawned += 1;
    }
    for (threads) |thread| thread.join();
    spawned = 0;
    var completed: usize = 0;
    for (workers) |worker| {
        if (worker.failure) |err| return err;
        completed += worker.completed;
    }
    try std.testing.expectEqual(@as(usize, 8192), completed);
    std.debug.print("Concurrent ENS mutation vectors: {d}\n", .{completed});
}

fn nfWithAllocator(test_allocator: std.mem.Allocator, nf: *const ens.NF) !void {
    const cps = [_]u21{ 0xAC01, 0x00E9, 0x0323, 0x0301 };
    const decomposed = try nf.nfd(test_allocator, &cps);
    defer test_allocator.free(decomposed);
    const composed = try nf.nfc(test_allocator, decomposed);
    defer test_allocator.free(composed);
    try std.testing.expectEqual(@as(u21, 0xAC01), composed[0]);
}

test "Hangul and combining-mark normalization unwind on every allocation failure" {
    var nf = try ens.NF.init(allocator);
    defer nf.deinit(allocator);
    try std.testing.checkAllAllocationFailures(allocator, nfWithAllocator, .{&nf});
}

const std = @import("std");
const ens = @import("z_ens_normalize");
const allocator = std.testing.allocator;

fn checkName(input: []const u8) !void {
    const normalized = ens.normalize(allocator, input) catch |err| {
        if (err == error.OutOfMemory) return err;
        try std.testing.expectError(err, ens.beautify(allocator, input));
        return;
    };
    defer allocator.free(normalized);
    try std.testing.expect(std.unicode.utf8ValidateSlice(normalized));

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

test "truncated UTF-8 returns a validation error" {
    try std.testing.expectError(error.InvalidUtf8, ens.normalize(allocator, "a\xe2\x82"));
}

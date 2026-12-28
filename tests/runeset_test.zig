//! Properties of RuneSet filtering, membership and slice ownership.
//! Run with `zig build test`.

const std = @import("std");
const RuneSet = @import("runeset").RuneSet;
const testing = std.testing;

const alphabet = [_]u21{ 0, 2, 0x10000, 0x10ffff };
const gaps = [_]u21{ 1, 3, 0xffff, 0x10001, 0x10fffe };
const mask_count = 1 << alphabet.len;

fn selected(mask: usize, index: usize) bool {
    return (mask & (@as(usize, 1) << @intCast(index))) != 0;
}

fn Subset(comptime mask: usize) type {
    return struct {
        fn keep(cp: u21) bool {
            for (alphabet, 0..) |symbol, i| {
                if (cp == symbol) return selected(mask, i);
            }
            return false;
        }
    };
}

/// One predicate for every subset of the alphabet.
const predicates = blk: {
    var table: [mask_count]*const fn (u21) bool = undefined;
    for (&table, 0..) |*slot, mask| slot.* = &Subset(mask).keep;
    break :blk table;
};

fn isEven(cp: u21) bool {
    return cp % 2 == 0;
}

test "every filter keeps exact multiplicities, order and membership" {
    // Each base-3 digit of code is the multiplicity of one alphabet symbol.
    // The oracle expands those counts and never searches or sorts a slice.
    for (0..81) |code| {
        var counts: [alphabet.len]usize = undefined;
        var rest = code;
        for (&counts) |*count| {
            count.* = rest % 3;
            rest /= 3;
        }
        var descending: [2 * alphabet.len]i32 = undefined;
        var total: usize = 0;
        for (0..alphabet.len) |i| {
            const symbol = alphabet.len - 1 - i;
            for (0..counts[symbol]) |_| {
                descending[total] = alphabet[symbol];
                total += 1;
            }
        }

        for (predicates, 0..) |predicate, mask| {
            errdefer std.debug.print("failing case: code={d} mask={d}\n", .{ code, mask });
            var expected: [2 * alphabet.len]u21 = undefined;
            var len: usize = 0;
            for (alphabet, counts, 0..) |symbol, count, i| {
                if (!selected(mask, i)) continue;
                for (0..count) |_| {
                    expected[len] = symbol;
                    len += 1;
                }
            }

            // The source is freed first, so the result must own its storage.
            const filtered = blk: {
                const source = try RuneSet.fromInts(testing.allocator, descending[0..total]);
                defer source.deinit(testing.allocator);
                break :blk try source.filter(testing.allocator, predicate);
            };
            defer filtered.deinit(testing.allocator);
            try testing.expectEqualSlices(u21, expected[0..len], filtered.runes);
            for (alphabet, counts, 0..) |symbol, count, i| {
                try testing.expectEqual(count != 0 and selected(mask, i), filtered.contains(symbol));
            }
            for (gaps) |gap| try testing.expect(!filtered.contains(gap));
        }
    }
}

test "fromSlice borrows its window while filter and toArray copy" {
    var backing = [_]u21{ 2, 4, 4, 5, 8, 10 };
    const set = RuneSet.fromSlice(backing[1..5]);
    try testing.expectEqual(@intFromPtr(&backing[1]), @intFromPtr(set.runes.ptr));
    try testing.expectEqual(@as(usize, 4), set.runes.len);
    // Values just outside the borrowed window are not members.
    try testing.expect(!set.contains(2));
    try testing.expect(!set.contains(10));

    const evens = try set.filter(testing.allocator, isEven);
    defer evens.deinit(testing.allocator);
    const clone = try set.toArray(testing.allocator);
    defer testing.allocator.free(clone);

    backing[4] = 9;
    try testing.expect(set.contains(9));
    try testing.expect(!set.contains(8));
    try testing.expectEqualSlices(u21, &.{ 4, 4, 8 }, evens.runes);
    try testing.expectEqualSlices(u21, &.{ 4, 4, 5, 8 }, clone);

    @memset(clone, 0);
    try testing.expectEqualSlices(u21, &.{ 4, 4, 5, 9 }, set.runes);
}

fn exerciseAllocations(allocator: std.mem.Allocator) !void {
    // 99, 99, 98, 98, ..., 0, 0 is large enough to make filter grow repeatedly.
    var ints: [200]i32 = undefined;
    var sorted: [200]u21 = undefined;
    for (&ints, &sorted, 0..) |*value, *rune, i| {
        value.* = @intCast((ints.len - 1 - i) / 2);
        rune.* = @intCast(i / 2);
    }
    var evens: [100]u21 = undefined;
    for (&evens, 0..) |*rune, i| rune.* = @intCast((i / 2) * 2);

    const set = try RuneSet.fromInts(allocator, &ints);
    defer set.deinit(allocator);
    const filtered = set.filter(allocator, isEven) catch |err| {
        try testing.expectEqualSlices(u21, &sorted, set.runes);
        return err;
    };
    defer filtered.deinit(allocator);
    const clone = try filtered.toArray(allocator);
    defer allocator.free(clone);

    try testing.expectEqualSlices(u21, &sorted, set.runes);
    try testing.expectEqualSlices(u21, &evens, filtered.runes);
    try testing.expectEqualSlices(u21, &evens, clone);
}

test "construction, filtering and cloning unwind on every allocation failure" {
    try testing.checkAllAllocationFailures(testing.allocator, exerciseAllocations, .{});
}

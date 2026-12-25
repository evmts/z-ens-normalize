const std = @import("std");
const ens = @import("z_ens_normalize");

const Case = struct { in: []const u8, want: anyerror![]const u8 };

const cases = [_]Case{
    .{ .in = "Nick.ETH", .want = "nick.eth" },
    .{ .in = "Cafe\u{301}.ETH", .want = "caf\u{e9}.eth" },
    .{ .in = "a..eth", .want = error.EmptyLabel },
    .{ .in = "ab--test.eth", .want = error.InvalidLabelExtension },
    .{ .in = "test@example.eth", .want = error.DisallowedCharacter },
};

pub fn main() !void {
    var gpa: std.heap.DebugAllocator(.{}) = .{};
    const a = gpa.allocator();

    for (cases) |c| {
        if (ens.normalize(a, c.in)) |out| {
            defer a.free(out);
            // Correct bytes, and normalizing twice changes nothing.
            try std.testing.expectEqualStrings(try c.want, out);
            const again = try ens.normalize(a, out);
            defer a.free(again);
            try std.testing.expectEqualStrings(out, again);
            std.debug.print("ok   {s} -> {s}\n", .{ c.in, out });
        } else |err| {
            if (c.want) |_| return err else |want| try std.testing.expectEqual(want, err);
            std.debug.print("deny {s} -> {s}\n", .{ c.in, @errorName(err) });
        }
    }
    if (gpa.deinit() == .leak) return error.Leak;
    std.debug.print("{d} cases as expected, no leaks\n", .{cases.len});
}

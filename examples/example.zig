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

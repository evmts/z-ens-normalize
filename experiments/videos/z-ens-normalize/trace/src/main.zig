//! Table probe for the engineering video. The pipeline's private functions are
//! not callable from outside, so this walks the same public context tables in the
//! same order as Ensip15.transform and then compares with the real normalize().
const std = @import("std");
const ens = @import("z_ens_normalize");
const p = std.debug.print;

fn list(cps: []const u21) void {
    p("[", .{});
    for (cps, 0..) |cp, i| p("{s}\"U+{X:0>4}\"", .{ if (i > 0) "," else "", cp });
    p("]", .{});
}

pub fn main() !void {
    var arena = std.heap.ArenaAllocator.init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const e = ens.shared();
    const input = "Cafe\u{301}.ETH";
    p("{{\"input_bytes\":{d},\"group_count\":{d},\"mapped_count\":{d},\"emoji_count\":{d},\"whole_count\":{d},\"labels\":[", .{ input.len, e.groups.len, e.mapped.count(), e.emojis.len, e.wholes.len });
    var out: std.ArrayListUnmanaged(u8) = .empty;
    var labels = std.mem.splitScalar(u8, input, '.');
    var li: usize = 0;
    while (labels.next()) |label| : (li += 1) {
        if (li > 0) {
            p(",", .{});
            try out.append(a, '.');
        }
        // utf8ToUtf32 + the tokenizer's valid / mapped / ignored decision
        var cps: std.ArrayListUnmanaged(u21) = .empty;
        var buf: std.ArrayListUnmanaged(u21) = .empty;
        var it = (try std.unicode.Utf8View.init(label)).iterator();
        p("{{\"steps\":[", .{});
        while (it.nextCodepoint()) |cp| {
            if (cps.items.len > 0) p(",", .{});
            try cps.append(a, cp);
            var kind: []const u8 = "valid";
            if (e.possibly_valid.contains(cp)) {
                try buf.append(a, cp);
            } else if (e.mapped.get(cp)) |m| {
                kind = "mapped";
                try buf.appendSlice(a, m);
            } else return error.UnexpectedInput;
            p("{{\"cp\":\"U+{X:0>4}\",\"kind\":\"{s}\"}}", .{ cp, kind });
        }
        const nfc = try e.nf.?.nfc(a, buf.items);
        p("],\"buf\":", .{});
        list(buf.items);
        p(",\"nfc\":", .{});
        list(nfc);
        var ascii = true;
        for (nfc) |cp| ascii = ascii and cp < 0x80;
        p(",\"ascii\":{},\"groups\":[", .{ascii});
        if (!ascii) {
            // determineGroup: survivors after each codepoint, stop at one
            var alive: std.ArrayListUnmanaged(usize) = .empty;
            for (0..e.groups.len) |i| try alive.append(a, i);
            for (nfc, 0..) |cp, n| {
                var next: usize = 0;
                for (alive.items) |g| if (e.groups[g].contains(cp)) {
                    alive.items[next] = g;
                    next += 1;
                };
                alive.shrinkRetainingCapacity(next);
                p("{s}{{\"cp\":\"U+{X:0>4}\",\"left\":{d},\"first\":\"{s}\"}}", .{ if (n > 0) "," else "", cp, next, e.groups[alive.items[0]].name });
                if (next == 1) break;
            }
        }
        // checkWhole: how each codepoint is classified, stop at the first unique one
        p("],\"whole\":[", .{});
        if (!ascii) for (nfc, 0..) |cp, n| {
            const kind: []const u8 = if (e.confusables.contains(cp)) "confusable" else if (e.unique_non_confusables.contains(cp)) "unique" else "shared";
            p("{s}{{\"cp\":\"U+{X:0>4}\",\"kind\":\"{s}\"}}", .{ if (n > 0) "," else "", cp, kind });
            if (std.mem.eql(u8, kind, "unique")) break;
        };
        p("]}}", .{});
        for (nfc) |cp| {
            var b: [4]u8 = undefined;
            try out.appendSlice(a, b[0..try std.unicode.utf8Encode(cp, &b)]);
        }
    }
    const real = try ens.normalize(a, input);
    p("],\"normalize\":\"{s}\",\"output_bytes\":{d},\"probe_matches\":{}}}\n", .{ real, real.len, std.mem.eql(u8, real, out.items) });
    if (!std.mem.eql(u8, real, out.items)) return error.ProbeMismatch;
}

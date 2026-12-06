const std = @import("std");
const builtin = @import("builtin");
const ens = @import("z_ens_normalize");

fn nowNs() u64 {
    var ts: std.c.timespec = undefined;
    if (std.c.clock_gettime(std.c.CLOCK.MONOTONIC, &ts) != 0) @panic("clock_gettime failed");
    return @as(u64, @intCast(ts.sec)) * 1_000_000_000 + @as(u64, @intCast(ts.nsec));
}

const BenchStats = struct {
    name: []const u8,
    samples: usize,
    batch: usize,
    p50_ns: f64,
    p95_ns: f64,
    p99_ns: f64,
    iqr_ns: f64,
    mean_ns: f64,
    ops_per_sec: f64,
};

fn computeStats(name: []const u8, batch: usize, sample_ns: []u64) BenchStats {
    std.mem.sort(u64, sample_ns, {}, comptime std.sort.asc(u64));
    const n = sample_ns.len;
    var sum: u128 = 0;
    for (sample_ns) |s| sum += s;

    const batch_f: f64 = @floatFromInt(batch);
    const mean_ns = (@as(f64, @floatFromInt(sum)) / @as(f64, @floatFromInt(n))) / batch_f;
    const p50_ns = @as(f64, @floatFromInt(sample_ns[(n * 50) / 100])) / batch_f;
    const p95_ns = @as(f64, @floatFromInt(sample_ns[@min(n - 1, (n * 95) / 100)])) / batch_f;
    const p99_ns = @as(f64, @floatFromInt(sample_ns[@min(n - 1, (n * 99) / 100)])) / batch_f;
    const ops_per_sec = if (mean_ns > 0.0) 1_000_000_000.0 / mean_ns else 0.0;

    return .{
        .name = name,
        .samples = n,
        .batch = batch,
        .p50_ns = p50_ns,
        .p95_ns = p95_ns,
        .p99_ns = p99_ns,
        .iqr_ns = @as(f64, @floatFromInt(sample_ns[n * 3 / 4] - sample_ns[n / 4])) / batch_f,
        .mean_ns = mean_ns,
        .ops_per_sec = ops_per_sec,
    };
}

fn printStats(s: BenchStats) void {
    std.debug.print(
        "{s:<28} p50={d:>9.1} ns  p95={d:>9.1} ns  p99={d:>9.1} ns  IQR={d:>9.1} ns  mean={d:>9.1} ns  {d:>10.0} ops/s\n",
        .{ s.name, s.p50_ns, s.p95_ns, s.p99_ns, s.iqr_ns, s.mean_ns, s.ops_per_sec },
    );
}

const NameCase = struct {
    name: []const u8,
    input: []const u8,
    expected: anyerror![]const u8,
    beautify: bool = false,
};

const names = [_]NameCase{
    .{ .name = "normalize/ascii-short", .input = "Nick.ETH", .expected = "nick.eth" },
    .{ .name = "normalize/ascii-multilabel", .input = "Sub.Domain.Vitalik.ETH", .expected = "sub.domain.vitalik.eth" },
    .{ .name = "normalize/unicode-combining", .input = "Cafe\u{0301}.ETH", .expected = "café.eth" },
    .{ .name = "normalize/emoji-mixed", .input = "🚀RaFFY🏴‍☠️.ETH", .expected = "🚀raffy🏴‍☠.eth" },
    .{ .name = "normalize/invalid-ext", .input = "ab--invalid.eth", .expected = error.InvalidLabelExtension },
    .{ .name = "normalize/invalid-utf8", .input = "a\x80\xff.eth", .expected = error.InvalidUtf8 },
    .{ .name = "beautify/emoji-greek", .input = "🏴‍☠.ξ.eth", .expected = "🏴‍☠️.Ξ.eth", .beautify = true },
};
const decomposed = [_]u21{ 'C', 'a', 'f', 'e', 0x0301, 0x1100, 0x1161, 0x11A8, 'o', 0x0308 };
const composed = [_]u21{ 'C', 'a', 'f', 0x00E9, 0xAC01, 0x00F6 };
const forms = [_][]const u8{ "nf/nfc-decomposed", "nf/nfd-composed" };

fn runCase(allocator: std.mem.Allocator, nf: *const ens.NF, index: usize) !void {
    if (index < names.len) {
        const case = names[index];
        const result = if (case.beautify) ens.beautify(allocator, case.input) else ens.normalize(allocator, case.input);
        if (result) |out| {
            defer allocator.free(out);
            const expected = try case.expected;
            if (!std.mem.eql(u8, out, expected)) return error.BenchmarkValidationFailed;
        } else |err| {
            if (case.expected) |_| return err else |expected| if (err != expected) return err;
        }
    } else {
        const nfc = index == names.len;
        const out = if (nfc) try nf.nfc(allocator, &decomposed) else try nf.nfd(allocator, &composed);
        defer allocator.free(out);
        const expected: []const u21 = if (nfc) &composed else &decomposed;
        if (!std.mem.eql(u21, out, expected)) return error.BenchmarkValidationFailed;
    }
}

pub fn main() !void {
    const allocator = std.heap.c_allocator;

    // Keep Debug runs fast for CI while giving high-resolution Release benchmarks.
    const is_debug = builtin.mode == @TypeOf(builtin.mode).Debug;
    const warmup: usize = if (is_debug) 32 else 256;
    const samples: usize = if (is_debug) 40 else 200;
    const batch: usize = if (is_debug) 8 else 64;

    const cold_t0 = nowNs();
    const first = try ens.normalize(allocator, "Nick.ETH");
    const cold_ns = nowNs() - cold_t0;
    defer allocator.free(first);
    if (!std.mem.eql(u8, first, "nick.eth")) return error.BenchmarkValidationFailed;

    var nf = try ens.NF.init(allocator);
    defer nf.deinit(allocator);

    std.debug.print(
        "=== z-ens-normalize Zig Benchmarks (mode={s}, warmup={d}, samples={d}x{d}) ===\n",
        .{ @tagName(builtin.mode), warmup, samples, batch },
    );
    std.debug.print("Cold first-call init + normalize: {d:.2} ms\n", .{@as(f64, @floatFromInt(cold_ns)) / 1e6});

    const cases = names.len + forms.len;
    var timings: [cases][samples]u64 = undefined;
    for (0..warmup) |_| {
        for (0..cases) |index| try runCase(allocator, &nf, index);
    }
    for (0..samples) |round| {
        for (0..cases) |offset| {
            const index = (round + offset) % cases;
            const start = nowNs();
            for (0..batch) |_| try runCase(allocator, &nf, index);
            timings[index][round] = nowNs() - start;
        }
    }
    for (&timings, 0..) |*series, index| {
        const name = if (index < names.len) names[index].name else forms[index - names.len];
        printStats(computeStats(name, batch, series));
    }
}

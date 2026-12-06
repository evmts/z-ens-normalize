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
        .mean_ns = mean_ns,
        .ops_per_sec = ops_per_sec,
    };
}

fn printStats(s: BenchStats) void {
    std.debug.print(
        "{s:<28} p50={d:>9.1} ns  p95={d:>9.1} ns  p99={d:>9.1} ns  mean={d:>9.1} ns  {d:>10.0} ops/s\n",
        .{ s.name, s.p50_ns, s.p95_ns, s.p99_ns, s.mean_ns, s.ops_per_sec },
    );
}

fn benchNormalize(
    allocator: std.mem.Allocator,
    name: []const u8,
    input: []const u8,
    expect_valid: bool,
    warmup: usize,
    samples: usize,
    batch: usize,
) !BenchStats {
    for (0..warmup) |_| {
        if (ens.normalize(allocator, input)) |out| {
            std.mem.doNotOptimizeAway(out.ptr);
            allocator.free(out);
        } else |_| {}
    }

    const timings = try allocator.alloc(u64, samples);
    defer allocator.free(timings);

    for (timings) |*slot| {
        const t0 = nowNs();
        for (0..batch) |_| {
            if (ens.normalize(allocator, input)) |out| {
                if (!expect_valid) return error.UnexpectedValidName;
                std.mem.doNotOptimizeAway(out.ptr);
                allocator.free(out);
            } else |err| {
                if (expect_valid) return err;
                std.mem.doNotOptimizeAway(err);
            }
        }
        slot.* = nowNs() - t0;
    }

    return computeStats(name, batch, timings);
}

fn benchBeautify(
    allocator: std.mem.Allocator,
    name: []const u8,
    input: []const u8,
    warmup: usize,
    samples: usize,
    batch: usize,
) !BenchStats {
    for (0..warmup) |_| {
        const out = try ens.beautify(allocator, input);
        std.mem.doNotOptimizeAway(out.ptr);
        allocator.free(out);
    }

    const timings = try allocator.alloc(u64, samples);
    defer allocator.free(timings);

    for (timings) |*slot| {
        const t0 = nowNs();
        for (0..batch) |_| {
            const out = try ens.beautify(allocator, input);
            std.mem.doNotOptimizeAway(out.ptr);
            allocator.free(out);
        }
        slot.* = nowNs() - t0;
    }

    return computeStats(name, batch, timings);
}

fn benchNF(
    allocator: std.mem.Allocator,
    nf: *const ens.NF,
    name: []const u8,
    cps: []const u21,
    comptime mode: enum { nfc, nfd },
    warmup: usize,
    samples: usize,
    batch: usize,
) !BenchStats {
    for (0..warmup) |_| {
        const out = switch (mode) {
            .nfc => try nf.nfc(allocator, cps),
            .nfd => try nf.nfd(allocator, cps),
        };
        std.mem.doNotOptimizeAway(out.ptr);
        allocator.free(out);
    }

    const timings = try allocator.alloc(u64, samples);
    defer allocator.free(timings);

    for (timings) |*slot| {
        const t0 = nowNs();
        for (0..batch) |_| {
            const out = switch (mode) {
                .nfc => try nf.nfc(allocator, cps),
                .nfd => try nf.nfd(allocator, cps),
            };
            std.mem.doNotOptimizeAway(out.ptr);
            allocator.free(out);
        }
        slot.* = nowNs() - t0;
    }

    return computeStats(name, batch, timings);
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

    const decomposed_cps = [_]u21{ 'C', 'a', 'f', 'e', 0x0301, 0x1100, 0x1161, 0x11A8, 'o', 0x0308 };
    const composed_cps = [_]u21{ 'C', 'a', 'f', 0x00E9, 0xAC01, 0x00F6 };

    const results = [_]BenchStats{
        try benchNormalize(allocator, "normalize/ascii-short", "Nick.ETH", true, warmup, samples, batch),
        try benchNormalize(allocator, "normalize/ascii-multilabel", "Sub.Domain.Vitalik.ETH", true, warmup, samples, batch),
        try benchNormalize(allocator, "normalize/unicode-combining", "Cafe\u{0301}.ETH", true, warmup, samples, batch),
        try benchNormalize(allocator, "normalize/emoji-mixed", "🚀RaFFY🏴‍☠️.ETH", true, warmup, samples, batch),
        try benchNormalize(allocator, "normalize/invalid-ext", "ab--invalid.eth", false, warmup, samples, batch),
        try benchNormalize(allocator, "normalize/invalid-utf8", "a\x80\xff.eth", false, warmup, samples, batch),
        try benchBeautify(allocator, "beautify/emoji-greek", "🏴‍☠.ξ.eth", warmup, samples, batch),
        try benchNF(allocator, &nf, "nf/nfc-decomposed", &decomposed_cps, .nfc, warmup, samples, batch),
        try benchNF(allocator, &nf, "nf/nfd-composed", &composed_cps, .nfd, warmup, samples, batch),
    };

    for (results) |r| printStats(r);
}

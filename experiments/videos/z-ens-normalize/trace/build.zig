const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const ens = b.dependency("z_ens_normalize", .{
        .target = target,
        .optimize = optimize,
    });

    const exe = b.addExecutable(.{
        .name = "ens-trace",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/main.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });
    exe.root_module.addImport("z_ens_normalize", ens.module("z_ens_normalize"));

    const run = b.addRunArtifact(exe);
    b.step("run", "Print the table probe as JSON").dependOn(&run.step);
}

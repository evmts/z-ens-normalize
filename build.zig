const std = @import("std");

pub fn build(b: *std.Build) void {
    // ============================================================
    // 1. Standard Build Options
    // ============================================================
    // Target configuration (native by default, can be cross-compiled)
    const target = b.standardTargetOptions(.{});

    // Optimization level (Debug, ReleaseSafe, ReleaseFast, ReleaseSmall)
    const optimize = b.standardOptimizeOption(.{});

    // ============================================================
    // 2. Main Module Definition
    // ============================================================
    // Create the main library module that can be imported by other projects
    const mod = b.addModule("z_ens_normalize", .{
        .root_source_file = b.path("src/root.zig"),
        .target = target,
        .optimize = optimize,
    });

    // ============================================================
    // 3. Static Library Build (for distribution)
    // ============================================================
    // Build a static library artifact that can be linked into other projects
    const lib = b.addLibrary(.{
        .name = "z_ens_normalize",
        .root_module = mod,
        .linkage = .static,
    });

    // Install the library to zig-out/lib/
    b.installArtifact(lib);

    // ============================================================
    // 4. Test Configuration
    // ============================================================
    // Create test executable that runs all unit tests in the project
    const mod_tests = b.addTest(.{
        .root_module = mod,
    });

    // Create a run step for the tests
    const run_mod_tests = b.addRunArtifact(mod_tests);

    // Define the test step that users can run with "zig build test"
    const test_step = b.step("test", "Run all unit tests");
    test_step.dependOn(&run_mod_tests.step);

    // ============================================================
    // 5. External Test Files (tests/ directory)
    // ============================================================
    // Add external test files that import the main module
    // These tests can access the module via @import("z_ens_normalize")

    const runeset_tests = b.createModule(.{
        .root_source_file = b.path("tests/runeset_test.zig"),
        .target = target,
        .optimize = optimize,
    });
    runeset_tests.addImport("runeset", b.createModule(.{
        .root_source_file = b.path("src/util/runeset.zig"),
        .target = target,
        .optimize = optimize,
    }));
    test_step.dependOn(&b.addRunArtifact(b.addTest(.{ .root_module = runeset_tests })).step);

    // Create test modules
    const ensip15_test_mod = b.createModule(.{
        .root_source_file = b.path("tests/ensip15_test.zig"),
        .target = target,
        .optimize = optimize,
    });
    ensip15_test_mod.addImport("z_ens_normalize", mod);
    // Test data embedded via the build system so the tests need no
    // runtime filesystem access (std.fs.cwd() was removed in Zig 0.16)
    ensip15_test_mod.addAnonymousImport("ensip15-tests.json", .{
        .root_source_file = b.path("test-data/ensip15-tests.json"),
    });

    const nf_test_mod = b.createModule(.{
        .root_source_file = b.path("tests/nf_test.zig"),
        .target = target,
        .optimize = optimize,
    });
    nf_test_mod.addImport("z_ens_normalize", mod);
    nf_test_mod.addAnonymousImport("nf-tests.json", .{
        .root_source_file = b.path("test-data/nf-tests.json"),
    });

    const init_test_mod = b.createModule(.{
        .root_source_file = b.path("tests/init_test.zig"),
        .target = target,
        .optimize = optimize,
    });
    init_test_mod.addImport("z_ens_normalize", mod);

    // ENSIP15 normalization tests
    const ensip15_tests = b.addTest(.{
        .root_module = ensip15_test_mod,
    });
    const run_ensip15_tests = b.addRunArtifact(ensip15_tests);
    test_step.dependOn(&run_ensip15_tests.step);

    // NF normalization tests
    const nf_tests = b.addTest(.{
        .root_module = nf_test_mod,
    });
    const run_nf_tests = b.addRunArtifact(nf_tests);
    test_step.dependOn(&run_nf_tests.step);

    // Init data loading tests
    const init_tests = b.addTest(.{
        .root_module = init_test_mod,
    });
    const run_init_tests = b.addRunArtifact(init_tests);
    test_step.dependOn(&run_init_tests.step);

    // ============================================================
    // 6. C FFI Library
    // ============================================================
    // Build C-compatible library with exported C functions
    const c_mod = b.addModule("z_ens_normalize_c", .{
        .root_source_file = b.path("src/root_c.zig"),
        .target = target,
        .optimize = optimize,
    });
    c_mod.addImport("z_ens_normalize", mod);

    const c_lib = b.addLibrary(.{
        .name = "z_ens_normalize_c",
        .root_module = c_mod,
        .linkage = .static,
    });
    c_mod.link_libc = true;

    // Add build step for C library
    const c_lib_step = b.step("c-lib", "Build C FFI library");
    c_lib_step.dependOn(&b.addInstallArtifact(c_lib, .{}).step);

    // Generate C header file
    const c_header = b.addInstallFile(
        b.path("include/z_ens_normalize.h"),
        "include/z_ens_normalize.h",
    );
    c_lib_step.dependOn(&c_header.step);

    // ============================================================
    // 7. WebAssembly Builds
    // ============================================================
    // WASM freestanding build (for web browsers, Node.js)
    const wasm_target = b.resolveTargetQuery(.{
        .cpu_arch = .wasm32,
        .os_tag = .freestanding,
    });

    const wasm_mod = b.addModule("z_ens_normalize_wasm", .{
        .root_source_file = b.path("src/root_c.zig"),
        .target = wasm_target,
        .optimize = optimize,
    });
    wasm_mod.addImport("z_ens_normalize", mod);

    const wasm_lib = b.addExecutable(.{
        .name = "z_ens_normalize",
        .root_module = wasm_mod,
    });
    wasm_lib.entry = .disabled;
    wasm_lib.rdynamic = true;

    // Add build step for WASM
    const wasm_step = b.step("wasm", "Build WebAssembly module (freestanding)");
    wasm_step.dependOn(&b.addInstallArtifact(wasm_lib, .{}).step);

    // WASI build (WebAssembly System Interface)
    const wasi_target = b.resolveTargetQuery(.{
        .cpu_arch = .wasm32,
        .os_tag = .wasi,
    });

    const wasi_mod = b.addModule("z_ens_normalize_wasi", .{
        .root_source_file = b.path("src/root_c.zig"),
        .target = wasi_target,
        .optimize = optimize,
    });
    wasi_mod.addImport("z_ens_normalize", mod);

    const wasi_lib = b.addExecutable(.{
        .name = "z_ens_normalize_wasi",
        .root_module = wasi_mod,
    });
    wasi_lib.entry = .disabled;
    wasi_lib.rdynamic = true;

    // Add build step for WASI
    const wasi_step = b.step("wasi", "Build WebAssembly module (WASI)");
    wasi_step.dependOn(&b.addInstallArtifact(wasi_lib, .{}).step);

    // Build both WASM variants
    const wasm_all_step = b.step("wasm-all", "Build all WebAssembly variants");
    wasm_all_step.dependOn(wasm_step);
    wasm_all_step.dependOn(wasi_step);

    const fuzz_mod = b.createModule(.{
        .root_source_file = b.path("tests/fuzz_test.zig"),
        .target = target,
        .optimize = optimize,
    });
    fuzz_mod.addImport("z_ens_normalize", mod);
    const fuzz_tests = b.addTest(.{ .root_module = fuzz_mod });
    const fuzz_step = b.step("fuzz", "Run generated ENS input properties");
    fuzz_step.dependOn(&b.addRunArtifact(fuzz_tests).step);

    const c_api_test = addCProgram(b, "c-api-test", "tests/c_api_test.c", c_lib);
    // The WASI module needs no host functions in release builds. Build one here
    // whatever -Doptimize is, so the test below always checks that.
    const wasi_release = b.addExecutable(.{
        .name = "z_ens_normalize_wasi_release",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/root_c.zig"),
            .target = wasi_target,
            .optimize = .ReleaseSmall,
        }),
    });
    wasi_release.entry = .disabled;
    wasi_release.rdynamic = true;
    const wasm_test = b.addSystemCommand(&.{ "node", "tests/wasm_test.mjs" });
    wasm_test.addFileArg(wasm_lib.getEmittedBin());
    wasm_test.addFileArg(wasi_release.getEmittedBin());
    const e2e_step = b.step("e2e", "Run the C ABI and Node.js WebAssembly integration tests");
    e2e_step.dependOn(&b.addRunArtifact(c_api_test).step);
    e2e_step.dependOn(&wasm_test.step);

    // The agent skill shows examples/example.zig and examples/minimal.c with
    // their output. Build and run both, then compare them to the skill.
    const skill_zig_mod = b.createModule(.{
        .root_source_file = b.path("examples/example.zig"),
        .target = target,
        .optimize = optimize,
    });
    skill_zig_mod.addImport("z_ens_normalize", mod);
    const skill_zig = b.addExecutable(.{ .name = "skill-example", .root_module = skill_zig_mod });
    const skill_c = addCProgram(b, "skill-example-c", "examples/minimal.c", c_lib);
    const skill_test = b.addSystemCommand(&.{ "node", "tests/skill_test.mjs" });
    skill_test.addArtifactArg(skill_zig);
    skill_test.addArtifactArg(skill_c);
    const skill_step = b.step("skill", "Run the agent skill's examples and check its tables");
    skill_step.dependOn(&skill_test.step);
    e2e_step.dependOn(&skill_test.step);

    const browser_test = b.addSystemCommand(&.{ "node", "tests/browser_example_test.mjs" });
    browser_test.addFileArg(wasm_lib.getEmittedBin());
    e2e_step.dependOn(&browser_test.step);

    const zig_bench_mod = b.createModule(.{
        .root_source_file = b.path("tests/bench.zig"),
        .target = target,
        .optimize = optimize,
        .link_libc = true,
    });
    zig_bench_mod.addImport("z_ens_normalize", mod);
    const zig_benchmark = b.addExecutable(.{
        .name = "zig-benchmark",
        .root_module = zig_bench_mod,
    });

    const benchmark = addCProgram(b, "benchmark", "tests/benchmark.c", c_lib);
    const bench_step = b.step("bench", "Measure ENSIP-15, NF, and C ABI latency and throughput");
    bench_step.dependOn(&b.addRunArtifact(zig_benchmark).step);
    bench_step.dependOn(&b.addRunArtifact(benchmark).step);

    // ============================================================
    // 8. Test Data Copy Step
    // ============================================================
    // Create a step to copy test data files (JSON files) to zig-out/test-data/
    // This is useful for tests that need to load external data files
    const copy_test_data = b.step("copy-test-data", "Copy test data files to zig-out/test-data/");

    const install_test_data = b.addInstallDirectory(.{
        .source_dir = b.path("test-data"),
        .install_dir = .prefix,
        .install_subdir = "test-data",
    });
    copy_test_data.dependOn(&install_test_data.step);
}

fn addCProgram(
    b: *std.Build,
    name: []const u8,
    source: []const u8,
    c_lib: *std.Build.Step.Compile,
) *std.Build.Step.Compile {
    const module = b.createModule(.{
        .target = c_lib.root_module.resolved_target.?,
        .optimize = c_lib.root_module.optimize,
        .link_libc = true,
    });
    module.addIncludePath(b.path("include"));
    module.addCSourceFile(.{ .file = b.path(source), .flags = &.{ "-Wall", "-Wextra", "-Werror" } });
    module.linkLibrary(c_lib);
    return b.addExecutable(.{ .name = name, .root_module = module });
}

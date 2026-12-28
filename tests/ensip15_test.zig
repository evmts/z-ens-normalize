//! ENSIP15 Normalization Test Suite
//!
//! This test file validates the complete ENS normalization pipeline by running
//! all official ENSIP-15 test cases against the implementation.
//!
//! Test Structure:
//! - Reads test-data/ensip15-tests.json using @embedFile
//! - Parses JSON test cases using std.json
//! - Skips first entry (version metadata)
//! - Uses the shared ENSIP15 instance
//! - For each test case: calls normalize()
//! - Validates both success and error cases
//!
//! Memory Management:
//! - Uses std.testing.allocator (detects leaks)
//! - Frees all normalized strings after validation
//! - Parser cleanup with defer parsed.deinit()

const std = @import("std");
const testing = std.testing;
const Allocator = std.mem.Allocator;

// Import ENSIP15 module from the built library
const ens = @import("z_ens_normalize");

test {
    // Shares this module's embedded ENSIP-15 fixtures.
    _ = @import("error_class_test.zig");
}

// ============================================================
// Test Case Structure
// ============================================================

/// Represents a single test case from ensip15-tests.json
const TestCase = struct {
    name: []const u8,
    norm: ?[]const u8 = null,
    @"error": bool = false,
    comment: ?[]const u8 = null,

    // Fields for version metadata (first entry only)
    validated: ?[]const u8 = null,
    built: ?[]const u8 = null,
    cldr: ?[]const u8 = null,
    derived: ?[]const u8 = null,
    ens_hash_base64: ?[]const u8 = null,
    nf_hash_base64: ?[]const u8 = null,
    spec_hash: ?[]const u8 = null,
    unicode: ?[]const u8 = null,
    version: ?[]const u8 = null,
};

// ============================================================
// Helper Functions
// ============================================================

/// Convert codepoint to hex string for debugging
/// Similar to Go's ToHexSequence function
fn codepointToHex(allocator: Allocator, cp: u21) ![]u8 {
    return std.fmt.allocPrint(allocator, "{X}", .{cp});
}

/// Convert string to hex sequence for debugging
/// Example: "abc" -> "61 62 63"
fn toHexSequence(allocator: Allocator, s: []const u8) ![]u8 {
    var result: std.ArrayList(u8) = .empty;
    defer result.deinit(allocator);

    var view = try std.unicode.Utf8View.init(s);
    var iter = view.iterator();
    var first = true;

    while (iter.nextCodepoint()) |cp| {
        if (!first) {
            try result.append(allocator, ' ');
        }
        const hex = try std.fmt.allocPrint(allocator, "{X}", .{cp});
        defer allocator.free(hex);
        try result.appendSlice(allocator, hex);
        first = false;
    }

    return result.toOwnedSlice(allocator);
}

fn printCodepoints(allocator: Allocator, label: []const u8, input: []const u8) void {
    const hex = toHexSequence(allocator, input) catch {
        std.debug.print("{s} codepoints unavailable\n", .{label});
        return;
    };
    defer allocator.free(hex);
    std.debug.print("{s} codepoints: {s}\n", .{ label, hex });
}

/// Print test failure with detailed context
fn printTestFailure(
    allocator: Allocator,
    test_case: TestCase,
    expected: []const u8,
    got: anytype,
    error_msg: []const u8,
) void {
    std.debug.print("\n=== Test Failure ===\n", .{});
    std.debug.print("Input: \"{s}\"\n", .{test_case.name});

    if (test_case.comment) |comment| {
        std.debug.print("Comment: {s}\n", .{comment});
    }

    printCodepoints(allocator, "Input", test_case.name);

    std.debug.print("\nExpected: \"{s}\"\n", .{expected});
    printCodepoints(allocator, "Expected", expected);

    std.debug.print("\nError: {s}\n", .{error_msg});

    // Print what we got (if it's a string)
    if (@TypeOf(got) == []const u8 or @TypeOf(got) == []u8) {
        std.debug.print("Got: \"{s}\"\n", .{got});
        printCodepoints(allocator, "Got", got);
    }

    std.debug.print("====================\n\n", .{});
}

// ============================================================
// Main Test Suite
// ============================================================

test "ENSIP15 normalization test suite" {
    const allocator = testing.allocator;

    // Test data is embedded via an anonymous build-system import
    // (std.fs.cwd() was removed in Zig 0.16)
    const test_data = @embedFile("ensip15-tests.json");

    // Parse JSON test cases
    const parsed = try std.json.parseFromSlice(
        []TestCase,
        allocator,
        test_data,
        .{ .ignore_unknown_fields = true },
    );
    defer parsed.deinit();

    const test_cases = parsed.value;

    // Verify we have test cases
    try testing.expect(test_cases.len > 1);

    // First entry is version metadata - skip it
    const metadata = test_cases[0];
    std.debug.print("\nRunning ENSIP15 tests (version: {s})\n", .{
        metadata.version orelse "unknown",
    });
    if (metadata.unicode) |unicode| {
        std.debug.print("Unicode: {s}\n", .{unicode});
    }
    if (metadata.comment) |comment| {
        std.debug.print("Comment: {s}\n\n", .{comment});
    }

    const ensip15 = ens.shared();

    // Track statistics
    var total_tests: usize = 0;
    var passed_tests: usize = 0;
    var failed_tests: usize = 0;
    var error_tests: usize = 0;

    // Run all test cases (skip first entry which is metadata)
    for (test_cases[1..], 0..) |test_case, idx| {
        total_tests += 1;

        const expected = test_case.norm orelse test_case.name;

        const result = ensip15.normalize(allocator, test_case.name);

        if (test_case.@"error") {
            // This test case should fail
            error_tests += 1;

            if (result) |normalized| {
                // Unexpected success - test failed
                defer allocator.free(normalized);
                failed_tests += 1;

                printTestFailure(
                    allocator,
                    test_case,
                    expected,
                    normalized,
                    "Expected error but normalization succeeded",
                );

                // Continue testing other cases rather than stopping
                continue;
            } else |err| {
                if (err == error.OutOfMemory) return err;
                // Expected failure - test passed
                passed_tests += 1;
                if (idx < 10) { // Only print first few successes
                    std.debug.print("PASS (error case {d}): \"{s}\" -> {any}\n", .{
                        idx + 1,
                        test_case.name,
                        err,
                    });
                }
            }
        } else {
            // This test case should succeed
            if (result) |normalized| {
                defer allocator.free(normalized);

                // Compare with expected
                if (std.mem.eql(u8, normalized, expected)) {
                    passed_tests += 1;
                    if (idx < 10) { // Only print first few successes
                        std.debug.print("PASS {d}: \"{s}\" -> \"{s}\"\n", .{
                            idx + 1,
                            test_case.name,
                            normalized,
                        });
                    }
                } else {
                    failed_tests += 1;
                    printTestFailure(
                        allocator,
                        test_case,
                        expected,
                        normalized,
                        "Normalized output does not match expected",
                    );
                }
            } else |err| {
                // Unexpected error - test failed
                failed_tests += 1;
                printTestFailure(
                    allocator,
                    test_case,
                    expected,
                    err,
                    "Unexpected error during normalization",
                );
            }
        }
    }

    // Print summary
    std.debug.print("\n=== Test Summary ===\n", .{});
    std.debug.print("Total: {d}\n", .{total_tests});
    std.debug.print("Passed: {d}\n", .{passed_tests});
    std.debug.print("Failed: {d}\n", .{failed_tests});
    std.debug.print("Error cases: {d}\n", .{error_tests});
    std.debug.print("====================\n", .{});

    try testing.expectEqual(@as(usize, 0), failed_tests);
    try testing.expectEqual(total_tests, passed_tests);
}

// ============================================================
// Helper Tests
// ============================================================

test "hex sequence helper" {
    const allocator = testing.allocator;

    const result = try toHexSequence(allocator, "abc");
    defer allocator.free(result);

    try testing.expectEqualStrings("61 62 63", result);
}

test "hex sequence unicode" {
    const allocator = testing.allocator;

    // Test with emoji
    const result = try toHexSequence(allocator, "🎉");
    defer allocator.free(result);

    try testing.expectEqualStrings("1F389", result);
}

test "test case parsing" {
    const allocator = testing.allocator;

    // Simple JSON test to verify parsing works
    const json_str =
        \\[
        \\  {"name": "test", "norm": "expected", "error": false, "comment": "basic test"}
        \\]
    ;

    const parsed = try std.json.parseFromSlice(
        []TestCase,
        allocator,
        json_str,
        .{ .ignore_unknown_fields = true },
    );
    defer parsed.deinit();

    const cases = parsed.value;
    try testing.expectEqual(@as(usize, 1), cases.len);
    try testing.expectEqualStrings("test", cases[0].name);
    try testing.expectEqualStrings("expected", cases[0].norm.?);
    try testing.expectEqual(false, cases[0].@"error");
}

test "test case idempotent" {
    const allocator = testing.allocator;

    // Test with empty norm field (idempotent case)
    const json_str =
        \\[
        \\  {"name": "test", "norm": "", "error": false}
        \\]
    ;

    const parsed = try std.json.parseFromSlice(
        []TestCase,
        allocator,
        json_str,
        .{ .ignore_unknown_fields = true },
    );
    defer parsed.deinit();

    const cases = parsed.value;
    const expected = if (cases[0].norm) |norm|
        (if (norm.len == 0) cases[0].name else norm)
    else
        cases[0].name;

    try testing.expectEqualStrings("test", expected);
}

// ============================================================
// Confusable Detection Tests
// ============================================================

test "confusable detection - Latin vs Cyrillic" {
    const allocator = testing.allocator;
    const ensip15 = ens.shared();

    // Latin 's' mixed with Cyrillic соре (U+0441, U+043E, U+0440, U+0435)
    // No script group contains both, so this is an illegal mixture
    // (reference: ens_normalize("sсоре") -> "illegal mixture: Latin + Cyrillic")
    const cyrillic_confusable = "sсоре";

    const result = ensip15.normalize(allocator, cyrillic_confusable);

    try testing.expectError(error.IllegalMixture, result);
}

test "confusable detection - Mixed scripts with unique character" {
    const allocator = testing.allocator;
    const ensip15 = ens.shared();

    // If a name contains a unique non-confusable character,
    // it should pass even if other characters are confusable
    // Example: "aб" - Latin 'a' + Cyrillic 'б' (U+0431)
    // The Cyrillic 'б' is unique and breaks confusability
    const mixed_unique = "aб";

    const result = ensip15.normalize(allocator, mixed_unique);

    // This might succeed or fail depending on mixing rules
    // Just verify it doesn't crash
    if (result) |normalized| {
        allocator.free(normalized);
    } else |_| {
        // Expected to fail on mixing rules, not confusables
    }
}

test "confusable detection - Valid same-script homoglyphs" {
    const allocator = testing.allocator;
    const ensip15 = ens.shared();

    // A pure-Greek label where every codepoint has a Latin lookalike is
    // whole-script confusable (reference: ens_normalize("αβγ") ->
    // "whole-script confusable: Greek/Latin")
    try testing.expectError(
        error.WholeConfusable,
        ensip15.normalize(allocator, "αβγ"),
    );

    // Adding δ (no Latin counterpart) breaks confusability, so the
    // label is valid Greek
    const greek_name = "αβγδ";

    const result = ensip15.normalize(allocator, greek_name);

    if (result) |normalized| {
        defer allocator.free(normalized);
        try testing.expectEqualStrings(greek_name, normalized);
    } else |err| {
        std.debug.print("Unexpected error for Greek name: {any}\n", .{err});
        return err;
    }
}

test "confusable detection - ASCII only" {
    const allocator = testing.allocator;
    const ensip15 = ens.shared();

    // Pure ASCII should never be confusable
    const ascii_name = "hello";

    const result = ensip15.normalize(allocator, ascii_name);

    // Should succeed
    if (result) |normalized| {
        defer allocator.free(normalized);
        try testing.expectEqualStrings("hello", normalized);
    } else |err| {
        std.debug.print("Unexpected error for ASCII name: {any}\n", .{err});
        return err;
    }
}

// A wider inferred error set on any of the four entrypoints breaks callers
// that propagate only the documented errors. Require that contract here.
fn checkPublicResult(result: ens.Error![]u8, expected: ens.Error![]const u8) !void {
    if (result) |value| {
        defer testing.allocator.free(value);
        try testing.expectEqualStrings(try expected, value);
    } else |err| {
        if (expected) |_| return err else |want| try testing.expectEqual(want, err);
    }
}

fn checkName(input: []const u8, normalized: ens.Error![]const u8, beautified: ens.Error![]const u8) !void {
    const a = testing.allocator;
    try checkPublicResult(ens.normalize(a, input), normalized);
    try checkPublicResult(ens.beautify(a, input), beautified);
    try checkPublicResult(ens.shared().normalize(a, input), normalized);
    try checkPublicResult(ens.shared().beautify(a, input), beautified);
}

test "API preserves rocket presentation on beautification" {
    try checkName("🚀Vitalik.ETH", "🚀vitalik.eth", "🚀\u{FE0F}vitalik.eth");
}

test "API composes decomposed input" {
    try checkName("e\u{301}.ETH", "é.eth", "é.eth");
}

test "API rejects a leading curly apostrophe as fenced" {
    try checkName("’alice", error.FencedLeading, error.FencedLeading);
}

test "API rejects adjacent curly apostrophes as fenced" {
    try checkName("a’’b", error.FencedAdjacent, error.FencedAdjacent);
}

test "API rejects a trailing curly apostrophe as fenced" {
    try checkName("alice’", error.FencedTrailing, error.FencedTrailing);
}

test "API rejects a joiner outside an emoji" {
    try checkName("a\u{200D}b", error.DisallowedCharacter, error.DisallowedCharacter);
}

test "API rejects a leading non-joiner before checking fences" {
    try checkName("\u{200C}bob", error.DisallowedCharacter, error.DisallowedCharacter);
}

test "API reports a missing label" {
    try checkName("a..b", error.EmptyLabel, error.EmptyLabel);
}

test "API rejects truncated UTF-8" {
    try checkName("x\xF0\x9F", error.InvalidUtf8, error.InvalidUtf8);
}

test "API rejects an invalid continuation byte" {
    try checkName("a.\x80", error.InvalidUtf8, error.InvalidUtf8);
}

test "API preserves allocation errors on each path" {
    const a = testing.failing_allocator;
    try testing.expectError(error.OutOfMemory, ens.normalize(a, "foo.eth"));
    try testing.expectError(error.OutOfMemory, ens.beautify(a, "foo.eth"));
    try testing.expectError(error.OutOfMemory, ens.shared().normalize(a, "foo.eth"));
    try testing.expectError(error.OutOfMemory, ens.shared().beautify(a, "foo.eth"));
}

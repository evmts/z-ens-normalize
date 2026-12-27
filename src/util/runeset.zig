const std = @import("std");
const Allocator = std.mem.Allocator;

/// RuneSet is a set of Unicode codepoints (runes)
/// Wraps a sorted slice of u21 codepoints for efficient membership testing
pub const RuneSet = struct {
    runes: []const u21, // Sorted and immutable. Ownership depends on the constructor.

    /// Create a RuneSet from an array of integers
    /// Allocates new memory to store the runes
    /// Caller is responsible for freeing the memory using deinit()
    pub fn fromInts(allocator: Allocator, ints: []const i32) !RuneSet {
        const runes = try allocator.alloc(u21, ints.len);
        var sorted = true;
        for (ints, 0..) |val, i| {
            runes[i] = @intCast(val);
            if (i != 0 and runes[i] < runes[i - 1]) sorted = false;
        }
        // Decoded tables are already sorted. Only sort unordered inputs.
        if (!sorted) std.mem.sort(u21, runes, {}, comptime std.sort.asc(u21));
        return RuneSet{ .runes = runes };
    }

    /// Create a RuneSet from an existing sorted slice (does not allocate)
    /// The slice must remain valid for the lifetime of the RuneSet
    pub fn fromSlice(runes: []const u21) RuneSet {
        return RuneSet{ .runes = runes };
    }

    /// Check if the set contains a codepoint using binary search
    /// O(log n) complexity
    pub fn contains(self: *const RuneSet, cp: u21) bool {
        return binarySearch(self.runes, cp);
    }

    /// Filter the set based on a predicate function
    /// Creates a new RuneSet with only elements matching the predicate
    /// Caller is responsible for freeing the returned RuneSet using deinit()
    pub fn filter(self: *const RuneSet, allocator: Allocator, predicate: *const fn (u21) bool) !RuneSet {
        var filtered: std.ArrayListUnmanaged(u21) = .empty;
        defer filtered.deinit(allocator);

        for (self.runes) |r| {
            if (predicate(r)) {
                try filtered.append(allocator, r);
            }
        }

        return RuneSet{ .runes = try filtered.toOwnedSlice(allocator) };
    }

    /// Convert the RuneSet to an array (clones the internal slice)
    /// Caller is responsible for freeing the returned slice
    pub fn toArray(self: *const RuneSet, allocator: Allocator) ![]u21 {
        return try allocator.dupe(u21, self.runes);
    }

    /// Free the memory used by this RuneSet
    /// Only call this if the RuneSet was created with fromInts() or filter()
    pub fn deinit(self: *const RuneSet, allocator: Allocator) void {
        allocator.free(self.runes);
    }
};

/// Binary search for u21 in a sorted slice
/// Returns true if the key is found, false otherwise
fn binarySearch(items: []const u21, key: u21) bool {
    var left: usize = 0;
    var right: usize = items.len;

    while (left < right) {
        const mid = left + (right - left) / 2;
        if (items[mid] < key) {
            left = mid + 1;
        } else if (items[mid] > key) {
            right = mid;
        } else {
            return true;
        }
    }
    return false;
}

test "fromInts preserves membership across permutations and duplicates" {
    // Compare binary search with a linear scan on all lists of up to four
    // values from a small alphabet, including both Unicode endpoints.
    const alphabet = [_]i32{ 0, 1, 2, 0x10ffff };
    var input: [4]i32 = undefined;
    var combinations: usize = 1;
    for (0..input.len + 1) |length| {
        for (0..combinations) |code| {
            var rest = code;
            for (input[0..length]) |*value| {
                value.* = alphabet[rest % alphabet.len];
                rest /= alphabet.len;
            }
            const values = input[0..length];
            const set = try RuneSet.fromInts(std.testing.allocator, values);
            defer set.deinit(std.testing.allocator);
            for (alphabet) |key| {
                var found = false;
                for (values) |value| {
                    if (value == key) found = true;
                }
                try std.testing.expectEqual(found, set.contains(@intCast(key)));
            }
            try std.testing.expect(!set.contains(3));
        }
        combinations *= alphabet.len;
    }
}

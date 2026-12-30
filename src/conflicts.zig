//! Detects build output filenames that cannot coexist on a Linux filesystem.
const std = @import("std");

/// Two entries of the audited list that cannot both be written.
pub const Conflict = struct {
    /// Index of the entry that was already accepted.
    earlier: usize,
    /// Index of the entry that collided with it.
    later: usize,
    kind: enum { duplicate, file_as_directory, duplicate_url },
};

/// What an accepted path prefix is, and the first entry that made it so.
const Node = struct {
    index: usize,
    kind: enum { file, directory },
};

/// Returns the conflict with the lowest `later` index, or null if none exists.
///
/// Paths must be validated, with no leading or trailing slash. Comparison is
/// by exact bytes: no case folding and no Unicode normalization. Map keys are
/// slices of `files`, borrowed only until this function returns.
///
/// Performs one map operation per path component.
pub fn first(
    allocator: std.mem.Allocator,
    files: []const []const u8,
) std.mem.Allocator.Error!?Conflict {
    var nodes: std.StringHashMapUnmanaged(Node) = .empty;
    defer nodes.deinit(allocator);

    for (files, 0..) |path, later| {
        // Visit proper ancestors, shortest first. UTF-8 never encodes part of
        // a multibyte character as '/', so a byte scan finds only separators.
        for (path, 0..) |byte, end| {
            if (byte != '/') continue;
            const slot = try nodes.getOrPut(allocator, path[0..end]);
            if (!slot.found_existing) {
                slot.value_ptr.* = .{ .index = later, .kind = .directory };
            } else if (slot.value_ptr.kind == .file) {
                return .{
                    .earlier = slot.value_ptr.index,
                    .later = later,
                    .kind = .file_as_directory,
                };
            }
            // A shared directory keeps its original, earliest index.
        }

        const slot = try nodes.getOrPut(allocator, path);
        if (slot.found_existing) return .{
            .earlier = slot.value_ptr.index,
            .later = later,
            .kind = switch (slot.value_ptr.kind) {
                .file => .duplicate,
                .directory => .file_as_directory,
            },
        };
        slot.value_ptr.* = .{ .index = later, .kind = .file };
    }
    return null;
}

fn expectFirst(expected: ?Conflict, files: []const []const u8) !void {
    try std.testing.expectEqual(expected, try first(std.testing.allocator, files));
}

test "accepts empty lists, shared directories and partial name prefixes" {
    try expectFirst(null, &.{});
    try expectFirst(null, &.{ "a/b/c.js", "a/b/d.js", "a/e.js", "index.html" });
    try expectFirst(null, &.{ "blog", "blog.html", "blog-1/index.html", "blo/g" });
}

test "reports duplicates against the earlier entry" {
    try expectFirst(.{ .earlier = 1, .later = 2, .kind = .duplicate }, &.{ "x", "a/b", "a/b" });
}

test "reports file versus directory in either order" {
    const kind = .file_as_directory;
    try expectFirst(.{ .earlier = 0, .later = 1, .kind = kind }, &.{ "a", "a/b/c" });
    try expectFirst(.{ .earlier = 0, .later = 1, .kind = kind }, &.{ "a/b", "a/b/c" });
    // The earliest descendant wins, not the nearest or most recent one.
    try expectFirst(.{ .earlier = 1, .later = 3, .kind = kind }, &.{ "x", "a/b/c", "a/d", "a" });
}

test "stops at the lowest later index" {
    const files = [_][]const u8{ "a", "b", "b/c", "a" };
    try expectFirst(.{ .earlier = 1, .later = 2, .kind = .file_as_directory }, &files);
}

test "compares exact UTF-8 bytes" {
    // Precomposed and decomposed forms, and differing case, are distinct names.
    try expectFirst(null, &.{ "caf\u{e9}/x", "cafe\u{301}", "A", "a" });
    try expectFirst(
        .{ .earlier = 0, .later = 1, .kind = .file_as_directory },
        &.{ "日本/語.html", "日本" },
    );
}

fn checkAllocations(allocator: std.mem.Allocator, files: []const []const u8) !void {
    try std.testing.expect(try first(allocator, files) != null);
}

test "propagates every allocation failure without leaking" {
    // Enough distinct prefixes to make the map grow before the conflict.
    const files: []const []const u8 = &.{ "a/b/c/d/e/f/g/h", "i/j/k/l/m/n/o/p", "q/r/s/t", "a/b" };
    try std.testing.checkAllAllocationFailures(std.testing.allocator, checkAllocations, .{files});
}

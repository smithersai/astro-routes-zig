//! Plan Astro static routes after expansion, before generating or writing files.
const std = @import("std");
const posix = @import("node_path").posix;
const Text = []const u8;
const Allocator = std.mem.Allocator;
pub const conflicts = @import("conflicts.zig");

pub const Route = struct {
    /// Decoded pathname without the site base. Empty means the home page.
    pathname: Text,
    base: Text = "/",
    type: enum { page, endpoint, redirect, fallback } = .page,
    format: enum { directory, file, preserve } = .directory,
    isIndex: ?bool = null,
    trailingSlash: enum { always, never, ignore } = .ignore,
};

pub const Plan = struct {
    /// Encoded request pathname including the site base.
    url: []u8,
    /// Decoded relative file name beneath the output directory.
    file: []u8,

    pub fn deinit(self: Plan, allocator: Allocator) void {
        allocator.free(self.url);
        allocator.free(self.file);
    }
};

pub const Error = error{ InvalidBase, InvalidPath, InvalidEndpoint, MissingIndex, OutOfMemory };

/// Plans the URL and the physical file separately. For example /404/ may be
/// requested during generation even when the corresponding file is 404.html.
/// The caller owns both fields. Release them together with Plan.deinit.
pub fn plan(allocator: Allocator, route: Route) Error!Plan {
    if (!valid(route.base, true)) return error.InvalidBase;
    const path = route.pathname;
    if (!valid(path, false)) return error.InvalidPath;
    const root = path.len <= 1;
    const endpoint = route.type == .endpoint;
    if (endpoint and (root or path[path.len - 1] == '/')) return error.InvalidEndpoint;
    if (!endpoint and route.format == .preserve and route.isIndex == null) return error.MissingIndex;
    const flat = route.format == .file or (route.format == .preserve and !(route.isIndex orelse false));
    const leaf = if (root) "" else stripSlash(path[1..]);
    const file = if (endpoint)
        try allocator.dupe(u8, leaf)
    else if (root)
        try allocator.dupe(u8, "index.html")
    else if (flat or (route.format == .directory and statusPage(path)))
        try std.mem.concat(allocator, u8, &.{ leaf, ".html" })
    else
        try std.mem.concat(allocator, u8, &.{ leaf, "/index.html" });
    errdefer allocator.free(file);

    const prefix = stripSlash(route.base);
    const url = if (root and flat)
        try std.mem.concat(allocator, u8, &.{ prefix, "/index.html" })
    else if (root)
        try std.mem.concat(allocator, u8, &.{ prefix, if (route.trailingSlash == .never and prefix.len != 0 and route.base.len == prefix.len) "" else "/" })
    else blk: {
        const suffix: Text = if (endpoint)
            if (route.trailingSlash == .always and !hasExtension(leaf)) "/" else ""
        else if (flat)
            ".html"
        else if (route.trailingSlash == .never)
            ""
        else
            "/";
        break :blk try requestPath(allocator, prefix, leaf, suffix);
    };
    return .{ .url = url, .file = file };
}

/// Return the first conflicting pair in insertion order. When a new route
/// conflicts on both file and URL, report the file conflict first.
pub fn audit(a: Allocator, plans: []const Plan) Allocator.Error!?conflicts.Conflict {
    const names = try a.alloc(Text, plans.len);
    defer a.free(names);
    for (plans, names) |item, *name| name.* = item.file;
    const files = try conflicts.first(a, names);
    const stop = if (files) |pair| pair.later else plans.len;
    var urls: std.StringHashMapUnmanaged(usize) = .empty;
    defer urls.deinit(a);
    for (plans[0..stop], 0..) |item, i| {
        const slot = try urls.getOrPut(a, item.url);
        if (slot.found_existing) return .{
            .earlier = slot.value_ptr.*,
            .later = i,
            .kind = .duplicate_url,
        };
        slot.value_ptr.* = i;
    }
    return files;
}

fn stripSlash(path: Text) Text {
    return if (std.mem.endsWith(u8, path, "/")) path[0 .. path.len - 1] else path;
}

fn statusPage(path: Text) bool {
    return std.mem.eql(u8, path, "/404") or std.mem.eql(u8, path, "/500") or std.mem.eql(u8, path, "/3xx");
}

fn hasExtension(path: Text) bool {
    // Astro only treats a non-empty suffix of word characters as an extension.
    const ext = posix.extname(path);
    if (ext.len < 2) return false;
    for (ext[1..]) |c| if (!std.ascii.isAlphanumeric(c) and c != '_') return false;
    return true;
}

fn valid(path: Text, base: bool) bool {
    if (path.len == 0) return !base;
    if (path.len > 64 * 1024 or path[0] != '/' or !std.unicode.utf8ValidateSlice(path)) return false;
    if (path.len == 1) return true;
    var parts = std.mem.splitScalar(u8, stripSlash(path[1..]), '/');
    var count: usize = 0;
    while (parts.next()) |part| {
        count += 1;
        if (count > 256 or part.len == 0 or std.mem.eql(u8, part, ".") or std.mem.eql(u8, part, "..")) return false;
        for (part) |c| {
            if (c < 32 or c == 127 or c == '\\' or c == '#' or c == '?' or c == ':') return false;
            if (base and !unreserved(c)) return false;
        }
    }
    return true;
}

fn unreserved(c: u8) bool {
    return std.ascii.isAlphanumeric(c) or switch (c) {
        '-', '_', '.', '~' => true,
        else => false,
    };
}

fn literal(c: u8) bool {
    return unreserved(c) or switch (c) {
        '/', ';', ',', '@', '&', '=', '+', '$', '!', '*', '\'', '(', ')' => true,
        else => false,
    };
}

fn requestPath(allocator: Allocator, prefix: Text, leaf: Text, suffix: Text) ![]u8 {
    var size = prefix.len + 1 + suffix.len;
    for (leaf) |c| size += if (literal(c)) @as(usize, 1) else 3;
    const bytes = try allocator.alloc(u8, size);
    @memcpy(bytes[0..prefix.len], prefix);
    bytes[prefix.len] = '/';
    var i = prefix.len + 1;
    const hex = "0123456789ABCDEF";
    for (leaf) |c| {
        if (literal(c)) {
            bytes[i] = c;
            i += 1;
        } else {
            bytes[i..][0..3].* = .{ '%', hex[c >> 4], hex[c & 15] };
            i += 3;
        }
    }
    @memcpy(bytes[i..], suffix);
    return bytes;
}

test {
    _ = @import("tests.zig");
    _ = conflicts;
}

const std = @import("std");
const r = @import("root.zig");
const t = std.testing;

fn check(route: r.Route, url: []const u8, file: []const u8) !void {
    const p = try r.plan(t.allocator, route);
    defer p.deinit(t.allocator);
    try t.expectEqualStrings(url, p.url);
    try t.expectEqualStrings(file, p.file);
}

test "root with directory, file and preserve output" {
    try check(.{ .pathname = "" }, "/", "index.html");
    try check(.{ .pathname = "/", .format = .file }, "/index.html", "index.html");
    try check(.{ .pathname = "/", .base = "/docs/", .format = .preserve, .isIndex = false }, "/docs/index.html", "index.html");
    try check(.{ .pathname = "/", .base = "/docs", .trailingSlash = .never }, "/docs", "index.html");
    try check(.{ .pathname = "/", .base = "/docs/", .trailingSlash = .never }, "/docs/", "index.html");
    try check(.{ .pathname = "/", .base = "/", .trailingSlash = .never }, "/", "index.html");
}

test "request and disk paths differ" {
    try check(.{ .pathname = "/guide/", .base = "/docs", .trailingSlash = .never }, "/docs/guide", "guide/index.html");
    try check(.{ .pathname = "/intro", .base = "/claude-p/", .format = .file }, "/claude-p/intro.html", "intro.html");
    try check(.{ .pathname = "/intro", .format = .preserve, .isIndex = true, .type = .redirect }, "/intro/", "intro/index.html");
    try check(.{ .pathname = "/intro", .format = .preserve, .isIndex = false, .type = .fallback }, "/intro.html", "intro.html");
}

test "root status pages have exact spelling" {
    try check(.{ .pathname = "/404" }, "/404/", "404.html");
    try check(.{ .pathname = "/500" }, "/500/", "500.html");
    try check(.{ .pathname = "/3xx" }, "/3xx/", "3xx.html");
    try check(.{ .pathname = "/404/" }, "/404/", "404/index.html");
    try check(.{ .pathname = "/help/404" }, "/help/404/", "help/404/index.html");
    try check(.{ .pathname = "/404", .format = .preserve, .isIndex = true }, "/404/", "404/index.html");
}

test "literal percent signs survive a full URL round trip" {
    try check(.{ .pathname = "/résumé 100%/a%2Fb" }, "/r%C3%A9sum%C3%A9%20100%25/a%252Fb/", "résumé 100%/a%2Fb/index.html");
    try check(.{ .pathname = "/x[0]/!$&'()*+,;=@~" }, "/x%5B0%5D/!$&'()*+,;=@~/", "x[0]/!$&'()*+,;=@~/index.html");
}

test "endpoints keep physical names and use a word suffix test on URLs" {
    try check(.{ .pathname = "/v1/status", .base = "/docs", .type = .endpoint, .trailingSlash = .always }, "/docs/v1/status/", "v1/status");
    try check(.{ .pathname = "/v1/status.json", .type = .endpoint, .trailingSlash = .always }, "/v1/status.json", "v1/status.json");
    try check(.{ .pathname = "/.hidden", .type = .endpoint, .trailingSlash = .always }, "/.hidden/", ".hidden");
    try check(.{ .pathname = "/feed.x-ml", .type = .endpoint, .trailingSlash = .always }, "/feed.x-ml/", "feed.x-ml");
    try check(.{ .pathname = "/a.b/.feed.xml", .type = .endpoint, .trailingSlash = .always }, "/a.b/.feed.xml", "a.b/.feed.xml");
    try check(.{ .pathname = "/a.b/noext", .type = .endpoint, .trailingSlash = .always }, "/a.b/noext/", "a.b/noext");
    try check(.{ .pathname = "/a.b/feed.", .type = .endpoint, .trailingSlash = .always }, "/a.b/feed./", "a.b/feed.");
    try check(.{ .pathname = "/feed.v_2", .type = .endpoint, .trailingSlash = .always }, "/feed.v_2", "feed.v_2");
}

test "malformed pathnames and bases are rejected before allocation" {
    for ([_][]const u8{ "guide", "///", "//x", "/a//b", "/.", "/a/../b", "/a\\b", "/a:b", "/a?b", "/a#b", "/\x00", "/\x7f", "/\xff" }) |path| {
        try t.expectError(error.InvalidPath, r.plan(t.allocator, .{ .pathname = path }));
    }
    for ([_][]const u8{ "", "docs", "/..", "/base%20", "/white space", "//" }) |base| {
        try t.expectError(error.InvalidBase, r.plan(t.allocator, .{ .pathname = "/", .base = base }));
    }
    for ([_][]const u8{ "", "/", "/api/" }) |path| {
        try t.expectError(error.InvalidEndpoint, r.plan(t.allocator, .{ .pathname = path, .type = .endpoint }));
    }
}

test "input depth and byte budgets include their upper bounds" {
    var components: [514]u8 = @splat('x');
    for (0..257) |i| components[2 * i] = '/';
    var bytes: [65537]u8 = @splat('x');
    bytes[0] = '/';
    const depth = components[0..512];
    const size = bytes[0..65536];
    for ([_][]const u8{ depth, size }) |path| {
        const p = try r.plan(t.allocator, .{ .pathname = path });
        p.deinit(t.allocator);
    }
    for ([_][]const u8{ &components, &bytes }) |path| {
        try t.expectError(error.InvalidPath, r.plan(t.allocator, .{ .pathname = path }));
    }
}

fn allocations(a: std.mem.Allocator) !void {
    const p = try r.plan(a, .{ .pathname = "/A B" });
    defer p.deinit(a);
}

test "a failed URL allocation releases the physical filename" {
    try t.checkAllAllocationFailures(t.allocator, allocations, .{});
}

test "preserve needs the original route kind" {
    try t.expectError(error.MissingIndex, r.plan(t.allocator, .{ .pathname = "/blog", .format = .preserve }));
    try check(.{ .pathname = "/api", .format = .preserve, .type = .endpoint }, "/api", "api");
}

fn auditCases(a: std.mem.Allocator) !void {
    const status = try r.plan(a, .{ .pathname = "/404" });
    defer status.deinit(a);
    const page = try r.plan(a, .{ .pathname = "/404/" });
    defer page.deinit(a);
    const distinct = try r.plan(a, .{ .pathname = "/404/", .base = "/v2" });
    defer distinct.deinit(a);
    try t.expect(try r.audit(a, &.{ status, distinct }) == null);
    const duplicate = (try r.audit(a, &.{ status, status })).?;
    try t.expectEqual(.duplicate, duplicate.kind);
    const collision = (try r.audit(a, &.{ status, page, distinct })).?;
    try t.expectEqual(.duplicate_url, collision.kind);
    try t.expectEqual(@as(usize, 0), collision.earlier);
    try t.expectEqual(@as(usize, 1), collision.later);
}

test "audit reports the earliest incoming conflict and frees partial state" {
    try t.checkAllAllocationFailures(t.allocator, auditCases, .{});
}

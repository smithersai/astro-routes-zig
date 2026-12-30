const std = @import("std");
const routes = @import("astro_routes");
const Text = []const u8;

fn decoded(a: std.mem.Allocator, value: std.json.Value) !routes.Plan {
    if (value != .object) return error.ExpectedRoute;
    for ([_]Text{ "type", "format", "trailingSlash", "base", "pathname" }) |key| {
        if (value.object.get(key)) |field| {
            if (field != .string) return error.ExpectedString;
        }
    }
    if (value.object.get("isIndex")) |field| {
        if (field != .bool) return error.ExpectedBoolean;
    }
    const route = try std.json.parseFromValueLeaky(routes.Route, a, value, .{});
    return routes.plan(a, route);
}

fn run(a: std.mem.Allocator, line: Text) !Text {
    const request = try std.json.parseFromSliceLeaky([]const std.json.Value, a, line, .{});
    if (request.len > 4096) return error.TooManyRoutes;
    const plans = try a.alloc(routes.Plan, request.len);
    for (request, plans, 0..) |route, *p, i| {
        p.* = decoded(a, route) catch |err| switch (err) {
            error.OutOfMemory => return err,
            else => return std.json.Stringify.valueAlloc(a, .{ .@"error" = @errorName(err), .index = i }, .{}),
        };
    }
    const conflict = try routes.audit(a, plans);
    return std.json.Stringify.valueAlloc(a, .{ .plans = plans, .conflict = conflict }, .{});
}

pub fn main(init: std.process.Init) !void {
    const limit = 1024 * 1024;
    const buf = try init.arena.allocator().alloc(u8, limit + 1);
    var input = std.Io.File.stdin().readerStreaming(init.io, buf);
    var dst: [8192]u8 = undefined;
    var output = std.Io.File.stdout().writerStreaming(init.io, &dst);
    while (try input.interface.takeDelimiter('\n')) |line| {
        if (line.len > limit) return error.StreamTooLong;
        var arena = std.heap.ArenaAllocator.init(std.heap.page_allocator);
        defer arena.deinit();
        const a = arena.allocator();
        const result = run(a, line) catch |err| switch (err) {
            error.OutOfMemory => return err,
            else => try std.json.Stringify.valueAlloc(a, .{ .@"error" = @errorName(err) }, .{}),
        };
        try output.interface.writeAll(result);
        try output.interface.writeByte('\n');
        try output.interface.flush();
    }
}

const std = @import("std");
const routes = @import("astro_routes");

pub fn main(init: std.process.Init) !void {
    const a = init.arena.allocator();
    const intro = try routes.plan(a, .{ .base = "/docs", .pathname = "/guide" });
    const schema = try routes.plan(a, .{ .base = "/docs", .pathname = "/schema.json", .type = .endpoint });
    const conflict = try routes.audit(a, &.{ intro, schema });
    var buf: [1024]u8 = undefined;
    var stdout = std.Io.File.stdout().writerStreaming(init.io, &buf);
    try std.json.Stringify.value(.{ .plans = .{ intro, schema }, .conflict = conflict }, .{}, &stdout.interface);
    try stdout.interface.writeByte('\n');
    try stdout.interface.flush();
}

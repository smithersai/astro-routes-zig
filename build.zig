const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const lib = b.addModule("astro_routes", .{
        .root_source_file = b.path("src/root.zig"),
        .target = target,
        .optimize = optimize,
    });
    const paths = b.dependency("node_path", .{ .target = target, .optimize = optimize });
    lib.addImport("node_path", paths.module("node_path"));
    const tests = b.addTest(.{ .root_module = lib });
    b.step("test", "Check static route plans and output conflicts").dependOn(&b.addRunArtifact(tests).step);

    const bridge = b.addExecutable(.{
        .name = "astro-routes",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/main.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{.{ .name = "astro_routes", .module = lib }},
        }),
    });
    b.installArtifact(bridge);
}

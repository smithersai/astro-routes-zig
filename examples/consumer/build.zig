const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const dep = b.dependency("astro_routes", .{ .target = target, .optimize = optimize });
    const exe = b.addExecutable(.{
        .name = "astro-example",
        .root_module = b.createModule(.{
            .root_source_file = b.path("main.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{.{ .name = "astro_routes", .module = dep.module("astro_routes") }},
        }),
    });
    b.installArtifact(exe);
}

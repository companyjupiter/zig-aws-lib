const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const dep = b.dependency("zig_aws_lib", .{ .target = target, .optimize = optimize });
    const exe = b.addExecutable(.{
        .name = "application",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/main.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });
    exe.root_module.addImport("aws", dep.module("aws"));
    const run = b.addRunArtifact(exe);
    run.addPassthruArgs();
    b.step("run", "Run application").dependOn(&run.step);
    b.installArtifact(exe);
}

const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const dep = b.dependency("zig_aws_lib", .{ .target = target, .optimize = optimize });
    const exe = b.addExecutable(.{
        .name = "quickstart",
        .root_module = b.createModule(.{
            .root_source_file = b.path("main.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });
    exe.root_module.addImport("aws", dep.module("aws"));
    @import("zig_aws_lib").addExampleSteps(b, exe);
    const run = b.addRunArtifact(exe);
    b.step("run", "Run all examples offline").dependOn(&run.step);
    b.installArtifact(exe);
}

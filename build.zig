const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const config = b.addOptions();
    config.addOption(bool, "loopback", false);
    const aws = b.addModule("aws", .{
        .root_source_file = b.path("root.zig"),
        .target = target,
        .optimize = optimize,
    });
    aws.addOptions("transport", config);
    const tests = b.addRunArtifact(b.addTest(.{ .root_module = aws }));
    const example = b.addExecutable(.{
        .name = "example",
        .root_module = b.createModule(.{
            .root_source_file = b.path("examples/quickstart/main.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{.{ .name = "aws", .module = aws }},
        }),
    });
    const check = b.step("test", "Run offline tests and compile the example");
    check.dependOn(&tests.step);
    check.dependOn(&example.step);
    b.default_step.dependOn(check);
}

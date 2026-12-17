const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const config = b.addOptions();
    config.addOption(bool, "loopback", false);
    const aws = b.addModule("aws", .{
        .root_source_file = b.path("src/root.zig"),
        .target = target,
        .optimize = optimize,
    });
    aws.addOptions("transport", config);
    const tests = b.addRunArtifact(b.addTest(.{ .root_module = aws }));
    const example = b.addExecutable(.{
        .name = "example",
        .root_module = b.createModule(.{
            .root_source_file = b.path("example/main.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{.{ .name = "aws", .module = aws }},
        }),
    });
    const mutations = b.addSystemCommand(&.{"python3"});
    mutations.addFileArg(b.path("tests/mutation/run.py"));
    mutations.addArg(b.graph.zig_exe);
    b.step("mutation", "Check one targeted mutation per Zig test").dependOn(&mutations.step);
    b.step("unit", "Run only Zig unit tests").dependOn(&tests.step);
    const integration = b.addSystemCommand(&.{"python3"});
    integration.addFileArg(b.path("tests/integration/package.py"));
    integration.addArg(b.graph.zig_exe);
    b.step("integration", "Install and run the package in a clean consumer").dependOn(&integration.step);
    const check = b.step("test", "Run unit and mutation tests and compile examples");
    check.dependOn(&integration.step);
    check.dependOn(&mutations.step);
    check.dependOn(&tests.step);
    const run_examples = b.addRunArtifact(example);
    b.step("examples", "Run all examples offline").dependOn(&run_examples.step);
    check.dependOn(&run_examples.step);
    b.default_step.dependOn(check);
}

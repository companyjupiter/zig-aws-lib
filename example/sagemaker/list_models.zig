const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.sagemaker.listModels(client, a, .{ .NameContains = "zig" });
    std.debug.print("Models: {d}\n", .{result.Models.len});
}

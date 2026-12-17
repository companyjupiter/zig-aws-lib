const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.sagemaker.describeModel(client, a, "zig-demo");
    std.debug.print("ModelName: {s}\n", .{result.ModelName});
}

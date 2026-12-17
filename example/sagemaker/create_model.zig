const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.sagemaker.createModel(client, a, .{ .ModelName = "zig-demo", .PrimaryContainer = .{ .Image = "123456789012.dkr.ecr.us-east-1.amazonaws.com/demo:latest" }, .ExecutionRoleArn = "arn:aws:iam::123456789012:role/demo" });
    std.debug.print("createModel result: {s}\n", .{result});
}

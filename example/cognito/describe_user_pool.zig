const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.cognito.describeUserPool(client, a, "us-east-1_Example");
    std.debug.print("Id: {s}\n", .{result.Id});
}

const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.codedeploy.getApplication(client, a, "zig-demo");
    std.debug.print("applicationId: {s}\n", .{result.applicationId});
}

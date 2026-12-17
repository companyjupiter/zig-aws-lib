const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.codedeploy.createApplication(client, a, .{ .applicationName = "zig-demo", .computePlatform = .Lambda });
    std.debug.print("createApplication result: {s}\n", .{result});
}

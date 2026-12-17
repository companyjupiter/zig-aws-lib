const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.ssoadmin.createPermissionSet(client, a, .{ .InstanceArn = "arn:aws:sso:::instance/ssoins-0123456789abcdef", .Name = "zig-demo" });
    std.debug.print("Name: {s}\n", .{result.Name});
}

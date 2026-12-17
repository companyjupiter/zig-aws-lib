const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.ssoadmin.listPermissionSets(client, a, .{ .InstanceArn = "arn:aws:sso:::instance/ssoins-0123456789abcdef" });
    for (result.PermissionSets) |item| std.debug.print("{s}\n", .{item});
}

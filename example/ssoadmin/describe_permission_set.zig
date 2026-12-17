const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.ssoadmin.describePermissionSet(client, a, .{ .InstanceArn = "arn:aws:sso:::instance/ssoins-0123456789abcdef", .PermissionSetArn = "arn:aws:sso:::permissionSet/ssoins-0123456789abcdef/ps-0123456789abcdef" });
    std.debug.print("Name: {s}\n", .{result.Name});
}

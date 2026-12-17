const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.ssm.getParametersByPath(client, a, "/app/", true);
    for (result) |param| std.debug.print("{s} ({s})\n", .{ param.Name, param.Type });
}

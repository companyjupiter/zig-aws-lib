const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.codedeploy.listApplications(client, a, null);
    for (result.applications) |item| std.debug.print("{s}\n", .{item});
}

const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const group = try aws.xray.getGroup(client, a, "zig-demo");
    std.debug.print("{s} filter={s}\n", .{ group.GroupName, group.FilterExpression orelse "(none)" });
}

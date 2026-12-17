const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.dax.updateParameterGroup(client, a, "zig-demo", &.{.{ .ParameterName = "query-ttl-millis", .ParameterValue = "60000" }});
    std.debug.print("ParameterGroupName: {s}\n", .{result.ParameterGroupName});
}

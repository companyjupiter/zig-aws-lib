const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    _ = try aws.dax.updateParameterGroup(client, a, "zig-demo", &.{.{ .ParameterName = "query-ttl-millis", .ParameterValue = "60000" }});
}

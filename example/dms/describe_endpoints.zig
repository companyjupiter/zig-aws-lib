const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.dms.describeEndpoints(client, a, .{ .Filters = &.{.{ .Name = "endpoint-id", .Values = &.{"zig-demo"} }} });
    std.debug.print("Endpoints: {d}\n", .{result.Endpoints.len});
}

const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    _ = try aws.applicationautoscaling.describeScalableTargets(client, a, .{ .ServiceNamespace = "dynamodb", .ResourceIds = &.{"table/ScalingDemo"} });
}

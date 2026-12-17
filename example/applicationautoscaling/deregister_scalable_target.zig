const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    try aws.applicationautoscaling.deregisterScalableTarget(client, a, .{ .ServiceNamespace = "dynamodb", .ResourceId = "table/ScalingDemo", .ScalableDimension = "dynamodb:table:ReadCapacityUnits" });
}

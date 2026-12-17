const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    _ = try aws.applicationautoscaling.registerScalableTarget(client, a, .{ .ServiceNamespace = "dynamodb", .ResourceId = "table/ScalingDemo", .ScalableDimension = "dynamodb:table:ReadCapacityUnits", .MinCapacity = 1, .MaxCapacity = 3 });
}

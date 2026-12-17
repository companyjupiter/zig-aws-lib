const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.applicationautoscaling.describeScalableTargets(client, a, .{ .ServiceNamespace = "dynamodb", .ResourceIds = &.{"table/ScalingDemo"} });
    std.debug.print("ScalableTargets: {d}\n", .{result.ScalableTargets.len});
}

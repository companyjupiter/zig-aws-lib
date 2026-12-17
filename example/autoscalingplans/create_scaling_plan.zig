const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const version = try create(client, a);
    std.debug.print("Created zig-demo version {d}\n", .{version});
}

// Set the tags and ECS cluster/service to match a test workload.
pub fn create(client: *aws.Client, a: std.mem.Allocator) !i64 {
    return aws.autoscalingplans.createScalingPlan(client, a, .{ .ScalingPlanName = "zig-demo", .ApplicationSource = .{ .TagFilters = &.{.{ .Key = "app", .Values = &.{"demo"} }} }, .ScalingInstructions = &.{.{
        .ServiceNamespace = "ecs",
        .ResourceId = "service/demo/api",
        .ScalableDimension = "ecs:service:DesiredCount",
        .MinCapacity = 1,
        .MaxCapacity = 4,
        .TargetTrackingConfigurations = &.{.{ .PredefinedScalingMetricSpecification = .{ .PredefinedScalingMetricType = "ECSServiceAverageCPUUtilization" }, .TargetValue = 60 }},
    }} });
}

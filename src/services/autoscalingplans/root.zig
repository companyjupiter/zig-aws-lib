//! Create target tracking plans using predefined metrics, list plans and resources, and delete a plan version.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const S = []const u8;
const A = std.mem.Allocator;

pub const TagFilter = struct { Key: S, Values: ?[]const S = null };
pub const Source = struct { TagFilters: ?[]const TagFilter = null, CloudFormationStackARN: ?S = null };
pub const Target = struct { TargetValue: f64, PredefinedScalingMetricSpecification: struct { PredefinedScalingMetricType: S, ResourceLabel: ?S = null }, DisableScaleIn: ?bool = null };
pub const Instruction = struct {
    ServiceNamespace: S,
    ResourceId: S,
    ScalableDimension: S,
    MinCapacity: u32,
    MaxCapacity: u32,
    TargetTrackingConfigurations: []const Target,
};
pub const CreateOptions = struct {
    ScalingPlanName: S,
    ApplicationSource: Source,
    ScalingInstructions: []const Instruction,
    fn validate(self: CreateOptions) !void {
        const source = self.ApplicationSource;
        if ((source.CloudFormationStackARN == null) == (source.TagFilters == null)) return error.ExpectedOneSource;
        if (self.ScalingInstructions.len == 0) return error.MissingInstructions;
        for (self.ScalingInstructions) |item| {
            if (item.MinCapacity > item.MaxCapacity) return error.InvalidCapacity;
            if (item.TargetTrackingConfigurations.len == 0) return error.MissingTarget;
        }
    }
};
pub const ListOptions = struct { ScalingPlanNames: ?[]const S = null, ScalingPlanVersion: ?i64 = null, MaxResults: ?u32 = null, NextToken: ?S = null };
pub const ResourceOptions = struct { ScalingPlanName: S, ScalingPlanVersion: i64, MaxResults: ?u32 = null, NextToken: ?S = null };
pub const Plan = struct { ScalingPlanName: S, ScalingPlanVersion: i64, StatusCode: S, StatusMessage: ?S = null };
pub const Plans = struct { ScalingPlans: []const Plan = &.{}, NextToken: ?S = null };
pub const Resource = struct { ScalingPlanName: S, ScalingPlanVersion: i64, ServiceNamespace: S, ResourceId: S, ScalableDimension: S, ScalingStatusCode: S };
pub const Resources = struct { ScalingPlanResources: []const Resource = &.{}, NextToken: ?S = null };

fn checkNext(current: ?S, next: ?S) !void {
    if (next) |token| if (token.len == 0 or std.mem.eql(u8, current orelse "", token)) return error.InvalidNextToken;
}
test "Scaling plan instructions accept equal bounds and require targets" {
    var instructions = [_]Instruction{.{ .ServiceNamespace = "ecs", .ResourceId = "service/demo/api", .ScalableDimension = "ecs:service:DesiredCount", .MinCapacity = 1, .MaxCapacity = 1, .TargetTrackingConfigurations = &.{.{ .TargetValue = 60, .PredefinedScalingMetricSpecification = .{ .PredefinedScalingMetricType = "ECSServiceAverageCPUUtilization" } }} }};
    var input: CreateOptions = .{ .ScalingPlanName = "demo", .ApplicationSource = .{ .CloudFormationStackARN = "stack" }, .ScalingInstructions = &instructions };
    try input.validate();
    instructions[0].MinCapacity = 2;
    try std.testing.expectError(error.InvalidCapacity, input.validate());
    instructions[0].MinCapacity = 1;
    instructions[0].TargetTrackingConfigurations = &.{};
    try std.testing.expectError(error.MissingTarget, input.validate());
    input.ScalingInstructions = &.{};
    try std.testing.expectError(error.MissingInstructions, input.validate());
    input.ApplicationSource = .{};
    try std.testing.expectError(error.ExpectedOneSource, input.validate());
}
test "Scaling plan next tokens cannot repeat" {
    try checkNext(null, null);
    try checkNext("first", "second");
    try std.testing.expectError(error.InvalidNextToken, checkNext("first", "first"));
    try std.testing.expectError(error.InvalidNextToken, checkNext("first", ""));
}

pub fn createScalingPlan(c: *Client, a: A, options: CreateOptions) !i64 {
    try options.validate();
    const result = try c.json(a, .CreateScalingPlan, options, struct { ScalingPlanVersion: i64 });
    return result.ScalingPlanVersion;
}

pub fn describeScalingPlans(c: *Client, a: A, options: ListOptions) !Plans {
    const page = try c.json(a, .DescribeScalingPlans, options, Plans);
    try checkNext(options.NextToken, page.NextToken);
    return page;
}

pub fn describeScalingPlanResources(c: *Client, a: A, options: ResourceOptions) !Resources {
    const page = try c.json(a, .DescribeScalingPlanResources, options, Resources);
    try checkNext(options.NextToken, page.NextToken);
    return page;
}

pub fn deleteScalingPlan(c: *Client, a: A, name: S, version: i64) !void {
    return c.json(a, .DeleteScalingPlan, .{ .ScalingPlanName = name, .ScalingPlanVersion = version }, void);
}

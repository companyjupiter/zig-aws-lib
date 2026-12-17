//! Register, describe and deregister Application Auto Scaling targets.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const S = []const u8;
const A = std.mem.Allocator;

pub const TargetId = struct { ServiceNamespace: S, ResourceId: S, ScalableDimension: S };
pub const RegisterOptions = struct {
    ServiceNamespace: S,
    ResourceId: S,
    ScalableDimension: S,
    MinCapacity: u32,
    MaxCapacity: u32,
    RoleARN: ?S = null,
    fn validate(self: RegisterOptions) !void {
        if (self.MinCapacity > self.MaxCapacity) return error.InvalidCapacityRange;
    }
};
pub const Target = struct { ServiceNamespace: S, ResourceId: S, ScalableDimension: S, MinCapacity: u32, MaxCapacity: u32, RoleARN: S, ScalableTargetARN: ?S = null };
pub const DescribeOptions = struct { ServiceNamespace: S, ResourceIds: ?[]const S = null, ScalableDimension: ?S = null, MaxResults: ?u32 = null, NextToken: ?S = null };
pub const Page = struct { ScalableTargets: []const Target, NextToken: ?S = null };
test "Application Auto Scaling capacity permits a fixed size but rejects inverted bounds" {
    var options = RegisterOptions{ .ServiceNamespace = "dynamodb", .ResourceId = "table/ScalingDemo", .ScalableDimension = "dynamodb:table:ReadCapacityUnits", .MinCapacity = 2, .MaxCapacity = 2 };
    try options.validate();
    options.MaxCapacity = 1;
    try std.testing.expectError(error.InvalidCapacityRange, options.validate());
}

pub fn registerScalableTarget(c: *Client, a: A, input: RegisterOptions) !S {
    try input.validate();
    const r = try c.json(a, .RegisterScalableTarget, input, struct { ScalableTargetARN: S });
    return r.ScalableTargetARN;
}

pub fn describeScalableTargets(c: *Client, a: A, options: DescribeOptions) !Page {
    return c.json(a, .DescribeScalableTargets, options, Page);
}

pub fn deregisterScalableTarget(c: *Client, a: A, target: TargetId) !void {
    return c.json(a, .DeregisterScalableTarget, target, void);
}

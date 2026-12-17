const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var token: ?[]const u8 = null;
    while (true) {
        const page = try aws.autoscalingplans.describeScalingPlanResources(client, a, .{ .ScalingPlanName = "zig-demo", .ScalingPlanVersion = 1, .NextToken = token });
        for (page.ScalingPlanResources) |item| std.debug.print("{s} {s}\n", .{ item.ResourceId, item.ScalingStatusCode });
        token = page.NextToken orelse break;
    }
}

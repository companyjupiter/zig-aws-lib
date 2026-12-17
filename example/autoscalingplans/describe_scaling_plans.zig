const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const scaling = aws.autoscalingplans;
    var token: ?[]const u8 = null;
    while (true) {
        const page = try scaling.describeScalingPlans(client, a, .{ .NextToken = token, .MaxResults = 10 });
        for (page.ScalingPlans) |plan| {
            std.debug.print("{s} v{d} {s}\n", .{ plan.ScalingPlanName, plan.ScalingPlanVersion, plan.StatusCode });
            var cursor: ?[]const u8 = null;
            while (true) {
                const resources = try scaling.describeScalingPlanResources(client, a, .{ .ScalingPlanName = plan.ScalingPlanName, .ScalingPlanVersion = plan.ScalingPlanVersion, .NextToken = cursor });
                for (resources.ScalingPlanResources) |resource| std.debug.print("  {s} {s}\n", .{ resource.ResourceId, resource.ScalingStatusCode });
                cursor = resources.NextToken orelse break;
            }
        }
        token = page.NextToken orelse break;
    }
}

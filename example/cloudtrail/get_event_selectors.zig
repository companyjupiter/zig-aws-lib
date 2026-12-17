const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const selectors = try aws.cloudtrail.getEventSelectors(client, a, "zig-demo");
    for (selectors.EventSelectors) |rule| std.debug.print("{s} management={?} data resources={d}\n", .{ rule.ReadWriteType orelse "unknown", rule.IncludeManagementEvents, rule.DataResources.len });
    for (selectors.AdvancedEventSelectors) |rule| std.debug.print("{s} fields={d}\n", .{ rule.Name orelse "unnamed", rule.FieldSelectors.len });
}

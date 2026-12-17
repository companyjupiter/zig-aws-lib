const std = @import("std");
const aws = @import("aws");
const Allocator = std.mem.Allocator;

pub fn getCostAndUsage(client: *aws.Client, a: Allocator) !void {
    _ = try aws.costexplorer.getCostAndUsage(client, a, .{ .TimePeriod = .{ .Start = "2026-01-01", .End = "2026-02-01" }, .Metrics = &.{"UnblendedCost"}, .GroupBy = &.{.{ .Type = .DIMENSION, .Key = "SERVICE" }} });
}

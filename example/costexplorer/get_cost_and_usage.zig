const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.costexplorer.getCostAndUsage(client, a, .{ .TimePeriod = .{ .Start = "2026-01-01", .End = "2026-02-01" }, .Metrics = &.{"UnblendedCost"}, .GroupBy = &.{.{ .Type = .DIMENSION, .Key = "SERVICE" }} });
    std.debug.print("ResultsByTime: {d}\n", .{result.ResultsByTime.len});
}

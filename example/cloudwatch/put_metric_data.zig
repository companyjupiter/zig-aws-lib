const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    try aws.cloudwatch.putMetricData(client, a, "Demo", &.{.{ .MetricName = "Jobs", .Value = 42, .Unit = "Count" }});
}

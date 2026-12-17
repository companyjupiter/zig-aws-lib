const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    _ = try aws.pricing.getProducts(client, a, .{ .ServiceCode = "AmazonEC2", .Filters = &.{.{ .Field = "instanceType", .Value = "m5.large" }}, .MaxResults = 1 });
}

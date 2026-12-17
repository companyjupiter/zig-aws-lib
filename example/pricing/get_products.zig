const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.pricing.getProducts(client, a, .{ .ServiceCode = "AmazonEC2", .Filters = &.{.{ .Field = "instanceType", .Value = "m5.large" }}, .MaxResults = 1 });
    for (result.PriceList) |item| std.debug.print("{s}\n", .{item});
}

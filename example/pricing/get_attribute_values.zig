const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.pricing.getAttributeValues(client, a, .{ .ServiceCode = "AmazonEC2", .AttributeName = "instanceType", .MaxResults = 10 });
    std.debug.print("AttributeValues: {d}\n", .{result.AttributeValues.len});
}

const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.pricing.describeServices(client, a, .{ .ServiceCode = "AmazonEC2" });
    std.debug.print("Services: {d}\n", .{result.Services.len});
}

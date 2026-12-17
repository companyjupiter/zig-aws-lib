const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const item = try aws.globalaccelerator.describeAccelerator(client, a, "arn:aws:globalaccelerator::123456789012:accelerator/12345678-1234-1234-1234-123456789012");
    std.debug.print("{s} {s}\n", .{ item.AcceleratorArn, item.Status });
}

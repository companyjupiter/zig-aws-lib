const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const item = try aws.globalaccelerator.createAccelerator(client, a, .{ .Name = "zig-demo", .IdempotencyToken = "zig-demo-1" });
    std.debug.print("{s} {s}\n", .{ item.AcceleratorArn, item.Status });
}

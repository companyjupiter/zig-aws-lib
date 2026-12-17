const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    // Only delete a disabled accelerator with no listeners.
    try aws.globalaccelerator.deleteAccelerator(client, a, "arn:aws:globalaccelerator::123456789012:accelerator/12345678-1234-1234-1234-123456789012");
}

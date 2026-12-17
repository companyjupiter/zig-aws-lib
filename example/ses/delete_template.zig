const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    // Only remove a test template you own.
    try aws.ses.deleteTemplate(client, a, "zig-demo-welcome");
    std.debug.print("Removed the demo template\n", .{});
}

const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var token: ?[]const u8 = null;
    while (true) {
        const page = try aws.cloudformation.listStackResources(client, a, "zig-demo", token);
        for (page.items) |item| std.debug.print("{s} {s} {s}\n", .{ item.logical_id, item.resource_type, item.status });
        token = page.next_token orelse break;
    }
}

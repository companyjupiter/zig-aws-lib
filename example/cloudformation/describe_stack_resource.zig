const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const cf = aws.cloudformation;
    const stack = "zig-demo";
    var token: ?[]const u8 = null;
    while (true) {
        const resources = try cf.listStackResources(client, a, stack, token);
        for (resources.items) |item| {
            const detail = try cf.describeStackResource(client, a, stack, item.logical_id);
            std.debug.print("{s} -> {s} ({s}) {s} at {s}\n", .{ item.logical_id, detail.resource.physical_id orelse "pending", detail.resource.resource_type, detail.resource.status, detail.last_updated });
            if (detail.reason) |reason| std.debug.print("  {s}\n", .{reason});
        }
        token = resources.next_token orelse break;
    }
}

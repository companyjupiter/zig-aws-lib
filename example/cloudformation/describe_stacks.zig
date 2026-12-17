const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const cf = aws.cloudformation;
    var token: ?[]const u8 = null;
    while (true) {
        const page = try cf.describeStacks(client, a, "zig-demo", token);
        for (page.items) |stack| {
            std.debug.print("{s} {s}\n", .{ stack.name, stack.status });
            var cursor: ?[]const u8 = null;
            while (true) {
                const resources = try cf.listStackResources(client, a, stack.id orelse stack.name, cursor);
                for (resources.items) |item| std.debug.print("  {s} ({s}) {s}\n", .{ item.logical_id, item.resource_type, item.status });
                cursor = resources.next_token orelse break;
            }
        }
        token = page.next_token orelse break;
    }
}

const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var token: ?[]const u8 = null;
    while (true) {
        const page = try aws.cloudformation.describeStackEvents(client, a, "zig-demo", token);
        for (page.items) |event| std.debug.print("{s} {s} {s}\n", .{ event.timestamp, event.logical_id orelse event.stack_id, event.status orelse "unknown" });
        token = page.next_token orelse break;
    }
}

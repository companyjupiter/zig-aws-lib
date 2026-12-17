const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var token: ?[]const u8 = null;
    while (true) {
        const page = try aws.ses.listTemplates(client, a, .{ .next_token = token, .max_items = 20 });
        for (page.items) |item| std.debug.print("{s} {s}\n", .{ item.name, item.created_at orelse "" });
        token = page.next_token orelse break;
    }
}

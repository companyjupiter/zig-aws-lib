const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var token: ?[]const u8 = null;
    var count: usize = 0;
    while (true) {
        const page = try aws.ses.listIdentities(client, a, .{ .next_token = token, .max_items = 100 });
        count += page.items.len;
        token = page.next_token orelse break;
    }
    std.debug.print("Regional identities: {d}\n", .{count});
}

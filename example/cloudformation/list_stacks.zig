const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var token: ?[]const u8 = null;
    while (true) {
        const page = try aws.cloudformation.listStacks(client, a, token);
        for (page.items) |stack| std.debug.print("{s} {s}\n", .{ stack.name, stack.status });
        token = page.next_token orelse break;
    }
}

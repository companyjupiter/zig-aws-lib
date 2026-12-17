const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const id = "srv-0123456789abcdef";
    var cursor: ?[]const u8 = null;
    var count: usize = 0;
    while (true) {
        const page = try aws.cloudmap.listInstances(client, a, id, .{ .NextToken = cursor });
        count += page.Instances.len;
        cursor = page.NextToken orelse break;
    }
    std.debug.print("{s}: {d} registered instances\n", .{ id, count });
}

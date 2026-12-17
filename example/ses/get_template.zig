const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const item = try aws.ses.getTemplate(client, a, "zig-demo-welcome");
    std.debug.print("{s} (text {}, HTML {})\n", .{ item.name, item.text != null, item.html != null });
}

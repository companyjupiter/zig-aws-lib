const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const page = try aws.sns.listTopics(client, a, null);
    for (page.arns) |arn| std.debug.print("{s}\n", .{arn});
}

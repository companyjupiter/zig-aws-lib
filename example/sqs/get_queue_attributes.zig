const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const url = try aws.sqs.getQueueUrl(client, a, "jobs");
    const attrs = try aws.sqs.getQueueAttributes(client, a, url, &.{"VisibilityTimeout"});
    if (attrs.map.get("VisibilityTimeout")) |seconds| std.debug.print("{s} seconds\n", .{seconds});
}

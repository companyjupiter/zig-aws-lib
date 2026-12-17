const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const attrs = try aws.sqs.getQueueAttributes(client, a, "https://sqs.us-east-1.amazonaws.com/123456789012/jobs", &.{"VisibilityTimeout"});
    if (attrs.map.get("VisibilityTimeout")) |seconds| std.debug.print("{s} seconds\n", .{seconds});
}

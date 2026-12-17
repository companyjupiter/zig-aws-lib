const std = @import("std");
const aws = @import("aws");

pub fn inspect(client: *aws.Client, a: std.mem.Allocator, name: []const u8) !u32 {
    const url = try aws.sqs.getQueueUrl(client, a, name);
    const attrs = try aws.sqs.getQueueAttributes(client, a, url, &.{"VisibilityTimeout"});
    const seconds = attrs.map.get("VisibilityTimeout") orelse return error.MissingTimeout;
    return std.fmt.parseInt(u32, seconds, 10);
}

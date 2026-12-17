const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const url = try aws.sqs.getQueueUrl(client, a, "jobs");
    // Replace this handle after successfully processing the message.
    try aws.sqs.deleteMessage(client, a, url, "example-receipt");
}

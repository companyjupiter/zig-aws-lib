const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    // Replace this handle after successfully processing the message.
    try aws.sqs.deleteMessage(client, a, "https://sqs.us-east-1.amazonaws.com/123456789012/jobs", "example-receipt");
}

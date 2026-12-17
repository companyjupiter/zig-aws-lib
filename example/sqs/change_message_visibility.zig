const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const url = try aws.sqs.getQueueUrl(client, a, "jobs");
    // Use the latest receipt handle from receiveMessage.
    try aws.sqs.changeMessageVisibility(client, a, url, "example-receipt", 60);
}

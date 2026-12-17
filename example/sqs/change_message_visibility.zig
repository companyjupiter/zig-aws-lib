const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    // Use the latest receipt handle from receiveMessage.
    try aws.sqs.changeMessageVisibility(client, a, "https://sqs.us-east-1.amazonaws.com/123456789012/jobs", "example-receipt", 60);
}

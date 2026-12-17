const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    // Replace this with the subscription ARN, not the topic ARN.
    try aws.sns.unsubscribe(client, a, "arn:aws:sns:us-east-1:123456789012:zig-demo:00000000-0000-0000-0000-000000000000");
    std.debug.print("Unsubscribed\n", .{});
}

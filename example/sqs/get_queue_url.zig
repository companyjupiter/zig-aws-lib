const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const url = try aws.sqs.getQueueUrl(client, a, "jobs");
    std.debug.print("{s}\n", .{url});
}

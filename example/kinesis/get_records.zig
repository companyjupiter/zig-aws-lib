const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    _ = try aws.kinesis.getRecords(client, a, "example-iterator", 10);
}

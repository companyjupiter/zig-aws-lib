const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.kinesis.getRecords(client, a, "example-iterator", 10);
    std.debug.print("Records: {d}\n", .{result.Records.len});
}

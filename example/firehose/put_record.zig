const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.firehose.putRecord(client, a, "zig-demo", "hello\n");
    std.debug.print("RecordId: {s}\n", .{result.RecordId});
}

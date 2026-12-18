const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const readings = [_]aws.kinesis.BatchRecord{
        .{ .PartitionKey = "sensor-a", .Data = "{\"tempC\":22}" },
        .{ .PartitionKey = "sensor-b", .Data = "{\"tempC\":19}" },
    };
    const result = try aws.kinesis.putRecords(client, a, "zig-demo", &readings);
    var failed: usize = 0;
    for (result.Records, readings) |out, input| {
        if (out.ErrorCode) |code| {
            failed += 1;
            std.debug.print("{s} failed: {s}\n", .{ input.PartitionKey, code });
        } else {
            std.debug.print("{s} shard={s} sequence={s}\n", .{ input.PartitionKey, out.ShardId.?, out.SequenceNumber.? });
        }
    }
    if (failed != 0) return error.SensorWriteFailed;
}

const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const events = [_][]const u8{
        "{\"event\":\"checkout\"}\n",
        "{\"event\":\"payment\"}\n",
    };
    const batch = try aws.firehose.putRecordBatch(client, a, "zig-demo", &events);
    for (batch.RequestResponses, 0..) |entry, index| {
        if (entry.ErrorCode) |code| {
            std.debug.print("Event {d} failed: {s}\n", .{ index, code });
        } else {
            std.debug.print("Event {d} accepted: {s}\n", .{ index, entry.RecordId.? });
        }
    }
    if (batch.FailedPutCount != 0) return error.PartialDeliveryFailure;
}

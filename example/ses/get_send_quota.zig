const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const quota = try aws.ses.getSendQuota(client, a);
    std.debug.print("Sent in 24 hours {d}, daily limit {d}, maximum rate {d}/s\n", .{ quota.sent_last_24_hours, quota.max_24_hour_send, quota.max_send_rate });
}

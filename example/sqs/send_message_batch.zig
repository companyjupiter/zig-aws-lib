const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const sqs = aws.sqs;
    const url = try sqs.getQueueUrl(client, a, "zig-batch");
    const jobs = [_]sqs.BatchEntry{
        .{ .Id = "invoice-1", .MessageBody = "{\"invoice\":1}" },
        .{ .Id = "invoice-2", .MessageBody = "{\"invoice\":2}" },
    };
    const result = try sqs.sendMessageBatch(client, a, url, &jobs);
    for (result.Successful) |item| std.debug.print("{s} sent as {s}\n", .{ item.Id, item.MessageId });
    for (result.Failed) |item| std.debug.print("{s} failed: {s}, sender fault={}\n", .{ item.Id, item.Code, item.SenderFault });
    if (result.Failed.len != 0) return error.BatchSendFailed;
    if (result.Successful.len != jobs.len) return error.IncompleteBatchResponse;
}

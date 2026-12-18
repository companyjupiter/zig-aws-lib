const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const sqs = aws.sqs;
    const url = try sqs.getQueueUrl(client, a, "zig-batch");
    const jobs = [_]sqs.BatchEntry{
        .{ .Id = "export-1", .MessageBody = "export-a" },
        .{ .Id = "export-2", .MessageBody = "export-b" },
    };
    const sent = try sqs.sendMessageBatch(client, a, url, &jobs);
    if (sent.Failed.len != 0 or sent.Successful.len != jobs.len) return error.IncompleteSend;
    var entries: [jobs.len]sqs.DeleteEntry = undefined;
    var count: usize = 0;
    for (0..3) |_| {
        const messages = try sqs.receiveMessage(client, a, .{ .QueueUrl = url, .WaitTimeSeconds = 2, .MaxNumberOfMessages = 2 });
        for (messages) |message| {
            for (sent.Successful) |item| {
                if (!std.mem.eql(u8, item.MessageId, message.MessageId)) continue;
                for (entries[0..count]) |previous| {
                    if (std.mem.eql(u8, previous.Id, item.Id)) return error.DuplicateDelivery;
                }
                // Replace this demo output with durable processing before acknowledging.
                std.debug.print("Export job: {s}\n", .{message.Body});
                entries[count] = .{ .Id = item.Id, .ReceiptHandle = message.ReceiptHandle };
                count += 1;
                break;
            }
        }
        if (count == jobs.len) break;
    }
    if (count != jobs.len) return error.IncompleteReceive;
    const result = try sqs.deleteMessageBatch(client, a, url, &entries);
    for (result.Successful) |item| std.debug.print("Deleted {s}\n", .{item.Id});
    for (result.Failed) |item| std.debug.print("{s} failed: {s}\n", .{ item.Id, item.Code });
    if (result.Failed.len != 0 or result.Successful.len != count) return error.IncompleteDelete;
}

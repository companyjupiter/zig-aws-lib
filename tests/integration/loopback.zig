//! Runs only against the loopback transport configured by loopback.py.
const std = @import("std");
const aws = @import("aws");
const sqs = aws.sqs;

pub fn main(init: std.process.Init) !void {
    const a = init.arena.allocator();
    var client = try aws.Client.init(init.gpa, init.io, "us-east-1");
    defer client.deinit();
    client.test_port = @import("transport").port;
    client.credentials = .{ .access_key = "EXAMPLE", .secret = "test-only" };
    const cost = try aws.costexplorer.getCostAndUsage(&client, a, .{
        .TimePeriod = .{ .Start = "2026-01-01", .End = "2026-01-02" },
        .Metrics = &.{"UnblendedCost"},
    });
    if (cost.ResultsByTime.len != 1) return error.BadPeriod;
    const metric = cost.ResultsByTime[0].Total.map.get("UnblendedCost") orelse return error.MissingMetric;
    if (!std.mem.eql(u8, metric.Amount, "0.01230") or !std.mem.eql(u8, metric.Unit, "USD")) return error.BadCost;
    const url = try sqs.getQueueUrl(&client, a, "jobs");
    const page = try sqs.listQueues(&client, a, .{ .MaxResults = 1 });
    if (page.QueueUrls.len != 1 or !std.mem.eql(u8, page.QueueUrls[0], url)) return error.BadPage;
    const attrs = try sqs.getQueueAttributes(&client, a, url, &.{"VisibilityTimeout"});
    if (!std.mem.eql(u8, attrs.map.get("VisibilityTimeout") orelse return error.MissingAttribute, "30")) return error.BadAttribute;
    const sent = try sqs.sendMessage(&client, a, .{ .QueueUrl = url, .MessageBody = "demo" });
    const messages = try sqs.receiveMessage(&client, a, .{ .QueueUrl = url, .WaitTimeSeconds = 10 });
    if (messages.len != 1 or !std.mem.eql(u8, messages[0].MessageId, sent.MessageId)) return error.BadMessage;
    const handle = messages[0].ReceiptHandle;
    try sqs.changeMessageVisibility(&client, a, url, handle, 60);
    try sqs.deleteMessage(&client, a, url, handle);
}

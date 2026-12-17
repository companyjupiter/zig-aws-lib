//! Runs only against the loopback transport configured by sqs.py.
const std = @import("std");
const aws = @import("aws");
const sqs = aws.sqs;

pub fn main(init: std.process.Init) !void {
    const a = init.arena.allocator();
    var client = try aws.Client.init(init.gpa, init.io, "us-east-1");
    defer client.deinit();
    client.test_port = @import("transport").port;
    client.credentials = .{ .access_key = "EXAMPLE", .secret = "test-only" };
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

//! Exercise queue state with the same signed requests as the production transport.
const std = @import("std");
const aws = @import("aws");
const sqs = aws.sqs;
const config = @import("transport");

pub fn main(init: std.process.Init) !void {
    const a = init.arena.allocator();
    var client = try aws.Client.init(init.gpa, init.io, "us-east-1");
    defer client.deinit();
    client.test_port = config.port;
    if (config.tls) {
        const now = std.Io.Clock.real.now(init.io);
        try client.http.ca_bundle.addCertsFromFilePath(init.gpa, init.io, now, .cwd(), "ca.pem");
        client.http.now = now;
        client.credentials = .{
            .access_key = init.environ_map.get("AWS_ACCESS_KEY_ID") orelse return error.MissingTestKey,
            .secret = init.environ_map.get("AWS_SECRET_ACCESS_KEY") orelse return error.MissingTestSecret,
        };
    } else {
        client.credentials = .{ .access_key = "test", .secret = "test" };
    }

    if (try @import("app").inspect(&client, a, config.queue) != 30) return error.BadAppTimeout;
    const url = try sqs.getQueueUrl(&client, a, config.queue);
    const page = try sqs.listQueues(&client, a, .{ .QueueNamePrefix = config.queue });
    if (page.QueueUrls.len != 1 or !std.mem.eql(u8, page.QueueUrls[0], url)) return error.UnexpectedQueue;
    const attrs = try sqs.getQueueAttributes(&client, a, url, &.{"VisibilityTimeout"});
    if (!std.mem.eql(u8, attrs.map.get("VisibilityTimeout") orelse return error.MissingTimeout, "30")) return error.BadTimeout;

    if (std.mem.eql(u8, config.queue, "jobs")) {
        for ([_][]const u8{ "zig-temp", "zig-orders.fifo" }) |name| {
            const created = try sqs.createQueue(&client, a, name);
            const resolved = try sqs.getQueueUrl(&client, a, name);
            if (!std.mem.eql(u8, created, resolved)) return error.WrongQueueUrl;
            if (std.mem.endsWith(u8, name, ".fifo")) {
                const flags = try sqs.getQueueAttributes(&client, a, created, &.{"FifoQueue"});
                if (!std.mem.eql(u8, flags.map.get("FifoQueue") orelse return error.MissingFifoFlag, "true")) return error.NotFifo;
            }
            try sqs.deleteQueue(&client, a, created);
            const remaining = try sqs.listQueues(&client, a, .{ .QueueNamePrefix = name });
            if (remaining.QueueUrls.len != 0) return error.QueueStillExists;
        }
        std.debug.print("PASS SQS standard and FIFO queue lifecycle\n", .{});
    }
    const body = "hello, SQS! 안녕하세요";
    const sent = try sqs.sendMessage(&client, a, .{ .QueueUrl = url, .MessageBody = body });
    const first = try sqs.receiveMessage(&client, a, .{ .QueueUrl = url, .WaitTimeSeconds = 2 });
    if (first.len != 1 or !std.mem.eql(u8, first[0].Body, body) or !std.mem.eql(u8, first[0].MessageId, sent.MessageId)) return error.BadDelivery;
    const hidden = try sqs.receiveMessage(&client, a, .{ .QueueUrl = url, .WaitTimeSeconds = 0 });
    if (hidden.len != 0) return error.NotHidden;

    try sqs.changeMessageVisibility(&client, a, url, first[0].ReceiptHandle, 0);
    const again = try sqs.receiveMessage(&client, a, .{ .QueueUrl = url, .WaitTimeSeconds = 2, .VisibilityTimeout = 1 });
    if (again.len == 0) return error.NotRedelivered;
    if (again.len != 1 or !std.mem.eql(u8, again[0].MessageId, sent.MessageId)) return error.WrongMessage;
    try sqs.deleteMessage(&client, a, url, again[0].ReceiptHandle);
    try init.io.sleep(.fromSeconds(2), .awake);
    if ((try sqs.receiveMessage(&client, a, .{ .QueueUrl = url, .WaitTimeSeconds = 1 })).len != 0) return error.DeleteFailed;

    const fifo = try sqs.getQueueUrl(&client, a, "orders.fifo");
    const order = sqs.Send{ .QueueUrl = fifo, .MessageBody = "order", .MessageGroupId = "group", .MessageDeduplicationId = "order-1" };
    _ = try sqs.sendMessage(&client, a, order);
    _ = try sqs.sendMessage(&client, a, order);
    const delivery = try sqs.receiveMessage(&client, a, .{ .QueueUrl = fifo, .MaxNumberOfMessages = 2, .WaitTimeSeconds = 2 });
    if (delivery.len != 1) return error.ExpectedOneOrder;
    try sqs.deleteMessage(&client, a, fifo, delivery[0].ReceiptHandle);
    if ((try sqs.receiveMessage(&client, a, .{ .QueueUrl = fifo, .WaitTimeSeconds = 1 })).len != 0) return error.DuplicateOrder;
}

//! Local typed DynamoDB and SQS transport checks.
const std = @import("std");
const aws = @import("aws");

pub fn main(init: std.process.Init) !void {
    const a = init.arena.allocator();
    var client = try aws.Client.init(init.gpa, init.io, "us-east-1");
    defer client.deinit();
    client.test_port = @import("transport").port;
    client.credentials = .{ .access_key = "TEST", .secret = "fixture" };
    const typed = aws.typed;
    var key: typed.AttributeMap = .{};
    try key.map.put(a, "pk", .{ .S = "demo" });
    const got = try typed.call(&client, a, .dynamo_get, .{ .TableName = "Example", .Key = key, .ConsistentRead = true, .ReturnConsumedCapacity = .TOTAL });
    if (!std.mem.eql(u8, got.Item.?.map.get("pk").?.S, "demo")) return error.BadTypedGet;
    var item: typed.AttributeMap = .{};
    try item.map.put(a, "pk", .{ .S = "demo" });
    try item.map.put(a, "n", .{ .N = "1.20" });
    _ = try typed.call(&client, a, .dynamo_put, .{ .TableName = "Example", .Item = item, .ReturnValues = .ALL_OLD });
    var values: typed.AttributeMap = .{};
    try values.map.put(a, ":n", .{ .N = "2" });
    const updated = try typed.call(&client, a, .dynamo_update, .{ .TableName = "Example", .Key = key, .UpdateExpression = "SET n = :n", .ExpressionAttributeValues = values, .ReturnValues = .ALL_NEW });
    if (!std.mem.eql(u8, updated.Attributes.?.map.get("n").?.N, "2")) return error.BadTypedUpdate;
    _ = try typed.call(&client, a, .dynamo_delete, .{ .TableName = "Example", .Key = key, .ReturnValues = .ALL_OLD });
    const legacy = try aws.dynamodb.getItem(&client, a, .{ .TableName = "Example", .Key = .{ .pk = .{ .S = "demo" } } });
    if (!std.mem.eql(u8, try aws.dynamodb.stringAttribute(legacy.Item.?, "pk") orelse "", "demo")) return error.BadLegacyGet;
    const sent = try typed.call(&client, a, .sqs_send, .{ .QueueUrl = "jobs", .MessageBody = "hello", .DelaySeconds = 0 });
    if (!std.mem.eql(u8, sent.MessageId, "m1")) return error.BadTypedSend;
    const messages = try typed.call(&client, a, .sqs_receive, .{ .QueueUrl = "jobs", .MaxNumberOfMessages = 1 });
    if (messages.len != 1 or !std.mem.eql(u8, messages[0].Body, "hello")) return error.BadTypedReceive;
    try typed.call(&client, a, .sqs_delete, .{ .QueueUrl = "jobs", .ReceiptHandle = messages[0].ReceiptHandle });
}

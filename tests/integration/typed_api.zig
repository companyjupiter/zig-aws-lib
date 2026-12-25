//! Local typed DynamoDB and SQS transport checks.
const std = @import("std");
const aws = @import("aws");

fn expect(expected: anyerror, result: anyerror!void) !void {
    if (result) |_| return error.UnexpectedSuccess else |err| if (err != expected) return err;
}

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
    const Order = struct { customer: []const u8, number: u32, stage: enum { new, done } = .new, note: ?[]const u8 = null };
    const orders: aws.dynamodb.TypedTable(Order, .{ .partition_key = "customer", .sort_key = "number" }) = .{ .client = &client, .name = "Orders" };
    var number: u32 = 6;
    number += 1;
    const order: @TypeOf(orders).Key = .{ .customer = "c1", .number = number };
    try orders.create(a, .{ .customer = "c1", .number = number });
    try expect(error.ConditionFailed, orders.create(a, .{ .customer = "c1", .number = 7, .stage = .done }));
    const found = (try orders.get(a, order, .{ .consistent = true })).?;
    if (found.number != 7 or found.stage != .new or found.note != null) return error.BadTableGet;
    if (try orders.get(a, order, .{}) != null) return error.BadTableMiss;
    try orders.update(a, order, .{ .stage = .done, .note = "paid" }, .{ .stage = found.stage });
    try expect(error.ConditionFailed, orders.update(a, order, .{ .note = null }, .{}));
    try orders.delete(a, order, .{});
    try expect(error.ConditionFailed, orders.delete(a, order, .{ .stage = .done }));
    try expect(error.Aws, orders.delete(a, order, .{}));
    if (!std.mem.eql(u8, client.last_error, "AccessDeniedException")) return error.BadTableError;
    const sent = try typed.call(&client, a, .sqs_send, .{ .QueueUrl = "jobs", .MessageBody = "hello", .DelaySeconds = 0 });
    if (!std.mem.eql(u8, sent.MessageId, "m1")) return error.BadTypedSend;
    const messages = try typed.call(&client, a, .sqs_receive, .{ .QueueUrl = "jobs", .MaxNumberOfMessages = 1 });
    if (messages.len != 1 or !std.mem.eql(u8, messages[0].Body, "hello")) return error.BadTypedReceive;
    try typed.call(&client, a, .sqs_delete, .{ .QueueUrl = "jobs", .ReceiptHandle = messages[0].ReceiptHandle });
}

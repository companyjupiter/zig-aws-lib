//! Local typed request checks.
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
    try sameRequests(&client, a);
}

/// Sends each request twice, first typed and then through the service module. typed_api.py compares them.
fn sameRequests(c: *aws.Client, a: std.mem.Allocator) !void {
    const call = aws.typed.call;
    const same = std.testing.expectEqualDeep;
    const bucket = try aws.s3.Bucket.init(c, a, "example-bucket");
    const put: aws.s3.Bucket.PutOptions = .{ .once = true, .encryption = .aes256 };
    try call(c, a, .s3_put, .{ .bucket = "example-bucket", .key = "a b.txt", .bytes = "hello", .options = put });
    try bucket.putBytes(a, "a b.txt", "hello", put);
    const object = try call(c, a, .s3_get, .{ .bucket = "example-bucket", .key = "a b.txt" });
    try same(try bucket.getObject(a, "a b.txt"), object);
    try std.testing.expectEqualStrings("hello", object);
    const info = try call(c, a, .s3_head, .{ .bucket = "example-bucket", .key = "a b.txt" });
    try same(try bucket.headObject(a, "a b.txt"), info);
    try std.testing.expectEqualStrings("FULL_OBJECT", info.kind.?);
    const objects = try call(c, a, .s3_list, .{ .bucket = "example-bucket", .prefix = "a" });
    try same(try bucket.listObjectsV2(a, "a"), objects);
    try std.testing.expectEqual(5, objects[0].size);
    try call(c, a, .s3_delete, .{ .bucket = "example-bucket", .key = "a b.txt" });
    try bucket.deleteObject(a, "a b.txt");
    const identity = try call(c, a, .sts_get_caller_identity, .{});
    try same(try aws.sts.getCallerIdentity(c, a), identity);
    try std.testing.expectEqualStrings("123456789012", identity.account);
    const role: aws.sts.Role = .{ .arn = "arn:aws:iam::123456789012:role/demo", .session_name = "demo", .external_id = "x" };
    const credentials = try call(c, a, .sts_assume_role, role);
    try same(try aws.sts.assumeRole(c, a, role), credentials);
    try std.testing.expectEqualStrings("token", credentials.session_token);
    const options: aws.lambda.InvokeOptions = .{ .Qualifier = "live", .LogType = .Tail };
    const reply = try call(c, a, .lambda_invoke, .{ .FunctionName = "demo", .Payload = "{\"n\":1}", .options = options });
    try same(try aws.lambda.invoke(c, a, "demo", "{\"n\":1}", options), reply);
    try std.testing.expectEqualStrings("Unhandled", reply.FunctionError.?);
    const function = try call(c, a, .lambda_get_configuration, .{ .FunctionName = "demo" });
    try same(try aws.lambda.getFunctionConfiguration(c, a, "demo"), function);
    try std.testing.expectEqual(128, function.MemorySize.?);
    const page = try call(c, a, .lambda_list, .{ .MaxItems = 5 });
    try same(try aws.lambda.listFunctions(c, a, .{ .MaxItems = 5 }), page);
    try std.testing.expectEqualStrings("next", page.NextMarker.?);
    // The checks of the service functions apply before anything is sent.
    if (call(c, a, .s3_get, .{ .bucket = "No", .key = "a" })) |_| return error.UnexpectedSuccess else |err| if (err != error.InvalidBucket) return err;
    if (call(c, a, .sts_assume_role, .{ .arn = role.arn, .session_name = "demo", .duration_s = 1 })) |_| return error.UnexpectedSuccess else |err| if (err != error.InvalidDuration) return err;
}

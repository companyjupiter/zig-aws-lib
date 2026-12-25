//! Comptime-selected request and response shapes for the main calls of DynamoDB, SQS, S3, STS and Lambda.
//! Maps and slices in requests are borrowed. Decoded responses use the caller's allocator.
const std = @import("std");
const api = @import("client.zig");
const sqs = @import("../services/sqs/root.zig");
const s3 = @import("../services/s3/root.zig");
const sts = @import("../services/sts/root.zig");
const lambda = @import("../services/lambda/root.zig");
const json = @import("../protocol/json.zig");
const S = []const u8;
const A = std.mem.Allocator;

/// DynamoDB's wire representation. N and binary values retain their wire strings;
/// B and BS are base64-encoded. Object mapping is a separate API.
pub const AttributeValue = union(enum) {
    S: S,
    N: S,
    B: S,
    BOOL: bool,
    NULL: bool,
    SS: []const S,
    NS: []const S,
    BS: []const S,
    L: []const AttributeValue,
    M: AttributeMap,
};
pub const AttributeMap = std.json.ArrayHashMap(AttributeValue);
pub const NameMap = std.json.ArrayHashMap(S);
pub const Capacity = enum { INDEXES, TOTAL, NONE };
pub const WriteReturnValues = enum { NONE, ALL_OLD };
pub const UpdateReturnValues = enum { NONE, ALL_OLD, UPDATED_OLD, ALL_NEW, UPDATED_NEW };

pub const GetItem = struct {
    TableName: S,
    Key: AttributeMap,
    ConsistentRead: ?bool = null,
    ProjectionExpression: ?S = null,
    ExpressionAttributeNames: ?NameMap = null,
    ReturnConsumedCapacity: ?Capacity = null,
};
pub const PutItem = struct {
    TableName: S,
    Item: AttributeMap,
    ConditionExpression: ?S = null,
    ExpressionAttributeNames: ?NameMap = null,
    ExpressionAttributeValues: ?AttributeMap = null,
    ReturnValues: ?WriteReturnValues = null,
    ReturnConsumedCapacity: ?Capacity = null,
};
pub const UpdateItem = struct {
    TableName: S,
    Key: AttributeMap,
    UpdateExpression: S,
    ConditionExpression: ?S = null,
    ExpressionAttributeNames: ?NameMap = null,
    ExpressionAttributeValues: ?AttributeMap = null,
    ReturnValues: ?UpdateReturnValues = null,
    ReturnConsumedCapacity: ?Capacity = null,
};
pub const DeleteItem = struct {
    TableName: S,
    Key: AttributeMap,
    ConditionExpression: ?S = null,
    ExpressionAttributeNames: ?NameMap = null,
    ExpressionAttributeValues: ?AttributeMap = null,
    ReturnValues: ?WriteReturnValues = null,
    ReturnConsumedCapacity: ?Capacity = null,
};
pub const GetResult = struct { Item: ?AttributeMap = null, ConsumedCapacity: ?std.json.Value = null };
pub const WriteResult = struct { Attributes: ?AttributeMap = null, ConsumedCapacity: ?std.json.Value = null, ItemCollectionMetrics: ?std.json.Value = null };
pub const DeleteMessage = struct { QueueUrl: S, ReceiptHandle: S };

pub const ObjectKey = struct { bucket: S, key: S };
pub const PutObject = struct { bucket: S, key: S, bytes: S, options: s3.Bucket.PutOptions = .{} };
pub const ListObjects = struct { bucket: S, prefix: S = "" };
pub const GetFunction = struct { FunctionName: S };
/// `Payload` is JSON text. Check `FunctionError` in the response, because a function that fails still returns normally.
pub const Invoke = struct { FunctionName: S, Payload: S, options: lambda.InvokeOptions = .{} };

pub const Operation = enum {
    dynamo_get,
    dynamo_put,
    dynamo_update,
    dynamo_delete,
    sqs_send,
    sqs_receive,
    sqs_delete,
    s3_get,
    s3_put,
    s3_head,
    s3_delete,
    s3_list,
    sts_get_caller_identity,
    sts_assume_role,
    lambda_invoke,
    lambda_get_configuration,
    lambda_list,
};
pub fn Request(comptime op: Operation) type {
    return switch (op) {
        .dynamo_get => GetItem,
        .dynamo_put => PutItem,
        .dynamo_update => UpdateItem,
        .dynamo_delete => DeleteItem,
        .sqs_send => sqs.Send,
        .sqs_receive => sqs.Receive,
        .sqs_delete => DeleteMessage,
        .s3_get, .s3_head, .s3_delete => ObjectKey,
        .s3_put => PutObject,
        .s3_list => ListObjects,
        .sts_get_caller_identity => struct {},
        .sts_assume_role => sts.Role,
        .lambda_invoke => Invoke,
        .lambda_get_configuration => GetFunction,
        .lambda_list => lambda.Options,
    };
}
pub fn Response(comptime op: Operation) type {
    return switch (op) {
        .dynamo_get => GetResult,
        .dynamo_put, .dynamo_update, .dynamo_delete => WriteResult,
        .sqs_send => sqs.Sent,
        .sqs_receive => []const sqs.Message,
        .sqs_delete, .s3_put, .s3_delete => void,
        .s3_get => S,
        .s3_head => s3.ObjectInfo,
        .s3_list => []const s3.Object,
        .sts_get_caller_identity => sts.Identity,
        .sts_assume_role => @import("sigv4.zig").Credentials,
        .lambda_invoke => lambda.Invocation,
        .lambda_get_configuration => lambda.Configuration,
        .lambda_list => lambda.Page,
    };
}

/// The operation selects both the input and output types at compile time. Each one sends the same
/// request as the function of its service module, with the same checks, retries and errors.
pub fn call(c: *api.Client, a: A, comptime op: Operation, input: Request(op)) !Response(op) {
    return switch (op) {
        .dynamo_get => c.json(a, .GetItem, input, Response(op)),
        .dynamo_put => c.json(a, .PutItem, input, Response(op)),
        .dynamo_update => c.json(a, .UpdateItem, input, Response(op)),
        .dynamo_delete => c.json(a, .DeleteItem, input, Response(op)),
        .sqs_send => sqs.sendMessage(c, a, input),
        .sqs_receive => sqs.receiveMessage(c, a, input),
        .sqs_delete => sqs.deleteMessage(c, a, input.QueueUrl, input.ReceiptHandle),
        .s3_get => (try s3.Bucket.init(c, a, input.bucket)).getObject(a, input.key),
        .s3_put => (try s3.Bucket.init(c, a, input.bucket)).putBytes(a, input.key, input.bytes, input.options),
        .s3_head => (try s3.Bucket.init(c, a, input.bucket)).headObject(a, input.key),
        .s3_delete => (try s3.Bucket.init(c, a, input.bucket)).deleteObject(a, input.key),
        .s3_list => (try s3.Bucket.init(c, a, input.bucket)).listObjectsV2(a, input.prefix),
        .sts_get_caller_identity => sts.getCallerIdentity(c, a),
        .sts_assume_role => sts.assumeRole(c, a, input),
        .lambda_invoke => lambda.invoke(c, a, input.FunctionName, input.Payload, input.options),
        .lambda_get_configuration => lambda.getFunctionConfiguration(c, a, input.FunctionName),
        .lambda_list => lambda.listFunctions(c, a, input),
    };
}

test "Typed operations map requests, enums and responses" {
    try std.testing.expect(Request(.dynamo_get) == GetItem);
    try std.testing.expect(Response(.dynamo_get) == GetResult);
    try std.testing.expect(Request(.sqs_send) == sqs.Send);
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var key: AttributeMap = .{};
    try key.map.put(a, "pk", .{ .S = "demo" });
    const input: GetItem = .{ .TableName = "Example", .Key = key, .ConsistentRead = true, .ReturnConsumedCapacity = .TOTAL };
    const encoded = try json.encode(a, input);
    const parsed = try json.decode(std.json.Value, a, encoded);
    try std.testing.expectEqualStrings("TOTAL", parsed.object.get("ReturnConsumedCapacity").?.string);
    try std.testing.expect(parsed.object.get("ProjectionExpression") == null);
    try std.testing.expectEqualStrings("demo", parsed.object.get("Key").?.object.get("pk").?.object.get("S").?.string);
    const response = try json.decode(GetResult, a, "{\"Item\":{\"pk\":{\"S\":\"demo\"},\"n\":{\"N\":\"1.20\"}}}");
    try std.testing.expectEqualStrings("1.20", response.Item.?.map.get("n").?.N);
}

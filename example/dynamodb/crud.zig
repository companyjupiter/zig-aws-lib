const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    return runArgs(client, a, &.{ "Example", "demo-42" });
}

pub const usage = " TABLE KEY";
pub const arg_count = 2;
pub fn runArgs(client: *aws.Client, a: std.mem.Allocator, args: []const []const u8) !void {
    if (args.len != arg_count or args[1].len == 0) return error.InvalidArguments;
    const db = aws.dynamodb;
    const table = args[0];
    const key = .{ .pk = .{ .S = args[1] } };
    var nonce: [16]u8 = undefined;
    client.http.io.random(&nonce);
    const hex = std.fmt.bytesToHex(nonce, .lower);
    const owner: []const u8 = &hex;
    _ = db.putItem(client, a, .{ .TableName = table, .Item = .{ .pk = key.pk, .demoOwner = .{ .S = owner }, .demoStage = .{ .S = "new" } }, .ConditionExpression = "attribute_not_exists(pk)" }) catch |err| {
        if (err == error.Aws and std.mem.eql(u8, client.last_error, "ConditionalCheckFailedException")) return error.KeyAlreadyExists;
        return err;
    };
    const read = .{ .TableName = table, .Key = key, .ConsistentRead = true };
    const created = (try db.getItem(client, a, read)).Item orelse return error.ItemMissing;
    if (!std.mem.eql(u8, try db.stringAttribute(created, "demoStage") orelse "", "new")) return error.UnexpectedStage;
    const condition = "demoOwner = :owner AND demoStage = :stage";
    const updated = try db.updateItem(client, a, .{ .TableName = table, .Key = key, .ConditionExpression = condition, .UpdateExpression = "SET demoStage = :next", .ExpressionAttributeValues = .{ .@":owner" = .{ .S = owner }, .@":stage" = .{ .S = "new" }, .@":next" = .{ .S = "done" } }, .ReturnValues = "ALL_NEW" });
    const result = updated.Attributes orelse return error.ItemMissing;
    if (!std.mem.eql(u8, try db.stringAttribute(result, "demoStage") orelse "", "done")) return error.UnexpectedStage;
    _ = try db.deleteItem(client, a, .{ .TableName = table, .Key = key, .ConditionExpression = condition, .ExpressionAttributeValues = .{ .@":owner" = .{ .S = owner }, .@":stage" = .{ .S = "done" } } });
    if ((try db.getItem(client, a, read)).Item != null) return error.ItemStillPresent;
    std.debug.print("Verified create, read, update and delete\n", .{});
}

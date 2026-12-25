const std = @import("std");
const aws = @import("aws");

const Item = struct { pk: []const u8, demoOwner: []const u8, demoStage: enum { new, done } };
const Items = aws.dynamodb.TypedTable(Item, .{ .partition_key = "pk" });

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    return runArgs(client, a, &.{ "Example", "demo-42" });
}

pub const usage = " TABLE KEY";
pub const arg_count = 2;
pub fn runArgs(client: *aws.Client, a: std.mem.Allocator, args: []const []const u8) !void {
    if (args.len != arg_count or args[1].len == 0) return error.InvalidArguments;
    const items: Items = .{ .client = client, .name = args[0] };
    const key: Items.Key = .{ .pk = args[1] };
    var nonce: [16]u8 = undefined;
    client.http.io.random(&nonce);
    const hex = std.fmt.bytesToHex(nonce, .lower);
    const owner: []const u8 = &hex;
    items.create(a, .{ .pk = key.pk, .demoOwner = owner, .demoStage = .new }) catch |err|
        return if (err == error.ConditionFailed) error.KeyAlreadyExists else err;
    const created = try items.get(a, key, .{ .consistent = true }) orelse return error.ItemMissing;
    if (created.demoStage != .new) return error.UnexpectedStage;
    try items.update(a, key, .{ .demoStage = .done }, .{ .demoOwner = owner, .demoStage = .new });
    const updated = try items.get(a, key, .{ .consistent = true }) orelse return error.ItemMissing;
    if (updated.demoStage != .done) return error.UnexpectedStage;
    try items.delete(a, key, .{ .demoOwner = owner, .demoStage = .done });
    if (try items.get(a, key, .{ .consistent = true }) != null) return error.ItemStillPresent;
    std.debug.print("Verified create, read, update and delete\n", .{});
}

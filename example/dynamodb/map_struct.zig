const std = @import("std");
const aws = @import("aws");

pub const local = true;
const Item = struct { pk: []const u8, count: u32, price: aws.dynamodb.mapper.Number, payload: aws.dynamodb.mapper.Binary, note: ?[]const u8 = null };

pub fn run(_: *aws.Client, a: std.mem.Allocator) !void {
    const input: Item = .{ .pk = "user-42", .count = 3, .price = .{ .text = "19.95" }, .payload = .{ .bytes = "\x00\xff" } };
    const attributes = try aws.dynamodb.mapper.marshal(a, input);
    const restored = try aws.dynamodb.mapper.unmarshal(Item, a, attributes, .{});
    std.debug.print("{s}: {d}, price {s}, {d} binary bytes\n", .{ restored.pk, restored.count, restored.price.text, restored.payload.bytes.len });
}

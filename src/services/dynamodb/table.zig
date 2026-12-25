//! Reads and writes the items of one table as Zig structs.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const typed = @import("../../core/typed.zig");
const mapper = @import("mapper.zig");
const S = []const u8;
const A = std.mem.Allocator;

pub const KeyFields = struct { partition_key: S, sort_key: ?S = null };
pub const GetOptions = struct { consistent: bool = false };

/// A table whose items are `T`. `keys` names the fields of `T` that form the table's key. A missing
/// field, or one whose type cannot be a key, is a compile error. The client and name are borrowed.
///
/// Requests and results use the arena passed to each call. Every write is sent once.
///
/// Attributes that `T` does not have are ignored when reading and kept by `update`. That holds only
/// for the item's own attributes: a nested struct or list is written and compared as a whole, so
/// changing one drops whatever `T` does not know inside it.
pub fn TypedTable(comptime T: type, comptime keys: KeyFields) type {
    if (@typeInfo(T) != .@"struct") @compileError("Table items must be a struct");
    checkKey(T, keys.partition_key);
    if (keys.sort_key) |sort| {
        checkKey(T, sort);
        if (std.mem.eql(u8, sort, keys.partition_key)) @compileError("The sort key must differ from the partition key");
    }
    return struct {
        client: *Client,
        name: S,

        const Self = @This();
        /// The key fields of `T`, all required.
        pub const Key = KeyOf(T, keys);

        /// Returns null if there is no such item.
        pub fn get(self: Self, a: A, key: Key, options: GetOptions) !?T {
            const found = try typed.call(self.client, a, .dynamo_get, .{ .TableName = self.name, .Key = try mapper.marshal(a, key), .ConsistentRead = options.consistent });
            return try mapper.unmarshal(T, a, found.Item orelse return null, .{ .ignore_unknown_fields = true });
        }

        /// Adds a new item. Returns `error.ConditionFailed` if the key is taken.
        pub fn create(self: Self, a: A, item: T) !void {
            const write: Write = try .init(a, "attribute_not_exists", .{});
            return self.finish(typed.call(self.client, a, .dynamo_put, .{
                .TableName = self.name,
                .Item = try mapper.marshal(a, item),
                .ConditionExpression = write.condition.items,
                .ExpressionAttributeNames = write.names,
            }));
        }

        /// Sets the fields in `changes`, such as `.{ .stage = .done }`, if the item exists and still
        /// has the values in `expected`. Returns `error.ConditionFailed` otherwise. A missing attribute
        /// has the value that `get` gives it: the default of its field, or null.
        pub fn update(self: Self, a: A, key: Key, changes: anytype, expected: anytype) !void {
            const names = comptime fieldNames(@TypeOf(changes));
            if (names.len == 0) @compileError("An update needs at least one change");
            var write: Write = try .init(a, "attribute_exists", expected);
            var set: std.ArrayList(u8) = .empty;
            inline for (names, 0..) |name, i| {
                comptime if (isKey(name)) @compileError("The key field " ++ name ++ " cannot be changed");
                const pair = try write.add(a, name, @field(changes, name));
                try set.print(a, "{s}{s} = {s}", .{ if (i == 0) "SET " else ", ", pair[0], pair[1] });
            }
            return self.finish(typed.call(self.client, a, .dynamo_update, .{
                .TableName = self.name,
                .Key = try mapper.marshal(a, key),
                .UpdateExpression = set.items,
                .ConditionExpression = write.condition.items,
                .ExpressionAttributeNames = write.names,
                .ExpressionAttributeValues = write.values,
            }));
        }

        /// Deletes the item if it exists and still has the values in `expected`, and returns
        /// `error.ConditionFailed` otherwise.
        pub fn delete(self: Self, a: A, key: Key, expected: anytype) !void {
            const write: Write = try .init(a, "attribute_exists", expected);
            return self.finish(typed.call(self.client, a, .dynamo_delete, .{
                .TableName = self.name,
                .Key = try mapper.marshal(a, key),
                .ConditionExpression = write.condition.items,
                .ExpressionAttributeNames = write.names,
                .ExpressionAttributeValues = if (write.values.map.count() == 0) null else write.values,
            }));
        }

        fn finish(self: Self, result: anytype) !void {
            _ = result catch |err| {
                if (err == error.Aws and std.mem.eql(u8, self.client.last_error, "ConditionalCheckFailedException")) return error.ConditionFailed;
                return err;
            };
        }

        fn isKey(comptime name: S) bool {
            return @hasField(Key, name);
        }

        /// Field names can be reserved words, so expressions refer to `#n` and `:n`.
        const Write = struct {
            names: typed.NameMap = .{},
            values: typed.AttributeMap = .{},
            condition: std.ArrayList(u8) = .empty,

            fn init(a: A, comptime existence: S, expected: anytype) !Write {
                var write: Write = .{};
                try write.names.map.put(a, "#key", keys.partition_key);
                try write.condition.print(a, "{s}(#key)", .{existence});
                inline for (comptime fieldNames(@TypeOf(expected))) |name| {
                    comptime if (isKey(name)) @compileError("The key field " ++ name ++ " is already part of the condition");
                    const pair = try write.add(a, name, @field(expected, name));
                    if (try readsWhenMissing(a, name, write.values.map.get(pair[1]).?)) try write.condition.print(a, " AND (attribute_not_exists({s}) OR {s} = {s})", .{ pair[0], pair[0], pair[1] }) else try write.condition.print(a, " AND {s} = {s}", .{ pair[0], pair[1] });
                }
                return write;
            }

            fn add(write: *Write, a: A, comptime name: S, value: anytype) ![2]S {
                if (!@hasField(T, name)) @compileError("No field " ++ name ++ " in " ++ @typeName(T));
                const n = write.values.map.count();
                const pair = [2]S{ try std.fmt.allocPrint(a, "#{d}", .{n}), try std.fmt.allocPrint(a, ":{d}", .{n}) };
                try write.names.map.put(a, pair[0], name);
                try write.values.map.put(a, pair[1], try encode(a, name, value));
                return pair;
            }

            fn encode(a: A, comptime name: S, value: @FieldType(T, name)) !typed.AttributeValue {
                return (try mapper.marshal(a, struct { value: @FieldType(T, name) }{ .value = value })).map.get("value").?;
            }

            /// Whether `get` gives this value for a missing attribute.
            fn readsWhenMissing(a: A, comptime name: S, value: typed.AttributeValue) !bool {
                const Field = @FieldType(T, name);
                const attrs = @typeInfo(T).@"struct".field_attrs[std.meta.fieldIndex(T, name).?];
                const default = attrs.defaultValue(Field) orelse return @typeInfo(Field) == .optional and value == .NULL;
                const texts = [2]S{ try std.json.Stringify.valueAlloc(a, try encode(a, name, default), .{}), try std.json.Stringify.valueAlloc(a, value, .{}) };
                return std.mem.eql(u8, texts[0], texts[1]);
            }
        };
    };
}

fn fieldNames(comptime Fields: type) []const S {
    const info = @typeInfo(Fields);
    if (info != .@"struct") @compileError("Pass fields, such as .{ .stage = .done }");
    return info.@"struct".field_names;
}

fn checkKey(comptime T: type, comptime name: S) void {
    if (!@hasField(T, name)) @compileError("No key field " ++ name ++ " in " ++ @typeName(T));
    const Field = @FieldType(T, name);
    const valid = Field == S or Field == mapper.Number or Field == mapper.Binary or switch (@typeInfo(Field)) {
        .int, .@"enum" => true,
        else => false,
    };
    if (!valid) @compileError("The key field " ++ name ++ " must be a string, integer, enum, mapper.Number or mapper.Binary");
}

fn KeyOf(comptime T: type, comptime keys: KeyFields) type {
    const names: []const S = if (keys.sort_key) |sort| &.{ keys.partition_key, sort } else &.{keys.partition_key};
    var types: [names.len]type = undefined;
    for (&types, names) |*Field, name| Field.* = @FieldType(T, name);
    return @Struct(.auto, null, names, &types, &@splat(.{}));
}

const Order = struct {
    customer: S,
    number: u32,
    stage: enum { new, done } = .new,
    note: ?S = null,
};
const Orders = TypedTable(Order, .{ .partition_key = "customer", .sort_key = "number" });

test "DynamoDB table keys hold only the key fields" {
    const names = @typeInfo(Orders.Key).@"struct".field_names;
    try std.testing.expectEqual(2, names.len);
    try std.testing.expectEqualStrings("customer", names[0]);
    const Simple = TypedTable(Order, .{ .partition_key = "customer" });
    const key: Simple.Key = .{ .customer = "c" };
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const map = (try mapper.marshal(arena.allocator(), key)).map;
    try std.testing.expectEqual(1, map.count());
    try std.testing.expectEqualStrings("c", map.get("customer").?.S);
}

test "DynamoDB table conditions number their fields" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var write: Orders.Write = try .init(a, "attribute_exists", .{ .stage = .done, .note = null });
    try std.testing.expectEqualStrings("attribute_exists(#key) AND #0 = :0 AND (attribute_not_exists(#1) OR #1 = :1)", write.condition.items);
    try std.testing.expectEqualStrings("customer", write.names.map.get("#key").?);
    try std.testing.expectEqualStrings("note", write.names.map.get("#1").?);
    try std.testing.expectEqualStrings("done", write.values.map.get(":0").?.S);
    // The same field can be both expected and changed.
    const pair = try write.add(a, "stage", .new);
    try std.testing.expectEqualStrings("#2", pair[0]);
    try std.testing.expectEqualStrings("new", write.values.map.get(":2").?.S);
}

test "DynamoDB table conditions accept a missing attribute that reads as expected" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const Item = struct { id: S, stage: enum { new, done } = .new, label: ?S = "x", note: ?S, size: u32 };
    const Write = TypedTable(Item, .{ .partition_key = "id" }).Write;
    const either = "attribute_exists(#key) AND (attribute_not_exists(#0) OR #0 = :0)";
    const present = "attribute_exists(#key) AND #0 = :0";
    inline for (.{
        .{ .{ .stage = .new }, either }, .{ .{ .stage = .done }, present },
        .{ .{ .label = "x" }, either },  .{ .{ .label = null }, present },
        .{ .{ .note = null }, either },  .{ .{ .note = "x" }, present },
        .{ .{ .size = 0 }, present },
    }) |case| {
        const write: Write = try .init(a, "attribute_exists", case[0]);
        try std.testing.expectEqualStrings(case[1], write.condition.items);
    }
}

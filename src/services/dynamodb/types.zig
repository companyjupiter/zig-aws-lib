const std = @import("std");
const S = []const u8;
const Value = std.json.Value;
pub const Tables = struct { TableNames: []const S, LastEvaluatedTableName: ?S = null };
pub const Options = struct { ExclusiveStartTableName: ?S = null, Limit: u8 = 100 };

pub const Get = struct { Item: ?Value = null, ConsumedCapacity: ?Value = null };
pub const Write = struct { Attributes: ?Value = null, ConsumedCapacity: ?Value = null, ItemCollectionMetrics: ?Value = null };
pub const Page = struct {
    Items: []const Value = &.{},
    Count: usize,
    ScannedCount: ?usize = null,
    LastEvaluatedKey: ?Value = null,
    ConsumedCapacity: ?Value = null,
};

pub const Key = struct { name: S, kind: enum { S, N, B } = .S };
pub const CreateOptions = struct { name: S, partition_key: Key, sort_key: ?Key = null };
pub const Attribute = struct { AttributeName: S, AttributeType: S };
pub const Schema = struct { AttributeName: S, KeyType: S };
pub const Table = struct {
    TableName: S,
    TableStatus: S,
    TableArn: ?S = null,
    ItemCount: ?u64 = null,
    KeySchema: []const Schema = &.{},
    AttributeDefinitions: []const Attribute = &.{},
};

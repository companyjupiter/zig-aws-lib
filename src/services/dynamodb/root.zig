//! Native DynamoDB JSON. Supply a Zig struct or std.json.Value with the API's
//! field names. Attribute values retain their type tags, including N as a string.
const std = @import("std");
const api = @import("../../core/client.zig");
const json = @import("../../protocol/json.zig");
const Pages = @import("../../core/pages.zig").Pages;
const wait = @import("../../core/wait.zig");
const Allocator = std.mem.Allocator;
const types = @import("types.zig");
pub const mapper = @import("mapper.zig");
pub const TypedTable = @import("table.zig").TypedTable;
pub const Tables = types.Tables;
pub const Options = types.Options;
pub const Get = types.Get;
pub const Write = types.Write;
pub const Page = types.Page;

pub const Key = types.Key;
pub const CreateOptions = types.CreateOptions;
pub const Table = types.Table;

fn validateCreate(input: CreateOptions) !void {
    if (input.name.len < 3 or input.name.len > 255) return error.InvalidTableName;
    for (input.name) |ch| if (!std.ascii.isAlphanumeric(ch) and std.mem.indexOfScalar(u8, "_.-", ch) == null) return error.InvalidTableName;
    if (input.partition_key.name.len == 0 or input.partition_key.name.len > 255) return error.InvalidKeyName;
    if (input.sort_key) |key| {
        if (key.name.len == 0 or key.name.len > 255) return error.InvalidKeyName;
        if (std.mem.eql(u8, key.name, input.partition_key.name)) return error.DuplicateKey;
    }
}

/// Creates an on-demand table. Use waitForTable before accessing items.
pub fn createTable(c: *api.Client, a: Allocator, input: CreateOptions) !Table {
    try validateCreate(input);
    var attrs: [2]types.Attribute = undefined;
    var schema: [2]types.Schema = undefined;
    const keys = [_]Key{ input.partition_key, input.sort_key orelse input.partition_key };
    const count: usize = if (input.sort_key == null) 1 else 2;
    for (keys[0..count], 0..) |key, i| {
        attrs[i] = .{ .AttributeName = key.name, .AttributeType = @tagName(key.kind) };
        schema[i] = .{ .AttributeName = key.name, .KeyType = if (i == 0) "HASH" else "RANGE" };
    }
    const result = try c.json(a, .CreateTable, .{ .TableName = input.name, .BillingMode = "PAY_PER_REQUEST", .KeySchema = schema[0..count], .AttributeDefinitions = attrs[0..count] }, struct { TableDescription: Table });
    return result.TableDescription;
}
pub const TtlSpecification = struct { Enabled: bool, AttributeName: []const u8 };
pub const TtlDescription = struct { TimeToLiveStatus: []const u8, AttributeName: ?[]const u8 = null };
pub const Backups = struct { ContinuousBackupsStatus: []const u8, PointInTimeRecoveryDescription: ?struct { PointInTimeRecoveryStatus: []const u8 } = null };

fn validateTtl(spec: TtlSpecification) !void {
    const length = try std.unicode.utf8CountCodepoints(spec.AttributeName);
    if (length == 0 or length > 255) return error.InvalidTtlAttribute;
}
/// The returned setting is a request acknowledgement. Check describeTimeToLive for progress.
pub fn updateTimeToLive(c: *api.Client, a: Allocator, name: []const u8, spec: TtlSpecification) !TtlSpecification {
    try validateTtl(spec);
    const reply = try c.json(a, .UpdateTimeToLive, .{ .TableName = name, .TimeToLiveSpecification = spec }, struct { TimeToLiveSpecification: TtlSpecification });
    return reply.TimeToLiveSpecification;
}
pub fn describeTimeToLive(c: *api.Client, a: Allocator, name: []const u8) !TtlDescription {
    const reply = try c.json(a, .DescribeTimeToLive, .{ .TableName = name }, struct { TimeToLiveDescription: TtlDescription });
    return reply.TimeToLiveDescription;
}
pub fn describeContinuousBackups(c: *api.Client, a: Allocator, name: []const u8) !Backups {
    const reply = try c.json(a, .DescribeContinuousBackups, .{ .TableName = name }, struct { ContinuousBackupsDescription: Backups });
    return reply.ContinuousBackupsDescription;
}

pub const Backup = struct { BackupArn: []const u8, BackupName: []const u8, BackupStatus: []const u8, BackupType: []const u8, BackupSizeBytes: ?u64 = null };
pub const BackupOptions = struct { TableName: ?[]const u8 = null, Limit: u32 = 100, ExclusiveStartBackupArn: ?[]const u8 = null };
pub const BackupPage = struct { BackupSummaries: []const Backup = &.{}, LastEvaluatedBackupArn: ?[]const u8 = null };
fn validateBackupName(name: []const u8) !void {
    if (name.len < 3 or name.len > 255) return error.InvalidBackupName;
    for (name) |ch| if (!std.ascii.isAlphanumeric(ch) and std.mem.indexOfScalar(u8, "_.-", ch) == null) return error.InvalidBackupName;
}
fn validateBackupLimit(limit: u32) !void {
    if (limit == 0 or limit > 100) return error.InvalidBackupLimit;
}
/// Starts a billable on-demand backup. Creation is asynchronous.
pub fn createBackup(c: *api.Client, a: Allocator, table: []const u8, name: []const u8) !Backup {
    try validateBackupName(name);
    return (try c.json(a, .CreateBackup, .{ .TableName = table, .BackupName = name }, struct { BackupDetails: Backup })).BackupDetails;
}
pub fn listBackups(c: *api.Client, a: Allocator, options: BackupOptions) !BackupPage {
    try validateBackupLimit(options.Limit);
    const page = try c.json(a, .ListBackups, options, BackupPage);
    if (page.LastEvaluatedBackupArn) |next| if (next.len == 0 or std.mem.eql(u8, next, options.ExclusiveStartBackupArn orelse "")) return error.InvalidNextToken;
    return page;
}
pub fn describeBackup(c: *api.Client, a: Allocator, arn: []const u8) !Backup {
    const reply = try c.json(a, .DescribeBackup, .{ .BackupArn = arn }, struct { BackupDescription: struct { BackupDetails: Backup } });
    return reply.BackupDescription.BackupDetails;
}
pub fn describeTable(c: *api.Client, a: Allocator, name: []const u8) !Table {
    const result = try c.json(a, .DescribeTable, .{ .TableName = name }, struct { Table: Table });
    return result.Table;
}
/// Removes the entire table and all items.
pub fn deleteTable(c: *api.Client, a: Allocator, name: []const u8) !Table {
    const result = try c.json(a, .DeleteTable, .{ .TableName = name }, struct { TableDescription: Table });
    return result.TableDescription;
}

pub const TableTarget = enum { active, deleted };
/// Waits until the table can be used or is gone. Waiting for `.active` returns `error.WaitFailed`
/// if the table is being deleted or archived, or cannot use its encryption key.
pub fn waitForTable(c: *api.Client, name: []const u8, target: TableTarget, options: wait.Options) !void {
    const Poll = struct { name: []const u8, target: TableTarget };
    return wait.until(c, options, Poll{ .name = name, .target = target }, struct {
        fn check(poll: Poll, client: *api.Client, a: Allocator) !wait.Status {
            const table = describeTable(client, a, poll.name) catch |err| {
                if (err != error.Aws or !std.mem.eql(u8, client.last_error, "ResourceNotFoundException")) return err;
                return tableStatus(poll.target, null);
            };
            return tableStatus(poll.target, table.TableStatus);
        }
    }.check);
}
/// A new table can be missing at first, and a deleted one can still be reported.
fn tableStatus(target: TableTarget, status: ?[]const u8) wait.Status {
    const text = status orelse return if (target == .deleted) .ready else .waiting;
    if (target == .deleted) return .waiting;
    if (std.mem.eql(u8, text, "ACTIVE")) return .ready;
    for ([_][]const u8{ "DELETING", "ARCHIVING", "ARCHIVED", "INACCESSIBLE_ENCRYPTION_CREDENTIALS" }) |failed|
        if (std.mem.eql(u8, text, failed)) return .failed;
    return .waiting;
}

pub fn listTables(c: *api.Client, a: Allocator, options: Options) !Tables {
    if (options.Limit == 0 or options.Limit > 100) return error.InvalidPageSize;
    const page = try c.json(a, .ListTables, options, Tables);
    if (page.LastEvaluatedTableName) |cursor| if (std.mem.eql(u8, cursor, options.ExclusiveStartTableName orelse "")) return error.InvalidNextToken;
    return page;
}

pub const BatchGet = struct {
    Responses: std.json.ArrayHashMap([]const std.json.Value) = .{},
    UnprocessedKeys: std.json.ArrayHashMap(std.json.Value) = .{},
    ConsumedCapacity: []const std.json.Value = &.{},

    pub fn needsRetry(self: *const BatchGet) bool {
        return self.UnprocessedKeys.map.count() != 0;
    }
};
/// Returned items are unordered. Retry only UnprocessedKeys as RequestItems after backoff.
pub fn batchGetItem(c: *api.Client, a: Allocator, request: anytype) !BatchGet {
    return c.json(a, .BatchGetItem, request, BatchGet);
}

/// Borrow a DynamoDB string attribute. Missing attributes return null.
pub fn stringAttribute(item: std.json.Value, name: []const u8) !?[]const u8 {
    if (item != .object) return error.InvalidItem;
    const attr = item.object.get(name) orelse return null;
    if (attr != .object or attr.object.count() != 1) return error.InvalidAttribute;
    const value = attr.object.get("S") orelse return error.ExpectedStringAttribute;
    if (value != .string) return error.InvalidAttribute;
    return value.string;
}
pub fn getItem(c: *api.Client, a: Allocator, request: anytype) !Get {
    return c.json(a, .GetItem, request, Get);
}
pub fn putItem(c: *api.Client, a: Allocator, request: anytype) !Write {
    return c.json(a, .PutItem, request, Write);
}
pub fn updateItem(c: *api.Client, a: Allocator, request: anytype) !Write {
    return c.json(a, .UpdateItem, request, Write);
}
pub fn deleteItem(c: *api.Client, a: Allocator, request: anytype) !Write {
    return c.json(a, .DeleteItem, request, Write);
}
pub fn query(c: *api.Client, a: Allocator, request: anytype) !Page {
    return c.json(a, .Query, request, Page);
}
pub fn scan(c: *api.Client, a: Allocator, request: anytype) !Page {
    return c.json(a, .Scan, request, Page);
}

/// Query and Scan requests can be any struct, so later pages send a JSON copy with the key added.
fn Keyed(comptime call: anytype, comptime Request: type) type {
    return struct {
        fn list(c: *api.Client, a: Allocator, request: Request, key: ?std.json.Value) !Page {
            const start = key orelse return call(c, a, request);
            var input = try json.decode(std.json.Value, a, try json.encode(a, request));
            try input.object.put(a, "ExclusiveStartKey", start);
            return call(c, a, input);
        }
    };
}
/// Iterates over the pages of query. `gpa` holds only the last key. Call `deinit` when done.
/// The request's slices are borrowed until the last `next`.
pub fn queryPages(c: *api.Client, gpa: Allocator, request: anytype) Pages(Keyed(query, @TypeOf(request)).list, null, "LastEvaluatedKey") {
    return .init(c, gpa, .{ request, null });
}
/// Iterates over the pages of scan, like queryPages.
pub fn scanPages(c: *api.Client, gpa: Allocator, request: anytype) Pages(Keyed(scan, @TypeOf(request)).list, null, "LastEvaluatedKey") {
    return .init(c, gpa, .{ request, null });
}

test "DynamoDB request validation never queries the network without an identity" {
    _ = mapper;
    _ = TypedTable;
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var client = try api.Client.init(std.testing.allocator, std.testing.io, "us-west-2");
    defer client.deinit();
    try std.testing.expectError(error.InvalidPageSize, listTables(&client, a, .{ .Limit = 101 }));
    inline for (.{ getItem, putItem, updateItem, deleteItem, query, scan }) |call|
        try std.testing.expectError(error.MissingCredentials, call(&client, a, .{ .TableName = "example" }));
}

test "DynamoDB on-demand table names start at three characters" {
    var input: CreateOptions = .{ .name = "abc", .partition_key = .{ .name = "pk" } };
    try validateCreate(input);
    for ([_][]const u8{ "ab", "a/b", "bad name" }) |name| {
        input.name = name;
        try std.testing.expectError(error.InvalidTableName, validateCreate(input));
    }
}
test "DynamoDB sort and partition keys must differ" {
    var input: CreateOptions = .{ .name = "demo", .partition_key = .{ .name = "pk" }, .sort_key = .{ .name = "sk", .kind = .N } };
    try validateCreate(input);
    input.sort_key = .{ .name = "pk" };
    try std.testing.expectError(error.DuplicateKey, validateCreate(input));
    input.sort_key = .{ .name = "" };
    try std.testing.expectError(error.InvalidKeyName, validateCreate(input));
}

test "DynamoDB waits tell table states apart" {
    for ([_]struct { TableTarget, ?[]const u8, wait.Status }{
        .{ .active, "ACTIVE", .ready },    .{ .active, "CREATING", .waiting },  .{ .active, "UPDATING", .waiting },
        .{ .active, null, .waiting },      .{ .active, "DELETING", .failed },   .{ .active, "ARCHIVED", .failed },
        .{ .deleted, "ACTIVE", .waiting }, .{ .deleted, "DELETING", .waiting }, .{ .deleted, null, .ready },
    }) |case| try std.testing.expectEqual(case[2], tableStatus(case[0], case[1]));
}

test "DynamoDB TTL attribute length accepts one to 255 characters" {
    var name: [256]u8 = undefined;
    @memset(&name, 'a');
    try validateTtl(.{ .Enabled = true, .AttributeName = name[0..255] });
    try validateTtl(.{ .Enabled = false, .AttributeName = "a" });
    try std.testing.expectError(error.InvalidTtlAttribute, validateTtl(.{ .Enabled = true, .AttributeName = &name }));
    try std.testing.expectError(error.InvalidTtlAttribute, validateTtl(.{ .Enabled = false, .AttributeName = "" }));
}

test "DynamoDB snapshot names reject separators" {
    try validateBackupName("a-b_1.2");
    try std.testing.expectError(error.InvalidBackupName, validateBackupName("a/b"));
    try std.testing.expectError(error.InvalidBackupName, validateBackupName("ab"));
}
test "DynamoDB snapshot pages allow up to 100" {
    try validateBackupLimit(100);
    try std.testing.expectError(error.InvalidBackupLimit, validateBackupLimit(101));
    try std.testing.expectError(error.InvalidBackupLimit, validateBackupLimit(0));
}

test "DynamoDB batch reads distinguish absent items from pending keys" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const partial = try json.decode(BatchGet, a, "{\"Responses\":{\"Orders\":[]},\"UnprocessedKeys\":{\"Other\":{\"Keys\":[{\"pk\":{\"S\":\"x\"}}]}}}");
    try std.testing.expect(partial.needsRetry());
    try std.testing.expect(partial.UnprocessedKeys.map.contains("Other"));
    const complete = try json.decode(BatchGet, a, "{\"Responses\":{\"Orders\":[]},\"UnprocessedKeys\":{}}");
    try std.testing.expect(!complete.needsRetry());
    try std.testing.expectEqual(0, complete.Responses.map.get("Orders").?.len);
}

test "DynamoDB page requests add only the start key" {
    const Fake = struct {
        fn call(_: *api.Client, a: Allocator, request: anytype) !Page {
            // The first page returns a key. Later pages echo their request.
            if (@TypeOf(request) != std.json.Value) return json.decode(Page, a, "{\"Count\":1,\"LastEvaluatedKey\":{\"pk\":{\"S\":\"x\"},\"n\":{\"N\":\"1.20\"}}}");
            return .{ .Items = try a.dupe(std.json.Value, &.{request}), .Count = 1 };
        }
    };
    var client = try api.Client.init(std.testing.allocator, std.testing.io, "us-east-1");
    defer client.deinit();
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const request = .{ .TableName = "Example", .Limit = 2, .IndexName = @as(?[]const u8, null) };
    var pages = Pages(Keyed(Fake.call, @TypeOf(request)).list, null, "LastEvaluatedKey").init(&client, std.testing.allocator, .{ request, null });
    defer pages.deinit();
    _ = (try pages.next(a)).?;
    _ = arena.reset(.free_all);
    const sent = try json.encode(a, (try pages.next(a)).?.Items[0]);
    try std.testing.expectEqualStrings("{\"TableName\":\"Example\",\"Limit\":2,\"ExclusiveStartKey\":{\"pk\":{\"S\":\"x\"},\"n\":{\"N\":\"1.20\"}}}", sent);
    try std.testing.expect(try pages.next(a) == null);
}

test "DynamoDB strings preserve missing and numeric distinctions" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const item = try std.json.parseFromSliceLeaky(std.json.Value, arena.allocator(), "{\"pk\":{\"S\":\"42\"},\"n\":{\"N\":\"42\"}}", .{});
    try std.testing.expectEqualStrings("42", (try stringAttribute(item, "pk")).?);
    try std.testing.expect((try stringAttribute(item, "absent")) == null);
    try std.testing.expectError(error.ExpectedStringAttribute, stringAttribute(item, "n"));
}

//! Run SQL, inspect and list statements and page through Redshift Data API results.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const S = []const u8;
const A = std.mem.Allocator;

pub const Parameter = struct { name: S, value: S };
pub const ExecuteOptions = struct {
    WorkgroupName: ?S = null,
    ClusterIdentifier: ?S = null,
    Database: S,
    Sql: S,
    DbUser: ?S = null,
    SecretArn: ?S = null,
    ClientToken: ?S = null,
    Parameters: ?[]const Parameter = null,
    fn validate(self: ExecuteOptions) !void {
        if ((self.ClusterIdentifier == null) == (self.WorkgroupName == null)) return error.InvalidRedshiftTarget;
        if (self.Sql.len == 0) return error.EmptyStatement;
    }
};
pub const Statement = struct { Id: S, Status: S, QueryString: ?S = null, Error: ?S = null, ResultRows: ?i64 = null, HasResultSet: ?bool = null };
pub const ListOptions = struct { MaxResults: ?u32 = null, NextToken: ?S = null, Status: ?S = null, StatementName: ?S = null };
pub const Page = struct { Statements: []const Statement, NextToken: ?S = null };
/// blobValue contains the base64 representation returned by the Data API.
pub const Field = struct { isNull: ?bool = null, booleanValue: ?bool = null, longValue: ?i64 = null, doubleValue: ?f64 = null, stringValue: ?S = null, blobValue: ?S = null };
pub const Column = struct { name: ?S = null, label: ?S = null, typeName: ?S = null };
pub const Result = struct { Records: []const []const Field, ColumnMetadata: []const Column = &.{}, TotalNumRows: ?i64 = null, NextToken: ?S = null };
test "Redshift Data requires exactly one cluster or workgroup" {
    var input = ExecuteOptions{ .Database = "dev", .Sql = "SELECT 1" };
    try std.testing.expectError(error.InvalidRedshiftTarget, input.validate());
    input.WorkgroupName = "wg";
    try input.validate();
    input.ClusterIdentifier = "cluster";
    try std.testing.expectError(error.InvalidRedshiftTarget, input.validate());
    input.WorkgroupName = null;
    try input.validate();
}

pub fn executeStatement(c: *Client, a: A, input: ExecuteOptions) !S {
    try input.validate();
    const r = try c.json(a, .ExecuteStatement, input, struct { Id: S });
    return r.Id;
}

pub fn describeStatement(c: *Client, a: A, id: S) !Statement {
    return c.json(a, .DescribeStatement, .{ .Id = id }, Statement);
}

pub fn listStatements(c: *Client, a: A, options: ListOptions) !Page {
    return c.json(a, .ListStatements, options, Page);
}

pub fn getStatementResult(c: *Client, a: A, id: S, token: ?S) !Result {
    return c.json(a, .GetStatementResult, .{ .Id = id, .NextToken = token }, Result);
}

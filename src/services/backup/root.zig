//! AWS Backup vault inventory.
const std = @import("std");
const api = @import("../../core/client.zig");
const sig = @import("../../core/sigv4.zig");
const json = @import("../../protocol/json.zig");
const S = []const u8;
const A = std.mem.Allocator;
const base = "/backup-vaults/";
pub const Vault = struct { BackupVaultName: S, BackupVaultArn: S, NumberOfRecoveryPoints: ?u64 = null, Locked: ?bool = null, EncryptionKeyArn: ?S = null };
pub const Vaults = struct { BackupVaultList: []const Vault = &.{}, NextToken: ?S = null };
pub const Points = struct { RecoveryPoints: []const struct { RecoveryPointArn: S, ResourceArn: S, Status: S } = &.{}, NextToken: ?S = null };
pub const Options = struct { maxResults: u32 = 100, nextToken: ?S = null };
fn vaultPath(a: A, name: S, suffix: S) !S {
    if (name.len < 2 or name.len > 50) return error.InvalidVaultName;
    for (name) |ch| if (!std.ascii.isAlphanumeric(ch) and ch != '-' and ch != '_') return error.InvalidVaultName;
    return std.mem.concat(a, u8, &.{ base, name, suffix });
}
fn pageQuery(a: A, options: Options) !S {
    if (options.maxResults == 0 or options.maxResults > 1000) return error.InvalidPageSize;
    if (options.nextToken) |next| return std.fmt.allocPrint(a, "maxResults={d}&nextToken={s}", .{ options.maxResults, try sig.escape(a, next, false) });
    return std.fmt.allocPrint(a, "maxResults={d}", .{options.maxResults});
}
fn read(c: *api.Client, a: A, comptime op: api.Operation, comptime T: type, path: S, query: S) !T {
    const reply = try c.request(a, op, .{ .host = try op.host(a, c.region), .path = path, .query = query });
    return json.decode(T, a, reply.body);
}
fn list(c: *api.Client, a: A, comptime op: api.Operation, comptime T: type, path: S, options: Options) !T {
    const page = try read(c, a, op, T, path, try pageQuery(a, options));
    if (page.NextToken) |next| if (next.len == 0 or std.mem.eql(u8, next, options.nextToken orelse "")) return error.InvalidNextToken;
    return page;
}
pub fn listBackupVaults(c: *api.Client, a: A, options: Options) !Vaults {
    return list(c, a, .ListBackupVaults, Vaults, base, options);
}
pub fn describeBackupVault(c: *api.Client, a: A, name: S) !Vault {
    return read(c, a, .DescribeBackupVault, Vault, try vaultPath(a, name, ""), "");
}
pub fn listRecoveryPointsByBackupVault(c: *api.Client, a: A, name: S, options: Options) !Points {
    return list(c, a, .ListRecoveryPointsByBackupVault, Points, try vaultPath(a, name, "/recovery-points/"), options);
}
test "Backup vault paths reject nested names" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    for ([_]S{ "a", "a/b", "a.b" }) |name| try std.testing.expectError(error.InvalidVaultName, vaultPath(a, name, ""));
    try std.testing.expectEqualStrings("/backup-vaults/a_1-b/recovery-points/", try vaultPath(a, "a_1-b", "/recovery-points/"));
}
test "Backup page queries escape next tokens" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    try std.testing.expectError(error.InvalidPageSize, pageQuery(a, .{ .maxResults = 1001 }));
    try std.testing.expectEqualStrings("maxResults=1000&nextToken=a%2Fb", try pageQuery(a, .{ .maxResults = 1000, .nextToken = "a/b" }));
}

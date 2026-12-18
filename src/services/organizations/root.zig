//! AWS Organizations in the commercial partition. Response strings belong to the caller's arena.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const S = []const u8;
pub const Organization = struct {
    Id: S,
    Arn: S,
    FeatureSet: S,
    MasterAccountId: S,

    pub fn isManagementAccount(self: Organization, account: S) bool {
        return std.mem.eql(u8, self.MasterAccountId, account);
    }
};
/// Returns organization metadata without the management account email.
pub fn describeOrganization(c: *Client, a: std.mem.Allocator) !Organization {
    const response = try c.json(a, .DescribeOrganization, struct {}{}, struct { Organization: Organization });
    return response.Organization;
}

test "Organizations compares all digits including leading zeros" {
    const org = Organization{ .Id = "o-demo", .Arn = "arn:demo", .FeatureSet = "ALL", .MasterAccountId = "012345678901" };
    try std.testing.expect(org.isManagementAccount("012345678901"));
    try std.testing.expect(!org.isManagementAccount("012345678902"));
    try std.testing.expect(!org.isManagementAccount("12345678901"));
}

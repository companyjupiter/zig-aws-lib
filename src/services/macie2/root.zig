//! Regional Amazon Macie settings. Allocate response strings in an arena.
const std = @import("std");
const api = @import("../../core/client.zig");
const json = @import("../../protocol/json.zig");
const S = []const u8;
const A = std.mem.Allocator;
pub const Session = struct { status: S, findingPublishingFrequency: ?S = null };
pub const Discovery = struct {
    status: S,
    autoEnableOrganizationMembers: ?S = null,
    pub fn enabledFor(self: Discovery, session: Session) bool {
        return std.mem.eql(u8, session.status, "ENABLED") and std.mem.eql(u8, self.status, "ENABLED");
    }
};
fn read(c: *api.Client, a: A, comptime op: api.Operation, comptime T: type, path: S) !T {
    const reply = try c.request(a, op, .{ .host = try op.host(a, c.region), .path = path });
    return json.decode(T, a, reply.body);
}
pub fn getMacieSession(c: *api.Client, a: A) !Session {
    return read(c, a, .GetMacieSession, Session, "/macie");
}
pub fn getAutomatedDiscoveryConfiguration(c: *api.Client, a: A) !Discovery {
    return read(c, a, .GetAutomatedDiscoveryConfiguration, Discovery, "/automated-discovery/configuration");
}
test "Macie discovery requires both settings enabled" {
    const on = Discovery{ .status = "ENABLED" };
    const off = Discovery{ .status = "DISABLED", .autoEnableOrganizationMembers = "ALL" };
    try std.testing.expect(on.enabledFor(.{ .status = "ENABLED" }));
    try std.testing.expect(!on.enabledFor(.{ .status = "PAUSED" }));
    try std.testing.expect(!off.enabledFor(.{ .status = "ENABLED" }));
}

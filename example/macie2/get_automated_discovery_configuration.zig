const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const macie = aws.macie2;
    const session = try macie.getMacieSession(client, a);
    const discovery = try macie.getAutomatedDiscoveryConfiguration(client, a);
    std.debug.print("{s} Macie={s} automated discovery={s} both enabled={} member policy={s}\n", .{ client.region, session.status, discovery.status, discovery.enabledFor(session), discovery.autoEnableOrganizationMembers orelse "unknown" });
}

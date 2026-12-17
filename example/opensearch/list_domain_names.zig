const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const search = aws.opensearch;
    const domains = try search.listDomainNames(client, a);
    std.debug.print("{d} domains\n", .{domains.len});
    for (domains) |domain| {
        const detail = try search.describeDomain(client, a, domain.DomainName);
        std.debug.print("{s} {s} nodes={?} type={s}\n", .{ detail.DomainName, detail.EngineVersion orelse "unknown", detail.ClusterConfig.InstanceCount, detail.ClusterConfig.InstanceType orelse "unknown" });
    }
}

const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const engine = "postgres";
    var counts: std.StringHashMapUnmanaged(usize) = .empty;
    defer counts.deinit(a);
    var marker: ?[]const u8 = null;
    while (true) {
        const groups = try aws.rds.describeDBParameterGroups(client, a, .{ .marker = marker });
        for (groups.items) |group| {
            const entry = try counts.getOrPut(a, group.family);
            if (!entry.found_existing) entry.value_ptr.* = 0;
            entry.value_ptr.* += 1;
        }
        marker = groups.marker orelse break;
    }
    marker = null;
    while (true) {
        const page = try aws.rds.describeDBEngineVersions(client, a, .{ .engine = engine, .marker = marker });
        for (page.items) |release| {
            if (!std.mem.eql(u8, release.engine, engine)) return error.UnexpectedEngine;
            std.debug.print("{s} {s} ({s}) family={s} matching groups={d}\n", .{ release.engine, release.version, release.status orelse "unknown", release.family, counts.get(release.family) orelse 0 });
        }
        marker = page.marker orelse break;
    }
}

const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var token: ?[]const u8 = null;
    while (true) {
        const groups = try aws.athena.listWorkGroups(client, a, .{ .NextToken = token });
        for (groups.WorkGroups) |group| {
            const name = group.Name;
            var cursor: ?[]const u8 = null;
            while (true) {
                const page = try aws.athena.listNamedQueries(client, a, name, cursor);
                if (page.NamedQueryIds.len > 0) {
                    const result = try aws.athena.batchGetNamedQuery(client, a, page.NamedQueryIds);
                    for (result.NamedQueries) |query| std.debug.print("{s} {s} {s}\n", .{ name, query.Database, query.Name });
                    for (result.UnprocessedNamedQueryIds) |entry| std.debug.print("Unprocessed {s} ({s})\n", .{ entry.NamedQueryId, entry.ErrorCode orelse "unknown" });
                }
                cursor = page.NextToken orelse break;
            }
        }
        token = groups.NextToken orelse break;
    }
}

const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var token: ?[]const u8 = null;
    while (true) {
        const page = try aws.athena.listNamedQueries(client, a, "primary", token);
        if (page.NamedQueryIds.len != 0) {
            const query = try aws.athena.getNamedQuery(client, a, page.NamedQueryIds[0]);
            std.debug.print("{s} {s}\n", .{ query.Database, query.Name });
            return;
        }
        token = page.NextToken orelse break;
    }
    std.debug.print("No saved queries in primary\n", .{});
}

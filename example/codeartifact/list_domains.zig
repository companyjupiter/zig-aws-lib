const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const ca = aws.codeartifact;
    var token: ?[]const u8 = null;
    while (true) {
        const page = try ca.listDomains(client, a, .{ .nextToken = token });
        for (page.domains) |domain| {
            std.debug.print("{s}: {s}\n", .{ domain.name, domain.status });
        }
        token = page.nextToken orelse break;
    }
}

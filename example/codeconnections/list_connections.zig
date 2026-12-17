const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var token: ?[]const u8 = null;
    while (true) {
        const page = try aws.codeconnections.listConnections(client, a, .{ .ProviderTypeFilter = "GitHub", .MaxResults = 10, .NextToken = token });
        for (page.Connections) |item| std.debug.print("{s} {s} {s}\n", .{ item.ConnectionName, item.ConnectionStatus, item.ConnectionArn });
        token = page.NextToken orelse break;
    }
}

const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.directconnect.describeConnections(client, a, .{});
    for (result.connections) |conn| std.debug.print("Connection {s}\n", .{conn.connectionId});
}

const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.transfer.listServers(client, a, .{});
    std.debug.print("Servers: {d}\n", .{result.Servers.len});
}

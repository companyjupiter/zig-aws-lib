const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const api = try aws.apigatewayv2.getApi(client, a, "abc123demo");
    std.debug.print("{s} {s}\n", .{ api.name, api.protocolType });
}

const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.ssm.getParameter(client, a, "/app/region", false);
    if (result.len == 0) return error.EmptyResponse;
    std.debug.print("Received bytes: {d}\n", .{result.len});
}

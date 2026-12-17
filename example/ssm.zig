const std = @import("std");
const aws = @import("aws");
const Allocator = std.mem.Allocator;

pub fn getParameter(client: *aws.Client, a: Allocator) !void {
    _ = try aws.ssm.getParameter(client, a, "/app/region", false);
}

pub fn getParametersByPath(client: *aws.Client, a: Allocator) !void {
    _ = try aws.ssm.getParametersByPath(client, a, "/app/", true);
}

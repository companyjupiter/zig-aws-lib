const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const name = "/zig-demo/feature-flag";
    const value = "on";
    const version = try aws.ssm.putParameter(client, a, .{ .Name = name, .Type = .String, .Value = value });
    const stored = try aws.ssm.getParameter(client, a, name, false);
    if (!std.mem.eql(u8, value, stored)) return error.ParameterMismatch;
    std.debug.print("Verified parameter version {d}\n", .{version});
}

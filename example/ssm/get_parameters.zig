const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const names = [_][]const u8{ "/zig-demo/feature-flag", "/zig-demo/endpoint" };
    const batch = try aws.ssm.getParameters(client, a, &names, false);
    for (batch.Parameters) |parameter| std.debug.print("Available: {s} ({s})\n", .{ parameter.Name, parameter.Type });
    for (batch.InvalidParameters) |name| std.debug.print("Missing or invalid: {s}\n", .{name});
    if (batch.InvalidParameters.len != 0 or batch.Parameters.len != names.len) return error.IncompleteConfiguration;
}

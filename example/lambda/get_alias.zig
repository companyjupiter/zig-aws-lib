const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const alias = try aws.lambda.getAlias(client, a, "zig-demo", "live");
    std.debug.print("{s} -> {s}\n", .{ alias.Name, alias.FunctionVersion });
}

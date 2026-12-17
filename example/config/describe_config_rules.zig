const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.config.describeConfigRules(client, a, .{ .ConfigRuleNames = &.{"zig-demo"} });
    std.debug.print("ConfigRules: {d}\n", .{result.ConfigRules.len});
}

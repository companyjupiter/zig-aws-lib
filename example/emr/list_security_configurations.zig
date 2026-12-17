const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.emr.listSecurityConfigurations(client, a, null);
    std.debug.print("SecurityConfigurations: {d}\n", .{result.SecurityConfigurations.len});
}

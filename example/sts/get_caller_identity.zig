const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const identity = try aws.sts.getCallerIdentity(client, a);
    std.debug.print("Account {s}\n", .{identity.account});
}

const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const identity = try aws.sts.getCallerIdentity(client, a);
    try aws.budgets.deleteBudget(client, a, identity.account, "zig-demo");
    std.debug.print("Deleted zig-demo in {s}\n", .{identity.account});
}

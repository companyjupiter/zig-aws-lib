const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const identity = try aws.sts.getCallerIdentity(client, a);
    try aws.budgets.createBudget(client, a, identity.account, .{ .BudgetName = "zig-demo", .BudgetLimit = .{ .Amount = "25", .Unit = "USD" } });
    std.debug.print("Created zig-demo in {s}\n", .{identity.account});
}

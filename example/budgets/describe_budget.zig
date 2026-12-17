const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const identity = try aws.sts.getCallerIdentity(client, a);
    const budget = try aws.budgets.describeBudget(client, a, identity.account, "zig-demo");
    std.debug.print("{s} ({s})\n", .{ budget.BudgetName, budget.TimeUnit });
    if (budget.BudgetLimit) |limit| std.debug.print("Limit {s} {s}\n", .{ limit.Amount, limit.Unit });
    if (budget.CalculatedSpend) |spend| std.debug.print("Spent {s} {s}\n", .{ spend.ActualSpend.Amount, spend.ActualSpend.Unit });
}

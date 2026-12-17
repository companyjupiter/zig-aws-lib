//! Create monthly cost budgets, inspect limits and actual spend, list and delete budgets.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const S = []const u8;
const A = std.mem.Allocator;

/// Preserve AWS decimal amounts as text.
pub const Spend = struct { Amount: S, Unit: S };
pub const MonthlyCost = struct { BudgetName: S, BudgetLimit: Spend };
pub const Budget = struct { BudgetName: S, BudgetType: S, TimeUnit: S, BudgetLimit: ?Spend = null, CalculatedSpend: ?struct { ActualSpend: Spend, ForecastedSpend: ?Spend = null } = null };
pub const Page = struct { Budgets: []const Budget = &.{}, NextToken: ?S = null };
pub const Options = struct {
    MaxResults: ?u32 = null,
    NextToken: ?S = null,
    fn validate(self: Options) !void {
        if (self.MaxResults) |size| if (size < 1 or size > 1000) return error.InvalidPageSize;
    }
};
test "Budgets page size permits 1 through 1000" {
    try (Options{}).validate();
    for ([_]u32{ 1, 1000 }) |n| try (Options{ .MaxResults = n }).validate();
    for ([_]u32{ 0, 1001 }) |n| try std.testing.expectError(error.InvalidPageSize, (Options{ .MaxResults = n }).validate());
}

pub fn createBudget(c: *Client, a: A, account: S, input: MonthlyCost) !void {
    return c.json(a, .CreateBudget, .{ .AccountId = account, .Budget = .{ .BudgetName = input.BudgetName, .BudgetLimit = input.BudgetLimit, .TimeUnit = "MONTHLY", .BudgetType = "COST" } }, void);
}

pub fn describeBudget(c: *Client, a: A, account: S, name: S) !Budget {
    const r = try c.json(a, .DescribeBudget, .{ .AccountId = account, .BudgetName = name }, struct { Budget: Budget });
    return r.Budget;
}

pub fn describeBudgets(c: *Client, a: A, account: S, options: Options) !Page {
    try options.validate();
    return c.json(a, .DescribeBudgets, .{ .AccountId = account, .MaxResults = options.MaxResults, .NextToken = options.NextToken }, Page);
}

pub fn deleteBudget(c: *Client, a: A, account: S, name: S) !void {
    return c.json(a, .DeleteBudget, .{ .AccountId = account, .BudgetName = name }, void);
}

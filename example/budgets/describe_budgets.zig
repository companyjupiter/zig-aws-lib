const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const identity = try aws.sts.getCallerIdentity(client, a);
    var token: ?[]const u8 = null;
    while (true) {
        const page = try aws.budgets.describeBudgets(client, a, identity.account, .{ .MaxResults = 20, .NextToken = token });
        for (page.Budgets) |b| std.debug.print("{s} {s} {s}\n", .{ b.BudgetName, b.TimeUnit, b.BudgetType });
        token = page.NextToken orelse break;
    }
}

const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var options = aws.savingsplans.Options{};
    var count: usize = 0;
    while (true) {
        const page = try aws.savingsplans.describeSavingsPlans(client, a, options);
        for (page.savingsPlans) |plan| std.debug.print("{s} {s} ends {s}\n", .{ plan.savingsPlanId, plan.state, plan.end orelse "unknown" });
        count += page.savingsPlans.len;
        options.nextToken = page.nextToken orelse break;
    }
    std.debug.print("{d} plans across all states\n", .{count});
}

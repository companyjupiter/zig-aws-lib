const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const plans = aws.savingsplans;
    var counts: std.StringHashMapUnmanaged(usize) = .empty;
    defer counts.deinit(a);
    var options = plans.Options{};
    var unmatched: usize = 0;
    while (true) {
        const page = try plans.describeSavingsPlans(client, a, options);
        for (page.savingsPlans) |plan| {
            if (!std.mem.eql(u8, plan.state, "active")) continue;
            unmatched += 1;
            const id = plan.offeringId orelse continue;
            const entry = try counts.getOrPut(a, id);
            if (!entry.found_existing) entry.value_ptr.* = 0;
            entry.value_ptr.* += 1;
        }
        options.nextToken = page.nextToken orelse break;
    }
    options = .{};
    while (true) {
        const page = try plans.describeSavingsPlansOfferings(client, a, options);
        for (page.searchResults) |offer| {
            const n = if (counts.fetchRemove(offer.offeringId)) |entry| entry.value else 0;
            unmatched -= n;
            std.debug.print("{s} {s} {s} {d} days active={d}\n", .{ offer.offeringId, offer.planType, offer.paymentOption, offer.durationSeconds / 86400, n });
        }
        options.nextToken = page.nextToken orelse break;
    }
    std.debug.print("Active plans without a catalog match: {d}\n", .{unmatched});
}

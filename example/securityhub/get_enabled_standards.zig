const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const security = aws.securityhub;
    var names: std.StringHashMapUnmanaged([]const u8) = .empty;
    defer names.deinit(a);
    var opts = security.Options{};
    while (true) {
        const page = try security.describeStandards(client, a, opts);
        for (page.Standards) |item| try names.put(a, item.StandardsArn, item.Name);
        opts.NextToken = page.NextToken orelse break;
    }
    opts = .{};
    var total: usize = 0;
    var ready: usize = 0;
    while (true) {
        const page = try security.getEnabledStandards(client, a, opts);
        for (page.StandardsSubscriptions) |sub| {
            total += 1;
            if (std.mem.eql(u8, sub.StandardsStatus, "READY")) ready += 1;
            std.debug.print("{s}: {s}\n", .{ names.get(sub.StandardsArn) orelse sub.StandardsArn, sub.StandardsStatus });
        }
        opts.NextToken = page.NextToken orelse break;
    }
    std.debug.print("{d} of {d} subscriptions ready in {s}\n", .{ ready, total, client.region });
}

const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var cursor: ?aws.route53.Cursor = null;
    while (true) {
        const page = try aws.route53.listResourceRecordSets(client, a, "ZEXAMPLE123", .{ .cursor = cursor });
        for (page.items) |record| std.debug.print("{s} {s} (alias {})\n", .{ record.name, record.record_type, record.alias_dns_name != null });
        cursor = page.next orelse break;
    }
}

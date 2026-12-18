const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var options = aws.ec2.Options{};
    while (true) {
        const page = try aws.ec2.describeInternetGateways(client, a, options);
        for (page.gateways) |gateway| {
            if (gateway.attachments.len == 0) std.debug.print("{s} detached\n", .{gateway.id});
            for (gateway.attachments) |link| std.debug.print("{s} {s} {s}\n", .{ gateway.id, link.vpc_id, link.state });
        }
        options.next_token = page.next_token orelse break;
    }
}

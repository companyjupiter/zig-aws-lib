const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var attached: std.StringHashMapUnmanaged([]const u8) = .empty;
    defer attached.deinit(a);
    var options = aws.ec2.Options{};
    while (true) {
        const page = try aws.ec2.describeInternetGateways(client, a, options);
        for (page.gateways) |gateway| {
            for (gateway.attachments) |link| {
                if (std.mem.eql(u8, link.state, "available") or std.mem.eql(u8, link.state, "attached")) try attached.put(a, gateway.id, link.vpc_id);
            }
        }
        options.next_token = page.next_token orelse break;
    }
    options = .{};
    while (true) {
        const page = try aws.ec2.describeRouteTables(client, a, options);
        for (page.tables) |table| {
            for (table.routes) |route| {
                const dest = route.ipv4 orelse route.ipv6 orelse continue;
                if (!std.mem.eql(u8, dest, "0.0.0.0/0") and !std.mem.eql(u8, dest, "::/0")) continue;
                const id = route.gateway_id orelse "other target";
                const matched = std.mem.eql(u8, attached.get(id) orelse "", table.vpc_id);
                std.debug.print("{s} {s} {s} {s} IGW attached to VPC={}\n", .{ table.id, dest, id, route.state, matched });
            }
        }
        options.next_token = page.next_token orelse break;
    }
}

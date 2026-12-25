const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const identity: aws.typed.Response(.sts_get_caller_identity) = try aws.typed.call(client, a, .sts_get_caller_identity, .{});
    std.debug.print("Account {s}\n", .{identity.account});
}

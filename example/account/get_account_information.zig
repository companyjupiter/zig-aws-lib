const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const info = try aws.account.getAccountInformation(client, a);
    const caller = try aws.sts.getCallerIdentity(client, a);
    if (!std.mem.eql(u8, caller.account, info.AccountId)) return error.AccountMismatch;
    std.debug.print("Caller account state: {s}\n", .{info.AccountState orelse "unknown"});
}

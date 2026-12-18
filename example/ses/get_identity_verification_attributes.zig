const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const ses = aws.ses;
    var token: ?[]const u8 = null;
    var total: usize = 0;
    var verified: usize = 0;
    var missing: usize = 0;
    while (true) {
        const page = try ses.listIdentities(client, a, .{ .next_token = token, .max_items = 100 });
        total += page.items.len;
        if (page.items.len != 0) {
            const states = try ses.getIdentityVerificationAttributes(client, a, page.items);
            for (page.items) |identity| {
                for (states) |state| {
                    if (!std.mem.eql(u8, state.identity, identity)) continue;
                    if (std.mem.eql(u8, state.status, "Success")) verified += 1;
                    break;
                } else missing += 1;
            }
        }
        token = page.next_token orelse break;
    }
    std.debug.print("Verified: {d}, other states: {d}, missing: {d}\n", .{ verified, total - verified - missing, missing });
}

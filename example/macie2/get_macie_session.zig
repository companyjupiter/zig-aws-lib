const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const session = try aws.macie2.getMacieSession(client, a);
    std.debug.print("{s} Macie={s} finding publication={s}\n", .{ client.region, session.status, session.findingPublishingFrequency orelse "unknown" });
}

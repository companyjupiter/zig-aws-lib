const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const enrollment = try aws.computeoptimizer.getEnrollmentStatus(client, a);
    std.debug.print("{s} enrollment={s}\n", .{ client.region, enrollment.status });
    if (enrollment.numberOfMemberAccountsOptedIn) |n| std.debug.print("Enrolled members: {d}\n", .{n});
}

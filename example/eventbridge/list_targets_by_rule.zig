const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var token: ?[]const u8 = null;
    while (true) {
        const page = try aws.eventbridge.listTargetsByRule(client, a, .{ .Rule = "zig-demo-jobs", .NextToken = token });
        for (page.Targets) |target| std.debug.print("{s} {s}\n", .{ target.Id, target.Arn });
        token = page.NextToken orelse break;
    }
}

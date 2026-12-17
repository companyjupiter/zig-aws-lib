const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var token: ?[]const u8 = null;
    while (true) {
        const page = try aws.batch.describeJobDefinitions(client, a, .{ .nextToken = token });
        for (page.jobDefinitions) |job| std.debug.print("{s}:{d} {s}\n", .{ job.jobDefinitionName, job.revision, job.status });
        token = page.nextToken orelse break;
    }
}

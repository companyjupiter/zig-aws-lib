const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const optimizer = aws.computeoptimizer;
    const enrollment = try optimizer.getEnrollmentStatus(client, a);
    if (!std.mem.eql(u8, enrollment.status, "Active")) {
        std.debug.print("Enrollment is {s}, skipping recommendations\n", .{enrollment.status});
        return;
    }
    var options = optimizer.Options{};
    var count: usize = 0;
    while (true) {
        const page = try optimizer.getRecommendationSummaries(client, a, options);
        for (page.recommendationSummaries) |row| {
            for (row.summaries) |finding| {
                std.debug.print("{s} {s} {s} {d}\n", .{ row.accountId orelse "current", row.recommendationResourceType, finding.name, finding.value });
                count += 1;
            }
        }
        options.nextToken = page.nextToken orelse break;
    }
    if (count == 0) std.debug.print("No recommendation counts available\n", .{});
}

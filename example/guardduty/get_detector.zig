const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var options = aws.guardduty.Options{};
    var total: usize = 0;
    while (true) {
        const page = try aws.guardduty.listDetectors(client, a, options);
        for (page.detectorIds) |id| {
            total += 1;
            const detector = try aws.guardduty.getDetector(client, a, id);
            std.debug.print("{s} {s} status={s} publishing frequency={s}\n", .{ client.region, id, detector.status, detector.findingPublishingFrequency orelse "unknown" });
        }
        options.nextToken = page.nextToken orelse break;
    }
    if (total == 0) std.debug.print("No detectors in {s}\n", .{client.region});
}

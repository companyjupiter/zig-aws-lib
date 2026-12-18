const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const lambda = aws.lambda;
    var marker: ?[]const u8 = null;
    while (true) {
        const page = try lambda.listEventSourceMappings(client, a, null, .{ .Marker = marker });
        for (page.EventSourceMappings) |item| {
            const detail = try lambda.getEventSourceMapping(client, a, item.UUID);
            std.debug.print("{s} -> {s} ({s})\n", .{ detail.EventSourceArn orelse item.UUID, detail.FunctionArn, detail.State });
            if (detail.BatchSize) |size| std.debug.print("  batch size: {d}\n", .{size});
            if (detail.MaximumBatchingWindowInSeconds) |seconds| std.debug.print("  window: {d}s\n", .{seconds});
        }
        marker = page.NextMarker orelse break;
    }
}

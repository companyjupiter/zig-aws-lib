const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var token: ?[]const u8 = null;
    while (true) {
        const page = try aws.kafka.listKafkaVersions(client, a, .{ .nextToken = token });
        for (page.kafkaVersions) |item| std.debug.print("{s}: {s}\n", .{ item.version, item.status });
        token = page.nextToken orelse break;
    }
}

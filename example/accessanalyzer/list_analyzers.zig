const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var token: ?[]const u8 = null;
    var count: usize = 0;
    while (true) {
        const page = try aws.accessanalyzer.listAnalyzers(client, a, token);
        for (page.analyzers) |item| {
            count += 1;
            std.debug.print("{s} {s}\n", .{ item.name, item.type });
        }
        token = page.nextToken orelse break;
    }
    if (count == 0) std.debug.print("No analyzers in {s}\n", .{client.region});
}

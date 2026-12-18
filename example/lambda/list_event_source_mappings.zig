const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const lambda = aws.lambda;
    var token: ?[]const u8 = null;
    while (true) {
        const functions = try lambda.listFunctions(client, a, .{ .Marker = token });
        for (functions.Functions) |function| {
            var marker: ?[]const u8 = null;
            var count: usize = 0;
            while (true) {
                const page = try lambda.listEventSourceMappings(client, a, function.FunctionName, .{ .Marker = marker });
                count += page.EventSourceMappings.len;
                marker = page.NextMarker orelse break;
            }
            std.debug.print("{s}: {d} mappings\n", .{ function.FunctionName, count });
        }
        token = functions.NextMarker orelse break;
    }
}

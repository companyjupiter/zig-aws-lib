const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var marker: ?[]const u8 = null;
    while (true) {
        const page = try aws.lambda.listFunctions(client, a, .{ .Marker = marker });
        for (page.Functions) |function| {
            const tags = try aws.lambda.listTags(client, a, function.FunctionArn);
            std.debug.print("{s} team={s}\n", .{ function.FunctionName, tags.map.get("team") orelse "(unset)" });
        }
        marker = page.NextMarker orelse break;
    }
}

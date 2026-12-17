const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var token: ?[]const u8 = null;
    while (true) {
        const page = try aws.xray.getGroups(client, a, token);
        for (page.Groups) |entry| {
            const group = try aws.xray.getGroup(client, a, entry.GroupName);
            std.debug.print("{s} ", .{group.GroupName});
            if (group.InsightsConfiguration) |settings| {
                std.debug.print("insights={?} notifications={?}\n", .{ settings.InsightsEnabled, settings.NotificationsEnabled });
            } else std.debug.print("insight settings unavailable\n", .{});
        }
        token = page.NextToken orelse break;
    }
}

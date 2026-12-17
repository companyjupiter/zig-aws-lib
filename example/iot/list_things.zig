const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var token: ?[]const u8 = null;
    while (true) {
        const devices = try aws.iot.listThings(client, a, token);
        for (devices.things) |device| {
            const name = device.thingName;
            std.debug.print("Version {d} ", .{device.version});
            var cursor: ?[]const u8 = null;
            var count: usize = 0;
            while (true) {
                const page = try aws.iot.listThingPrincipals(client, a, name, cursor);
                count += page.principals.len;
                cursor = page.nextToken orelse break;
            }
            std.debug.print("{s}: {d} principals\n", .{ name, count });
        }
        token = devices.nextToken orelse break;
    }
}

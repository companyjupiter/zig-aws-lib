const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const cm = aws.cloudmap;
    var token: ?[]const u8 = null;
    while (true) {
        const namespaces = try cm.listNamespaces(client, a, .{ .NextToken = token });
        for (namespaces.Namespaces) |ns| {
            var next: ?[]const u8 = null;
            while (true) {
                const services = try cm.listServices(client, a, ns.Id, .{ .NextToken = next });
                for (services.Services) |service| {
                    const id = service.Id;
                    std.debug.print("{s}/{s} ", .{ ns.Name, service.Name });
                    var cursor: ?[]const u8 = null;
                    var count: usize = 0;
                    while (true) {
                        const page = try aws.cloudmap.listInstances(client, a, id, .{ .NextToken = cursor });
                        count += page.Instances.len;
                        cursor = page.NextToken orelse break;
                    }
                    std.debug.print("{s}: {d} registered instances\n", .{ id, count });
                }
                next = services.NextToken orelse break;
            }
        }
        token = namespaces.NextToken orelse break;
    }
}

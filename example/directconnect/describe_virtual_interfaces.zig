const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.directconnect.describeVirtualInterfaces(client, a, .{});
    for (result.virtualInterfaces) |item| std.debug.print("Interface {s}\n", .{item.virtualInterfaceId});
}

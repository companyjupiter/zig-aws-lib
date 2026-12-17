const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.servicequotas.listServices(client, a, .{ .MaxResults = 10 });
    std.debug.print("Services: {d}\n", .{result.Services.len});
}

const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.servicecatalog.describePortfolio(client, a, "port-example");
    std.debug.print("Id: {s}\n", .{result.Id});
}

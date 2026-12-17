const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.servicecatalog.listPortfolios(client, a, .{});
    std.debug.print("PortfolioDetails: {d}\n", .{result.PortfolioDetails.len});
}

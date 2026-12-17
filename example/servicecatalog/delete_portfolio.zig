const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    try aws.servicecatalog.deletePortfolio(client, a, "port-example");
}

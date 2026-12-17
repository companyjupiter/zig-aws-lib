const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    _ = try aws.servicecatalog.createPortfolio(client, a, .{ .DisplayName = "zig-demo", .ProviderName = "Demo", .IdempotencyToken = "zig-demo-1" });
}

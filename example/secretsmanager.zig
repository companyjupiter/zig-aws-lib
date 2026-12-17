const std = @import("std");
const aws = @import("aws");
const Allocator = std.mem.Allocator;

pub fn getSecretValue(client: *aws.Client, a: Allocator) !void {
    _ = try aws.secretsmanager.getSecretValue(client, a, "app/database");
}

const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    _ = try aws.secretsmanager.getSecretValue(client, a, "app/database");
}

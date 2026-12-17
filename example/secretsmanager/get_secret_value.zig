const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.secretsmanager.getSecretValue(client, a, "app/database");
    switch (result) {
        .string => |value| if (value.len == 0) return error.EmptySecret,
        .binary => |value| if (value.len == 0) return error.EmptySecret,
    }
    std.debug.print("Secret loaded\n", .{});
}

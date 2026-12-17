const std = @import("std");
const aws = @import("aws");

pub const local = true;

pub fn run(client: *aws.Client, _: std.mem.Allocator) !void {
    const now = std.Io.Timestamp.now(client.http.io, .real).toSeconds();
    const date = try aws.sigv4.timestamp(now);
    const login: aws.iam.Login = .{ .region = client.region, .user = "demo", .date = &date, .credentials = try client.resolve(now) };
    var buf: [4096]u8 = undefined;
    const result = try aws.iam.rds(&buf, "demo.abc.us-east-1.rds.amazonaws.com", 5432, login);
    if (result.len == 0) return error.EmptyResponse;
    std.debug.print("Received bytes: {d}\n", .{result.len});
}

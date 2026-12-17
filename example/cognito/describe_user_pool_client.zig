const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const pool = "us-east-1_example";
    const id = "exampleclientid";
    const info = try aws.cognito.describeUserPoolClient(client, a, pool, id);
    std.debug.print("{s} token revocation={?}\n", .{ info.ClientName, info.EnableTokenRevocation });
}

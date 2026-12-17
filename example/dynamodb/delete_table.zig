const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    // Verify ownership first. This deletes every item in the table.
    const table = try aws.dynamodb.deleteTable(client, a, "zig-order-demo");
    std.debug.print("Requested deletion of {s}\n", .{table.TableName});
}

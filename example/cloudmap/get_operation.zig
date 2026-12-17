const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.cloudmap.getOperation(client, a, "example-operation");
    std.debug.print("Id: {s}\n", .{result.Id});
}

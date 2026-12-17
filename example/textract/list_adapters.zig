const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.textract.listAdapters(client, a, .{});
    std.debug.print("Adapters: {d}\n", .{result.Adapters.len});
}

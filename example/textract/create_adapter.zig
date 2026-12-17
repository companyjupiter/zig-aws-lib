const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.textract.createAdapter(client, a, .{ .AdapterName = "zig-demo" });
    std.debug.print("createAdapter result: {s}\n", .{result});
}

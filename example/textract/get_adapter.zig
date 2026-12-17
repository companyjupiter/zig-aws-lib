const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.textract.getAdapter(client, a, "0123456789abcdef0123456789abcdef");
    std.debug.print("AdapterName: {s}\n", .{result.AdapterName});
}

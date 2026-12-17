const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const page = try aws.lambda.listFunctions(client, a, .{ .MaxItems = 10 });
    for (page.Functions) |item| std.debug.print("{s}\n", .{item.FunctionName});
}

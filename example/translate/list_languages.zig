const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.translate.listLanguages(client, a, .{});
    std.debug.print("Languages: {d}\n", .{result.Languages.len});
}

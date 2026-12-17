const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.comprehend.detectDominantLanguage(client, a, "I love visiting Seattle in the summer.");
    std.debug.print("Languages: {d}\n", .{result.Languages.len});
}

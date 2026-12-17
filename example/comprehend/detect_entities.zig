const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    _ = try aws.comprehend.detectEntities(client, a, .{ .Text = "I love visiting Seattle in the summer.", .LanguageCode = "en" });
}

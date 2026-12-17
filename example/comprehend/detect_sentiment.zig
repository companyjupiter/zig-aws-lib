const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    _ = try aws.comprehend.detectSentiment(client, a, .{ .Text = "I love visiting Seattle in the summer.", .LanguageCode = "en" });
}

const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.comprehend.detectKeyPhrases(client, a, .{ .Text = "I love visiting Seattle in the summer.", .LanguageCode = "en" });
    std.debug.print("KeyPhrases: {d}\n", .{result.KeyPhrases.len});
}

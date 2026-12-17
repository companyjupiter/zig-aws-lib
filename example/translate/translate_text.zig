const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.translate.translateText(client, a, .{ .Text = "Hello", .SourceLanguageCode = "en", .TargetLanguageCode = "ko" });
    std.debug.print("Translation: {s}\n", .{result.TranslatedText});
}

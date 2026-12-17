const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    _ = try aws.transcribe.createVocabulary(client, a, .{ .VocabularyName = "zig-demo", .LanguageCode = "en-US", .Phrases = &.{"Zig"} });
}

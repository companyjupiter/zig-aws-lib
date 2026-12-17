const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.transcribe.getVocabulary(client, a, "zig-demo");
    std.debug.print("VocabularyName: {s}\n", .{result.VocabularyName});
}

const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.transcribe.listVocabularies(client, a, .{});
    std.debug.print("Vocabularies: {d}\n", .{result.Vocabularies.len});
}

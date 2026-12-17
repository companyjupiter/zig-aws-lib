//! Create, get, list and delete custom vocabularies.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const S = []const u8;
const A = std.mem.Allocator;

pub const CreateOptions = struct {
    VocabularyName: S,
    LanguageCode: S,
    Phrases: ?[]const S = null,
    VocabularyFileUri: ?S = null,
    fn validate(self: CreateOptions) !void {
        if ((self.Phrases == null) == (self.VocabularyFileUri == null)) return error.InvalidVocabularySource;
        if (self.Phrases) |phrases| if (phrases.len == 0) return error.InvalidVocabularySource;
    }
};
pub const Vocabulary = struct { VocabularyName: S, LanguageCode: S, VocabularyState: S, LastModifiedTime: ?f64 = null, FailureReason: ?S = null, DownloadUri: ?S = null };
pub const ListOptions = struct { MaxResults: ?u32 = null, NextToken: ?S = null, NameContains: ?S = null, StateEquals: ?S = null };
pub const Page = struct { Vocabularies: []const Vocabulary = &.{}, NextToken: ?S = null };
test "Transcribe vocabulary requires exactly one source" {
    var input = CreateOptions{ .VocabularyName = "demo", .LanguageCode = "en-US" };
    try std.testing.expectError(error.InvalidVocabularySource, input.validate());
    input.Phrases = &.{"Zig"};
    try input.validate();
    input.VocabularyFileUri = "s3://example/vocabulary.txt";
    try std.testing.expectError(error.InvalidVocabularySource, input.validate());
    input.Phrases = null;
    try input.validate();
}

pub fn createVocabulary(c: *Client, a: A, input: CreateOptions) !Vocabulary {
    try input.validate();
    return c.json(a, .CreateVocabulary, input, Vocabulary);
}

pub fn getVocabulary(c: *Client, a: A, name: S) !Vocabulary {
    return c.json(a, .GetVocabulary, .{ .VocabularyName = name }, Vocabulary);
}

pub fn listVocabularies(c: *Client, a: A, options: ListOptions) !Page {
    return c.json(a, .ListVocabularies, options, Page);
}

pub fn deleteVocabulary(c: *Client, a: A, name: S) !void {
    return c.json(a, .DeleteVocabulary, .{ .VocabularyName = name }, void);
}

//! Translate text and list supported languages and custom terminologies.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const S = []const u8;
const A = std.mem.Allocator;

pub const TextInput = struct {
    Text: S,
    SourceLanguageCode: S,
    TargetLanguageCode: S,
    TerminologyNames: ?[]const S = null,
    fn validate(self: TextInput) !void {
        if (self.Text.len == 0 or self.Text.len > 10000) return error.InvalidTextLength;
    }
};
pub const Translation = struct { TranslatedText: S, SourceLanguageCode: S, TargetLanguageCode: S };
pub const ListOptions = struct { MaxResults: ?u32 = null, NextToken: ?S = null };
pub const LanguageOptions = struct { MaxResults: ?u32 = null, NextToken: ?S = null, DisplayLanguageCode: ?S = null };
pub const Language = struct { LanguageCode: S, LanguageName: S };
pub const Languages = struct { Languages: []const Language = &.{}, DisplayLanguageCode: ?S = null, NextToken: ?S = null };
pub const Terminology = struct { Name: S, Arn: ?S = null, SourceLanguageCode: ?S = null, TargetLanguageCodes: ?[]const S = null, TermCount: ?u32 = null };
pub const Terminologies = struct { TerminologyPropertiesList: []const Terminology = &.{}, NextToken: ?S = null };
test "Translate UTF-8 input is limited to 10000 bytes" {
    var bytes: [10001]u8 = @splat('a');
    @memcpy(bytes[0..3], "한");
    var input = TextInput{ .SourceLanguageCode = "ko", .TargetLanguageCode = "en", .Text = bytes[0..10000] };
    try input.validate();
    input.Text = &bytes;
    try std.testing.expectError(error.InvalidTextLength, input.validate());
    input.Text = "";
    try std.testing.expectError(error.InvalidTextLength, input.validate());
}

pub fn translateText(c: *Client, a: A, input: TextInput) !Translation {
    try input.validate();
    return c.json(a, .TranslateText, input, Translation);
}

pub fn listLanguages(c: *Client, a: A, options: LanguageOptions) !Languages {
    return c.json(a, .ListLanguages, options, Languages);
}

pub fn listTerminologies(c: *Client, a: A, options: ListOptions) !Terminologies {
    return c.json(a, .ListTerminologies, options, Terminologies);
}

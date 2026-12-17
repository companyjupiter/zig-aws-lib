//! Detect dominant languages, sentiment, key phrases and entities in text.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const S = []const u8;
const A = std.mem.Allocator;

pub const Input = struct { Text: S, LanguageCode: S };
pub const Language = struct { LanguageCode: S, Score: f64 };
pub const Languages = struct { Languages: []const Language };
pub const Scores = struct { Positive: f64, Negative: f64, Neutral: f64, Mixed: f64 };
pub const Sentiment = struct { Sentiment: S, SentimentScore: Scores };
pub const Span = struct { Text: S, Score: f64, BeginOffset: u32, EndOffset: u32, Type: ?S = null };
pub const Phrases = struct { KeyPhrases: []const Span };
pub const Entities = struct { Entities: []const Span };
fn checkText(text: S) !void {
    if (text.len == 0) return error.EmptyText;
    if (!std.unicode.utf8ValidateSlice(text)) return error.InvalidUtf8;
}
test "Comprehend rejects empty and invalid UTF-8 text" {
    try checkText("Z");
    try checkText("서울");
    try std.testing.expectError(error.EmptyText, checkText(""));
    try std.testing.expectError(error.InvalidUtf8, checkText("\xff"));
}

pub fn detectDominantLanguage(c: *Client, a: A, text: S) !Languages {
    try checkText(text);
    return c.json(a, .DetectDominantLanguage, .{ .Text = text }, Languages);
}

pub fn detectSentiment(c: *Client, a: A, input: Input) !Sentiment {
    try checkText(input.Text);
    return c.json(a, .DetectSentiment, input, Sentiment);
}

pub fn detectKeyPhrases(c: *Client, a: A, input: Input) !Phrases {
    try checkText(input.Text);
    return c.json(a, .DetectKeyPhrases, input, Phrases);
}

pub fn detectEntities(c: *Client, a: A, input: Input) !Entities {
    try checkText(input.Text);
    return c.json(a, .DetectEntities, input, Entities);
}

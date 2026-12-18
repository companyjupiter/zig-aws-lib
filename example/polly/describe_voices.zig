const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const language = "ko-KR";
    var token: ?[]const u8 = null;
    var found = false;
    while (true) {
        const page = try aws.polly.describeVoices(client, a, language, token);
        for (page.Voices) |voice| {
            if (!std.mem.eql(u8, voice.LanguageCode, language)) continue;
            found = true;
            for (voice.SupportedEngines) |engine| std.debug.print("{s} {s} {s}\n", .{ voice.LanguageCode, voice.Id, engine });
        }
        token = page.NextToken orelse break;
    }
    if (!found) return error.NoVoices;
    token = null;
    var count: usize = 0;
    while (true) {
        const page = try aws.polly.listLexicons(client, a, token);
        for (page.Lexicons) |lexicon| {
            if (!std.mem.eql(u8, language, lexicon.Attributes.LanguageCode)) continue;
            std.debug.print("Matching lexicon: {s}\n", .{lexicon.Name});
            count += 1;
        }
        token = page.NextToken orelse break;
    }
    std.debug.print("{d} matching lexicons\n", .{count});
}

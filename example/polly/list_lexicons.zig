const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var token: ?[]const u8 = null;
    var count: usize = 0;
    while (true) {
        const page = try aws.polly.listLexicons(client, a, token);
        for (page.Lexicons) |lexicon| std.debug.print("{s} {s}\n", .{ lexicon.Name, lexicon.Attributes.LanguageCode });
        count += page.Lexicons.len;
        token = page.NextToken orelse break;
    }
    std.debug.print("{d} lexicons\n", .{count});
}

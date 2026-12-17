const std = @import("std");
const aws = @import("aws");

pub const local = true;

const Source = struct {
    value: aws.Credentials,

    fn resolve(ctx: *anyopaque, _: std.Io, _: i64) anyerror!aws.Credentials {
        const source: *Source = @ptrCast(@alignCast(ctx));
        return source.value;
    }
};

pub fn run(client: *aws.Client, _: std.mem.Allocator) !void {
    const now = std.Io.Timestamp.now(client.http.io, .real).toSeconds();
    const creds = client.credentials orelse return error.MissingCredentials;
    client.credentials = null;
    defer client.credentials = creds;
    var source = Source{ .value = creds };
    client.provider = .{ .context = &source, .resolve = Source.resolve };
    defer client.provider = null;
    const resolved = try client.resolve(now);
    try resolved.validate();
}

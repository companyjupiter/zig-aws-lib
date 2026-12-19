const std = @import("std");
const aws = @import("aws");
pub const local = true;

const Source = struct {
    calls: usize = 0,
    fn read(ctx: *anyopaque, _: std.Io, now: i64) !aws.Credentials {
        const self: *Source = @ptrCast(@alignCast(ctx));
        self.calls += 1;
        return .{ .access_key = "example", .secret = "fixture", .session_token = "demo", .expiration_unix = now + 120 };
    }
};
pub fn run(client: *aws.Client, _: std.mem.Allocator) !void {
    var source = Source{};
    var cache = aws.CredentialCache{ .io = client.http.io, .allocator = client.http.allocator, .source = .{ .context = &source, .resolve = Source.read } };
    defer cache.deinit();
    var binding = aws.CredentialCache.Binding{ .cache = &cache };
    defer binding.deinit();
    var chain = aws.CredentialChain{ .providers = &.{binding.provider()} };
    var configured = try aws.Client.initConfigured(client.http.allocator, client.http.io, .{ .region = client.region, .chain = &chain });
    defer configured.deinit();
    for ([_]i64{ 0, 59, 60 }) |now| _ = try configured.resolve(now);
    if (source.calls != 2) return error.UnexpectedRefreshCount;
    std.debug.print("Three requests, {d} local credential fetches\n", .{source.calls});
}

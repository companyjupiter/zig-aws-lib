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
    var source = Source{ .value = .{ .access_key = "demo", .secret = "fixture" } };
    var chain = aws.CredentialChain{ .providers = &.{.{ .context = &source, .resolve = Source.resolve }} };
    var configured = try aws.Client.initConfigured(client.http.allocator, client.http.io, .{ .region = client.region, .chain = &chain });
    defer configured.deinit();
    const resolved = try configured.resolve(0);
    if (!std.mem.eql(u8, resolved.access_key, "demo")) return error.UnexpectedSource;
    std.debug.print("Resolved credentials locally without sending a request\n", .{});
}

const std = @import("std");
const aws = @import("aws");
pub const local = true;

/// Call from an application with an explicitly selected environment.
pub fn identity(sts: *aws.Client, env: *const std.process.Environ.Map, a: std.mem.Allocator) !void {
    var source = aws.ImdsProvider.init(sts.http.allocator, env);
    defer source.deinit();
    var cache = aws.CredentialCache{ .io = sts.http.io, .allocator = sts.http.allocator, .source = source.provider() };
    defer cache.deinit();
    var binding = aws.CredentialCache.Binding{ .cache = &cache };
    defer binding.deinit();
    var chain = aws.CredentialChain{ .providers = &.{binding.provider()} };
    var consumer = try aws.Client.initConfigured(sts.http.allocator, sts.http.io, .{ .region = sts.region, .chain = &chain });
    defer consumer.deinit();
    const caller = try aws.sts.getCallerIdentity(&consumer, a);
    std.debug.print("Account {s}\n", .{caller.account});
}
pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var env = std.process.Environ.Map.init(a);
    defer env.deinit();
    try env.put("AWS_EC2_METADATA_DISABLED", "true");
    identity(client, &env, a) catch |err| {
        if (err != error.MissingCredentials) return err;
        std.debug.print("EC2 metadata disabled\n", .{});
        return;
    };
    return error.UnexpectedImds;
}

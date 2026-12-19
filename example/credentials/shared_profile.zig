const std = @import("std");
const aws = @import("aws");
pub const local = true;

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    // No HOME, profile or credentials are inherited by the offline example.
    var env = std.process.Environ.Map.init(a);
    defer env.deinit();
    checkProfile(a, client.http.io, &env) catch |err| {
        if (err != error.ProfileNotFound) return err;
        std.debug.print("No profile available in the isolated environment\n", .{});
    };
}

pub fn inspectProfile(init: std.process.Init) !void {
    try checkProfile(init.gpa, init.io, init.environ_map);
}

fn checkProfile(gpa: std.mem.Allocator, io: std.Io, env: *const std.process.Environ.Map) !void {
    var profile = try aws.SharedProfile.load(gpa, io, .{ .env = env });
    defer profile.deinit();
    var configured = try aws.Client.initConfigured(gpa, io, profile.config());
    defer configured.deinit();
    std.debug.print("Configured region {s}\n", .{configured.region});
}

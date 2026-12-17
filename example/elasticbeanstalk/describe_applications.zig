const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const eb = aws.elasticbeanstalk;
    for (try eb.describeApplications(client, a, null)) |app| {
        std.debug.print("{s}\n", .{app.name});
        var versions = std.StringHashMapUnmanaged([]const u8).empty;
        var cursor: ?[]const u8 = null;
        while (true) {
            const page = try eb.describeApplicationVersions(client, a, .{ .application = app.name, .next_token = cursor });
            for (page.items) |version| try versions.put(a, version.label, version.status orelse "unknown");
            cursor = page.next_token orelse break;
        }
        var token: ?[]const u8 = null;
        while (true) {
            const page = try eb.describeEnvironments(client, a, .{ .application = app.name, .next_token = token });
            for (page.items) |env| {
                std.debug.print("  {s} ({s})", .{ env.name, env.status });
                if (env.version) |label| std.debug.print(" version {s} ({s})", .{ label, versions.get(label) orelse "unknown" });
                std.debug.print("\n", .{});
            }
            token = page.next_token orelse break;
        }
    }
}

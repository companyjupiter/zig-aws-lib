const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var token: ?[]const u8 = null;
    while (true) {
        const apps = try aws.appconfig.listApplications(client, a, token);
        for (apps.Items) |app| {
            const id = app.Id;
            std.debug.print("{s} ({s})\n", .{ app.Name, id });
            var env_token: ?[]const u8 = null;
            while (true) {
                const envs = try aws.appconfig.listEnvironments(client, a, id, env_token);
                for (envs.Items) |env| std.debug.print("  Environment {s} {s}\n", .{ env.Name, env.State orelse "unknown" });
                env_token = envs.NextToken orelse break;
            }
            var profile_token: ?[]const u8 = null;
            while (true) {
                const profiles = try aws.appconfig.listConfigurationProfiles(client, a, id, profile_token);
                for (profiles.Items) |profile| std.debug.print("  Profile {s} {s}\n", .{ profile.Name, profile.Type orelse "unknown" });
                profile_token = profiles.NextToken orelse break;
            }
        }
        token = apps.NextToken orelse break;
    }
}

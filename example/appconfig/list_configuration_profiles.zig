const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const id = "abc1234";
    var profile_token: ?[]const u8 = null;
    while (true) {
        const profiles = try aws.appconfig.listConfigurationProfiles(client, a, id, profile_token);
        for (profiles.Items) |profile| std.debug.print("  Profile {s} {s}\n", .{ profile.Name, profile.Type orelse "unknown" });
        profile_token = profiles.NextToken orelse break;
    }
}

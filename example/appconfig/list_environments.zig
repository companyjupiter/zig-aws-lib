const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const id = "abc1234";
    var env_token: ?[]const u8 = null;
    while (true) {
        const envs = try aws.appconfig.listEnvironments(client, a, id, env_token);
        for (envs.Items) |env| std.debug.print("  Environment {s} {s}\n", .{ env.Name, env.State orelse "unknown" });
        env_token = envs.NextToken orelse break;
    }
}

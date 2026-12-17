const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const id = "app/database";
    var cursor: ?[]const u8 = null;
    var current: usize = 0;
    while (true) {
        const page = try aws.secretsmanager.listSecretVersionIds(client, a, id, .{ .NextToken = cursor });
        for (page.Versions) |version| {
            for (version.VersionStages) |stage| {
                if (std.mem.eql(u8, stage, "AWSCURRENT")) current += 1;
            }
        }
        cursor = page.NextToken orelse break;
    }
    std.debug.print("Versions with AWSCURRENT: {d}\n", .{current});
}

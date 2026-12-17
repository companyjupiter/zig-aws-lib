const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const sm = aws.secretsmanager;
    var total: usize = 0;
    var rotation: usize = 0;
    var missing: usize = 0;
    var token: ?[]const u8 = null;
    while (true) {
        const secrets = try sm.listSecrets(client, a, .{ .NextToken = token });
        for (secrets.SecretList) |entry| {
            const id = entry.ARN;
            const info = try sm.describeSecret(client, a, id);
            total += 1;
            if (info.RotationEnabled orelse false) rotation += 1;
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
            if (current == 0) missing += 1;
        }
        token = secrets.NextToken orelse break;
    }
    std.debug.print("Secrets {d}, rotation enabled {d}, missing current stage {d}\n", .{ total, rotation, missing });
}

const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const cognito = aws.cognito;
    var token: ?[]const u8 = null;
    while (true) {
        const pools = try cognito.listUserPools(client, a, .{ .NextToken = token });
        for (pools.UserPools) |pool| {
            var cursor: ?[]const u8 = null;
            while (true) {
                const apps = try cognito.listUserPoolClients(client, a, pool.Id, .{ .NextToken = cursor });
                for (apps.UserPoolClients) |app| {
                    const info = try cognito.describeUserPoolClient(client, a, pool.Id, app.ClientId);
                    std.debug.print("{s}/{s} OAuth={?} token revocation={?} providers={d}\n", .{ pool.Name, info.ClientName, info.AllowedOAuthFlowsUserPoolClient, info.EnableTokenRevocation, info.SupportedIdentityProviders.len });
                }
                cursor = apps.NextToken orelse break;
            }
        }
        token = pools.NextToken orelse break;
    }
}

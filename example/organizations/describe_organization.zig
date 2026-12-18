const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const caller = try aws.sts.getCallerIdentity(client, a);
    const org = try aws.organizations.describeOrganization(client, a);
    std.debug.print("Organization {s}, features {s}, caller is management account={}\n", .{ org.Id, org.FeatureSet, org.isManagementAccount(caller.account) });
}

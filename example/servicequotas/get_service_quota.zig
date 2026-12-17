const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    _ = try aws.servicequotas.getServiceQuota(client, a, .{ .ServiceCode = "ec2", .QuotaCode = "L-1216C47A" });
}

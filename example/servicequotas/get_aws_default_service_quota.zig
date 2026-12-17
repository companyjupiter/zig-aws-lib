const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.servicequotas.getAWSDefaultServiceQuota(client, a, .{ .ServiceCode = "ec2", .QuotaCode = "L-1216C47A" });
    std.debug.print("ServiceCode: {s}\n", .{result.ServiceCode});
}

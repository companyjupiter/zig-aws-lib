const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.servicequotas.listAWSDefaultServiceQuotas(client, a, .{ .ServiceCode = "ec2" });
    std.debug.print("Quotas: {d}\n", .{result.Quotas.len});
}

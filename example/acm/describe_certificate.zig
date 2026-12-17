const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.acm.describeCertificate(client, a, "arn:aws:acm:us-east-1:123456789012:certificate/00000000-0000-0000-0000-000000000001");
    std.debug.print("CertificateArn: {s}\n", .{result.CertificateArn});
}

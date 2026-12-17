const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.acm.listCertificates(client, a, .{});
    std.debug.print("CertificateSummaryList: {d}\n", .{result.CertificateSummaryList.len});
}

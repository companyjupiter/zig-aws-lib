const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var token: ?[]const u8 = null;
    while (true) {
        const page = try aws.acm.listCertificates(client, a, .{ .NextToken = token });
        for (page.CertificateSummaryList) |cert| {
            const tags = try aws.acm.listTagsForCertificate(client, a, cert.CertificateArn);
            const team: []const u8 = for (tags) |tag| {
                if (std.mem.eql(u8, tag.Key, "team")) break tag.Value orelse "(empty)";
            } else "(unset)";
            std.debug.print("{s} team={s}\n", .{ cert.DomainName, team });
        }
        token = page.NextToken orelse break;
    }
}

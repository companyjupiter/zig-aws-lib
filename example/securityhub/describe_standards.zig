const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var opts = aws.securityhub.Options{};
    while (true) {
        const page = try aws.securityhub.describeStandards(client, a, opts);
        for (page.Standards) |item| std.debug.print("{s} {s}\n", .{ item.Name, item.StandardsArn });
        opts.NextToken = page.NextToken orelse break;
    }
}

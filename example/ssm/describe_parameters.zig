const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var cursor: ?[]const u8 = null;
    var total: usize = 0;
    var missing: usize = 0;
    while (true) {
        const page = try aws.ssm.describeParameters(client, a, .{ .NextToken = cursor });
        for (page.Parameters) |parameter| {
            total += 1;
            const tags = try aws.ssm.listParameterTags(client, a, parameter.Name);
            for (tags) |tag| {
                if (std.mem.eql(u8, tag.Key, "team") and tag.Value.len != 0) break;
            } else missing += 1;
        }
        cursor = page.NextToken orelse break;
    }
    std.debug.print("Parameters: {d}, missing team tag: {d}\n", .{ total, missing });
}

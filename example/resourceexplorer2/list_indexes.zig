const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const explorer = aws.resourceexplorer2;
    var options = explorer.Options{};
    while (true) {
        const page = try explorer.listIndexes(client, a, options);
        for (page.Indexes) |item| std.debug.print("{s} {s} {s}\n", .{ item.Region, item.Type, item.Arn });
        options.NextToken = page.NextToken orelse break;
    }
}

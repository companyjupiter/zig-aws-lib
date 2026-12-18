const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var view_options = aws.resourceexplorer2.Options{};
    var count: usize = 0;
    while (true) {
        const views = try aws.resourceexplorer2.listViews(client, a, view_options);
        for (views.Views) |arn| std.debug.print("View {s}\n", .{arn});
        count += views.Views.len;
        view_options.NextToken = views.NextToken orelse break;
    }
    std.debug.print("{d} views in {s}\n", .{ count, client.region });
}

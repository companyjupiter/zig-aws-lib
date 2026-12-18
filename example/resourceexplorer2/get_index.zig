const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const explorer = aws.resourceexplorer2;
    var options = explorer.Options{};
    while (true) {
        const page = try explorer.listIndexes(client, a, options);
        for (page.Indexes) |item| {
            if (!std.mem.eql(u8, item.Region, client.region)) continue;
            const detail = try explorer.getIndex(client, a);
            if (!std.mem.eql(u8, detail.Arn, item.Arn)) return error.IndexChanged;
            std.debug.print("{s} {s} {s}\n", .{ item.Region, detail.Type, detail.State });
            if (!std.mem.eql(u8, detail.State, "ACTIVE")) return;
            var view_options = aws.resourceexplorer2.Options{};
            var count: usize = 0;
            while (true) {
                const views = try aws.resourceexplorer2.listViews(client, a, view_options);
                for (views.Views) |arn| std.debug.print("View {s}\n", .{arn});
                count += views.Views.len;
                view_options.NextToken = views.NextToken orelse break;
            }
            std.debug.print("{d} views in {s}\n", .{ count, client.region });
            return;
        }
        options.NextToken = page.NextToken orelse break;
    }
    std.debug.print("No index in {s}\n", .{client.region});
}

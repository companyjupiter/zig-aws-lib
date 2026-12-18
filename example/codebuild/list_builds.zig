const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const cb = aws.codebuild;
    var counts = std.StringHashMapUnmanaged(usize).empty;
    defer counts.deinit(a);
    var missing: usize = 0;
    var token: ?[]const u8 = null;
    while (true) {
        const page = try cb.listBuilds(client, a, .{ .nextToken = token });
        var ids = page.ids;
        while (ids.len != 0) {
            const n = @min(ids.len, 100);
            const batch = try cb.batchGetBuilds(client, a, ids[0..n]);
            for (batch.builds) |build| {
                const label = try std.fmt.allocPrint(a, "{s} {s}", .{ build.projectName, build.buildStatus });
                const entry = try counts.getOrPut(a, label);
                if (!entry.found_existing) entry.value_ptr.* = 0;
                entry.value_ptr.* += 1;
            }
            missing += batch.buildsNotFound.len;
            ids = ids[n..];
        }
        token = page.nextToken orelse break;
    }
    var it = counts.iterator();
    while (it.next()) |entry| std.debug.print("{s}: {d}\n", .{ entry.key_ptr.*, entry.value_ptr.* });
    std.debug.print("Missing build IDs: {d}\n", .{missing});
}

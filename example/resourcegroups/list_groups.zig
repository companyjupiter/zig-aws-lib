const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var token: ?[]const u8 = null;
    while (true) {
        const groups = try aws.resourcegroups.listGroups(client, a, .{ .NextToken = token });
        for (groups.GroupIdentifiers) |group| {
            const name = group.GroupName;
            var cursor: ?[]const u8 = null;
            var counts = std.StringHashMapUnmanaged(usize).empty;
            defer counts.deinit(a);
            while (true) {
                const page = try aws.resourcegroups.listGroupResources(client, a, name, .{ .NextToken = cursor });
                if (page.QueryErrors.len != 0) return error.IncompleteGroupQuery;
                for (page.Resources) |item| {
                    const entry = try counts.getOrPut(a, item.Identifier.ResourceType);
                    if (!entry.found_existing) entry.value_ptr.* = 0;
                    entry.value_ptr.* += 1;
                }
                cursor = page.NextToken orelse break;
            }
            std.debug.print("{s}: {d} resource types\n", .{ name, counts.count() });
            var iterator = counts.iterator();
            while (iterator.next()) |entry| std.debug.print("  {s} {d}\n", .{ entry.key_ptr.*, entry.value_ptr.* });
        }
        token = groups.NextToken orelse break;
    }
}

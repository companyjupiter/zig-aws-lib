const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const name = "aws.events";
    var cursor: ?[]const u8 = null;
    while (true) {
        const page = try aws.schemas.listSchemas(client, a, name, cursor);
        for (page.Schemas) |schema| std.debug.print("  {s} versions={?}\n", .{ schema.SchemaName, schema.VersionCount });
        cursor = page.NextToken orelse break;
    }
}

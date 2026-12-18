const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const schemas = aws.schemas;
    const registry = "zig-demo";
    var token: ?[]const u8 = null;
    while (true) {
        const definitions = try schemas.listSchemas(client, a, registry, token);
        for (definitions.Schemas) |schema| {
            var cursor: ?[]const u8 = null;
            while (true) {
                const page = try schemas.listSchemaVersions(client, a, registry, schema.SchemaName, cursor);
                for (page.SchemaVersions) |version| {
                    std.debug.print("{s} v{s} ({s})\n", .{ schema.SchemaName, version.SchemaVersion, version.Type });
                }
                cursor = page.NextToken orelse break;
            }
        }
        token = definitions.NextToken orelse break;
    }
}

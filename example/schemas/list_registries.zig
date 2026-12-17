const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var token: ?[]const u8 = null;
    while (true) {
        const registries = try aws.schemas.listRegistries(client, a, token);
        for (registries.Registries) |registry| {
            const name = registry.RegistryName;
            std.debug.print("{s}\n", .{name});
            var cursor: ?[]const u8 = null;
            while (true) {
                const page = try aws.schemas.listSchemas(client, a, name, cursor);
                for (page.Schemas) |schema| std.debug.print("  {s} versions={?}\n", .{ schema.SchemaName, schema.VersionCount });
                cursor = page.NextToken orelse break;
            }
        }
        token = registries.NextToken orelse break;
    }
}

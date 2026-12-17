const std = @import("std");
const aws = @import("aws");
const catalog = @import("catalog.zig");

pub fn main(init: std.process.Init) !void {
    const a = init.arena.allocator();
    const args = try init.minimal.args.toSlice(a);
    if (args.len > 2) return error.ExpectedOneExample;
    var matched = false;
    inline for (@typeInfo(catalog).@"struct".decl_names) |name| {
        if (args.len == 1 or std.mem.eql(u8, args[1], name)) {
            const operation = @field(catalog, name);
            var client = try aws.Client.init(init.gpa, init.io, "us-east-1");
            defer client.deinit();
            if (@hasDecl(operation, "local")) {
                client.credentials = .{ .access_key = "EXAMPLE", .secret = "example-only" };
                try operation.run(&client, a);
            } else {
                // Service requests must stop before any network access.
                if (operation.run(&client, a)) |_| return error.UnexpectedSuccess else |err| {
                    if (err != error.MissingCredentials) return err;
                }
            }
            std.debug.print("{s} (offline)\n", .{name});
            matched = true;
        }
    }
    if (!matched) return error.UnknownExample;
}

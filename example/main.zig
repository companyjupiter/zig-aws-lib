const std = @import("std");
const aws = @import("aws");

pub fn main(init: std.process.Init) !void {
    const a = init.arena.allocator();
    var client = try aws.Client.init(init.gpa, init.io, "us-east-1");
    defer client.deinit();

    // Keep credentials unset. Every network example must stop before transport.
    const services = .{
        @import("s3.zig"),     @import("ssm.zig"),      @import("secretsmanager.zig"),
        @import("kms.zig"),    @import("dynamodb.zig"), @import("sts.zig"),
        @import("ec2.zig"),    @import("bedrock.zig"),  @import("costexplorer.zig"),
        @import("client.zig"),
    };
    inline for (services) |service| {
        inline for (@typeInfo(service).@"struct".decl_names) |decl| {
            if (@field(service, decl)(&client, a)) |_| {
                return error.UnexpectedSuccess;
            } else |err| {
                if (err != error.MissingCredentials) return err;
            }
            std.debug.print("{s}.{s} (offline)\n", .{ @typeName(service), decl });
        }
    }
    try @import("credentials.zig").run(&client, a, init.io);
}

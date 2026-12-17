const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    _ = try aws.fsx.createFileSystem(client, a, .{ .SubnetId = "subnet-0123456789abcdef0", .StorageCapacity = 1200 });
}

const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    _ = try aws.tagging.getResources(client, a, .{ .TagFilters = &.{.{ .Key = "Environment", .Values = &.{"dev"} }}, .ResourcesPerPage = 10 });
}

const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    _ = try aws.cloudtrail.lookupEvents(client, a, .{ .MaxResults = 10, .LookupAttributes = &.{.{ .AttributeKey = "EventName", .AttributeValue = "CreateBucket" }} });
}

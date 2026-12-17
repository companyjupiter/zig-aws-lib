const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.cloudtrail.lookupEvents(client, a, .{ .MaxResults = 10, .LookupAttributes = &.{.{ .AttributeKey = "EventName", .AttributeValue = "CreateBucket" }} });
    std.debug.print("Events: {d}\n", .{result.Events.len});
}

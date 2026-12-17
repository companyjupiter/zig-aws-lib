const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.directconnect.describeLocations(client, a);
    for (result.locations) |loc| std.debug.print("{s} {s}\n", .{ loc.locationCode, loc.locationName });
}

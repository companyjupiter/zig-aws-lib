const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const result = try aws.redshiftdata.getStatementResult(client, a, "00000000-0000-0000-0000-000000000001", null);
    std.debug.print("Records: {d}\n", .{result.Records.len});
}

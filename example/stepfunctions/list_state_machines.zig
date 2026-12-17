const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const sf = aws.stepfunctions;
    var token: ?[]const u8 = null;
    while (true) {
        const page = try sf.listStateMachines(client, a, .{ .nextToken = token });
        for (page.stateMachines) |machine| {
            if (!std.mem.eql(u8, machine.type, "STANDARD")) continue;
            var cursor: ?[]const u8 = null;
            var failed: usize = 0;
            var total: usize = 0;
            while (true) {
                const runs = try sf.listExecutions(client, a, machine.stateMachineArn, .{ .nextToken = cursor });
                total += runs.executions.len;
                for (runs.executions) |execution| {
                    if (std.mem.eql(u8, execution.status, "FAILED")) failed += 1;
                }
                cursor = runs.nextToken orelse break;
            }
            std.debug.print("{s}: {d} FAILED out of {d} listed executions\n", .{ machine.name, failed, total });
        }
        token = page.nextToken orelse break;
    }
}

const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const sf = aws.stepfunctions;
    var token: ?[]const u8 = null;
    while (true) {
        const machines = try sf.listStateMachines(client, a, .{ .nextToken = token });
        for (machines.stateMachines) |machine| {
            if (!std.mem.eql(u8, machine.type, "STANDARD")) continue;
            const runs = try sf.listExecutions(client, a, machine.stateMachineArn, .{ .maxResults = 1 });
            if (runs.executions.len == 0) continue;
            const latest = runs.executions[0];
            std.debug.print("{s} / {s} ({s})\n", .{ machine.name, latest.name, latest.status });
            var cursor: ?[]const u8 = null;
            while (true) {
                const history = try sf.getExecutionHistory(client, a, latest.executionArn, .{ .nextToken = cursor, .reverseOrder = true });
                for (history.events) |event| std.debug.print("  #{d} {s} at {d}\n", .{ event.id, event.type, event.timestamp });
                cursor = history.nextToken orelse break;
            }
        }
        token = machines.nextToken orelse break;
    }
}

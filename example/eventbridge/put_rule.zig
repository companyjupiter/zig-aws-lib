const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const events = aws.eventbridge;
    // Pick an unused name to avoid replacing an existing rule.
    const name = "zig-demo-jobs";
    const arn = try events.putRule(client, a, .{
        .Name = name,
        .EventPattern = "{\"source\":[\"zig.demo\"]}",
        .State = .DISABLED,
    });
    const rule = try events.describeRule(client, a, name, null);
    if (!std.mem.eql(u8, arn, rule.Arn)) return error.UnexpectedRule;
    std.debug.print("{s} {s}\n", .{ rule.Name, rule.State });
}

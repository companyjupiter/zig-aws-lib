const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    // Wait longer than the function's own timeout, then restore the client's limits.
    const limits = client.timeout_policy;
    defer client.timeout_policy = limits;
    client.timeout_policy = .{ .attempt_ms = 5 * std.time.ms_per_min };
    const result = try aws.lambda.invoke(client, a, "zig-demo", "{\"job\":7}", .{ .Qualifier = "live" });
    if (result.FunctionError) |kind| {
        std.debug.print("{s} error: {s}\n", .{ kind, result.Payload });
        return error.FunctionFailed;
    }
    std.debug.print("Version {s} returned {s}\n", .{ result.ExecutedVersion orelse "unknown", result.Payload });
}

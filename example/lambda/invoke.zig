const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    // Wait longer than the function's own timeout. A share has its own limits and error details.
    var patient = client.share();
    defer patient.deinit();
    patient.timeout_policy = .{ .attempt_ms = 5 * std.time.ms_per_min };
    const result = aws.lambda.invoke(&patient, a, "zig-demo", "{\"job\":7}", .{ .Qualifier = "live" }) catch |err| {
        if (patient.last_aws_error) |detail| std.debug.print("AWS error: {s}\n", .{detail.code});
        return err;
    };
    if (result.FunctionError) |kind| {
        std.debug.print("{s} error: {s}\n", .{ kind, result.Payload });
        return error.FunctionFailed;
    }
    std.debug.print("Version {s} returned {s}\n", .{ result.ExecutedVersion orelse "unknown", result.Payload });
}

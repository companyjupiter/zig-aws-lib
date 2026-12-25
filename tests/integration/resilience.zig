//! Compiled against a local HTTP fixture with a shortened deadline.
const std = @import("std");
const aws = @import("aws");
const config = @import("transport");

const RotatingProvider = struct {
    calls: usize = 0,
    fail_second: bool = false,

    fn resolve(context: *anyopaque, _: std.Io, _: i64) anyerror!aws.Credentials {
        const self: *RotatingProvider = @ptrCast(@alignCast(context));
        self.calls += 1;
        if (self.fail_second and self.calls == 2) return error.ProviderUnavailable;
        return .{ .access_key = if (self.calls == 1) "FIRST" else "SECOND", .secret = "fixture" };
    }
};

fn unexpected(_: std.mem.Allocator, _: aws.sqs.Message) !void {
    return error.UnexpectedDelivery;
}

pub fn main(init: std.process.Init) !void {
    if (!config.loopback) @compileError("local transport required");
    const a = init.arena.allocator();
    var client = try aws.Client.init(init.gpa, init.io, "us-east-1");
    defer client.deinit();
    client.test_port = config.port;
    client.credentials = .{ .access_key = "TEST", .secret = "fixture" };
    client.timeout_policy.attempt_ms = 1000;

    if (aws.sqs.getQueueUrl(&client, a, "busy")) |_| return error.UnexpectedSuccess else |err| if (err != error.Aws) return err;
    const detail = client.last_aws_error orelse return error.MissingErrorDetails;
    if (detail.status != 503 or detail.attempts < 2 or !detail.retryable) return error.BadErrorDetails;
    if (!std.mem.eql(u8, detail.request_id orelse return error.MissingRequestId, "fixture-request")) return error.BadRequestId;
    if (!std.mem.eql(u8, detail.extended_request_id orelse return error.MissingExtendedId, "fixture-extended")) return error.BadExtendedId;
    client.retry_policy = .{ .max_attempts = 2, .base_delay_ms = 0 };
    if (aws.sqs.getQueueUrl(&client, a, "limited")) |_| return error.UnexpectedSuccess else |err| if (err != error.Aws) return err;
    if ((client.last_aws_error orelse return error.MissingErrorDetails).attempts != 2) return error.BadAttemptLimit;
    client.retry_policy = .{ .max_attempts = 5, .max_elapsed_ms = 0 };
    if (aws.sqs.getQueueUrl(&client, a, "budget")) |_| return error.UnexpectedSuccess else |err| if (err != error.Aws) return err;
    if ((client.last_aws_error orelse return error.MissingErrorDetails).attempts != 1) return error.BadRetryBudget;
    client.retry_policy = .{};
    if (aws.sqs.getQueueUrl(&client, a, "redirect")) |_| return error.UnexpectedSuccess else |err| if (err != error.Aws) return err;
    const redirect = client.last_aws_error orelse return error.MissingRedirectDetails;
    if (redirect.status != 304 or !std.mem.eql(u8, redirect.request_id orelse return error.MissingRequestId, "fixture-request")) return error.BadRedirectDetails;
    if (!std.mem.eql(u8, try aws.sqs.getQueueUrl(&client, a, "recover"), "jobs")) return error.NoRecovery;
    if (!std.mem.eql(u8, try aws.sqs.getQueueUrl(&client, a, "recover503"), "jobs")) return error.NoRecovery503;
    var small_buffer: [16384]u8 = undefined;
    var fixed = std.heap.FixedBufferAllocator.init(&small_buffer);
    if (!std.mem.eql(u8, try aws.sqs.getQueueUrl(&client, fixed.allocator(), "largeFailure"), "jobs")) return error.NoLargeFailureRecovery;
    if (!std.mem.eql(u8, try aws.sqs.getQueueUrl(&client, a, "disconnect"), "jobs")) return error.NoTransportRecovery;
    if (!std.mem.eql(u8, try aws.sqs.getQueueUrl(&client, a, "reset"), "jobs")) return error.NoResetRecovery;
    if (client.last_aws_error != null or client.last_error.len != 0) return error.StaleError;
    var provider: RotatingProvider = .{};
    client.credentials = null;
    client.provider = .{ .context = &provider, .resolve = RotatingProvider.resolve };
    client.retry_policy.base_delay_ms = 0;
    if (!std.mem.eql(u8, try aws.sqs.getQueueUrl(&client, a, "provider"), "jobs")) return error.NoProviderRecovery;
    if (provider.calls != 2) return error.ProviderNotRefreshed;
    provider = .{ .fail_second = true };
    if (aws.sqs.getQueueUrl(&client, a, "providerFail")) |_| return error.UnexpectedSuccess else |err| if (err != error.ProviderUnavailable) return err;
    if (provider.calls != 2 or client.last_aws_error != null) return error.StaleProviderError;
    client.provider = null;
    client.credentials = .{ .access_key = "TEST", .secret = "fixture" };
    if (aws.sqs.sendMessage(&client, a, .{ .QueueUrl = "jobs", .MessageBody = "once" })) |_| return error.UnexpectedSuccess else |_| {}
    if (aws.sqs.deleteMessage(&client, a, "jobs", "handle")) |_| return error.UnexpectedSuccess else |err| if (err != error.Aws) return err;

    const bucket = try aws.s3.Bucket.init(&client, a, "examplebucket");
    if (bucket.listObjectsV2(a, "cycle/")) |_| return error.CycleMissed else |err| if (err != error.InvalidNextToken) return err;

    for (0..32) |_| {
        var memory: std.heap.DebugAllocator(.{}) = .init;
        const outcome = aws.sqs.processOne(&client, memory.allocator(), .{ .QueueUrl = "jobs" }, unexpected);
        if (memory.deinit() == .leak) return error.PollLeak;
        if (try outcome != .empty) return error.UnexpectedDelivery;
    }
    client.retry_policy.max_attempts = 1;
    if (aws.sqs.getQueueUrl(&client, a, "slow")) |_| return error.DeadlineMissed else |err| if (err != error.AwsTimeout) return error.WrongDeadlineError;
}

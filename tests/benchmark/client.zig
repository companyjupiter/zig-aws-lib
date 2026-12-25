//! Runs one scenario against server.zig and prints one JSON line. run.py starts it.
//! client MODE SCENARIO PORT CONCURRENCY WARMUP REQUESTS
const std = @import("std");
const aws = @import("aws");
const data = @import("data.zig");

const Mode = enum { check, time, count };
/// Read or sent by the 1 MiB scenarios. Untouched, it takes no memory.
var large: [data.large_len]u8 = undefined;

/// http_get_1k sends the request of s3_get_1k with std.http.Client alone, as a reference.
const Scenario = enum { http_get_1k, s3_get_1k, s3_get_1m, s3_put_1m, sqs_send, sqs_receive_10, dynamodb_get, dynamodb_put };

pub fn main(init: std.process.Init) !void {
    const args = try init.minimal.args.toSlice(init.arena.allocator());
    if (args.len != 7) return error.InvalidArguments;
    const mode = std.meta.stringToEnum(Mode, args[1]) orelse return error.InvalidArguments;
    const scenario = std.meta.stringToEnum(Scenario, args[2]) orelse return error.InvalidArguments;
    const concurrency = try std.fmt.parseInt(usize, args[4], 10);
    const warmup = try std.fmt.parseInt(usize, args[5], 10);
    const requests = try std.fmt.parseInt(usize, args[6], 10);

    var counter: Counter = .{ .child = std.heap.smp_allocator };
    const counted: ?*Counter = if (mode == .count) &counter else null;
    var client = try aws.Client.init(if (counted) |c| c.allocator() else std.heap.smp_allocator, init.io, "us-east-1");
    defer client.deinit();
    // The build that measures the binary size uses the real endpoints and is never run.
    if (aws.Client.test_transport) client.test_port = try std.fmt.parseInt(u16, args[3], 10);
    if (mode == .check or scenario == .s3_put_1m) for (&large, 0..) |*b, i| {
        b.* = data.byte(i);
    };
    client.credentials = .{ .access_key = "BENCHMARK", .secret = "not-a-secret" };

    _ = try phase(&client, scenario, mode == .check, concurrency, warmup, counted, &.{});
    if (counted) |c| c.reset();
    const times = try std.heap.smp_allocator.alloc(u64, if (mode == .time) requests else 0);
    defer std.heap.smp_allocator.free(times);
    const total = try phase(&client, scenario, mode == .check, concurrency, requests, counted, times);
    std.mem.sort(u64, times, {}, std.sort.asc(u64));

    var buffer: [512]u8 = undefined;
    const line = switch (mode) {
        .check => try std.fmt.bufPrint(&buffer, "{{\"checked\":{d}}}\n", .{requests}),
        .time => try std.fmt.bufPrint(&buffer, "{{\"elapsed_ns\":{d},\"p50_ns\":{d},\"p95_ns\":{d},\"max_ns\":{d}}}\n", .{ total, rank(times, 50), rank(times, 95), times[times.len - 1] }),
        .count => try std.fmt.bufPrint(&buffer, "{{\"allocations\":{d},\"allocated_bytes\":{d}}}\n", .{ counter.calls.load(.monotonic), counter.bytes.load(.monotonic) }),
    };
    try std.Io.File.stdout().writeStreamingAll(init.io, line);
}

/// The smallest time that at least `percent` of the requests did not exceed.
fn rank(sorted: []const u64, percent: usize) u64 {
    return sorted[(sorted.len * percent + 99) / 100 - 1];
}

/// Splits the requests between `concurrency` tasks and returns the time until all are done.
fn phase(client: *aws.Client, scenario: Scenario, verify: bool, concurrency: usize, requests: usize, counted: ?*Counter, times: []u64) !u64 {
    const io = client.http.io;
    var tasks: [64]std.Io.Future(anyerror!void) = undefined;
    if (concurrency == 0 or concurrency > tasks.len or requests % concurrency != 0) return error.InvalidArguments;
    const each = requests / concurrency;
    const started = std.Io.Timestamp.now(io, .awake);
    var count: usize = 0;
    errdefer for (tasks[0..count]) |*task| task.cancel(io) catch {};
    while (count < concurrency) : (count += 1) {
        const own = if (times.len == 0) times else times[count * each ..][0..each];
        tasks[count] = try io.concurrent(work, .{ client, scenario, verify, each, counted, own });
    }
    for (tasks[0..concurrency]) |*task| try task.await(io);
    return @intCast(started.durationTo(.now(io, .awake)).toNanoseconds());
}

fn work(owner: *aws.Client, scenario: Scenario, verify: bool, requests: usize, counted: ?*Counter, times: []u64) anyerror!void {
    var client = owner.share();
    defer client.deinit();
    return switch (scenario) {
        inline else => |s| repeat(s, &client, verify, requests, counted, times),
    };
}

fn repeat(comptime scenario: Scenario, client: *aws.Client, verify: bool, requests: usize, counted: ?*Counter, times: []u64) !void {
    const io = client.http.io;
    var setup: std.heap.ArenaAllocator = .init(std.heap.smp_allocator);
    defer setup.deinit();
    const inputs: Inputs = try .init(setup.allocator(), client);
    var arena: std.heap.ArenaAllocator = .init(std.heap.smp_allocator);
    defer arena.deinit();
    // Counts what the library asks for, not what the arena takes from its parent.
    var own: Counter = .{ .child = arena.allocator() };
    const a = if (counted != null) own.allocator() else arena.allocator();
    for (0..requests) |i| {
        const started = std.Io.Timestamp.now(io, .awake);
        try send(scenario, client, a, inputs, verify);
        if (times.len != 0) times[i] = @intCast(started.durationTo(.now(io, .awake)).toNanoseconds());
        _ = arena.reset(.retain_capacity);
    }
    if (counted) |total| total.add(&own);
}

const Inputs = struct {
    bucket: aws.s3.Bucket,
    key: aws.typed.AttributeMap = .{},
    item: aws.typed.AttributeMap = .{},

    fn init(a: std.mem.Allocator, client: *aws.Client) !Inputs {
        var inputs: Inputs = .{ .bucket = try .init(client, a, "benchmark") };
        try inputs.key.map.put(a, "pk", .{ .S = "user-42" });
        try inputs.item.map.put(a, "pk", .{ .S = "user-42" });
        for (0..data.attributes) |i| try inputs.item.map.put(a, try std.fmt.allocPrint(a, "field{d}", .{i}), .{ .S = &data.attribute });
        return inputs;
    }
};

const queue = "https://sqs.us-east-1.amazonaws.com/123456789012/benchmark";

/// Lengths and counts are always checked, contents only with `verify`.
fn send(comptime scenario: Scenario, client: *aws.Client, a: std.mem.Allocator, inputs: Inputs, verify: bool) !void {
    switch (scenario) {
        .s3_get_1k, .s3_get_1m => {
            const bytes = try inputs.bucket.getObject(a, if (scenario == .s3_get_1k) "small" else "large");
            const expected: []const u8 = if (scenario == .s3_get_1k) &data.small else &large;
            if (bytes.len != expected.len or (verify and !std.mem.eql(u8, bytes, expected))) return error.WrongAnswer;
        },
        .http_get_1k => {
            var url: [64]u8 = undefined;
            var body: std.Io.Writer.Allocating = .init(a);
            const result = try client.owner.?.http.fetch(.{
                .location = .{ .url = try std.fmt.bufPrint(&url, "http://127.0.0.1:{d}/small", .{if (aws.Client.test_transport) client.test_port else 0}) },
                .headers = .{ .authorization = .{ .override = "AWS4-HMAC-SHA256 none" } },
                .response_writer = &body.writer,
            });
            if (result.status != .ok or body.written().len != data.small.len or (verify and !std.mem.eql(u8, body.written(), &data.small))) return error.WrongAnswer;
        },
        .s3_put_1m => try inputs.bucket.putBytes(a, "upload", &large, .{}),
        .sqs_send => {
            const sent = try aws.sqs.sendMessage(client, a, .{ .QueueUrl = queue, .MessageBody = &data.message });
            if (!std.mem.eql(u8, sent.MessageId, "m-0")) return error.WrongAnswer;
        },
        .sqs_receive_10 => {
            const messages = try aws.sqs.receiveMessage(client, a, .{ .QueueUrl = queue, .MaxNumberOfMessages = data.messages });
            if (messages.len != data.messages) return error.WrongAnswer;
            if (verify) for (messages) |message| if (!std.mem.eql(u8, message.Body, &data.message)) return error.WrongAnswer;
        },
        .dynamodb_get => {
            const result = try aws.typed.call(client, a, .dynamo_get, .{ .TableName = "Benchmark", .Key = inputs.key });
            const item = (result.Item orelse return error.WrongAnswer).map;
            if (item.count() != data.attributes + 1) return error.WrongAnswer;
            if (verify) for (inputs.item.map.keys(), inputs.item.map.values()) |name, value|
                if (!std.mem.eql(u8, (item.get(name) orelse return error.WrongAnswer).S, value.S)) return error.WrongAnswer;
        },
        .dynamodb_put => _ = try aws.typed.call(client, a, .dynamo_put, .{ .TableName = "Benchmark", .Item = inputs.item }),
    }
}

/// Counts allocations and the bytes they ask for, including growth. Memory that is freed still counts.
const Counter = struct {
    child: std.mem.Allocator,
    calls: std.atomic.Value(u64) = .init(0),
    bytes: std.atomic.Value(u64) = .init(0),

    fn allocator(c: *Counter) std.mem.Allocator {
        return .{ .ptr = c, .vtable = &.{ .alloc = alloc, .resize = resize, .remap = remap, .free = free } };
    }
    fn reset(c: *Counter) void {
        c.calls.store(0, .monotonic);
        c.bytes.store(0, .monotonic);
    }
    fn add(c: *Counter, other: *const Counter) void {
        _ = c.calls.fetchAdd(other.calls.load(.monotonic), .monotonic);
        _ = c.bytes.fetchAdd(other.bytes.load(.monotonic), .monotonic);
    }
    fn alloc(p: *anyopaque, n: usize, alignment: std.mem.Alignment, address: usize) ?[*]u8 {
        const c: *Counter = @ptrCast(@alignCast(p));
        _ = c.calls.fetchAdd(1, .monotonic);
        _ = c.bytes.fetchAdd(n, .monotonic);
        return c.child.rawAlloc(n, alignment, address);
    }
    fn resize(p: *anyopaque, memory: []u8, alignment: std.mem.Alignment, n: usize, address: usize) bool {
        const c: *Counter = @ptrCast(@alignCast(p));
        const grown = c.child.rawResize(memory, alignment, n, address);
        if (grown) _ = c.bytes.fetchAdd(n -| memory.len, .monotonic);
        return grown;
    }
    fn remap(p: *anyopaque, memory: []u8, alignment: std.mem.Alignment, n: usize, address: usize) ?[*]u8 {
        const c: *Counter = @ptrCast(@alignCast(p));
        const moved = c.child.rawRemap(memory, alignment, n, address);
        if (moved != null) _ = c.bytes.fetchAdd(n -| memory.len, .monotonic);
        return moved;
    }
    fn free(p: *anyopaque, memory: []u8, alignment: std.mem.Alignment, address: usize) void {
        const c: *Counter = @ptrCast(@alignCast(p));
        c.child.rawFree(memory, alignment, address);
    }
};

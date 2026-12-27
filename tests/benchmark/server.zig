//! A local stand-in for S3, SQS and DynamoDB with fixed answers. It is not an emulator.
//! `server verify` also compares request bodies. Each connection has its own thread.
const std = @import("std");
const data = @import("data.zig");

var requests: std.atomic.Value(u64) = .init(0);
var rejected: std.atomic.Value(u64) = .init(0);
var large: [data.large_len]u8 = undefined;
var sent: []const u8 = "";
var received: []const u8 = "";
var item: []const u8 = "";
/// Each attribute of the item. Other SDKs send them in another order.
var attributes: [data.attributes + 1][]const u8 = undefined;
var verify = false;

pub fn main(init: std.process.Init) !void {
    const a = init.arena.allocator();
    const args = try init.minimal.args.toSlice(a);
    verify = args.len > 1 and std.mem.eql(u8, args[1], "verify");
    for (&large, 0..) |*b, i| b.* = data.byte(i);

    var digest: [16]u8 = undefined;
    std.crypto.hash.Md5.hash(&data.message, &digest, .{});
    const md5 = std.fmt.bytesToHex(digest, .lower);
    sent = try std.fmt.allocPrint(a, "{{\"MessageId\":\"m-0\",\"MD5OfMessageBody\":\"{s}\"}}", .{md5});
    var text: std.Io.Writer.Allocating = .init(a);
    try text.writer.writeAll("{\"Messages\":[");
    for (0..data.messages) |i| try text.writer.print("{s}{{\"MessageId\":\"m-{d}\",\"ReceiptHandle\":\"r-{d}\",\"Body\":\"{s}\",\"MD5OfBody\":\"{s}\"}}", .{ if (i == 0) "" else ",", i, i, data.message, md5 });
    try text.writer.writeAll("]}");
    received = text.written();
    text = .init(a);
    try text.writer.writeAll("{\"Item\":{\"pk\":{\"S\":\"user-42\"}");
    attributes[data.attributes] = "\"pk\":{\"S\":\"user-42\"}";
    for (attributes[0..data.attributes], 0..) |*attribute, i| {
        attribute.* = try std.fmt.allocPrint(a, "\"field{d}\":{{\"S\":\"{s}\"}}", .{ i, data.attribute });
        try text.writer.print(",{s}", .{attribute.*});
    }
    try text.writer.writeAll("}}");
    item = text.written();

    const address: std.Io.net.IpAddress = .{ .ip4 = .loopback(0) };
    var listener = try address.listen(init.io, .{});
    var line: [16]u8 = undefined;
    try std.Io.File.stdout().writeStreamingAll(init.io, try std.fmt.bufPrint(&line, "{d}\n", .{listener.socket.address.getPort()}));
    while (true) {
        const stream = try listener.accept(init.io);
        const thread = try std.Thread.spawn(.{}, serve, .{ init.io, stream });
        thread.detach();
    }
}

fn serve(io: std.Io, stream: std.Io.net.Stream) void {
    defer stream.close(io);
    const on: c_int = 1;
    std.posix.setsockopt(stream.socket.handle, std.posix.IPPROTO.TCP, std.posix.TCP.NODELAY, std.mem.asBytes(&on)) catch return;
    var in: [64 * 1024]u8 = undefined;
    var out: [64 * 1024]u8 = undefined;
    var reader = stream.reader(io, &in);
    var writer = stream.writer(io, &out);
    var server: std.http.Server = .init(&reader.interface, &writer.interface);
    while (true) {
        var request = server.receiveHead() catch return;
        answer(&request) catch return;
    }
}

const Answer = struct { status: std.http.Status = .ok, type: []const u8 = "application/x-amz-json-1.0", body: []const u8 = "", expected: []const []const u8 = &.{} };

fn answer(request: *std.http.Server.Request) !void {
    const path = request.head.target[0 .. std.mem.indexOfScalar(u8, request.head.target, '?') orelse request.head.target.len];
    if (std.mem.eql(u8, path, "/stats")) {
        var buffer: [96]u8 = undefined;
        const body = try std.fmt.bufPrint(&buffer, "{{\"requests\":{d},\"rejected\":{d}}}", .{ requests.swap(0, .monotonic), rejected.swap(0, .monotonic) });
        return request.respond(body, .{});
    }
    var target: []const u8 = "";
    var signed = false;
    var headers = request.iterateHeaders();
    while (headers.next()) |header| {
        if (std.ascii.eqlIgnoreCase(header.name, "x-amz-target")) target = header.value;
        if (std.ascii.eqlIgnoreCase(header.name, "authorization")) signed = std.mem.startsWith(u8, header.value, "AWS4-HMAC-SHA256 ");
    }
    const found = if (signed) route(request.head.method, path, target) else null;
    const reply: Answer = found orelse .{ .status = .bad_request, .body = "{\"__type\":\"ValidationException\"}" };

    // The strings of the head are gone after this.
    var buffer: [64 * 1024]u8 = undefined;
    var valid = found != null;
    if (request.head.method.requestHasBody()) {
        const body = try request.readerExpectContinue(&buffer);
        if (verify) valid = valid and try matches(body, reply.expected) else _ = try body.discardRemaining();
    }
    _ = requests.fetchAdd(1, .monotonic);
    if (!valid) _ = rejected.fetchAdd(1, .monotonic);
    return request.respond(if (valid) reply.body else "{\"__type\":\"ValidationException\"}", .{
        .status = if (valid) reply.status else .bad_request,
        .extra_headers = &.{ .{ .name = "content-type", .value = reply.type }, .{ .name = "x-amzn-requestid", .value = "benchmark" } },
    });
}

fn route(method: std.http.Method, path: []const u8, target: []const u8) ?Answer {
    const s3 = "application/octet-stream";
    if (method == .GET and std.mem.endsWith(u8, path, "/small")) return .{ .type = s3, .body = &data.small };
    if (method == .GET and std.mem.endsWith(u8, path, "/large")) return .{ .type = s3, .body = &large };
    if (method == .PUT and std.mem.endsWith(u8, path, "/upload")) return .{ .type = s3, .expected = &.{&large} };
    if (method != .POST) return null;
    if (std.mem.eql(u8, target, "AmazonSQS.SendMessage")) return .{ .body = sent, .expected = &.{&data.message} };
    if (std.mem.eql(u8, target, "AmazonSQS.ReceiveMessage")) return .{ .body = received, .expected = &.{"\"MaxNumberOfMessages\":10"} };
    if (std.mem.eql(u8, target, "DynamoDB_20120810.GetItem")) return .{ .body = item, .expected = &.{"{\"pk\":{\"S\":\"user-42\"}}"} };
    if (std.mem.eql(u8, target, "DynamoDB_20120810.PutItem")) return .{ .body = "{}", .expected = &attributes };
    return null;
}

fn matches(body: *std.Io.Reader, expected: []const []const u8) !bool {
    const all = try body.allocRemaining(std.heap.smp_allocator, .limited(2 * data.large_len));
    defer std.heap.smp_allocator.free(all);
    // Python puts spaces between the parts of its JSON. No expected content has any.
    var len: usize = 0;
    for (all) |byte| if (byte != ' ') {
        all[len] = byte;
        len += 1;
    };
    const bytes = all[0..len];
    for (expected) |part| if (std.mem.indexOf(u8, bytes, part) == null) return false;
    return true;
}

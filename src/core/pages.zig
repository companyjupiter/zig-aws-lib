//! Reads a list operation page by page without passing tokens by hand.
const std = @import("std");
const json = @import("../protocol/json.zig");
const S = []const u8;
const A = std.mem.Allocator;

/// Iterates over the pages of `list`, an existing function such as `aws.rds.describeDBInstances`.
/// `request_field` names the token field in its last argument, or is null when that argument is
/// the token itself. `page_field` names the token field in its result.
pub fn Pages(comptime list: anytype, comptime request_field: ?S, comptime page_field: S) type {
    const info = @typeInfo(@TypeOf(list)).@"fn";
    const Page = @typeInfo(info.return_type.?).error_union.payload;
    const Token = @typeInfo(@FieldType(Page, page_field)).optional.child;
    const Args = blk: {
        var types: [info.param_types.len - 2]type = undefined;
        for (&types, info.param_types[2..]) |*T, param| T.* = param.?;
        break :blk @Tuple(&types);
    };
    return struct {
        client: info.param_types[0].?,
        gpa: A,
        args: Args,
        token: ?[]u8 = null,
        state: enum { more, repeated, done } = .more,
        seen: Seen = .{},

        const Self = @This();

        /// `args` are the arguments of `list` after its allocator. They are borrowed until the last
        /// `next`. `gpa` holds only the current token. Nothing is sent until `next`.
        pub fn init(client: info.param_types[0].?, gpa: A, args: Args) Self {
            return .{ .client = client, .gpa = gpa, .args = args };
        }

        pub fn deinit(self: *Self) void {
            if (self.token) |token| self.gpa.free(token);
            self.* = undefined;
        }

        /// Sends one request and returns its page, or null after the last one. The page belongs to `a`
        /// and can be freed before the next call. After an error, calling again repeats the same page.
        /// A token seen before returns `error.InvalidNextToken` on the call after its page.
        pub fn next(self: *Self, a: A) !?Page {
            switch (self.state) {
                .more => {},
                .repeated => return error.InvalidNextToken,
                .done => return null,
            }
            var args = self.args;
            const slot = if (request_field) |name| &@field(args[args.len - 1], name) else &args[args.len - 1];
            if (self.token) |token| {
                slot.* = if (Token == S) token else try json.decode(Token, a, token);
            } else if (slot.*) |start| {
                _ = self.seen.repeats(try copy(a, start));
            }
            const page: Page = try @call(.auto, list, .{ self.client, a } ++ args);
            const last = @hasField(Page, "Truncated") and !page.Truncated;
            const following = @field(page, page_field);
            if (last or following == null or isEmpty(following.?)) {
                self.state = .done;
                return page;
            }
            // Nothing can fail after this copy, so an error never moves past an undelivered page.
            const token = try copy(self.gpa, following.?);
            if (self.token) |old| self.gpa.free(old);
            self.token = token;
            if (self.seen.repeats(token)) self.state = .repeated;
            return page;
        }
    };
}

/// Strings are kept as they are and DynamoDB keys as JSON.
fn copy(a: A, token: anytype) ![]u8 {
    return if (@TypeOf(token) == S) a.dupe(u8, token) else json.encode(a, token);
}

fn isEmpty(token: anytype) bool {
    return if (@TypeOf(token) == S) token.len == 0 else token == .object and token.object.count() == 0;
}

/// Finds repeated tokens in fixed memory. The last 128 are compared directly. For longer cycles, the
/// anchor moves to the latest token whenever the count reaches a power of two (Brent's algorithm).
const Seen = struct {
    recent: [128]u128 = undefined,
    anchor: u128 = undefined,
    count: usize = 0,

    fn repeats(self: *Seen, token: S) bool {
        var hash: [32]u8 = undefined;
        std.crypto.hash.sha2.Sha256.hash(token, &hash, .{});
        const digest = std.mem.readInt(u128, hash[0..16], .little);
        if (self.count != 0 and digest == self.anchor) return true;
        if (std.mem.findScalar(u128, self.recent[0..@min(self.count, self.recent.len)], digest) != null) return true;
        self.recent[self.count % self.recent.len] = digest;
        self.count += 1;
        if (std.math.isPowerOfTwo(self.count)) self.anchor = digest;
        return false;
    }
};

/// Stands in for a client. Page i holds item i and the token `tokens[i]`.
const Script = struct {
    tokens: []const ?S,
    empty: ?usize = null,
    fail: ?usize = null,
    requests: usize = 0,

    const Options = struct { Marker: ?S = null };
    const Page = struct { items: []const usize, NextMarker: ?S };

    fn list(self: *Script, a: A, options: Options) !Page {
        return self.listFrom(a, options.Marker);
    }
    fn listFrom(self: *Script, a: A, token: ?S) !Page {
        self.requests += 1;
        var i: usize = 0;
        if (token) |value| {
            while (!std.mem.eql(u8, self.tokens[i] orelse return error.UnknownToken, value)) i += 1;
            i += 1;
        }
        if (self.fail == i) {
            self.fail = null;
            return error.Aws;
        }
        const items = try a.alloc(usize, if (self.empty == i) 0 else 1);
        @memset(items, i);
        return .{ .items = items, .NextMarker = if (self.tokens[i]) |value| try a.dupe(u8, value) else null };
    }
};
const ScriptPages = Pages(Script.list, "Marker", "NextMarker");

test "Page iteration continues past empty middle pages" {
    var script: Script = .{ .tokens = &.{ "a", "b", null }, .empty = 1 };
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    inline for (.{ ScriptPages, Pages(Script.listFrom, null, "NextMarker") }, .{ .{Script.Options{}}, .{null} }) |Iterator, args| {
        var pages = Iterator.init(&script, std.testing.allocator, args);
        defer pages.deinit();
        for ([_][]const usize{ &.{0}, &.{}, &.{2} }) |expected| {
            // The token must survive its page.
            _ = arena.reset(.free_all);
            try std.testing.expectEqualSlices(usize, expected, (try pages.next(arena.allocator())).?.items);
        }
        for (0..2) |_| try std.testing.expect(try pages.next(arena.allocator()) == null);
    }
    try std.testing.expectEqual(6, script.requests);
}

test "Page iteration reports an A-B-A token cycle after the last new page" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    // The second run starts from "a", so the first repeat is one page earlier.
    for ([_]?S{ null, "a" }, [_][]const usize{ &.{ 0, 1, 2 }, &.{ 1, 2 } }) |start, expected| {
        var script: Script = .{ .tokens = &.{ "a", "b", "a" } };
        var pages = ScriptPages.init(&script, std.testing.allocator, .{.{ .Marker = start }});
        defer pages.deinit();
        for (expected) |item| try std.testing.expectEqual(item, (try pages.next(a)).?.items[0]);
        for (0..2) |_| try std.testing.expectError(error.InvalidNextToken, pages.next(a));
        try std.testing.expectEqual(expected.len, script.requests);
    }
}

test "Page iteration finds cycles longer than its window" {
    var seen: Seen = .{};
    var buffer: [8]u8 = undefined;
    // 10 tokens lead into a cycle of 300.
    const found = for (0..930) |i| {
        const id = if (i < 10) i else 10 + (i - 10) % 300;
        if (seen.repeats(try std.fmt.bufPrint(&buffer, "{d}", .{id}))) break i;
    } else return error.CycleMissed;
    try std.testing.expect(found >= 310);
}

test "Page iteration stops early without a leak or another request" {
    var counting = std.testing.FailingAllocator.init(std.testing.allocator, .{});
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    var script: Script = .{ .tokens = &.{ "a", "b", null } };
    var pages = ScriptPages.init(&script, counting.allocator(), .{.{}});
    for (0..2) |_| _ = try pages.next(arena.allocator());
    pages.deinit();
    try std.testing.expectEqual(2, script.requests);
    try std.testing.expect(counting.allocated_bytes != 0);
    try std.testing.expectEqual(counting.allocated_bytes, counting.freed_bytes);
}

test "Page iteration repeats a page after an error" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    // The request for page 1 fails first. Then there is no memory for its token.
    var failing = std.testing.FailingAllocator.init(std.testing.allocator, .{ .fail_index = 1 });
    var script: Script = .{ .tokens = &.{ "a", "b", null }, .fail = 1 };
    var pages = ScriptPages.init(&script, failing.allocator(), .{.{}});
    defer pages.deinit();
    try std.testing.expectEqual(0, (try pages.next(a)).?.items[0]);
    try std.testing.expectError(error.Aws, pages.next(a));
    try std.testing.expectError(error.OutOfMemory, pages.next(a));
    failing.fail_index = std.math.maxInt(usize);
    for (1..3) |item| {
        const page = try pages.next(a) orelse return error.SkippedPage;
        try std.testing.expectEqual(item, page.items[0]);
    }
    try std.testing.expect(try pages.next(a) == null);
}

test "Page iteration keeps memory constant over many pages" {
    const Endless = struct {
        fn list(count: *usize, a: A, _: ?S) !struct { body: []u8, token: ?S } {
            count.* += 1;
            return .{ .body = try a.alloc(u8, 4096), .token = try std.fmt.allocPrint(a, "token-{d}", .{count.*}) };
        }
    };
    var limited: std.heap.DebugAllocator(.{ .enable_memory_limit = true }) = .init;
    limited.backing_allocator = std.testing.allocator;
    defer _ = limited.deinit();
    limited.requested_memory_limit = 16 * 1024;
    var arena = std.heap.ArenaAllocator.init(limited.allocator());
    defer arena.deinit();
    var count: usize = 0;
    var pages = Pages(Endless.list, null, "token").init(&count, limited.allocator(), .{null});
    defer pages.deinit();
    for (0..5000) |_| {
        _ = (try pages.next(arena.allocator())).?;
        _ = arena.reset(.retain_capacity);
    }
    try std.testing.expectEqual(5000, count);
}

test "Page iteration ends when a page is not truncated or its token is empty" {
    const End = struct {
        const Marked = struct { Truncated: bool, NextMarker: ?S };
        const Keyed = struct { LastEvaluatedKey: ?std.json.Value };
        fn marked(_: void, _: A, _: ?S) !Marked {
            return .{ .Truncated = false, .NextMarker = "stale" };
        }
        fn blank(_: void, _: A, _: ?S) !Marked {
            return .{ .Truncated = true, .NextMarker = "" };
        }
        fn keyed(_: void, _: A, _: ?std.json.Value) !Keyed {
            return .{ .LastEvaluatedKey = .{ .object = .empty } };
        }
    };
    inline for (.{ End.marked, End.blank, End.keyed }, .{ "NextMarker", "NextMarker", "LastEvaluatedKey" }) |list, field| {
        var pages = Pages(list, null, field).init({}, std.testing.failing_allocator, .{null});
        defer pages.deinit();
        try std.testing.expect(try pages.next(std.testing.failing_allocator) != null);
        try std.testing.expect(try pages.next(std.testing.failing_allocator) == null);
    }
}

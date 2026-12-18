const std = @import("std");
const api = @import("../../core/client.zig");
const q = @import("../../protocol/query.zig");
const A = std.mem.Allocator;
const S = []const u8;
pub fn Page(comptime T: type) type {
    return struct { items: []const T, next_token: ?S };
}

pub const ScheduledAction = struct {
    group: S,
    name: S,
    start_time: ?S,
    end_time: ?S,
    recurrence: ?S,
    time_zone: ?S,
    min_size: ?u32,
    max_size: ?u32,
    desired: ?u32,
};
pub fn describeScheduledActions(c: *api.Client, a: A, name: ?S, token: ?S) !Page(ScheduledAction) {
    return fetch(ScheduledAction, c, a, .DescribeScheduledActions, "ScheduledUpdateGroupActions", name, token);
}
fn capacity(a: A, item: *const q.Element, field: S) !?u32 {
    const value = try q.text(a, item, field) orelse return null;
    return try std.fmt.parseInt(u32, value, 10);
}
pub const Group = struct { name: S, min_size: u32, max_size: u32, desired: u32 };
pub const Policy = struct { name: S, kind: ?S };
pub const Activity = struct { id: S, status: S };
pub fn describeAutoScalingGroups(c: *api.Client, a: A, token: ?S) !Page(Group) {
    return fetch(Group, c, a, .DescribeAutoScalingGroups, "AutoScalingGroups", null, token);
}
pub fn describePolicies(c: *api.Client, a: A, name: S, token: ?S) !Page(Policy) {
    return fetch(Policy, c, a, .DescribePolicies, "ScalingPolicies", name, token);
}
pub fn describeScalingActivities(c: *api.Client, a: A, name: S, token: ?S) !Page(Activity) {
    return fetch(Activity, c, a, .DescribeScalingActivities, "Activities", name, token);
}
fn fetch(comptime T: type, c: *api.Client, a: A, comptime op: api.Operation, comptime container: S, name: ?S, token: ?S) !Page(T) {
    const doc = try q.send(c, a, op, &.{ .{ "AutoScalingGroupName", name }, .{ "NextToken", token } });
    return parse(T, a, try q.child(doc, @tagName(op) ++ "Result"), container, token);
}
fn parse(comptime T: type, a: A, result: *const q.Element, comptime container: S, token: ?S) !Page(T) {
    const next = try q.text(a, result, "NextToken");
    if (next) |value| if (value.len == 0 or std.mem.eql(u8, value, token orelse "")) return error.InvalidNextToken;
    var out: std.ArrayList(T) = .empty;
    const set = try q.child(result, container);
    for (set.children) |entry| {
        if (entry != .element or !q.named(set, entry.element, "member")) continue;
        const item = entry.element;
        if (T == ScheduledAction) {
            try out.append(a, .{
                .group = try q.required(a, item, "AutoScalingGroupName"),
                .name = try q.required(a, item, "ScheduledActionName"),
                .start_time = try q.text(a, item, "StartTime"),
                .end_time = try q.text(a, item, "EndTime"),
                .recurrence = try q.text(a, item, "Recurrence"),
                .time_zone = try q.text(a, item, "TimeZone"),
                .min_size = try capacity(a, item, "MinSize"),
                .max_size = try capacity(a, item, "MaxSize"),
                .desired = try capacity(a, item, "DesiredCapacity"),
            });
        } else if (T == Group) {
            try out.append(a, .{ .name = try q.required(a, item, "AutoScalingGroupName"), .min_size = try std.fmt.parseInt(u32, try q.required(a, item, "MinSize"), 10), .max_size = try std.fmt.parseInt(u32, try q.required(a, item, "MaxSize"), 10), .desired = try std.fmt.parseInt(u32, try q.required(a, item, "DesiredCapacity"), 10) });
        } else if (T == Policy) {
            try out.append(a, .{ .name = try q.required(a, item, "PolicyName"), .kind = try q.text(a, item, "PolicyType") });
        } else {
            try out.append(a, .{ .id = try q.required(a, item, "ActivityId"), .status = try q.required(a, item, "StatusCode") });
        }
    }
    return .{ .items = out.items, .next_token = next };
}
test "Auto Scaling activities preserve status and reject repeated cursors" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const root = try q.root(a, "<r><Activities><member><ActivityId>abc</ActivityId><StatusCode>Successful</StatusCode></member></Activities><NextToken>x</NextToken></r>", "r");
    const page = try parse(Activity, a, root, "Activities", null);
    try std.testing.expectEqualStrings("Successful", page.items[0].status);
    try std.testing.expectError(error.InvalidNextToken, parse(Activity, a, root, "Activities", "x"));
}

test "Auto Scaling schedules distinguish zero from an omitted capacity" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const root = try q.root(a, "<r><ScheduledUpdateGroupActions><member><AutoScalingGroupName>demo</AutoScalingGroupName><ScheduledActionName>stop</ScheduledActionName><DesiredCapacity>0</DesiredCapacity></member></ScheduledUpdateGroupActions></r>", "r");
    const page = try parse(ScheduledAction, a, root, "ScheduledUpdateGroupActions", null);
    try std.testing.expectEqual(1, page.items.len);
    try std.testing.expect(page.items[0].desired == 0);
    try std.testing.expect(page.items[0].min_size == null);
}

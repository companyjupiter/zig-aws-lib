const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    // Replaces the full dashboard. Use a disposable name.
    const body = try std.json.Stringify.valueAlloc(a, .{ .widgets = .{.{ .type = "text", .properties = .{ .markdown = "# Job monitor" } }} }, .{});
    const warnings = try aws.cloudwatch.putDashboard(client, a, "zig-demo", body);
    for (warnings) |warning| std.debug.print("{s}: {s}\n", .{ warning.DataPath orelse "dashboard", warning.Message });
    std.debug.print("Saved zig-demo with {d} validation messages\n", .{warnings.len});
}

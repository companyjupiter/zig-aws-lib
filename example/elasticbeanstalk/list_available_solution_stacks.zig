const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const eb = aws.elasticbeanstalk;
    const stacks = try eb.listAvailableSolutionStacks(client, a);
    std.debug.print("Available stacks: {d}\n", .{stacks.len});
    var token: ?[]const u8 = null;
    while (true) {
        const page = try eb.describeEnvironments(client, a, .{ .next_token = token });
        for (page.items) |env| {
            const name = env.solution_stack orelse {
                std.debug.print("{s}: no stack name reported\n", .{env.name});
                continue;
            };
            for (stacks) |stack| {
                if (!std.mem.eql(u8, name, stack.name)) continue;
                std.debug.print("{s}: {s}\n", .{ env.name, name });
                for (stack.file_types) |kind| std.debug.print("  package: {s}\n", .{kind});
                break;
            } else std.debug.print("{s}: stack not listed ({s})\n", .{ env.name, name });
        }
        token = page.next_token orelse break;
    }
}

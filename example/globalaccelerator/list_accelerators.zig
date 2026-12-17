const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    var token: ?[]const u8 = null;
    while (true) {
        const page = try aws.globalaccelerator.listAccelerators(client, a, .{ .MaxResults = 20, .NextToken = token });
        for (page.Accelerators) |item| std.debug.print("{s} {s}\n", .{ item.Name, item.AcceleratorArn });
        token = page.NextToken orelse break;
    }
}

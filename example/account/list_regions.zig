const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const info = try aws.account.getAccountInformation(client, a);
    std.debug.print("Account state: {s}\n", .{info.AccountState orelse "unknown"});
    var options = aws.account.Options{};
    var enabled: usize = 0;
    var total: usize = 0;
    while (true) {
        const page = try aws.account.listRegions(client, a, options);
        for (page.Regions) |region| {
            total += 1;
            if (std.mem.eql(u8, region.RegionOptStatus, "ENABLED") or std.mem.eql(u8, region.RegionOptStatus, "ENABLED_BY_DEFAULT")) enabled += 1;
            std.debug.print("{s}: {s}\n", .{ region.RegionName, region.RegionOptStatus });
        }
        options.NextToken = page.NextToken orelse break;
    }
    std.debug.print("{d} of {d} regions enabled\n", .{ enabled, total });
}

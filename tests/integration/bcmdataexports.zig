//! Local HTTP contract fixture; never contacts AWS.
const std = @import("std");
const aws = @import("aws");

pub fn main(init: std.process.Init) !void {
    const a = init.arena.allocator();
    var client = try aws.Client.init(init.gpa, init.io, "eu-west-1");
    defer client.deinit();
    client.test_port = @import("transport").port;
    client.credentials = .{ .access_key = "TEST", .secret = "fixture" };
    const first = try aws.bcmdataexports.listTables(&client, a, .{ .MaxResults = 1 });
    if (!std.mem.eql(u8, first.Tables.?[0].TableName.?, "CUR")) return error.BadFirstPage;
    const second = try aws.bcmdataexports.listTables(&client, a, .{ .MaxResults = 1, .NextToken = first.NextToken });
    if (!std.mem.eql(u8, second.Tables.?[0].TableName.?, "FOCUS")) return error.BadSecondPage;
    if (aws.bcmdataexports.listTables(&client, a, .{ .NextToken = "cycle" })) |_| return error.CycleMissed else |err| if (err != error.InvalidNextToken) return err;
    if (aws.bcmdataexports.listTables(&client, a, .{ .MaxResults = 301 })) |_| return error.LimitMissed else |err| if (err != error.InvalidLimit) return err;
    var props: aws.bcmdataexports.PropertyMap = .{};
    try props.map.put(a, "TIME_GRANULARITY", "DAILY");
    const table = try aws.bcmdataexports.getTable(&client, a, .{ .TableName = "CUR", .TableProperties = props });
    const column = (table.Schema orelse return error.MissingSchema)[0];
    if (!std.mem.eql(u8, column.Name orelse "", "cost") or !std.mem.eql(u8, column.Type orelse "", "decimal")) return error.BadColumn;
    if (!std.mem.eql(u8, table.TableProperties.?.map.get("TIME_GRANULARITY").?, "DAILY")) return error.BadProperties;
}

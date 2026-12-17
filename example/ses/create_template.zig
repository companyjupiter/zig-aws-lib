const std = @import("std");
const aws = @import("aws");

pub fn run(client: *aws.Client, a: std.mem.Allocator) !void {
    const ses = aws.ses;
    const input = ses.Template{ .name = "zig-demo-welcome", .subject = "Welcome, {{name}}", .text = "Hello {{name}}!", .html = "<p>Hello {{name}}!</p>" };
    try ses.createTemplate(client, a, input);
    const saved = try ses.getTemplate(client, a, input.name);
    if (!std.mem.eql(u8, saved.subject orelse "", input.subject.?) or !std.mem.eql(u8, saved.text orelse "", input.text.?) or !std.mem.eql(u8, saved.html orelse "", input.html.?)) return error.TemplateMismatch;
    std.debug.print("Verified template {s}\n", .{saved.name});
}

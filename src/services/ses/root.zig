//! Amazon SES Query API for stored templates and regional sending quotas.
const std = @import("std");
const api = @import("../../core/client.zig");
const q = @import("../../protocol/query.zig");
const S = []const u8;
const A = std.mem.Allocator;
pub const Template = struct { name: S, subject: ?S = null, text: ?S = null, html: ?S = null };
pub const Metadata = struct { name: S, created_at: ?S };
pub const Options = struct { next_token: ?S = null, max_items: u16 = 10 };
pub const Page = struct { items: []const Metadata, next_token: ?S };
pub const Quota = struct { max_24_hour_send: f64, max_send_rate: f64, sent_last_24_hours: f64 };

fn validate(input: Template) !void {
    if (input.name.len == 0) return error.MissingTemplateName;
    if (input.text == null and input.html == null) return error.MissingTemplateBody;
}
pub fn createTemplate(c: *api.Client, a: A, input: Template) !void {
    try validate(input);
    _ = try q.send(c, a, .CreateTemplate, &.{ .{ "Template.TemplateName", input.name }, .{ "Template.SubjectPart", input.subject }, .{ "Template.TextPart", input.text }, .{ "Template.HtmlPart", input.html } });
}
pub fn getTemplate(c: *api.Client, a: A, name: S) !Template {
    const doc = try q.send(c, a, .GetTemplate, &.{.{ "TemplateName", name }});
    const item = try q.child(try q.child(doc, "GetTemplateResult"), "Template");
    return .{ .name = try q.required(a, item, "TemplateName"), .subject = try q.text(a, item, "SubjectPart"), .text = try q.text(a, item, "TextPart"), .html = try q.text(a, item, "HtmlPart") };
}

fn checkSize(size: u16) !void {
    if (size == 0 or size > 100) return error.InvalidPageSize;
}
pub fn listTemplates(c: *api.Client, a: A, options: Options) !Page {
    try checkSize(options.max_items);
    const doc = try q.send(c, a, .ListTemplates, &.{ .{ "MaxItems", try std.fmt.allocPrint(a, "{d}", .{options.max_items}) }, .{ "NextToken", options.next_token } });
    const result = try q.child(doc, "ListTemplatesResult");
    const next = try q.text(a, result, "NextToken");
    if (next) |token| if (token.len == 0 or std.mem.eql(u8, token, options.next_token orelse "")) return error.InvalidNextToken;
    var items: std.ArrayList(Metadata) = .empty;
    if (try q.optional(result, "TemplatesMetadata")) |list| {
        for (list.children) |entry| {
            if (entry != .element or !q.named(list, entry.element, "member")) continue;
            try items.append(a, .{ .name = try q.required(a, entry.element, "Name"), .created_at = try q.text(a, entry.element, "CreatedTimestamp") });
        }
    }
    return .{ .items = items.items, .next_token = next };
}
pub fn deleteTemplate(c: *api.Client, a: A, name: S) !void {
    if (name.len == 0) return error.MissingTemplateName;
    _ = try q.send(c, a, .DeleteTemplate, &.{.{ "TemplateName", name }});
}
pub fn getSendQuota(c: *api.Client, a: A) !Quota {
    const doc = try q.send(c, a, .GetSendQuota, &.{});
    const result = try q.child(doc, "GetSendQuotaResult");
    return .{
        .max_24_hour_send = try std.fmt.parseFloat(f64, try q.required(a, result, "Max24HourSend")),
        .max_send_rate = try std.fmt.parseFloat(f64, try q.required(a, result, "MaxSendRate")),
        .sent_last_24_hours = try std.fmt.parseFloat(f64, try q.required(a, result, "SentLast24Hours")),
    };
}

test "SES template bodies accept text or HTML" {
    try validate(.{ .name = "demo", .text = "Hello" });
    try validate(.{ .name = "demo", .html = "<p>Hello</p>" });
    try std.testing.expectError(error.MissingTemplateBody, validate(.{ .name = "demo" }));
    try std.testing.expectError(error.MissingTemplateName, validate(.{ .name = "", .text = "example" }));
}
test "SES template pages accept 1 through 100" {
    try checkSize(1);
    try checkSize(100);
    try std.testing.expectError(error.InvalidPageSize, checkSize(0));
    try std.testing.expectError(error.InvalidPageSize, checkSize(101));
}

//! Request, describe, list and delete ACM certificates.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const S = []const u8;
const A = std.mem.Allocator;

pub const Tag = struct { Key: S, Value: ?S = null };
fn validateTags(tags: []const Tag) !void {
    if (tags.len == 0 or tags.len > 50) return error.InvalidTagCount;
    for (tags) |tag| {
        const length = try std.unicode.utf8CountCodepoints(tag.Key);
        if (length == 0 or length > 128) return error.InvalidTagKey;
    }
}
pub fn listTagsForCertificate(c: *Client, a: A, arn: S) ![]const Tag {
    return (try c.json(a, .ListTagsForCertificate, .{ .CertificateArn = arn }, struct { Tags: []const Tag = &.{} })).Tags;
}
pub fn addTagsToCertificate(c: *Client, a: A, arn: S, tags: []const Tag) !void {
    try validateTags(tags);
    return c.json(a, .AddTagsToCertificate, .{ .CertificateArn = arn, .Tags = tags }, void);
}
pub fn removeTagsFromCertificate(c: *Client, a: A, arn: S, tags: []const Tag) !void {
    try validateTags(tags);
    return c.json(a, .RemoveTagsFromCertificate, .{ .CertificateArn = arn, .Tags = tags }, void);
}
pub const RequestOptions = struct { DomainName: S, ValidationMethod: S = "DNS", SubjectAlternativeNames: ?[]const S = null, IdempotencyToken: ?S = null };
pub const ResourceRecord = struct { Name: S, Type: S, Value: S };
pub const Validation = struct { DomainName: S, ValidationStatus: ?S = null, ResourceRecord: ?ResourceRecord = null };
pub const Certificate = struct { CertificateArn: S, DomainName: S, Status: ?S = null, DomainValidationOptions: ?[]const Validation = null, NotAfter: ?f64 = null };
pub const ListOptions = struct {
    MaxItems: ?u32 = null,
    NextToken: ?S = null,
    CertificateStatuses: ?[]const S = null,
    fn validate(self: ListOptions) !void {
        const size = self.MaxItems orelse return;
        if (size == 0 or size > 1000) return error.InvalidLimit;
    }
};
pub const Page = struct { CertificateSummaryList: []const Certificate = &.{}, NextToken: ?S = null };
test "ACM certificate page size accepts 1 through 1000" {
    try (ListOptions{ .MaxItems = 1 }).validate();
    try (ListOptions{ .MaxItems = 1000 }).validate();
    try std.testing.expectError(error.InvalidLimit, (ListOptions{ .MaxItems = 0 }).validate());
    try std.testing.expectError(error.InvalidLimit, (ListOptions{ .MaxItems = 1001 }).validate());
}

pub fn requestCertificate(c: *Client, a: A, options: RequestOptions) !S {
    const r = try c.json(a, .RequestCertificate, options, struct { CertificateArn: S });
    return r.CertificateArn;
}

pub fn describeCertificate(c: *Client, a: A, arn: S) !Certificate {
    const r = try c.json(a, .DescribeCertificate, .{ .CertificateArn = arn }, struct { Certificate: Certificate });
    return r.Certificate;
}

pub fn listCertificates(c: *Client, a: A, options: ListOptions) !Page {
    try options.validate();
    const page = try c.json(a, .ListCertificates, options, Page);
    if (page.NextToken) |next| if (next.len == 0 or std.mem.eql(u8, next, options.NextToken orelse "")) return error.InvalidNextToken;
    return page;
}

pub fn deleteCertificate(c: *Client, a: A, arn: S) !void {
    return c.json(a, .DeleteCertificate, .{ .CertificateArn = arn }, void);
}

test "ACM tag lists accept one through fifty tags" {
    const tags: [51]Tag = @splat(.{ .Key = "team" });
    try validateTags(tags[0..50]);
    try std.testing.expectError(error.InvalidTagCount, validateTags(&tags));
    try std.testing.expectError(error.InvalidTagCount, validateTags(&.{}));
    try std.testing.expectError(error.InvalidTagKey, validateTags(&.{.{ .Key = "" }}));
}

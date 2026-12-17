//! List services and inspect applied and default service quotas.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const S = []const u8;
const A = std.mem.Allocator;

pub const ListOptions = struct { NextToken: ?S = null, MaxResults: ?u32 = null };
pub const Services = struct { Services: []const struct { ServiceCode: S, ServiceName: S }, NextToken: ?S = null };
pub const QuotaOptions = struct { ServiceCode: S, NextToken: ?S = null, MaxResults: ?u32 = null };
pub const Key = struct { ServiceCode: S, QuotaCode: S };
pub const Quota = struct { ServiceCode: S, QuotaCode: S, QuotaName: S, Value: ?f64 = null, Unit: ?S = null, Adjustable: ?bool = null, GlobalQuota: ?bool = null, QuotaArn: ?S = null };
const Response = struct { Quota: Quota };
pub const Page = struct { Quotas: []const Quota, NextToken: ?S = null };
fn validate(limit: ?u32) !void {
    if (limit) |size| if (size == 0 or size > 100) return error.InvalidLimit;
}
test "Service Quotas page size accepts 1 through 100" {
    try validate(null);
    try validate(1);
    try validate(100);
    try std.testing.expectError(error.InvalidLimit, validate(0));
    try std.testing.expectError(error.InvalidLimit, validate(101));
}

pub fn listServices(c: *Client, a: A, options: ListOptions) !Services {
    try validate(options.MaxResults);
    return c.json(a, .ListServices, options, Services);
}

pub fn listServiceQuotas(c: *Client, a: A, options: QuotaOptions) !Page {
    try validate(options.MaxResults);
    return c.json(a, .ListServiceQuotas, options, Page);
}

pub fn listAWSDefaultServiceQuotas(c: *Client, a: A, options: QuotaOptions) !Page {
    try validate(options.MaxResults);
    return c.json(a, .ListAWSDefaultServiceQuotas, options, Page);
}

pub fn getServiceQuota(c: *Client, a: A, key: Key) !Quota {
    const r = try c.json(a, .GetServiceQuota, key, Response);
    return r.Quota;
}

pub fn getAWSDefaultServiceQuota(c: *Client, a: A, key: Key) !Quota {
    const r = try c.json(a, .GetAWSDefaultServiceQuota, key, Response);
    return r.Quota;
}

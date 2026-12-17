//! Query services, attribute values and filtered price list JSON using a Pricing region such as us-east-1.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const S = []const u8;
const A = std.mem.Allocator;

pub const ServiceOptions = struct { ServiceCode: ?S = null, MaxResults: ?u32 = null, NextToken: ?S = null };
pub const Services = struct { Services: []const struct { ServiceCode: S, AttributeNames: []const S }, NextToken: ?S = null, FormatVersion: ?S = null };
pub const AttributeOptions = struct { ServiceCode: S, AttributeName: S, MaxResults: ?u32 = null, NextToken: ?S = null };
pub const Attributes = struct { AttributeValues: []const struct { Value: S }, NextToken: ?S = null };
pub const Filter = struct { Type: S = "TERM_MATCH", Field: S, Value: S };
pub const ProductOptions = struct { ServiceCode: S, Filters: ?[]const Filter = null, MaxResults: ?u32 = null, NextToken: ?S = null };
/// Each PriceList entry is a separate JSON document. Prices retain their original decimal strings.
pub const Products = struct { PriceList: []const S, FormatVersion: ?S = null, NextToken: ?S = null };
fn validate(limit: ?u32, maximum: u32) !void {
    if (limit) |size| if (size == 0 or size > maximum) return error.InvalidLimit;
}
test "Pricing page limits differ for attributes and products" {
    try validate(100, 100);
    try validate(10000, 10000);
    try std.testing.expectError(error.InvalidLimit, validate(0, 100));
    try std.testing.expectError(error.InvalidLimit, validate(101, 100));
    try std.testing.expectError(error.InvalidLimit, validate(10001, 10000));
}

pub fn describeServices(c: *Client, a: A, options: ServiceOptions) !Services {
    try validate(options.MaxResults, 100);
    return c.json(a, .DescribeServices, options, Services);
}

pub fn getAttributeValues(c: *Client, a: A, options: AttributeOptions) !Attributes {
    try validate(options.MaxResults, 10000);
    return c.json(a, .GetAttributeValues, options, Attributes);
}

pub fn getProducts(c: *Client, a: A, options: ProductOptions) !Products {
    try validate(options.MaxResults, 100);
    if (options.Filters) |filters| if (filters.len > 50) return error.TooManyFilters;
    return c.json(a, .GetProducts, options, Products);
}

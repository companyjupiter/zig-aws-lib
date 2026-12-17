//! Create S3 target endpoints, list and delete endpoints and inspect replication instances and tasks.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const S = []const u8;
const A = std.mem.Allocator;

pub const S3Settings = struct { BucketName: S, ServiceAccessRoleArn: S, BucketFolder: ?S = null, DataFormat: ?S = null };
pub const Endpoint = struct { EndpointIdentifier: S, EndpointArn: S, EngineName: S, EndpointType: S, Status: ?S = null };
const Response = struct { Endpoint: Endpoint };
pub const Endpoints = struct { Endpoints: []const Endpoint, Marker: ?S = null };
pub const Instance = struct { ReplicationInstanceIdentifier: S, ReplicationInstanceArn: S, ReplicationInstanceStatus: ?S = null };
pub const Instances = struct { ReplicationInstances: []const Instance, Marker: ?S = null };
pub const Task = struct { ReplicationTaskIdentifier: S, ReplicationTaskArn: S, Status: ?S = null, MigrationType: ?S = null };
pub const Tasks = struct { ReplicationTasks: []const Task, Marker: ?S = null };
pub const Filter = struct { Name: S, Values: []const S };
pub const Options = struct {
    Filters: ?[]const Filter = null,
    MaxRecords: ?u32 = null,
    Marker: ?S = null,
    fn validate(self: Options) !void {
        if (self.Filters) |filters| for (filters) |filter| {
            if (filter.Name.len == 0 or filter.Values.len == 0) return error.InvalidFilter;
        };
    }
};
test "DMS filters require names and values" {
    const valid = Filter{ .Name = "endpoint-id", .Values = &.{"demo"} };
    try (Options{ .Filters = &.{valid} }).validate();
    try std.testing.expectError(error.InvalidFilter, (Options{ .Filters = &.{ valid, .{ .Name = "engine-name", .Values = &.{} } } }).validate());
    try std.testing.expectError(error.InvalidFilter, (Options{ .Filters = &.{.{ .Name = "", .Values = &.{"demo"} }} }).validate());
}

pub fn createEndpoint(c: *Client, a: A, id: S, settings: S3Settings) !Endpoint {
    const r = try c.json(a, .CreateEndpoint, .{ .EndpointIdentifier = id, .EndpointType = "target", .EngineName = "s3", .S3Settings = settings }, Response);
    return r.Endpoint;
}

pub fn describeEndpoints(c: *Client, a: A, options: Options) !Endpoints {
    try options.validate();
    return c.json(a, .DescribeEndpoints, options, Endpoints);
}

pub fn deleteEndpoint(c: *Client, a: A, arn: S) !Endpoint {
    const r = try c.json(a, .DeleteEndpoint, .{ .EndpointArn = arn }, Response);
    return r.Endpoint;
}

pub fn describeReplicationInstances(c: *Client, a: A, options: Options) !Instances {
    try options.validate();
    return c.json(a, .DescribeReplicationInstances, options, Instances);
}

pub fn describeReplicationTasks(c: *Client, a: A, options: Options) !Tasks {
    try options.validate();
    return c.json(a, .DescribeReplicationTasks, options, Tasks);
}

//! Put, describe and delete AWS Config managed rules.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const S = []const u8;
const A = std.mem.Allocator;

pub const Recorder = struct { name: S, roleARN: ?S = null, recordingGroup: ?struct { allSupported: ?bool = null, includeGlobalResourceTypes: ?bool = null } = null };
pub const RecorderStatus = struct { name: S, recording: bool, lastStatus: ?S = null, lastErrorCode: ?S = null };
pub const Channel = struct { name: S, s3BucketName: S, s3KeyPrefix: ?S = null, snsTopicARN: ?S = null };
fn validateNames(names: ?[]const S) !void {
    if (names) |items| for (items) |name| {
        const length = try std.unicode.utf8CountCodepoints(name);
        if (length == 0 or length > 256) return error.InvalidConfigName;
    };
}
pub fn describeConfigurationRecorders(c: *Client, a: A, names: ?[]const S) ![]const Recorder {
    try validateNames(names);
    return (try c.json(a, .DescribeConfigurationRecorders, .{ .ConfigurationRecorderNames = names }, struct { ConfigurationRecorders: []const Recorder = &.{} })).ConfigurationRecorders;
}
pub fn describeConfigurationRecorderStatus(c: *Client, a: A, names: ?[]const S) ![]const RecorderStatus {
    try validateNames(names);
    return (try c.json(a, .DescribeConfigurationRecorderStatus, .{ .ConfigurationRecorderNames = names }, struct { ConfigurationRecordersStatus: []const RecorderStatus = &.{} })).ConfigurationRecordersStatus;
}
pub fn describeDeliveryChannels(c: *Client, a: A, names: ?[]const S) ![]const Channel {
    try validateNames(names);
    return (try c.json(a, .DescribeDeliveryChannels, .{ .DeliveryChannelNames = names }, struct { DeliveryChannels: []const Channel = &.{} })).DeliveryChannels;
}

pub const ManagedRule = struct { ConfigRuleName: S, Source: struct { Owner: S = "AWS", SourceIdentifier: S }, Description: ?S = null, InputParameters: ?S = null };
pub const Rule = struct { ConfigRuleName: S, ConfigRuleArn: ?S = null, ConfigRuleId: ?S = null, ConfigRuleState: ?S = null, Description: ?S = null, Source: struct { Owner: S, SourceIdentifier: ?S = null } };
pub const Page = struct { ConfigRules: []const Rule, NextToken: ?S = null };
pub const DescribeOptions = struct {
    ConfigRuleNames: ?[]const S = null,
    NextToken: ?S = null,
    fn validate(self: DescribeOptions) !void {
        if (self.ConfigRuleNames) |names| if (names.len > 25) return error.TooManyRuleNames;
    }
};
test "Config rule filter accepts at most 25 names" {
    const names: [26]S = @splat("demo");
    try (DescribeOptions{}).validate();
    try (DescribeOptions{ .ConfigRuleNames = names[0..25] }).validate();
    try std.testing.expectError(error.TooManyRuleNames, (DescribeOptions{ .ConfigRuleNames = &names }).validate());
}

pub fn putConfigRule(c: *Client, a: A, rule: ManagedRule) !void {
    return c.json(a, .PutConfigRule, .{ .ConfigRule = rule }, void);
}

pub fn describeConfigRules(c: *Client, a: A, options: DescribeOptions) !Page {
    try options.validate();
    return c.json(a, .DescribeConfigRules, options, Page);
}

pub fn deleteConfigRule(c: *Client, a: A, name: S) !void {
    return c.json(a, .DeleteConfigRule, .{ .ConfigRuleName = name }, void);
}

test "Config recorder and channel names allow 256 characters" {
    const name: [257]u8 = @splat('a');
    try validateNames(null);
    try validateNames(&.{name[0..256]});
    try std.testing.expectError(error.InvalidConfigName, validateNames(&.{&name}));
    try std.testing.expectError(error.InvalidConfigName, validateNames(&.{ "ok", "" }));
}

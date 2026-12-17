//! List pipelines and manage custom action types.
const std = @import("std");
const Client = @import("../../core/client.zig").Client;
const S = []const u8;
const A = std.mem.Allocator;

pub const Artifacts = struct {
    minimumCount: u32,
    maximumCount: u32,
    fn validate(self: Artifacts) !void {
        if (self.minimumCount > self.maximumCount or self.maximumCount > 5) return error.InvalidArtifactRange;
    }
};
pub const CreateOptions = struct { category: S, provider: S, version: S, inputArtifactDetails: Artifacts, outputArtifactDetails: Artifacts };
pub const CustomActionId = struct { category: S, provider: S, version: S };
pub const ActionType = struct { id: struct { category: S, owner: S, provider: S, version: S }, inputArtifactDetails: Artifacts, outputArtifactDetails: Artifacts };
pub const Actions = struct { actionTypes: []const ActionType, nextToken: ?S = null };
pub const ActionOptions = struct { actionOwnerFilter: ?S = null, nextToken: ?S = null, regionFilter: ?S = null };
pub const Pipeline = struct { name: S, version: ?u32 = null, pipelineType: ?S = null, executionMode: ?S = null };
pub const Page = struct { pipelines: []const Pipeline, nextToken: ?S = null };
pub const ListOptions = struct { maxResults: ?u32 = null, nextToken: ?S = null };
test "CodePipeline artifact range allows fixed counts and checks both bounds" {
    try (Artifacts{ .minimumCount = 1, .maximumCount = 1 }).validate();
    try (Artifacts{ .minimumCount = 0, .maximumCount = 5 }).validate();
    try std.testing.expectError(error.InvalidArtifactRange, (Artifacts{ .minimumCount = 2, .maximumCount = 1 }).validate());
    try std.testing.expectError(error.InvalidArtifactRange, (Artifacts{ .minimumCount = 0, .maximumCount = 6 }).validate());
}

pub fn createCustomActionType(c: *Client, a: A, input: CreateOptions) !ActionType {
    try input.inputArtifactDetails.validate();
    try input.outputArtifactDetails.validate();
    const r = try c.json(a, .CreateCustomActionType, input, struct { actionType: ActionType });
    return r.actionType;
}

pub fn listActionTypes(c: *Client, a: A, options: ActionOptions) !Actions {
    return c.json(a, .ListActionTypes, options, Actions);
}

pub fn deleteCustomActionType(c: *Client, a: A, id: CustomActionId) !void {
    return c.json(a, .DeleteCustomActionType, id, void);
}

pub fn listPipelines(c: *Client, a: A, options: ListOptions) !Page {
    return c.json(a, .ListPipelines, options, Page);
}

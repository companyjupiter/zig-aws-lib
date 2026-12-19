//! Static AWS shared profiles. File contents never leave the caller's allocator.
const std = @import("std");
const auth = @import("credentials.zig");
const S = []const u8;
const A = std.mem.Allocator;
const Map = std.process.Environ.Map;
const Dir = std.Io.Dir;

pub const Options = struct {
    env: *const Map,
    dir: Dir = .cwd(),
    name: ?S = null,
    region: ?S = null,
    config_path: ?S = null,
    credentials_path: ?S = null,
};

/// Owns the selected region and key strings. Deinit after clients using config().
pub const Profile = struct {
    arena: std.heap.ArenaAllocator,
    region: S,
    credentials: auth.Credentials,

    pub fn config(self: *const Profile) auth.Config {
        return .{ .region = self.region, .credentials = self.credentials };
    }
    pub fn deinit(self: *Profile) void {
        self.arena.deinit();
        self.* = undefined;
    }

    pub fn load(gpa: A, io: std.Io, options: Options) !Profile {
        var scratch = std.heap.ArenaAllocator.init(gpa);
        defer scratch.deinit();
        const tmp = scratch.allocator();
        const env = options.env;
        const name = options.name orelse env.get("AWS_PROFILE") orelse "default";
        if (name.len == 0) return error.InvalidProfile;
        const home = env.get("HOME") orelse env.get("USERPROFILE");
        const cfg = try read(tmp, io, options.dir, options.config_path orelse env.get("AWS_CONFIG_FILE"), home, "config");
        const shared = try read(tmp, io, options.dir, options.credentials_path orelse env.get("AWS_SHARED_CREDENTIALS_FILE"), home, "credentials");
        const section = if (std.mem.eql(u8, name, "default")) name else try std.mem.concat(tmp, u8, &.{ "profile ", name });
        const settings = try parse(tmp, cfg, section);
        const keys = try parse(tmp, shared, name);
        if (!settings.found and !keys.found) return error.ProfileNotFound;
        const region = options.region orelse env.get("AWS_REGION") orelse env.get("AWS_DEFAULT_REGION") orelse settings.region orelse keys.region orelse return error.MissingRegion;
        const source = if (keys.id != null or keys.secret != null or keys.token != null) keys else settings;
        if (source.id == null and source.secret == null and source.token == null) return error.MissingCredentials;
        const values = auth.Credentials{ .access_key = source.id orelse return error.InvalidCredentials, .secret = source.secret orelse return error.InvalidCredentials, .session_token = source.token orelse "" };
        try values.validate();
        var storage = std.heap.ArenaAllocator.init(gpa);
        errdefer storage.deinit();
        const a = storage.allocator();
        return .{ .region = try a.dupe(u8, region), .credentials = .{ .access_key = try a.dupe(u8, values.access_key), .secret = try a.dupe(u8, values.secret), .session_token = try a.dupe(u8, values.session_token) }, .arena = storage };
    }
};
fn read(a: A, io: std.Io, dir: Dir, path: ?S, home: ?S, file: S) !S {
    const resolved = path orelse try std.fs.path.join(a, &.{ home orelse return "", ".aws", file });
    return dir.readFileAlloc(io, resolved, a, .limited(1024 * 1024)) catch |err| switch (err) {
        error.FileNotFound => "",
        else => return err,
    };
}
const Fields = struct { found: bool = false, id: ?S = null, secret: ?S = null, token: ?S = null, region: ?S = null };
fn parse(a: A, bytes: S, section: S) !Fields {
    var result = Fields{};
    var active = false;
    var seen: std.StringHashMapUnmanaged(void) = .empty;
    defer seen.deinit(a);
    var lines = std.mem.splitScalar(u8, bytes, '\n');
    while (lines.next()) |raw| {
        const line = std.mem.trim(u8, raw, " \t\r");
        if (line.len == 0 or line[0] == '#' or line[0] == ';') continue;
        if (line[0] == '[') {
            if (line.len < 3 or line[line.len - 1] != ']') return error.InvalidProfile;
            active = std.mem.eql(u8, line[1 .. line.len - 1], section);
            if (active and result.found) return error.DuplicateSection;
            if (active) result.found = true;
            continue;
        }
        if (!active) continue;
        const split = std.mem.indexOfScalar(u8, line, '=') orelse return error.InvalidProfile;
        const key = try std.ascii.allocLowerString(a, std.mem.trim(u8, line[0..split], " \t"));
        if (key.len == 0) return error.InvalidProfile;
        if ((try seen.getOrPut(a, key)).found_existing) return error.DuplicateProfileKey;
        const value = std.mem.trim(u8, line[split + 1 ..], " \t");
        if (std.mem.eql(u8, key, "credential_process")) return error.UnsupportedCredentialProcess;
        if (std.mem.eql(u8, key, "role_arn") or std.mem.startsWith(u8, key, "sso_")) return error.UnsupportedProfile;
        if (std.mem.eql(u8, key, "region")) result.region = value;
        if (std.mem.eql(u8, key, "aws_access_key_id")) result.id = value;
        if (std.mem.eql(u8, key, "aws_secret_access_key")) result.secret = value;
        if (std.mem.eql(u8, key, "aws_session_token")) result.token = value;
    }
    return result;
}

test "Static profiles reject ambiguous settings and external commands" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    try std.testing.expectError(error.DuplicateProfileKey, parse(a, "[default]\nregion=a\nRegion=b", "default"));
    try std.testing.expectError(error.InvalidProfile, parse(a, "[default", "default"));
    try std.testing.expectError(error.DuplicateSection, parse(a, "[default]\n[default]", "default"));
    try std.testing.expectError(error.UnsupportedCredentialProcess, parse(a, "[default]\ncredential_process=never", "default"));
}

test "Shared profiles own file data and honor region precedence" {
    const io = std.testing.io;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    var env = Map.init(std.testing.allocator);
    defer env.deinit();
    try env.put("AWS_CONFIG_FILE", "cfg");
    try env.put("AWS_SHARED_CREDENTIALS_FILE", "keys");
    const opts = Options{ .env = &env, .dir = tmp.dir };
    try std.testing.expectError(error.ProfileNotFound, Profile.load(std.testing.allocator, io, opts));
    try tmp.dir.writeFile(io, .{ .sub_path = "cfg", .data = "[default]\nregion=us-east-1\n[profile team]\nregion=us-west-2\n" });
    try tmp.dir.writeFile(io, .{ .sub_path = "keys", .data = "[default]\naws_access_key_id=A\naws_secret_access_key=fixture\n[team]\naws_access_key_id=B\naws_secret_access_key=fixture\naws_session_token=t==" });
    var fallback = try Profile.load(std.testing.allocator, io, opts);
    defer fallback.deinit();
    try std.testing.expectEqualStrings("us-east-1", fallback.region);
    try env.put("AWS_PROFILE", "team");
    try env.put("AWS_REGION", "ap-northeast-2");
    const Check = struct {
        fn load(a: A, options: Options) !void {
            var profile = try Profile.load(a, std.testing.io, options);
            defer profile.deinit();
            try std.testing.expectEqualStrings("ap-northeast-2", profile.region);
            try std.testing.expectEqualStrings("B", profile.credentials.access_key);
            try std.testing.expectEqualStrings("t==", profile.credentials.session_token);
        }
    };
    try std.testing.checkAllAllocationFailures(std.testing.allocator, Check.load, .{opts});
}

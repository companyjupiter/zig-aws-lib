//! Static AWS shared profiles. File contents never leave the caller's allocator.
const std = @import("std");
const auth = @import("credentials.zig");
const S = []const u8;
const A = std.mem.Allocator;
const Map = std.process.Environ.Map;
const Dir = std.Io.Dir;
const windows = @import("builtin").os.tag == .windows;

/// The current directory, as a field default. Windows only knows it at run time,
/// so the default there is an invalid handle that `opened` replaces.
pub const current: Dir = if (windows) .{ .handle = std.os.windows.INVALID_HANDLE_VALUE } else .cwd();
pub fn opened(dir: Dir) Dir {
    return if (windows and dir.handle == current.handle) .cwd() else dir;
}

pub const Options = struct {
    env: *const Map,
    /// Where relative paths start. The default is the current directory.
    dir: Dir = current,
    name: ?S = null,
    region: ?S = null,
    config_path: ?S = null,
    credentials_path: ?S = null,
};

/// Owns the selected region, keys and environment. Deinit after clients using config().
pub const Profile = struct {
    arena: std.heap.ArenaAllocator,
    region: S,
    credentials: auth.Credentials,
    /// A copy of the environment given to `load`, plus the profile's endpoints as variables such as AWS_ENDPOINT_URL_S3.
    env: ?*const Map = null,

    pub fn config(self: *const Profile) auth.Config {
        return .{ .region = self.region, .credentials = self.credentials, .env = self.env };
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
        if (settings.role != null or keys.role != null or settings.web != null or keys.web != null) return error.UnsupportedProfile;
        if (!settings.found and !keys.found) return error.ProfileNotFound;
        const region = options.region orelse env.get("AWS_REGION") orelse env.get("AWS_DEFAULT_REGION") orelse settings.region orelse keys.region orelse return error.MissingRegion;
        const source = if (keys.id != null or keys.secret != null or keys.token != null) keys else settings;
        if (source.id == null and source.secret == null and source.token == null) return error.MissingCredentials;
        const values = auth.Credentials{ .access_key = source.id orelse return error.InvalidCredentials, .secret = source.secret orelse return error.InvalidCredentials, .session_token = source.token orelse "" };
        try values.validate();
        var storage = std.heap.ArenaAllocator.init(gpa);
        errdefer storage.deinit();
        const a = storage.allocator();
        const vars = try a.create(Map);
        vars.* = try env.clone(a);
        try addEndpoints(vars, tmp, cfg, settings);
        return .{ .env = vars, .region = try a.dupe(u8, region), .credentials = .{ .access_key = try a.dupe(u8, values.access_key), .secret = try a.dupe(u8, values.secret), .session_token = try a.dupe(u8, values.session_token) }, .arena = storage };
    }
};
pub fn read(a: A, io: std.Io, dir: Dir, path: ?S, home: ?S, file: S) !S {
    const resolved = path orelse try std.fs.path.join(a, &.{ home orelse return "", ".aws", file });
    return opened(dir).readFileAlloc(io, resolved, a, .limited(1024 * 1024)) catch |err| switch (err) {
        error.FileNotFound => "",
        else => return err,
    };
}
/// Adds the endpoints in the config file as variables. Those in the environment come first, even AWS_ENDPOINT_URL before a service's endpoint in the file.
fn addEndpoints(vars: *Map, a: A, cfg: S, settings: Fields) !void {
    if (!isSet(vars, "AWS_IGNORE_CONFIGURED_ENDPOINT_URLS")) {
        if (settings.ignore_endpoints) |value| try vars.put("AWS_IGNORE_CONFIGURED_ENDPOINT_URLS", value);
    }
    const ignore = vars.get("AWS_IGNORE_CONFIGURED_ENDPOINT_URLS") orelse "";
    if (std.ascii.eqlIgnoreCase(ignore, "true") or isSet(vars, "AWS_ENDPOINT_URL")) return;
    if (settings.services) |name| {
        var entries = Entries.init(cfg, try std.mem.concat(a, u8, &.{ "services ", name }));
        while (try entries.next(a)) |entry| {
            const service = entry.parent orelse continue;
            if (!std.mem.eql(u8, entry.key, "endpoint_url")) continue;
            const variable = try std.mem.concat(a, u8, &.{ "AWS_ENDPOINT_URL_", try std.ascii.allocUpperString(a, service) });
            if (!Map.validateKeyForPut(variable)) return error.InvalidProfile;
            if (!isSet(vars, variable)) try vars.put(variable, entry.value);
        }
        if (!entries.found) return error.InvalidProfile;
    }
    if (settings.endpoint) |url| try vars.put("AWS_ENDPOINT_URL", url);
}
fn isSet(vars: *const Map, name: S) bool {
    return if (vars.get(name)) |value| value.len > 0 else false;
}
/// The settings in one section of a file, with lowercase keys.
const Entries = struct {
    const Entry = struct { key: S, value: S, parent: ?S };
    lines: std.mem.SplitIterator(u8, .scalar),
    section: S,
    active: bool = false,
    found: bool = false,
    indent: usize = 0,
    /// The last setting if it had no value. Lines indented below it belong to it, as under "s3 =".
    open: ?S = null,
    seen: std.StringHashMapUnmanaged(void) = .empty,

    fn init(bytes: S, section: S) Entries {
        return .{ .lines = std.mem.splitScalar(u8, bytes, '\n'), .section = section };
    }
    /// `a` keeps the keys and must be an arena.
    fn next(self: *Entries, a: A) !?Entry {
        while (self.lines.next()) |raw| {
            const line = std.mem.trim(u8, raw, " \t\r");
            if (line.len == 0 or line[0] == '#' or line[0] == ';') continue;
            if (line[0] == '[') {
                if (line.len < 3 or line[line.len - 1] != ']') return error.InvalidProfile;
                self.active = std.mem.eql(u8, line[1 .. line.len - 1], self.section);
                if (self.active and self.found) return error.DuplicateSection;
                if (self.active) self.found = true;
                self.open = null;
                continue;
            }
            if (!self.active) continue;
            const split = std.mem.indexOfScalar(u8, line, '=') orelse return error.InvalidProfile;
            const key = try std.ascii.allocLowerString(a, std.mem.trim(u8, line[0..split], " \t"));
            if (key.len == 0) return error.InvalidProfile;
            const value = std.mem.trim(u8, line[split + 1 ..], " \t");
            const indent = std.mem.indexOfNone(u8, raw, " \t").?;
            const parent = if (indent > self.indent) self.open else null;
            if (parent == null) {
                self.indent = indent;
                self.open = if (value.len == 0) key else null;
            }
            const path = if (parent) |name| try std.mem.concat(a, u8, &.{ name, "\n", key }) else key;
            if ((try self.seen.getOrPut(a, path)).found_existing) return error.DuplicateProfileKey;
            return .{ .key = key, .value = value, .parent = parent };
        }
        return null;
    }
};
const Fields = struct { endpoint: ?S = null, services: ?S = null, ignore_endpoints: ?S = null, sso_session: ?S = null, sso_account_id: ?S = null, sso_role_name: ?S = null, sso_region: ?S = null, sso_start_url: ?S = null, role: ?S = null, source: ?S = null, session: ?S = null, web: ?S = null, external: ?S = null, found: bool = false, id: ?S = null, secret: ?S = null, token: ?S = null, region: ?S = null };
fn parse(a: A, bytes: S, section: S) !Fields {
    return parseSection(a, bytes, section, false);
}
pub fn parseSection(a: A, bytes: S, section: S, comptime sso: bool) !Fields {
    var result = Fields{};
    var entries = Entries.init(bytes, section);
    while (try entries.next(a)) |entry| {
        if (entry.parent != null) continue;
        const key = entry.key;
        const value = entry.value;
        if (std.mem.eql(u8, key, "credential_process")) return error.UnsupportedCredentialProcess;
        if (std.mem.eql(u8, key, "role_arn")) result.role = value;
        if (std.mem.eql(u8, key, "source_profile")) result.source = value;
        if (std.mem.eql(u8, key, "role_session_name")) result.session = value;
        if (std.mem.eql(u8, key, "web_identity_token_file")) result.web = value;
        if (std.mem.eql(u8, key, "external_id")) result.external = value;
        if (sso and std.mem.startsWith(u8, key, "sso_")) {
            inline for (.{ "sso_session", "sso_account_id", "sso_role_name", "sso_region", "sso_start_url" }) |field| {
                if (std.mem.eql(u8, key, field)) @field(result, field) = value;
            }
            continue;
        }
        if (std.mem.eql(u8, key, "mfa_serial") or std.mem.eql(u8, key, "credential_source") or std.mem.startsWith(u8, key, "sso_")) return error.UnsupportedProfile;
        if (std.mem.eql(u8, key, "region")) result.region = value;
        if (std.mem.eql(u8, key, "aws_access_key_id")) result.id = value;
        if (std.mem.eql(u8, key, "aws_secret_access_key")) result.secret = value;
        if (std.mem.eql(u8, key, "aws_session_token")) result.token = value;
        if (std.mem.eql(u8, key, "endpoint_url")) result.endpoint = value;
        if (std.mem.eql(u8, key, "services")) result.services = value;
        if (std.mem.eql(u8, key, "ignore_configured_endpoint_urls")) result.ignore_endpoints = value;
    }
    result.found = entries.found;
    return result;
}

const sts = @import("../services/sts/root.zig");
const Client = @import("client.zig").Client;
/// Use a dedicated STS client (not the client consuming this provider).
/// Keys are borrowed until the next resolution or deinit. Wrap in CredentialCache for reuse.
pub const RoleProvider = struct {
    client: *Client,
    options: Options,
    arena: std.heap.ArenaAllocator,
    pub fn init(client: *Client, options: Options) RoleProvider {
        return .{ .client = client, .options = options, .arena = std.heap.ArenaAllocator.init(client.http.allocator) };
    }
    pub fn deinit(self: *RoleProvider) void {
        self.arena.deinit();
        self.* = undefined;
    }
    pub fn provider(self: *RoleProvider) auth.Provider {
        return .{ .context = self, .resolve = resolve };
    }
    fn web(self: *RoleProvider, a: A, role: sts.Role, path: S) !auth.Credentials {
        const bytes = try opened(self.options.dir).readFileAlloc(self.client.http.io, path, a, .limited(20003));
        defer std.crypto.secureZero(u8, bytes);
        return sts.assumeRoleWithWebIdentity(self.client, a, role, std.mem.trim(u8, bytes, "\r\n"));
    }
    fn resolve(ctx: *anyopaque, _: std.Io, now: i64) anyerror!auth.Credentials {
        const self: *RoleProvider = @ptrCast(@alignCast(ctx));
        _ = self.arena.reset(.free_all);
        const a = self.arena.allocator();
        const keys = try self.load(a);
        if (keys.expiration_unix <= now) return error.ExpiredCredentials;
        return keys;
    }
    fn load(self: *RoleProvider, a: A) !auth.Credentials {
        const opts = self.options;
        const env = opts.env;
        if (opts.name == null) {
            if (env.get("AWS_WEB_IDENTITY_TOKEN_FILE")) |path| {
                return self.web(a, .{ .arn = env.get("AWS_ROLE_ARN") orelse return error.InvalidRole, .session_name = env.get("AWS_ROLE_SESSION_NAME") orelse "zig-session" }, path);
            }
        }
        const home = env.get("HOME") orelse env.get("USERPROFILE");
        const io = self.client.http.io;
        const cfg = try read(a, io, opts.dir, opts.config_path orelse env.get("AWS_CONFIG_FILE"), home, "config");
        const shared = try read(a, io, opts.dir, opts.credentials_path orelse env.get("AWS_SHARED_CREDENTIALS_FILE"), home, "credentials");
        var name = opts.name orelse env.get("AWS_PROFILE") orelse "default";
        var roles: [16]sts.Role = undefined;
        var depth: usize = 0;
        var seen: std.StringHashMapUnmanaged(void) = .empty;
        var result: auth.Credentials = undefined;
        while (true) {
            if ((try seen.getOrPut(a, name)).found_existing) return error.RoleCycle;
            const section = if (std.mem.eql(u8, name, "default")) name else try std.mem.concat(a, u8, &.{ "profile ", name });
            const entry = try parse(a, cfg, section);
            const arn = entry.role orelse {
                if (depth == 0) return error.MissingCredentials;
                const keys = try parse(a, shared, name);
                const base = if (keys.id != null or keys.secret != null or keys.token != null) keys else entry;
                result = .{ .access_key = base.id orelse return error.InvalidCredentials, .secret = base.secret orelse return error.InvalidCredentials, .session_token = base.token orelse "" };
                try result.validate();
                break;
            };
            const role = sts.Role{ .arn = arn, .session_name = entry.session orelse "zig-session", .external_id = entry.external };
            if (entry.web) |path| {
                if (entry.source != null) return error.InvalidProfile;
                result = try self.web(a, role, path);
                break;
            }
            if (depth == roles.len) return error.RoleDepthExceeded;
            roles[depth] = role;
            depth += 1;
            name = entry.source orelse return error.InvalidProfile;
        }
        const previous = self.client.credentials;
        defer self.client.credentials = previous;
        while (depth != 0) {
            depth -= 1;
            self.client.credentials = result;
            result = try sts.assumeRole(self.client, a, roles[depth]);
        }
        return result;
    }
};
test "STS role profile cycles stop before any transport" {
    const io = std.testing.io;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    try tmp.dir.writeFile(io, .{ .sub_path = "cfg", .data = "[profile a]\nrole_arn=first\nsource_profile=b\n[profile b]\nrole_arn=second\nsource_profile=a\n" });
    var env = Map.init(std.testing.allocator);
    defer env.deinit();
    var c = try Client.init(std.testing.allocator, io, "us-east-1");
    defer c.deinit();
    var source = RoleProvider.init(&c, .{ .dir = tmp.dir, .env = &env, .name = "a", .config_path = "cfg" });
    defer source.deinit();
    const p = source.provider();
    try std.testing.expectError(error.RoleCycle, p.resolve(p.context, io, 0));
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

test "Profile endpoints follow the environment, then the service, then the profile" {
    const io = std.testing.io;
    const gpa = std.testing.allocator;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    try tmp.dir.writeFile(io, .{ .sub_path = "cfg", .data =
        \\[default]
        \\region = us-east-1
        \\aws_access_key_id = A
        \\aws_secret_access_key = fixture
        \\endpoint_url = http://profile
        \\services = local
        \\s3 =
        \\  endpoint_url = http://not-a-profile-setting
        \\  region = us-west-2
        \\[services local]
        \\s3 =
        \\  # A comment
        \\  endpoint_url = http://s3
        \\bedrock_runtime =
        \\    endpoint_url = http://bedrock
        \\sts =
        \\  endpoint_url =
        \\endpoint_url = http://no-service
        \\[profile off]
        \\region = us-east-1
        \\aws_access_key_id = A
        \\aws_secret_access_key = fixture
        \\endpoint_url = http://profile
        \\ignore_configured_endpoint_urls = true
        \\[profile lost]
        \\region = us-east-1
        \\aws_access_key_id = A
        \\aws_secret_access_key = fixture
        \\services = missing
    });
    var env = Map.init(gpa);
    defer env.deinit();
    const Check = struct {
        fn load(a: A, dir: Dir, vars: *const Map, name: S, s3: ?S, bedrock: ?S, sts_url: ?S) !void {
            var profile = try Profile.load(a, std.testing.io, .{ .dir = dir, .env = vars, .name = name, .config_path = "cfg", .credentials_path = "none" });
            defer profile.deinit();
            var c = try Client.initConfigured(a, std.testing.io, profile.config());
            defer c.deinit();
            try std.testing.expectEqualStrings("us-east-1", c.region);
            try std.testing.expectEqualDeep(s3, c.endpointFor("S3"));
            try std.testing.expectEqualDeep(bedrock, c.endpointFor("BEDROCK_RUNTIME"));
            try std.testing.expectEqualDeep(sts_url, c.endpointFor("STS"));
        }
    };
    try std.testing.checkAllAllocationFailures(gpa, Check.load, .{ tmp.dir, &env, "default", "http://s3", "http://bedrock", "http://profile" });
    try Check.load(gpa, tmp.dir, &env, "off", null, null, null);
    try std.testing.expectError(error.InvalidProfile, Check.load(gpa, tmp.dir, &env, "lost", null, null, null));
    try env.put("AWS_ENDPOINT_URL_S3", "http://env-s3");
    try Check.load(gpa, tmp.dir, &env, "default", "http://env-s3", "http://bedrock", "http://profile");
    try env.put("AWS_IGNORE_CONFIGURED_ENDPOINT_URLS", "false");
    try Check.load(gpa, tmp.dir, &env, "off", "http://env-s3", "http://profile", "http://profile");
    try env.put("AWS_ENDPOINT_URL", "http://env");
    try Check.load(gpa, tmp.dir, &env, "default", "http://env-s3", "http://env", "http://env");
    try env.put("AWS_IGNORE_CONFIGURED_ENDPOINT_URLS", "true");
    try Check.load(gpa, tmp.dir, &env, "default", null, null, null);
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
    // Without `dir`, paths start at the current directory.
    var buffers: [2][64]u8 = undefined;
    var from_cwd = try Profile.load(std.testing.allocator, io, .{
        .env = &env,
        .config_path = try std.fmt.bufPrint(&buffers[0], ".zig-cache/tmp/{s}/cfg", .{tmp.sub_path}),
        .credentials_path = try std.fmt.bufPrint(&buffers[1], ".zig-cache/tmp/{s}/keys", .{tmp.sub_path}),
    });
    defer from_cwd.deinit();
    try std.testing.expectEqualStrings("us-east-1", from_cwd.region);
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

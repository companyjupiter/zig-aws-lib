//! Print the public API of the library, one tab-separated fact per line. api.py reads it.
const std = @import("std");
const aws = @import("aws");

// The body of a generic type can only be read from one of its instances.
const instances = struct {
    const Job = struct { id: []const u8, done: bool = false };
    pub const Pages = aws.Pages(aws.dynamodb.listTables, "ExclusiveStartTableName", "LastEvaluatedTableName");
    pub const TypedTable = aws.dynamodb.TypedTable(Job, .{ .partition_key = "id" });
};

pub fn main(init: std.process.Init) !void {
    var buffer: [4096]u8 = undefined;
    var stdout = std.Io.File.stdout().writer(init.io, &buffer);
    try visit(aws, &stdout.interface, false);
    try visit(instances, &stdout.interface, false);
    // The types of a typed call depend on its operation.
    inline for (comptime std.enums.values(aws.typed.Operation)) |op| {
        const Request, const Response = .{ aws.typed.Request(op), aws.typed.Response(op) };
        try stdout.interface.print("value\tapi.instances\trequest_{t}\t{s}\n", .{ op, @typeName(Request) });
        try stdout.interface.print("value\tapi.instances\tresponse_{t}\t{s}\n", .{ op, @typeName(Response) });
        try visit(Request, &stdout.interface, true);
        try visit(Response, &stdout.interface, false);
    }
    try stdout.interface.flush();
}

/// `input` marks types that callers build, where a new field needs a default.
fn visit(comptime T: type, out: *std.Io.Writer, comptime input: bool) std.Io.Writer.Error!void {
    const Visited = struct {
        // Without a use of `T`, all instances would share this value.
        const Self = T;
        const from_caller = input;
        var before = false;
    };
    if (Visited.before) return;
    Visited.before = true;
    switch (@typeInfo(T)) {
        .optional => |info| return visit(info.child, out, input),
        .pointer => |info| return visit(info.child, out, input),
        .array => |info| return visit(info.child, out, input),
        .error_union => |info| return visit(info.payload, out, input),
        .@"fn" => |info| {
            inline for (info.param_types) |param| if (param) |P| try visit(P, out, true);
            if (info.return_type) |R| try visit(R, out, false);
        },
        .@"struct" => |info| if (comptime own(T)) {
            if (input) try out.print("input\t{s}\n", .{@typeName(T)});
            inline for (info.field_names, info.field_types, info.field_attrs) |name, F, attrs| {
                try out.print("field\t{s}\t{s}\t{s}\t{s}\n", .{ @typeName(T), name, @typeName(F), if (attrs.default_value_ptr == null) "required" else "optional" });
                try visit(F, out, input);
            }
            try declarations(T, info.decl_names, out);
        },
        .@"union" => |info| if (comptime own(T)) {
            inline for (info.field_names, info.field_types) |name, F| {
                try out.print("tag\t{s}\t{s}\t{s}\n", .{ @typeName(T), name, @typeName(F) });
                try visit(F, out, input);
            }
            try declarations(T, info.decl_names, out);
        },
        .@"enum" => |info| if (comptime own(T)) {
            inline for (info.field_names) |name| try out.print("tag\t{s}\t{s}\t\n", .{ @typeName(T), name });
            try declarations(T, info.decl_names, out);
        },
        else => {},
    }
}

fn declarations(comptime T: type, comptime names: []const [:0]const u8, out: *std.Io.Writer) !void {
    inline for (names) |name| {
        const value = @field(T, name);
        if (@TypeOf(value) == type) {
            try out.print("type\t{s}\t{s}\t{s}\n", .{ @typeName(T), name, @typeName(value) });
            try visit(value, out, false);
        } else {
            try out.print("value\t{s}\t{s}\t{s}\n", .{ @typeName(T), name, @typeName(@TypeOf(value)) });
            try visit(@TypeOf(value), out, false);
        }
    }
}

/// Whether the library declares the type. Names from std start with other modules.
fn own(comptime T: type) bool {
    @setEvalBranchQuota(100_000);
    for ([_][]const u8{ "root", "core.", "services.", "protocol.", "api." }) |prefix|
        if (std.mem.startsWith(u8, @typeName(T), prefix)) return true;
    return false;
}

//! Bounded XML subset for AWS Query responses. Rejects DTDs and external entities.
const std = @import("std");

pub const Error = error{
    MalformedXml,
    UnexpectedEof,
    DoctypeForbidden,
    UnknownEntity,
    DepthExceeded,
    XmlLimitExceeded,
    MismatchedTag,
    DuplicateAttribute,
    InvalidName,
    MultipleRoots,
    NoRoot,
    OutOfMemory,
};

pub const max_depth: usize = 48;

pub const xml_ns_uri = "http://www.w3.org/XML/1998/namespace";
pub const xmlns_ns_uri = "http://www.w3.org/2000/xmlns/";

/// 한 요소에 선언된 네임스페이스(xmlns / xmlns:prefix).
pub const NsDecl = struct {
    prefix: []const u8, // "" = 기본 네임스페이스(xmlns="...")
    uri: []const u8,
};

pub const Attr = struct {
    prefix: []const u8, // "" = 미접두
    local: []const u8,
    ns_uri: []const u8, // 해석된 URI("" = 네임스페이스 없음; 미접두 속성은 항상 "")
    value: []const u8, // 엔티티 디코딩된 값
};

pub const Element = struct {
    prefix: []const u8,
    local: []const u8,
    ns_uri: []const u8, // 해석된 요소 네임스페이스("" = 없음)
    ns_decls: []const NsDecl, // 이 요소에 *선언된* xmlns 들(원래 순서)
    attrs: []const Attr, // 비-xmlns 속성(원래 순서)
    children: []const Node,

    /// 첫 번째 자식 요소 중 (ns_uri, local) 일치하는 것. 없으면 null.
    pub fn child(self: Element, ns: []const u8, local: []const u8) ?*const Element {
        for (self.children) |c| switch (c) {
            .element => |e| if (std.mem.eql(u8, e.ns_uri, ns) and std.mem.eql(u8, e.local, local)) return e,
            else => {},
        };
        return null;
    }

    /// (ns_uri, local) 일치 속성 값. 없으면 null.
    pub fn attr(self: Element, ns: []const u8, local: []const u8) ?[]const u8 {
        for (self.attrs) |a| {
            if (std.mem.eql(u8, a.local, local) and std.mem.eql(u8, a.ns_uri, ns)) return a.value;
        }
        return null;
    }

    /// 미접두 속성(네임스페이스 없음) 값.
    pub fn attrLocal(self: Element, local: []const u8) ?[]const u8 {
        return self.attr("", local);
    }

    /// 직접 자식 텍스트를 모두 이어붙인 슬라이스. 단일 텍스트면 그 슬라이스 그대로(무복사).
    pub fn text(self: Element, arena: std.mem.Allocator) ![]const u8 {
        var only: ?[]const u8 = null;
        var n: usize = 0;
        for (self.children) |c| switch (c) {
            .text => |t| {
                n += 1;
                only = t;
            },
            else => {},
        };
        if (n == 0) return "";
        if (n == 1) return only.?;
        var buf: std.ArrayList(u8) = .empty;
        for (self.children) |c| switch (c) {
            .text => |t| try buf.appendSlice(arena, t),
            else => {},
        };
        return buf.toOwnedSlice(arena);
    }
};

pub const Node = union(enum) {
    element: *const Element,
    text: []const u8, // 엔티티를 디코딩한 텍스트(공백 포함)
};

/// 파싱된 문서. root 요소 하나. arena 소유는 호출자.
pub const Document = struct {
    root: *const Element,
};

const Parser = struct {
    src: []const u8,
    pos: usize = 0,
    elements_left: usize = 200_000,
    arena: std.mem.Allocator,
    /// 네임스페이스 스코프 스택(누적). 각 요소가 push/truncate.
    scope: std.ArrayList(NsDecl),

    fn eof(self: *Parser) bool {
        return self.pos >= self.src.len;
    }
    fn peek(self: *Parser) Error!u8 {
        if (self.eof()) return Error.UnexpectedEof;
        return self.src[self.pos];
    }
    fn at(self: *Parser, s: []const u8) bool {
        return std.mem.startsWith(u8, self.src[self.pos..], s);
    }
    fn bump(self: *Parser) void {
        self.pos += 1;
    }
    fn expect(self: *Parser, c: u8) Error!void {
        if (try self.peek() != c) return Error.MalformedXml;
        self.bump();
    }

    fn isSpace(c: u8) bool {
        return c == ' ' or c == '\t' or c == '\r' or c == '\n';
    }
    fn skipSpace(self: *Parser) void {
        while (!self.eof() and isSpace(self.src[self.pos])) self.bump();
    }

    fn isNameStart(c: u8) bool {
        return (c >= 'A' and c <= 'Z') or (c >= 'a' and c <= 'z') or c == '_' or c == ':' or c >= 0x80;
    }
    fn isNameChar(c: u8) bool {
        return isNameStart(c) or (c >= '0' and c <= '9') or c == '-' or c == '.';
    }

    /// 이름(prefix:local 또는 local)을 읽어 (prefix, local) 로 분해. 무복사(src 슬라이스).
    fn readQName(self: *Parser) Error!struct { prefix: []const u8, local: []const u8 } {
        const start = self.pos;
        if (self.eof() or !isNameStart(self.src[self.pos])) return Error.InvalidName;
        self.bump();
        while (!self.eof() and isNameChar(self.src[self.pos])) self.bump();
        const name = self.src[start..self.pos];
        // 단일 구분자로 접두사를 나눈다.
        if (std.mem.indexOfScalar(u8, name, ':')) |ci| {
            if (ci == 0 or ci == name.len - 1) return Error.InvalidName;
            const pfx = name[0..ci];
            if (std.mem.indexOfScalar(u8, name[ci + 1 ..], ':') != null) return Error.InvalidName;
            return .{ .prefix = pfx, .local = name[ci + 1 ..] };
        }
        return .{ .prefix = "", .local = name };
    }

    /// 사전정의 엔티티 + 숫자 char ref 만 허용. DTD 없음 → 그 외 엔티티는 거부.
    fn decode(self: *Parser, raw: []const u8) Error![]const u8 {
        if (std.mem.indexOfScalar(u8, raw, '&') == null) return raw; // 무복사 fast-path
        var out: std.ArrayList(u8) = .empty;
        var i: usize = 0;
        while (i < raw.len) {
            if (raw[i] != '&') {
                try out.append(self.arena, raw[i]);
                i += 1;
                continue;
            }
            const semi = std.mem.indexOfScalarPos(u8, raw, i + 1, ';') orelse return Error.MalformedXml;
            const ent = raw[i + 1 .. semi];
            if (std.mem.eql(u8, ent, "lt")) {
                try out.append(self.arena, '<');
            } else if (std.mem.eql(u8, ent, "gt")) {
                try out.append(self.arena, '>');
            } else if (std.mem.eql(u8, ent, "amp")) {
                try out.append(self.arena, '&');
            } else if (std.mem.eql(u8, ent, "quot")) {
                try out.append(self.arena, '"');
            } else if (std.mem.eql(u8, ent, "apos")) {
                try out.append(self.arena, '\'');
            } else if (ent.len >= 2 and ent[0] == '#') {
                const cp: u21 = blk: {
                    if (ent[1] == 'x' or ent[1] == 'X') {
                        break :blk std.fmt.parseInt(u21, ent[2..], 16) catch return Error.MalformedXml;
                    }
                    break :blk std.fmt.parseInt(u21, ent[1..], 10) catch return Error.MalformedXml;
                };
                if ((cp < 32 and cp != 9 and cp != 10 and cp != 13) or cp == 0xfffe or cp == 0xffff) return Error.MalformedXml;
                var u8buf: [4]u8 = undefined;
                const n = std.unicode.utf8Encode(cp, &u8buf) catch return Error.MalformedXml;
                try out.appendSlice(self.arena, u8buf[0..n]);
            } else {
                return Error.UnknownEntity;
            }
            i = semi + 1;
        }
        return out.toOwnedSlice(self.arena);
    }

    /// 현재 스코프(+상위)에서 prefix 를 URI 로 해석. 내장 prefix 처리. 미선언이면 "".
    fn resolve(self: *Parser, prefix: []const u8) []const u8 {
        if (prefix.len == 0) {
            // 기본 네임스페이스: 가장 최근 xmlns="" 선언.
            var i = self.scope.items.len;
            while (i > 0) {
                i -= 1;
                if (self.scope.items[i].prefix.len == 0) return self.scope.items[i].uri;
            }
            return "";
        }
        if (std.mem.eql(u8, prefix, "xml")) return xml_ns_uri;
        if (std.mem.eql(u8, prefix, "xmlns")) return xmlns_ns_uri;
        var i = self.scope.items.len;
        while (i > 0) {
            i -= 1;
            if (std.mem.eql(u8, self.scope.items[i].prefix, prefix)) return self.scope.items[i].uri;
        }
        return "";
    }

    /// <!-- ... --> / <? ... ?> 스킵. DOCTYPE 는 거부.
    fn skipMisc(self: *Parser) Error!bool {
        if (self.at("<!--")) {
            self.pos += 4;
            const end = std.mem.indexOfPos(u8, self.src, self.pos, "-->") orelse return Error.UnexpectedEof;
            self.pos = end + 3;
            return true;
        }
        if (self.at("<?")) {
            self.pos += 2;
            const end = std.mem.indexOfPos(u8, self.src, self.pos, "?>") orelse return Error.UnexpectedEof;
            self.pos = end + 2;
            return true;
        }
        if (self.at("<!DOCTYPE") or self.at("<!doctype")) return Error.DoctypeForbidden;
        return false;
    }

    fn parseElement(self: *Parser, depth: usize) Error!*Element {
        if (depth > max_depth) return Error.DepthExceeded;
        if (self.elements_left == 0) return Error.XmlLimitExceeded;
        self.elements_left -= 1;
        try self.expect('<');
        const qn = try self.readQName();

        const scope_mark = self.scope.items.len;
        var decls: std.ArrayList(NsDecl) = .empty;
        var attrs: std.ArrayList(Attr) = .empty;

        // 속성 루프.
        while (true) {
            self.skipSpace();
            const c = try self.peek();
            if (c == '>' or c == '/') break;
            if (attrs.items.len + decls.items.len >= 64) return Error.XmlLimitExceeded;
            const aq = try self.readQName();
            self.skipSpace();
            try self.expect('=');
            self.skipSpace();
            const quote = try self.peek();
            if (quote != '"' and quote != '\'') return Error.MalformedXml;
            self.bump();
            const vstart = self.pos;
            const vend = std.mem.indexOfScalarPos(u8, self.src, self.pos, quote) orelse return Error.UnexpectedEof;
            const raw_val = self.src[vstart..vend];
            if (std.mem.indexOfScalar(u8, raw_val, '<') != null) return Error.MalformedXml;
            self.pos = vend + 1;
            const val = try self.decode(raw_val);

            const default_ns = aq.prefix.len == 0 and std.mem.eql(u8, aq.local, "xmlns");
            if (default_ns or std.mem.eql(u8, aq.prefix, "xmlns")) {
                const decl: NsDecl = .{ .prefix = if (default_ns) "" else aq.local, .uri = val };
                for (decls.items) |ex| if (std.mem.eql(u8, ex.prefix, decl.prefix)) return Error.DuplicateAttribute;
                try decls.append(self.arena, decl);
                try self.scope.append(self.arena, decl);
            } else {
                // 비-xmlns 속성. 중복(prefix+local 동일) 거부.
                for (attrs.items) |ex| {
                    if (std.mem.eql(u8, ex.prefix, aq.prefix) and std.mem.eql(u8, ex.local, aq.local))
                        return Error.DuplicateAttribute;
                }
                try attrs.append(self.arena, .{ .prefix = aq.prefix, .local = aq.local, .ns_uri = "", .value = val });
            }
        }

        // 모든 xmlns 가 스코프에 들어간 뒤 prefix 해석(요소 + 속성).
        const el_ns = self.resolve(qn.prefix);
        if (qn.prefix.len != 0 and el_ns.len == 0) return Error.MalformedXml;
        for (attrs.items) |*a| {
            a.ns_uri = if (a.prefix.len == 0) "" else self.resolve(a.prefix);
            if (a.prefix.len != 0 and a.ns_uri.len == 0) return Error.MalformedXml;
        }

        var children: std.ArrayList(Node) = .empty;

        if (try self.peek() == '/') {
            self.bump();
            try self.expect('>');
        } else {
            try self.expect('>');
            try self.parseContent(&children, depth);
            // </qname>
            try self.expect('<');
            try self.expect('/');
            const cq = try self.readQName();
            if (!std.mem.eql(u8, cq.prefix, qn.prefix) or !std.mem.eql(u8, cq.local, qn.local))
                return Error.MismatchedTag;
            self.skipSpace();
            try self.expect('>');
        }

        // 스코프 복원(이 요소가 push 한 ns 제거).
        self.scope.shrinkRetainingCapacity(scope_mark);

        const el = try self.arena.create(Element);
        el.* = .{
            .prefix = qn.prefix,
            .local = qn.local,
            .ns_uri = el_ns,
            .ns_decls = try decls.toOwnedSlice(self.arena),
            .attrs = try attrs.toOwnedSlice(self.arena),
            .children = try children.toOwnedSlice(self.arena),
        };
        return el;
    }

    /// 요소 내용(자식 요소 + 텍스트 + 주석/PI) 파싱. </ 만나면 반환.
    fn parseContent(self: *Parser, children: *std.ArrayList(Node), depth: usize) Error!void {
        while (true) {
            if (self.eof()) return Error.UnexpectedEof;
            if (self.at("</")) return;
            if (self.src[self.pos] == '<') {
                if (try self.skipMisc()) continue;
                if (self.at("<![CDATA[")) {
                    self.pos += 9;
                    const end = std.mem.indexOfPos(u8, self.src, self.pos, "]]>") orelse return Error.UnexpectedEof;
                    try children.append(self.arena, .{ .text = self.src[self.pos..end] });
                    self.pos = end + 3;
                    continue;
                }
                const el = try self.parseElement(depth + 1);
                try children.append(self.arena, .{ .element = el });
                continue;
            }
            // 텍스트 런(다음 '<' 까지).
            const start = self.pos;
            const lt = std.mem.indexOfScalarPos(u8, self.src, self.pos, '<') orelse return Error.UnexpectedEof;
            const txt = try self.decode(self.src[start..lt]);
            try children.append(self.arena, .{ .text = txt });
            self.pos = lt;
        }
    }
};

/// XML 문서 파싱. arena 에 트리 할당(호출자가 arena 소유·해제). 단일 root 요소 강제.
pub fn parse(arena: std.mem.Allocator, src: []const u8) Error!Document {
    var p = Parser{ .src = src, .arena = arena, .scope = .empty };
    // 선행 misc(XML선언·주석·PI·공백) 스킵, DOCTYPE 거부.
    while (true) {
        p.skipSpace();
        if (p.eof()) return Error.NoRoot;
        if (p.src[p.pos] != '<') return Error.MalformedXml;
        if (try p.skipMisc()) continue;
        break;
    }
    const root = try p.parseElement(0);
    // 후행 misc 만 허용.
    while (true) {
        p.skipSpace();
        if (p.eof()) break;
        if (p.src[p.pos] != '<') return Error.MalformedXml;
        if (try p.skipMisc()) continue;
        return Error.MultipleRoots;
    }
    return .{ .root = root };
}

// ───────────────────────────── 테스트 ─────────────────────────────

const testing = std.testing;

test "XML 기본: 요소·텍스트·속성" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const doc = try parse(arena.allocator(), "<root id=\"7\"><a>hi</a><b/></root>");
    try testing.expectEqualStrings("root", doc.root.local);
    try testing.expectEqualStrings("7", doc.root.attrLocal("id").?);
    const a = doc.root.child("", "a").?;
    try testing.expectEqualStrings("hi", try a.text(arena.allocator()));
    try testing.expect(doc.root.child("", "b") != null);
}

test "XML 네임스페이스: prefix → URI 해석 + 기본 ns 상속" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const xml =
        \\<ex:Assertion xmlns:ex="urn:example" xmlns="urn:default">
        \\  <ex:Subject>bob</ex:Subject>
        \\  <Plain/>
        \\</ex:Assertion>
    ;
    const doc = try parse(arena.allocator(), xml);
    try testing.expectEqualStrings("urn:example", doc.root.ns_uri);
    try testing.expectEqualStrings("Assertion", doc.root.local);
    const subj = doc.root.child("urn:example", "Subject").?;
    try testing.expectEqualStrings("bob", try subj.text(arena.allocator()));
    // 미접두 자식은 기본 네임스페이스(xmlns="urn:default") 상속.
    const plain = doc.root.child("urn:default", "Plain").?;
    try testing.expectEqualStrings("Plain", plain.local);
}

test "XML 미접두 속성은 네임스페이스 없음(기본 ns 상속 안 함)" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    // 기본 ns 가 있어도 미접두 ID 속성은 ns 없음.
    const doc = try parse(arena.allocator(), "<a xmlns=\"urn:x\" ID=\"_abc\"/>");
    try testing.expectEqualStrings("urn:x", doc.root.ns_uri);
    try testing.expectEqualStrings("_abc", doc.root.attrLocal("ID").?); // attr("", "ID")
    try testing.expect(doc.root.attr("urn:x", "ID") == null); // 기본 ns 로는 안 잡힘
}

test "XML 엔티티 디코딩(사전정의 + 숫자)" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const doc = try parse(arena.allocator(), "<a t=\"a&amp;b&lt;c\">x&gt;y&#65;&#x42;</a>");
    try testing.expectEqualStrings("a&b<c", doc.root.attrLocal("t").?);
    try testing.expectEqualStrings("x>yAB", try doc.root.text(arena.allocator()));
}

test "XML 보안: DOCTYPE 거부(XXE 방어)" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    try testing.expectError(Error.DoctypeForbidden, parse(arena.allocator(),
        \\<!DOCTYPE foo [ <!ENTITY xxe SYSTEM "file:///not-read"> ]><a>&xxe;</a>
    ));
}

test "XML 보안: 미정의 엔티티 거부" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    try testing.expectError(Error.UnknownEntity, parse(arena.allocator(), "<a>&evil;</a>"));
}

test "XML 견고: 태그 불일치 / 다중 root / 빈 입력" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    try testing.expectError(Error.MismatchedTag, parse(arena.allocator(), "<a></b>"));
    try testing.expectError(Error.MultipleRoots, parse(arena.allocator(), "<a/><b/>"));
    try testing.expectError(Error.NoRoot, parse(arena.allocator(), "   "));
    try testing.expectError(Error.MalformedXml, parse(arena.allocator(), "<undeclared:id/>"));
    try testing.expectError(Error.MalformedXml, parse(arena.allocator(), "<a>&#0;</a>"));
    try testing.expectError(Error.DuplicateAttribute, parse(arena.allocator(), "<r xmlns='one' xmlns='two'/>"));
    var parser = Parser{ .src = "<r><a/></r>", .arena = arena.allocator(), .scope = .empty, .elements_left = 1 };
    try testing.expectError(Error.XmlLimitExceeded, parser.parseElement(0));
}

test "XML XML선언·주석·CDATA·PI 스킵" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const xml =
        \\<?xml version="1.0" encoding="UTF-8"?>
        \\<!-- comment -->
        \\<root><?pi data?><a><![CDATA[<raw> & stuff]]></a></root>
    ;
    const doc = try parse(arena.allocator(), xml);
    try testing.expectEqualStrings("root", doc.root.local);
    const a = doc.root.child("", "a").?;
    try testing.expectEqualStrings("<raw> & stuff", try a.text(arena.allocator()));
}

test "XML 깊이 상한(스택 보호)" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    var buf: std.ArrayList(u8) = .empty;
    defer buf.deinit(testing.allocator);
    var i: usize = 0;
    while (i < max_depth + 5) : (i += 1) try buf.appendSlice(testing.allocator, "<a>");
    i = 0;
    while (i < max_depth + 5) : (i += 1) try buf.appendSlice(testing.allocator, "</a>");
    try testing.expectError(Error.DepthExceeded, parse(arena.allocator(), buf.items));
}

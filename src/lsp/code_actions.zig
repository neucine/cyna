const std = @import("std");
const analysis = @import("analysis.zig");
const ast = @import("../compiler/parser/ast.zig");
const compat = @import("../compat.zig");
const diagnostics = @import("../compiler/diagnostics.zig");
const lexer = @import("../compiler/lexer/lexer.zig");
const loader = @import("../compiler/loader.zig");
const parser = @import("../compiler/parser/parser.zig");
const presentation = @import("presentation.zig");

const max_files = 4096;
const max_file_bytes = 1024 * 1024;
const max_actions = 20;

pub fn json(
    allocator: std.mem.Allocator,
    path: []const u8,
    text: []const u8,
    snapshot: *const analysis.Snapshot,
) ![]u8 {
    return jsonWithRange(allocator, path, text, snapshot, null);
}

pub fn jsonWithRange(
    allocator: std.mem.Allocator,
    path: []const u8,
    text: []const u8,
    snapshot: *const analysis.Snapshot,
    requested_range: ?presentation.Range,
) ![]u8 {
    var actions = Actions{ .allocator = allocator, .path = path, .text = text };
    errdefer actions.payload.deinit(allocator);
    try actions.payload.append(allocator, '[');
    const source_root = try packageSourceRoot(allocator, path, snapshot);
    defer allocator.free(source_root);

    for (snapshot.diagnostics) |diagnostic| {
        if (actions.count >= max_actions) break;
        const primary = diagnostic.primary orelse continue;
        if (!std.mem.eql(u8, primary.path, path)) continue;
        if (primary.end > text.len or primary.start >= primary.end) continue;
        if (requested_range) |range| {
            const start = presentation.positionAt(text, primary.start) orelse continue;
            const end = presentation.positionAt(text, primary.end) orelse continue;
            if (!overlaps(range, start, end)) continue;
        }
        switch (diagnostic.code) {
            .name_unknown_type, .name_unknown_value, .name_unknown_callable => {
                try autoImports(&actions, source_root, diagnostic);
            },
            else => {},
        }
        if (std.mem.startsWith(u8, diagnostic.message, "non-exhaustive switch on `")) {
            try missingSwitchArm(&actions, snapshot, diagnostic);
        }
    }
    if (snapshot.loaded) |loaded| try protocolStubs(&actions, loaded, requested_range);
    try actions.payload.append(allocator, ']');
    return actions.payload.toOwnedSlice(allocator);
}

const Actions = struct {
    allocator: std.mem.Allocator,
    path: []const u8,
    text: []const u8,
    payload: std.ArrayListUnmanaged(u8) = .empty,
    count: usize = 0,

    fn appendImport(self: *Actions, name: []const u8, module_name: []const u8, position: presentation.Position) !void {
        if (self.count >= max_actions) return;
        const title = try std.fmt.allocPrint(self.allocator, "Import {s} from .{s}", .{ name, module_name });
        defer self.allocator.free(title);
        const replacement = try std.fmt.allocPrint(self.allocator, "import {{ {s} }} from .{s};\n", .{ name, module_name });
        defer self.allocator.free(replacement);
        try self.appendEdit(title, replacement, position);
    }

    fn appendEdit(self: *Actions, title: []const u8, replacement: []const u8, position: presentation.Position) !void {
        if (self.count >= max_actions) return;
        const uri = try presentation.pathToUriAlloc(self.allocator, self.path);
        defer self.allocator.free(uri);
        if (self.count != 0) try self.payload.append(self.allocator, ',');
        try self.payload.print(
            self.allocator,
            "{{\"title\":{f},\"kind\":\"quickfix\",\"edit\":{{\"changes\":{{{f}:[{{\"range\":{{\"start\":{{\"line\":{},\"character\":{}}},\"end\":{{\"line\":{},\"character\":{}}}}},\"newText\":{f}}}]}}}}}}",
            .{ std.json.fmt(title, .{}), std.json.fmt(uri, .{}), position.line, position.character, position.line, position.character, std.json.fmt(replacement, .{}) },
        );
        self.count += 1;
    }
};

fn autoImports(actions: *Actions, source_root: []const u8, diagnostic: diagnostics.Diagnostic) !void {
    const primary = diagnostic.primary.?;
    const name = actions.text[primary.start..primary.end];
    if (!validName(name)) return;
    const position = importPosition(actions.allocator, actions.path, actions.text) orelse return;

    var dir = compat.openDirAbsolute(source_root, .{ .iterate = true }) catch return;
    defer compat.closeDir(dir);
    var walker = try dir.walk(actions.allocator);
    defer walker.deinit();
    var scanned: usize = 0;
    while (try compat.walkerNext(&walker)) |entry| {
        if (actions.count >= max_actions or scanned >= max_files) break;
        if (entry.kind != .file or !std.mem.endsWith(u8, entry.path, ".cy")) continue;
        if (excludedPath(entry.path)) continue;
        scanned += 1;
        const candidate_path = try std.fs.path.join(actions.allocator, &.{ source_root, entry.path });
        defer actions.allocator.free(candidate_path);
        if (std.mem.eql(u8, candidate_path, actions.path)) continue;
        const source = compat.readFileAlloc(actions.allocator, candidate_path, max_file_bytes) catch continue;
        defer actions.allocator.free(source);
        const tokens = lexer.lexAll(actions.allocator, source) catch continue;
        defer actions.allocator.free(tokens);
        var context = diagnostics.Context.discarded();
        var program = parser.parseWithDiagnostics(actions.allocator, candidate_path, source, tokens, &context) catch continue;
        defer program.deinit(actions.allocator);
        if (!publicCandidate(program, name, diagnostic.code)) continue;
        const without_ext = entry.path[0 .. entry.path.len - 3];
        const module_name = try actions.allocator.dupe(u8, without_ext);
        defer actions.allocator.free(module_name);
        for (module_name) |*byte| if (byte.* == std.fs.path.sep) {
            byte.* = '.';
        };
        try actions.appendImport(name, module_name, position);
    }
}

fn protocolStubs(actions: *Actions, loaded: loader.LoadedProgram, requested_range: ?presentation.Range) !void {
    const current_module = for (loaded.source_paths, loaded.module_names) |source_path, name| {
        if (std.mem.eql(u8, source_path, actions.path)) break name;
    } else return;
    for (loaded.program.impls) |implementation| {
        if (!std.mem.eql(u8, implementation.module_name, current_module)) continue;
        if (requested_range) |range| {
            const start = presentation.positionAt(actions.text, implementation.token.offset) orelse continue;
            const tokens = lexer.lexAll(actions.allocator, actions.text) catch continue;
            defer actions.allocator.free(tokens);
            const end_offset = closingBrace(tokens, implementation.token.offset) orelse continue;
            const end = presentation.positionAt(actions.text, end_offset) orelse continue;
            if (!overlaps(range, start, end)) continue;
        }
        try protocolStub(actions, loaded, implementation);
    }
}

fn overlaps(range: presentation.Range, start: presentation.Position, end: presentation.Position) bool {
    if (range.end.line < start.line or range.start.line > end.line) return false;
    if (range.end.line == start.line and range.end.character < start.character) return false;
    if (range.start.line == end.line and range.start.character > end.character) return false;
    return true;
}

fn missingSwitchArm(actions: *Actions, snapshot: *const analysis.Snapshot, diagnostic: diagnostics.Diagnostic) !void {
    const primary = diagnostic.primary orelse return;
    const missing_start = std.mem.indexOf(u8, diagnostic.message, "; missing `") orelse return;
    const label_start = missing_start + "; missing `".len;
    const label_end = std.mem.indexOfScalarPos(u8, diagnostic.message, label_start, '`') orelse return;
    const label = diagnostic.message[label_start..label_end];
    if (label.len == 0) return;

    const tokens = lexer.lexAll(actions.allocator, actions.text) catch return;
    defer actions.allocator.free(tokens);
    var switch_offset: ?usize = null;
    for (tokens) |token| {
        if (token.offset > primary.start) break;
        if (token.tag == .keyword_switch) switch_offset = token.offset;
    }
    const insertion = switchClosingBrace(tokens, switch_offset orelse return) orelse return;
    const position = presentation.positionAt(actions.text, insertion) orelse return;

    var payload_suffix: []const u8 = "";
    if (snapshot.loaded) |loaded| {
        const union_start = std.mem.indexOfScalar(u8, diagnostic.message, '`') orelse return;
        const union_end = std.mem.indexOfScalarPos(u8, diagnostic.message, union_start + 1, '`') orelse return;
        const union_name = diagnostic.message[union_start + 1 .. union_end];
        for (loaded.program.unions) |decl| {
            if (!std.mem.eql(u8, decl.name, union_name)) continue;
            if (decl.kind == .type_union) {
                payload_suffix = "(payload)";
            } else if (std.mem.startsWith(u8, label, ".")) {
                for (decl.fields) |field| {
                    if (std.mem.eql(u8, field.name, label[1..]) and field.type_name != null) payload_suffix = "(payload)";
                }
            }
        }
    }
    const replacement = try std.fmt.allocPrint(actions.allocator, "\n    {s}{s} => {{ unreachable; }}\n", .{ label, payload_suffix });
    defer actions.allocator.free(replacement);
    const title = try std.fmt.allocPrint(actions.allocator, "Add missing switch arm {s}", .{label});
    defer actions.allocator.free(title);
    try actions.appendEdit(title, replacement, position);
}

fn protocolStub(actions: *Actions, loaded: loader.LoadedProgram, implementation: ast.ImplDecl) !void {
    const protocol = for (loaded.program.protocols) |decl| {
        if (std.mem.eql(u8, decl.name, implementation.protocol_name.name)) break decl;
    } else return;
    const required = for (protocol.methods) |method| {
        var found = false;
        for (implementation.methods) |existing| {
            if (std.mem.eql(u8, existing.name, method.name)) found = true;
        }
        if (!found) break method;
    } else return;
    const protocol_source = for (loaded.module_names, loaded.sources) |name, source| {
        if (std.mem.eql(u8, name, protocol.module_name)) break source;
    } else return;
    const protocol_tokens = for (loaded.module_names, loaded.tokens) |name, tokens| {
        if (std.mem.eql(u8, name, protocol.module_name)) break tokens;
    } else return;
    var signature_start: ?usize = null;
    var signature_end: ?usize = null;
    for (protocol_tokens) |token| {
        if (token.offset < required.name_token.offset and token.tag == .keyword_fn) signature_start = token.offset;
        if (token.offset > required.name_token.offset and token.tag == .semicolon) {
            signature_end = token.offset;
            break;
        }
    }
    const start = signature_start orelse return;
    const end = signature_end orelse return;
    if (end <= start or end > protocol_source.len) return;

    const current_tokens = lexer.lexAll(actions.allocator, actions.text) catch return;
    defer actions.allocator.free(current_tokens);
    const insertion = closingBrace(current_tokens, implementation.token.offset) orelse return;
    const position = presentation.positionAt(actions.text, insertion) orelse return;
    const signature = try replaceSelf(actions.allocator, protocol_source[start..end], implementation.type_name.name);
    defer actions.allocator.free(signature);
    const replacement = try std.fmt.allocPrint(actions.allocator, "\n    {s} {{ unreachable; }}\n", .{signature});
    defer actions.allocator.free(replacement);
    const title = try std.fmt.allocPrint(actions.allocator, "Implement {s}.{s}", .{ protocol.name, required.name });
    defer actions.allocator.free(title);
    try actions.appendEdit(title, replacement, position);
}

fn replaceSelf(allocator: std.mem.Allocator, signature: []const u8, concrete: []const u8) ![]u8 {
    var out: std.ArrayListUnmanaged(u8) = .empty;
    errdefer out.deinit(allocator);
    var index: usize = 0;
    while (index < signature.len) {
        if (std.mem.startsWith(u8, signature[index..], "Self") and
            (index == 0 or !(std.ascii.isAlphanumeric(signature[index - 1]) or signature[index - 1] == '_')) and
            (index + 4 == signature.len or !(std.ascii.isAlphanumeric(signature[index + 4]) or signature[index + 4] == '_')))
        {
            try out.appendSlice(allocator, concrete);
            index += 4;
        } else {
            try out.append(allocator, signature[index]);
            index += 1;
        }
    }
    return out.toOwnedSlice(allocator);
}

fn closingBrace(tokens: []const lexer.Token, after_offset: usize) ?usize {
    var depth: usize = 0;
    var started = false;
    for (tokens) |token| {
        if (token.offset <= after_offset) continue;
        if (token.tag == .l_brace) {
            depth += 1;
            started = true;
        } else if (token.tag == .r_brace and started) {
            depth -= 1;
            if (depth == 0) return token.offset;
        }
    }
    return null;
}

fn switchClosingBrace(tokens: []const lexer.Token, after_offset: usize) ?usize {
    // A switch subject may itself contain a struct literal. Only accept a
    // brace pair that has a switch arm at its top level.
    for (tokens, 0..) |opening, index| {
        if (opening.offset <= after_offset or opening.tag != .l_brace) continue;
        var depth: usize = 1;
        var has_arm = false;
        for (tokens[index + 1 ..]) |token| {
            switch (token.tag) {
                .l_brace => depth += 1,
                .r_brace => {
                    depth -= 1;
                    if (depth == 0) {
                        if (has_arm) return token.offset;
                        break;
                    }
                },
                .fat_arrow => if (depth == 1) {
                    has_arm = true;
                },
                else => {},
            }
        }
    }
    return null;
}

fn publicCandidate(program: ast.Program, name: []const u8, code: diagnostics.DiagnosticCode) bool {
    if (code != .name_unknown_callable) {
        for (program.aliases) |decl| if (decl.is_pub and std.mem.eql(u8, decl.name, name) and code == .name_unknown_type) return true;
        for (program.structs) |decl| if (decl.is_pub and std.mem.eql(u8, decl.name, name) and code == .name_unknown_type) return true;
        for (program.enums) |decl| if (decl.is_pub and std.mem.eql(u8, decl.name, name) and code == .name_unknown_type) return true;
        for (program.unions) |decl| if (decl.is_pub and std.mem.eql(u8, decl.name, name) and code == .name_unknown_type) return true;
        for (program.protocols) |decl| if (decl.is_pub and std.mem.eql(u8, decl.name, name) and code == .name_unknown_type) return true;
        for (program.globals) |decl| if (decl.is_pub and std.mem.eql(u8, decl.name, name) and code == .name_unknown_value) return true;
    }
    if (code == .name_unknown_callable or code == .name_unknown_value) {
        for (program.functions) |decl| if (decl.is_pub and decl.owner == null and std.mem.eql(u8, decl.name, name)) return true;
    }
    return false;
}

fn packageSourceRoot(allocator: std.mem.Allocator, path: []const u8, snapshot: *const analysis.Snapshot) ![]u8 {
    if (snapshot.current_module_name) |module_name| {
        var root = std.fs.path.dirname(path) orelse return allocator.dupe(u8, path);
        var segments = std.mem.splitScalar(u8, module_name, '.');
        _ = segments.next();
        while (segments.next()) |_| root = std.fs.path.dirname(root) orelse return allocator.dupe(u8, std.fs.path.dirname(path).?);
        return allocator.dupe(u8, root);
    }
    return allocator.dupe(u8, std.fs.path.dirname(path) orelse ".");
}

fn importPosition(allocator: std.mem.Allocator, path: []const u8, text: []const u8) ?presentation.Position {
    const tokens = lexer.lexAll(allocator, text) catch return null;
    defer allocator.free(tokens);
    var context = diagnostics.Context.discarded();
    var program = parser.parseWithDiagnostics(allocator, path, text, tokens, &context) catch return null;
    defer program.deinit(allocator);

    var offset: usize = if (program.module_doc) |span| span.end else 0;
    for (program.imports) |decl| {
        for (tokens) |token| {
            if (token.offset < decl.path_token.offset or token.tag != .semicolon) continue;
            offset = @max(offset, token.end_offset);
            break;
        }
    }
    if (offset != 0) {
        while (offset < text.len and text[offset] != '\n') : (offset += 1) {}
        if (offset < text.len) offset += 1;
    }
    return presentation.positionAt(text, offset);
}

fn validName(name: []const u8) bool {
    if (name.len == 0 or !(std.ascii.isAlphabetic(name[0]) or name[0] == '_')) return false;
    for (name[1..]) |byte| if (!(std.ascii.isAlphanumeric(byte) or byte == '_')) return false;
    return true;
}

fn excludedPath(path: []const u8) bool {
    var parts = std.mem.splitScalar(u8, path, std.fs.path.sep);
    while (parts.next()) |part| {
        if (std.mem.eql(u8, part, ".zig-cache") or std.mem.eql(u8, part, "zig-out") or
            std.mem.eql(u8, part, "node_modules") or std.mem.eql(u8, part, ".git")) return true;
    }
    return false;
}

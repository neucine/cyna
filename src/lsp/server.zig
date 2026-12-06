const std = @import("std");
const analysis = @import("analysis.zig");
const build_options = @import("build_options");
const compat = @import("../compat.zig");
const call_hierarchy = @import("call_hierarchy.zig");
const code_actions = @import("code_actions.zig");
const completion = @import("completion.zig");
const document_links = @import("document_links.zig");
const folding = @import("folding.zig");
const formatting = @import("formatting.zig");
const implementation = @import("implementation.zig");
const inlay_hints = @import("inlay_hints.zig");
const jsonrpc = @import("jsonrpc.zig");
const presentation = @import("presentation.zig");
const references = @import("references.zig");
const sema = @import("../compiler/sema/sema.zig");
const selection_range = @import("selection_range.zig");
const semantic_tokens = @import("semantic_tokens.zig");
const session_mod = @import("session.zig");
const signature_help = @import("signature_help.zig");
const symbols = @import("symbols.zig");
const type_definition = @import("type_definition.zig");
const workspace_symbols = @import("workspace_symbols.zig");

const max_message_bytes = 4 * 1024 * 1024;
const initialize_result = std.fmt.comptimePrint(
    "{{\"capabilities\":{{\"positionEncoding\":\"utf-16\",\"textDocumentSync\":{{\"openClose\":true,\"change\":1}},\"workspaceSymbolProvider\":true,\"documentSymbolProvider\":true,\"codeActionProvider\":true,\"semanticTokensProvider\":{{\"legend\":{{\"tokenTypes\":{s},\"tokenModifiers\":{s}}},\"full\":true}},\"definitionProvider\":true,\"typeDefinitionProvider\":true,\"referencesProvider\":true,\"implementationProvider\":true,\"callHierarchyProvider\":true,\"renameProvider\":{{\"prepareProvider\":true}},\"hoverProvider\":true,\"completionProvider\":{{\"triggerCharacters\":[\".\"],\"resolveProvider\":false}},\"signatureHelpProvider\":{{\"triggerCharacters\":[\"(\",\",\"],\"retriggerCharacters\":[\",\"]}},\"documentFormattingProvider\":true,\"foldingRangeProvider\":true,\"selectionRangeProvider\":true,\"documentLinkProvider\":{{\"resolveProvider\":false}},\"inlayHintProvider\":true}},\"serverInfo\":{{\"name\":\"cyna\",\"version\":\"{s}\"}}}}",
    .{ semantic_tokens.token_types_json, semantic_tokens.token_modifiers_json, build_options.cyna_version },
);

const ErrorCode = struct {
    const invalid_request = -32600;
    const invalid_params = -32602;
    const method_not_found = -32601;
};

pub fn run(allocator: std.mem.Allocator) !u8 {
    var stdin_buf: [4096]u8 = undefined;
    var stdout_buf: [4096]u8 = undefined;
    var stdin = std.Io.File.stdin().readerStreaming(compat.io(), &stdin_buf);
    var stdout = std.Io.File.stdout().writerStreaming(compat.io(), &stdout_buf);
    const reader = &stdin.interface;
    const writer = &stdout.interface;

    var session = session_mod.Session.init(allocator);
    defer session.deinit();

    var shutdown_requested = false;
    var workspace_root: ?[]const u8 = null;
    defer if (workspace_root) |root| allocator.free(root);

    while (true) {
        var request = jsonrpc.readRequest(allocator, reader, max_message_bytes) catch |err| {
            try jsonrpc.sendError(writer, null, ErrorCode.invalid_request, @errorName(err));
            continue;
        } orelse break;
        defer request.deinit();

        if (std.mem.eql(u8, request.method, "initialize")) {
            if (workspace_root) |root| {
                allocator.free(root);
                workspace_root = null;
            }
            workspace_root = try initializeWorkspaceRoot(allocator, request.params);
            if (request.id) |id| try jsonrpc.sendResult(writer, id, initialize_result);
            continue;
        }

        if (std.mem.eql(u8, request.method, "initialized")) continue;

        if (std.mem.eql(u8, request.method, "textDocument/didOpen")) {
            try handleDidOpen(allocator, &session, writer, request.params orelse return error.InvalidRequest);
            continue;
        }

        if (std.mem.eql(u8, request.method, "textDocument/didChange")) {
            try handleDidChange(allocator, &session, writer, request.params orelse return error.InvalidRequest);
            continue;
        }

        if (std.mem.eql(u8, request.method, "textDocument/didClose")) {
            try handleDidClose(allocator, &session, writer, request.params orelse return error.InvalidRequest);
            continue;
        }

        if (std.mem.eql(u8, request.method, "textDocument/documentSymbol")) {
            const id = request.id orelse return error.InvalidRequest;
            const result = try handleDocumentSymbol(allocator, &session, request.params orelse return error.InvalidRequest);
            defer allocator.free(result);
            try jsonrpc.sendResult(writer, id, result);
            continue;
        }

        if (std.mem.eql(u8, request.method, "workspace/symbol")) {
            const id = request.id orelse return error.InvalidRequest;
            const result = try handleWorkspaceSymbol(
                allocator,
                &session,
                workspace_root,
                request.params orelse return error.InvalidRequest,
            );
            defer allocator.free(result);
            try jsonrpc.sendResult(writer, id, result);
            continue;
        }

        if (std.mem.eql(u8, request.method, "textDocument/semanticTokens/full")) {
            const id = request.id orelse return error.InvalidRequest;
            const result = try handleSemanticTokens(allocator, &session, request.params orelse return error.InvalidRequest);
            defer allocator.free(result);
            try jsonrpc.sendResult(writer, id, result);
            continue;
        }

        if (std.mem.eql(u8, request.method, "textDocument/codeAction")) {
            const id = request.id orelse return error.InvalidRequest;
            const result = try handleCodeAction(allocator, &session, request.params orelse return error.InvalidRequest);
            defer allocator.free(result);
            try jsonrpc.sendResult(writer, id, result);
            continue;
        }

        if (std.mem.eql(u8, request.method, "textDocument/hover")) {
            const id = request.id orelse return error.InvalidRequest;
            const result = try handleHover(allocator, &session, request.params orelse return error.InvalidRequest);
            defer allocator.free(result);
            try jsonrpc.sendResult(writer, id, result);
            continue;
        }

        if (std.mem.eql(u8, request.method, "textDocument/definition")) {
            const id = request.id orelse return error.InvalidRequest;
            const result = try handleDefinition(allocator, &session, request.params orelse return error.InvalidRequest);
            defer allocator.free(result);
            try jsonrpc.sendResult(writer, id, result);
            continue;
        }

        if (std.mem.eql(u8, request.method, "textDocument/references")) {
            const id = request.id orelse return error.InvalidRequest;
            const result = try handleReferences(allocator, &session, request.params orelse return error.InvalidRequest);
            defer allocator.free(result);
            try jsonrpc.sendResult(writer, id, result);
            continue;
        }

        if (std.mem.eql(u8, request.method, "textDocument/implementation")) {
            const id = request.id orelse return error.InvalidRequest;
            const result = try handleImplementation(allocator, &session, request.params orelse return error.InvalidRequest);
            defer allocator.free(result);
            try jsonrpc.sendResult(writer, id, result);
            continue;
        }

        if (std.mem.eql(u8, request.method, "textDocument/typeDefinition")) {
            const id = request.id orelse return error.InvalidRequest;
            const result = try handleTypeDefinition(allocator, &session, request.params orelse return error.InvalidRequest);
            defer allocator.free(result);
            try jsonrpc.sendResult(writer, id, result);
            continue;
        }

        if (std.mem.eql(u8, request.method, "textDocument/prepareCallHierarchy")) {
            const id = request.id orelse return error.InvalidRequest;
            const result = try handlePrepareCallHierarchy(allocator, &session, request.params orelse return error.InvalidRequest);
            defer allocator.free(result);
            try jsonrpc.sendResult(writer, id, result);
            continue;
        }

        if (std.mem.eql(u8, request.method, "callHierarchy/incomingCalls")) {
            const id = request.id orelse return error.InvalidRequest;
            const result = try handleIncomingCalls(allocator, &session, request.params orelse return error.InvalidRequest);
            defer allocator.free(result);
            try jsonrpc.sendResult(writer, id, result);
            continue;
        }

        if (std.mem.eql(u8, request.method, "callHierarchy/outgoingCalls")) {
            const id = request.id orelse return error.InvalidRequest;
            const result = try handleOutgoingCalls(allocator, &session, request.params orelse return error.InvalidRequest);
            defer allocator.free(result);
            try jsonrpc.sendResult(writer, id, result);
            continue;
        }

        if (std.mem.eql(u8, request.method, "textDocument/prepareRename")) {
            const id = request.id orelse return error.InvalidRequest;
            const result = try handlePrepareRename(allocator, &session, request.params orelse return error.InvalidRequest);
            defer allocator.free(result);
            try jsonrpc.sendResult(writer, id, result);
            continue;
        }

        if (std.mem.eql(u8, request.method, "textDocument/rename")) {
            const id = request.id orelse return error.InvalidRequest;
            const result = handleRename(allocator, &session, request.params orelse return error.InvalidRequest) catch |err| switch (err) {
                error.InvalidName => {
                    try jsonrpc.sendError(writer, id, ErrorCode.invalid_params, "Cyna names must be identifiers and cannot be keywords");
                    continue;
                },
                error.DuplicateName => {
                    try jsonrpc.sendError(writer, id, ErrorCode.invalid_params, "The new name is already declared in this scope");
                    continue;
                },
                error.UnknownSymbol => {
                    try jsonrpc.sendError(writer, id, ErrorCode.invalid_params, "The symbol at this position cannot be renamed safely");
                    continue;
                },
                else => return err,
            };
            defer allocator.free(result);
            try jsonrpc.sendResult(writer, id, result);
            continue;
        }

        if (std.mem.eql(u8, request.method, "textDocument/completion")) {
            const id = request.id orelse return error.InvalidRequest;
            const result = try handleCompletion(allocator, &session, request.params orelse return error.InvalidRequest);
            defer allocator.free(result);
            try jsonrpc.sendResult(writer, id, result);
            continue;
        }

        if (std.mem.eql(u8, request.method, "textDocument/signatureHelp")) {
            const id = request.id orelse return error.InvalidRequest;
            const result = try handleSignatureHelp(allocator, &session, request.params orelse return error.InvalidRequest);
            defer allocator.free(result);
            try jsonrpc.sendResult(writer, id, result);
            continue;
        }

        if (std.mem.eql(u8, request.method, "textDocument/formatting")) {
            const id = request.id orelse return error.InvalidRequest;
            const result = try handleFormatting(allocator, &session, request.params orelse return error.InvalidRequest);
            defer allocator.free(result);
            try jsonrpc.sendResult(writer, id, result);
            continue;
        }

        if (std.mem.eql(u8, request.method, "textDocument/foldingRange")) {
            const id = request.id orelse return error.InvalidRequest;
            const result = try handleFoldingRange(allocator, &session, request.params orelse return error.InvalidRequest);
            defer allocator.free(result);
            try jsonrpc.sendResult(writer, id, result);
            continue;
        }

        if (std.mem.eql(u8, request.method, "textDocument/documentLink")) {
            const id = request.id orelse return error.InvalidRequest;
            const result = try handleDocumentLink(allocator, &session, request.params orelse return error.InvalidRequest);
            defer allocator.free(result);
            try jsonrpc.sendResult(writer, id, result);
            continue;
        }

        if (std.mem.eql(u8, request.method, "textDocument/inlayHint")) {
            const id = request.id orelse return error.InvalidRequest;
            const result = try handleInlayHint(allocator, &session, request.params orelse return error.InvalidRequest);
            defer allocator.free(result);
            try jsonrpc.sendResult(writer, id, result);
            continue;
        }

        if (std.mem.eql(u8, request.method, "textDocument/selectionRange")) {
            const id = request.id orelse return error.InvalidRequest;
            const result = try handleSelectionRange(allocator, &session, request.params orelse return error.InvalidRequest);
            defer allocator.free(result);
            try jsonrpc.sendResult(writer, id, result);
            continue;
        }

        if (std.mem.eql(u8, request.method, "shutdown")) {
            shutdown_requested = true;
            if (request.id) |id| try jsonrpc.sendResult(writer, id, "null");
            continue;
        }

        if (std.mem.eql(u8, request.method, "exit")) {
            return if (shutdown_requested) 0 else 1;
        }

        if (request.id) |id| {
            try jsonrpc.sendError(writer, id, ErrorCode.method_not_found, "Method not found");
        }
    }

    return 0;
}

fn handleDidOpen(
    allocator: std.mem.Allocator,
    session: *session_mod.Session,
    writer: anytype,
    params: std.json.Value,
) !void {
    const text_document = try requireObjectField(params, "textDocument");
    const uri = try requireStringField(text_document, "uri");
    const text = try requireStringField(text_document, "text");
    const version = try requireIntField(text_document, "version");

    _ = try session.putDocument(uri, version, text);
    const path = uriToPath(allocator, uri) catch null;
    defer if (path) |value| allocator.free(value);
    if (path) |value| try session.bindDocumentPath(uri, value);
    try publishDiagnostics(allocator, session, uri, writer);
}

fn handleDidChange(
    allocator: std.mem.Allocator,
    session: *session_mod.Session,
    writer: anytype,
    params: std.json.Value,
) !void {
    const text_document = try requireObjectField(params, "textDocument");
    const uri = try requireStringField(text_document, "uri");
    const version = try requireIntField(text_document, "version");
    const content_changes = try requireArrayField(params, "contentChanges");
    if (content_changes.items.len == 0) return;

    const last_change = content_changes.items[content_changes.items.len - 1];
    const change_object = switch (last_change) {
        .object => |object| object,
        else => return error.InvalidRequest,
    };
    const text = switch (change_object.get("text") orelse return error.InvalidRequest) {
        .string => |value| value,
        else => return error.InvalidRequest,
    };

    _ = try session.putDocument(uri, version, text);
    try publishDiagnostics(allocator, session, uri, writer);
}

fn handleDidClose(
    allocator: std.mem.Allocator,
    session: *session_mod.Session,
    writer: anytype,
    params: std.json.Value,
) !void {
    const text_document = try requireObjectField(params, "textDocument");
    const uri = try requireStringField(text_document, "uri");
    const requested_path = if (session.getDocument(uri)) |document| document.path else null;
    var requested_document_cleared = false;
    for (session.publishedDiagnosticPaths(uri)) |published_path| {
        const published_uri = try presentation.pathToUriAlloc(allocator, published_path);
        defer allocator.free(published_uri);
        try sendEmptyDiagnostics(allocator, writer, published_uri);
        if (requested_path) |path| {
            if (std.mem.eql(u8, published_path, path)) requested_document_cleared = true;
        }
    }
    session.clearPublishedDiagnosticPaths(uri);
    session.removeDocument(uri);
    if (!requested_document_cleared) try sendEmptyDiagnostics(allocator, writer, uri);
}

fn publishDiagnostics(
    allocator: std.mem.Allocator,
    session: *session_mod.Session,
    uri: []const u8,
    writer: anytype,
) !void {
    const document = session.getDocument(uri).?;
    const path = uriToPath(allocator, document.uri) catch return;
    defer allocator.free(path);

    const matches_disk = documentMatchesDisk(allocator, path, document.text) catch false;
    const snapshot = (try session.semanticDocument(uri, path, matches_disk)).?;
    var publication = try presentation.build(allocator, snapshot);
    defer publication.deinit();

    var requested_document_cleared = false;
    for (session.publishedDiagnosticPaths(uri)) |old_path| {
        if (publicationContainsPath(&publication, old_path)) continue;
        const old_uri = try presentation.pathToUriAlloc(allocator, old_path);
        defer allocator.free(old_uri);
        try sendEmptyDiagnostics(allocator, writer, old_uri);
        if (std.mem.eql(u8, old_path, path)) requested_document_cleared = true;
    }

    var published_paths: std.ArrayListUnmanaged([]const u8) = .empty;
    defer published_paths.deinit(allocator);
    var requested_document_published = false;
    for (publication.documents.items) |group| {
        const group_uri = if (std.mem.eql(u8, group.path, path))
            try allocator.dupe(u8, document.uri)
        else
            try presentation.pathToUriAlloc(allocator, group.path);
        defer allocator.free(group_uri);
        try sendDocumentDiagnostics(allocator, writer, group_uri, group.diagnostics.items, if (std.mem.eql(u8, group.path, path)) document.version else null);
        try published_paths.append(allocator, group.path);
        if (std.mem.eql(u8, group.path, path)) requested_document_published = true;
    }
    if (!requested_document_published and !requested_document_cleared) {
        try sendEmptyDiagnostics(allocator, writer, document.uri);
    }
    try session.setPublishedDiagnosticPaths(uri, published_paths.items);

    for (publication.workspace.items) |item| {
        try sendWorkspaceDiagnostic(allocator, writer, item);
    }
}

fn publicationContainsPath(publication: *const presentation.Publication, path: []const u8) bool {
    for (publication.documents.items) |group| {
        if (std.mem.eql(u8, group.path, path)) return true;
    }
    return false;
}

fn sendEmptyDiagnostics(allocator: std.mem.Allocator, writer: anytype, uri: []const u8) !void {
    const payload = try std.fmt.allocPrint(
        allocator,
        "{{\"uri\":{f},\"diagnostics\":[]}}",
        .{std.json.fmt(uri, .{})},
    );
    defer allocator.free(payload);
    try jsonrpc.sendNotification(writer, "textDocument/publishDiagnostics", payload);
}

fn sendDocumentDiagnostics(
    allocator: std.mem.Allocator,
    writer: anytype,
    uri: []const u8,
    items: []const presentation.DocumentDiagnostic,
    version: ?i64,
) !void {
    const payload = try presentation.documentPayloadAlloc(allocator, uri, items);
    defer allocator.free(payload);
    if (version) |value| {
        const versioned = try std.fmt.allocPrint(allocator, "{s},\"version\":{}}}", .{ payload[0 .. payload.len - 1], value });
        defer allocator.free(versioned);
        try jsonrpc.sendNotification(writer, "textDocument/publishDiagnostics", versioned);
    } else {
        try jsonrpc.sendNotification(writer, "textDocument/publishDiagnostics", payload);
    }
}

fn sendWorkspaceDiagnostic(
    allocator: std.mem.Allocator,
    writer: anytype,
    item: presentation.WorkspaceDiagnostic,
) !void {
    const payload = try presentation.workspacePayloadAlloc(allocator, item);
    defer allocator.free(payload);
    try jsonrpc.sendNotification(writer, "window/showMessage", payload);
}

fn handleDocumentSymbol(
    allocator: std.mem.Allocator,
    session: *session_mod.Session,
    params: std.json.Value,
) ![]u8 {
    const text_document = try requireObjectField(params, "textDocument");
    const uri = try requireStringField(text_document, "uri");
    const path = try uriToPath(allocator, uri);
    defer allocator.free(path);

    if (session.getDocument(uri) != null) {
        const parsed = session.parsedDocument(uri, path) catch return try allocator.dupe(u8, "[]");
        return try symbols.documentSymbolsFromProgramJson(allocator, parsed.?.program);
    }

    const text = compat.readFileAlloc(allocator, path, max_message_bytes) catch return try allocator.dupe(u8, "[]");
    defer allocator.free(text);
    return try symbols.documentSymbolsJson(allocator, path, text);
}

fn handleWorkspaceSymbol(
    allocator: std.mem.Allocator,
    session: *session_mod.Session,
    workspace_root: ?[]const u8,
    params: std.json.Value,
) ![]u8 {
    const query = switch (params) {
        .object => |object| requireStringField(object, "query") catch "",
        else => "",
    };
    const root = workspace_root orelse return try allocator.dupe(u8, "[]");
    return try workspace_symbols.json(allocator, root, query, session);
}

fn handleCodeAction(
    allocator: std.mem.Allocator,
    session: *session_mod.Session,
    params: std.json.Value,
) ![]u8 {
    const text_document = try requireObjectField(params, "textDocument");
    const uri = try requireStringField(text_document, "uri");
    const path = try uriToPath(allocator, uri);
    defer allocator.free(path);
    const document = session.getDocument(uri) orelse return try allocator.dupe(u8, "[]");
    const matches_disk = documentMatchesDisk(allocator, path, document.text) catch false;
    const snapshot = (try session.semanticDocument(uri, path, matches_disk)).?;
    const range_value = try requireObjectField(params, "range");
    const start = try requireObjectMapField(range_value, "start");
    const end = try requireObjectMapField(range_value, "end");
    return code_actions.jsonWithRange(allocator, path, document.text, snapshot, .{
        .start = .{
            .line = @intCast(try requireIntField(start, "line")),
            .character = @intCast(try requireIntField(start, "character")),
        },
        .end = .{
            .line = @intCast(try requireIntField(end, "line")),
            .character = @intCast(try requireIntField(end, "character")),
        },
    });
}

fn handleSemanticTokens(
    allocator: std.mem.Allocator,
    session: *session_mod.Session,
    params: std.json.Value,
) ![]u8 {
    const text_document = try requireObjectField(params, "textDocument");
    const uri = try requireStringField(text_document, "uri");
    const path = try uriToPath(allocator, uri);
    defer allocator.free(path);

    if (session.getDocument(uri)) |document| {
        const parsed = session.parsedDocument(uri, path) catch null;
        if (parsed) |value| {
            const matches_disk = documentMatchesDisk(allocator, path, document.text) catch false;
            const semantic = session.semanticDocument(uri, path, matches_disk) catch null;
            return try semantic_tokens.json(allocator, document.text, value.program, semantic);
        }
        return try semantic_tokens.jsonForText(allocator, path, document.text);
    }

    const text = compat.readFileAlloc(allocator, path, max_message_bytes) catch
        return try allocator.dupe(u8, "{\"data\":[]}");
    defer allocator.free(text);
    return try semantic_tokens.jsonForText(allocator, path, text);
}

fn handleHover(
    allocator: std.mem.Allocator,
    session: *session_mod.Session,
    params: std.json.Value,
) ![]u8 {
    const text_document = try requireObjectField(params, "textDocument");
    const uri = try requireStringField(text_document, "uri");
    const position = try requireObjectField(params, "position");
    const line = @as(usize, @intCast(try requireIntField(position, "line")));
    const character = @as(usize, @intCast(try requireIntField(position, "character")));
    const path = try uriToPath(allocator, uri);
    defer allocator.free(path);

    if (session.getDocument(uri)) |document| {
        const matches_disk = documentMatchesDisk(allocator, path, document.text) catch false;
        const semantic = (try session.semanticDocument(uri, path, matches_disk)).?;
        const parsed = session.parsedDocument(uri, path) catch null;
        return try symbols.hoverFromSemanticSnapshotJson(
            allocator,
            document.text,
            semantic,
            if (parsed) |value| value.program else null,
            line,
            character,
        );
    }

    const text = compat.readFileAlloc(allocator, path, max_message_bytes) catch return try allocator.dupe(u8, "null");
    defer allocator.free(text);
    return try symbols.hoverJsonLoaded(allocator, path, text, line, character);
}

fn handleDefinition(
    allocator: std.mem.Allocator,
    session: *session_mod.Session,
    params: std.json.Value,
) ![]u8 {
    const text_document = try requireObjectField(params, "textDocument");
    const uri = try requireStringField(text_document, "uri");
    const position = try requireObjectField(params, "position");
    const line = @as(usize, @intCast(try requireIntField(position, "line")));
    const character = @as(usize, @intCast(try requireIntField(position, "character")));
    const path = try uriToPath(allocator, uri);
    defer allocator.free(path);

    if (session.getDocument(uri)) |document| {
        const matches_disk = documentMatchesDisk(allocator, path, document.text) catch false;
        const semantic = (try session.semanticDocument(uri, path, matches_disk)).?;
        const semantic_definition = try references.definitionJson(allocator, semantic, path, line, character);
        if (!std.mem.eql(u8, semantic_definition, "null")) return semantic_definition;
        allocator.free(semantic_definition);
        const parsed = session.parsedDocument(uri, path) catch null;
        return try symbols.definitionFromSemanticSnapshotJson(
            allocator,
            path,
            document.text,
            semantic,
            if (parsed) |value| value.program else null,
            line,
            character,
        );
    }

    const text = compat.readFileAlloc(allocator, path, max_message_bytes) catch return try allocator.dupe(u8, "null");
    defer allocator.free(text);
    return try symbols.definitionJsonLoaded(allocator, path, text, line, character);
}

fn handleReferences(
    allocator: std.mem.Allocator,
    session: *session_mod.Session,
    params: std.json.Value,
) ![]u8 {
    const document = try requestDocumentPosition(params, allocator);
    defer allocator.free(document.path);
    const include_declaration = switch (params) {
        .object => |object| switch (object.get("context") orelse std.json.Value{ .null = {} }) {
            .object => |context| switch (context.get("includeDeclaration") orelse std.json.Value{ .null = {} }) {
                .bool => |value| value,
                else => true,
            },
            else => true,
        },
        else => true,
    };

    if (session.getDocument(document.uri)) |open| {
        const matches_disk = documentMatchesDisk(allocator, document.path, open.text) catch false;
        const semantic = (try session.semanticDocument(document.uri, document.path, matches_disk)).?;
        return try references.referencesJson(
            allocator,
            semantic,
            document.path,
            document.line,
            document.character,
            include_declaration,
        );
    }
    return try allocator.dupe(u8, "[]");
}

fn handleImplementation(
    allocator: std.mem.Allocator,
    session: *session_mod.Session,
    params: std.json.Value,
) ![]u8 {
    const document = try requestDocumentPosition(params, allocator);
    defer allocator.free(document.path);
    if (session.getDocument(document.uri) == null) return try allocator.dupe(u8, "[]");

    const open = session.getDocument(document.uri).?;
    const matches_disk = documentMatchesDisk(allocator, document.path, open.text) catch false;
    const semantic = (try session.semanticDocument(document.uri, document.path, matches_disk)).?;
    return try implementation.implementationsJson(
        allocator,
        semantic,
        document.path,
        document.line,
        document.character,
    );
}

fn handleTypeDefinition(
    allocator: std.mem.Allocator,
    session: *session_mod.Session,
    params: std.json.Value,
) ![]u8 {
    const document = try requestDocumentPosition(params, allocator);
    defer allocator.free(document.path);
    if (session.getDocument(document.uri) == null) return try allocator.dupe(u8, "null");

    const open = session.getDocument(document.uri).?;
    const matches_disk = documentMatchesDisk(allocator, document.path, open.text) catch false;
    const semantic = (try session.semanticDocument(document.uri, document.path, matches_disk)).?;
    return try type_definition.typeDefinitionJson(
        allocator,
        semantic,
        document.line,
        document.character,
    );
}

fn handlePrepareCallHierarchy(
    allocator: std.mem.Allocator,
    session: *session_mod.Session,
    params: std.json.Value,
) ![]u8 {
    const document = try requestDocumentPosition(params, allocator);
    defer allocator.free(document.path);
    if (session.getDocument(document.uri) == null) return try allocator.dupe(u8, "[]");

    const open = session.getDocument(document.uri).?;
    const matches_disk = documentMatchesDisk(allocator, document.path, open.text) catch false;
    const semantic = (try session.semanticDocument(document.uri, document.path, matches_disk)).?;
    return try call_hierarchy.prepareJson(
        allocator,
        semantic,
        document.line,
        document.character,
        document.uri,
    );
}

fn handleIncomingCalls(
    allocator: std.mem.Allocator,
    session: *session_mod.Session,
    params: std.json.Value,
) ![]u8 {
    const call = try callHierarchyRequest(allocator, session, params);
    defer allocator.free(call.path);
    return try call_hierarchy.incomingCallsJson(
        allocator,
        call.snapshot,
        call.declaration,
        call.root_uri,
    );
}

fn handleOutgoingCalls(
    allocator: std.mem.Allocator,
    session: *session_mod.Session,
    params: std.json.Value,
) ![]u8 {
    const call = try callHierarchyRequest(allocator, session, params);
    defer allocator.free(call.path);
    return try call_hierarchy.outgoingCallsJson(
        allocator,
        call.snapshot,
        call.declaration,
        call.root_uri,
    );
}

const CallHierarchyRequest = struct {
    path: []const u8,
    root_uri: []const u8,
    declaration: sema.DeclarationSymbol,
    snapshot: *const analysis.Snapshot,
};

fn callHierarchyRequest(
    allocator: std.mem.Allocator,
    session: *session_mod.Session,
    params: std.json.Value,
) !CallHierarchyRequest {
    const item = try requireObjectField(params, "item");
    const data = try requireObjectMapField(item, "data");
    const root_uri = try requireStringField(data, "rootUri");
    const module_name = try requireStringField(data, "moduleName");
    const name = try requireStringField(data, "name");
    const owner = switch (data.get("owner") orelse std.json.Value{ .null = {} }) {
        .string => |value| value,
        .null => null,
        else => return error.InvalidRequest,
    };
    if (session.getDocument(root_uri) == null) return error.InvalidRequest;
    const path = try uriToPath(allocator, root_uri);
    errdefer allocator.free(path);
    const open = session.getDocument(root_uri).?;
    const matches_disk = documentMatchesDisk(allocator, path, open.text) catch false;
    const snapshot = (try session.semanticDocument(root_uri, path, matches_disk)).?;
    return .{
        .path = path,
        .root_uri = root_uri,
        .declaration = .{
            .module_name = module_name,
            .owner = owner,
            .name = name,
        },
        .snapshot = snapshot,
    };
}

fn handlePrepareRename(
    allocator: std.mem.Allocator,
    session: *session_mod.Session,
    params: std.json.Value,
) ![]u8 {
    const document = try requestDocumentPosition(params, allocator);
    defer allocator.free(document.path);
    if (session.getDocument(document.uri) == null) return try allocator.dupe(u8, "null");

    const open = session.getDocument(document.uri).?;
    const matches_disk = documentMatchesDisk(allocator, document.path, open.text) catch false;
    const semantic = (try session.semanticDocument(document.uri, document.path, matches_disk)).?;
    return try references.prepareRenameJson(
        allocator,
        semantic,
        document.path,
        document.line,
        document.character,
    );
}

fn handleRename(
    allocator: std.mem.Allocator,
    session: *session_mod.Session,
    params: std.json.Value,
) ![]u8 {
    const document = try requestDocumentPosition(params, allocator);
    defer allocator.free(document.path);
    const new_name = switch (params) {
        .object => |object| requireStringField(object, "newName") catch return error.UnknownSymbol,
        else => return error.UnknownSymbol,
    };
    if (session.getDocument(document.uri) == null) return error.UnknownSymbol;

    const open = session.getDocument(document.uri).?;
    const matches_disk = documentMatchesDisk(allocator, document.path, open.text) catch false;
    const semantic = (try session.semanticDocument(document.uri, document.path, matches_disk)).?;
    return try references.renameJson(
        allocator,
        semantic,
        document.path,
        document.line,
        document.character,
        new_name,
    );
}

fn handleCompletion(
    allocator: std.mem.Allocator,
    session: *session_mod.Session,
    params: std.json.Value,
) ![]u8 {
    const text_document = try requireObjectField(params, "textDocument");
    const uri = try requireStringField(text_document, "uri");
    const position = try requireObjectField(params, "position");
    const line = @as(usize, @intCast(try requireIntField(position, "line")));
    const character = @as(usize, @intCast(try requireIntField(position, "character")));
    const path = try uriToPath(allocator, uri);
    defer allocator.free(path);

    if (session.getDocument(uri)) |document| {
        const matches_disk = documentMatchesDisk(allocator, path, document.text) catch false;
        const semantic = (try session.semanticDocument(uri, path, matches_disk)).?;
        return try completion.fromSemanticSnapshotJson(
            allocator,
            path,
            document.text,
            semantic,
            line,
            character,
        );
    }

    const text = compat.readFileAlloc(allocator, path, max_message_bytes) catch return try allocator.dupe(u8, "[]");
    defer allocator.free(text);
    return try completion.completionJson(allocator, path, text, line, character);
}

fn handleSignatureHelp(
    allocator: std.mem.Allocator,
    session: *session_mod.Session,
    params: std.json.Value,
) ![]u8 {
    const document = try requestDocumentPosition(params, allocator);
    defer allocator.free(document.path);

    if (session.getDocument(document.uri)) |open| {
        const matches_disk = documentMatchesDisk(allocator, document.path, open.text) catch false;
        const semantic = (try session.semanticDocument(document.uri, document.path, matches_disk)).?;
        return try signature_help.fromSemanticSnapshotJson(
            allocator,
            document.path,
            open.text,
            semantic,
            document.line,
            document.character,
        );
    }

    const text = compat.readFileAlloc(allocator, document.path, max_message_bytes) catch return try allocator.dupe(u8, "null");
    defer allocator.free(text);
    return try signature_help.json(allocator, document.path, text, document.line, document.character);
}

fn handleFormatting(
    allocator: std.mem.Allocator,
    session: *session_mod.Session,
    params: std.json.Value,
) ![]u8 {
    const text_document = try requireObjectField(params, "textDocument");
    const uri = try requireStringField(text_document, "uri");
    const path = try uriToPath(allocator, uri);
    defer allocator.free(path);

    if (session.getDocument(uri)) |document| {
        return try formatting.editsJson(allocator, path, document.text);
    }
    const text = compat.readFileAlloc(allocator, path, max_message_bytes) catch return try allocator.dupe(u8, "null");
    defer allocator.free(text);
    return try formatting.editsJson(allocator, path, text);
}

fn handleFoldingRange(
    allocator: std.mem.Allocator,
    session: *session_mod.Session,
    params: std.json.Value,
) ![]u8 {
    const text_document = try requireObjectField(params, "textDocument");
    const uri = try requireStringField(text_document, "uri");
    const path = try uriToPath(allocator, uri);
    defer allocator.free(path);

    if (session.getDocument(uri)) |document| return try folding.rangesJson(allocator, document.text);
    const text = compat.readFileAlloc(allocator, path, max_message_bytes) catch return try allocator.dupe(u8, "[]");
    defer allocator.free(text);
    return try folding.rangesJson(allocator, text);
}

fn handleDocumentLink(
    allocator: std.mem.Allocator,
    session: *session_mod.Session,
    params: std.json.Value,
) ![]u8 {
    const text_document = try requireObjectField(params, "textDocument");
    const uri = try requireStringField(text_document, "uri");
    const path = try uriToPath(allocator, uri);
    defer allocator.free(path);

    if (session.getDocument(uri)) |document| {
        const matches_disk = documentMatchesDisk(allocator, path, document.text) catch false;
        const semantic = (try session.semanticDocument(uri, path, matches_disk)).?;
        return try document_links.fromSemanticSnapshotJson(allocator, semantic);
    }
    return try allocator.dupe(u8, "[]");
}

fn handleInlayHint(
    allocator: std.mem.Allocator,
    session: *session_mod.Session,
    params: std.json.Value,
) ![]u8 {
    const text_document = try requireObjectField(params, "textDocument");
    const uri = try requireStringField(text_document, "uri");
    const path = try uriToPath(allocator, uri);
    defer allocator.free(path);
    if (session.getDocument(uri) == null) return try allocator.dupe(u8, "[]");

    const range = try requireObjectField(params, "range");
    const start = try requireObjectMapField(range, "start");
    const end = try requireObjectMapField(range, "end");
    const start_line = @as(usize, @intCast(try requireIntField(start, "line")));
    const end_line = @as(usize, @intCast(try requireIntField(end, "line")));

    const parsed = session.parsedDocument(uri, path) catch return try allocator.dupe(u8, "[]");
    const document = session.getDocument(uri).?;
    const matches_disk = documentMatchesDisk(allocator, path, document.text) catch false;
    const semantic = (try session.semanticDocument(uri, path, matches_disk)).?;
    return try inlay_hints.hintsJson(
        allocator,
        parsed.?.program,
        semantic.hover_facts,
        .{ .start_line = start_line, .end_line = end_line },
    );
}

fn handleSelectionRange(
    allocator: std.mem.Allocator,
    session: *session_mod.Session,
    params: std.json.Value,
) ![]u8 {
    const text_document = try requireObjectField(params, "textDocument");
    const uri = try requireStringField(text_document, "uri");
    const path = try uriToPath(allocator, uri);
    defer allocator.free(path);

    const position_values = try requireArrayField(params, "positions");
    const positions = try allocator.alloc(presentation.Position, position_values.items.len);
    defer allocator.free(positions);
    for (position_values.items, 0..) |value, index| {
        const object = switch (value) {
            .object => |position| position,
            else => return error.InvalidRequest,
        };
        positions[index] = .{
            .line = @as(usize, @intCast(try requireIntField(object, "line"))),
            .character = @as(usize, @intCast(try requireIntField(object, "character"))),
        };
    }

    if (session.getDocument(uri)) |document| {
        return try selection_range.rangesJson(allocator, document.text, positions);
    }
    const text = compat.readFileAlloc(allocator, path, max_message_bytes) catch return try allocator.dupe(u8, "[]");
    defer allocator.free(text);
    return try selection_range.rangesJson(allocator, text, positions);
}

const DocumentPosition = struct {
    uri: []const u8,
    path: []const u8,
    line: usize,
    character: usize,
};

fn requestDocumentPosition(params: std.json.Value, allocator: std.mem.Allocator) !DocumentPosition {
    const text_document = try requireObjectField(params, "textDocument");
    const uri = try requireStringField(text_document, "uri");
    const position = try requireObjectField(params, "position");
    return .{
        .uri = uri,
        .path = try uriToPath(allocator, uri),
        .line = @as(usize, @intCast(try requireIntField(position, "line"))),
        .character = @as(usize, @intCast(try requireIntField(position, "character"))),
    };
}

fn documentMatchesDisk(allocator: std.mem.Allocator, path: []const u8, text: []const u8) !bool {
    const on_disk = compat.readFileAlloc(allocator, path, max_message_bytes) catch |err| switch (err) {
        error.FileNotFound => return false,
        else => return err,
    };
    defer allocator.free(on_disk);
    return std.mem.eql(u8, on_disk, text);
}

fn initializeWorkspaceRoot(allocator: std.mem.Allocator, params: ?std.json.Value) !?[]const u8 {
    const value = params orelse return null;
    const object = switch (value) {
        .object => |object| object,
        else => return null,
    };

    if (object.get("rootUri")) |root_uri| {
        switch (root_uri) {
            .string => |uri| return uriToPath(allocator, uri) catch null,
            .null => {},
            else => {},
        }
    }
    if (object.get("rootPath")) |root_path| {
        switch (root_path) {
            .string => |path| return try allocator.dupe(u8, path),
            .null => {},
            else => {},
        }
    }
    if (object.get("workspaceFolders")) |folders| {
        switch (folders) {
            .array => |array| {
                if (array.items.len == 0) return null;
                const first = switch (array.items[0]) {
                    .object => |folder| folder,
                    else => return null,
                };
                const uri = try requireStringField(first, "uri");
                return uriToPath(allocator, uri) catch null;
            },
            .null => {},
            else => {},
        }
    }
    return null;
}

fn uriToPath(allocator: std.mem.Allocator, uri_text: []const u8) ![]const u8 {
    const uri = try std.Uri.parse(uri_text);
    if (!std.mem.eql(u8, uri.scheme, "file")) return error.InvalidRequest;
    if (uri.host) |host| {
        var host_buffer: [256]u8 = undefined;
        const raw_host = try host.toRaw(&host_buffer);
        if (raw_host.len != 0 and !std.mem.eql(u8, raw_host, "localhost")) return error.InvalidRequest;
    }
    const raw_path = try uri.path.toRawMaybeAlloc(allocator);
    return try allocator.dupe(u8, raw_path);
}

fn requireObjectField(value: std.json.Value, name: []const u8) !std.json.ObjectMap {
    const object = switch (value) {
        .object => |object| object,
        else => return error.InvalidRequest,
    };
    return switch (object.get(name) orelse return error.InvalidRequest) {
        .object => |field| field,
        else => return error.InvalidRequest,
    };
}

fn requireObjectMapField(object: std.json.ObjectMap, name: []const u8) !std.json.ObjectMap {
    return switch (object.get(name) orelse return error.InvalidRequest) {
        .object => |field| field,
        else => return error.InvalidRequest,
    };
}

fn requireArrayField(value: std.json.Value, name: []const u8) !std.json.Array {
    const object = switch (value) {
        .object => |object| object,
        else => return error.InvalidRequest,
    };
    return switch (object.get(name) orelse return error.InvalidRequest) {
        .array => |field| field,
        else => return error.InvalidRequest,
    };
}

fn requireStringField(object: std.json.ObjectMap, name: []const u8) ![]const u8 {
    return switch (object.get(name) orelse return error.InvalidRequest) {
        .string => |field| field,
        else => return error.InvalidRequest,
    };
}

fn requireIntField(object: std.json.ObjectMap, name: []const u8) !i64 {
    return switch (object.get(name) orelse return error.InvalidRequest) {
        .integer => |field| field,
        else => return error.InvalidRequest,
    };
}

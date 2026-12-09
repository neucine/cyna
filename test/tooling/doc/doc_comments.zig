const std = @import("std");
const cyna = @import("cyna");

test "parser attaches docs to public declarations and members" {
    const source =
        \\//! Module docs.
        \\
        \\/// A public constant.
        \\pub const answer: i32 = 42;
        \\
        \\/// A public type.
        \\pub struct Item {
        \\    /// The item value.
        \\    pub value: i32;
        \\}
        \\
        \\/// A public function.
        \\pub fn run(item: Item): i32 {
        \\    return item.value;
        \\}
    ;

    var context = cyna.compiler.diagnostics.Context.discarded();
    const tokens = try cyna.compiler.lexer.lexAll(std.testing.allocator, source);
    defer std.testing.allocator.free(tokens);
    var program = try cyna.compiler.parser.parseWithDiagnostics(std.testing.allocator, "doc.cy", source, tokens, &context);
    defer program.deinit(std.testing.allocator);

    try expectDoc(program.source, program.module_doc, "Module docs.");
    try expectDoc(program.source, program.globals[0].doc, "A public constant.");
    try expectDoc(program.source, program.structs[0].doc, "A public type.");
    try expectDoc(program.source, program.structs[0].fields[0].doc, "The item value.");
    try expectDoc(program.source, program.functions[0].doc, "A public function.");
}

test "parser attaches docs to enum, union, and protocol members" {
    const source =
        \\/// Status.
        \\pub enum Status: u8 {
        \\    /// Everything is fine.
        \\    ok = 0,
        \\}
        \\
        \\/// Token.
        \\pub union Token {
        \\    /// An identifier.
        \\    ident: string;
        \\}
        \\
        \\/// Readable value.
        \\pub protocol Readable {
        \\    /// Read bytes.
        \\    fn read(self: &Self): u8;
        \\}
    ;

    var context = cyna.compiler.diagnostics.Context.discarded();
    const tokens = try cyna.compiler.lexer.lexAll(std.testing.allocator, source);
    defer std.testing.allocator.free(tokens);
    var program = try cyna.compiler.parser.parseWithDiagnostics(std.testing.allocator, "doc_members.cy", source, tokens, &context);
    defer program.deinit(std.testing.allocator);

    try expectDoc(program.source, program.enums[0].doc, "Status.");
    try expectDoc(program.source, program.enums[0].cases[0].doc, "Everything is fine.");
    try expectDoc(program.source, program.unions[0].doc, "Token.");
    try expectDoc(program.source, program.unions[0].fields[0].doc, "An identifier.");
    try expectDoc(program.source, program.protocols[0].doc, "Readable value.");
    try expectDoc(program.source, program.protocols[0].methods[0].doc, "Read bytes.");
}

test "lsp hover includes declaration docs" {
    const source =
        \\/// Load one item.
        \\///
        \\/// Returns zero when the store is empty.
        \\pub fn load(): i32 { return 0; }
    ;

    var context = cyna.compiler.diagnostics.Context.discarded();
    const tokens = try cyna.compiler.lexer.lexAll(std.testing.allocator, source);
    defer std.testing.allocator.free(tokens);
    var program = try cyna.compiler.parser.parseWithDiagnostics(std.testing.allocator, "hover_doc.cy", source, tokens, &context);
    defer program.deinit(std.testing.allocator);

    const hover = try cyna.lsp.symbols.hoverFromProgramJson(std.testing.allocator, source, program, 3, 8);
    defer std.testing.allocator.free(hover);
    try std.testing.expect(std.mem.indexOf(u8, hover, "Load one item.") != null);
    try std.testing.expect(std.mem.indexOf(u8, hover, "Returns zero when the store is empty.") != null);
}

test "markdown docs include the public API by default" {
    const source =
        \\//! Module documentation.
        \\
        \\/// A public item.
        \\pub struct Item {
        \\    /// Stable identifier.
        \\    pub id: u64;
        \\    secret: u64;
        \\}
        \\
        \\/// Read bytes.
        \\pub fn read(data: []const u8): string ! Utf8Error {
        \\    return;
        \\}
        \\
        \\fn hidden(): void {}
    ;

    var context = cyna.compiler.diagnostics.Context.discarded();
    const tokens = try cyna.compiler.lexer.lexAll(std.testing.allocator, source);
    defer std.testing.allocator.free(tokens);
    var program = try cyna.compiler.parser.parseWithDiagnostics(std.testing.allocator, "docs.cy", source, tokens, &context);
    defer program.deinit(std.testing.allocator);

    const markdown = try cyna.docgen.renderModule(
        std.testing.allocator,
        program,
        "docs.cy",
        "",
        source,
        program.module_doc,
        .{},
    );
    defer std.testing.allocator.free(markdown);
    try std.testing.expect(std.mem.indexOf(u8, markdown, "Module documentation.") != null);
    try std.testing.expect(std.mem.indexOf(u8, markdown, "A public item.") != null);
    try std.testing.expect(std.mem.indexOf(u8, markdown, "Stable identifier.") != null);
    try std.testing.expect(std.mem.indexOf(u8, markdown, "fn read(data: []const u8): string ! Utf8Error") != null);
    try std.testing.expect(std.mem.indexOf(u8, markdown, "secret") == null);
    try std.testing.expect(std.mem.indexOf(u8, markdown, "hidden") == null);
}

test "markdown docs keep const on value generic parameters" {
    const source =
        \\/// Encode a value.
        \\pub fn encode<T, const N: usize>(value: T): [N]u8 {
        \\    var out: [N]u8 = [0] ** N;
        \\    return out;
        \\}
    ;

    var context = cyna.compiler.diagnostics.Context.discarded();
    const tokens = try cyna.compiler.lexer.lexAll(std.testing.allocator, source);
    defer std.testing.allocator.free(tokens);
    var program = try cyna.compiler.parser.parseWithDiagnostics(std.testing.allocator, "doc_generics.cy", source, tokens, &context);
    defer program.deinit(std.testing.allocator);

    const markdown = try cyna.docgen.renderModule(
        std.testing.allocator,
        program,
        "doc_generics.cy",
        "",
        source,
        program.module_doc,
        .{},
    );
    defer std.testing.allocator.free(markdown);
    try std.testing.expect(std.mem.indexOf(u8, markdown, "fn encode<T, const N: usize>(value: T): [N]u8") != null);
}

test "markdown docs keep extra generic constraints" {
    const source =
        \\protocol Writer {
        \\    fn write(self: &Self, data: []const u8): usize;
        \\}
        \\
        \\protocol Flushable {
        \\    fn flush(self: &Self): void;
        \\}
        \\
        \\/// Flush all pending output.
        \\pub fn drain<W: Writer & Flushable>(writer: W): void {
        \\    const ignored = writer;
        \\}
    ;

    var context = cyna.compiler.diagnostics.Context.discarded();
    const tokens = try cyna.compiler.lexer.lexAll(std.testing.allocator, source);
    defer std.testing.allocator.free(tokens);
    var program = try cyna.compiler.parser.parseWithDiagnostics(std.testing.allocator, "doc_extra_constraints.cy", source, tokens, &context);
    defer program.deinit(std.testing.allocator);

    const markdown = try cyna.docgen.renderModule(
        std.testing.allocator,
        program,
        "doc_extra_constraints.cy",
        "",
        source,
        program.module_doc,
        .{},
    );
    defer std.testing.allocator.free(markdown);
    try std.testing.expect(std.mem.indexOf(u8, markdown, "fn drain<W: Writer & Flushable>(writer: W): void") != null);
}

test "markdown docs can include private declarations" {
    const source =
        \\/// Public.
        \\pub fn open(): void {}
        \\
        \\/// Internal.
        \\fn close(): void {}
    ;

    var context = cyna.compiler.diagnostics.Context.discarded();
    const tokens = try cyna.compiler.lexer.lexAll(std.testing.allocator, source);
    defer std.testing.allocator.free(tokens);
    var program = try cyna.compiler.parser.parseWithDiagnostics(std.testing.allocator, "docs.cy", source, tokens, &context);
    defer program.deinit(std.testing.allocator);

    const markdown = try cyna.docgen.renderModule(
        std.testing.allocator,
        program,
        "docs.cy",
        "",
        source,
        program.module_doc,
        .{ .include_private = true },
    );
    defer std.testing.allocator.free(markdown);
    try std.testing.expect(std.mem.indexOf(u8, markdown, "Internal.") != null);
    try std.testing.expect(std.mem.indexOf(u8, markdown, "fn close(): void") != null);
}

test "markdown docs restore declaration source order" {
    const source =
        \\pub fn first(): void {}
        \\pub fn second(): void {}
    ;

    var context = cyna.compiler.diagnostics.Context.discarded();
    const tokens = try cyna.compiler.lexer.lexAll(std.testing.allocator, source);
    defer std.testing.allocator.free(tokens);
    var program = try cyna.compiler.parser.parseWithDiagnostics(std.testing.allocator, "docs_order.cy", source, tokens, &context);
    defer program.deinit(std.testing.allocator);

    std.mem.swap(cyna.compiler.ast.Function, &program.functions[0], &program.functions[1]);

    const markdown = try cyna.docgen.renderModule(
        std.testing.allocator,
        program,
        "docs_order.cy",
        "",
        source,
        program.module_doc,
        .{},
    );
    defer std.testing.allocator.free(markdown);

    const first = std.mem.indexOf(u8, markdown, "fn first(): void").?;
    const second = std.mem.indexOf(u8, markdown, "fn second(): void").?;
    try std.testing.expect(first < second);
}

test "doc command renders a package and checks stale output" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    try cyna.compat.dirWriteFile(tmp.dir, .{
        .sub_path = "cyna.toml",
        .data =
        \\name = "demo"
        \\version = "0.1.0"
        \\src = "src"
        \\
        \\[[module]]
        \\name = "demo"
        \\path = "lib.cy"
        \\targets = ["aarch64-apple-darwin"]
        \\
        \\[[module]]
        \\name = "demo.prelude"
        \\path = "prelude.cy"
        \\targets = ["aarch64-apple-darwin"]
        \\autoload = true
        \\
        ,
    });
    try cyna.compat.dirMakePath(tmp.dir, "src");
    try cyna.compat.dirWriteFile(tmp.dir, .{
        .sub_path = "src/prelude.cy",
        .data =
        \\//! Autoloaded helpers.
        \\pub struct List<T> { value: T; }
        ,
    });
    try cyna.compat.dirWriteFile(tmp.dir, .{
        .sub_path = "src/lib.cy",
        .data =
        \\//! Demo module.
        \\
        \\/// Public entry point.
        \\pub fn run(): void {}
        \\
        \\/// Internal helper.
        \\fn hidden(): void {}
        \\
        ,
    });

    const root = try cyna.compat.tmpDirRealpathAlloc(std.testing.allocator, &tmp, ".");
    defer std.testing.allocator.free(root);
    const output = try cyna.compat.tmpDirRealpathAlloc(std.testing.allocator, &tmp, "api.md");
    defer std.testing.allocator.free(output);

    var diagnostic_context = cyna.compiler.diagnostics.Context.discarded();
    const exit_code = try cyna.commands.doc.docCommand(std.testing.allocator, root, .{
        .output_path = output,
        .title = "Demo API",
    }, &diagnostic_context);
    try std.testing.expectEqual(@as(u8, 0), exit_code);

    const markdown = try cyna.compat.readFileAlloc(std.testing.allocator, output, 1 << 20);
    defer std.testing.allocator.free(markdown);
    try std.testing.expect(std.mem.indexOf(u8, markdown, "# Demo API") != null);
    try std.testing.expect(std.mem.indexOf(u8, markdown, "Demo module.") != null);
    try std.testing.expect(std.mem.indexOf(u8, markdown, "## `demo.prelude`") != null);
    try std.testing.expect(std.mem.indexOf(u8, markdown, "List<T>") != null);
    try std.testing.expect(std.mem.indexOf(u8, markdown, "fn run(): void") != null);
    try std.testing.expect(std.mem.indexOf(u8, markdown, "hidden") == null);
    try std.testing.expectEqual(@as(u8, 0), try cyna.commands.doc.docCommand(std.testing.allocator, root, .{
        .output_path = output,
        .title = "Demo API",
        .check = true,
    }, &diagnostic_context));

    try cyna.compat.dirWriteFile(tmp.dir, .{ .sub_path = "api.md", .data = "stale\n" });
    try std.testing.expectEqual(@as(u8, 1), try cyna.commands.doc.docCommand(std.testing.allocator, root, .{
        .output_path = output,
        .title = "Demo API",
        .check = true,
    }, &diagnostic_context));
}

fn expectDoc(source: []const u8, maybe_span: ?cyna.doc_comments.Span, expected: []const u8) !void {
    const span = maybe_span orelse return error.MissingDocComment;
    const text = try cyna.doc_comments.render(std.testing.allocator, source, span);
    defer std.testing.allocator.free(text);
    try std.testing.expectEqualStrings(expected, text);
}

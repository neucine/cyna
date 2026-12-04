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

fn expectDoc(source: []const u8, maybe_span: ?cyna.doc_comments.Span, expected: []const u8) !void {
    const span = maybe_span orelse return error.MissingDocComment;
    const text = try cyna.doc_comments.render(std.testing.allocator, source, span);
    defer std.testing.allocator.free(text);
    try std.testing.expectEqualStrings(expected, text);
}

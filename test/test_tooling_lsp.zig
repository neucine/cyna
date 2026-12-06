const lsp_completion = @import("tooling/lsp/completion.zig");
const lsp_diagnostics = @import("tooling/lsp/diagnostics.zig");
const lsp_editor = @import("tooling/lsp/editor.zig");
const lsp_implementation = @import("tooling/lsp/implementation.zig");
const lsp_presentation = @import("tooling/lsp/presentation.zig");
const lsp_references = @import("tooling/lsp/references.zig");
const lsp_selection_range = @import("tooling/lsp/selection_range.zig");
const lsp_session = @import("tooling/lsp/session.zig");
const lsp_type_definition = @import("tooling/lsp/type_definition.zig");

test {
    _ = lsp_completion;
    _ = lsp_diagnostics;
    _ = lsp_editor;
    _ = lsp_implementation;
    _ = lsp_presentation;
    _ = lsp_references;
    _ = lsp_selection_range;
    _ = lsp_session;
    _ = lsp_type_definition;
}

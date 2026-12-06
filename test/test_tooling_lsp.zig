const lsp_completion = @import("tooling/lsp/completion.zig");
const lsp_call_hierarchy = @import("tooling/lsp/call_hierarchy.zig");
const lsp_code_actions = @import("tooling/lsp/code_actions.zig");
const lsp_diagnostics = @import("tooling/lsp/diagnostics.zig");
const lsp_editor = @import("tooling/lsp/editor.zig");
const lsp_implementation = @import("tooling/lsp/implementation.zig");
const lsp_presentation = @import("tooling/lsp/presentation.zig");
const lsp_references = @import("tooling/lsp/references.zig");
const lsp_selection_range = @import("tooling/lsp/selection_range.zig");
const lsp_semantic_tokens = @import("tooling/lsp/semantic_tokens.zig");
const lsp_session = @import("tooling/lsp/session.zig");
const lsp_type_definition = @import("tooling/lsp/type_definition.zig");
const lsp_workspace_symbols = @import("tooling/lsp/workspace_symbols.zig");

test {
    _ = lsp_completion;
    _ = lsp_call_hierarchy;
    _ = lsp_code_actions;
    _ = lsp_diagnostics;
    _ = lsp_editor;
    _ = lsp_implementation;
    _ = lsp_presentation;
    _ = lsp_references;
    _ = lsp_selection_range;
    _ = lsp_semantic_tokens;
    _ = lsp_session;
    _ = lsp_type_definition;
    _ = lsp_workspace_symbols;
}

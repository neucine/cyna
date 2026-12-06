# LSP

Coverage target: diagnostics, symbols, completion, signature help, formatting,
folding, selection ranges, links, inlay hints, references, rename,
implementation navigation, type definition, document lifecycle, imports,
call hierarchy, workspace symbols, partial source, and editor-facing responses.
Semantic tokens cover declarations, references, members, parameters, keywords,
strings, and numbers.
Code-action tests apply auto-import, protocol stub, and missing switch-arm
edits, then check the amended program with semantic analysis.

Sufficient coverage includes valid and invalid source, incremental changes,
multi-module workspaces, and stable JSON-RPC behavior.

Structured diagnostics cover the callable direct-argument refactor boundary
and preserve the supported direct-call/explicit-context alternatives in the
editor-facing message.

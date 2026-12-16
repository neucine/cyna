# Cyna 0.9.4 release notes

Cyna 0.9.4 is a patch release on the 0.9.0 preview. Pattern captures now
follow the ownership of the tested source instead of forcing every capture
into a read-only projection. This release also fixes cross-module diagnostic
source paths and restores `try` as an ordinary identifier.

## Pattern captures

- Capturing through a reference, an explicit borrow, or a projected place read
  aliases the active payload. The capture is read-only, owns no cleanup, and
  does not need an extra `&` after a projection such as `holder.slot`.
- Capturing a plain or shared payload from owned storage keeps its ordinary
  copy or shared-value behavior. The source keeps its value.
- Capturing an owned payload from owned storage moves the matching optional or
  union payload into the capture. The source slot is consumed and its duplicate
  cleanup is suppressed.
- Moved state is tracked per field and index across branches and loops.
  Disjoint fields remain usable, and assignment to the moved path or a parent
  clears the moved state.
- Temporaries and transferred result payloads move into a capture. Postfix `!`
  moves an owned success or error payload, and a catch rethrow transfers the
  failure trace without releasing it twice.
- `take` remains an ordinary place detachment independent of pattern capture.
  Use `.clone()` when an independent duplicate of an owned payload is needed.

## Diagnostics and identifiers

- Cross-module handoff diagnostics now report the source path of the module
  that contains the rejected expression. This covers borrowed method
  receivers, projected concurrency handles, and borrowed function arguments
  in both human-readable and compact output.
- `try` is accepted as an ordinary identifier when it does not begin prefix
  `try` syntax. Documentation now refers to the postfix `!` form for fallible
  results.

## Upgrade notes

- No syntax migration is required from 0.9.2.
- Code that uses a pattern capture with an owned source may need to test a
  reference (`&owner.slot`) when it wants a read-only alias that leaves the
  source available, or use `.clone()` when it needs an independent owner.
- Adjustments that wrapped a capture in `take` only to satisfy 0.9.3's forced
  projection rule can be removed. `take` remains available for deliberate
  place detachment.
- Rebuild native programs and refresh package lockfiles with Cyna 0.9.4.

See [0.9.3 release notes](release-0.9.3.md) for the previous release.

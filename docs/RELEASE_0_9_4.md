# Cyna 0.9.4 release notes

Cyna 0.9.4 is a patch release on the 0.9.0 preview. Pattern captures now
follow the ownership of the tested source instead of forcing every capture
into a read-only projection. This release also fixes cross-module diagnostic
source paths and restores `try` as an ordinary identifier.

## Pattern captures

- A reference subject aliases the storage it refers to, including explicit
  borrows and reference-returning lookups. The capture is read-only and owns
  no cleanup.
- A projected place read aliases an owned payload, so a projection such as
  `holder.slot` does not need an extra `&`. A plain or shared payload keeps its
  ordinary copy or shared-value behavior.
- Capturing an owned payload from an owned place, temporary, or transferred
  result moves the matching optional or union payload into the capture. The
  source slot is consumed and its duplicate cleanup is suppressed. A plain or
  shared payload keeps its ordinary copy or shared-value behavior.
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
- To read an owned value without moving it, test a reference (`&value`) or a
  projected place. Use `.clone()` when an independent duplicate is needed.
- Adjustments that wrapped a capture in `take` only to satisfy 0.9.3's forced
  projection rule can be removed. `take` remains available for deliberate
  place detachment.
- Rebuild native programs and refresh package lockfiles with Cyna 0.9.4.

See [0.9.3 release notes](RELEASE_0_9_3.md) for the previous release.

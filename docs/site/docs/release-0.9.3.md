# Cyna 0.9.3 release notes

Cyna 0.9.3 is a patch release on the 0.9.0 preview. Pattern captures now
project the matched payload instead of copying it, and several other
hidden copies are removed from generated code.

## Projected pattern captures

- When an `if` or `switch` pattern tests an owned payload in stable storage,
  the capture now names that stored payload instead of creating an owning
  snapshot. This covers optional, named-union, type-union, inline-error-union,
  and sparse-slot payloads.
- A projected capture can read the payload and its fields or elements and can
  be passed to borrowed parameters and methods. It creates no extra cleanup
  owner, including on early exits from the branch.
- Returning, storing, passing by value, or dropping a projected capture is
  rejected. Replacing or moving its owner, detaching the captured place, or
  changing an overlapping value is also rejected while the capture is live.
  Unrelated sibling fields remain writable.
- Use `.clone()` when an independent owned value is needed, or use `take` when
  the matching payload should be detached and moved.
- Captures from temporaries and explicit `take` expressions still move the
  payload into the capture. Plain values and shared values keep their ordinary
  copy behavior.

## Removed hidden copies

- Custom iterator hooks now move resource-owning iterator state and cursor
  values between `begin`, `next`, and `item` instead of copying them.
- Closure capture reads now read captured resources from their environment
  storage without copying them on each read.
- Postfix `!` on a named result carrier now moves the success payload instead
  of copying it.

## Upgrade notes

- No syntax migration is required from 0.9.2.
- Programs that returned, stored, passed to an owning parameter, or dropped a
  pattern capture must now use `.clone()` for an independent owner, or `take`
  to move the payload out of its source.
- Programs that changed or moved the source while a pattern capture was live
  must do so after the capture branch ends.
- Rebuild native programs and refresh package lockfiles with Cyna 0.9.3.

See [0.9.2 release notes](release-0.9.2.md) for the previous release.

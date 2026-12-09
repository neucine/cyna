# Checked ownership core

This page describes a machine-checked proof about Cyna's ownership rules. It
answers one question: if the ownership rules accept a program, can that program
break the guarantees the rules promise? For a small, explicitly defined core of
the language, the answer is proved: no.

Read it as a result about the *rules*. It is not a statement that the Cyna
compiler implements those rules. That question is separate, and nothing on this
page depends on it.

The proof is written in Lean 4 in [proofs/ownership](../proofs/ownership/README.md).
The rest of this page explains what it says, what it needs you to accept, and
what it does not cover.

## What is proved

The core has two independent descriptions of a program's state:

- **Static rules**: what the ownership checker looks at. Slots are unavailable,
  empty, or full; aliases and views point at places; an alias carries an access
  level.
- **Concrete runtime**: a small machine with slots, storage cells, allocation
  identities, and alias and view tables. Its step function is total and returns
  a fault when a slot is unavailable, an optional check fails, or an alias
  points at released storage.

The runtime never consults the static rules. That independence is the point:
the proof is a real correspondence between two definitions, not a restatement of
one in terms of the other.

The main result says:

> If the static rules accept a finite instruction sequence from the empty state,
> then some concrete runtime execution runs it to completion, and the final
> state satisfies the ownership guarantees.

The same holds at every prefix of the program, not just at the end.

### The guarantees, in plain terms

- **One owner per value.** No two places can both claim the same allocation.
- **Initialized storage is real.** Every full slot has a live payload, and every
  live payload belongs to exactly one full slot.
- **Borrows stay live.** Every accepted alias and view is backed by storage that
  is actually alive, so reading through it cannot reach released memory.
- **Capabilities only narrow.** A borrow never has more access than the place it
  borrows from.
- **Access stays consistent.** One identity is never both an alias and a view,
  and every live alias records the place it borrows.
- **Take and drop behave.** An accepted `take` succeeds, empties its source, and
  installs the source's previous slot at the destination. An accepted `drop`
  succeeds, makes the place unavailable, and releases its payload.

### Control flow

Branches and loops are covered by the same argument. An accepted flow never
faults. Where it finishes, the static states it could finish in are all related
to the actual machine state and carry the same guarantees. "Finishes" is
explicit: the loop interpreter is bounded by a fuel counter, so the theorem
states a guarantee conditional on reaching an end state rather than assuming
termination.

### Cleanup

For a finite layout — record fields, dense and sparse storage, optionals, and
nested structures — the proof generates a cleanup program and establishes
three things together:

- it runs successfully and leaves every declared place unavailable;
- every declared place is visited exactly once;
- every child is visited before its enclosing place.

It also proves that every intermediate state of that cleanup is valid. While
children are being released, the enclosing place is still full and consistent;
cleanup never passes through a broken state.

## Two write rules, deliberately different

The model separates writing through an alias from writing a place directly, and
the difference matters for what the checker must reject.

- **Writing through an alias.** Overlapping aliases stay usable and observe the
  new value. This matches the rule that a read-only alias does not freeze the
  referent. A carrier write excludes overlapping *views*, because a mutation can
  invalidate a view.
- **Writing a place directly.** This is not the carrier case, so it excludes
  every overlapping alias and view. A live conflicting borrow blocks a direct
  projected write.

Forbidding overlapping aliases in the first case would be a different language,
and it would make accepted alias writes vacuous. The proof makes the distinction
explicit rather than leaving it to prose.

## What makes the result non-trivial

A set of rules that accepts nothing is trivially safe. The proof includes a
concrete program that allocates a value, takes a writable borrow, writes through
the alias, retires it, writes the place directly, and drops it. That program is
proved accepted, and the main theorem is then applied to recover its actual
final machine state. Acceptance is real, not empty.

## What you must accept to use the result

These are the assumptions a reader has to grant. None is a claim about the
compiler.

- **Lean's logic and kernel**, including how it treats inductive definitions and
  termination proofs. The proof uses only Lean's standard axioms
  (`propext`, `Classical.choice`, `Quot.sound`); there are no `sorry`s, no
  `admit`s, and no project-declared axioms.
- **The definitions themselves.** Places, overlap, layout entries, and the step
  function are the definitions being proved about. If the model differs from
  what Cyna actually means, the theorem describes the model, not the language.
- **Supplied tables.** The typing context and layout declarations are inputs.
  The proof covers rules applied against those tables; it does not prove that a
  parser or resolver computes them from source text.
- **Starting state and structural checks.** Closed programs start from the empty
  state. Structured layouts additionally require the declared places, a root
  entry, prefix-closed paths, and no duplicate paths. These are checks on the
  source structure, not assumptions that runtime success just happens.
- **Simple payloads.** Values are natural numbers. The proof is about ownership
  and storage initialization, not type safety or destructor bodies.
- **Fresh identities.** Aliases and views use numeric identities with a
  freshness requirement. Allocating those identities is a source-level concern,
  not something the theorem proves about a compiler service.

## What is not covered

- **The compiler.** Parsing, resolution, borrow inference, lowering, code
  generation, and binary behavior are outside the proof. A theorem about the
  rules says nothing about whether the compiler computes them.
- **Calls and recursion.** The control-flow model is a finite interpreter. There
  are no unbounded function calls or general recursion.
- **Concurrency.** Threads, `Send` boundaries, and async scheduling are not
  modelled.
- **General ownership graphs.** Cleanup termination is structural over a finite
  layout. The proof makes no claim about detecting cycles in an arbitrary
  ownership graph.
- **Destructor bodies and effects** beyond releasing a place and its payload.
- **Packed fields, union payloads, pointer arithmetic, raw pointers,** and
  external C memory.
- **Conservative rejection.** Soundness permits rejecting safe programs. The
  proof does not claim the rules accept everything that is safe.

## How the result is checked

The theory has one checked entry point that builds with Lean 4.36.0. The proof
reports no proof placeholders or custom axioms, and an axiom audit of every
public theorem lists only Lean's standard axioms. The repository keeps the
engineering record, the probe history, and the conformance fixtures separate
from the theorem; the theorem imports none of them, so an error in an older
experiment cannot weaken it.

Passing conformance fixtures are evidence that the compiler agrees with the
rules on particular programs. They are examples, not a proof that it agrees on
all programs, and the theory does not depend on them.

## Why this matters

The useful product today is precision. The rules are no longer prose that can
hide a contradiction: they are total functions with defined behavior in every
state, and the places where two rules differ are now explicit. That turns "is
the compiler sound?" — which cannot be answered directly — into a list of
concrete questions about the checker and the generated code.

Turning this into a guarantee about Cyna itself needs a separate refinement
argument: that the checker accepts only programs the core rules accept, with the
structural premises discharged, and that compiled execution behaves as the core
runtime does. That work is an implementation question, and it is where the
remaining risk lives.

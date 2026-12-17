# Cyna terminology

This glossary explains the terms Cyna uses for values, storage, and ownership.
For the language rules, see the [spec](spec.md). For how the compiler checks
those rules, see [semantics](semantics.md).

## The mental model

An owned value can live in a subplace and own storage of its own. In this
example, `box.items` owns the buffer that holds its elements. Responsibility
for cleaning up the buffer is attached to the root, `box`. When Cyna cleans
up `box`, it cleans up `items` and releases the buffer.

```cyna
struct Box { items: [:]i32; count: i32; }
var box = Box { items: [40, 2], count: 2 };
```

### Follow the path

A **binding** gives you a name to start from. Here, `box` names the **root
place**. Follow the branches to find a **subplace**. Each branch is a
**projection step**.

```text
box                        whole Box
├─ .items                  owned buffer
│  ├─ [0]                  integer 40
│  └─ [1]                  integer 2
└─ .count                  integer 2
```

Stop at the root for `box`, follow one step for `box.items`, or follow two
steps for `box.items[0]`. Each expression identifies a **place**, a location
that holds a value.

### Choose what to do there

Each row starts with a fresh `box` as shown above.

| Code | What happens |
| --- | --- |
| `var n = box.items[0];` | Copies the integer into `n`. |
| `const ref = &box.items;` | Binds an alias to the buffer field. Cleanup stays with `box`. |
| `var items = box.items;` | Rejected. This would move an owned field out of `box`. |
| `var other = box;` | Hands off the whole `Box`, including buffer cleanup. `box` becomes unavailable. |

In `&box.items`, `.items` selects the field and `&` borrows that field.
`ref` names its own local place, which holds the alias.

```text
box ── .items ──> box.items
                     ↑
ref ── alias ────────┘
```

### What triggers each operation

| When you write | What Cyna does |
| --- | --- |
| A new binding or ordinary assignment, such as `var b = a` or `b = a` | Copies a plain value, shares a shared value, or hands off a whole owned local. Replacing a live owned value also cleans up the old value. |
| A by-value argument or return, such as `consume(a)` or `return a` | Applies the same copy, share, or handoff rules. An owned subplace cannot be handed off by naming it here. |
| A borrow or slice, such as `&box.items` or `box.items[..]` | Gives access to existing storage. Cleanup stays with the owner. |
| A payload capture, such as `if slot is items` | On a match, an owned payload moves out of an owned local `slot`. A match on `holder.slot` or `&slot` gives read-only access to the owned payload in place. Plain and shared payloads copy or share. |
| A local destructuring binding, such as `const { items } = box` | Moves the whole `Box` into a hidden local binding that handles cleanup. `items` gives read-only access to the field there. The original `box` is unavailable, including `box.count`. |
| A call to `.clone()` on a value whose type implements `Clone` | Produces another value according to that type's contract. |
| `take holder.slot`, where `slot` is a writable optional field | Extracts the current optional value with its cleanup responsibility and leaves the field empty. |
| `drop box` or the end of the owner's lifetime | Cleans up the live owned value and the storage it owns. |

### Where the bytes live

The tree shows how you reach each place in Cyna. In memory, the buffer's
bookkeeping lives in the `items` field and its elements can live in a separate
heap allocation.

```text
Box value                     heap allocation
[ items bookkeeping ] ──────> [ 40 ][ 2 ]
```

The path `box.items[0]` still reaches the first element. Handing off `box`
passes along the buffer and its cleanup responsibility without copying the
elements.

## Value behavior

Value behavior is a property of a type's values. It answers what assignment
does and who performs cleanup. These are the three behavior classes, not
source keywords or separate kinds of expression:

| Class | Assignment | Cleanup | Examples |
| --- | --- | --- | --- |
| plain | copies the value | no compiler-tracked cleanup | `i32`, `bool`, plain structs |
| shared | shares backing or another claim | releases each claim according to the type's contract | `string`, `Arc<T>` |
| owned | hands off cleanup responsibility; the source becomes unavailable | one active holder ends the value's lifetime | `^T`, `[:]T`, `List<T>` |

**Composite value** describes a value's structure, not a fourth behavior class.
A struct is a composite value: assignment applies each field's behavior
recursively. A struct of plain fields copies. Shared fields preserve another
claim according to their types. If any field is owned, assignment hands off
that field and makes the source struct unavailable as a whole. Alias and view
fields copy their carriers while retaining their dependence on source storage.
The same rules apply through nested structs.

**Owned value** names the broad class. **Owned pointer** names only `^T`.
Use **plain value** for the class; “copy value” can describe an operation but
should not name a competing class. Avoid “resource value” as another name for
the owned class; *resource* remains an ordinary word for external resources.

**Owned** describes how a value behaves. It does not mean that the value must
live in a root place or stand alone. A field can hold an owned value while it
remains part of its containing owner. See
[Places and projections](#places-and-projections) for how a subplace is reached
and when an operation produces a separate owned value.

`@ownership.owned` is a trusted std/core declaration attribute that assigns
owned behavior to a struct. `@ownership.shared` marks a non-generic,
single-field handle struct that implements `std.prelude.SharedHandle`; its
`retain` and `release` functions supply the copy and cleanup behavior. Neither
attribute adds a new behavior class.

## Access forms

These terms describe how a value gives you access to storage. For an alias or
view, Cyna tracks where the borrowed storage comes from. It also tracks
whether you can write through that access. For example, `&T` allows writes
through the alias, and `&const T` gives read-only access.

| Term | Meaning |
| --- | --- |
| direct value | A value used through its own binding or place. |
| alias pointer | `&T` or `&const T`: non-owning access to one existing place. |
| slice | `[]T` or `[]const T`: a non-owning pointer-and-length range view. |
| view | General non-owning access to existing storage; a slice is a range view. |
| raw pointer | `*T` and qualified forms: an address used at low-level or foreign boundaries, outside safe provenance checks. |

**Borrow** is a semantic operation: forming non-owning access to existing
storage. The source expression `&place` explicitly forms an alias borrow;
slice and other view-producing expressions can also form borrowed access.
Thus “borrow” in this table is not an additional pointer type or a Cyna
keyword. **Borrowed** describes an alias or view's dependency on its source
storage; it is not a fourth value behavior class. Copying an alias or view
copies the carrier, not its source.

A **borrowed projection value** refers back to the storage selected by a
projection. For example, `&box.items` borrows the field, and `box.items[..]`
borrows a range of elements. Cyna tracks those dependencies and can reject
operations that would invalidate a borrow still in use.

## Operations

| Operation | Meaning |
| --- | --- |
| copy | Duplicate a plain value, address, alias, or view according to its type; copying a view does not copy storage. |
| share | Preserve another claim or shared backing according to the shared type's contract. |
| handoff | Pass an owned value's cleanup responsibility to a new holder; the source becomes unavailable. |
| clone | Call `.clone()` to create another value according to `Clone`; the result follows its type's behavior. |
| borrow | Form non-owning access without passing cleanup responsibility. |
| detach | Extract from a place with a defined valid post-state; `take` detaches from a writable optional place. |
| remove | Use a named container operation with its own detachment policy, such as `pop()` or `remove(key)`. |
| drop | End the lifetime of an owned value and clean up the resources it owns. |

The compiler's internal IR `move` may consume shared claims or temporaries as
well as owned values, so it is broader than a source-language handoff.
**Transfer function** means a checker state transition, not an ownership
operation.

## Places and projections

A place has a root and a path. The root itself has an empty path.
For `box.items[0]`, the root is `box` and the path has two steps,
`.items` and `[0]`. The path selects a place. The surrounding operation
determines whether that place is read, borrowed, or updated.

| Term | Meaning |
| --- | --- |
| binding | A name attached to a value, such as `x` in `var x = ...`. |
| value | The data an expression produces or a place holds; it may refer to heap storage. A value is not the location holding it. |
| place | A semantic storage location that an expression identifies, such as the location denoted by `x`, `x.field`, or `xs[i]`. Whether it can be written depends on access and context. |
| root place | The starting storage location, such as `box`. A root can hold an owned value, a plain value, or an alias such as `ref`. |
| projection | A semantic step from a base place or value to a subplace or derived view, expressed by syntax such as `.field`, `[i]`, or `[..]`. |
| projected subplace | A location reached by a projection, such as `box.items` or `box.items[i]`. |

Some local `const` declarations and patterns can bind a read-only projection
without spelling `&`. The binding still depends on the original owner. See
[Narrowing and projection](spec.md#93-narrowing-and-projection).

## Storage forms

| Term | Meaning |
| --- | --- |
| fixed array | `[N]T`: inline storage whose length is known at compile time. |
| dense storage | `[:]T`: owned storage whose capacity can vary at runtime. Its live elements occupy consecutive slots starting at index zero. |
| sparse storage | `[;]T`: owned storage whose capacity is known at runtime. Each slot can be occupied or empty. |
| container | A library type such as `List<T>`, `Map<K, V>`, `Set<T>`, or `SlotMap<T>` built on storage foundations. |
| external handle | A copied token such as an OS handle, cleaned up by an explicit API protocol. |

`[:]T` may have unused capacity, and `push` may grow it. Choose `List<T>` for
the general-purpose growable collection API.

## Type unions and dispatch

| Term | Meaning |
| --- | --- |
| type union | A closed set of concrete types used as one runtime value, declared with `union`. The payload type is the tag. |
| open generic | A generic parameter whose domain is open to any conforming type, declared with `T`, `T: Protocol`, or a protocol set such as `T: A & B`. |
| closed generic | A generic parameter whose domain is one named type union's alternatives, declared with `T: UnionName`. Exact type tests are allowed only on closed generics. |
| union dispatch | A pattern that gives a type union one protocol by deriving a conformance for the union and forwarding each protocol method to the active variant. The set of variants stays closed. |
| derived union conformance | An `impl Union: Protocol;` declaration that declares no method bodies. It implements union dispatch by forwarding to each variant's own implementation; every forwarded method must take a value `Self` receiver. |

## Document roles

- [Spec](spec.md): normative source-language behavior and syntax.
- [Semantics](semantics.md): place, access, provenance, and checker rules.
- [Status](status.md): implemented features and known limitations.
- [Guide](guide.md) and [cheatsheet](cheatsheet.md): recommended style and
  quick syntax, respectively.

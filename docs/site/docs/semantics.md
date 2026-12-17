# Cyna Semantics

This guide explains how Cyna finds a value in storage, decides whether an
operation copies, borrows, or moves it, and knows when to clean it up. Use the
[language spec](spec.md) for the rules and the [glossary](glossary.md) for
definitions.

## Start with the place

A **place** is a location that holds a value. A binding such as `box` names
a root place. Follow a field or index to reach a subplace. Each step is a
**projection**.

```text
box                 root place
└─ .items           field that owns a buffer
   ├─ [0]           first element in the buffer
   └─ [1]           second element in the buffer
```

This tree describes the path you use in Cyna. The buffer's elements can live
in a separate heap allocation. Cleaning up the root `box` cleans up its
`items` field and releases the buffer.

The same path can be used in different operations. Reading `box.items[0]`
copies an integer. In `&box.items`, the path selects the field and `&`
borrows that field. Moving the whole `box` passes cleanup to the new owner.
See [places and projections](spec.md#160-places-projections-and-uses).

## Follow the owner through a binding

```cyna
struct Box { items: [:]i32; count: i32; }

fn sum(): i32 {
    var box = Box { items: [40, 2], count: 2 };
    const { items } = box;
    return items[0] + items[1];
}
```

Destructuring moves the whole `Box` into a hidden local binding that handles
cleanup. The name `items` gives read-only access to the field in that binding.
The original `box` is unavailable after the declaration, including
`box.count`. The `count` field still exists in the moved value.

To borrow the field while keeping `box` available, write
`const items = &box.items;`. The new binding holds an alias and cleanup
stays with `box`. Some local `const` declarations can also bind a read-only
projection directly, as in `const items = box.items;`. See
[declarations](spec.md#4-declarations) and
[narrowing and projection](spec.md#93-narrowing-and-projection).

## Check what a capture tests

When a match binds an owned payload, Cyna checks how the subject was reached.

| Subject | What the capture gets |
| --- | --- |
| An owned local optional, such as `if slot is items` | The payload moves to `items`, which handles its cleanup. |
| A projected optional, such as `if holder.slot is items` | Read-only access to the payload in place. Cleanup stays with the owner. |
| A reference, such as `if &slot is items` | Read-only access to the referenced payload. Cleanup stays with the owner. |

Plain and shared payloads copy or share when captured from an owned value or
projected read. Matching through a reference gives read-only access. A failed
match leaves the source unchanged.

Use `take` to extract an optional value from a supported writable place and
leave that place empty. For example, `take holder.slot` can extract the
optional field's value while leaving `holder` available. See
[optional and union captures](spec.md#93-narrowing-and-projection) and
[optional detachment](spec.md#171-take-and-optional-places).

## Follow the borrow to its source

Cyna tracks the source places that a borrow can refer to. This information is
called **provenance**. A new name for an alias or slice keeps that dependency.
Returning a view into a local array is rejected because the array's storage
ends with the function call. Returning a subslice of a slice parameter can
preserve the caller's storage dependency.

```cyna
fn first_half(values: []const i32): []const i32 {
    return values[0 .. values.len() / 2];
}
```

A live borrow can block an operation that would invalidate it, such as moving
its owner or growing a buffer that it views. A deferred use keeps the borrow
live through the deferred action. At a point reached from several branches,
Cyna carries the possible sources forward and checks uses against them.

Access through `&T` permits writes. Access through `&const T` permits reads.
Field and index steps preserve the access granted by their source. A field
that stores an alias or slice value keeps the access granted by that stored
value when it is read. See [views and invalidation](spec.md#16-views-mutation-and-invalidation).

## What the ownership proof covers

The Lean model proves that accepted operations preserve key safety properties
in a defined ownership core. It covers unique ownership of allocations, live
storage behind borrows, access restrictions, and cleanup for finite layouts.
Its scope leaves out compiler correctness and language features such as union
payload capture, general calls, and concurrency.

Read the [proof overview](https://github.com/neucine/cyna/blob/master/docs/OWNERSHIP_PROOF.md)
for the guarantees and assumptions, or browse the
[Lean ownership model](https://github.com/neucine/cyna/tree/master/proofs/ownership)
for the precise definitions and theorems.

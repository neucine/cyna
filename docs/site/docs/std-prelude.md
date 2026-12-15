# Language and prelude

These APIs are part of the language or the automatically loaded
`std.prelude`. They need no explicit import.

Available on all bundled targets.

## Types

### `string`

An immutable, valid UTF-8 value with shared backing storage. Constructing a
`string` from bytes is fallible. Cloning, interpolation, and valid text slices
preserve the invariant without validation.

### `Utf8Error`, `Utf8Issue`, and `SliceError`

`Utf8Error` identifies why bytes are not valid UTF-8. `Utf8Issue` pairs that
reason with a zero-based byte offset. `SliceError.invalid_boundary` reports a
string slice endpoint outside the string or inside a UTF-8 character.

### `List<T>`

A growable sequence with indexed access.

### `Set<T: Equal & Hash>` and `Map<K: Equal & Hash, V>`

Hash-indexed collections. Set elements and map keys must implement `Equal` and
`Hash`. Equal values must produce the same hash.

### `SlotMap<T>` and `SlotMapKey`

A sparse map that returns stable keys. A key stays meaningful until its value
is removed.

### `Chars`

Unicode scalar-value iteration over a string.

### Builtin protocol coverage

The prelude implements `Equal`, `Hash`, `Clone`, `FromString`, and `ToString`
for the common integer widths and `isize`/`usize`. Integer `FromString` accepts
strict base-10 text; `ToString` produces decimal text. Unusual fixed widths
such as `u3` remain valid integer types, but they do not automatically
implement these protocols.

`FromString` also covers `bool`, `string`, `char`, `f32`, and `f64`. `bool`
accepts `true`, `false`, `yes`, `no`, `1`, `0`, `on`, and `off`. `char`
accepts exactly one Unicode scalar value. Floating-point parsing accepts
ordinary decimal text and requires the whole input to be valid; empty text and
trailing characters are rejected. `ToString` covers `bool`, `string`, `char`,
`f32`, and `f64` as well, so conversion stays symmetric.

Floating-point `FromString` is available on hosted targets. Freestanding
targets that do not support the C floating-point ABI report
`ParseError.invalid` for float text.

`Hash` is implemented for all common integer widths, `isize`/`usize`, `bool`,
`string`, `char`, `f32`, and `f64`. Floating-point equality treats `0.0` and
`-0.0` as equal, and their hashes agree. `NaN` is not a usable map key or set
element because `NaN != NaN` breaks the equality contract.

### Iterator types

`ListIter<T>`, `SetIter<T>`, `MapKeys<K, V>`, `MapValues<K, V>`, and the
corresponding iterator structs are returned by the collection `iter` methods.

## Static functions

The first four entries are language builtins. The rest are prelude
constructors and associated functions.

| Function | Signature | Description |
| --- | --- | --- |
| `print` | `print(value): void` | Writes a value without a trailing newline. |
| `println` | `println(value): void` | Writes a value followed by a newline. |
| `eprint` | `eprint(value): void` | Writes a value to standard error. |
| `eprintln` | `eprintln(value): void` | Writes a value and newline to standard error. |
| `assert` | `assert(condition: bool): void` | Stops the program when the condition is false. |
| `panic` | `panic(message: string): void` | Writes a panic message and aborts. |
| `string.from` | `fn from(bytes: []const u8): string ! Utf8Error` | Validates bytes and creates owned string backing. |
| `list` | `fn list<T>(): List<T>` | Creates an empty list. |
| `list_from` | `fn list_from<T>(items: [:]T): List<T>` | Creates a list from dense storage. |
| `set` | `fn set<T: Equal & Hash>(): Set<T>` | Creates an empty set. |
| `map` | `fn map<K: Equal & Hash, V>(): Map<K, V>` | Creates an empty map. |
| `slot_map` | `fn slot_map<T>(): SlotMap<T>` | Creates an empty slot map. |

`print` and `println` use the `std.io` stdout channel. `eprint` and `eprintln` use stderr. [std.io](std-io.md) can redirect each channel.

## Instance methods

### `string`

| Method | Signature | Description |
| --- | --- | --- |
| `len` | `fn len(self: &const string): usize` | Returns the byte length. |
| `is_empty` | `fn is_empty(self: &const string): bool` | Reports whether the byte length is zero. |
| `bytes` | `fn bytes(self: &const string): []const u8` | Borrows the UTF-8 bytes. |
| `chars` | `fn chars(self: string): Chars` | Iterates Unicode scalar values. |
| `starts_with` | `fn starts_with(self: &const string, prefix: string): bool` | Checks a byte prefix. |
| `ends_with` | `fn ends_with(self: &const string, suffix: string): bool` | Checks a byte suffix. |
| `contains` | `fn contains(self: &const string, needle: string): bool` | Reports whether the needle occurs. |
| `find` | `fn find(self: &const string, needle: string): ?usize` | Returns the first byte offset, or `none`. |
| `rfind` | `fn rfind(self: &const string, needle: string): ?usize` | Returns the last byte offset, or `none`. |
| `slice` | `fn slice(self: &const string, start: usize, end: usize): string` | Slices by byte offsets. Traps when a range endpoint is out of range or splits a character. |
| `try_slice` | `fn try_slice(self: &const string, start: usize, end: usize): string ! SliceError` | Slices by byte offsets after checking the range and character boundaries. |

Use `clone()` when the input is already a `string`, interpolation for newly
formatted text, and byte slices for arbitrary binary data.

### `List<T>`

| Method | Signature | Description |
| --- | --- | --- |
| `len` | `fn len(self: &const List<T>): usize` | Returns the element count. |
| `is_empty` | `fn is_empty(self: &const List<T>): bool` | Reports whether the list has no elements. |
| `clear` | `fn clear(self: &List<T>): void` | Removes all elements. |
| `reserve` | `fn reserve(self: &List<T>, capacity: usize): void` | Grows capacity without adding elements. |
| `push` | `fn push(self: &List<T>, value: T): void` | Appends one element. |
| `pop` | `fn pop(self: &List<T>): T` | Removes and returns the last element. |
| `pop_optional` | `fn pop_optional(self: &List<T>): ?T` | Removes and returns the last element, or `none` when the list is empty. |
| `get_mut` | `fn get_mut(self: &List<T>, index: usize): &T` | Borrows one element for mutation. |
| `view` | `fn view(self: &const List<T>): []const T` | Borrows all elements as a read-only slice. |
| `view_mut` | `fn view_mut(self: &List<T>): []T` | Borrows all elements as a mutable slice. |
| `index` | `fn index(self: &const List<T>, index: usize): &const T` | Index syntax for reading. |
| `index_set` | `fn index_set(self: &List<T>, index: usize, value: T): void` | Index syntax for assignment. |

`List.pop` requires a non-empty list and traps otherwise. Use `pop_optional`
when emptiness is part of the caller's contract. `get_mut`, `index`, and
`index_set` require a valid index.

### `Set<T>`

| Method | Signature | Description |
| --- | --- | --- |
| `len` | `fn len(self: &const Set<T>): usize` | Returns the element count. |
| `is_empty` | `fn is_empty(self: &const Set<T>): bool` | Reports whether the set has no elements. |
| `clear` | `fn clear(self: &Set<T>): void` | Removes all elements. |
| `contains` | `fn contains(self: &const Set<T>, value: T): bool` | Checks membership. |
| `add` | `fn add(self: &Set<T>, value: T): void` | Adds an element. |
| `remove` | `fn remove(self: &Set<T>, value: T): bool` | Removes an element and reports whether it was present. |
| `index` | `fn index(self: &const Set<T>, index: usize): &const T` | Borrows an element by iteration position. |

Use `for element in set` to visit borrowed elements without copying them.
`Set.remove` releases the removed element and keeps existing slot positions
stable.

### `Map<K, V>`

| Method | Signature | Description |
| --- | --- | --- |
| `len` | `fn len(self: &const Map<K, V>): usize` | Returns the entry count. |
| `is_empty` | `fn is_empty(self: &const Map<K, V>): bool` | Reports whether the map has no entries. |
| `clear` | `fn clear(self: &Map<K, V>): void` | Removes all entries. |
| `contains` | `fn contains(self: &const Map<K, V>, key: K): bool` | Checks whether a key exists. |
| `find_index` | `fn find_index(self: &const Map<K, V>, key: K): ?usize` | Returns the slot position, or `none` when the key is absent. |
| `keys` | `fn keys(self: &const Map<K, V>): MapKeys<K, V>` | Returns keys in iteration order. |
| `values` | `fn values(self: &const Map<K, V>): MapValues<K, V>` | Returns values in iteration order. |
| `index` | `fn index(self: &const Map<K, V>, key: K): &const V` | Borrows the value for a key. |
| `index_set` | `fn index_set(self: &Map<K, V>, key: K, value: V): void` | Inserts or replaces through index syntax. |
| `remove` | `fn remove(self: &Map<K, V>, key: K): ?V` | Removes an entry and returns its value, or `none` when the key is absent. |

`Map.index` performs an indexed lookup and returns a borrowed `&const V`
without copying the value. `find_index` returns the stable slot position for
callers that need it, and `contains` checks membership without returning a
value. `Map.index` requires a present key; use `contains` or `find_index` when
absence is expected.

Use `for entry in map` to visit borrowed entries directly; it does not build a
key or value snapshot. `Map.keys()` and `Map.values()` still return snapshots
ordered by slot positions, but they are sized for the current entry count
rather than the historical sparse capacity. `Map.remove` releases the stored
key and returns the value, so it can be used for owned keys and values.

Lookup, insertion, and removal are hash-indexed. Average cost depends on the
hash distribution; a custom key whose `Equal` and `Hash` cache poorly can
collide with every other key.

### `SlotMap<T>`

| Method | Signature | Description |
| --- | --- | --- |
| `len` | `fn len(self: &const SlotMap<T>): usize` | Returns the value count. |
| `is_empty` | `fn is_empty(self: &const SlotMap<T>): bool` | Reports whether the slot map has no values. |
| `reserve` | `fn reserve(self: &SlotMap<T>, capacity: usize): void` | Grows capacity. |
| `clear` | `fn clear(self: &SlotMap<T>): void` | Removes all values. |
| `contains` | `fn contains(self: &const SlotMap<T>, key: SlotMapKey): bool` | Checks whether a key is live. |
| `insert` | `fn insert(self: &SlotMap<T>, value: T): SlotMapKey` | Stores a value and returns its key. |
| `remove` | `fn remove(self: &SlotMap<T>, key: SlotMapKey): ?T` | Removes a value, or returns `none`. |

## Protocols

| Protocol | Meaning |
| --- | --- |
| `Equal` | Defines value equality. Values considered equal must return the same hash when used as map keys or set elements. |
| `Order` | Defines a total order with `compare(other): Ordering`. Implemented for integers, `bool` (`false` before `true`), and `string` (lexicographic UTF-8 bytes). |
| `Ordering` | Result of `Order.compare`: `less`, `equal`, or `greater`. |
| `Hash` | Defines a hash for types used by hash-indexed APIs. Equal values must hash equally. |
| `Clone` | Defines how a type produces another value with the same contents. |
| `FromString` | `fn from_string(text: string): Self ! Self.Error` converts text to the subject type. Use the generic entry point in `std.parse`. |
| `ToString` | `fn to_string(self: &const Self): string` produces the ordinary text used by interpolation. |

`Clone` is what makes `.clone()` available. For `string`, cloning creates
independent backing. For standard collections, cloning follows the element
type's clone behavior.

`ParseError.invalid` means the text does not follow the type's accepted syntax.
`ParseError.overflow` means the value cannot fit in the target type. Both are
defined by the prelude because they cover the builtin integer implementations.
A user type may define another error enum for its own `FromString`
implementation.

## Example

```cyna
var names: List<string> = list<string>();
names.push("Ada");
names.push("Ken");

if names.len() == 2 and names[0] == "Ada" {
    names[1] = "Grace";
}

const text = "Cyna API";
const first_space = text.find(" ");
assert(first_space == 4);
```

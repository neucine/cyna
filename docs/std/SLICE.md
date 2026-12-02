# std.slice

`std.slice` provides search, sorting, and mutation on slices. Search works with
any element type that implements `Equal`, and sorting works with any element
type that implements `Order` or with a comparator. `fill`, `zero`, and
`copy_into` operate on bytes.

Available on all bundled targets.

```cyna
import std.slice;
import { Stability } from std.slice;

var numbers: [5]i32 = [4, 2, 1, 2, 2];
slice.sort<i32>(numbers[..], stability = Stability.stable);

const target: i32 = 2;
const result = slice.binary_search<i32>(numbers[..], &target);
// result.index is 1; result.found is true.
```

| Function | Signature | Use |
| --- | --- | --- |
| `index_of` | `fn index_of<T: Equal>(haystack: []const T, needle: []const T): ?usize` | First matching position; empty needle returns `0`. |
| `contains` | `fn contains<T: Equal>(haystack: []const T, needle: []const T): bool` | Whether the needle occurs. |
| `starts_with` | `fn starts_with<T: Equal>(haystack: []const T, prefix: []const T): bool` | Whether the prefix matches. |
| `ends_with` | `fn ends_with<T: Equal>(haystack: []const T, suffix: []const T): bool` | Whether the suffix matches. |
| `fill` | `fn fill(dest: []u8, value: u8): void` | Set every destination byte. |
| `zero` | `fn zero(dest: []u8): void` | Set every destination byte to zero. |
| `copy_into` | `fn copy_into(dest: []u8, source: []const u8): void ! CopyError` | Copy bytes into the beginning of `dest`. |
| `binary_search` | `fn binary_search<T: Order>(items: []const T, value: &const T): SearchResult` | Search using `T.compare`. |
| `binary_search_by` | `fn binary_search_by<T>(items: []const T, value: &const T, compare: fn (&const T, &const T): Ordering): SearchResult` | Search using an alternate order. |
| `swap` | `fn swap<T>(items: []T, left: usize, right: usize): void` | Exchange two elements without cloning or dropping them. |
| `sort` | `fn sort<T: Order>(items: []T, stability: Stability = Stability.stable): void` | Sort in place using `T.compare`. |
| `sort_by` | `fn sort_by<T>(items: []T, compare: fn (&const T, &const T): Ordering, stability: Stability = Stability.stable): void` | Sort in place using an alternate order. |

`Stability` has `stable` and `unstable` cases. Stable is the default. Stable
sorting keeps equal values in their original relative order. Unstable sorting
does not keep that order, and use `Stability.unstable` when that guarantee is
not needed.

The stable path performs `O(n log n)` comparisons and element exchanges. It
uses two `usize` index lists, each containing `n` entries. The unstable path
uses in-place heap sort: `O(n log n)` comparisons and exchanges with constant
auxiliary storage.

The implementation exchanges dense slice elements directly. It never needs to
clone elements, so resource-owning values keep their identity and are dropped
exactly once. `swap` traps unless both indexes are within bounds. Sorting an
empty or one-element slice does nothing.

`SearchResult` has `index: usize` and `found: bool`. When a value occurs more
than once, `index` is its first position. When absent, `index` is where the
value could be inserted while preserving order; it may equal `items.len()`.
An empty slice returns `{ index: 0, found: false }`.

The input must already be sorted by the same order used for the search. The
function does not sort or validate it. The comparator must return
`Ordering.less`, `Ordering.equal`, or `Ordering.greater` consistently for the
same pair of values.

`CopyError.destination_too_small` means the destination cannot hold the
source. `copy_into` does not support overlapping ranges. Generic mutation is
limited to `swap` and the two sorting functions until wider replacement rules
are specified.

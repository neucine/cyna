# std.simd

`vector<T, N>` holds `N` numeric values of type `T`. Each position is called
a lane. Choose a lane count that fits the element type.

| Element type | Lane counts |
| --- | --- |
| `i8`, `u8`, `i16`, `u16`, `i32`, `u32`, `f32` | 2, 4, 8, 16 |
| `i64`, `u64`, `f64` | 2, 4, 8 |

`mask<N>` holds one Boolean per lane for 2, 4, 8 or 16 lanes. It records
which lanes a comparison or masked operation affects.

The largest numeric vector is 512 bits. A wide vector may use several
hardware instructions.

The operators `+`, `-`, `*` and `/` work on corresponding lanes of two
vectors of the same type. Comparisons produce a `mask<N>` with
one result per lane.

```cyna
import std.simd;

fn main(): i32 {
    var items: [4]f32 = [-1.0, 2.0, -3.0, 4.0];
    const values: vector<f32, 4> = simd.load(items[..], 0);
    const zero = simd.splat<f32, 4>(0.0);
    const positive: mask<4> = values > zero;
    simd.store(items[..], 0, simd.select(positive, values, zero));
    assert(items[0] == 0.0 and items[1] == 2.0);
    return 0;
}
```

`splat` repeats one number in every lane. `select` picks the second
argument's lane when the corresponding Boolean is true and the third
argument's lane otherwise. Masks have no public byte layout for
interchange with arrays or C.

## Convert numeric lanes

Use `as` to change the element type while keeping the same number of
lanes. The target must still fit the 512-bit limit. If any lane fails,
`as` traps. Use `as?` to receive one optional vector instead. It is
`none` if any lane fails.

```cyna
const input: [4]i16 = [-2, 0, 3, 255];
const values = simd.from_array(input);
const wide = values as vector<i32, 4>;
const floats = wide as vector<f32, 4>;
const bytes = wide as? vector<u8, 4>;
```

`wide` and `floats` preserve all four values. `bytes` is `none`
because `-2` cannot fit in `u8`.

| Conversion | Rule for each lane |
| --- | --- |
| Integer to integer | The value must fit the target range. |
| Integer to float | The target must represent the value exactly. |
| Float to float | The value must be finite and exactly representable. |
| Float to integer | Check the range before truncating toward zero. |

For example, `255.5` converts to `255` in a `u8` lane. Values below
zero or at least `256` fail that conversion. NaN and infinity fail all
numeric casts. Boolean masks and bit reinterpretation with `as~` are
outside these conversions.

## Apply math to each lane

`abs`, `min` and `max` work on integer and floating-point vectors.
`sqrt` and `mul_add` take `f32` or `f64` vectors. All arguments to a
call must have the same lane type and width. The result keeps both.

```cyna
const input: [4]f32 = [-9.0, 0.0, 4.0, 16.0];
const values = simd.from_array(input);
const roots = simd.sqrt(simd.abs(values));
const limited = simd.min(roots, simd.splat(3.0));
const scaled = simd.mul_add(limited, simd.splat(2.0), simd.splat(1.0));
```

The roots are `[3.0, 0.0, 2.0, 4.0]`. After limiting each root to `3.0`,
doubling it and adding one, `scaled` holds `[7.0, 1.0, 5.0, 7.0]`.

- `abs` traps if any signed lane contains its type's minimum value.
  Unsigned lanes stay unchanged. Floating-point `-0.0` becomes `+0.0`.
- `min` and `max` compare corresponding lanes. A NaN in either input
  produces a NaN in that lane. For opposite signed zeros, `min` picks
  `-0.0` and `max` picks `+0.0`.
- `sqrt` returns NaN for negative inputs and preserves signed zero.
- `mul_add(a, b, c)` computes `a * b + c` with one rounding per lane.
  The expression `a * b + c` rounds the product before adding `c`.

## Calculate with integer lanes

Use `+`, `-` and `*` for checked arithmetic. If any lane overflows, the
operation traps. Unary `-` checks for overflow too. Use `+%`, `-%` and
`*%` to wrap each lane independently.

```cyna
const input: [4]u8 = [0, 1, 254, 255];
const bytes = simd.from_array(input);
const next = bytes +% simd.splat<u8, 4>(1);
```

The lanes of `next` are `1`, `2`, `255` and `0`.

Division `/` and remainder `%` trap if any divisor is zero or if a
signed minimum value is divided by `-1`. Comparisons use the signedness
of the lane type.

Use `&`, `|`, `^` and `~` for bitwise operations. Both shift operators
take a vector of counts with the same type as the input. A negative
count or a count at least as large as the lane's bit width traps.
Right shift `>>` extends the sign bit for signed lanes and fills with
zeros for unsigned lanes.

## Combine masks

Use `&` for lanes where both conditions hold, `|` for either or both,
and `^` for exactly one. Both masks must have the same number of lanes.
`not` flips each lane. The short-circuit operators `and` and `or` take
scalar Booleans only.

```cyna
const input: [4]f32 = [0.0, 1.0, 2.0, 3.0];
const values = simd.from_array(input);
const inside = (values >= simd.splat<f32, 4>(1.0)) & (values < simd.splat<f32, 4>(3.0));
const outside = not inside;
const clipped = simd.select(outside, simd.splat<f32, 4>(0.0), values);
```

The lanes of `clipped` are `0.0`, `1.0`, `2.0` and `0.0`.

## Rearrange lanes

Use `permute` to pick lanes from one vector. Use `shuffle` to pick from
two vectors of the same type. Both return a vector of the same type and
width as the inputs. They also work on Boolean masks.

```cyna
const input: [4]f32 = [1.0, 2.0, 3.0, 4.0];
const values = simd.from_array(input);
const reversed = simd.permute(values, [3, 2, 1, 0]);
const mixed = simd.shuffle(values, reversed, [0, 4, 1, 7]);
```

`shuffle` numbers the lanes of the left vector first, then the right.
Here indices `0` through `3` pick from `values` and `4` through `7`
pick from `reversed`. The result is `[1.0, 4.0, 2.0, 1.0]`.

Write the index list directly in the call, with one entry per output
lane. Each entry must be a compile-time integer. You can repeat an
index, use a named constant or write an expression such as `1 + 2`.
For numeric vectors with runtime indices, use `to_array` and index the
result.

## Reduce a vector to one value

`any` returns `true` if at least one lane is true. `all` returns `true`
if every lane is true. Both take a mask.

```cyna
const input: [4]f32 = [4.0, -2.0, 9.0, 1.0];
const values = simd.from_array(input);
const positive = values > simd.splat<f32, 4>(0.0);
const some_positive = simd.any(positive);
const all_positive = simd.all(positive);
const total = simd.reduce_add(values);
const lowest = simd.reduce_min(values);
const highest = simd.reduce_max(values);
```

Here `some_positive` is true and `all_positive` is false. The sum is
`12.0`, the minimum is `-2.0` and the maximum is `9.0`.

`reduce_add`, `reduce_min` and `reduce_max` accept integer and floating-point
vectors and return the same type as one lane.
`reduce_add` adds adjacent pairs, then repeats with the partial sums.
For four lanes the order is `(a + b) + (c + d)`.

For integers, `reduce_add` traps if any pair overflows, even if the final
sum would fit. Use `reduce_add_wrapping` to wrap at the lane width.

```cyna
const bytes: [4]u8 = [128, 64, 32, 32];
const lanes = simd.from_array(bytes);
const total = simd.reduce_add_wrapping(lanes);
const flags = simd.reduce_or(lanes);
```

The sum wraps from `256` to `0`. `flags` is `224` because `reduce_or`
keeps each bit set in at least one lane. `reduce_and` keeps bits set in
every lane, and `reduce_xor` keeps bits set in an odd number of lanes.
These bitwise reductions and `reduce_add_wrapping` take integer vectors
only. Integer minimum and maximum use the signedness of the lane type.

For floating-point lanes, pairwise rounding can give a different sum
from a loop that adds one lane at a time. `reduce_min` and `reduce_max`
return NaN if any lane is NaN. When
comparing signed zeros, the minimum is `-0.0` and the maximum is `+0.0`.

## Choose a width

`load`, `splat` and `tail_mask` have no default width. Supply the width with
an expected vector or mask type, explicit generic arguments, or another
argument in the same call. For example, `load` takes its element type from
the slice, `splat` takes it from the value, and a vector argument sets the
width for a nested `splat`.

```cyna
const values: vector<f32, 8> = simd.splat(1.0);
const limited = simd.min(values, simd.splat(3.0));
const wide = simd.splat<f64, 8>(2.0);
```

A `load`, `splat` or `tail_mask` call with neither an expected type nor
explicit generic arguments is a compile error. This prevents code written
for eight lanes from silently processing four.

`load` and `store` access exactly `N` elements starting at the given
index. They trap if fewer than `N` remain. For an eight-element slice,
use one eight-lane operation or two four-lane operations at indices
0 and 4. For a partial vector, use a mask.

## Handle a partial vector

`tail_mask<N>(remaining)` enables the first `remaining` lanes, up to
`N`. A count of zero disables every lane. Supply `N`, or let an expected
`mask<N>` determine it.

```cyna
fn scale(items: []f32, factor: f32): void {
    const factors = simd.splat<f32, 4>(factor);
    var index: usize = 0;
    while index + 4 <= items.len() {
        const values: vector<f32, 4> = simd.load(items, index);
        simd.store(items, index, values * factors);
        index = index + 4;
    }
    const mask: mask<4> = simd.tail_mask(items.len() - index);
    const tail = simd.masked_load(items, index, mask, simd.splat<f32, 4>(0.0));
    simd.masked_store(items, index, mask, tail * factors);
}
```

The compiler recognizes both `index + 4 <= items.len()` and
`items.len() - index >= 4` as complete-vector guards. Either checked form
lets it remove the per-access bounds checks. Wrapping arithmetic such as
`index +% 4` does not prove the bound.

For six items the loop scales the first four. The mask enables lanes
0 and 1 for the last two items. `masked_load` reads enabled lanes and
takes each disabled lane from the fallback vector. `masked_store` writes
only enabled lanes. You can also pass a comparison mask with gaps.

The starting index may equal the slice length when every lane is
disabled. An index beyond the end or any enabled lane outside the slice
traps before the access. The mask controls memory access only. Arithmetic
still runs on every lane, so choose safe fallback values, such as `1`
for an integer divisor.

## Read and change lanes

Use a zero-based constant index to read a lane or change one in a mutable
vector. This works for both numeric vectors and Boolean masks. The compiler
rejects indices outside the vector.

```cyna
const input: [4]f32 = [1.0, 2.0, 3.0, 4.0];
var values = simd.from_array(input);
values[2] = values[0] + values[3];
const output = simd.to_array(values);
assert(output[2] == 5.0);
assert(input[2] == 3.0);
```

`from_array` copies a fixed numeric array into a vector of the same
length. `to_array` copies the lanes back in order. Use the resulting array
when you need to choose an index at runtime.

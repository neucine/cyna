# std.fmt

`std.fmt` writes values into a buffer you provide. It does not choose an output
device. A UART or another device can send the resulting bytes using its own
write API.

Available on all bundled targets.

```cyna
import std.fmt;
```

## Formatting

| Function | Signature | Result |
| --- | --- | --- |
| `format<T>` | `fn format<T: Formattable>(dest: []u8, value: T, spec: ?FormatSpec = none): usize ! FormatError` | Writes a supported value with the requested layout and integer base. |
| `format(dest, $"...")` | `fn format(dest: []u8, value: string): usize ! FormatError` | Writes an interpolated value directly into the buffer. |

`fmt.format(dest, $"...")` uses the same format rules as `print` and
interpolation, with the destination as the only difference:

```cyna
const name = "cyna";
const count: u64 = 42;
const written = fmt.format(buffer[..], $"{name:>5} {count:x}");
```

The compiler lowers this call directly into `buffer`. It does not build an
intermediate `string`, and the interpolation format is checked at compile
time. Strings, Booleans, integers, floats, width, alignment, integer bases,
and float precision follow the same rules as ordinary interpolation.

If the buffer is too small, the call returns
`FormatError.buffer_too_small`. The interpolation sink writes parts in order,
so a failed multi-part call may leave the successfully written prefix in the
buffer. The single-value `format<T>` form keeps its all-or-nothing contract.

The generic parameter is inferred from `value`. Omitting `spec` uses the
default alignment, width, and decimal integer style. The supported types are
`string`, byte slices, `bool`, `u64`, and `i64`. Text is copied, Booleans become
`true` or `false`, and integers default to decimal notation. These types are
listed by the closed `Formattable` union in the public signature. Other types
are rejected at the call site with that union and its alternatives in the
diagnostic.

The single-value form returns `FormatError.buffer_too_small` if the destination
is too short. In that case it leaves the destination unchanged. Byte slices
must be separate from the destination or safely nonoverlapping.

Put layout and numeric formats in the interpolation holes. Passing an explicit
`FormatSpec` with interpolation selects the generic string form, which applies
only that spec's width and alignment.

`FormatSpec` controls width, alignment, and integer style:

```cyna
import { Alignment, FormatSpec, Style } from std.fmt;

const spec = FormatSpec {
    width: 8,
    alignment: Alignment.right,
    style: Style.lower_hex
};
```

`width` is the minimum number of Unicode scalar values in the result. It pads
with ASCII spaces and never truncates. The default alignment is left for byte
slices and booleans, and right for integers. `Alignment.center` puts an odd
extra space on the right.

`Style.decimal`, `.lower_hex`, `.upper_hex`, `.binary`, and `.octal` match the
corresponding interpolation suffixes `d`, `x`, `X`, `b`, and `o`. A negative
`i64` includes its minus sign in decimal output. In nondecimal output, it uses
the same unsigned bit pattern as interpolation.

The formatter writes into caller-owned storage without building an intermediate
string. The generic form does not accept floats directly; use interpolation
with `f` or `.Nf` for fixed-point float output.

## Example

```cyna
import std.fmt;

fn encode_count(dest: []u8, count: u64): usize ! fmt.FormatError {
    return fmt.format(dest, count);
}
```

Pass `dest[..written]` to your device's byte-writing operation after a
successful call.

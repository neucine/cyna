# std.fmt

`std.fmt` writes simple values into a buffer you provide. It does not allocate
or choose an output device. A UART or another device can send the resulting
bytes using its own write API.

Available on all bundled targets.

```cyna
import std.fmt;
```

## Formatting

| Function | Signature | Result |
| --- | --- | --- |
| `into<T>` | `fn into<T>(dest: []u8, value: T): usize ! FormatError` | Writes a supported value in its default form. |
| `into_formatted<T>` | `fn into_formatted<T>(dest: []u8, value: T, spec: FormatSpec): usize ! FormatError` | Writes a supported value with the requested layout and integer base. |

The generic parameter is inferred from `value`. The supported types are byte
slices, `bool`, `u64`, and `i64`. Byte slices are copied, Booleans become
`true` or `false`, and integers default to decimal notation. Other types
produce a compile-time error.

`into` returns `FormatError.buffer_too_small` if the destination is too short.
In that case it leaves the destination unchanged. Byte slices must be separate
from the destination or safely nonoverlapping.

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

This API writes into caller-owned storage without allocating. Interpolation
uses the same layout rules, but supports fixed-point floats through `f` and
`.Nf`. Float formatting in this fixed-buffer API is not yet part of the
supported type set.

## Example

```cyna
import std.fmt;

fn encode_count(dest: []u8, count: u64): usize ! fmt.FormatError {
    return fmt.into(dest, count);
}
```

Pass `dest[..written]` to your device's byte-writing operation after a
successful call.

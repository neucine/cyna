# std.fmt

`std.fmt` writes simple values into a buffer you provide. It does not allocate
or choose an output device. A UART or another device can send the resulting
bytes using its own write API.

Available on all bundled targets.

```cyna
import std.fmt;
```

## Static functions

| Function | Signature | Result |
| --- | --- | --- |
| `bytes_into` | `fn bytes_into(dest: []u8, value: []const u8): usize ! FormatError` | Copies bytes and returns the count. |
| `bool_into` | `fn bool_into(dest: []u8, value: bool): usize ! FormatError` | Writes `true` or `false`. |
| `u64_into` | `fn u64_into(dest: []u8, value: u64): usize ! FormatError` | Writes an unsigned decimal integer. |
| `i64_into` | `fn i64_into(dest: []u8, value: i64): usize ! FormatError` | Writes a signed decimal integer. |

Each function returns `FormatError.buffer_too_small` if the destination is too
short. In that case it leaves the destination unchanged. This first version
supports decimal integers and Boolean values; it does not yet parse format
templates or format arbitrary user types. `bytes_into` expects source and
destination to be separate or safely nonoverlapping slices.

## Example

```cyna
import std.fmt;

fn encode_count(dest: []u8, count: u64): usize ! fmt.FormatError {
    return fmt.u64_into(dest, count);
}
```

Pass `dest[..written]` to your device's byte-writing operation after a
successful call.

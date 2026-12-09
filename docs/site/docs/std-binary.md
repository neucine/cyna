# std.binary

`std.binary` reads and writes `u16` and `u32` values in a chosen byte order. It is available on all bundled targets.

| Function | Signature | Meaning |
| --- | --- | --- |
| `from_be` | `fn from_be<T: BinaryInteger>(bytes: []const u8): T ! BinaryError` | Read the first two or four bytes, most significant first. |
| `from_le` | `fn from_le<T: BinaryInteger>(bytes: []const u8): T ! BinaryError` | Read the first two or four bytes, least significant first. |
| `to_be` | `fn to_be<T: BinaryInteger, const N: usize>(value: T): [N]u8 ! BinaryError` | Return bytes in most significant first order. |
| `to_le` | `fn to_le<T: BinaryInteger, const N: usize>(value: T): [N]u8 ! BinaryError` | Return bytes in least significant first order. |

`BinaryInteger` contains `u16` and `u32`. A short source returns `BinaryError.truncated`; extra source bytes are ignored. For writing, set `N` to 2 for `u16` or 4 for `u32`; a different size returns `BinaryError.truncated`. The result is a fixed array.

```cyna
import std.binary;

fn main(): i32 {
    const input: [4]u8 = [0xca, 0xfe, 0xba, 0xbe];
    const value = binary.from_be<u32>(input[..]) catch (problem) { return 1; };
    const output = binary.to_le<u32, 4>(value) catch (problem) { return 2; };
    return 0;
}
```

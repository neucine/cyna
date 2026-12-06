# std.binary

`std.binary` converts fixed-width integers to and from byte sequences with a
specified byte order. Use it when a file or protocol defines the order of its
bytes. The module is available on all bundled targets.

The current functions cover `u16` and `u32`:

| Function | Input | Result |
| --- | --- | --- |
| `u16_from_be`, `u16_from_le` | `[]const u8` | `u16 ! BinaryError` |
| `u16_to_be`, `u16_to_le` | `u16` | `[2]u8` |
| `u32_from_be`, `u32_from_le` | `[]const u8` | `u32 ! BinaryError` |
| `u32_to_be`, `u32_to_le` | `u32` | `[4]u8` |

`be` means the most significant byte comes first. `le` means the least
significant byte comes first. There is no native-order default.

The `from` functions read the first two or four bytes of a slice. Extra bytes
are ignored, so you can read one field from a longer buffer by passing an
offset slice. A shorter input returns `BinaryError.truncated`. The `to`
functions still return fixed-size arrays.

```cyna
import std.binary;
import { BinaryError } from std.binary;

fn main(): i32 {
    const header: [6]u8 = [0, 0xca, 0xfe, 0xba, 0xbe, 0];
    const magic = binary.u32_from_be(header[1..5]) catch (problem) {
        if problem == BinaryError.truncated {
            return 1;
        }
        return 2;
    };
    const bytes = binary.u32_to_le(magic);
    const ignored = bytes;
    return 0;
}
```

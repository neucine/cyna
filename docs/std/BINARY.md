# std.binary

`std.binary` converts fixed-width integers to and from byte arrays with a
specified byte order. Use it when a file or protocol defines the order of its
bytes. The module is available on all bundled targets.

The current functions cover `u16` and `u32`:

| Function | Input | Result |
| --- | --- | --- |
| `u16_from_be`, `u16_from_le` | `[2]u8` | `u16` |
| `u16_to_be`, `u16_to_le` | `u16` | `[2]u8` |
| `u32_from_be`, `u32_from_le` | `[4]u8` | `u32` |
| `u32_to_be`, `u32_to_le` | `u32` | `[4]u8` |

`be` means the most significant byte comes first. `le` means the least
significant byte comes first. There is no native-order default. Exact array
lengths make a short input impossible for these functions.

```cyna
import std.binary;

const header: [4]u8 = [0xca, 0xfe, 0xba, 0xbe];
const magic = binary.u32_from_be(header);
const bytes = binary.u32_to_le(magic);
```

For a byte slice, first check that enough bytes remain and copy the required
number into a fixed array. This keeps a reader's end-of-input error separate
from the byte-order conversion.

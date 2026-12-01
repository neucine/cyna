# std.utf8

`std.utf8` reports why a byte slice is not valid UTF-8 and where the first
malformed sequence begins.

Available on macOS arm64, Linux x86-64, and Windows x86-64.

```cyna
import std.utf8;
import { Utf8Error, Utf8Issue } from std.prelude;
```

## Types

### `Utf8Issue`

| Field | Type | Meaning |
| --- | --- | --- |
| `offset` | `usize` | Zero-based byte offset of the first malformed sequence. |
| `reason` | `Utf8Error` | The reason that sequence is invalid. |

`Utf8Error` has these cases:

| Case | Meaning |
| --- | --- |
| `invalid_leading_byte` | The first byte cannot begin a UTF-8 sequence. |
| `invalid_continuation_byte` | A required continuation byte has the wrong form. |
| `truncated_sequence` | The input ends before the sequence is complete. |
| `overlong_encoding` | The sequence encodes a value with more bytes than needed. |
| `surrogate_code_point` | The sequence encodes a UTF-16 surrogate code point. |
| `code_point_out_of_range` | The sequence encodes a value above `U+10FFFF`. |

## Static functions

| Function | Signature | Description |
| --- | --- | --- |
| `first_error` | `fn first_error(bytes: []const u8): ?Utf8Issue` | Returns the first malformed sequence, or `none` for valid UTF-8. |

## Example

```cyna
import std.utf8;
import { Utf8Error } from std.prelude;

fn explain(bytes: []const u8): i32 {
    if utf8.first_error(bytes) is issue {
        if issue.reason == Utf8Error.invalid_continuation_byte {
            return issue.offset as i32;
        }
        return -1;
    }
    return 0;
}
```

Inspection does not allocate or modify the input. Use `string.from(bytes)` when
the bytes should become an owned text value; it returns the first error category
without the offset. The input and output are byte based, so this function is
also useful when reporting which part of a binary source prevented a text
conversion.

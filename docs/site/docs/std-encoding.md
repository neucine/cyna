# std.encoding

`std.encoding` converts between bytes and text encodings and reports malformed
UTF-8.

Available on macOS arm64, Linux x86-64, and Windows x86-64.

```cyna
import std.encoding;
import { HexError } from std.encoding;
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

### `HexError`

| Case | Meaning |
| --- | --- |
| `odd_length` | Decoding received an input with an odd number of bytes. |
| `invalid_digit` | Decoding received a byte outside the ASCII hex-digit set. |

## Static functions

| Function | Signature | Description |
| --- | --- | --- |
| `utf8_first_error` | `fn utf8_first_error(bytes: []const u8): ?Utf8Issue` | Returns the first malformed sequence, or `none` for valid UTF-8. |
| `encode_hex` | `fn encode_hex(bytes: []const u8): string` | Returns an owned lowercase hexadecimal string. |
| `decode_hex` | `fn decode_hex(text: string): List<u8> ! HexError` | Decodes uppercase or lowercase hexadecimal text. |
| `hex_encode` | `fn hex_encode(bytes: []const u8): string` | Returns an owned lowercase hexadecimal string. |
| `hex_decode` | `fn hex_decode(text: string): List<u8> ! HexError` | Returns owned decoded bytes from uppercase or lowercase hexadecimal text. |

Hex decoding is strict. It accepts only pairs of ASCII hex digits; whitespace,
separators, and a `0x` prefix are invalid. The decoder validates the complete
input before allocating its result. Empty input produces an empty result.

## Example

```cyna
import std.encoding;
import { Utf8Error } from std.prelude;

fn explain(bytes: []const u8): i32 {
    if encoding.utf8_first_error(bytes) is issue {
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

```cyna
import std.crypto;
import std.encoding;

fn digest_text(data: []const u8): string {
    const digest = crypto.sha256(data);
    return encoding.encode_hex(digest[..]);
}
```

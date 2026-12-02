# std.parse

`std.parse` provides the generic entry point for the `FromString` protocol.
The target type's implementation owns its accepted syntax and error type.

Available on all bundled targets.

```cyna
import std.parse;

const count = parse.parse<u64>("42") catch (problem) {
    return problem;
};
```

## Function

| Function | Signature |
| --- | --- |
| `parse<T: FromString>` | `fn parse<T: FromString>(text: string): T ! T.Error` |

`parse` passes the entire string to `T.from_string`. It does not trim
whitespace or infer a type from the text.

## Builtin integer syntax

The prelude implements `FromString` for `i8`, `i16`, `i32`, `i64`, `isize`,
`u8`, `u16`, `u32`, `u64`, and `usize`.

Builtin integer parsing accepts base-10 digits for the whole input. A leading
`+` is accepted for signed and unsigned types. A leading `-` is accepted only
for signed types. Whitespace, prefixes such as `0x`, digit separators, and
trailing characters are rejected.

Invalid syntax reports `ParseError.invalid`. A value outside the target type's
range reports `ParseError.overflow`.

## User types

A user type chooses its own error enum:

```cyna
enum IdError {
    invalid = 0
}

struct Id {
    value: u64
}

impl Id: FromString {
    type Error = IdError;

    fn from_string(text: string): Id ! IdError {
        return Id {
            value: u64.from_string(text) catch (problem) {
                return IdError.invalid;
            }
        };
    }
}
```

The qualified form `T::FromString.from_string(text)` selects this protocol
when a method-name collision must be resolved.

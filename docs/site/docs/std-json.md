# std.json

`std.json` provides strict RFC 8259 parsing and serialization. It supports no
comments, trailing commas, `NaN`, or `Infinity`.

Available on all bundled targets.

```cyna
import { Error, Value, parse, stringify } from std.json;
```

## Types

### `Value`

A closed union with these cases:

| Case | Payload |
| --- | --- |
| `null` | None. |
| `bool` | `bool` |
| `number` | `Number` |
| `string` | `string` |
| `array` | `Array` |
| `object` | `Object` |

### `Number`

| Field | Type | Meaning |
| --- | --- | --- |
| `spelling` | `string` | The validated number text, including exponents and negative zero. |

### `Member`

| Field | Type | Meaning |
| --- | --- | --- |
| `key` | `string` | Object key. |
| `value` | `Value` | Member value. |

### `Object` and `Array`

`Object.members` is an ordered `List<Member>`; `Array.items` is a
`List<Value>`. Objects preserve source order.

Use `Object.contains(key)` before `Object.index(key)`, or use
`Object.find_index(key)`, to distinguish a missing member from a present JSON
`null` without copying the value. For an array, compare the index with `len()`
before indexing. Absence and JSON `null` remain distinct: absence is `none`,
while `null` is a present `.null` value.

### `JSONText`

`JSONText` is the closed input union for parsing and validation:
`string | []u8 | []const u8`.

## Static functions

Call these through the module or an imported name.

| Function | Signature | Description |
| --- | --- | --- |
| `parse` | `fn parse<T: JSONText>(text: T): Value ! Error` | Parses a `string` or byte slice into an owned value. |
| `validate` | `fn validate<T: JSONText>(text: T): void ! Error` | Parses and discards the result. |
| `stringify` | `fn stringify(value: &const Value, pretty: bool = true): string` | Serializes JSON, pretty by default. |

`parse` and `validate` accept a Cyna `string`, `[]u8`, or `[]const u8`. Every
form is checked as UTF-8 and returns `Error.invalid_utf8` for malformed input.

`stringify` uses a two-space indent by default. Pass `false` for compact output:

```cyna
const readably = stringify(&value);
const compact = stringify(&value, false);
```

## Instance methods

### `Number`

| Method | Signature | Description |
| --- | --- | --- |
| `text` | `fn text(self: &const Number): string` | Returns the original number spelling. |
| `is_integer` | `fn is_integer(self: &const Number): bool` | Reports whether the spelling has no fraction or exponent. |

### `Object`

| Method | Signature | Description |
| --- | --- | --- |
| `len` | `fn len(self: &const Object): usize` | Returns the member count. |
| `find_index` | `fn find_index(self: &const Object, key: string): ?usize` | Returns the member position, or `none`. |
| `contains` | `fn contains(self: &const Object, key: string): bool` | Reports whether a key exists. |
| `has` | `fn has(self: &const Object, key: string): bool` | Reports whether a key exists. Alias for `contains`. |
| `bool` | `fn bool(self: &const Object, key: string): ?bool` | Reads a boolean member. |
| `int` | `fn int(self: &const Object, key: string): ?i64` | Reads an integer member. |
| `i64` | `fn i64(self: &const Object, key: string): ?i64` | Reads an integer member. |
| `float` | `fn float(self: &const Object, key: string): ?f64` | Reads a numeric member as `f64`. |
| `string` | `fn string(self: &const Object, key: string): ?string` | Reads a string member. |
| `index` | `fn index(self: &const Object, key: string): &const Value` | Index syntax. Traps when the key is absent. |

### `Array`

| Method | Signature | Description |
| --- | --- | --- |
| `len` | `fn len(self: &const Array): usize` | Returns the item count. |
| `bool` | `fn bool(self: &const Array, index: usize): ?bool` | Reads a boolean item. |
| `int` | `fn int(self: &const Array, index: usize): ?i64` | Reads an integer item. |
| `i64` | `fn i64(self: &const Array, index: usize): ?i64` | Reads an integer item. |
| `float` | `fn float(self: &const Array, index: usize): ?f64` | Reads a numeric item as `f64`. |
| `string` | `fn string(self: &const Array, index: usize): ?string` | Reads a string item. |
| `index` | `fn index(self: &const Array, index: usize): &const Value` | Index syntax. Traps when the position is absent. |

### Scalar accessors

The typed accessors read one scalar without trapping. They return `none` when
the member or item is absent, is `null`, or is a different case:

```cyna
const count = object.int("count");
if count is value {
    // value is i64
}
```

`int` and `i64` accept only integer spellings. `float` accepts integer,
fraction, and exponent spellings and returns `f64`. `bool` and `string` accept
exactly their matching JSON case.

When absence, `null`, and a wrong type must be told apart, use `has` or `[]`
with `Value` directly. For example, `object.has("name")` is true for a member
whose value is `null`, but `object.string("name")` returns `none`.

Use `has(key)` before indexing a container. `object[key]` and `array[index]`
still trap when the key or position is absent.

## Errors

| Error | Meaning |
| --- | --- |
| `Error.unexpected_end` | Input ended before the document was complete. |
| `Error.invalid_token` | A token or value is invalid. |
| `Error.invalid_escape` | A string escape is invalid. |
| `Error.invalid_unicode` | A Unicode escape is invalid. |
| `Error.trailing_data` | Non-whitespace data follows the document. |
| `Error.duplicate_key` | An object repeats a key. |
| `Error.depth_exceeded` | Nesting exceeds the parser limit. |
| `Error.invalid_utf8` | Byte input is not valid UTF-8. |

## Example

```cyna
import std.json;
import { Error } from std.json;

fn read_name(document: string): ?string ! Error {
    const value = json.parse(document)!;
    switch value {
    .object(object) => {
        if object.string("name") is name {
            return name.clone();
        }
        return none;
    }
    _ => {
        throw Error.invalid_token;
    }
    }
}
```

Parsed strings, numbers, arrays, and members are owned by the returned value.
Keep that value alive while using borrowed children.

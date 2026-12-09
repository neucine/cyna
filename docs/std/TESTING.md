# std.testing

`std.testing` provides assertions for `test` blocks. A failed expectation
returns `TestError.failed`, which `cyna test` reports.

Available on every bundled target except Windows x86-64.

```cyna
import { expect, expect_eq, fail } from std.testing;
```

## Static functions

Call these through the module or an imported name.

| Function | Signature | Description |
| --- | --- | --- |
| `fail` | `fn fail(): void ! TestError` | Fails immediately. |
| `expect` | `fn expect(value: bool): void ! TestError` | Requires a true condition. |
| `expect_eq` | `fn expect_eq<T>(actual: T, expected: T): void ! TestError` | Compares two values with `==`. |

`expect_eq` uses the same value equality as `==`, so it works for numbers,
`bool`, `char`, `string`, arrays, and slices, including byte slices. Structs and
other types without built-in `==` support need an explicit protocol check with
`expect`:

```cyna
expect_eq(count, 3)!;
expect(actual.equal(&expected))!;
```

## Errors

| Error | Meaning |
| --- | --- |
| `TestError.failed` | An expectation did not hold. |

## Example

```cyna
import { expect_eq } from std.testing;

fn add(a: i32, b: i32): i32 {
    return a + b;
}

test "addition" {
    expect_eq(add(40, 2), 42)!;
}
```

# Cyna 0.7.0 release notes

Cyna 0.7.0 updates error propagation, representation reinterpretation, and type
paths. It also turns the language server into the main editor integration for
completion, navigation, refactoring, and formatting.

## Language and compiler

- Postfix `!` now propagates the error from a `T!E` result. It binds to the
  call or other postfix expression before arithmetic, so
  `parse_i32(text)! * 2` propagates first and then multiplies the success value.
  In statement position, `flush()!;` also accepts a `void` success value.
- Prefix `try` still compiles with the same behavior, but it is deprecated. The
  compiler warns once for each use and points to the postfix form. `cyna check`
  succeeds while printing the warning.
- `as~` replaces `as!` for explicit representation reinterpretation. It covers
  packed-struct, integer, and float forms with matching widths, plus raw-address
  integer and raw-pointer rebinding. Source code that still uses `as!` gets a
  compiler error that points to `as~`.
- Error sets inferred for a bare `T!` return can now come from call and method
  results. The compiler follows instance calls, static calls, protocol methods,
  generic receivers, projections, and local initializers. Recursive inference
  still needs an explicit error type.
- Imported module names can qualify type paths in expressions. For example,
  `time.WallTime.now()`, `model.Box<i32>.make(1)`, and
  `model.Outer.Inner.Kind.first` resolve the same declarations as importing the
  type name directly. Nested types, type aliases, and explicit generic
  arguments are supported.
- Protocol type-subject calls accept the same qualified type spelling. Write
  `model.Counter::FromInt.from_int(3)` when the subject type comes from another
  module. The protocol name must still be visible in the current module.

## Formatting

- `std.fmt.format(dest, $"...")` writes an interpolated string directly into a
  caller-provided `[]u8` buffer. It uses the same format rules as `print` and
  does not create an intermediate `string`.
- A buffer that is too small returns `FormatError.buffer_too_small`. A failed
  multi-part interpolation may leave the successfully written prefix in the
  buffer. The single-value `format<T>` form keeps its all-or-nothing behavior.
- The single-value form now also accepts `string`.

## Editor tooling

- The language server now provides completion, signature help, document
  formatting, folding, selection ranges, import links, inlay hints, document
  highlights, references, rename, go-to implementation, go-to type definition,
  call hierarchy, workspace symbols, and semantic tokens.
- Quick fixes can import a public declaration, add a missing protocol method
  stub, or add a missing enum or union switch arm.
- Completion after `.` covers module members, struct fields, methods, enum
  cases, and protocol members.
- The VS Code extension reads the richer server responses and keeps its
  same-file index as a fallback when the server cannot answer.

## Migration notes

- Replace `value as! Type` with `value as~ Type`.
- Replace prefix `try value` with postfix `value!`. Prefix `try` remains a
  compatibility spelling, but it now emits a deprecation warning.
- Error propagation still applies only to `T!E`. Optional absence is not
  propagated by either spelling.
- Rebuild native programs with Cyna 0.7.0.

See [0.6.2 release notes](release-0.6.2.md) for the previous release.

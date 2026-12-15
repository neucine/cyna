# std.path

`std.path` works with path strings without opening files. Path syntax follows
the host target.

Available on macOS arm64, Linux x86-64, and Windows x86-64.

```cyna
import { PathError, basename, extension, join } from std.path;
```

## Static functions

Call these through the module or an imported name.

| Function | Signature | Description |
| --- | --- | --- |
| `join` | `fn join(parts: []const string): string` | Combines path components for the host target. |
| `basename` | `fn basename(path: string): string` | Returns the final path component. |
| `dirname` | `fn dirname(path: string): string` | Returns the parent component. |
| `extension` | `fn extension(path: string): ?string` | Returns the extension without the dot, or `none`. |
| `stem` | `fn stem(path: string): string` | Returns the final component without its extension. |
| `is_absolute` | `fn is_absolute(path: string): bool` | Reports whether the path is absolute. |
| `normalize` | `fn normalize(path: string): string` | Removes redundant separators and `.` or `..` components using lexical rules. |
| `relative` | `fn relative(base: string, target: string): string ! PathError` | Computes a lexical path from the `base` directory to `target`. |

`join`, `basename`, `dirname`, `stem`, `normalize`, and `relative` return owned
strings. `extension` returns `?string`; when it returns a value, that string is
also owned.

## Allocation and reuse

Each string-returning helper builds a new string. A loop that needs only one
fact about a path should inspect it once and reuse the result rather than
calling several helpers on every iteration. For example, call `extension(path)`
once when deciding whether to process a file. `is_absolute` returns only a
Boolean and can be reused without allocating.

## Lexical normalization

`normalize` works on the path text only. It does not access the filesystem,
follow symbolic links, or check whether the path exists. Resolving `..`
textually can reach a different file when an earlier component is a symbolic
link. Use `std.fs.canonicalize` when the actual filesystem location matters.

An empty path becomes `"."`. Repeated separators and `.` components are
removed. Parent components remove the preceding ordinary component. Leading
`..` components are kept when there is nothing to remove, while `..` stops at
an absolute root.

One trailing separator is preserved because it can require the final
component to be a directory. On Unix, exactly two leading slashes are kept,
while three or more become one. On Windows, drive-relative and rooted paths
remain distinct, network shares are roots, and `\\?\` or `\\.\` namespace
paths are returned unchanged.

## Relative paths

`relative` treats `base` as a directory. For example,
`relative("/work", "/work/src/main.cy")` returns `"src/main.cy"`.
Both paths must be absolute or both relative; a mixed pair cannot be related
without choosing an implicit current directory.

The function normalizes both inputs, then compares roots and components
without reading the filesystem. Windows drive letters match without regard to
case, while all other components use their exact spelling. Different drives,
network shares, or root forms return `PathError.incompatible_roots`.
Windows namespace paths return `PathError.unsupported_path`.

### Path errors

| Error | Meaning |
| --- | --- |
| `PathError.incompatible_roots` | The paths cannot be related without an implicit current directory, because they use different root forms, or because an unmatched base `..` would require an unknown directory name. |
| `PathError.unsupported_path` | A Windows namespace path uses `\\?\` or `\\.\`, for which ordinary lexical component rules are unsafe. |

## Example

```cyna
import { basename, extension } from std.path;

fn has_extension(path: string): bool {
    if extension(path) is suffix {
        return suffix.len() > 0;
    }
    return false;
}
```

Do not compare paths built for different host targets without normalizing them
first.

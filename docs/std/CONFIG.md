# std.config

`std.config` stores typed settings in one process-wide cache. Declare settings
as schema values, load them once, and use them from any module without passing
a cache object.

Available on macOS arm64 and Linux x86-64.

## Basic use

Put the schema in one module:

```cyna
import { ConfigError, Schema, Setting, load, refresh } from std.config;

pub const workers: Setting<usize> = {
    env_name: "APP_WORKERS",
    default_value: 4,
};

pub const tracing: Setting<bool> = {
    env_name: "APP_TRACING",
    default_value: false,
};

fn schema(builder: &const Schema): void ! ConfigError {
    builder.add(&workers)!;
    builder.add(&tracing)!;
    return;
}

pub fn load_settings(): void ! ConfigError {
    return load(schema);
}

pub fn refresh_settings(): void ! ConfigError {
    return refresh(schema);
}
```

Other modules import the setting directly:

```cyna
import settings;

fn worker_count(): usize {
    return settings.workers.get();
}
```

Load the schema before reading settings:

```cyna
import settings;

fn main(): i32 {
    settings.load_settings() catch (problem) {
        return 1;
    };
    if settings.workers.get() < 2 {
        return 2;
    }
    settings.workers.set(8);
    return 0;
}
```

## Loading and access

`load()` and `refresh()` read the process environment once, resolve every
setting in the schema, and replace the active cache only if the whole schema
succeeds. The active cache stores environment text and typed values in
hash-indexed tables keyed by each setting's identity, so reads do not scan the
schema or environment. A failed load leaves the previous cache unchanged.

- `load()` is the normal initialization call.
- `refresh()` explicitly reloads from the current process environment. It also
  discards values changed with `set()`.
- `Setting.get()` is non-fallible after a successful load. It looks up the
  cached value without reading the environment or parsing text. Scalar values
  are copied directly. A `string` read shares the immutable backing storage;
  it does not copy the string bytes.
- A string returned by `get()` remains valid after later `set()` or `refresh()`
  calls. The caller owns one reference to its backing storage, separately from
  the cache entry.
- Calling `get()` before a successful load, or for a setting not in the loaded
  schema, is a programmer error and stops the program.
- `Setting.set(value)` changes only the cached value. It performs no operating
  system call, replaces only one indexed entry, and does not change the process
  environment. Scalar replacement updates the stored value in place. String
  replacement shares the new immutable value and releases the cache's previous
  reference. Use `std.process.setenv()` when the real process environment must
  change.
- `get(key)` returns the raw text from the last loaded environment snapshot,
  or `none`. It shares that snapshot with typed settings and does not read the
  current process environment.

The cache's lookup and replacement operations are mutex-protected. Scalar
reads and writes do not allocate. String reads and writes only adjust the
string's shared reference count; they do not copy the bytes or allocate a
per-setting box. A setting value is read and copied or shared because Cyna
strings are immutable shared values, not because of an extra shared-value
wrapper.

## Resolution and errors

When a setting is loaded:

| Environment value | Result |
| --- | --- |
| Absent | `default_value` |
| Present and valid | Parsed `T` value |
| Invalid, no fallback | `load()` fails with `ConfigError.invalid_value` |
| Invalid, fallback set | `invalid_fallback` value |

Parsing errors from the built-in `FromString` implementations become
`ConfigError.invalid_value`. A fallback applies only to an invalid value. It
never hides a missing schema entry, a duplicate setting, or a failure to read
the environment.

`ConfigError` has three cases:

| Error | Meaning |
| --- | --- |
| `invalid_value` | The built-in parser for `T` rejected an environment value. |
| `environment` | The environment snapshot could not be created. |
| `duplicate_setting` | Two settings in the schema have the same identity. |

## Schema values

`Setting<T: ConfigValue>` has public schema fields:

| Field | Type | Meaning |
| --- | --- | --- |
| `key` | `string` | Stable cache identity. Defaults to `""`, which uses `env_name`. |
| `env_name` | `string` | Process environment variable name. |
| `default_value` | `T` | Value used when the variable is absent. |
| `invalid_fallback` | `?T` | Optional value used when parsing fails. Defaults to `none`. |

`ConfigValue` is a closed union containing the types intended for process
settings:

```cyna
pub union ConfigValue =
    bool | i8 | i16 | i32 | i64 | isize |
    u8 | u16 | u32 | u64 | usize | f32 | f64 | string;
```

Each alternative has a built-in `FromString` implementation. Structs, arrays,
collections, and user-defined types do not conform to `ConfigValue`, so using
one in `Setting<T>` is a compile-time error. Primitive values are stored
directly. A string uses Cyna's normal immutable shared backing.

Settings are normally top-level `const` declarations. Their default and
fallback values must therefore be valid static global initializers. Use a
plain or shared value such as a number, Boolean, or string.

Each setting has its own identity. By default that identity is `env_name`. If
two settings read the same environment variable, give them distinct `key`
values:

```cyna
const timeout_seconds: Setting<usize> = {
    key: "timeout_seconds",
    env_name: "APP_TIMEOUT",
    default_value: 10,
};

const timeout_millis: Setting<usize> = {
    key: "timeout_millis",
    env_name: "APP_TIMEOUT",
    default_value: 10000,
};
```

Both settings parse the same environment text independently. Changing one with
`set()` does not change the other. Duplicate identities in one schema fail
with `ConfigError.duplicate_setting`.

## Functions

| Function | Signature | Description |
| --- | --- | --- |
| `load` | `fn load(describe: fn (&const Schema): void ! ConfigError): void ! ConfigError` | Builds and activates the cache from the current environment. |
| `refresh` | `fn refresh(describe: fn (&const Schema): void ! ConfigError): void ! ConfigError` | Reloads the same schema from the current environment. |
| `get` | `fn get(key: string): ?string` | Returns raw text from the last loaded environment snapshot. |
| `parse_positive_usize` | `fn parse_positive_usize(raw: string): usize ! ConfigError` | Validates a non-zero decimal integer that fits `usize`. |
| `parse_non_empty_string` | `fn parse_non_empty_string(raw: string): string ! ConfigError` | Accepts any string with at least one byte. |

The two validation helpers can be used with `get(key)` when raw text is needed.
Declare a setting when the value should be cached and parsed as part of a
schema.

## Setting methods

| Method | Signature | Description |
| --- | --- | --- |
| `get` | `fn get(self: &const Setting<T>): T` | Copies a scalar or shares the cached string value. |
| `set` | `fn set(self: &const Setting<T>, value: T): void` | Replaces the cached value without changing the environment. |

## Environment updates

`set()`, `get()`, and `refresh()` are independent of live `std.process` calls:

```cyna
import { setenv } from std.process;
import settings;

setenv("APP_WORKERS", "9") catch (problem) {
    // handle the host error
};
// settings.workers.get() still returns the value from the last load.
settings.refresh_settings() catch (problem) {
    // handle the schema error
};
// settings.workers.get() now returns 9.
```

`refresh()` overwrites earlier in-memory changes made with `set()`. A string
previously obtained with `get()` continues to refer to its original immutable
backing after either operation.

See [`examples/config_settings.cy`](../../examples/config_settings.cy) for a
runnable example.

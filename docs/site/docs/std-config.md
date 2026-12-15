# std.config

`std.config` stores typed application settings in mutable `Setting<T>` values.
Declare the settings once, load them together, and read or change them from any
module without passing a cache object.

Available on macOS arm64 and Linux x86-64.

## Basic use

Put the application settings and their schema in one module:

```cyna
import { ConfigError, Schema, Setting, load, refresh } from std.config;

pub struct AppSettings {
    pub workers: Setting<usize> = {
        env_name: "APP_WORKERS",
        default_value: 4,
    };
    pub tracing: Setting<bool> = {
        env_name: "APP_TRACING",
        default_value: false,
    };
    pub name: Setting<string> = {
        env_name: "APP_NAME",
        default_value: "service",
    };
}

pub var app: AppSettings = AppSettings {};

fn schema(builder: &const Schema): void ! ConfigError {
    builder.add(&app.workers)!;
    builder.add(&app.tracing)!;
    builder.add(&app.name)!;
    return;
}

pub fn load_settings(): void ! ConfigError {
    return load(schema);
}

pub fn refresh_settings(): void ! ConfigError {
    return refresh(schema);
}
```

Import the settings by name in other modules:

```cyna
import { app } from settings;

fn worker_count(): usize {
    return app.workers.get();
}
```

Load the schema once before reading settings, then use them directly:

```cyna
import { app, load_settings } from settings;

fn main(): i32 {
    load_settings() catch (problem) {
        return 1;
    };
    if app.workers.get() < 2 {
        return 2;
    }
    app.workers.set(8);
    return 0;
}
```

Loading writes the resolved value into each `Setting`, so every setting that
is part of a schema is declared with `var`, not `const`. Cyna lets named
imports refer to public `var` values across modules. Module-qualified access
such as `settings.app` is limited to public constants, so use
`import { app } from settings` for shared settings.

## Loading and access

`load()` and `refresh()` read the process environment once, resolve every
setting in the schema, and make the new values active only if the whole schema
succeeds. A failed description, duplicate identity, or invalid value leaves
the previous active values and raw environment snapshot unchanged.

- `load()` is the normal initialization call.
- `refresh()` reloads from the current process environment and discards local
  changes made with `set()`.
- `Setting.get()` is non-fallible after a successful load. It reads the value
  owned by that setting directly, with no environment access, C lookup, or
  lock.
- Primitive values are copied directly. A `string` is already an immutable
  shared value, so reading one shares its backing storage rather than copying
  the string bytes or allocating.
- A string returned by `get()` remains valid after later `set()` or `refresh()`
  calls.
- Calling `get()` before a successful load, or for a setting omitted from the
  last successful schema, is a programmer error and stops the program.
- `Setting.set(value)` changes that setting's active value directly. It does
  not allocate, access the environment, or change the process environment.
  Use `std.process.setenv()` when the real process environment must change.
- `get(key)` returns the raw text from the last loaded environment snapshot,
  or `none`. It does not read the current process environment.

Settings are for main-thread use. `load()`, `refresh()`, `get()`, and `set()`
do not provide a worker-sharing contract. Raw `std.config.get(key)` reads the
snapshot under its own lock.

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
never hides a duplicate setting or a failure to read the environment.

`ConfigError` has three cases:

| Error | Meaning |
| --- | --- |
| `invalid_value` | The built-in parser for `T` rejected an environment value. |
| `environment` | The environment snapshot could not be created. |
| `duplicate_setting` | Two settings in the schema have the same identity. |

## Schema values

`Setting<T: ConfigValue>` has four schema fields:

| Field | Type | Meaning |
| --- | --- | --- |
| `key` | `string` | Stable setting identity. Defaults to `""`, which uses `env_name`. |
| `env_name` | `string` | Process environment variable name. |
| `default_value` | `T` | Value used when the variable is absent. |
| `invalid_fallback` | `?T` | Optional value used when parsing fails. Defaults to `none`. |

The struct also contains runtime-owned cells used to activate a transaction
and preserve the previous value after a failed load: `value`,
`value_generation`, `pending`, and `pending_generation`. They have defaults
and must be left out of schema literals. Do not assign them directly; use
`get()`, `set()`, `load()`, and `refresh()`.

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
inline. A string uses Cyna's normal immutable shared backing.

Settings are process-wide `var` values. Their defaults and fallbacks must be
valid static global initializers, such as a number, Boolean, or string. Group
related settings in an ordinary struct when you want one application object,
or declare them separately when direct named imports are more convenient.

Each setting has its own identity. By default that identity is `env_name`. If
two settings read the same environment variable, give them distinct `key`
values:

```cyna
var timeout_seconds: Setting<usize> = {
    key: "timeout_seconds",
    env_name: "APP_TIMEOUT",
    default_value: 10,
};

var timeout_millis: Setting<usize> = {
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
| `load` | `fn load(describe: fn (&const Schema): void ! ConfigError): void ! ConfigError` | Loads and activates the settings from the current environment. |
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
| `get` | `fn get(self: &const Setting<T>): T` | Reads the active value directly, copying scalars or sharing a string. |
| `set` | `fn set(self: &Setting<T>, value: T): void` | Replaces the active value without changing the environment. |

## Environment updates

`set()`, `get()`, and `refresh()` are independent of live `std.process` calls:

```cyna
import { setenv } from std.process;
import { app, refresh_settings } from settings;

setenv("APP_WORKERS", "9") catch (problem) {
    // handle the host error
};
// app.workers.get() still returns the value from the last load.
refresh_settings() catch (problem) {
    // handle the schema error
};
// app.workers.get() now returns 9.
```

`refresh()` overwrites earlier in-memory changes made with `set()`. A string
previously obtained with `get()` continues to refer to its original immutable
backing after either operation.

See [`examples/config_settings.cy`](../../examples/config_settings.cy) for a
runnable example.

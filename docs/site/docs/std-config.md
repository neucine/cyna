# std.config

`std.config` gives a setting a type, a default, an environment name, and a
mutability rule. Applications group settings in their own struct.

Available on macOS arm64 and Linux x86-64.

```cyna
import { ConfigError, Setting, startup, runtime, readonly } from std.config;
```

## Types

### `Setting<T: FromString>`

An owned setting value. `T` must implement `FromString`, so the setting can
parse environment text without an extra parser argument. The fields are
private; use the instance methods.

### `Mutability`

| Case | Meaning |
| --- | --- |
| `startup` | Writable until `freeze()` is called, then fixed. |
| `runtime` | Remains writable. |
| `readonly` | Loads once from the environment, then rejects further loads and changes. |

`readonly` means immutable *after its first successful load*. `load_env` and
`load_env_with` populate the value on that first load; later loads and `set`
return `ConfigError.readonly`.

## Static functions

Constructors infer `T` from the default value. They do not take a parser
argument because `T: FromString` supplies the conversion.

| Function | Signature | Description |
| --- | --- | --- |
| `startup` | `fn startup<T: FromString>(env_name: string, default_value: T): Setting<T>` | Creates a setting that can be frozen after startup. |
| `runtime` | `fn runtime<T: FromString>(env_name: string, default_value: T): Setting<T>` | Creates a setting that remains writable. |
| `readonly` | `fn readonly<T: FromString>(env_name: string, default_value: T): Setting<T>` | Creates a setting that loads once, then rejects further loads and `set`. |
| `parse_positive_usize` | `fn parse_positive_usize(raw: string): usize ! ConfigError` | Validates a non-zero decimal integer that fits `usize`. |
| `parse_non_empty_string` | `fn parse_non_empty_string(raw: string): string ! ConfigError` | Accepts any string with at least one byte. |

```cyna
const workers = startup("APP_WORKERS", 4);
const debug = runtime("APP_DEBUG", false);
const level = readonly("LOG_LEVEL", "info");
```

## Instance methods

### `Setting<T>`

| Method | Signature | Description |
| --- | --- | --- |
| `get` | `fn get(self: &const Setting<T>): T` | Returns the current value. |
| `set` | `fn set(self: &Setting<T>, value: T): void ! ConfigError` | Replaces the value if the setting allows it. |
| `load_env` | `fn load_env(self: &Setting<T>): bool ! ConfigError` | Parses the named environment variable with `T.from_string`; returns whether it existed. |
| `load_env_with` | `fn load_env_with(self: &Setting<T>, parser: fn (string): T ! ConfigError): bool ! ConfigError` | Loads through a custom parser for extra validation. |
| `freeze` | `fn freeze(self: &Setting<T>): void` | Locks a startup setting. |

`load_env` converts any `FromString` error to `ConfigError.invalid_value`.
`load_env_with` returns the parser's error unchanged, so a custom parser can
choose its own `ConfigError` case.

Both load paths are allowed for the first load of a readonly setting and for a
frozen startup setting. They keep the default when the variable is absent.
Changing the value after loading still follows the mutability rule: a second
load or `set` on a readonly setting fails, as does `set` on a frozen startup
setting.

## Errors

| Error | Meaning |
| --- | --- |
| `ConfigError.invalid_value` | `FromString` rejected the raw value, or a custom parser reported it. |
| `ConfigError.startup_locked` | A startup setting was changed after `freeze()`. |
| `ConfigError.readonly` | A readonly setting was loaded again or changed with `set`. |
| `ConfigError.environment` | The current environment could not be read. |

## Examples

Basic startup flow:

```cyna
import { ConfigError, startup } from std.config;

fn configure(): bool ! ConfigError {
    var workers = startup("APP_WORKERS", 4);
    const loaded = workers.load_env()!;
    workers.freeze();
    return loaded;
}
```

Custom validation:

```cyna
import { ConfigError, parse_positive_usize, startup } from std.config;

fn configure_workers(): bool ! ConfigError {
    var workers = startup("APP_WORKERS", 1);
    return workers.load_env_with(parse_positive_usize);
}
```

An environment value that fails `FromString` or the custom parser leaves the
current value unchanged. A missing variable returns `false` from the load call.
If the environment cannot be read at all, the error is
`ConfigError.environment`.

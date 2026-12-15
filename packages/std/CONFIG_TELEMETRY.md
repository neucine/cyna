# Hosted configuration and telemetry

`std.config` and `std.telemetry` are available on `aarch64-apple-darwin`.
They provide the primitives needed by a Cyna port of Affon's compute adapter.

## Configuration

Declare one `Setting<T>` for each application field. Each setting provides an
environment name, a default value, an optional `key` when settings share an
environment variable, and an optional `invalid_fallback`. `T` implements
`FromString` to parse environment text and `Clone` so `get()` can return a
copy. Use `get_shared()` when a read should not clone the cached value.

Describe the complete schema in a function that adds each setting to the
`Schema` builder, then call `std.config.load()` or `refresh()`. The library
reads the process environment into a hash-indexed snapshot, resolves every
setting, and replaces the active cache only when all entries succeed. Both the
environment snapshot and active typed values are indexed by key, so reads do
not scan the schema or environment. Settings imported by other modules use the
same process-wide cache.

`Setting<T>.get()` is non-fallible after a successful load and reads the indexed
cached value without touching the environment, then returns a copy made with
`Clone`. `Setting<T>.get_shared()` is also non-fallible after loading and
returns an `Arc<T>` that retains the cached value without cloning it. A shared
handle keeps its original value valid across later `set()` and `refresh()`
calls. `Setting<T>.set()` replaces one indexed cached value without touching
the environment. Use `std.process.setenv()` to change the real process
environment, and `std.config.refresh()` to load that new environment into the
cache.

A missing variable uses the setting's default. An invalid value fails the load
with `ConfigError.invalid_value` unless the setting declares an explicit
`invalid_fallback`. `std.config.get(key)` returns raw text from the same loaded
environment snapshot.

See [`examples/config_settings.cy`](../../examples/config_settings.cy) for an
executable example. Cyna does not reflect over struct fields or generate
path-based setters, so the schema function lists every setting explicitly.

## Telemetry

`Backend` is an explicit set of callbacks for metric additions and sets, span
starts, events, and span ends. Pass a backend to code that emits evidence.
`Backend.enabled` defaults to `true`; `disabled()` sets it to `false` and
supplies callbacks that discard records. Disabled metric methods return before
calling a callback. Disabled `start_span()` returns a zero handle with the
supplied parent context without reading the clock or calling the span callback.
`Scope.child()` inherits that behavior, and disabled `event()` and `end()` also
return before taking timestamps or calling callbacks. A `Scope` holds the
backend and the host's `SpanHandle`; use `child()` to propagate the parent
context. The host supplies trace and span IDs. Each enabled callback receives a
monotonic timestamp. If the hosted clock fails, the timestamp is zero.
Use `bool_attribute`, `int_attribute`, `float_attribute`, and
`text_attribute` to construct event and span attributes.

Callback arguments, including attribute slices, are borrowed for the duration
of the call. A host that retains records must copy names and attributes.
Callbacks must be safe for the threads from which the application calls them.
The library does not install process-wide state or implicit thread context;
pass `TraceContext` explicitly between spans and workers.

See [`examples/telemetry_backend.cy`](../../examples/telemetry_backend.cy) for
an executable collector. The current ID representation uses 64-bit integers,
so hosts adapting a wider trace identity must maintain that mapping.

# std.telemetry

`std.telemetry` emits metrics, events, and spans through a host-provided
backend. The application chooses the collector by supplying callbacks.

Available on macOS arm64, Linux x86-64, and Windows x86-64.

```cyna
import { Attribute, Backend, Metric, Scope, disabled } from std.telemetry;
```

## Types

### `Metric`

| Field | Type | Meaning |
| --- | --- | --- |
| `group` | `string` | Metric group. |
| `name` | `string` | Metric name. |
| `kind` | `MetricKind` | `counter` or `gauge`. |
| `unit` | `MetricUnit` | `count`, `bytes`, or `nanoseconds`. |

`MetricKind` has the cases `counter` and `gauge`. `MetricUnit` has the cases
`count`, `bytes`, and `nanoseconds`.

### `Attribute`

| Field | Type | Meaning |
| --- | --- | --- |
| `key` | `string` | Attribute name. |
| `kind` | `AttributeKind` | `boolean`, `integer`, `float`, or `text`. |
| `boolean` | `bool` | Boolean payload. |
| `integer` | `i64` | Integer payload. |
| `float` | `f64` | Float payload. |
| `text` | `string` | Text payload. |

Use the attribute constructors instead of filling all payload fields.

`AttributeKind` has the cases `boolean`, `integer`, `float`, and `text`.

### `TraceContext`

| Field | Type | Meaning |
| --- | --- | --- |
| `trace_id` | `u64` | Trace identity. |
| `span_id` | `u64` | Parent span identity. |
| `sampled` | `bool` | Whether the trace is sampled. |

### `SpanHandle`

| Field | Type | Meaning |
| --- | --- | --- |
| `id` | `usize` | Host span identity. |
| `context` | `TraceContext` | Context for child work. |

### `Backend` and `Scope`

`Backend` holds the callback set, its context value, and an `enabled` flag that
defaults to `true`. Set `enabled` to `false`, or use `disabled()`, to make
emission methods return before callbacks or clock reads. `Scope` represents an
open span and carries the backend that will receive its records.

`SpanKind` has the cases `internal`, `server`, `client`, `producer`, and
`consumer`. `SpanStatus` has the cases `unset`, `ok`, and `err`.

## Static functions

Call these through the module or an imported name.

| Function | Signature | Description |
| --- | --- | --- |
| `bool_attribute` | `fn bool_attribute(key: string, value: bool): Attribute` | Creates a boolean attribute. |
| `int_attribute` | `fn int_attribute(key: string, value: i64): Attribute` | Creates an integer attribute. |
| `float_attribute` | `fn float_attribute(key: string, value: f64): Attribute` | Creates a float attribute. |
| `text_attribute` | `fn text_attribute(key: string, value: string): Attribute` | Creates a text attribute. |
| `root_context` | `fn root_context(): TraceContext` | Creates a root trace context. |
| `disabled` | `fn disabled(): Backend` | Creates a backend that drops every record. |

## Instance methods

### `Backend`

| Method | Signature | Description |
| --- | --- | --- |
| `add` | `fn add(self: Backend, metric: Metric, delta: i64): void` | Adds to a counter or gauge. Does nothing when disabled. |
| `set` | `fn set(self: Backend, metric: Metric, value: i64): void` | Sets a gauge value. Does nothing when disabled. |
| `start_span` | `fn start_span(self: Backend, parent: TraceContext, name: string, kind: SpanKind, attributes: []const Attribute): Scope` | Starts a span. When disabled, returns a zero handle with `parent` as its context. |

### `Scope`

| Method | Signature | Description |
| --- | --- | --- |
| `event` | `fn event(self: Scope, name: string, attributes: []const Attribute): void` | Records an event in the span. Does nothing when disabled. |
| `child` | `fn child(self: Scope, name: string, kind: SpanKind, attributes: []const Attribute): Scope` | Starts a child span. When disabled, returns a zero handle with the same parent context. |
| `end` | `fn end(self: Scope, status: SpanStatus): void` | Ends the span. Does nothing when disabled. |

## Disabled backends

`disabled()` sets `Backend.enabled` to `false`. Disabled `add()` and `set()`
return before invoking their callbacks. Disabled `start_span()` does not call
the clock or the span callback; it returns a `Scope` whose handle has `id = 0`
and the supplied parent context. `Scope.child()` uses `start_span()`, so it
inherits that behavior and context. Disabled `event()` and `end()` return
before taking timestamps or invoking callbacks.

## Example

```cyna
import std.telemetry;
import { int_attribute, root_context } from std.telemetry;

fn record_work(backend: telemetry.Backend): void {
    const attributes: [1]telemetry.Attribute = [int_attribute("items", 3)];
    const scope = backend.start_span(
        root_context(),
        "work",
        telemetry.SpanKind.internal,
        attributes[..]
    );
    scope.event("started", attributes[..]);
    scope.end(telemetry.SpanStatus.ok);
}
```

Use `disabled()` when telemetry is not configured; the disabled path avoids
clock reads and callbacks. Attribute slices are borrowed only for the duration
of a callback. Pass `TraceContext` explicitly; there is no implicit thread-local
context.

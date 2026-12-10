# std.time

`std.time` provides elapsed durations, monotonic and wall-clock instants, and
blocking sleeps.

Available on macOS arm64, Linux arm64, Linux x86-64, and Windows x86-64.
Native behavior is verified on macOS arm64.

```cyna
import std.time;
import { Duration, Instant, TimeError, UNIX_EPOCH, WallTime } from std.time;
```

## Types

### `Duration`

`Duration` is a signed elapsed span stored as an opaque `i64` nanosecond count.
Its range is about 292 years in each direction. Values are copied; the type
does not own heap memory.

Create values with:

```cyna
Duration.zero(): Duration
Duration.nanoseconds(value: i64): Duration
Duration.microseconds(value: i64): Duration ! TimeError
Duration.milliseconds(value: i64): Duration ! TimeError
Duration.seconds(value: i64): Duration ! TimeError
Duration.minutes(value: i64): Duration ! TimeError
Duration.hours(value: i64): Duration ! TimeError
```

`nanoseconds` accepts the full internal range directly. The other constructors
report `TimeError.overflow` when a value cannot be represented as nanoseconds.

Read the complete span in a unit with:

```cyna
duration.total_nanoseconds(): i64
duration.total_microseconds(): i64
duration.total_milliseconds(): i64
duration.total_seconds(): i64
duration.total_minutes(): i64
duration.total_hours(): i64
```

These return the whole duration in the named unit, not a clock field. Division
truncates toward zero, so `Duration.nanoseconds(-1_500).total_microseconds()`
is `-1`.

Arithmetic is checked:

```cyna
duration.plus(other: Duration): Duration ! TimeError
duration.minus(other: Duration): Duration ! TimeError
duration.negated(): Duration ! TimeError
```

`Duration` implements `Equal` and `Order`. Use `equal` and `compare`; Cyna does
not currently make comparison operators available to library-defined value
types.

### `Instant`

`Instant` is an opaque point from the host's monotonic clock. It has no public
numeric epoch and cannot be serialized or converted to `WallTime`. A value is
meaningful only with other monotonic readings from the same Cyna process
session.

```cyna
Instant.now(): Instant ! TimeError
instant.elapsed(): Duration ! TimeError
instant.duration_since(other: Instant): Duration ! TimeError
instant.plus(duration: Duration): Instant ! TimeError
instant.minus(duration: Duration): Instant ! TimeError
```

`elapsed` is equivalent to `Instant.now().duration_since(instant)`. A
difference is negative when its receiver is earlier. `Instant` implements
`Equal` and `Order`, and its methods propagate `TimeError.overflow` from
checked arithmetic.

### `WallTime`

`WallTime` is an opaque point from the adjustable wall clock. It stores signed
seconds since the Unix epoch plus nanoseconds in `0..999_999_999`. The
two-field representation follows the canonical Unix representation used by
Java's `Instant` and avoids the year-2262 limit of a signed nanosecond count.

```cyna
WallTime.now(): WallTime ! TimeError
WallTime.unix(seconds: i64, nanoseconds: u32): WallTime ! TimeError

wall.unix_seconds(): i64
wall.unix_nanoseconds(): u32
wall.duration_since(other: WallTime): Duration ! TimeError
wall.plus(duration: Duration): WallTime ! TimeError
wall.minus(duration: Duration): WallTime ! TimeError
```

`WallTime.unix` reports `TimeError.invalid_time` when `nanoseconds` is at least
one billion. Seconds use floor semantics and nanoseconds are always
nonnegative. For example, `WallTime.unix(-1, 500_000_000)` represents
`1969-12-31T23:59:59.500Z`.

Use the module constant `UNIX_EPOCH` for the zero point. Cyna does not yet
support associated constants:

```cyna
const epoch: WallTime = UNIX_EPOCH;
```

`WallTime` implements `Equal` and `Order`, comparing seconds and then
nanoseconds. Convert a wall-time difference to `Duration` only when you need
elapsed or arithmetic operations. The conversion reports
`TimeError.overflow` when the difference is outside the `Duration` range.
Wall-clock readings can move backward because the host may adjust its clock.

Persist both fields without losing their relationship. The pair
`(unix_seconds, unix_nanoseconds)` is the portable wall-time representation.
Do not mix `WallTime` and `Instant` in comparisons, differences, or arithmetic.

## Sleeping

```cyna
sleep(duration: Duration): void ! TimeError
sleep_until(deadline: Instant): void ! TimeError
```

`sleep` returns immediately for a zero duration and reports
`TimeError.invalid_duration` for a negative duration. A successful sleep does
not return before the requested duration; the host may sleep longer.
Interruptions that expose remaining time resume the sleep.

`sleep_until` calculates the positive remaining span against the monotonic
clock. It returns immediately when the deadline has passed or equals the
current instant. Neither function supports cancellation. Cancellation needs a
portable design that is outside this module's current contract.

## Errors

| Error | Meaning |
| --- | --- |
| `TimeError.unavailable` | The host clock or sleep operation is unavailable. |
| `TimeError.overflow` | Checked conversion or arithmetic is outside the supported range. |
| `TimeError.invalid_duration` | A negative duration was passed to `sleep`. |
| `TimeError.invalid_time` | A wall-time field is outside its valid range. |

Host-specific operating-system error codes are not exposed.

## Example

```cyna
import std.time;
import { Duration, Instant, TimeError, WallTime } from std.time;

fn pause(): Duration ! TimeError {
    const start = Instant.now()!;
    const delay = Duration.milliseconds(10)!;
    time.sleep(delay)!;
    return start.elapsed()!;
}

fn read_wall_clock(): WallTime ! TimeError {
    return WallTime.now()!;
}
```

## Scope

This module does not provide calendar dates, time zones, daylight-saving rules,
weekday names, or localized formatting. Those operations need time-zone data
and calendar policy and belong to a later `std.datetime` design.

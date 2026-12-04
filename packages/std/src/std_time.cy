//! Wall-clock, monotonic time, and duration helpers.

pub enum TimeError: i32 {
    unavailable = 0,
    overflow,
    invalid_duration,
    invalid_time,
}

const max_i64: i64 = 9223372036854775807;
const min_i64: i64 = -9223372036854775807 - 1;
const nanoseconds_per_microsecond: i64 = 1000;
const nanoseconds_per_millisecond: i64 = 1000000;
const nanoseconds_per_second: i64 = 1000000000;
const nanoseconds_per_minute: i64 = 60000000000;
const nanoseconds_per_hour: i64 = 3600000000000;
const max_duration_seconds: i64 = 9223372036;

fn checked_add_i64(left: i64, right: i64): i64 ! TimeError {
    if right > 0 and left > max_i64 - right {
        throw TimeError.overflow;
    }
    if right < 0 and left < min_i64 - right {
        throw TimeError.overflow;
    }
    return left + right;
}

fn checked_sub_i64(left: i64, right: i64): i64 ! TimeError {
    if right == min_i64 {
        if left < 0 {
            return left - right;
        }
        throw TimeError.overflow;
    }
    return checked_add_i64(left, -right);
}

fn checked_mul_i64(value: i64, factor: i64): i64 ! TimeError {
    const limit = max_i64 / factor;
    if value > limit or value < -limit {
        throw TimeError.overflow;
    }
    return value * factor;
}

fn ordered_seconds_difference(left: i64, right: i64): i64 ! TimeError {
    const furthest_whole_second = max_duration_seconds + 1;
    if left > right {
        if right <= max_i64 - furthest_whole_second and
        left > right + furthest_whole_second {
            throw TimeError.overflow;
        }
        return checked_sub_i64(left, right);
    }
    if left < right {
        if right >= min_i64 + furthest_whole_second and
        left < right - furthest_whole_second {
            throw TimeError.overflow;
        }
        return checked_sub_i64(left, right);
    }
    return 0;
}

fn nanoseconds_from_seconds_and_fraction(seconds: i64, fraction: i64): i64 ! TimeError {
    const max_whole_seconds = max_i64 / nanoseconds_per_second;
    if seconds > max_whole_seconds + 1 or seconds < -max_whole_seconds - 1 {
        throw TimeError.overflow;
    }
    if seconds == max_whole_seconds + 1 {
        const minimum_fraction = max_i64 - max_whole_seconds * nanoseconds_per_second -
        nanoseconds_per_second;
        if fraction < minimum_fraction {
            throw TimeError.overflow;
        }
        return try checked_add_i64(max_i64, fraction - minimum_fraction);
    }
    if seconds == -max_whole_seconds - 1 {
        const minimum_fraction = min_i64 + max_whole_seconds * nanoseconds_per_second +
        nanoseconds_per_second;
        if fraction < minimum_fraction {
            throw TimeError.overflow;
        }
        return try checked_add_i64(min_i64, fraction - minimum_fraction);
    }
    const whole = try checked_mul_i64(seconds, nanoseconds_per_second);
    return checked_add_i64(whole, fraction);
}

pub struct Duration {
    nanos: i64;

    pub fn zero(): Duration {
        return Duration {
            nanos: 0
        };
    }

    pub fn nanoseconds(value: i64): Duration {
        return Duration {
            nanos: value
        };
    }

    pub fn microseconds(value: i64): Duration ! TimeError {
        return Duration {
            nanos: try checked_mul_i64(value, nanoseconds_per_microsecond)
        };
    }

    pub fn milliseconds(value: i64): Duration ! TimeError {
        return Duration {
            nanos: try checked_mul_i64(value, nanoseconds_per_millisecond)
        };
    }

    pub fn seconds(value: i64): Duration ! TimeError {
        return Duration {
            nanos: try checked_mul_i64(value, nanoseconds_per_second)
        };
    }

    pub fn minutes(value: i64): Duration ! TimeError {
        return Duration {
            nanos: try checked_mul_i64(value, nanoseconds_per_minute)
        };
    }

    pub fn hours(value: i64): Duration ! TimeError {
        return Duration {
            nanos: try checked_mul_i64(value, nanoseconds_per_hour)
        };
    }

    pub fn total_nanoseconds(self: &const Duration): i64 {
        return self.nanos;
    }

    pub fn total_microseconds(self: &const Duration): i64 {
        return self.nanos / nanoseconds_per_microsecond;
    }

    pub fn total_milliseconds(self: &const Duration): i64 {
        return self.nanos / nanoseconds_per_millisecond;
    }

    pub fn total_seconds(self: &const Duration): i64 {
        return self.nanos / nanoseconds_per_second;
    }

    pub fn total_minutes(self: &const Duration): i64 {
        return self.nanos / nanoseconds_per_minute;
    }

    pub fn total_hours(self: &const Duration): i64 {
        return self.nanos / nanoseconds_per_hour;
    }

    pub fn plus(self: &const Duration, other: Duration): Duration ! TimeError {
        return Duration {
            nanos: try checked_add_i64(self.nanos, other.nanos)
        };
    }

    pub fn minus(self: &const Duration, other: Duration): Duration ! TimeError {
        return Duration {
            nanos: try checked_sub_i64(self.nanos, other.nanos)
        };
    }

    pub fn negated(self: &const Duration): Duration ! TimeError {
        if self.nanos == min_i64 {
            throw TimeError.overflow;
        }
        return Duration {
            nanos: -self.nanos
        };
    }
}

impl Duration: Equal {
    fn equal(self: &const Duration, other: &const Duration): bool {
        return self.nanos == other.nanos;
    }
}

impl Duration: Order {
    fn compare(self: &const Duration, other: &const Duration): Ordering {
        if self.nanos < other.nanos {
            return Ordering.less;
        }
        if self.nanos > other.nanos {
            return Ordering.greater;
        }
        return Ordering.equal;
    }
}

pub struct Instant {
    nanos: i64;

    pub fn now(): Instant ! TimeError {
        return Instant {
            nanos: try monotonic_ns_raw()
        };
    }

    pub fn elapsed(self: &const Instant): Duration ! TimeError {
        return self.duration_since(try Instant.now());
    }

    pub fn duration_since(self: &const Instant, other: Instant): Duration ! TimeError {
        return Duration {
            nanos: try checked_sub_i64(self.nanos, other.nanos)
        };
    }

    pub fn plus(self: &const Instant, duration: Duration): Instant ! TimeError {
        return Instant {
            nanos: try checked_add_i64(self.nanos, duration.nanos)
        };
    }

    pub fn minus(self: &const Instant, duration: Duration): Instant ! TimeError {
        return Instant {
            nanos: try checked_sub_i64(self.nanos, duration.nanos)
        };
    }
}

impl Instant: Equal {
    fn equal(self: &const Instant, other: &const Instant): bool {
        return self.nanos == other.nanos;
    }
}

impl Instant: Order {
    fn compare(self: &const Instant, other: &const Instant): Ordering {
        if self.nanos < other.nanos {
            return Ordering.less;
        }
        if self.nanos > other.nanos {
            return Ordering.greater;
        }
        return Ordering.equal;
    }
}

pub c struct WallTime {
    seconds: i64;
    nanoseconds: u32;

    pub fn now(): WallTime ! TimeError {
        return try now_wall_raw();
    }

    pub fn unix(seconds: i64, nanoseconds: u32): WallTime ! TimeError {
        if nanoseconds >= 1000000000 {
            throw TimeError.invalid_time;
        }
        return WallTime {
            seconds: seconds,
            nanoseconds: nanoseconds
        };
    }

    pub fn unix_seconds(self: &const WallTime): i64 {
        return self.seconds;
    }

    pub fn unix_nanoseconds(self: &const WallTime): u32 {
        return self.nanoseconds;
    }

    pub fn duration_since(self: &const WallTime, other: WallTime): Duration ! TimeError {
        const seconds = try ordered_seconds_difference(self.seconds, other.seconds);
        const fraction = self.nanoseconds as i64 - other.nanoseconds as i64;
        return Duration {
            nanos: try nanoseconds_from_seconds_and_fraction(seconds, fraction)
        };
    }

    pub fn plus(self: &const WallTime, duration: Duration): WallTime ! TimeError {
        return self.adjust(duration, false);
    }

    pub fn minus(self: &const WallTime, duration: Duration): WallTime ! TimeError {
        return self.adjust(duration, true);
    }

    fn adjust(self: &const WallTime, duration: Duration, subtract: bool): WallTime ! TimeError {
        const quotient = duration.nanos / nanoseconds_per_second;
        const remainder = duration.nanos % nanoseconds_per_second;
        var whole = quotient;
        var fraction = remainder;
        if remainder < 0 {
            whole = quotient - 1;
            fraction = remainder + nanoseconds_per_second;
        }
        if subtract {
            whole = -whole;
            if fraction != 0 {
                whole = try checked_add_i64(whole, -1);
                fraction = nanoseconds_per_second - fraction;
            }
        }

        var seconds = try checked_add_i64(self.seconds, whole);
        var nanos = self.nanoseconds as i64 + fraction;
        if nanos >= nanoseconds_per_second {
            nanos = nanos - nanoseconds_per_second;
            seconds = try checked_add_i64(seconds, 1);
        }
        return WallTime {
            seconds: seconds,
            nanoseconds: nanos as u32
        };
    }
}

impl WallTime: Equal {
    fn equal(self: &const WallTime, other: &const WallTime): bool {
        return self.seconds == other.seconds and self.nanoseconds == other.nanoseconds;
    }
}

impl WallTime: Order {
    fn compare(self: &const WallTime, other: &const WallTime): Ordering {
        if self.seconds < other.seconds {
            return Ordering.less;
        }
        if self.seconds > other.seconds {
            return Ordering.greater;
        }
        if self.nanoseconds < other.nanoseconds {
            return Ordering.less;
        }
        if self.nanoseconds > other.nanoseconds {
            return Ordering.greater;
        }
        return Ordering.equal;
    }
}

pub const UNIX_EPOCH: WallTime = {
    seconds: 0,
    nanoseconds: 0
};

pub fn sleep(duration: Duration): void ! TimeError {
    if duration.nanos == 0 {
        return;
    }
    if duration.nanos < 0 {
        throw TimeError.invalid_duration;
    }
    try sleep_ns(duration.nanos);
    return;
}

pub fn sleep_until(deadline: Instant): void ! TimeError {
    const remaining = try deadline.duration_since(try Instant.now());
    if remaining.nanos <= 0 {
        return;
    }
    try sleep(remaining);
    return;
}

// Migration bridge for incrementally timestamped telemetry callbacks. It is
// intentionally omitted from public documentation while callers move to the
// typed API.
pub fn monotonic_ns(): i64 ! TimeError {
    return try monotonic_ns_raw();
}

extern {
    c fn now_wall_raw(): WallTime ! TimeError;
    c fn monotonic_ns_raw(): i64 ! TimeError;
    c fn sleep_ns(duration: i64): void ! TimeError;
}

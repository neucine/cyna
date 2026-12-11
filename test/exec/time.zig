const std = @import("std");
const helpers = @import("../helpers.zig");

test "std.time typed values, arithmetic, clocks, and sleeping" {
    const source =
        \\import std.time;
        \\import { Duration, Instant, WallTime, TimeError, UNIX_EPOCH } from std.time;
        \\
        \\fn duration_checks(): i32 {
        \\    const zero = Duration.zero();
        \\    if zero.total_nanoseconds() != 0 { return 1; }
        \\    const negative = Duration.nanoseconds(-1_500);
        \\    if negative.total_nanoseconds() != -1_500 { return 2; }
        \\    if negative.total_microseconds() != -1 { return 3; }
        \\    const positive = negative.negated() catch (code) { return 4; };
        \\    if positive.total_nanoseconds() != 1_500 { return 4; }
        \\    const micros = Duration.microseconds(2) catch (code) { return 5; };
        \\    const millis = Duration.milliseconds(3) catch (code) { return 6; };
        \\    const three_millis = Duration.milliseconds(3) catch (code) { return 18; };
        \\    const seconds = Duration.seconds(4) catch (code) { return 7; };
        \\    const minutes = Duration.minutes(5) catch (code) { return 8; };
        \\    const hours = Duration.hours(6) catch (code) { return 9; };
        \\    if micros.total_nanoseconds() != 2_000 { return 10; }
        \\    if millis.total_nanoseconds() != 3_000_000 { return 11; }
        \\    if seconds.total_nanoseconds() != 4_000_000_000 { return 12; }
        \\    if minutes.total_nanoseconds() != 300_000_000_000 { return 13; }
        \\    if hours.total_nanoseconds() != 21_600_000_000_000 { return 14; }
        \\    if millis.total_seconds() != 0 { return 15; }
        \\    const minute = Duration.seconds(60) catch (code) { return 16; };
        \\    if minute.total_minutes() != 1 { return 16; }
        \\    const hour = Duration.hours(1) catch (code) { return 17; };
        \\    if hour.total_hours() != 1 { return 17; }
        \\    if micros.compare(&millis) != Ordering.less or not millis.equal(&three_millis) {
        \\        return 19;
        \\    }
        \\    const sum = micros.plus(millis) catch (code) { return 20; };
        \\    if sum.total_nanoseconds() != 3_002_000 { return 21; }
        \\    const difference = millis.minus(micros) catch (code) { return 22; };
        \\    if difference.total_nanoseconds() != 2_998_000 { return 23; }
        \\    const minimum = Duration.nanoseconds(-9223372036854775807 - 1);
        \\    const maximum = Duration.nanoseconds(9223372036854775807);
        \\    const negative_one = Duration.nanoseconds(-1);
        \\    const minimum_difference = minimum.minus(minimum) catch (code) { return 24; };
        \\    if minimum_difference.total_nanoseconds() != 0 { return 24; }
        \\    const across = negative_one.minus(minimum) catch (code) { return 24; };
        \\    if across.total_nanoseconds() != 9223372036854775807 { return 24; }
        \\    var saw_seconds_overflow = false;
        \\    const too_large = Duration.seconds(9_223_372_037) catch (code) {
        \\        if code != TimeError.overflow { return 24; }
        \\        saw_seconds_overflow = true;
        \\        yield Duration.zero();
        \\    };
        \\    var saw_negate_overflow = false;
        \\    const negated_minimum = minimum.negated() catch (code) {
        \\        if code != TimeError.overflow { return 25; }
        \\        saw_negate_overflow = true;
        \\        yield Duration.zero();
        \\    };
        \\    var saw_add_overflow = false;
        \\    const added_maximum = maximum.plus(Duration.nanoseconds(1)) catch (code) {
        \\        if code != TimeError.overflow { return 26; }
        \\        saw_add_overflow = true;
        \\        yield Duration.zero();
        \\    };
        \\    var saw_micros_overflow = false;
        \\    const micros_too_large = Duration.microseconds(9_223_372_036_854_776) catch (code) {
        \\        if code != TimeError.overflow { return 28; }
        \\        saw_micros_overflow = true;
        \\        yield Duration.zero();
        \\    };
        \\    var saw_millis_overflow = false;
        \\    const millis_too_large = Duration.milliseconds(9_223_372_036_855) catch (code) {
        \\        if code != TimeError.overflow { return 28; }
        \\        saw_millis_overflow = true;
        \\        yield Duration.zero();
        \\    };
        \\    var saw_minutes_overflow = false;
        \\    const minutes_too_large = Duration.minutes(153_722_868) catch (code) {
        \\        if code != TimeError.overflow { return 28; }
        \\        saw_minutes_overflow = true;
        \\        yield Duration.zero();
        \\    };
        \\    var saw_hours_overflow = false;
        \\    const hours_too_large = Duration.hours(2_562_048) catch (code) {
        \\        if code != TimeError.overflow { return 28; }
        \\        saw_hours_overflow = true;
        \\        yield Duration.zero();
        \\    };
        \\    if not saw_seconds_overflow or not saw_negate_overflow or not saw_add_overflow or
        \\        not saw_micros_overflow or not saw_millis_overflow or
        \\        not saw_minutes_overflow or not saw_hours_overflow {
        \\        return 27;
        \\    }
        \\    return 0;
        \\}
        \\
        \\fn wall_checks(): i32 {
        \\    const before_epoch = WallTime.unix(-1, 500_000_000) catch (code) { return 30; };
        \\    if before_epoch.unix_seconds() != -1 { return 31; }
        \\    if before_epoch.unix_nanoseconds() != 500_000_000 { return 32; }
        \\    if before_epoch.compare(&UNIX_EPOCH) != Ordering.less { return 33; }
        \\    const since_epoch = before_epoch.duration_since(UNIX_EPOCH) catch (code) { return 34; };
        \\    if since_epoch.total_nanoseconds() != -500_000_000 { return 35; }
        \\    const crossing = before_epoch.plus(Duration.nanoseconds(500_000_000)) catch (code) { return 36; };
        \\    if not crossing.equal(&UNIX_EPOCH) { return 37; }
        \\    const earlier = before_epoch.minus(Duration.nanoseconds(500_000_000)) catch (code) { return 38; };
        \\    if earlier.unix_seconds() != -1 or earlier.unix_nanoseconds() != 0 { return 39; }
        \\    const invalid = WallTime.unix(0, 1_000_000_000) catch (code) {
        \\        if code != TimeError.invalid_time { return 40; }
        \\        yield UNIX_EPOCH;
        \\    };
        \\    if invalid.unix_seconds() != 0 { return 40; }
        \\    const latest = WallTime.unix(9_223_372_036, 854_775_807) catch (code) { return 42; };
        \\    const latest_part = latest.duration_since(UNIX_EPOCH) catch (code) { return 43; };
        \\    if latest_part.total_nanoseconds() != 9_223_372_036_854_775_807 { return 44; }
        \\    const epoch = UNIX_EPOCH;
        \\    const reverse_latest = epoch.duration_since(latest) catch (code) { return 45; };
        \\    if reverse_latest.total_nanoseconds() != -9_223_372_036_854_775_807 { return 46; }
        \\    const furthest = WallTime.unix(9_223_372_037, 0) catch (code) { return 47; };
        \\    const far = furthest.duration_since(UNIX_EPOCH) catch (code) {
        \\        if code != TimeError.overflow { return 48; }
        \\        yield Duration.zero();
        \\    };
        \\    if far.total_nanoseconds() != 0 { return 49; }
        \\    const maximum_wall = WallTime.unix(9_223_372_036_854_775_807, 0) catch (code) { return 54; };
        \\    const one_second = Duration.seconds(1) catch (code) { return 55; };
        \\    var saw_wall_add_overflow = false;
        \\    const added_wall = maximum_wall.plus(one_second) catch (code) {
        \\        if code != TimeError.overflow { return 55; }
        \\        saw_wall_add_overflow = true;
        \\        yield UNIX_EPOCH;
        \\    };
        \\    const minimum_wall = WallTime.unix(-9_223_372_036_854_775_807 - 1, 0) catch (code) { return 56; };
        \\    var saw_wall_sub_overflow = false;
        \\    const subtracted_wall = minimum_wall.minus(Duration.nanoseconds(1)) catch (code) {
        \\        if code != TimeError.overflow { return 57; }
        \\        saw_wall_sub_overflow = true;
        \\        yield UNIX_EPOCH;
        \\    };
        \\    if not saw_wall_add_overflow or not saw_wall_sub_overflow { return 58; }
        \\    return 0;
        \\}
        \\
        \\fn instant_checks(): i32!TimeError {
        \\    const start = Instant.now()!;
        \\    const finish = Instant.now()!;
        \\    const elapsed = finish.duration_since(start)!;
        \\    if elapsed.total_nanoseconds() < 0 { return 50; }
        \\    const delay = Duration.milliseconds(2)!;
        \\    const deadline = start.plus(delay)!;
        \\    time.sleep_until(deadline)!;
        \\    const after = Instant.now()!;
        \\    if after.compare(&deadline) == Ordering.less { return 51; }
        \\    time.sleep(delay)!;
        \\    const paused = Instant.now()!;
        \\    const slept = paused.duration_since(deadline)!;
        \\    if slept.total_nanoseconds() < delay.total_nanoseconds() { return 52; }
        \\    const negative = Duration.nanoseconds(-1);
        \\    time.sleep(negative) catch (code) {
        \\        if code != TimeError.invalid_duration { return 53; }
        \\    };
        \\    return 0;
        \\}
        \\
        \\fn main(): i32 {
        \\    const durations = duration_checks();
        \\    if durations != 0 { return durations; }
        \\    const walls = wall_checks();
        \\    if walls != 0 { return walls; }
        \\    const instants = instant_checks() catch (code) { return 60; };
        \\    return instants;
        \\}
    ;

    try helpers.expectNativeSourceExitCode(std.testing.allocator, "std_time_typed.cy", source, 0);
}

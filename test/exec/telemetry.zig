const std = @import("std");

const helpers = @import("../helpers.zig");

test "disabled telemetry skips metrics spans children events and ends" {
    const source =
        \\import std.telemetry;
        \\import { Attribute, Backend, Metric, MetricKind, MetricUnit, SpanHandle, SpanKind, SpanStatus, TraceContext, int_attribute } from std.telemetry;
        \\
        \\var add_calls: i64 = 0;
        \\var set_calls: i64 = 0;
        \\var start_calls: i64 = 0;
        \\var event_calls: i64 = 0;
        \\var end_calls: i64 = 0;
        \\
        \\fn observe_add(context: usize, metric: Metric, value: i64): void {
        \\    add_calls = add_calls + value;
        \\}
        \\
        \\fn observe_set(context: usize, metric: Metric, value: i64): void {
        \\    set_calls = set_calls + value;
        \\}
        \\
        \\fn observe_start(
        \\    context: usize,
        \\    parent: TraceContext,
        \\    timestamp: i64,
        \\    name: string,
        \\    kind: SpanKind,
        \\    attributes: []const Attribute
        \\): SpanHandle {
        \\    start_calls = start_calls + 1;
        \\    return SpanHandle {
        \\        id: 11,
        \\        context: TraceContext {
        \\            trace_id: parent.trace_id,
        \\            span_id: 11,
        \\            sampled: parent.sampled,
        \\        },
        \\    };
        \\}
        \\
        \\fn observe_event(
        \\    context: usize,
        \\    handle: usize,
        \\    timestamp: i64,
        \\    name: string,
        \\    attributes: []const Attribute
        \\): void {
        \\    event_calls = event_calls + 1;
        \\}
        \\
        \\fn observe_end(
        \\    context: usize,
        \\    handle: usize,
        \\    timestamp: i64,
        \\    status: SpanStatus
        \\): void {
        \\    end_calls = end_calls + 1;
        \\}
        \\
        \\fn reset_counts(): void {
        \\    add_calls = 0;
        \\    set_calls = 0;
        \\    start_calls = 0;
        \\    event_calls = 0;
        \\    end_calls = 0;
        \\}
        \\
        \\fn no_calls(): bool {
        \\    return add_calls == 0 and
        \\        set_calls == 0 and
        \\        start_calls == 0 and
        \\        event_calls == 0 and
        \\        end_calls == 0;
        \\}
        \\
        \\fn main(): i32 {
        \\    const attributes: [1]Attribute = [int_attribute("step", 42)];
        \\    const metric = Metric {
        \\        group: "compute",
        \\        name: "runs",
        \\        kind: MetricKind.counter,
        \\        unit: MetricUnit.count,
        \\    };
        \\    const parent = TraceContext {
        \\        trace_id: 7,
        \\        span_id: 3,
        \\        sampled: true,
        \\    };
        \\    const active = Backend {
        \\        context: 0,
        \\        metric_add: observe_add,
        \\        metric_set: observe_set,
        \\        span_start: observe_start,
        \\        span_event: observe_event,
        \\        span_end: observe_end,
        \\        enabled: true,
        \\    };
        \\    active.add(metric, 2);
        \\    active.set(metric, 3);
        \\    const scope = active.start_span(parent, "root", SpanKind.internal, attributes[..]);
        \\    const child = scope.child("child", SpanKind.client, attributes[..]);
        \\    scope.event("parent.event", attributes[..]);
        \\    child.event("child.event", attributes[..]);
        \\    child.end(SpanStatus.ok);
        \\    scope.end(SpanStatus.ok);
        \\    if add_calls != 2 or set_calls != 3 or start_calls != 2 or
        \\       event_calls != 2 or end_calls != 2 {
        \\        return 1;
        \\    }
        \\
        \\    reset_counts();
        \\    const disabled = Backend {
        \\        context: 0,
        \\        metric_add: observe_add,
        \\        metric_set: observe_set,
        \\        span_start: observe_start,
        \\        span_event: observe_event,
        \\        span_end: observe_end,
        \\        enabled: false,
        \\    };
        \\    if disabled.enabled or telemetry.disabled().enabled {
        \\        return 2;
        \\    }
        \\    disabled.add(metric, 2);
        \\    disabled.set(metric, 3);
        \\    const skipped = disabled.start_span(parent, "root", SpanKind.internal, attributes[..]);
        \\    if skipped.handle.id != 0 or
        \\       skipped.handle.context.trace_id != parent.trace_id or
        \\       skipped.handle.context.span_id != parent.span_id {
        \\        return 3;
        \\    }
        \\    const skipped_child = skipped.child("child", SpanKind.client, attributes[..]);
        \\    skipped.event("parent.event", attributes[..]);
        \\    skipped_child.event("child.event", attributes[..]);
        \\    skipped_child.end(SpanStatus.ok);
        \\    skipped.end(SpanStatus.ok);
        \\    if not no_calls() {
        \\        return 4;
        \\    }
        \\    return 42;
        \\}
    ;

    try helpers.expectNativeSourceExitCode(
        std.testing.allocator,
        "native_telemetry_disabled.cy",
        source,
        42,
    );
}

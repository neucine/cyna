# Cyna Concurrency

Use a task group when you want to start work, retrieve results, and wait for
the group to finish. Use a low-level thread when you need to manage a worker's
join or detach operation directly. Use synchronization handles when workers
need shared mutable state.

## Availability

| Module | Targets accepted by the package manifest |
| --- | --- |
| [`std.thread`](std/THREAD.md) | Apple Silicon macOS, Linux arm64, Linux x86-64 |
| [`std.sync`](std/SYNC.md) | Apple Silicon macOS, Linux arm64, Linux x86-64, Windows x86-64 |

A build also needs the target's libraries and toolchain. See
[Toolchain](TOOLCHAIN.md) for setup.

## Start and finish a task group

A `TaskGroup` manages work. A `Task<R>` represents your interest in one
result. `join()` consumes a task handle to collect its result. `finish()`
consumes the group handle, closes it to new root submissions, and waits for
all its work.

```cyna
import { TaskGroup } from std.thread;

fn worker(value: i32): i32 {
    return value + 1;
}

fn main(): i32 {
    const group = TaskGroup.init(2) catch (code) { return 1; };

    const task = group.spawn(worker, 41) catch (code) {
        group.cancel_and_wait();
        return 2;
    };

    const value = task.join() catch (code) {
        group.cancel_and_wait();
        return 3;
    };

    group.finish();
    println(value);
    return 0;
}
```

This program prints `42`. Both failure paths after initialization settle the
group before returning. The compiler tracks handle use, while the caller is
responsible for settling the group on every path. Wait for settlement before
releasing any resources that admitted work may still use.

Spawning passes the input by value. If admission fails, the call cleans up
any owned input it received. Keep task and group handles in local bindings
when consuming them. To consume a handle stored in an aggregate, first move
it to a local using a supported removal operation.

### Poll, discard, or cancel

- `task.try_join()` returns `none` while work is pending. A terminal outcome
  clears the handle, including on error. For `Task<void>`, use
  `try_join_void(&task)`.
- `task.discard()` releases interest in the result. The group still manages
  the execution and waits for it at settlement.
- `task.cancel()` requests cancellation. Use `group.cancel_and_wait()` to
  close admission, request cancellation, and wait for admitted work to retire.
  Cancellation is cooperative.

A worker started with `spawn_context` receives a borrowed `TaskContext` for
that invocation. It can check `is_cancelled()` and submit descendants with
`context.spawn()`. During `finish()`, live contexts can still submit
descendants. During `cancel_and_wait()`, all new submissions are rejected.

If the worker returns `T!E`, handle `TaskStatus` when collecting the result,
then handle the worker's own error `E` from the returned value. The failure
trace of a collected result remains available after group settlement. The
task's result type is inferred. For signatures and status values, use the
[thread API reference](std/THREAD.md).

## What can cross a worker boundary

The compiler checks the input and result types and the code reachable from
the worker. An ordinary named entry function needs no annotation. Reachable
access to unsynchronized mutable globals or opaque foreign calls needs a
safe boundary the compiler can recognize.

Scalars and immutable strings can cross by value. Structs can cross when
their fields are transferable, and unions require transferable payloads in
every case. Owned dense and sparse storage can move to a worker when its
elements are transferable. References, slices, raw pointers, and ordinary
mutable library containers are rejected as worker inputs or results. A
`TaskContext` borrow stays with the invocation that received it.

Use the synchronization wrappers below for shared mutable state. A successful
compiler check establishes the transfer and worker checks. The caller still
controls locking order, cancellation, and when to destroy shared resources.

## Join or detach a thread

`std.thread.spawn` starts a worker whose entry returns `void` and returns an
owned `Thread` handle on success. `ThreadId` identifies a thread and can be
obtained through `Thread.id()` or `thread.current_id()`.

Call `join()` to wait for completion or `detach()` to let the worker continue
without a later join. Both consume the handle and return a `ThreadOutcome`.
On `.retry`, the payload contains the error code and the handle for another
attempt. Dropping the handle or letting it go out of scope leaves the worker
running independently. Call `join()` and handle its outcome when you need
to know the worker has finished. See the [thread API reference](std/THREAD.md).

## Share mutable state

`std.sync` provides mutexes, condition variables, and atomic cells.
Copying one of these handles gives access to the same primitive. Destroy it
only after every worker that can use it has finished. `Condvar.wait(mutex)`
releases the mutex while waiting and reacquires it before returning. For
atomic operations, choose the memory order required by your synchronization
protocol. Volatile access provides no thread synchronization.

Use `Shared<T>` or `Locked<T>` for a mutex-protected value, or
`ConcurrentList<T>` and `ConcurrentSlotMap<T>` for protected collections.
Separate method calls take separate locks. To perform several operations on
the protected value under one lock, use a scoped `with` or `with_result`
callback. Access to the protected value lasts for the callback. See the
[synchronization API reference](std/SYNC.md).

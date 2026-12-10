# std.io

`std.io` defines byte-oriented reading and writing protocols, buffered
wrappers, and small stream helpers.

Available on all bundled targets.

```cyna
import std.io;
import { IoError, Reader, Writer, write_all } from std.io;
import { buffered_reader, buffered_writer } from std.io;
```

## Types

### `Stdin`, `Stdout`, and `Stderr`

`Stdin` implements `Reader`. `Stdout` and `Stderr` implement `Writer` and
`Flushable`. All three values are non-owning views of a process stream.

### `Reader`

Protocol for sequential byte input. An empty destination returns `0`
immediately. With a nonempty destination, `0` means end of input. A reader
never reports more bytes than the destination can hold.

An error delivers zero bytes to the destination. If a reader can deliver some
bytes before a failure, it returns that count and reports the failure on a
later call.

### `Writer`

Protocol for sequential byte output. A writer may accept fewer bytes than
supplied but must report the count it accepted. An error accepts zero bytes.
Partial progress returns a count and leaves the failure for a later call.

### `Flushable`

Protocol for output with a separate flush step. `flush(): void ! IoError` must
confirm delivery through the writer's own pending state.

### `BufferedReader<R: Reader>`

An owned reader wrapper with a default 8192-byte buffer. It serves buffered
bytes first. When the buffer is empty and the destination is at least as large
as the buffer, it reads directly into the destination without an extra copy.

### `BufferedWriter<W: Writer & Flushable>`

An owned writer wrapper with a default 8192-byte buffer. It combines small
writes and sends full buffers to the inner writer without flushing it. Newline
bytes have no special effect.

### Channel callbacks

`WriterWriteFn` is used by `install_stdout_writer` and
`install_stderr_writer`. `ReaderReadFn` has the same shape with a writable byte
pointer. Both return a byte count, or a negative value on failure:

```cyna
type WriterWriteFn = c fn (*c_char, c_llong, ?*c_void): c_llong;
type ReaderReadFn = c fn (*c_char, c_llong, ?*c_void): c_llong;
```

## Static functions

Call these through the module or an imported name.

| Function | Signature | Description |
| --- | --- | --- |
| `read_to_end` | `fn read_to_end<R: Reader>(reader: &R, max_bytes: usize): List<u8> ! IoError` | Reads at most `max_bytes` into an owned list. |
| `read_exact` | `fn read_exact<R: Reader>(reader: &R, dest: []u8): void ! IoError` | Fills `dest` or reports `unexpected_eof`. |
| `write_all` | `fn write_all<W: Writer>(writer: &W, data: []const u8): void ! IoError` | Repeats partial writes until every byte is written. |
| `buffered_reader` | `fn buffered_reader<R: Reader>(reader: R): BufferedReader<R>` | Creates a reader with the default 8192-byte buffer. |
| `buffered_reader_with_capacity` | `fn buffered_reader_with_capacity<R: Reader>(reader: R, capacity: usize): BufferedReader<R> ! IoError` | Creates a reader with a chosen buffer size and rejects zero capacity. |
| `buffered_writer` | `fn buffered_writer<W: Writer & Flushable>(writer: W): BufferedWriter<W>` | Creates a writer with the default 8192-byte buffer. |
| `buffered_writer_with_capacity` | `fn buffered_writer_with_capacity<W: Writer & Flushable>(writer: W, capacity: usize): BufferedWriter<W> ! IoError` | Creates a writer with a chosen buffer size and rejects zero capacity. |
| `write_string` | `fn write_string(value: string): void` | Writes a string through the builtin print path. |
| `write_line` | `fn write_line(value: string): void` | Writes a string and a newline through the builtin print path. |
| `stdin` / `stdout` / `stderr` | `fn stdin(): Stdin`, `fn stdout(): Stdout`, `fn stderr(): Stderr` | Returns process stream values. |
| `install_stdout_writer` / `clear_stdout_writer` | `fn install_stdout_writer(write_fn: WriterWriteFn, ctx: ?*c_void): void`, `fn clear_stdout_writer(): void` | Installs or clears the stdout callback used by `print` and `println`. |
| `install_stderr_writer` / `clear_stderr_writer` | Parallel signatures | Installs or clears the stderr callback used by `eprint` and `eprintln`. |
| `install_stdin_reader` / `clear_stdin_reader` | `fn install_stdin_reader(read_fn: ReaderReadFn, ctx: ?*c_void): void`, `fn clear_stdin_reader(): void` | Installs or clears the stdin callback. |

`read_to_end` reports `limit_exceeded` when more data exists after the limit
and `invalid_count` when a reader claims to have read more bytes than
requested. `write_all` reports `no_progress` when a writer accepts zero bytes
while input remains.

`read_exact` returns immediately for an empty destination. Otherwise it repeats
`read` until the destination is full. End of input first reports
`unexpected_eof`; bytes delivered before the failure remain in the destination.

These helpers preserve progress before reporting a later failure. `read_exact`
leaves the filled prefix in the destination. `write_all` may have delivered a
prefix before a write fails, and that prefix is not rolled back.
`read_to_end` reaches its limit by reading one extra byte; that probe byte is
consumed from the reader, and the started list is discarded when the call
fails. Retry from a caller-owned stream only when that partial progress is
acceptable.

The builtin `print`, `println`, `eprint`, `eprintln`, `write_string` and
`write_line` helpers are terminal on stream failure: a failed write, zero
progress, or failed flush triggers a language failure. Use a `Writer` or a
buffered writer when the caller must receive and handle delivery errors.

Both buffered constructors take ownership of the inner stream and the buffer.
Passing zero capacity reports `IoError.invalid_buffer_size`.

The stream values are available on hosted and freestanding targets. On
freestanding targets, an unconfigured channel returns `IoError.unavailable`.

## Instance methods

### `Reader`

| Method | Signature | Contract |
| --- | --- | --- |
| `read` | `fn read(self: &Self, dest: []u8): usize ! IoError` | Fills a caller-owned buffer and returns the byte count. With a nonempty destination, zero means end of input. |

### `Writer`

| Method | Signature | Contract |
| --- | --- | --- |
| `write` | `fn write(self: &Self, data: []const u8): usize ! IoError` | Writes some or all bytes and returns the accepted count. |

### `BufferedReader`

| Method | Signature | Contract |
| --- | --- | --- |
| `fill_buffer` | `fn fill_buffer(self: &Self): []const u8 ! IoError` | Returns available buffered bytes. If none are available, makes one inner read. |
| `discard` | `fn discard(self: &Self, count: usize): usize` | Consumes up to `count` buffered bytes and returns the number consumed. |
| `buffered` | `fn buffered(self: &const Self): usize` | Returns the number of bytes waiting in the buffer. |
| `capacity` | `fn capacity(self: &const Self): usize` | Returns the buffer capacity. |
| `into_inner` | `fn into_inner(self: Self): R ! IoError` | Returns the owned reader only when no bytes remain buffered. |

The view returned by `fill_buffer` becomes invalid after another buffer
operation. Once buffered bytes are available, `read` returns after copying
them and does not make another inner read in that call.

### `BufferedWriter`

| Method | Signature | Contract |
| --- | --- | --- |
| `flush` | `fn flush(self: &Self): void ! IoError` | Sends all pending bytes, then flushes the inner writer. Unconfirmed bytes remain retryable. |
| `close` | `fn close(self: Self): void ! IoError` | Drains pending bytes, flushes the inner writer, and consumes the wrapper. |
| `buffered` | `fn buffered(self: &const Self): usize` | Returns bytes accepted by the wrapper but not yet confirmed by the inner writer. |
| `capacity` | `fn capacity(self: &const Self): usize` | Returns the buffer capacity. |
| `into_inner` | `fn into_inner(self: Self): W ! IoError` | Drains pending bytes and returns the owned inner writer. |

The count from `BufferedWriter.write` means bytes accepted by the wrapper. It
does not guarantee delivery to the inner writer. Use `flush` or `close` when
that delivery must be checked.

`close` consumes the buffering wrapper after draining and flushing it.
`into_inner` hands the owned stream back after the wrapper's buffer is empty;
the caller then owns any later flush or close step for that stream. Returning a
`BufferedReader` fails with `buffered_data` if unread bytes remain. Returning a
`BufferedWriter` drains pending bytes but does not flush the inner writer.
The wrapper is consumed even when `into_inner` fails, so its buffer and owned
inner stream cannot be recovered for a retry.
Cyna has no user-defined hidden destructors, so dropping a wrapper releases
buffer memory without a final flush. Call `flush` before an early exit.

## Errors

| Error | Meaning |
| --- | --- |
| `IoError.read_failed` | A read operation failed. |
| `IoError.write_failed` | A write operation failed. |
| `IoError.limit_exceeded` | More input remains after `read_to_end` reached its limit. |
| `IoError.invalid_count` | A reader or writer reported an impossible byte count. |
| `IoError.no_progress` | A writer accepted no bytes while input remained. |
| `IoError.unavailable` | The channel has no host stream or installed callback. |
| `IoError.invalid_buffer_size` | A buffered reader or writer was created with zero capacity. |
| `IoError.unexpected_eof` | `read_exact` reached end of input before filling its destination. |
| `IoError.buffered_data` | `BufferedReader.into_inner` was asked to discard unread buffered bytes. |

## Examples

Write a string through a generic writer:

```cyna
import { IoError, Writer, write_all } from std.io;

fn save<W: Writer>(writer: &W, message: string): void ! IoError {
    write_all(writer, message.bytes())!;
    return;
}
```

Buffer several writes and report delivery when the section is complete:

```cyna
import std.io;
import { IoError } from std.io;

fn write_report(): void ! IoError {
    var writer = io.buffered_writer(io.stdout());
    io.write_all(&writer, "name: Cyna\n".bytes())!;
    io.write_all(&writer, "status: ready\n".bytes())!;
    writer.flush()!;
    return;
}
```

`print` and `stdout().write` use the same stdout channel. `eprint` and
`eprintln` use stderr. Stream writes can be short; use `write_all` when every
byte must be accepted. With an installed callback, `flush()` succeeds because
the callback has no separate buffer flush operation.

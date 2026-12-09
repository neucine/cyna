# Byte input and output

`std.io` defines `Reader` and `Writer` protocols for byte streams. A reader
fills a caller-owned `[]u8` and returns the count. Zero means end of input.
A writer accepts `[]const u8` and returns how many bytes it wrote. Both may
return `IoError`. These APIs are available on freestanding targets; a
`thumbv7em-none-eabi` project using `read_to_end` passes semantic checking.

`read_to_end(reader, max_bytes)` collects at most `max_bytes` bytes into an
owned `List<u8>`. It returns `IoError.limit_exceeded` if more data arrives.
At the limit it reads one extra byte to distinguish end of input from excess
data. It also rejects a reader that reports more bytes than requested.
The list grows through the active root allocator.

`write_all(writer, data)` keeps calling the writer until all bytes have been
reported written. It returns `IoError.no_progress` if the writer returns zero
while bytes remain, and `IoError.invalid_count` if the writer reports more
bytes than supplied. An empty input succeeds without calling the writer.

`read_exact(reader, dest)` keeps reading until `dest` is full. End of input
reports `IoError.unexpected_eof`; bytes delivered before that error remain in
the destination. An empty destination succeeds without calling the reader.

Implementations can map their own read or write failures to
`IoError.read_failed` and `IoError.write_failed`.

## Buffering

`buffered_reader(reader)` and `buffered_writer(writer)` take ownership of a
stream and create an 8192-byte buffer. These default constructors do not
return an error because the fixed size is always valid. The `_with_capacity`
constructors accept a different size; they report `IoError.invalid_buffer_size`
when asked for zero bytes.

`BufferedReader` serves buffered bytes first. When its buffer is empty and the
destination is at least as large as the buffer, it reads directly into the
destination. `fill_buffer()` asks the inner reader for at most one refill and
returns a borrowed view. A later buffer operation invalidates that view.
`discard(count)` consumes up to `count` buffered bytes.

`BufferedReader.into_inner()` recovers the owned reader only when no unread
bytes remain buffered; otherwise it reports `IoError.buffered_data`.

`BufferedWriter` combines small writes. A full buffer is written to the inner
writer without flushing it. `flush()` writes all pending bytes and then calls
the inner writer's `flush()`. `close()` performs the same delivery and
consumes the wrapper. A failed write keeps every unconfirmed byte available
for a retry.

`BufferedWriter.into_inner()` drains pending bytes and returns the owned inner
writer without calling that writer's `flush()`. The caller then owns any later
flush or close step for the inner stream.

The count returned by `BufferedWriter.write()` means bytes accepted by the
wrapper. It does not prove delivery to the inner writer. Cyna has no
user-defined hidden destructors, so dropping a buffered writer does not flush
it. Call `flush()` on every early exit and `close()` on the normal path.

## Files

On hosted targets, `std.fs.open(path, mode)` returns an owned `File`.
`open_read(path)` and `open_write(path)` are shorthands for common modes;
`open_write` creates or truncates the file. `File` implements both byte stream
protocols, so it works with `read_to_end` and `write_all`. Opened files must be
closed explicitly with `file.close()`; closing consumes the handle and reports
a final flush failure. A mutable binding is needed when borrowing the file for
a read or write.

```cyna
import std.fs;
import std.io;
import { FsError } from std.fs;

fn save(path: string, data: []const u8): void ! FsError {
    var file = fs.open_write(path)!;
    io.write_all(&file, data) catch (code) {
        file.close() catch (close_code) { throw FsError.io_error; };
        throw FsError.io_error;
    };
    file.close()!;
    return;
}
```

File reads return zero at end of input. A file opened for the wrong direction
reports an I/O error. `std.fs` still has its whole-file helpers for small files.

## Standard streams

`std.io` provides non-owning `stdin()`, `stdout()`, and `stderr()` values on
hosted and freestanding targets. On freestanding targets, install a reader or
writer callback before using a channel. Otherwise operations return
`IoError.unavailable`. On hosted targets the default channels use the process
streams. `print` and `stdout().write` use the same stdout channel; `eprint`
and `eprintln` use stderr. Install callbacks with
`install_stdout_writer`, `install_stderr_writer`, or `install_stdin_reader`.
Writer callbacks report accepted byte counts or failure. A callback has no
separate flush operation; `flush()` succeeds when one is installed.

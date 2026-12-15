//! Readers, writers, and process standard streams.

pub type WriterWriteFn = c fn (*c_char, c_llong, ?*c_void): c_llong;
pub type ReaderReadFn = c fn (*c_char, c_llong, ?*c_void): c_llong;

pub extern c fn install_stdout_writer(write_fn: WriterWriteFn, ctx: ?*c_void): void;
pub extern c fn clear_stdout_writer(): void;
pub extern c fn install_stderr_writer(write_fn: WriterWriteFn, ctx: ?*c_void): void;
pub extern c fn clear_stderr_writer(): void;
pub extern c fn install_stdin_reader(read_fn: ReaderReadFn, ctx: ?*c_void): void;
pub extern c fn clear_stdin_reader(): void;

pub fn write_string(value: string): void {
    print(value);
}

pub fn write_line(value: string): void {
    println(value);
}

pub enum IoError: i32 {
    read_failed = 0,
    write_failed,
    limit_exceeded,
    invalid_count,
    no_progress,
    unavailable,
    invalid_buffer_size,
    unexpected_eof,
    buffered_data,
}

// Empty input-buffer reads return zero. Otherwise zero means end of input.
// An error delivers zero bytes; partial progress returns before reporting it.
pub protocol Reader {
    fn read(self: &Self, dest: []u8): usize ! IoError;
}

// A writer may accept fewer bytes and must report the count. An error accepts
// zero bytes; partial progress returns before reporting the later failure.
pub protocol Writer {
    fn write(self: &Self, data: []const u8): usize ! IoError;
}

pub protocol Flushable {
    fn flush(self: &Self): void ! IoError;
}

pub struct Stdin {
    channel: u8;
}

pub struct Stdout {
    channel: u8;
}

pub struct Stderr {
    channel: u8;
}

pub fn stdin(): Stdin {
    return Stdin {
        channel: 0
    };
}
pub fn stdout(): Stdout {
    return Stdout {
        channel: 1
    };
}
pub fn stderr(): Stderr {
    return Stderr {
        channel: 2
    };
}

impl Stdin: Reader {
    fn read(self: &Stdin, dest: []u8): usize ! IoError {
        return read_channel_raw(self.channel, dest)!;
    }
}

impl Stdout: Writer {
    fn write(self: &Stdout, data: []const u8): usize ! IoError {
        return write_channel_raw(self.channel, data)!;
    }
}

impl Stderr: Writer {
    fn write(self: &Stderr, data: []const u8): usize ! IoError {
        return write_channel_raw(self.channel, data)!;
    }
}

impl Stdout: Flushable {
    fn flush(self: &Stdout): void ! IoError {
        flush_channel_raw(self.channel)!;
        return;
    }
}

impl Stderr: Flushable {
    fn flush(self: &Stderr): void ! IoError {
        flush_channel_raw(self.channel)!;
        return;
    }
}

extern {
    c fn read_channel_raw(channel: u8, dest: []u8): usize ! IoError;
    c fn write_channel_raw(channel: u8, data: []const u8): usize ! IoError;
    c fn flush_channel_raw(channel: u8): void ! IoError;
}

pub struct BufferedReader<R: Reader> {
    inner: R;
    storage: [:]u8;
    start: usize;
    end: usize;

    pub fn fill_buffer(self: &BufferedReader<R>): []const u8 ! IoError {
        if self.start < self.end {
            const available: []const u8 = self.storage[self.start..self.end];
            return available;
        }
        self.start = 0;
        self.end = 0;
        const count = self.inner.read(self.storage[..])!;
        if count > self.storage.len() {
            throw IoError.invalid_count;
        }
        self.end = count;
        const available: []const u8 = self.storage[0..count];
        return available;
    }

    pub fn discard(self: &BufferedReader<R>, count: usize): usize {
        const available = self.end - self.start;
        var consumed = count;
        if consumed > available {
            consumed = available;
        }
        self.start = self.start + consumed;
        if self.start == self.end {
            self.start = 0;
            self.end = 0;
        }
        return consumed;
    }

    pub fn buffered(self: &const BufferedReader<R>): usize {
        return self.end - self.start;
    }

    pub fn capacity(self: &const BufferedReader<R>): usize {
        return self.storage.len();
    }

    pub fn into_inner(self: BufferedReader<R>): R ! IoError {
        if self.buffered() != 0 {
            throw IoError.buffered_data;
        }
        return self.inner;
    }
}

impl<R: Reader> BufferedReader<R>: Reader {
    fn read(self: &BufferedReader<R>, dest: []u8): usize ! IoError {
        if dest.len() == 0 {
            return 0;
        }
        if self.start < self.end {
            const available = self.end - self.start;
            var count = dest.len();
            if count > available {
                count = available;
            }
            var index: usize = 0;
            while index < count {
                dest[index] = self.storage[self.start + index];
                index = index + 1;
            }
            self.start = self.start + count;
            if self.start == self.end {
                self.start = 0;
                self.end = 0;
            }
            return count;
        }
        if dest.len() >= self.storage.len() {
            return self.inner.read(dest)!;
        }
        const available = self.fill_buffer()!;
        var count = dest.len();
        if count > available.len() {
            count = available.len();
        }
        var index: usize = 0;
        while index < count {
            dest[index] = available[index];
            index = index + 1;
        }
        self.start = count;
        if self.start == self.end {
            self.start = 0;
            self.end = 0;
        }
        return count;
    }
}

pub struct BufferedWriter<W: Writer & Flushable> {
    inner: W;
    storage: [:]u8;
    start: usize;
    end: usize;

    fn pending(self: &const BufferedWriter<W>): usize {
        return self.end - self.start;
    }

    fn compact(self: &BufferedWriter<W>): void {
        if self.start == 0 {
            return;
        }
        const count = self.end - self.start;
        var index: usize = 0;
        while index < count {
            self.storage[index] = self.storage[self.start + index];
            index = index + 1;
        }
        self.start = 0;
        self.end = count;
    }

    fn drain_pending(self: &BufferedWriter<W>): void ! IoError {
        while self.start < self.end {
            const remaining = self.end - self.start;
            const count = self.inner.write(self.storage[self.start..self.end])!;
            if count > remaining {
                throw IoError.invalid_count;
            }
            if count == 0 {
                throw IoError.no_progress;
            }
            self.start = self.start + count;
            if self.start == self.end {
                self.start = 0;
                self.end = 0;
            }
        }
        self.compact();
        return;
    }

    pub fn close(self: BufferedWriter<W>): void ! IoError {
        self.drain_pending()!;
        self.inner.flush()!;
        return;
    }

    pub fn buffered(self: &const BufferedWriter<W>): usize {
        return self.pending();
    }

    pub fn capacity(self: &const BufferedWriter<W>): usize {
        return self.storage.len();
    }

    pub fn into_inner(self: BufferedWriter<W>): W ! IoError {
        self.drain_pending()!;
        return self.inner;
    }
}

impl<W: Writer & Flushable> BufferedWriter<W>: Writer {
    fn write(self: &BufferedWriter<W>, data: []const u8): usize ! IoError {
        if data.len() == 0 {
            return 0;
        }
        if data.len() >= self.storage.len() {
            if self.pending() != 0 {
                self.drain_pending()!;
            }
            return self.inner.write(data)!;
        }

        self.compact();
        const pending = self.pending();
        if data.len() > self.storage.len() - pending {
            self.drain_pending()!;
            self.compact();
        }
        var index: usize = 0;
        while index < data.len() {
            self.storage[self.end + index] = data[index];
            index = index + 1;
        }
        self.end = self.end + data.len();
        const accepted = data.len();
        if self.end == self.storage.len() {
            self.drain_pending() catch (problem) {
                const ignored = problem;
            };
        }
        return accepted;
    }
}

impl<W: Writer & Flushable> BufferedWriter<W>: Flushable {
    fn flush(self: &BufferedWriter<W>): void ! IoError {
        self.drain_pending()!;
        self.inner.flush()!;
        return;
    }
}

fn allocate_buffer(capacity: usize): [:]u8 {
    var storage: [:]u8 = [];
    storage.reserve(capacity);
    while storage.len() < capacity {
        storage.push(0);
    }
    return storage;
}

fn allocate_buffer_checked(capacity: usize): [:]u8 ! IoError {
    if capacity == 0 {
        throw IoError.invalid_buffer_size;
    }
    return allocate_buffer(capacity);
}

pub fn buffered_reader<R: Reader>(reader: R): BufferedReader<R> {
    return BufferedReader<R> {
        inner: reader,
        storage: allocate_buffer(8192),
        start: 0,
        end: 0,
    };
}

pub fn buffered_reader_with_capacity<R: Reader>(
    reader: R,
    capacity: usize
): BufferedReader<R> !IoError {
    return BufferedReader<R> {
        inner: reader,
        storage: allocate_buffer_checked(capacity)!,
        start: 0,
        end: 0,
    };
}

pub fn buffered_writer<W: Writer & Flushable>(writer: W): BufferedWriter<W> {
    return BufferedWriter<W> {
        inner: writer,
        storage: allocate_buffer(8192),
        start: 0,
        end: 0,
    };
}

pub fn buffered_writer_with_capacity<W: Writer & Flushable>(
    writer: W,
    capacity: usize
): BufferedWriter<W> !IoError {
    return BufferedWriter<W> {
        inner: writer,
        storage: allocate_buffer_checked(capacity)!,
        start: 0,
        end: 0,
    };
}

pub fn read_to_end<R: Reader>(reader: &R, max_bytes: usize): List<u8> !IoError {
    var output: List<u8> = list<u8>();
    var initial_capacity: usize = max_bytes;
    if initial_capacity > 4096 {
        initial_capacity = 4096;
    }
    output.reserve(initial_capacity);
    var scratch: [4096]u8 = [];
    while true {
        const remaining = max_bytes - output.len();
        var requested: usize = 4096;
        if remaining == 0 {
            requested = 1;
        } else if remaining < 4096 {
            requested = remaining;
        }
        const count = reader.read(scratch[..requested])!;
        if count > requested {
            throw IoError.invalid_count;
        }
        if count == 0 {
            return output;
        }
        if remaining == 0 {
            throw IoError.limit_exceeded;
        }
        if output.len() + count > output.capacity {
            output.reserve(output.len() + count);
        }
        var index: usize = 0;
        while index < count {
            output.push(scratch[index]);
            index = index + 1;
        }
    }
}

pub fn read_exact<R: Reader>(reader: &R, dest: []u8): void ! IoError {
    var offset: usize = 0;
    while offset < dest.len() {
        const count = reader.read(dest[offset..])!;
        const remaining = dest.len() - offset;
        if count > remaining {
            throw IoError.invalid_count;
        }
        if count == 0 {
            throw IoError.unexpected_eof;
        }
        offset = offset + count;
    }
    return;
}

pub fn write_all<W: Writer>(writer: &W, data: []const u8): void ! IoError {
    var offset: usize = 0;
    while offset < data.len() {
        const count = writer.write(data[offset..])!;
        if count > data.len() - offset {
            throw IoError.invalid_count;
        }
        if count == 0 {
            throw IoError.no_progress;
        }
        offset = offset + count;
    }
    return;
}

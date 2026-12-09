const std = @import("std");
const helpers = @import("../helpers.zig");

test "std.io buffered reader refills and reads directly" {
    const source =
        \\import std.io;
        \\import { BufferedReader, IoError } from std.io;
        \\
        \\var source_data: [6]u8 = [105, 106, 107, 108, 109, 0];
        \\var source_length: usize = 5;
        \\var source_cursor: usize = 0;
        \\var source_reads: usize = 0;
        \\var source_invalid: bool = false;
        \\
        \\struct TestReader {}
        \\
        \\impl TestReader: io.Reader {
        \\    fn read(self: &TestReader, dest: []u8): usize ! io.IoError {
        \\        const ignored = self;
        \\        source_reads = source_reads + 1;
        \\        if source_invalid {
        \\            return dest.len() + 1;
        \\        }
        \\        const remaining = source_length - source_cursor;
        \\        var count: usize = dest.len();
        \\        if count > remaining {
        \\            count = remaining;
        \\        }
        \\        var index: usize = 0;
        \\        while index < count {
        \\            dest[index] = source_data[source_cursor + index];
        \\            index = index + 1;
        \\        }
        \\        source_cursor = source_cursor + count;
        \\        return count;
        \\    }
        \\}
        \\
        \\fn reset(length: usize): void {
        \\    source_data[0] = 105;
        \\    source_data[1] = 106;
        \\    source_data[2] = 107;
        \\    source_data[3] = 108;
        \\    source_data[4] = 109;
        \\    source_length = length;
        \\    source_cursor = 0;
        \\    source_reads = 0;
        \\    source_invalid = false;
        \\}
        \\
        \\fn first_refill_matches(reader: &BufferedReader<TestReader>): bool ! IoError {
        \\    const first = reader.fill_buffer()!;
        \\    return first.len() == 2 and first[0] == 105 and first[1] == 106;
        \\}
        \\
        \\fn capacity_check(): i32 {
        \\    const invalid = io.buffered_reader_with_capacity(TestReader {}, 0) catch (problem) {
        \\        if problem != IoError.invalid_buffer_size {
        \\            return 1;
        \\        }
        \\        return 0;
        \\    };
        \\    if invalid.capacity() != 0 {
        \\        return 2;
        \\    }
        \\    return 3;
        \\}
        \\
        \\fn default_capacity_check(): i32 {
        \\    var reader = io.buffered_reader(TestReader {});
        \\    if reader.capacity() != 8192 {
        \\        return 50;
        \\    }
        \\    return 0;
        \\}
        \\
        \\fn buffered_checks(): i32 {
        \\    reset(5);
        \\    var reader = io.buffered_reader_with_capacity(TestReader {}, 2) catch (problem) {
        \\        return 10;
        \\    };
        \\    if reader.capacity() != 2 or reader.buffered() != 0 {
        \\        return 11;
        \\    }
        \\    const first_ok = first_refill_matches(&reader) catch (problem) {
        \\        return 12;
        \\    };
        \\    if not first_ok or source_reads != 1 or reader.buffered() != 2 {
        \\        return 13;
        \\    }
        \\    if reader.discard(1) != 1 or reader.buffered() != 1 {
        \\        return 14;
        \\    }
        \\    var byte: [1]u8 = [0];
        \\    if (reader.read(byte[..]) catch (problem) { return 15; }) != 1 or
        \\        byte[0] != 106 or source_reads != 1 {
        \\        return 16;
        \\    }
        \\    if (reader.read(byte[..]) catch (problem) { return 17; }) != 1 or
        \\        byte[0] != 107 or source_reads != 2 {
        \\        return 18;
        \\    }
        \\    if (reader.read(byte[..]) catch (problem) { return 19; }) != 1 or
        \\        byte[0] != 108 or source_reads != 2 {
        \\        return 20;
        \\    }
        \\    if (reader.read(byte[..]) catch (problem) { return 21; }) != 1 or
        \\        byte[0] != 109 or source_reads != 3 {
        \\        return 22;
        \\    }
        \\    if (reader.read(byte[..]) catch (problem) { return 23; }) != 0 or
        \\        source_reads != 4 {
        \\        return 24;
        \\    }
        \\    var empty: [0]u8 = [];
        \\    if (reader.read(empty[..]) catch (problem) { return 25; }) != 0 or
        \\        source_reads != 4 {
        \\        return 26;
        \\    }
        \\    return 0;
        \\}
        \\
        \\fn direct_check(): i32 {
        \\    reset(4);
        \\    var reader = io.buffered_reader_with_capacity(TestReader {}, 2) catch (problem) {
        \\        return 30;
        \\    };
        \\    var dest: [4]u8 = [0, 0, 0, 0];
        \\    const count = reader.read(dest[..]) catch (problem) {
        \\        return 31;
        \\    };
        \\    if count != 4 or source_reads != 1 or
        \\        dest[0] != 105 or dest[3] != 108 or reader.buffered() != 0 {
        \\        return 32;
        \\    }
        \\    return 0;
        \\}
        \\
        \\fn invalid_check(): i32 {
        \\    reset(1);
        \\    source_invalid = true;
        \\    var reader = io.buffered_reader_with_capacity(TestReader {}, 2) catch (problem) {
        \\        return 40;
        \\    };
        \\    const view = reader.fill_buffer() catch (problem) {
        \\        if problem != IoError.invalid_count {
        \\            return 41;
        \\        }
        \\        return 0;
        \\    };
        \\    if view.len() != 0 {
        \\        return 42;
        \\    }
        \\    return 43;
        \\}
        \\
        \\fn main(): i32 {
        \\    const capacity = capacity_check();
        \\    if capacity != 0 {
        \\        return capacity;
        \\    }
        \\    const default_capacity = default_capacity_check();
        \\    if default_capacity != 0 {
        \\        return default_capacity;
        \\    }
        \\    const buffered = buffered_checks();
        \\    if buffered != 0 {
        \\        return buffered;
        \\    }
        \\    const direct = direct_check();
        \\    if direct != 0 {
        \\        return direct;
        \\    }
        \\    return invalid_check();
        \\}
    ;

    try helpers.expectNativeSourceExitCode(
        std.testing.allocator,
        "std_io_buffered_reader.cy",
        source,
        0,
    );
}

test "std.io buffered writer tracks pending bytes and partial writes" {
    const source =
        \\import std.io;
        \\import { IoError } from std.io;
        \\
        \\var output_data: [32]u8 = [
        \\    0, 0, 0, 0, 0, 0, 0, 0,
        \\    0, 0, 0, 0, 0, 0, 0, 0,
        \\    0, 0, 0, 0, 0, 0, 0, 0,
        \\    0, 0, 0, 0, 0, 0, 0, 0,
        \\];
        \\var output_length: usize = 0;
        \\var output_writes: usize = 0;
        \\var output_flushes: usize = 0;
        \\var output_limit: usize = 0;
        \\var output_fail: bool = false;
        \\
        \\struct TestWriter {}
        \\
        \\impl TestWriter: io.Writer {
        \\    fn write(self: &TestWriter, data: []const u8): usize ! io.IoError {
        \\        const ignored = self;
        \\        output_writes = output_writes + 1;
        \\        if output_fail {
        \\            throw IoError.write_failed;
        \\        }
        \\        var count: usize = data.len();
        \\        if output_limit != 0 and count > output_limit {
        \\            count = output_limit;
        \\        }
        \\        var index: usize = 0;
        \\        while index < count {
        \\            output_data[output_length + index] = data[index];
        \\            index = index + 1;
        \\        }
        \\        output_length = output_length + count;
        \\        return count;
        \\    }
        \\}
        \\
        \\impl TestWriter: io.Flushable {
        \\    fn flush(self: &TestWriter): void ! io.IoError {
        \\        const ignored = self;
        \\        output_flushes = output_flushes + 1;
        \\        return;
        \\    }
        \\}
        \\
        \\fn reset(limit: usize, fail: bool): void {
        \\    output_length = 0;
        \\    output_writes = 0;
        \\    output_flushes = 0;
        \\    output_limit = limit;
        \\    output_fail = fail;
        \\}
        \\
        \\fn wrote(text: string): bool {
        \\    if output_length != text.len() {
        \\        return false;
        \\    }
        \\    return output_data[0..output_length] == text.bytes();
        \\}
        \\
        \\fn capacity_check(): i32 {
        \\    const invalid = io.buffered_writer_with_capacity(TestWriter {}, 0) catch (problem) {
        \\        if problem != IoError.invalid_buffer_size {
        \\            return 1;
        \\        }
        \\        return 0;
        \\    };
        \\    if invalid.capacity() != 0 {
        \\        return 2;
        \\    }
        \\    return 3;
        \\}
        \\
        \\fn default_capacity_check(): i32 {
        \\    var writer = io.buffered_writer(TestWriter {});
        \\    if writer.capacity() != 8192 {
        \\        return 50;
        \\    }
        \\    return 0;
        \\}
        \\
        \\fn buffered_checks(): i32 {
        \\    reset(0, false);
        \\    var writer = io.buffered_writer_with_capacity(TestWriter {}, 4) catch (problem) {
        \\        return 10;
        \\    };
        \\    io.write_all(&writer, "abc".bytes()) catch (problem) {
        \\        return 11;
        \\    };
        \\    if writer.buffered() != 3 or output_writes != 0 {
        \\        return 12;
        \\    }
        \\    writer.flush() catch (problem) {
        \\        return 13;
        \\    };
        \\    if not wrote("abc") or output_writes != 1 or output_flushes != 1 {
        \\        return 14;
        \\    }
        \\    io.write_all(&writer, "de".bytes()) catch (problem) {
        \\        return 15;
        \\    };
        \\    if writer.buffered() != 2 {
        \\        return 16;
        \\    }
        \\    io.write_all(&writer, "fg".bytes()) catch (problem) {
        \\        return 17;
        \\    };
        \\    if writer.buffered() != 0 {
        \\        return 18;
        \\    }
        \\    if output_writes != 2 {
        \\        return 19;
        \\    }
        \\    if not wrote("abcdefg") {
        \\        return 20;
        \\    }
        \\    if output_flushes != 1 {
        \\        return 21;
        \\    }
        \\    return 0;
        \\}
        \\
        \\fn partial_checks(): i32 {
        \\    reset(2, false);
        \\    var writer = io.buffered_writer_with_capacity(TestWriter {}, 4) catch (problem) {
        \\        return 20;
        \\    };
        \\    io.write_all(&writer, "abcd".bytes()) catch (problem) {
        \\        return 21;
        \\    };
        \\    if writer.buffered() != 2 {
        \\        return 22;
        \\    }
        \\    if output_writes != 1 {
        \\        return 23;
        \\    }
        \\    if not wrote("ab") {
        \\        return 24;
        \\    }
        \\    if output_flushes != 0 {
        \\        return 25;
        \\    }
        \\    io.write_all(&writer, "ef".bytes()) catch (problem) {
        \\        return 26;
        \\    };
        \\    writer.flush() catch (problem) {
        \\        return 27;
        \\    };
        \\    if output_writes != 3 or output_flushes != 1 or not wrote("abcdef") {
        \\        return 28;
        \\    }
        \\    return 0;
        \\}
        \\
        \\fn failure_checks(): i32 {
        \\    reset(0, true);
        \\    var writer = io.buffered_writer_with_capacity(TestWriter {}, 4) catch (problem) {
        \\        return 30;
        \\    };
        \\    io.write_all(&writer, "no".bytes()) catch (problem) {
        \\        return 31;
        \\    };
        \\    writer.flush() catch (problem) {
        \\        if problem != IoError.write_failed {
        \\            return 32;
        \\        }
        \\        if writer.buffered() != 2 or output_length != 0 {
        \\            return 33;
        \\        }
        \\        return 0;
        \\    };
        \\    return 34;
        \\}
        \\
        \\fn deferred_failure_checks(): i32 {
        \\    reset(0, false);
        \\    var writer = io.buffered_writer_with_capacity(TestWriter {}, 4) catch (problem) {
        \\        return 35;
        \\    };
        \\    io.write_all(&writer, "ab".bytes()) catch (problem) {
        \\        return 36;
        \\    };
        \\    output_fail = true;
        \\    io.write_all(&writer, "cd".bytes()) catch (problem) {
        \\        return 37;
        \\    };
        \\    if writer.buffered() != 4 or output_length != 0 {
        \\        return 38;
        \\    }
        \\    output_fail = false;
        \\    writer.flush() catch (problem) {
        \\        return 39;
        \\    };
        \\    if not wrote("abcd") or writer.buffered() != 0 {
        \\        return 40;
        \\    }
        \\    return 0;
        \\}
        \\
        \\fn main(): i32 {
        \\    const capacity = capacity_check();
        \\    if capacity != 0 {
        \\        return capacity;
        \\    }
        \\    const default_capacity = default_capacity_check();
        \\    if default_capacity != 0 {
        \\        return default_capacity;
        \\    }
        \\    const buffered = buffered_checks();
        \\    if buffered != 0 {
        \\        return buffered;
        \\    }
        \\    const partial = partial_checks();
        \\    if partial != 0 {
        \\        return partial;
        \\    }
        \\    const failure = failure_checks();
        \\    if failure != 0 {
        \\        return failure;
        \\    }
        \\    return deferred_failure_checks();
        \\}
    ;

    try helpers.expectNativeSourceExitCode(
        std.testing.allocator,
        "std_io_buffered_writer.cy",
        source,
        0,
    );
}

test "std.io read_exact fills the destination and reports short input" {
    const source =
        \\import std.io;
        \\import { IoError } from std.io;
        \\
        \\var data: [4]u8 = [97, 98, 99, 100];
        \\var available: usize = 2;
        \\var reads: usize = 0;
        \\var invalid: bool = false;
        \\
        \\struct OneByteReader {}
        \\
        \\impl OneByteReader: io.Reader {
        \\    fn read(self: &OneByteReader, dest: []u8): usize ! io.IoError {
        \\        const ignored = self;
        \\        reads = reads + 1;
        \\        if invalid {
        \\            return dest.len() + 1;
        \\        }
        \\        if dest.len() == 0 or available == 0 {
        \\            return 0;
        \\        }
        \\        dest[0] = data[4 - available];
        \\        available = available - 1;
        \\        return 1;
        \\    }
        \\}
        \\
        \\fn short_input_check(): i32 {
        \\    available = 2;
        \\    reads = 0;
        \\    invalid = false;
        \\    var reader = OneByteReader {};
        \\    var dest: [4]u8 = [0, 0, 0, 0];
        \\    io.read_exact(&reader, dest[..]) catch (problem) {
        \\        if problem != IoError.unexpected_eof { return 1; }
        \\        if dest[0] != 99 or dest[1] != 100 or dest[2] != 0 or dest[3] != 0 { return 2; }
        \\        if reads != 3 { return 3; }
        \\        return 0;
        \\    };
        \\    return 4;
        \\}
        \\
        \\fn exact_check(): i32 {
        \\    available = 4;
        \\    reads = 0;
        \\    var reader = OneByteReader {};
        \\    var dest: [4]u8 = [0, 0, 0, 0];
        \\    io.read_exact(&reader, dest[..]) catch (problem) {
        \\        return 10;
        \\    };
        \\    if dest[0] != 97 or dest[1] != 98 or dest[2] != 99 or dest[3] != 100 { return 11; }
        \\    if reads != 4 { return 12; }
        \\    var empty: [0]u8 = [];
        \\    io.read_exact(&reader, empty[..]) catch (problem) {
        \\        return 13;
        \\    };
        \\    if reads != 4 { return 14; }
        \\    return 0;
        \\}
        \\
        \\fn invalid_check(): i32 {
        \\    available = 1;
        \\    reads = 0;
        \\    invalid = true;
        \\    var reader = OneByteReader {};
        \\    var dest: [1]u8 = [0];
        \\    io.read_exact(&reader, dest[..]) catch (problem) {
        \\        if problem == IoError.invalid_count { return 0; }
        \\        return 20;
        \\    };
        \\    return 21;
        \\}
        \\
        \\fn main(): i32 {
        \\    const short = short_input_check();
        \\    if short != 0 { return short; }
        \\    const exact = exact_check();
        \\    if exact != 0 { return exact; }
        \\    return invalid_check();
        \\}
    ;

    try helpers.expectNativeSourceExitCode(
        std.testing.allocator,
        "std_io_read_exact.cy",
        source,
        0,
    );
}

test "std.io buffered wrappers return their owned inner streams" {
    const source =
        \\import std.io;
        \\import { IoError } from std.io;
        \\
        \\var output: [8]u8 = [0, 0, 0, 0, 0, 0, 0, 0];
        \\var output_length: usize = 0;
        \\var flushes: usize = 0;
        \\
        \\struct TestReader {}
        \\
        \\impl TestReader: io.Reader {
        \\    fn read(self: &TestReader, dest: []u8): usize ! io.IoError {
        \\        const ignored = self;
        \\        if dest.len() == 0 { return 0; }
        \\        dest[0] = 97;
        \\        return 1;
        \\    }
        \\}
        \\
        \\struct TestWriter {}
        \\
        \\impl TestWriter: io.Writer {
        \\    fn write(self: &TestWriter, data: []const u8): usize ! io.IoError {
        \\        const ignored = self;
        \\        var index: usize = 0;
        \\        while index < data.len() {
        \\            output[output_length + index] = data[index];
        \\            index = index + 1;
        \\        }
        \\        output_length = output_length + data.len();
        \\        return data.len();
        \\    }
        \\}
        \\
        \\impl TestWriter: io.Flushable {
        \\    fn flush(self: &TestWriter): void ! io.IoError {
        \\        const ignored = self;
        \\        flushes = flushes + 1;
        \\        return;
        \\    }
        \\}
        \\
        \\fn reader_check(): i32 {
        \\    var buffered = io.buffered_reader_with_capacity(TestReader {}, 2) catch (problem) {
        \\        return 1;
        \\    };
        \\    var reader = buffered.into_inner() catch (problem) {
        \\        return 2;
        \\    };
        \\    var byte: [1]u8 = [0];
        \\    if (reader.read(byte[..]) catch (problem) { return 3; }) != 1 or byte[0] != 97 {
        \\        return 4;
        \\    }
        \\    return 0;
        \\}
        \\
        \\fn buffered_reader_check(): i32 {
        \\    var buffered = io.buffered_reader_with_capacity(TestReader {}, 2) catch (problem) {
        \\        return 10;
        \\    };
        \\    const view = buffered.fill_buffer() catch (problem) {
        \\        return 11;
        \\    };
        \\    if view.len() != 1 { return 12; }
        \\    const reader = buffered.into_inner() catch (problem) {
        \\        if problem == IoError.buffered_data { return 0; }
        \\        return 13;
        \\    };
        \\    const unexpected = reader;
        \\    return 14;
        \\}
        \\
        \\fn writer_check(): i32 {
        \\    var buffered = io.buffered_writer_with_capacity(TestWriter {}, 4) catch (problem) {
        \\        return 20;
        \\    };
        \\    io.write_all(&buffered, "ab".bytes()) catch (problem) {
        \\        return 21;
        \\    };
        \\    var writer = buffered.into_inner() catch (problem) {
        \\        return 22;
        \\    };
        \\    if output_length != 2 or output[0] != 97 or output[1] != 98 { return 23; }
        \\    if flushes != 0 { return 24; }
        \\    writer.flush() catch (problem) {
        \\        return 25;
        \\    };
        \\    if flushes != 1 { return 26; }
        \\    return 0;
        \\}
        \\
        \\fn main(): i32 {
        \\    const reader = reader_check();
        \\    if reader != 0 { return reader; }
        \\    const buffered_reader = buffered_reader_check();
        \\    if buffered_reader != 0 { return buffered_reader; }
        \\    return writer_check();
        \\}
    ;

    try helpers.expectNativeSourceExitCode(
        std.testing.allocator,
        "std_io_into_inner.cy",
        source,
        0,
    );
}

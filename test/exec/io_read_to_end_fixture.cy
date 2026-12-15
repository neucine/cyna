import std.io;
import { IoError, Reader } from std.io;

extern c("cyna_rt_begin_alloc_counting") fn begin_alloc_counting(): void;
extern c("cyna_rt_total_allocation_count") fn total_allocation_count(): c_llong;

struct PatternReader {
    length: usize;
    position: usize;
    chunk: usize;
    invalid: bool;
}

impl PatternReader: Reader {
    fn read(self: &PatternReader, dest: []u8): usize ! IoError {
        if self.invalid {
            return dest.len() + 1;
        }
        var count = dest.len();
        if self.chunk != 0 and count > self.chunk {
            count = self.chunk;
        }
        const remaining = self.length - self.position;
        if count > remaining {
            count = remaining;
        }
        var index: usize = 0;
        while index < count {
            dest[index] = (65 + ((self.position + index) % 26)) as u8;
            index = index + 1;
        }
        self.position = self.position + count;
        return count;
    }
}

fn matches_pattern(data: &const List<u8>): bool {
    var index: usize = 0;
    while index < data.len() {
        const expected = (65 + (index % 26)) as u8;
        if data[index] != expected {
            return false;
        }
        index = index + 1;
    }
    return true;
}

fn empty_input(): bool {
    var reader = PatternReader {
        length: 0,
        position: 0,
        chunk: 4096,
        invalid: false,
    };
    const before = total_allocation_count();
    const data = io.read_to_end(&reader, 0) catch (problem) {
        return false;
    };
    if data.len() != 0 or reader.position != 0 {
        return false;
    }
    return total_allocation_count() == before;
}

fn small_short_reads(): bool {
    var reader = PatternReader {
        length: 5,
        position: 0,
        chunk: 2,
        invalid: false,
    };
    const before = total_allocation_count();
    const data = io.read_to_end(&reader, 5) catch (problem) {
        return false;
    };
    if data.len() != 5 or reader.position != 5 or not matches_pattern(&data) {
        return false;
    }
    return total_allocation_count() - before == 1;
}

fn exact_and_over_limit(): bool {
    var exact = PatternReader {
        length: 5,
        position: 0,
        chunk: 2,
        invalid: false,
    };
    const data = io.read_to_end(&exact, 5) catch (problem) {
        return false;
    };
    if data.len() != 5 or not matches_pattern(&data) {
        return false;
    }

    var over = PatternReader {
        length: 6,
        position: 0,
        chunk: 2,
        invalid: false,
    };
    const rejected = io.read_to_end(&over, 5) catch (problem) {
        return problem == IoError.limit_exceeded;
    };
    const ignored = rejected;
    return false;
}

fn invalid_reader(): bool {
    var reader = PatternReader {
        length: 5,
        position: 0,
        chunk: 2,
        invalid: true,
    };
    const rejected = io.read_to_end(&reader, 5) catch (problem) {
        return problem == IoError.invalid_count;
    };
    const ignored = rejected;
    return false;
}

fn large_short_reads(): bool {
    var reader = PatternReader {
        length: 10000,
        position: 0,
        chunk: 700,
        invalid: false,
    };
    const before = total_allocation_count();
    const data = io.read_to_end(&reader, 10000) catch (problem) {
        return false;
    };
    const allocations = total_allocation_count() - before;
    if data.len() != 10000 or reader.position != 10000 or not matches_pattern(&data) {
        return false;
    }
    return allocations <= 4;
}

fn main(): i32 {
    begin_alloc_counting();
    if not empty_input() {
        return 1;
    }
    if not small_short_reads() {
        return 2;
    }
    if not exact_and_over_limit() {
        return 3;
    }
    if not invalid_reader() {
        return 4;
    }
    if not large_short_reads() {
        return 5;
    }
    return 42;
}

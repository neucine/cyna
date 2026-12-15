//! Autoloaded language prelude, protocols, strings, and collections.

pub extern c fn print_string(value: string): void;
pub extern c fn print_int(value: i64, signed: bool): void;
pub extern c fn print_bool(value: bool): void;
pub extern c fn print_newline(): void;
pub extern c fn eprint_string(value: string): void;
pub extern c fn eprint_int(value: i64, signed: bool): void;
pub extern c fn eprint_bool(value: bool): void;
pub extern c fn eprint_newline(): void;
pub extern c fn int_to_string(value: i64, signed: bool): string;
pub extern c fn bool_to_string(value: bool): string;
extern c fn char_to_string(value: char): string;
extern c fn hash_char(value: char): u64;
extern c fn parse_f64(text: []const u8, out: *c_double): c_int;
extern c fn parse_f32(text: []const u8, out: *c_float): c_int;
@concurrency.trusted_extern
pub extern c fn panic(message: string): void;

pub enum Utf8Error: i32 {
    invalid_leading_byte = 0,
    invalid_continuation_byte,
    truncated_sequence,
    overlong_encoding,
    surrogate_code_point,
    code_point_out_of_range,
}

pub struct Utf8Issue {
    pub offset: usize;
    pub reason: Utf8Error;
}

pub enum SliceError: i32 {
    invalid_boundary = 0,
}

pub protocol Equal {
    fn equal(self: &const Self, other: &const Self): bool;
}

pub enum Ordering {
    less;
    equal;
    greater;
}

pub protocol Order {
    fn compare(self: &const Self, other: &const Self): Ordering;
}

pub protocol Hash {
    fn hash(self: &const Self): u64;
}

pub protocol Clone {
    fn clone(self: &const Self): Self;
}

pub protocol SharedHandle {
    type Handle;
    fn retain(handle: Self.Handle): Self.Handle;
    fn release(handle: Self.Handle): void;
}

pub protocol ToString {
    fn to_string(self: &const Self): string;
}

pub enum ParseError: i32 {
    invalid = 0,
    overflow,
}

pub protocol FromString {
    type Error;
    fn from_string(text: string): Self ! Self.Error;
}

pub protocol Default {
    fn default(): Self;
}

impl string: Clone {
    fn clone(self: &const string): string {
        return self.clone();
    }
}

impl string: ToString {
    fn to_string(self: &const string): string {
        return self.clone();
    }
}

impl char: ToString {
    fn to_string(self: &const char): string {
        return char_to_string(self);
    }
}

pub struct Chars {
    text: string;

    @syntax.iter
    pub fn iter(self: &const Chars): CharsIter {
        return CharsIter {
            index: 0
        };
    }

    @syntax.iter_has_next
    pub fn iter_has_next(self: &const Chars, state: &const CharsIter): bool {
        return state.index < self.text.len();
    }

    @syntax.iter_next
    pub fn iter_next(self: &const Chars, state: &CharsIter): usize {
        const cursor = state.index;
        const decoded = decode_char_at(self.text, cursor);
        state.index = state.index + decoded.width;
        return cursor;
    }

    @syntax.iter_item
    pub fn iter_item(self: &const Chars, cursor: usize): char {
        return decode_char_at(self.text, cursor).value;
    }
}

pub struct CharsIter {
    index: usize;
}

struct DecodedChar {
    value: char;
    width: usize;
}

fn continuation_byte(value: u8): bool {
    return (value & 0xc0) == 0x80;
}

fn decode_char_at(text: string, index: usize): DecodedChar {
    const bytes = text.bytes();
    const first = bytes[index];
    if first < 0x80 {
        return {
            value: (first as u32) as char,
            width: 1
        };
    }

    var width: usize = 0;
    var scalar: u32 = 0;
    if first >= 0xc2 and first <= 0xdf {
        width = 2;
        scalar = (first & 0x1f) as u32;
    } else if first >= 0xe0 and first <= 0xef {
        width = 3;
        scalar = (first & 0x0f) as u32;
    } else if first >= 0xf0 and first <= 0xf4 {
        width = 4;
        scalar = (first & 0x07) as u32;
    } else {
        panic("string contains an invalid UTF-8 leading byte");
    }

    if index + width > bytes.len() {
        panic("string ends inside a UTF-8 sequence");
    }
    var offset: usize = 1;
    while offset < width {
        const next = bytes[index + offset];
        if not continuation_byte(next) {
            panic("string contains an invalid UTF-8 continuation byte");
        }
        scalar = (scalar << 6) | ((next & 0x3f) as u32);
        offset = offset + 1;
    }

    if (width == 2 and scalar < 0x80) or
    (width == 3 and scalar < 0x800) or
    (width == 4 and scalar < 0x10000) {
        panic("string contains an overlong UTF-8 sequence");
    }
    return {
        value: scalar as char,
        width: width
    };
}

protocol CharSequence {
    fn chars(self: Self): Chars;
}

impl string: CharSequence {
    fn chars(self: string): Chars {
        return Chars {
            text: self
        };
    }
}

impl i8: Clone {
    fn clone(self: &const i8): i8 {
        return self;
    }
}
impl i16: Clone {
    fn clone(self: &const i16): i16 {
        return self;
    }
}
impl i32: Clone {
    fn clone(self: &const i32): i32 {
        return self;
    }
}
impl i64: Clone {
    fn clone(self: &const i64): i64 {
        return self;
    }
}
impl u8: Clone {
    fn clone(self: &const u8): u8 {
        return self;
    }
}
impl u16: Clone {
    fn clone(self: &const u16): u16 {
        return self;
    }
}
impl u32: Clone {
    fn clone(self: &const u32): u32 {
        return self;
    }
}
impl u64: Clone {
    fn clone(self: &const u64): u64 {
        return self;
    }
}
impl isize: Clone {
    fn clone(self: &const isize): isize {
        return self;
    }
}
impl usize: Clone {
    fn clone(self: &const usize): usize {
        return self;
    }
}
impl f32: Clone {
    fn clone(self: &const f32): f32 {
        return self;
    }
}
impl f64: Clone {
    fn clone(self: &const f64): f64 {
        return self;
    }
}
impl bool: Clone {
    fn clone(self: &const bool): bool {
        return self;
    }
}
impl char: Clone {
    fn clone(self: &const char): char {
        return self;
    }
}

impl i8: Default {
    fn default(): i8 {
        return 0;
    }
}
impl i16: Default {
    fn default(): i16 {
        return 0;
    }
}
impl i32: Default {
    fn default(): i32 {
        return 0;
    }
}
impl i64: Default {
    fn default(): i64 {
        return 0;
    }
}
impl u8: Default {
    fn default(): u8 {
        return 0;
    }
}
impl u16: Default {
    fn default(): u16 {
        return 0;
    }
}
impl u32: Default {
    fn default(): u32 {
        return 0;
    }
}
impl u64: Default {
    fn default(): u64 {
        return 0;
    }
}
impl isize: Default {
    fn default(): isize {
        return 0;
    }
}
impl usize: Default {
    fn default(): usize {
        return 0;
    }
}
impl f32: Default {
    fn default(): f32 {
        return 0.0;
    }
}
impl f64: Default {
    fn default(): f64 {
        return 0.0;
    }
}
impl bool: Default {
    fn default(): bool {
        return false;
    }
}
impl string: Default {
    fn default(): string {
        return "";
    }
}
impl char: Default {
    fn default(): char {
        return 0 as char;
    }
}

@intrinsic("print")
pub fn print<T>(value: T): void;

@intrinsic("println")
pub fn println<T>(value: T): void;

@intrinsic("eprint")
pub fn eprint<T>(value: T): void;

@intrinsic("eprintln")
pub fn eprintln<T>(value: T): void;

@intrinsic("assert")
pub fn assert(condition: bool): void;

@intrinsic("value.eq")
fn value_eq<T>(left: &const T, right: &const T): bool;

@intrinsic("owned_from_raw")
pub fn owned_from_raw<T>(raw: *T): T;

@intrinsic("interpolate")
fn interpolate(text: string): string;

impl i8: Equal {
    fn equal(self: &const i8, other: &const i8): bool {
        return value_eq(self, other);
    }
}
impl i16: Equal {
    fn equal(self: &const i16, other: &const i16): bool {
        return value_eq(self, other);
    }
}
impl i32: Equal {
    fn equal(self: &const i32, other: &const i32): bool {
        return value_eq(self, other);
    }
}
impl i64: Equal {
    fn equal(self: &const i64, other: &const i64): bool {
        return value_eq(self, other);
    }
}
impl u8: Equal {
    fn equal(self: &const u8, other: &const u8): bool {
        return value_eq(self, other);
    }
}
impl u16: Equal {
    fn equal(self: &const u16, other: &const u16): bool {
        return value_eq(self, other);
    }
}
impl u32: Equal {
    fn equal(self: &const u32, other: &const u32): bool {
        return value_eq(self, other);
    }
}
impl u64: Equal {
    fn equal(self: &const u64, other: &const u64): bool {
        return value_eq(self, other);
    }
}
impl isize: Equal {
    fn equal(self: &const isize, other: &const isize): bool {
        return value_eq(self, other);
    }
}
impl usize: Equal {
    fn equal(self: &const usize, other: &const usize): bool {
        return value_eq(self, other);
    }
}
impl f32: Equal {
    fn equal(self: &const f32, other: &const f32): bool {
        return value_eq(self, other);
    }
}
impl f64: Equal {
    fn equal(self: &const f64, other: &const f64): bool {
        return value_eq(self, other);
    }
}
impl bool: Equal {
    fn equal(self: &const bool, other: &const bool): bool {
        return value_eq(self, other);
    }
}
impl string: Equal {
    fn equal(self: &const string, other: &const string): bool {
        return value_eq(self, other);
    }
}
impl char: Equal {
    fn equal(self: &const char, other: &const char): bool {
        return value_eq(self, other);
    }
}

impl i8: Order {
    fn compare(self: &const i8, other: &const i8): Ordering {
        if self < other {
            return Ordering.less;
        }
        if self > other {
            return Ordering.greater;
        }
        return Ordering.equal;
    }
}

impl i16: Order {
    fn compare(self: &const i16, other: &const i16): Ordering {
        if self < other {
            return Ordering.less;
        }
        if self > other {
            return Ordering.greater;
        }
        return Ordering.equal;
    }
}

impl i32: Order {
    fn compare(self: &const i32, other: &const i32): Ordering {
        if self < other {
            return Ordering.less;
        }
        if self > other {
            return Ordering.greater;
        }
        return Ordering.equal;
    }
}

impl i64: Order {
    fn compare(self: &const i64, other: &const i64): Ordering {
        if self < other {
            return Ordering.less;
        }
        if self > other {
            return Ordering.greater;
        }
        return Ordering.equal;
    }
}

impl u8: Order {
    fn compare(self: &const u8, other: &const u8): Ordering {
        if self < other {
            return Ordering.less;
        }
        if self > other {
            return Ordering.greater;
        }
        return Ordering.equal;
    }
}

impl u16: Order {
    fn compare(self: &const u16, other: &const u16): Ordering {
        if self < other {
            return Ordering.less;
        }
        if self > other {
            return Ordering.greater;
        }
        return Ordering.equal;
    }
}

impl u32: Order {
    fn compare(self: &const u32, other: &const u32): Ordering {
        if self < other {
            return Ordering.less;
        }
        if self > other {
            return Ordering.greater;
        }
        return Ordering.equal;
    }
}

impl u64: Order {
    fn compare(self: &const u64, other: &const u64): Ordering {
        if self < other {
            return Ordering.less;
        }
        if self > other {
            return Ordering.greater;
        }
        return Ordering.equal;
    }
}

impl isize: Order {
    fn compare(self: &const isize, other: &const isize): Ordering {
        if self < other {
            return Ordering.less;
        }
        if self > other {
            return Ordering.greater;
        }
        return Ordering.equal;
    }
}

impl usize: Order {
    fn compare(self: &const usize, other: &const usize): Ordering {
        if self < other {
            return Ordering.less;
        }
        if self > other {
            return Ordering.greater;
        }
        return Ordering.equal;
    }
}

impl bool: Order {
    fn compare(self: &const bool, other: &const bool): Ordering {
        if self.equal(other) {
            return Ordering.equal;
        }
        const yes = true;
        if self.equal(&yes) {
            return Ordering.greater;
        }
        return Ordering.less;
    }
}

impl string: Order {
    fn compare(self: &const string, other: &const string): Ordering {
        const left = self.bytes();
        const right = other.bytes();
        var index: usize = 0;
        while index < left.len() and index < right.len() {
            if left[index] < right[index] {
                return Ordering.less;
            }
            if left[index] > right[index] {
                return Ordering.greater;
            }
            index = index + 1;
        }
        if left.len() < right.len() {
            return Ordering.less;
        }
        if left.len() > right.len() {
            return Ordering.greater;
        }
        return Ordering.equal;
    }
}

impl i8: Hash {
    fn hash(self: &const i8): u64 {
        return self as u64;
    }
}
impl i16: Hash {
    fn hash(self: &const i16): u64 {
        return self as u64;
    }
}
impl i32: Hash {
    fn hash(self: &const i32): u64 {
        return self as u64;
    }
}
impl i64: Hash {
    fn hash(self: &const i64): u64 {
        return self as u64;
    }
}
impl u8: Hash {
    fn hash(self: &const u8): u64 {
        return self as u64;
    }
}
impl u16: Hash {
    fn hash(self: &const u16): u64 {
        return self as u64;
    }
}
impl u32: Hash {
    fn hash(self: &const u32): u64 {
        return self as u64;
    }
}
impl u64: Hash {
    fn hash(self: &const u64): u64 {
        return self;
    }
}
impl isize: Hash {
    fn hash(self: &const isize): u64 {
        return self as u64;
    }
}
impl usize: Hash {
    fn hash(self: &const usize): u64 {
        return self as u64;
    }
}
impl bool: Hash {
    fn hash(self: &const bool): u64 {
        if self {
            return 1;
        }
        return 0;
    }
}
impl string: Hash {
    fn hash(self: &const string): u64 {
        var result: u64 = 14695981039346656037;
        for byte in self.bytes() {
            result = (result ^ (byte as u64)) *% 1099511628211;
        }
        return result;
    }
}
impl char: Hash {
    fn hash(self: &const char): u64 {
        return hash_char(self);
    }
}
impl f32: Hash {
    fn hash(self: &const f32): u64 {
        var bits = self as~ u32;
        if bits == 0x80000000 {
            bits = 0;
        }
        return bits as u64;
    }
}
impl f64: Hash {
    fn hash(self: &const f64): u64 {
        var bits = self as~ u64;
        if bits == 0x8000000000000000 {
            bits = 0;
        }
        return bits;
    }
}

fn zero_index_buffer(capacity: usize): [:]usize {
    var out: [:]usize = [: capacity]usize;
    var index: usize = 0;
    while index < capacity {
        out.push(0);
        index = index + 1;
    }
    return out;
}

// Prelude-owned growable dense container layered over `[:]T`.
pub struct List<T> {
    pub storage: [:]T;
    pub capacity: usize;

    pub fn len(self: &const List<T>): usize {
        return self.storage.len();
    }

    pub fn is_empty(self: &const List<T>): bool {
        return self.storage.len() == 0;
    }

    pub fn clear(self: &List<T>): void {
        self.storage.clear();
    }

    fn grow_to(self: &List<T>, capacity: usize): void {
        if capacity <= self.capacity {
            return;
        }

        self.storage.reserve(capacity);
        self.capacity = self.storage.capacity();
    }

    pub fn reserve(self: &List<T>, capacity: usize): void {
        self.grow_to(capacity);
    }

    pub fn push(self: &List<T>, value: T): void {
        self.storage.push(value);
        self.capacity = self.storage.capacity();
    }

    pub fn pop(self: &List<T>): T {
        return self.storage.pop();
    }

    pub fn pop_optional(self: &List<T>): ?T {
        if self.storage.len() == 0 {
            return none;
        }
        return self.storage.pop();
    }

    pub fn get_mut(self: &List<T>, index: usize): &T {
        return &self.storage[index];
    }

    @syntax.slice_view
    pub fn view(self: &const List<T>): []const T {
        return self.storage[..self.storage.len()];
    }

    @syntax.slice_view
    pub fn view_mut(self: &List<T>): []T {
        return self.storage[..self.storage.len()];
    }

    @syntax.index
    pub fn index(self: &const List<T>, index: usize): &const T {
        return &self.storage[index];
    }

    @syntax.index_set
    pub fn index_set(self: &List<T>, index: usize, value: T): void {
        self.storage[index] = value;
    }

    @syntax.iter
    pub fn iter(self: &const List<T>): ListIter<T> {
        return ListIter<T> {
            length: self.storage.len(),
            index: 0
        };
    }
    @syntax.iter_has_next
    pub fn iter_has_next(self: &const List<T>, state: &const ListIter<T>): bool {
        return state.index < state.length;
    }
    @syntax.iter_next
    pub fn iter_next(self: &const List<T>, state: &ListIter<T>): usize {
        const value = state.index;
        state.index = state.index + 1;
        return value;
    }
    @syntax.iter_item
    pub fn iter_item(self: &const List<T>, cursor: usize): &const T {
        return &self.storage[cursor];
    }

}

impl<T: Clone> List<T>: Clone {
    fn clone(self: &const List<T>): List<T> {
        var out = List<T> {
            storage: [:]T[],
            capacity: self.storage.len()
        };
        out.storage.reserve(self.storage.len());
        var index: usize = 0;
        while index < self.storage.len() {
            out.storage.push(self.storage[index].clone());
            index = index + 1;
        }
        out.capacity = out.storage.capacity();
        return out;
    }
}

pub fn list<T>(): List<T> {
    return List<T> {
        storage: [:]T[],
        capacity: 0
    };
}

@syntax.sequence_literal
pub fn list_from<T>(items: [:]T): List<T> {
    const capacity = items.capacity();
    return List<T> {
        storage: items,
        capacity: capacity
    };
}

pub struct ListIter<T> {
    pub length: usize;
    pub index: usize;
}

pub struct Set<T: Equal & Hash> {
    pub slots: [;]T;
    pub count: usize;
    pub capacity: usize;
    links: [:]usize;
    buckets: [:]usize;
    free_head: usize;
    next_slot: usize;

    fn rebuild_buckets(self: &Set<T>): void {
        if self.links.len() != self.capacity {
            self.links = zero_index_buffer(self.capacity);
        }
        var bucket_capacity: usize = self.capacity * 2;
        if bucket_capacity < 8 {
            bucket_capacity = 8;
        }
        self.buckets = zero_index_buffer(bucket_capacity);
        var idx: usize = 0;
        while idx < self.capacity {
            var slot_hash: usize = 0;
            if &self.slots[idx] is current {
                slot_hash = current.hash() as usize;
            }
            if self.slots.contains_index(idx) {
                const bucket = slot_hash & (self.buckets.len() - 1);
                self.links[idx] = self.buckets[bucket];
                self.buckets[bucket] = idx + 1;
            }
            idx = idx + 1;
        }
    }

    fn grow(self: &Set<T>): void {
        var new_capacity: usize = self.capacity * 2;
        if new_capacity == 0 {
            new_capacity = 4;
        }

        var grown = [; new_capacity]T;
        for idx in self.slots.indices() {
            if take self.slots[idx] is current {
                grown.insert(idx, current);
            }
        }
        self.slots = grown;
        self.capacity = new_capacity;
        self.rebuild_buckets();
    }

    pub fn len(self: &const Set<T>): usize {
        return self.count;
    }

    pub fn is_empty(self: &const Set<T>): bool {
        return self.count == 0;
    }

    pub fn clear(self: &Set<T>): void {
        self.slots.clear();
        self.count = 0;
        self.free_head = 0;
        self.next_slot = 0;
        var bucket: usize = 0;
        while bucket < self.buckets.len() {
            self.buckets[bucket] = 0;
            bucket = bucket + 1;
        }
    }

    fn find_index_ref(self: &const Set<T>, value: &const T, hash: usize): ?usize {
        if self.buckets.len() == 0 {
            return none;
        }
        const bucket = hash & (self.buckets.len() - 1);
        var encoded = self.buckets[bucket];
        while encoded != 0 {
            const slot = encoded - 1;
            if &self.slots[slot] is current {
                if current.equal(value) {
                    return slot;
                }
            }
            encoded = self.links[slot];
        }
        return none;
    }

    pub fn contains(self: &const Set<T>, value: T): bool {
        var query = value;
        const hash = query.hash() as usize;
        if self.find_index_ref(&query, hash) is idx {
            const ignored = idx;
            return true;
        }
        return false;
    }

    fn allocate_slot(self: &Set<T>): usize {
        if self.free_head != 0 {
            const slot = self.free_head - 1;
            self.free_head = self.links[slot];
            return slot;
        }
        const slot = self.next_slot;
        self.next_slot = self.next_slot + 1;
        return slot;
    }

    pub fn add(self: &Set<T>, value: T): void {
        var item = value;
        const hash = item.hash() as usize;
        if self.find_index_ref(&item, hash) is idx {
            const ignored = idx;
            return;
        }
        if self.free_head == 0 and self.next_slot == self.capacity {
            self.grow();
        }
        const slot = self.allocate_slot();
        self.slots.insert(slot, item);
        const bucket = hash & (self.buckets.len() - 1);
        self.links[slot] = self.buckets[bucket];
        self.buckets[bucket] = slot + 1;
        self.count = self.count + 1;
    }

    fn unlink(self: &Set<T>, hash: usize, slot: usize): void {
        const bucket = hash & (self.buckets.len() - 1);
        var encoded = self.buckets[bucket];
        var previous: usize = 0;
        while encoded != 0 {
            const current = encoded - 1;
            if current == slot {
                if previous == 0 {
                    self.buckets[bucket] = self.links[current];
                } else {
                    self.links[previous] = self.links[current];
                }
                return;
            }
            previous = current;
            encoded = self.links[current];
        }
    }

    pub fn remove(self: &Set<T>, value: T): bool {
        var query = value;
        const hash = query.hash() as usize;
        if self.find_index_ref(&query, hash) is slot {
            self.unlink(hash, slot);
            if take self.slots[slot] is removed {
                const ignored = removed;
            }
            self.links[slot] = self.free_head;
            self.free_head = slot + 1;
            self.count = self.count - 1;
            return true;
        }
        return false;
    }

    @syntax.index
    pub fn index(self: &const Set<T>, index: usize): &const T {
        if &self.slots[index] is current {
            return &current;
        }
        panic("Set index is empty");
    }

    @syntax.iter
    pub fn iter(self: &const Set<T>): SetIter<T> {
        return SetIter<T> {
            index: 0
        };
    }
    @syntax.iter_has_next
    pub fn iter_has_next(self: &const Set<T>, state: &const SetIter<T>): bool {
        var idx = state.index;
        while idx < self.capacity {
            if self.slots.contains_index(idx) {
                return true;
            }
            idx = idx + 1;
        }
        return false;
    }
    @syntax.iter_next
    pub fn iter_next(self: &const Set<T>, state: &SetIter<T>): usize {
        var idx = state.index;
        while idx < self.capacity {
            if self.slots.contains_index(idx) {
                state.index = idx + 1;
                return idx;
            }
            idx = idx + 1;
        }
        state.index = self.capacity;
        return self.capacity;
    }
    @syntax.iter_item
    pub fn iter_item(self: &const Set<T>, cursor: usize): &const T {
        if &self.slots[cursor] is current {
            return &current;
        }
        panic("Set iterator cursor is empty");
    }

}

impl<T: Equal & Hash & Clone> Set<T>: Clone {
    fn clone(self: &const Set<T>): Set<T> {
        var out = Set<T> {
            slots: [; self.capacity]T,
            count: 0,
            capacity: self.capacity,
            links: zero_index_buffer(self.capacity),
            buckets: zero_index_buffer(0),
            free_head: 0,
            next_slot: 0
        };
        var idx: usize = 0;
        while idx < self.capacity {
            if &self.slots[idx] is current {
                out.slots.insert(idx, current.clone());
                out.count = out.count + 1;
                out.next_slot = idx + 1;
            } else {
                out.links[idx] = out.free_head;
                out.free_head = idx + 1;
            }
            idx = idx + 1;
        }
        if self.capacity > 0 {
            out.rebuild_buckets();
        }
        return out;
    }
}

pub fn set<T: Equal & Hash>(): Set<T> {
    return Set<T> {
        slots: [; 0]T,
        count: 0,
        capacity: 0,
        links: zero_index_buffer(0),
        buckets: zero_index_buffer(0),
        free_head: 0,
        next_slot: 0
    };
}

pub struct SetIter<T> {
    pub index: usize;
}

pub struct SlotMapKey {
    pub index: usize;
    pub generation: usize;
}

pub struct SlotMap<T> {
    pub slots: [;]T;
    pub generations: [:]usize;
    pub count: usize;
    pub capacity: usize;

    fn grow_to(self: &SlotMap<T>, capacity: usize): void {
        if capacity <= self.capacity {
            return;
        }

        var grown = [; capacity]T;
        var move_index: usize = 0;
        while move_index < self.capacity {
            const idx = move_index;
            if take self.slots[idx] is current {
                grown.insert(idx, current);
            }
            move_index = move_index + 1;
        }
        self.slots = grown;
        self.generations.reserve(capacity);
        var idx = self.capacity;
        while idx < capacity {
            self.generations.push(0);
            idx = idx + 1;
        }
        self.capacity = capacity;
    }

    fn grow(self: &SlotMap<T>): void {
        var new_capacity = self.capacity * 2;
        if new_capacity == 0 {
            new_capacity = 4;
        }
        self.grow_to(new_capacity);
    }

    pub fn len(self: &const SlotMap<T>): usize {
        return self.count;
    }

    pub fn is_empty(self: &const SlotMap<T>): bool {
        return self.count == 0;
    }

    pub fn reserve(self: &SlotMap<T>, capacity: usize): void {
        self.grow_to(capacity);
    }

    pub fn clear(self: &SlotMap<T>): void {
        var idx: usize = 0;
        while idx < self.capacity {
            const generation = self.generations[idx];
            if take self.slots[idx] is value {
                drop value;
                self.generations[idx] = generation + 1;
            }
            idx = idx + 1;
        }
        self.count = 0;
    }

    pub fn contains(self: &const SlotMap<T>, key: SlotMapKey): bool {
        if key.index >= self.capacity {
            return false;
        }
        if self.generations[key.index] != key.generation {
            return false;
        }
        return self.slots.contains_index(key.index);
    }

    pub fn insert(self: &SlotMap<T>, value: T): SlotMapKey {
        if self.count == self.capacity {
            self.grow();
        }

        var pending: ?T = value;
        var idx: usize = 0;
        while idx < self.capacity {
            if not self.slots.contains_index(idx) {
                const generation = self.generations[idx];
                if take pending is item {
                    self.slots.insert(idx, item);
                }
                self.count = self.count + 1;
                return SlotMapKey {
                    index: idx,
                    generation: generation
                };
            }
            idx = idx + 1;
        }

        return SlotMapKey {
            index: self.capacity,
            generation: 0
        };
    }

    pub fn remove(self: &SlotMap<T>, key: SlotMapKey): ?T {
        if not self.contains(key) {
            return none;
        }

        const value = take self.slots[key.index];
        self.generations[key.index] = key.generation + 1;
        self.count = self.count - 1;
        return value;
    }
}

pub fn slot_map<T>(): SlotMap<T> {
    return SlotMap<T> {
        slots: [; 0]T,
        generations: [:]usize[],
        count: 0,
        capacity: 0
    };
}

pub struct MapEntry<K, V> {
    pub key: K;
    pub value: V;
}

fn clone_map_entry_part<T: Clone>(value: &const T): T {
    return value.clone();
}

impl<K: Clone, V: Clone> MapEntry<K, V>: Clone {
    fn clone(self: &const MapEntry<K, V>): MapEntry<K, V> {
        return MapEntry<K, V> {
            key: clone_map_entry_part<K>(&self.key),
            value: clone_map_entry_part<V>(&self.value),
        };
    }
}

pub struct MapKeys<K, V> {
    pub slots: [;]K;
    pub count: usize;
    pub capacity: usize;

    pub fn len(self: &const MapKeys<K, V>): usize {
        return self.count;
    }

    @syntax.index
    pub fn index(self: &const MapKeys<K, V>, index: usize): &const K {
        if &self.slots[index] is key {
            return &key;
        }
        panic("MapKeys index is empty");
    }

    @syntax.iter
    pub fn iter(self: &const MapKeys<K, V>): MapKeysIter<K, V> {
        return MapKeysIter<K, V> {
            index: 0
        };
    }
    @syntax.iter_has_next
    pub fn iter_has_next(self: &const MapKeys<K, V>, state: &const MapKeysIter<K, V>): bool {
        return state.index < self.count;
    }
    @syntax.iter_next
    pub fn iter_next(self: &const MapKeys<K, V>, state: &MapKeysIter<K, V>): usize {
        const value = state.index;
        state.index = state.index + 1;
        return value;
    }
    @syntax.iter_item
    pub fn iter_item(self: &const MapKeys<K, V>, cursor: usize): &const K {
        if &self.slots[cursor] is key {
            return &key;
        }
        panic("MapKeys iterator cursor is empty");
    }

}

pub struct MapKeysIter<K, V> {
    pub index: usize;
}

pub struct MapValues<K, V> {
    pub slots: [;]V;
    pub count: usize;
    pub capacity: usize;

    pub fn len(self: &const MapValues<K, V>): usize {
        return self.count;
    }

    @syntax.index
    pub fn index(self: &const MapValues<K, V>, index: usize): &const V {
        if &self.slots[index] is value {
            return &value;
        }
        panic("MapValues index is empty");
    }

    @syntax.iter
    pub fn iter(self: &const MapValues<K, V>): MapValuesIter<K, V> {
        return MapValuesIter<K, V> {
            index: 0
        };
    }
    @syntax.iter_has_next
    pub fn iter_has_next(self: &const MapValues<K, V>, state: &const MapValuesIter<K, V>): bool {
        return state.index < self.count;
    }
    @syntax.iter_next
    pub fn iter_next(self: &const MapValues<K, V>, state: &MapValuesIter<K, V>): usize {
        const value = state.index;
        state.index = state.index + 1;
        return value;
    }
    @syntax.iter_item
    pub fn iter_item(self: &const MapValues<K, V>, cursor: usize): &const V {
        if &self.slots[cursor] is value {
            return &value;
        }
        panic("MapValues iterator cursor is empty");
    }

}

pub struct MapValuesIter<K, V> {
    pub index: usize;
}

pub struct Map<K: Equal & Hash, V> {
    pub slots: [;]MapEntry<K, V>;
    pub count: usize;
    pub capacity: usize;
    links: [:]usize;
    buckets: [:]usize;
    free_head: usize;
    next_slot: usize;

    fn rebuild_buckets(self: &Map<K, V>): void {
        if self.links.len() != self.capacity {
            self.links = zero_index_buffer(self.capacity);
        }
        var bucket_capacity: usize = self.capacity * 2;
        if bucket_capacity < 8 {
            bucket_capacity = 8;
        }
        self.buckets = zero_index_buffer(bucket_capacity);
        var idx: usize = 0;
        while idx < self.capacity {
            var slot_hash: usize = 0;
            if &self.slots[idx] is entry {
                slot_hash = entry.key.hash() as usize;
            }
            if self.slots.contains_index(idx) {
                const bucket = slot_hash & (self.buckets.len() - 1);
                self.links[idx] = self.buckets[bucket];
                self.buckets[bucket] = idx + 1;
            }
            idx = idx + 1;
        }
    }

    fn grow(self: &Map<K, V>): void {
        var new_capacity: usize = self.capacity * 2;
        if new_capacity == 0 {
            new_capacity = 4;
        }

        var grown = [; new_capacity]MapEntry<K, V>;
        for idx in self.slots.indices() {
            if take self.slots[idx] is entry {
                grown.insert(idx, entry);
            }
        }
        self.slots = grown;
        self.capacity = new_capacity;
        self.rebuild_buckets();
    }

    pub fn len(self: &const Map<K, V>): usize {
        return self.count;
    }

    pub fn is_empty(self: &const Map<K, V>): bool {
        return self.count == 0;
    }

    pub fn clear(self: &Map<K, V>): void {
        self.slots.clear();
        self.count = 0;
        self.free_head = 0;
        self.next_slot = 0;
        var bucket: usize = 0;
        while bucket < self.buckets.len() {
            self.buckets[bucket] = 0;
            bucket = bucket + 1;
        }
    }

    fn find_index_ref(self: &const Map<K, V>, key: &const K, hash: usize): ?usize {
        if self.buckets.len() == 0 {
            return none;
        }
        const bucket = hash & (self.buckets.len() - 1);
        var encoded = self.buckets[bucket];
        while encoded != 0 {
            const slot = encoded - 1;
            if &self.slots[slot] is entry {
                if entry.key.equal(key) {
                    return slot;
                }
            }
            encoded = self.links[slot];
        }
        return none;
    }

    pub fn find_index(self: &const Map<K, V>, key: K): ?usize {
        var query = key;
        const hash = query.hash() as usize;
        return self.find_index_ref(&query, hash);
    }

    pub fn contains(self: &const Map<K, V>, key: K): bool {
        if self.find_index(key) is idx {
            const ignored = idx;
            return true;
        }
        return false;
    }

    fn unlink(self: &Map<K, V>, hash: usize, slot: usize): void {
        const bucket = hash & (self.buckets.len() - 1);
        var encoded = self.buckets[bucket];
        var previous: usize = 0;
        while encoded != 0 {
            const current = encoded - 1;
            if current == slot {
                if previous == 0 {
                    self.buckets[bucket] = self.links[current];
                } else {
                    self.links[previous] = self.links[current];
                }
                return;
            }
            previous = current;
            encoded = self.links[current];
        }
    }

    pub fn remove(self: &Map<K, V>, key: K): ?V {
        var query = key;
        const hash = query.hash() as usize;
        if self.find_index_ref(&query, hash) is slot {
            self.unlink(hash, slot);
            if take self.slots[slot] is entry {
                self.links[slot] = self.free_head;
                self.free_head = slot + 1;
                self.count = self.count - 1;
                const removed_value = entry.value;
                return removed_value;
            }
        }
        return none;
    }

    fn allocate_slot(self: &Map<K, V>): usize {
        if self.free_head != 0 {
            const slot = self.free_head - 1;
            self.free_head = self.links[slot];
            return slot;
        }
        const slot = self.next_slot;
        self.next_slot = self.next_slot + 1;
        return slot;
    }

    fn put(self: &Map<K, V>, key: K, value: V): void {
        var item_key = key;
        var item_value = value;
        const hash = item_key.hash() as usize;
        if self.find_index_ref(&item_key, hash) is slot {
            self.slots.insert(slot, MapEntry<K, V> {
                key: item_key,
                value: item_value
            });
            return;
        }

        if self.free_head == 0 and self.next_slot == self.capacity {
            self.grow();
        }

        const slot = self.allocate_slot();
        self.slots.insert(slot, MapEntry<K, V> {
            key: item_key,
            value: item_value
        });
        const bucket = hash & (self.buckets.len() - 1);
        self.links[slot] = self.buckets[bucket];
        self.buckets[bucket] = slot + 1;
        self.count = self.count + 1;
    }

    pub fn keys(self: &const Map<K, V>): MapKeys<K, V> {
        var snapshot = [; self.count]K;
        var next: usize = 0;
        for idx in self.slots.indices() {
            if &self.slots[idx] is entry {
                snapshot.insert(next, entry.key);
                next = next + 1;
            }
        }
        return MapKeys<K, V> {
            slots: snapshot,
            count: self.count,
            capacity: self.count
        };
    }

    pub fn values(self: &const Map<K, V>): MapValues<K, V> {
        var snapshot = [; self.count]V;
        var next: usize = 0;
        for idx in self.slots.indices() {
            if &self.slots[idx] is entry {
                snapshot.insert(next, entry.value);
                next = next + 1;
            }
        }
        return MapValues<K, V> {
            slots: snapshot,
            count: self.count,
            capacity: self.count
        };
    }

    @syntax.index
    pub fn index(self: &const Map<K, V>, key: K): &const V {
        var query = key;
        const hash = query.hash() as usize;
        if self.find_index_ref(&query, hash) is slot {
            if &self.slots[slot] is entry {
                return &entry.value;
            }
        }
        panic("Map key not found");
    }

    @syntax.index_set
    pub fn index_set(self: &Map<K, V>, key: K, value: V): void {
        self.put(key, value);
    }

    @syntax.iter
    pub fn iter(self: &const Map<K, V>): MapIter {
        return MapIter {
            index: 0
        };
    }
    @syntax.iter_has_next
    pub fn iter_has_next(self: &const Map<K, V>, state: &const MapIter): bool {
        var idx = state.index;
        while idx < self.capacity {
            if self.slots.contains_index(idx) {
                return true;
            }
            idx = idx + 1;
        }
        return false;
    }
    @syntax.iter_next
    pub fn iter_next(self: &const Map<K, V>, state: &MapIter): usize {
        var idx = state.index;
        while idx < self.capacity {
            if self.slots.contains_index(idx) {
                state.index = idx + 1;
                return idx;
            }
            idx = idx + 1;
        }
        state.index = self.capacity;
        return self.capacity;
    }
    @syntax.iter_item
    pub fn iter_item(self: &const Map<K, V>, cursor: usize): &const MapEntry<K, V> {
        if &self.slots[cursor] is entry {
            return &entry;
        }
        panic("Map iterator cursor is empty");
    }

}

impl<K: Equal & Hash & Clone, V: Clone> Map<K, V>: Clone {
    fn clone(self: &const Map<K, V>): Map<K, V> {
        var out = Map<K, V> {
            slots: [; self.capacity]MapEntry<K, V>,
            count: 0,
            capacity: self.capacity,
            links: zero_index_buffer(self.capacity),
            buckets: zero_index_buffer(0),
            free_head: 0,
            next_slot: 0
        };
        var idx: usize = 0;
        while idx < self.capacity {
            if &self.slots[idx] is entry {
                out.slots.insert(idx, entry.clone());
                out.count = out.count + 1;
                out.next_slot = idx + 1;
            } else {
                out.links[idx] = out.free_head;
                out.free_head = idx + 1;
            }
            idx = idx + 1;
        }
        if self.capacity > 0 {
            out.rebuild_buckets();
        }
        return out;
    }
}

pub struct MapIter {
    pub index: usize;
}

pub fn map<K: Equal & Hash, V>(): Map<K, V> {
    return Map<K, V> {
        slots: [; 0]MapEntry<K, V>,
        count: 0,
        capacity: 0,
        links: zero_index_buffer(0),
        buckets: zero_index_buffer(0),
        free_head: 0,
        next_slot: 0
    };
}

fn parse_unsigned_decimal(text: string, maximum: u64): u64 ! ParseError {
    if text.len() == 0 {
        throw ParseError.invalid;
    }
    var index: usize = 0;
    if text.bytes()[0] == 43 {
        index = 1;
    }
    if index == text.len() {
        throw ParseError.invalid;
    }
    var value: u64 = 0;
    while index < text.len() {
        const byte = text.bytes()[index];
        if byte < 48 or byte > 57 {
            throw ParseError.invalid;
        }
        const digit = (byte - 48) as u64;
        if value > (maximum - digit) / 10 {
            throw ParseError.overflow;
        }
        value = value * 10 + digit;
        index = index + 1;
    }
    return value;
}

fn parse_signed_decimal(text: string, maximum_negative_magnitude: u64, maximum_positive: u64): i64 ! ParseError {
    if text.len() == 0 {
        throw ParseError.invalid;
    }
    var index: usize = 0;
    var negative = false;
    if text.bytes()[0] == 45 {
        negative = true;
        index = 1;
    } else if text.bytes()[0] == 43 {
        index = 1;
    }
    if index == text.len() {
        throw ParseError.invalid;
    }
    var maximum = maximum_positive;
    if negative {
        maximum = maximum_negative_magnitude;
    }
    var magnitude: u64 = 0;
    while index < text.len() {
        const byte = text.bytes()[index];
        if byte < 48 or byte > 57 {
            throw ParseError.invalid;
        }
        const digit = (byte - 48) as u64;
        if magnitude > (maximum - digit) / 10 {
            throw ParseError.overflow;
        }
        magnitude = magnitude * 10 + digit;
        index = index + 1;
    }
    if not negative {
        return magnitude as i64;
    }
    if magnitude == 9223372036854775808 {
        return (-9223372036854775807 as i64) - 1;
    }
    return (0 as i64) - (magnitude as i64);
}

impl i8: FromString {
    type Error = ParseError;

    fn from_string(text: string): i8 ! ParseError {
        return (parse_signed_decimal(text, 128, 127)!) as i8;
    }
}

impl i16: FromString {
    type Error = ParseError;

    fn from_string(text: string): i16 ! ParseError {
        return (parse_signed_decimal(text, 32768, 32767)!) as i16;
    }
}

impl i32: FromString {
    type Error = ParseError;

    fn from_string(text: string): i32 ! ParseError {
        return (parse_signed_decimal(text, 2147483648, 2147483647)!) as i32;
    }
}

impl i64: FromString {
    type Error = ParseError;

    fn from_string(text: string): i64 ! ParseError {
        return parse_signed_decimal(text, 9223372036854775808, 9223372036854775807)!;
    }
}

impl isize: FromString {
    type Error = ParseError;

    fn from_string(text: string): isize ! ParseError {
        return (parse_signed_decimal(text, 9223372036854775808, 9223372036854775807)!) as isize;
    }
}

impl u8: FromString {
    type Error = ParseError;

    fn from_string(text: string): u8 ! ParseError {
        return (parse_unsigned_decimal(text, 255)!) as u8;
    }
}

impl u16: FromString {
    type Error = ParseError;

    fn from_string(text: string): u16 ! ParseError {
        return (parse_unsigned_decimal(text, 65535)!) as u16;
    }
}

impl u32: FromString {
    type Error = ParseError;

    fn from_string(text: string): u32 ! ParseError {
        return (parse_unsigned_decimal(text, 4294967295)!) as u32;
    }
}

impl u64: FromString {
    type Error = ParseError;

    fn from_string(text: string): u64 ! ParseError {
        return parse_unsigned_decimal(text, 18446744073709551615)!;
    }
}

impl usize: FromString {
    type Error = ParseError;

    fn from_string(text: string): usize ! ParseError {
        return (parse_unsigned_decimal(text, 18446744073709551615)!) as usize;
    }
}

fn parse_boolean_text(text: string): bool ! ParseError {
    if text == "true" or text == "yes" or text == "1" or text == "on" {
        return true;
    }
    if text == "false" or text == "no" or text == "0" or text == "off" {
        return false;
    }
    throw ParseError.invalid;
}

// Decode exactly one UTF-8 sequence and require the text to end with it.
// The byte ranges reject overlong forms and surrogates, so no panic path is
// reachable from malformed input.
fn parse_single_char(text: string): char ! ParseError {
    const bytes = text.bytes();
    if bytes.len() == 0 {
        throw ParseError.invalid;
    }
    const first = bytes[0];
    if first < 0x80 {
        return first as u32 as char;
    }
    var width: usize = 0;
    var scalar: u32 = 0;
    if first >= 0xc2 and first <= 0xdf {
        width = 2;
        scalar = (first & 0x1f) as u32;
    } else if first >= 0xe0 and first <= 0xef {
        width = 3;
        scalar = (first & 0x0f) as u32;
    } else if first >= 0xf0 and first <= 0xf4 {
        width = 4;
        scalar = (first & 0x07) as u32;
    } else {
        throw ParseError.invalid;
    }
    if bytes.len() != width {
        throw ParseError.invalid;
    }
    var offset: usize = 1;
    while offset < width {
        const next = bytes[offset];
        if not continuation_byte(next) {
            throw ParseError.invalid;
        }
        scalar = (scalar << 6) | ((next & 0x3f) as u32);
        offset = offset + 1;
    }
    if (width == 2 and scalar < 0x80) or
    (width == 3 and scalar < 0x800) or
    (width == 4 and scalar < 0x10000) {
        throw ParseError.invalid;
    }
    if scalar > 0x10ffff {
        throw ParseError.invalid;
    }
    if scalar >= 0xd800 and scalar <= 0xdfff {
        throw ParseError.invalid;
    }
    return scalar as char;
}

fn parse_float_f64(text: string): f64 ! ParseError {
    const zero: c_double = 0.0;
    var storage: [1]c_double = [zero];
    const status = parse_f64(text.bytes(), storage[0..].ptr as~ *c_double);
    if status == 1 {
        throw ParseError.invalid;
    }
    if status == 2 {
        throw ParseError.overflow;
    }
    return storage[0] as f64;
}

fn parse_float_f32(text: string): f32 ! ParseError {
    const zero: c_float = 0.0;
    var storage: [1]c_float = [zero];
    const status = parse_f32(text.bytes(), storage[0..].ptr as~ *c_float);
    if status == 1 {
        throw ParseError.invalid;
    }
    if status == 2 {
        throw ParseError.overflow;
    }
    return storage[0] as f32;
}

impl bool: FromString {
    type Error = ParseError;

    fn from_string(text: string): bool ! ParseError {
        return parse_boolean_text(text);
    }
}

impl string: FromString {
    type Error = ParseError;

    fn from_string(text: string): string ! ParseError {
        return text;
    }
}

impl char: FromString {
    type Error = ParseError;

    fn from_string(text: string): char ! ParseError {
        return parse_single_char(text);
    }
}

impl f32: FromString {
    type Error = ParseError;

    fn from_string(text: string): f32 ! ParseError {
        return parse_float_f32(text);
    }
}

impl f64: FromString {
    type Error = ParseError;

    fn from_string(text: string): f64 ! ParseError {
        return parse_float_f64(text);
    }
}

impl bool: ToString {
    fn to_string(self: &const bool): string {
        return bool_to_string(self);
    }
}

impl i8: ToString {
    fn to_string(self: &const i8): string {
        return int_to_string(self as i64, true);
    }
}

impl i16: ToString {
    fn to_string(self: &const i16): string {
        return int_to_string(self as i64, true);
    }
}

impl i32: ToString {
    fn to_string(self: &const i32): string {
        return int_to_string(self as i64, true);
    }
}

impl i64: ToString {
    fn to_string(self: &const i64): string {
        return int_to_string(self, true);
    }
}

impl isize: ToString {
    fn to_string(self: &const isize): string {
        return int_to_string(self as i64, true);
    }
}

impl u8: ToString {
    fn to_string(self: &const u8): string {
        return int_to_string(self as i64, false);
    }
}

impl u16: ToString {
    fn to_string(self: &const u16): string {
        return int_to_string(self as i64, false);
    }
}

impl u32: ToString {
    fn to_string(self: &const u32): string {
        return int_to_string(self as i64, false);
    }
}

impl u64: ToString {
    fn to_string(self: &const u64): string {
        return int_to_string(self as i64, false);
    }
}

impl usize: ToString {
    fn to_string(self: &const usize): string {
        return int_to_string(self as i64, false);
    }
}

impl f32: ToString {
    fn to_string(self: &const f32): string {
        const value = self;
        return $"{value:f}";
    }
}

impl f64: ToString {
    fn to_string(self: &const f64): string {
        const value = self;
        return $"{value:f}";
    }
}

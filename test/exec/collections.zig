const std = @import("std");

const helpers = @import("../helpers.zig");

test "native Set and Map use indexed lookup with collision-safe removal" {
    const source =
        \\var equal_checks: i64 = 0;
        \\
        \\struct Key {
        \\    bucket: i64;
        \\    id: i64;
        \\}
        \\
        \\impl Key: Equal {
        \\    fn equal(self: &const Key, other: &const Key): bool {
        \\        equal_checks = equal_checks + 1;
        \\        return self.bucket == other.bucket and self.id == other.id;
        \\    }
        \\}
        \\
        \\impl Key: Hash {
        \\    fn hash(self: &const Key): u64 {
        \\        return self.bucket as u64;
        \\    }
        \\}
        \\
        \\fn main(): i32 {
        \\    var scores: Map<Key, i64> = map<Key, i64>();
        \\    equal_checks = 0;
        \\    var i: i64 = 0;
        \\    while i < 1024 {
        \\        scores.put(Key { bucket: i, id: i }, i);
        \\        i = i + 1;
        \\    }
        \\    if scores.len() != 1024 or equal_checks > 64 {
        \\        return 1;
        \\    }
        \\    if scores.find_index(Key { bucket: 0, id: 0 }) is slot {
        \\        if slot != 0 {
        \\            return 2;
        \\        }
        \\    } else {
        \\        return 3;
        \\    }
        \\    equal_checks = 0;
        \\    i = 0;
        \\    while i < 1024 {
        \\        const found = scores[Key { bucket: i, id: i }];
        \\        if found != i {
        \\            return 4;
        \\        }
        \\        i = i + 1;
        \\    }
        \\    if equal_checks > 2048 {
        \\        return 5;
        \\    }
        \\
        \\    var names: Set<Key> = set<Key>();
        \\    equal_checks = 0;
        \\    i = 0;
        \\    while i < 1024 {
        \\        names.add(Key { bucket: i, id: i });
        \\        i = i + 1;
        \\    }
        \\    if names.len() != 1024 or equal_checks > 64 {
        \\        return 6;
        \\    }
        \\    equal_checks = 0;
        \\    i = 0;
        \\    while i < 1024 {
        \\        if not names.contains(Key { bucket: i, id: i }) {
        \\            return 7;
        \\        }
        \\        i = i + 1;
        \\    }
        \\    if equal_checks > 2048 {
        \\        return 8;
        \\    }
        \\
        \\    var collided: Map<Key, i64> = map<Key, i64>();
        \\    i = 0;
        \\    while i < 128 {
        \\        collided.put(Key { bucket: 0, id: i }, i);
        \\        i = i + 1;
        \\    }
        \\    if collided.remove(Key { bucket: 0, id: 127 }) is none { return 9; }
        \\    if collided.remove(Key { bucket: 0, id: 64 }) is none { return 10; }
        \\    if collided.remove(Key { bucket: 0, id: 0 }) is none { return 11; }
        \\    if collided.contains(Key { bucket: 0, id: 127 }) or
        \\       collided.contains(Key { bucket: 0, id: 64 }) or
        \\       collided.contains(Key { bucket: 0, id: 0 }) or
        \\       not collided.contains(Key { bucket: 0, id: 65 }) {
        \\        return 12;
        \\    }
        \\    collided[Key { bucket: 0, id: 127 }] = 127;
        \\    collided[Key { bucket: 0, id: 64 }] = 64;
        \\    collided[Key { bucket: 0, id: 0 }] = 0;
        \\    var total: i64 = 0;
        \\    for entry in collided {
        \\        total = total + entry.value;
        \\    }
        \\    if total != 8128 {
        \\        return 13;
        \\    }
        \\
        \\    var unique: Set<Key> = set<Key>();
        \\    i = 0;
        \\    while i < 64 {
        \\        unique.add(Key { bucket: 0, id: i });
        \\        i = i + 1;
        \\    }
        \\    if not unique.remove(Key { bucket: 0, id: 63 }) { return 14; }
        \\    if not unique.remove(Key { bucket: 0, id: 32 }) { return 15; }
        \\    if not unique.remove(Key { bucket: 0, id: 0 }) { return 16; }
        \\    if unique.contains(Key { bucket: 0, id: 63 }) or
        \\       unique.contains(Key { bucket: 0, id: 32 }) or
        \\       unique.contains(Key { bucket: 0, id: 0 }) or
        \\       not unique.contains(Key { bucket: 0, id: 31 }) {
        \\        return 17;
        \\    }
        \\
        \\    var sparse_list: List<i32> = list<i32>();
        \\    sparse_list.push(1);
        \\    sparse_list.push(2);
        \\    sparse_list.push(3);
        \\    sparse_list.reserve(1024);
        \\    const sparse_copy = sparse_list.clone();
        \\    if sparse_copy.capacity >= sparse_list.capacity {
        \\        return 18;
        \\    }
        \\    sparse_list.clear();
        \\    const empty_copy = sparse_list.clone();
        \\    if empty_copy.capacity != 0 {
        \\        return 19;
        \\    }
        \\
        \\    var sparse_scores: Map<Key, i64> = map<Key, i64>();
        \\    i = 0;
        \\    while i < 64 {
        \\        sparse_scores.put(Key { bucket: i, id: i }, i);
        \\        i = i + 1;
        \\    }
        \\    i = 0;
        \\    while i < 60 {
        \\        if sparse_scores.remove(Key { bucket: i, id: i }) is none {
        \\            return 20;
        \\        }
        \\        i = i + 1;
        \\    }
        \\    const sparse_keys = sparse_scores.keys();
        \\    const sparse_values = sparse_scores.values();
        \\    if sparse_scores.len() != 4 or
        \\       sparse_keys.len() != 4 or sparse_keys.capacity != 4 or
        \\       sparse_values.len() != 4 or sparse_values.capacity != 4 {
        \\        return 21;
        \\    }
        \\    return 42;
        \\}
    ;

    try helpers.expectNativeSourceExitCode(
        std.testing.allocator,
        "native_collection_indexed_lookup.cy",
        source,
        42,
    );
}

test "native borrowed collection reads and direct iteration do not clone or allocate" {
    const source =
        \\var clone_count: i64 = 0;
        \\
        \\extern c("cyna_rt_begin_alloc_counting") fn begin_alloc_counting(): void;
        \\extern c("cyna_rt_total_allocation_count") fn total_allocation_count(): c_llong;
        \\
        \\struct ResourceKey {
        \\    id: i32;
        \\    values: List<i32>;
        \\}
        \\
        \\impl ResourceKey: Equal {
        \\    fn equal(self: &const ResourceKey, other: &const ResourceKey): bool {
        \\        return self.id == other.id;
        \\    }
        \\}
        \\
        \\impl ResourceKey: Hash {
        \\    fn hash(self: &const ResourceKey): u64 {
        \\        return self.id as u64;
        \\    }
        \\}
        \\
        \\impl ResourceKey: Clone {
        \\    fn clone(self: &const ResourceKey): ResourceKey {
        \\        clone_count = clone_count + 1;
        \\        return ResourceKey {
        \\            id: self.id,
        \\            values: self.values.clone(),
        \\        };
        \\    }
        \\}
        \\
        \\struct Payload {
        \\    values: List<i32>;
        \\}
        \\
        \\impl Payload: Clone {
        \\    fn clone(self: &const Payload): Payload {
        \\        clone_count = clone_count + 1;
        \\        return Payload {
        \\            values: self.values.clone(),
        \\        };
        \\    }
        \\}
        \\
        \\fn empty_key(id: i32): ResourceKey {
        \\    return ResourceKey {
        \\        id: id,
        \\        values: list<i32>(),
        \\    };
        \\}
        \\
        \\fn main(): i32 {
        \\    begin_alloc_counting();
        \\    var values: List<i32> = list<i32>();
        \\    values.push(42);
        \\    var payload = Payload { values: values };
        \\    var root_values: List<i32> = list<i32>();
        \\    root_values.push(7);
        \\    var scores: Map<ResourceKey, Payload> = map<ResourceKey, Payload>();
        \\    scores[ResourceKey { id: 1, values: root_values }] = payload;
        \\    var keys: Set<ResourceKey> = set<ResourceKey>();
        \\    var key_values: List<i32> = list<i32>();
        \\    key_values.push(9);
        \\    keys.add(ResourceKey { id: 1, values: key_values });
        \\    clone_count = 0;
        \\    const before = total_allocation_count();
        \\    var i = 0;
        \\    while i < 64 {
        \\        const found = &scores[empty_key(1)];
        \\        if found.values[0] != 42 {
        \\            return 1;
        \\        }
        \\        const key_ref = &keys[0];
        \\        if key_ref.values[0] != 9 {
        \\            return 2;
        \\        }
        \\        i = i + 1;
        \\    }
        \\    var payload_total = 0;
        \\    for entry in scores {
        \\        payload_total = payload_total + entry.value.values[0];
        \\    }
        \\    var key_total = 0;
        \\    for key in keys {
        \\        key_total = key_total + key.values[0];
        \\    }
        \\    if payload_total != 42 or key_total != 9 {
        \\        return 3;
        \\    }
        \\    if clone_count != 0 {
        \\        return 4;
        \\    }
        \\    if total_allocation_count() != before {
        \\        return 5;
        \\    }
        \\    if not keys.remove(empty_key(1)) {
        \\        return 6;
        \\    }
        \\    if total_allocation_count() != before {
        \\        return 7;
        \\    }
        \\    return 42;
        \\}
    ;

    try helpers.expectNativeSourceExitCode(
        std.testing.allocator,
        "native_borrowed_collection_reads.cy",
        source,
        42,
    );
}

test "native Set and Map support char and float keys" {
    const source =
        \\fn main(): i32 {
        \\    var runes: Set<char> = set<char>();
        \\    runes.add('A');
        \\    runes.add('中');
        \\    runes.add('A');
        \\    if runes.len() != 2 or not runes.contains('A') or not runes.contains('中') {
        \\        return 1;
        \\    }
        \\    var rune_scores: Map<char, i32> = map<char, i32>();
        \\    rune_scores['A'] = 7;
        \\    if rune_scores['A'] != 7 {
        \\        return 2;
        \\    }
        \\
        \\    var doubles: Set<f64> = set<f64>();
        \\    doubles.add(0.0);
        \\    doubles.add(-0.0);
        \\    if doubles.len() != 1 or not doubles.contains(-0.0) {
        \\        return 3;
        \\    }
        \\    var single_scores: Map<f32, i32> = map<f32, i32>();
        \\    single_scores[0.0] = 11;
        \\    single_scores[-0.0] = 42;
        \\    if single_scores.len() != 1 or single_scores[0.0] != 42 {
        \\        return 4;
        \\    }
        \\    return 42;
        \\}
    ;

    try helpers.expectNativeSourceExitCode(
        std.testing.allocator,
        "native_collection_float_char_keys.cy",
        source,
        42,
    );
}

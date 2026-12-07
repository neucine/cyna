//! Slice search, copy, fill, and sorting utilities.

pub struct SearchResult {
    pub index: usize;
    pub found: bool;
}

// Compiler-known exchange: no element is cloned or dropped.
@intrinsic("slice_swap")
pub fn swap<T>(items: []T, left: usize, right: usize): void;

// Return the first matching position, or the position where value belongs.
pub fn binary_search<T: Order>(items: []const T, value: &const T): SearchResult {
    var low: usize = 0;
    var high: usize = items.len();
    while low < high {
        const middle = low + (high - low) / 2;
        const order = items[middle].compare(value);
        if order == Ordering.less {
            low = middle + 1;
        } else {
            high = middle;
        }
    }
    if low < items.len() and items[low].compare(value) == Ordering.equal {
        return {
            index: low,
            found: true
        };
    }
    return {
        index: low,
        found: false
    };
}

pub fn binary_search_by<T>(items: []const T, value: &const T, compare: fn (&const T, &const T): Ordering): SearchResult {
    var low: usize = 0;
    var high: usize = items.len();
    while low < high {
        const middle = low + (high - low) / 2;
        const order = compare(&items[middle], value);
        if order == Ordering.less {
            low = middle + 1;
        } else {
            high = middle;
        }
    }
    if low < items.len() and compare(&items[low], value) == Ordering.equal {
        return {
            index: low,
            found: true
        };
    }
    return {
        index: low,
        found: false
    };
}

pub enum CopyError: i32 {
    destination_too_small = 0,
}

pub fn index_of<T: Equal>(haystack: []const T, needle: []const T): ?usize {
    if needle.len() == 0 {
        return 0;
    }
    if needle.len() > haystack.len() {
        return none;
    }

    const limit = haystack.len() - needle.len();
    var index: usize = 0;
    while index <= limit {
        var offset: usize = 0;
        var matches = true;
        while offset < needle.len() {
            if not haystack[index + offset].equal(&needle[offset]) {
                matches = false;
            }
            offset = offset + 1;
        }
        if matches {
            return index;
        }
        index = index + 1;
    }

    return none;
}

pub fn contains<T: Equal>(haystack: []const T, needle: []const T): bool {
    return index_of<T>(haystack, needle) != none;
}

pub fn starts_with<T: Equal>(haystack: []const T, prefix: []const T): bool {
    if prefix.len() > haystack.len() {
        return false;
    }
    var index: usize = 0;
    while index < prefix.len() {
        if not haystack[index].equal(&prefix[index]) {
            return false;
        }
        index = index + 1;
    }
    return true;
}

pub fn ends_with<T: Equal>(haystack: []const T, suffix: []const T): bool {
    if suffix.len() > haystack.len() {
        return false;
    }
    const start = haystack.len() - suffix.len();
    var index: usize = 0;
    while index < suffix.len() {
        if not haystack[start + index].equal(&suffix[index]) {
            return false;
        }
        index = index + 1;
    }
    return true;
}

pub fn fill(dest: []u8, value: u8): void {
    var index: usize = 0;
    while index < dest.len() {
        dest[index] = value;
        index = index + 1;
    }
}

pub fn zero(dest: []u8): void {
    fill(dest, 0);
}

pub fn copy_into(dest: []u8, source: []const u8): void ! CopyError {
    if dest.len() < source.len() {
        throw CopyError.destination_too_small;
    }

    var index: usize = 0;
    while index < source.len() {
        dest[index] = source[index];
        index = index + 1;
    }

    return;
}

pub enum Stability {
    stable;
    unstable;
}

fn natural_compare<T: Order>(left: &const T, right: &const T): Ordering {
    return left.compare(right);
}

pub fn sort<T: Order>(items: []T, stability: Stability = Stability.stable): void {
    if items.len() < 2 {
        return;
    }
    if stability == Stability.unstable {
        heap_sort_natural<T>(items);
    } else {
        stable_sort_natural<T>(items);
    }
}

pub fn sort_by<T>(items: []T, compare: fn (&const T, &const T): Ordering, stability: Stability = Stability.stable): void {
    if items.len() < 2 {
        return;
    }
    if stability == Stability.unstable {
        heap_sort_values<T>(items, compare);
    } else {
        stable_sort_values<T>(items, compare);
    }
}

fn value_less<T>(items: []T, left: usize, right: usize, compare: fn (&const T, &const T): Ordering): bool {
    return compare(&items[left], &items[right]) == Ordering.less;
}

fn natural_value_less<T: Order>(items: []T, left: usize, right: usize): bool {
    return natural_compare<T>(&items[left], &items[right]) == Ordering.less;
}

fn sift_values<T>(items: []T, size: usize, start: usize, compare: fn (&const T, &const T): Ordering): void {
    var root = start;
    while root < size / 2 {
        const child = root * 2 + 1;
        var larger = root;
        if value_less<T>(items, larger, child, compare) {
            larger = child;
        }
        if child + 1 < size and value_less<T>(items, larger, child + 1, compare) {
            larger = child + 1;
        }
        if larger == root {
            return;
        }
        swap<T>(items, root, larger);
        root = larger;
    }
}

fn sift_natural<T: Order>(items: []T, size: usize, start: usize): void {
    var root = start;
    while root < size / 2 {
        const child = root * 2 + 1;
        var larger = root;
        if natural_value_less<T>(items, larger, child) {
            larger = child;
        }
        if child + 1 < size and natural_value_less<T>(items, larger, child + 1) {
            larger = child + 1;
        }
        if larger == root {
            return;
        }
        swap<T>(items, root, larger);
        root = larger;
    }
}

fn heap_sort_values<T>(items: []T, compare: fn (&const T, &const T): Ordering): void {
    var start = items.len() / 2;
    while start > 0 {
        start = start - 1;
        sift_values<T>(items, items.len(), start, compare);
    }
    var end = items.len();
    while end > 1 {
        end = end - 1;
        swap<T>(items, 0, end);
        sift_values<T>(items, end, 0, compare);
    }
}

fn heap_sort_natural<T: Order>(items: []T): void {
    var start = items.len() / 2;
    while start > 0 {
        start = start - 1;
        sift_natural<T>(items, items.len(), start);
    }
    var end = items.len();
    while end > 1 {
        end = end - 1;
        swap<T>(items, 0, end);
        sift_natural<T>(items, end, 0);
    }
}

fn index_less<T>(items: []T, left: usize, right: usize, compare: fn (&const T, &const T): Ordering): bool {
    const order = compare(&items[left], &items[right]);
    return order == Ordering.less or (order == Ordering.equal and left < right);
}

fn natural_index_less<T: Order>(items: []T, left: usize, right: usize): bool {
    const order = natural_compare<T>(&items[left], &items[right]);
    return order == Ordering.less or (order == Ordering.equal and left < right);
}

fn sift_indices<T>(items: []T, indices: []usize, size: usize, start: usize, compare: fn (&const T, &const T): Ordering): void {
    var root = start;
    while root < size / 2 {
        const child = root * 2 + 1;
        var larger = root;
        if index_less<T>(items, indices[larger], indices[child], compare) {
            larger = child;
        }
        if child + 1 < size and index_less<T>(items, indices[larger], indices[child + 1], compare) {
            larger = child + 1;
        }
        if larger == root {
            return;
        }
        swap<usize>(indices, root, larger);
        root = larger;
    }
}

fn sift_natural_indices<T: Order>(items: []T, indices: []usize, size: usize, start: usize): void {
    var root = start;
    while root < size / 2 {
        const child = root * 2 + 1;
        var larger = root;
        if natural_index_less<T>(items, indices[larger], indices[child]) {
            larger = child;
        }
        if child + 1 < size and natural_index_less<T>(items, indices[larger], indices[child + 1]) {
            larger = child + 1;
        }
        if larger == root {
            return;
        }
        swap<usize>(indices, root, larger);
        root = larger;
    }
}

fn stable_sort_values<T>(items: []T, compare: fn (&const T, &const T): Ordering): void {
    var indices: List<usize> = list<usize>();
    var position: usize = 0;
    while position < items.len() {
        indices.push(position);
        position = position + 1;
    }
    var start = indices.len() / 2;
    while start > 0 {
        start = start - 1;
        sift_indices<T>(items, indices.view_mut(), indices.len(), start, compare);
    }
    var end = indices.len();
    while end > 1 {
        end = end - 1;
        swap<usize>(indices.view_mut(), 0, end);
        sift_indices<T>(items, indices.view_mut(), end, 0, compare);
    }

    var inverse: List<usize> = list<usize>();
    position = 0;
    while position < items.len() {
        inverse.push(0);
        position = position + 1;
    }
    position = 0;
    while position < indices.len() {
        inverse[indices[position]] = position;
        position = position + 1;
    }
    position = 0;
    while position < inverse.len() {
        while inverse[position] != position {
            const next = inverse[position];
            swap<T>(items, position, next);
            const saved = inverse[position];
            inverse[position] = inverse[next];
            inverse[next] = saved;
        }
        position = position + 1;
    }
}

fn stable_sort_natural<T: Order>(items: []T): void {
    var indices: List<usize> = list<usize>();
    var position: usize = 0;
    while position < items.len() {
        indices.push(position);
        position = position + 1;
    }
    var start = indices.len() / 2;
    while start > 0 {
        start = start - 1;
        sift_natural_indices<T>(items, indices.view_mut(), indices.len(), start);
    }
    var end = indices.len();
    while end > 1 {
        end = end - 1;
        swap<usize>(indices.view_mut(), 0, end);
        sift_natural_indices<T>(items, indices.view_mut(), end, 0);
    }

    var inverse: List<usize> = list<usize>();
    position = 0;
    while position < items.len() {
        inverse.push(0);
        position = position + 1;
    }
    position = 0;
    while position < indices.len() {
        inverse[indices[position]] = position;
        position = position + 1;
    }
    position = 0;
    while position < inverse.len() {
        while inverse[position] != position {
            const next = inverse[position];
            swap<T>(items, position, next);
            const saved = inverse[position];
            inverse[position] = inverse[next];
            inverse[next] = saved;
        }
        position = position + 1;
    }
}

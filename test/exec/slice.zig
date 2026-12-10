const std = @import("std");
const helpers = @import("../helpers.zig");

test "binary search returns first match or insertion position" {
    const source =
        \\import std.slice;
        \\fn main(): i32 {
        \\    const empty: [0]i32 = [];
        \\    const two: i32 = 2;
        \\    const no_items = slice.binary_search<i32>(empty[..], &two);
        \\    if no_items.found or no_items.index != 0 { return 1; }
        \\    const values: [5]i32 = [1, 2, 2, 2, 4];
        \\    const hit = slice.binary_search<i32>(values[..], &two);
        \\    if not hit.found or hit.index != 1 { return 2; }
        \\    const zero: i32 = 0;
        \\    const before = slice.binary_search<i32>(values[..], &zero);
        \\    if before.found or before.index != 0 { return 3; }
        \\    const three: i32 = 3;
        \\    const between = slice.binary_search<i32>(values[..], &three);
        \\    if between.found or between.index != 4 { return 4; }
        \\    const five: i32 = 5;
        \\    const after = slice.binary_search<i32>(values[..], &five);
        \\    if after.found or after.index != 5 { return 5; }
        \\    if values[0] != 1 or values[4] != 4 { return 6; }
        \\    return 0;
        \\}
    ;
    try helpers.expectNativeSourceExitCode(std.testing.allocator, "binary_search.cy", source, 0);
}

test "binary search uses an alternate comparator" {
    const source =
        \\import std.slice;
        \\fn descending(left: &const i32, right: &const i32): Ordering {
        \\    if left > right { return Ordering.less; }
        \\    if left < right { return Ordering.greater; }
        \\    return Ordering.equal;
        \\}
        \\fn main(): i32 {
        \\    const values: [5]i32 = [9, 7, 7, 3, 1];
        \\    const seven: i32 = 7;
        \\    const hit = slice.binary_search_by<i32>(values[..], &seven, descending);
        \\    if not hit.found or hit.index != 1 { return 1; }
        \\    const four: i32 = 4;
        \\    const miss = slice.binary_search_by<i32>(values[..], &four, descending);
        \\    if miss.found or miss.index != 3 { return 2; }
        \\    return 0;
        \\}
    ;
    try helpers.expectNativeSourceExitCode(std.testing.allocator, "binary_search_by.cy", source, 0);
}

test "generic slice search uses Equal on user values" {
    const source =
        \\import std.slice;
        \\struct Token { id: i32; }
        \\impl Token: Equal {
        \\    fn equal(self: &const Token, other: &const Token): bool { return self.id == other.id; }
        \\}
        \\fn main(): i32 {
        \\    const items: [4]Token = [Token { id: 1 }, Token { id: 2 }, Token { id: 2 }, Token { id: 3 }];
        \\    const needle: [2]Token = [Token { id: 2 }, Token { id: 2 }];
        \\    const found = slice.index_of<Token>(items[..], needle[..]);
        \\    if found is index {
        \\        if index != 1 { return 1; }
        \\    } else { return 2; }
        \\    if not slice.contains<Token>(items[..], needle[..]) { return 3; }
        \\    if slice.starts_with<Token>(items[..], needle[..]) { return 4; }
        \\    const tail: [1]Token = [Token { id: 3 }];
        \\    if not slice.ends_with<Token>(items[..], tail[..]) { return 5; }
        \\    return 0;
        \\}
    ;
    try helpers.expectNativeSourceExitCode(std.testing.allocator, "slice_generic_equal.cy", source, 0);
}

test "slice sort supports natural order, comparators, stability, and owned values" {
    const source =
        \\import std.slice;
        \\import { Stability } from std.slice;
        \\
        \\struct Item {
        \\    rank: i32;
        \\    original: i32;
        \\}
        \\
        \\impl Item: Order {
        \\    fn compare(self: &const Item, other: &const Item): Ordering {
        \\        if self.rank < other.rank { return Ordering.less; }
        \\        if self.rank > other.rank { return Ordering.greater; }
        \\        return Ordering.equal;
        \\    }
        \\}
        \\
        \\struct Box {
        \\    value: i32;
        \\}
        \\
        \\fn compare_boxes(left: &const ^Box, right: &const ^Box): Ordering {
        \\    if left.value < right.value { return Ordering.less; }
        \\    if left.value > right.value { return Ordering.greater; }
        \\    return Ordering.equal;
        \\}
        \\
        \\fn reverse(left: &const i32, right: &const i32): Ordering {
        \\    if left < right { return Ordering.greater; }
        \\    if left > right { return Ordering.less; }
        \\    return Ordering.equal;
        \\}
        \\
        \\fn boxes_sorted(values: &const List<^Box>): bool {
        \\    const view = values.view();
        \\    return view[0].value == 0 and view[1].value == 1 and
        \\        view[2].value == 2 and view[3].value == 2;
        \\}
        \\
        \\fn main(): i32 {
        \\    var empty: [0]i32 = [];
        \\    var one: [1]i32 = [1];
        \\    slice.sort<i32>(empty[..]);
        \\    slice.sort<i32>(one[..]);
        \\
        \\    var numbers: [7]i32 = [4, 2, 7, 2, 1, 4, 3];
        \\    slice.sort<i32>(numbers[..]);
        \\    if numbers[0] != 1 or numbers[1] != 2 or numbers[2] != 2 or
        \\       numbers[3] != 3 or numbers[4] != 4 or numbers[5] != 4 or
        \\       numbers[6] != 7 { return 1; }
        \\
        \\    var descending: [5]i32 = [1, 4, 2, 5, 3];
        \\    slice.sort_by<i32>(descending[..], reverse);
        \\    if descending[0] != 5 or descending[1] != 4 or descending[2] != 3 or
        \\       descending[3] != 2 or descending[4] != 1 { return 2; }
        \\
        \\    var items: [6]Item = [
        \\        Item { rank: 2, original: 0 },
        \\        Item { rank: 1, original: 1 },
        \\        Item { rank: 2, original: 2 },
        \\        Item { rank: 1, original: 3 },
        \\        Item { rank: 2, original: 4 },
        \\        Item { rank: 1, original: 5 },
        \\    ];
        \\    slice.sort<Item>(items[..], stability = Stability.stable);
        \\    if items[0].rank != 1 or items[0].original != 1 or
        \\       items[1].rank != 1 or items[1].original != 3 or
        \\       items[2].rank != 1 or items[2].original != 5 or
        \\       items[3].rank != 2 or items[3].original != 0 or
        \\       items[4].rank != 2 or items[4].original != 2 or
        \\       items[5].rank != 2 or items[5].original != 4 { return 3; }
        \\
        \\    var unstable_items: [5]Item = [
        \\        Item { rank: 3, original: 0 },
        \\        Item { rank: 1, original: 1 },
        \\        Item { rank: 2, original: 2 },
        \\        Item { rank: 1, original: 3 },
        \\        Item { rank: 2, original: 4 },
        \\    ];
        \\    slice.sort<Item>(unstable_items[..], Stability.unstable);
        \\    var index: usize = 0;
        \\    while index < 5 {
        \\        if index > 0 and unstable_items[index - 1].rank > unstable_items[index].rank {
        \\            return 4;
        \\        }
        \\        index = index + 1;
        \\    }
        \\
        \\    var boxed: List<^Box> = list<^Box>();
        \\    boxed.push(new Box { value: 2 });
        \\    boxed.push(new Box { value: 1 });
        \\    boxed.push(new Box { value: 2 });
        \\    boxed.push(new Box { value: 0 });
        \\    slice.sort_by<^Box>(boxed.view_mut(), compare_boxes);
        \\    if not boxes_sorted(&boxed) { return 5; }
        \\    slice.sort_by<^Box>(
        \\        boxed.view_mut(),
        \\        compare_boxes,
        \\        stability = Stability.unstable
        \\    );
        \\    if not boxes_sorted(&boxed) { return 6; }
        \\    return 0;
        \\}
    ;
    try helpers.expectNativeSourceExitCode(std.testing.allocator, "slice_sort.cy", source, 0);
}

test "slice swap exchanges owned values and accepts equal indexes" {
    const source =
        \\import std.slice;
        \\
        \\struct Box { value: i32; }
        \\
        \\fn sorted(values: &const List<^Box>): bool {
        \\    const view = values.view();
        \\    return view[0].value == 1 and view[1].value == 2;
        \\}
        \\
        \\fn main(): i32 {
        \\    var values: List<^Box> = list<^Box>();
        \\    values.push(new Box { value: 2 });
        \\    values.push(new Box { value: 1 });
        \\    slice.swap<^Box>(values.view_mut(), 0, 1);
        \\    if not sorted(&values) { return 1; }
        \\    slice.swap<^Box>(values.view_mut(), 0, 0);
        \\    if not sorted(&values) { return 2; }
        \\    return 0;
        \\}
    ;
    try helpers.expectNativeSourceExitCode(std.testing.allocator, "slice_swap.cy", source, 0);
}

test "slice swap traps either out-of-bounds index" {
    const right_out_of_bounds =
        \\import std.slice;
        \\fn main(): i32 {
        \\    var values: [2]i32 = [1, 2];
        \\    slice.swap<i32>(values[..], 0, 2);
        \\    return 0;
        \\}
    ;
    try helpers.expectNativeFailure(std.testing.allocator, "slice_swap_right_oob.cy", right_out_of_bounds);

    const left_out_of_bounds =
        \\import std.slice;
        \\fn main(): i32 {
        \\    var values: [2]i32 = [1, 2];
        \\    slice.swap<i32>(values[..], 2, 0);
        \\    return 0;
        \\}
    ;
    try helpers.expectNativeFailure(std.testing.allocator, "slice_swap_left_oob.cy", left_out_of_bounds);
}

test "slice copy_into reports an undersized destination without partial writes" {
    const source =
        \\import std.slice;
        \\import { CopyError } from std.slice;
        \\fn main(): i32 {
        \\    var dest: [4]u8 = [0, 0, 0, 0];
        \\    slice.copy_into(dest[..], "abc".bytes()) catch (problem) {
        \\        return 1;
        \\    };
        \\    if dest[0] != 97 or dest[1] != 98 or dest[2] != 99 or dest[3] != 0 {
        \\        return 2;
        \\    }
        \\    var exact: [3]u8 = [0, 0, 0];
        \\    slice.copy_into(exact[..], "xyz".bytes()) catch (problem) {
        \\        return 3;
        \\    };
        \\    if exact[0] != 120 or exact[1] != 121 or exact[2] != 122 { return 4; }
        \\    var short: [2]u8 = [7, 8];
        \\    slice.copy_into(short[..], "abc".bytes()) catch (problem) {
        \\        if problem != CopyError.destination_too_small { return 5; }
        \\        if short[0] != 7 or short[1] != 8 { return 6; }
        \\        return 0;
        \\    };
        \\    return 7;
        \\}
    ;

    try helpers.expectNativeSourceExitCode(std.testing.allocator, "slice_copy_into.cy", source, 0);
}

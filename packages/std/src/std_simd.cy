//! Portable numeric vectors and Boolean masks.

/// Computes the absolute value of each numeric lane.
/// Traps if a signed integer lane contains the minimum value of its type.
@intrinsic("simd_abs")
pub fn abs<T, const N: usize>(value: vector<T, N>): vector<T, N>;

/// Compares corresponding lanes and returns the smaller value.
/// For floating-point lanes, a NaN in either input produces NaN, and
/// `min(-0.0, 0.0)` returns `-0.0`.
@intrinsic("simd_min")
pub fn min<T, const N: usize>(left: vector<T, N>, right: vector<T, N>): vector<T, N>;

/// Compares corresponding lanes and returns the larger value.
/// For floating-point lanes, a NaN in either input produces NaN, and
/// `max(-0.0, 0.0)` returns `0.0`.
@intrinsic("simd_max")
pub fn max<T, const N: usize>(left: vector<T, N>, right: vector<T, N>): vector<T, N>;

/// Computes the square root of each `f32` or `f64` lane.
/// Negative inputs produce NaN, and signed zero is preserved.
@intrinsic("simd_sqrt")
pub fn sqrt<T, const N: usize>(value: vector<T, N>): vector<T, N>;

/// Computes `a * b + c` for each `f32` or `f64` lane with one rounding.
/// Writing `a * b + c` instead rounds the product before adding `c`.
@intrinsic("simd_mul_add")
pub fn mul_add<T, const N: usize>(a: vector<T, N>, b: vector<T, N>, c: vector<T, N>): vector<T, N>;

/// Rearranges the lanes of a numeric vector or mask.
/// `indices` must be a literal list with one compile-time, in-range index
/// for each output lane.
@intrinsic("simd_permute")
pub fn permute<T, const N: usize>(value: vector<T, N>, indices: [N]usize): vector<T, N>;

/// Combines and rearranges lanes from two numeric vectors or masks.
/// Indices `0` through `N - 1` select lanes from `left`; `N` through
/// `2 * N - 1` select lanes from `right`. The index list must contain one
/// compile-time, in-range index for each output lane.
@intrinsic("simd_shuffle")
pub fn shuffle<T, const N: usize>(left: vector<T, N>, right: vector<T, N>, indices: [N]usize): vector<T, N>;

/// Returns `true` when at least one lane of a mask is true.
@intrinsic("simd_any")
pub fn any<const N: usize>(value: mask<N>): bool;

/// Returns `true` when every lane of a mask is true.
@intrinsic("simd_all")
pub fn all<const N: usize>(value: mask<N>): bool;

/// Adds all lanes in a pairwise tree and returns the result as one lane.
/// Integer overflow traps at any step. Floating-point lanes round pairwise.
@intrinsic("simd_reduce_add")
pub fn reduce_add<T, const N: usize>(value: vector<T, N>): T;

/// Adds integer lanes in a pairwise tree, wrapping at the lane width.
@intrinsic("simd_reduce_add_wrapping")
pub fn reduce_add_wrapping<T, const N: usize>(value: vector<T, N>): T;

/// Combines every integer lane with bitwise AND.
@intrinsic("simd_reduce_and")
pub fn reduce_and<T, const N: usize>(value: vector<T, N>): T;

/// Combines every integer lane with bitwise OR.
@intrinsic("simd_reduce_or")
pub fn reduce_or<T, const N: usize>(value: vector<T, N>): T;

/// Combines every integer lane with bitwise XOR.
@intrinsic("simd_reduce_xor")
pub fn reduce_xor<T, const N: usize>(value: vector<T, N>): T;

/// Returns the smallest numeric lane.
/// For floating-point lanes, any NaN produces NaN, and opposite signed
/// zeros return `-0.0`.
@intrinsic("simd_reduce_min")
pub fn reduce_min<T, const N: usize>(value: vector<T, N>): T;

/// Returns the largest numeric lane.
/// For floating-point lanes, any NaN produces NaN, and opposite signed
/// zeros return `0.0`.
@intrinsic("simd_reduce_max")
pub fn reduce_max<T, const N: usize>(value: vector<T, N>): T;

/// Repeats `value` in every lane.
/// Supply `N` as an explicit generic argument or through an expected vector
/// type. A nested `splat` also inherits `N` from sibling vector arguments in
/// the enclosing call.
@intrinsic("simd_splat")
pub fn splat<T, const N: usize>(value: T): vector<T, N>;

/// Returns a mask whose first `remaining` lanes are enabled, saturating at `N`.
/// A count of zero disables every lane; a count of `N` or more enables every
/// lane. Supply `N` as an explicit generic argument or through an expected
/// `mask<N>` type.
@intrinsic("simd_tail_mask")
pub fn tail_mask<const N: usize>(remaining: usize): mask<N>;

/// Loads enabled lanes from `items` at `index + lane` and uses `fallback` for
/// disabled lanes. The starting index may equal the slice length when every
/// lane is disabled. Traps before the access if `index` is greater than the
/// slice length or any enabled lane is out of bounds.
@intrinsic("simd_masked_load")
pub fn masked_load<T, const N: usize>(items: []const T, index: usize, mask: mask<N>, fallback: vector<T, N>): vector<T, N>;

/// Stores each enabled lane at `index + lane` and leaves disabled positions
/// unchanged. Uses the same base-index and enabled-lane bounds checks as
/// `masked_load`.
@intrinsic("simd_masked_store")
pub fn masked_store<T, const N: usize>(items: []T, index: usize, mask: mask<N>, value: vector<T, N>): void;

/// Loads `N` contiguous lanes from `items` starting at `index`.
/// Traps if fewer than `N` elements remain. Supply `N` as an explicit generic
/// argument or through an expected vector type.
@intrinsic("simd_load")
pub fn load<T, const N: usize>(items: []const T, index: usize): vector<T, N>;

/// Stores `N` contiguous lanes into `items` starting at `index`.
/// Traps if fewer than `N` elements remain. Supply `N` as an explicit generic
/// argument or through `value`'s vector type.
@intrinsic("simd_store")
pub fn store<T, const N: usize>(items: []T, index: usize, value: vector<T, N>): void;

/// Selects each lane from `yes` when the corresponding condition lane is true,
/// and from `no` otherwise.
@intrinsic("simd_select")
pub fn select<T, const N: usize>(condition: mask<N>, yes: vector<T, N>, no: vector<T, N>): vector<T, N>;

/// Copies a fixed-size numeric array into a vector with the same element type
/// and lane count.
pub fn from_array<T, const N: usize>(items: [N]T): vector<T, N> {
    return load<T, N>(items[..], 0);
}

/// Copies each numeric lane into an array in lane order.
pub fn to_array<T, const N: usize>(value: vector<T, N>): [N]T {
    var items: [N]T = [];
    store<T, N>(items[..], 0, value);
    return items;
}

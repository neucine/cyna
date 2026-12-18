@intrinsic("simd_abs")
pub fn abs<T, const N: usize>(value: vector<T, N>): vector<T, N>;

@intrinsic("simd_min")
pub fn min<T, const N: usize>(left: vector<T, N>, right: vector<T, N>): vector<T, N>;

@intrinsic("simd_max")
pub fn max<T, const N: usize>(left: vector<T, N>, right: vector<T, N>): vector<T, N>;

@intrinsic("simd_sqrt")
pub fn sqrt<T, const N: usize>(value: vector<T, N>): vector<T, N>;

@intrinsic("simd_mul_add")
pub fn mul_add<T, const N: usize>(a: vector<T, N>, b: vector<T, N>, c: vector<T, N>): vector<T, N>;

@intrinsic("simd_permute")
pub fn permute<T, const N: usize>(value: vector<T, N>, indices: [N]usize): vector<T, N>;

@intrinsic("simd_shuffle")
pub fn shuffle<T, const N: usize>(left: vector<T, N>, right: vector<T, N>, indices: [N]usize): vector<T, N>;

@intrinsic("simd_any")
pub fn any<const N: usize>(value: mask<N>): bool;

@intrinsic("simd_all")
pub fn all<const N: usize>(value: mask<N>): bool;

@intrinsic("simd_reduce_add")
pub fn reduce_add<T, const N: usize>(value: vector<T, N>): T;

@intrinsic("simd_reduce_add_wrapping")
pub fn reduce_add_wrapping<T, const N: usize>(value: vector<T, N>): T;

@intrinsic("simd_reduce_and")
pub fn reduce_and<T, const N: usize>(value: vector<T, N>): T;

@intrinsic("simd_reduce_or")
pub fn reduce_or<T, const N: usize>(value: vector<T, N>): T;

@intrinsic("simd_reduce_xor")
pub fn reduce_xor<T, const N: usize>(value: vector<T, N>): T;

@intrinsic("simd_reduce_min")
pub fn reduce_min<T, const N: usize>(value: vector<T, N>): T;

@intrinsic("simd_reduce_max")
pub fn reduce_max<T, const N: usize>(value: vector<T, N>): T;

@intrinsic("simd_splat")
pub fn splat<T, const N: usize>(value: T): vector<T, N>;

@intrinsic("simd_tail_mask")
pub fn tail_mask<const N: usize>(remaining: usize): mask<N>;

@intrinsic("simd_masked_load")
pub fn masked_load<T, const N: usize>(items: []const T, index: usize, mask: mask<N>, fallback: vector<T, N>): vector<T, N>;

@intrinsic("simd_masked_store")
pub fn masked_store<T, const N: usize>(items: []T, index: usize, mask: mask<N>, value: vector<T, N>): void;

@intrinsic("simd_load")
pub fn load<T, const N: usize>(items: []const T, index: usize): vector<T, N>;

@intrinsic("simd_store")
pub fn store<T, const N: usize>(items: []T, index: usize, value: vector<T, N>): void;

@intrinsic("simd_select")
pub fn select<T, const N: usize>(condition: mask<N>, yes: vector<T, N>, no: vector<T, N>): vector<T, N>;

pub fn from_array<T, const N: usize>(items: [N]T): vector<T, N> {
    return load<T, N>(items[..], 0);
}

pub fn to_array<T, const N: usize>(value: vector<T, N>): [N]T {
    var items: [N]T = [];
    store<T, N>(items[..], 0, value);
    return items;
}

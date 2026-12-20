# `std.math` (hosted macOS)

`import std.math;` exposes generic `log2`, `log`, `exp`, `sqrt`, `pow`,
`round`, `exp2`, `floor`, `fma`, `sigmoid`, `silu`, `gelu`, `tanh`, `erf`,
`sin`, and `cos` for `f16`, `bf16`, `f32`, and `f64`, plus scalar conversion
helpers. The functions
call the corresponding C `<math.h>` functions through the std C companion.
No C ABI types appear in the public signatures.

The transcendental functions follow the host C math library: `log2(0)` and
`log(0)` are negative infinity, `log2` or `log` of a negative finite value and `sqrt` of a
negative finite value produce NaN, and `pow` follows the host library's
domain and pole rules (including negative bases with nonintegral exponents).
`exp` of positive infinity is positive infinity, `exp` of negative infinity
is positive zero, and finite overflow produces positive infinity.
NaN and infinities propagate or produce the C library's specified special
results. Exact last bits and exception flags can vary by host math library.
`floor` rounds toward negative infinity; `round` rounds halfway
cases away from zero. Both preserve a zero result's sign, as do the C math
functions where the C standard specifies it. These functions return a float;
they do not turn domain or overflow conditions into Cyna errors.

`f64_to_f32_rounded(value)` returns `?f32`. `f64_to_f16_rounded` and
`f64_to_bf16_rounded` provide corresponding short-float conversions. They
return `none` for NaN,
infinity, and values with magnitude greater than the largest finite `f32`.
Otherwise the C cast rounds to nearest, ties to even under the default host
floating point rounding mode, including subnormal results and signed zero.
The caller must retain the default rounding mode; changing the process
rounding mode changes the result. A finite value below half the least
subnormal may round to signed zero. Cyna's `as f32` remains an exact checked
conversion; use this named function when lossy rounding is intended.

The module currently targets `aarch64-apple-darwin`, matching the hosted
std package. Its C implementation links against the platform math library
through the std archive. Other platforms need an explicitly supported
target and appropriate math library linkage before import is available.

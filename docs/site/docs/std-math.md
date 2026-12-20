# std.math

`std.math` provides scalar math functions for `f16`, `bf16`, `f32`, and `f64` on hosted macOS, Linux, and Windows targets. `FloatValue` is the closed set of those four types.

| Function | Signature | Meaning |
| --- | --- | --- |
| `log2` | `fn log2<T: FloatValue>(value: T): T` | Base-2 logarithm. |
| `log` | `fn log<T: FloatValue>(value: T): T` | Natural logarithm. |
| `exp` | `fn exp<T: FloatValue>(value: T): T` | Exponential. |
| `exp2` | `fn exp2<T: FloatValue>(value: T): T` | Base-2 exponential. |
| `sqrt` | `fn sqrt<T: FloatValue>(value: T): T` | Square root. |
| `pow` | `fn pow<T: FloatValue>(base: T, exponent: T): T` | Raise a base to an exponent. |
| `round` | `fn round<T: FloatValue>(value: T): T` | Round halfway cases away from zero. |
| `floor` | `fn floor<T: FloatValue>(value: T): T` | Round toward negative infinity. |
| `fma` | `fn fma<T: FloatValue>(first: T, second: T, addend: T): T` | Fused multiply-add. |
| `sigmoid` | `fn sigmoid<T: FloatValue>(value: T): T` | Logistic function. |
| `silu` | `fn silu<T: FloatValue>(value: T): T` | `value * sigmoid(value)`. |
| `gelu` | `fn gelu<T: FloatValue>(value: T): T` | Tanh-approximation GELU. |
| `tanh` | `fn tanh<T: FloatValue>(value: T): T` | Hyperbolic tangent. |
| `erf` | `fn erf<T: FloatValue>(value: T): T` | Error function. |
| `sin` | `fn sin<T: FloatValue>(value: T): T` | Sine. |
| `cos` | `fn cos<T: FloatValue>(value: T): T` | Cosine. |
| `f64_to_f32_rounded` | `fn f64_to_f32_rounded(value: f64): ?f32` | Lossy narrowing. |
| `f64_to_f16_rounded` | `fn f64_to_f16_rounded(value: f64): ?f16` | Lossy narrowing. |
| `f64_to_bf16_rounded` | `fn f64_to_bf16_rounded(value: f64): ?bf16` | Lossy narrowing. |

These functions follow the host C math library for domains, infinities, and NaNs. The input type selects the result type; use an explicit type argument when passing a literal.

```cyna
import std.math;

fn distance(a: f64, b: f64): f64 {
    const delta = a - b;
    return math.sqrt<f64>(delta * delta);
}
```

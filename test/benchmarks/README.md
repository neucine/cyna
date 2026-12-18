# Cyna and Rust benchmarks

## Correctness checks

Run the correctness checks without a performance clock:

```sh
zig build
python3 test/benchmarks/run_correctness.py --cyna "$PWD/zig-out/bin/cyna"
```

They check owned-buffer handoff, clone independence, and invalid integer casts
against fixed outputs. An invalid-index case checks that both programs fail
with a bounds diagnostic. The feature runner runs these checks before timing
and stops if any fails.

## In-process feature timing

Run the feature suite with a compiler built from this checkout:

```sh
zig build
python3 test/benchmarks/run_feature.py --cyna "$PWD/zig-out/bin/cyna" \
  --output test/benchmarks/results/feature-local.json
```

Use `--size large` to double the work per batch, and run a subset with
`--case dense_clone`. The runner writes the larger source variant under
`test/benchmarks/build/large-source/`, records its hash alongside the original
source hash, and checks a new expected result. The larger size doubles loop
work; it does not change the buffer width or collection capacity. Run the two
sizes separately and compare scaling on the same host.

To compare a compiler baseline with a candidate, save two result files made
with the same cases and size on the same host, then run:

```sh
python3 test/benchmarks/compare_feature.py baseline.json candidate.json
```

The feature runner can also attach the same comparison directly:

```sh
python3 test/benchmarks/run_feature.py --cyna "$PWD/zig-out/bin/cyna" \
  --baseline /tmp/bench-previous.json
```

It writes a `baseline_comparison` block into the result JSON and prints one
ratio per shared case. A baseline run made in alternating A/B mode uses the
`a` metric; a plain Cyna-versus-Rust run uses the `cyna` metric.

The comparison checks the lane, machine type, workload count, and exact case
source hashes. A change over 10% is a prompt to repeat on an idle host, not an
automatic regression verdict.

This runner builds release binaries, writes a fixed runtime seed, and runs at
least three paired sessions with alternating process order. Each binary warms
up for three batches, then measures 20 batches with its monotonic clock. Input
reading, process startup, output, and shutdown are outside the timed batches.
The runner calculates each final value independently and saves every batch
time, source hash, tool version, host details, and run order to JSON. It reports
median nanoseconds per operation. A ratio is withheld when either language's
median batch is under 100 ms; use `--size large` on a faster host.

Add `--alloc-stats` to record allocation counts for the Cyna binary:

```sh
python3 test/benchmarks/run_feature.py --cyna "$PWD/zig-out/bin/cyna" \
  --case dense_lifecycle --alloc-stats
```

After the timed sessions the runner executes the same Cyna binary once more
with `CYNA_ALLOC_STATS=1` and records a separate allocation row in the JSON
under `allocation_stats`. The runtime enables its tracking path for that run
and prints one line on exit:

```
cyna-alloc-stats allocations=1196003 bytes=78379860059 frees=1196003 freed_bytes=78379860059 live=0 live_bytes=0
```

`allocations` counts allocation requests, `bytes` is the total size requested
by those requests (a reallocation adds its new size), and `live` is what is
still held at exit. Allocation tracking changes allocator layout and timing,
so use these numbers for attribution only, never as the timing result.
Rust cases do not report allocation counts.

## Alternating A/B feature comparison

Two compiler builds or two build settings can be compared inside one run, so
host drift hits both sides:

```sh
python3 test/benchmarks/run_feature.py --cyna "$PWD/zig-out/bin/cyna" \
  --compare-cyna /tmp/cyna-beta.sh \
  --build-arg=--cross-module --build-arg=auto \
  --compare-build-arg=--cross-module --compare-build-arg=lto \
  --label-a auto --label-b lto --case list_lifecycle
```

Each case is built twice and every session runs A and B in alternating order
(A/B, then B/A, and so on). Both binaries must produce the same checksum.
The JSON case entry then contains `comparison` with the labels and
`ratio_b_over_a`; a value above 1 means B was slower. The Rust control is
omitted in this mode, so `ratio_cyna_over_rust` is `null`. Use
`--compare-build-arg` alone to compare two settings of the same compiler.

| Case | Timed work | Boundary |
| --- | --- | --- |
| `integer_hash` | Wrapping recurrence and loop | Language core |
| `checked_arithmetic` | Checked addition and modulo | Language core; Rust uses `checked_add` |
| `branch_call` | Function call, branch, and loop | Language core |
| `bounds_scan` | Fixed-array reads with computed index | Language core; both use checked indexing |
| `result_narrowing` | Success path through a result value | Language core; zero seed checks the error path outside timing |
| `list_lifecycle` | Create, grow, scan, and release a list | Library and allocator; Cyna `List`, Rust `Vec` |
| `dense_lifecycle` | Create, grow, scan, and release dense storage | Language storage control against Rust `Vec` |
| `dense_clone` | Explicitly clone and release a 128-element buffer | Ownership and copy; both clone owned storage |
| `cast_narrowing` | Checked `u32` to `u8` cast and optional branch | Safety; Rust uses `u8::try_from` |
| `generic_arithmetic` | Generic wrapping recurrence | Specialization; Rust release overflow behavior matches this input |
| `switch_dispatch` | Numeric switch and call in a loop | Structural control; Rust uses `match` |
| `defer_scope` | Scope-exit callback in a loop | Cyna `defer` and Rust `Drop` update an accumulator |
| `dense_view_scan` | Indexed scan through a dense slice view | Dense view control against a Rust `Vec` slice |
| `nested_owned_cleanup` | Clone a dense buffer into a struct, read it, and release it | Compare with `dense_clone` for nested ownership costs |
| `clone_handoff` | Clone, pass and return ownership, read, then release | Compare with `dense_clone` for handoff costs |
| `dense_reserved` | Reserve capacity, then fill, scan, and release dense storage | Compare with `dense_lifecycle` for growth costs |
| `optional_flow` | Construct and narrow optional values on both paths | Language control and safety |
| `struct_state` | Pass and update a two-field value through a function | Struct layout and value return |
| `float_reduction` | Convert integers to `f64` and add exact half steps | Floating-point arithmetic and cast |
| `integer_parse_core` | Parse a prepared decimal buffer 32 times per batch | Composed control, branches, arithmetic, byte access |
| `protocol_dispatch` | Call a protocol method through a generic helper | Static specialization against a Rust trait |
| `string_clone` | Clone an owned string, read a byte, and release it | String ownership and cleanup; Rust `String` pair |
| `c_abi_call` | Call the same observable C shim from each language | C ABI call boundary; the shim is compiled with Clang |
| `c_abi_callback` | Call a language callback through the same C shim | C ABI callback boundary |
| `c_owned_roundtrip` | Allocate a C-owned handle, read it, and free it | Raw C handle transfer; leak check is outside timing |

These rows cover distinct feature mechanisms, but many still use small loops.
They are a starting set for finding generated-code costs. The composed parser
adds a normal loop with branches and byte conversion; more application shapes
are still needed. The optional `map_lookup` probe can be run with
`--case map_lookup`. It is excluded from the default suite and has no parity
ratio: Cyna's current public `Map` searches slots linearly, while Rust's
`HashMap` uses hashing. Run `--case map_linear_control` for a Rust linear-search
control over the same keys, then `--case dense_linear_lookup` for a Cyna dense
entry scan. The three cases help separate algorithm and public collection costs.
See the Cyna engineering gap ledger, LG-112.

`checked_arithmetic` carries a note in its result. The loop is `(value + 17) %
1_000_003`. Cyna now checks the addition with `llvm.uadd.with.overflow`, and
the Rust control uses `checked_add`, so both sides carry an overflow branch.
The bundled clang 22.1.8 splits the constant division into a 32-bit magic
multiply plus a correction step, while the Rust control is built with rustc's
LLVM 23.1.1, which uses a shorter `umulh` form. A C control with the same
loop but no overflow check runs at about 2.85 ns/op, while the Rust control
runs at about 1.86. The latest Cyna run measured about 3.05 ns/op. The gap is
a toolchain-version difference, not a Cyna emitter problem; it closes when the
bundle moves to a newer LLVM. A staged 23.1.7 bundle measured 1.83 ns/op on
this case, and the rest of the suite stayed neutral within measurement noise,
so the upgrade is accepted for the next toolchain bundle. The 0.8.0 release
still uses LLVM 22 and keeps the note.

The C interop cases use shared C source but test distinct contracts. The handle
case checks for outstanding allocations after each timed batch. It does not
measure adoption of C storage into a Cyna owned container.
The parser case generates its two-million-line input before timing and changes
one input digit before each pass to keep every scan observable.

The seed file is read before timing. Each case carries its value from one batch
to the next, and the last value is checked after all batches. The lifecycle and
clone cases include allocation and cleanup inside the clock. Compare
`list_lifecycle` with `dense_lifecycle` to locate collection overhead, and
`dense_reserved` with `dense_lifecycle` to study growth. The clone controls
help locate nested cleanup and handoff costs. These differences are diagnostic:
an optimizer may transform a combined case differently from its control.
`bounds_scan` and
`dense_view_scan` prepare each buffer before starting the clock and time only
the scan. These are diagnostic cases,
not a general Cyna/Rust score. The suite still needs isolated allocation and
primitive cleanup cases, more failure-path checks, buffer-width
scaling, and allocation counts. A large
gap needs a profile before attributing it to a compiler or library layer.

## Whole-program timing

Run the paired pilot on macOS or Linux with Python 3.12+, `cyna`, and `rustc`:

```sh
python3 test/benchmarks/run.py --repetitions 15 --output test/benchmarks/results/local.json
```

The runner measures whole programs, including startup and shutdown. It builds
release executables, checks that both print the expected result, warms each
executable, then alternates their run order. It writes raw
times, build times, tool versions, and host details to JSON. Results under
`test/benchmarks/results/` are local measurements and are ignored by Git.

The suite currently has three pairs: `integer_hash` (wrapping arithmetic),
`integer_parse` (read and parse a generated decimal file), and `vector_growth`
(append and scan three million values). To run one pair, use
`--case integer_parse`. The runner generates the input file before building and
timing, and records its SHA-256 hash. These are early measurements, not an
overall language score or isolated operation timings. The full suite and
comparison rules are recorded in
the Cyna engineering repository under
`projects/cyna/docs/architecture/BENCHMARKS.md`.

### Compare two build variants

Use `--compare-project-a` and `--compare-project-b` to time two builds of an
equivalent project. The runner records cold and incremental build time, binary
size, wall time, and peak RSS. It alternates which variant builds and runs
first, so drift does not favor one side.

```sh
python3 test/benchmarks/run.py --cyna "$PWD/zig-out/bin/cyna" \
  --compare-project-a /tmp/tensor-ab/off/app --compare-label-a off \
  --compare-project-b /tmp/tensor-ab/auto/app --compare-label-b auto \
  --compare-clean-extra /tmp/tensor-ab/off/tensor \
  --compare-clean-extra /tmp/tensor-ab/auto/tensor \
  --compare-builds 3 --compare-incremental-builds 2 \
  --compare-touch src/main.cy \
  --repetitions 10 --warmups 3 --expected-stdout= \
  --output test/benchmarks/results/tensor-ab-local.json
```

`--compare-clean-extra` removes `.cyna-cache` and `build` from a dependency
root before each cold build. `--compare-touch` names a project-relative source
file that the runner appends a comment to and restores for incremental
measurement. Put `=` between an option and a value that starts with `--`.
Peak RSS uses `/usr/bin/time -l` on macOS and `/usr/bin/time -v` on Linux; the
field is null when that tool is unavailable.

To measure a compiler built from this checkout, pass its absolute path:

```sh
python3 test/benchmarks/run.py --cyna "$PWD/zig-out/bin/cyna" --case integer_parse
```

## SIMD and auto-vectorization comparison

The SIMD runner compares three builds of the same Cyna kernels:

- `scalar_novec` compiles scalar source with `-O3 -fno-vectorize
  -fno-slp-vectorize`.
- `scalar_auto` compiles the same scalar source with `-O3 -fvectorize
  -fslp-vectorize`.
- `vector` compiles explicit `std.simd` source with the same `-O3
  -fvectorize -fslp-vectorize` settings.

Build the compiler and runtime from this checkout, then run:

```sh
zig build
python3 test/benchmarks/run_simd.py
```

The runner emits LLVM IR from `test/benchmarks/simd/main.cy`, wraps the
kernels for an independent C timing driver, and compiles each variant with
the bundled Clang. It uses `-ffp-contract=off` and `-fno-fast-math` for all
variants so floating-point results and operation order stay comparable. The C
driver is compiled once without vectorization and is linked to each kernel
object separately, so only the Cyna kernel flags change.

The kernels cover an in-place `f32` scale, an in-place cubic `f32`
polynomial, and an in-place wrapping `u32` recurrence. The default length is
`1048573`, which is not a multiple of four, so the explicit SIMD kernels also
exercise their masked tail. Before timing, each variant must match an
independent scalar C reference bit for bit at lengths `0`, `1`, `3`, `4`, `5`,
`7`, `8`, `33`, `1027`, and the benchmark length. A 16-element guard before
and after the slice catches writes outside the slice.

Timing uses the monotonic clock and rotates the variant order each round. The
reported value is the median nanoseconds per element across rounds; buffer
setup and reset are outside the clock. The JSON report keeps every sample,
the compiler flags, tool versions, host details, and a count of vector
arithmetic instructions in each generated kernel. That instruction count
shows whether the automatic vectorizer actually transformed the scalar loop.
A low or zero count is reported rather than treated as a success. The runner
also checks that each explicit SIMD kernel produced vector arithmetic.

Results are written to `test/benchmarks/build/simd/results.json`, which is
ignored by Git. Use `--length`, `--repeats`, `--rounds`, and `--warmups` to
change the workload, and `--output` to save the report elsewhere. Pass
`--cyna`, `--clang`, or `--runtime` when the tools are not in their default
checkout paths. Compare measurements made on the same idle host; a short
batch or a different compiler version changes the result.

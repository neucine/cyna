# Continuous checks

The Cyna Buildkite pipeline runs a quick macOS check by default. Linux and
Windows quick checks are opt-in so an ordinary change does not need every
runner to be awake.

It also checks the Lean ownership proof independently of the compiler checks.
That job needs Lean's `lake` command on its macOS runner. The proof pins Lean
4.36.0 in `proofs/ownership/lean-toolchain`.

## Run the Linux or Windows check

On a pull request, add one of these labels:

- `ci:linux` runs the Linux quick check.
- `ci:windows` runs the Windows quick check.
- `ci:cross-platform` runs both.

Adding a label starts a Buildkite build for that pull request. The build uses
the pull request's current commit. While the label remains on the pull request,
later builds include the selected platform checks too. Remove the label to
return future builds to macOS only. Create the labels in the repository first
if they are not already available.

For a manual Buildkite build, set the `CYNA_FAST_PLATFORMS` environment
variable to `linux`, `windows`, or `linux,windows`. A plain build without this
variable and without one of the labels runs only the macOS check.

## What each quick check runs

The macOS and Linux jobs run `fast-check.sh`. They build the compiler, run the
repository checks, run `zig build test-fast`, and confirm the compiler version.
On Apple silicon macOS, the repository checks also run
`scripts/check_debugger.py`, which runs the build-contract suite, the hosted
debugger lanes (baseline, stepping, variables, composites, SIMD, optimized,
manifest relocation and attach), and the Node VS Code debug contract. On
other hosts that gate prints a skip reason. Release verification runs the same
debugger gate before recording the verified release.

The Windows job runs `windows-fast-check.ps1`. It prepares the pinned Windows
tools, builds the compiler, runs the native hosted `std` tests, and confirms
the compiler version.

Release branches use the full candidate checks instead of these quick checks.

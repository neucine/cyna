#!/usr/bin/env bash
# Build compiler-rt builtins for the freestanding targets in the current
# LLVM bundle. The archives are staged under dist/compiler-rt/llvm-<version>
# and copied into the distribution by publish_distribution.py.
set -euo pipefail

root="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$root"

bundle="$(python3 -c 'import re, pathlib; print(re.search(r"\.id = \"llvm\",\s*\.version = \"([^\"]+)\"", pathlib.Path("src/build/model.zig").read_text(), re.S).group(1))')"
dest="dist/compiler-rt/llvm-$bundle"

if [ -d "$dest" ]; then
  builtins_count="$(find "$dest" -name libclang_rt.builtins.a | wc -l | tr -d ' ')"
else
  builtins_count=0
fi
if [ "$builtins_count" -ge 6 ]; then
  echo "compiler-rt already present: $dest"
  exit 0
fi

for tool in cmake ninja clang llvm-ar llvm-ranlib; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    echo "missing tool for compiler-rt build: $tool" >&2
    exit 1
  fi
done

source_root="${CYNA_LLVM_PROJECT_SRC:-.zig-cache/llvm-project-$bundle}"
source_sentinel="$source_root/third-party/siphash/include/siphash/SipHash.h"
if [ ! -f "$source_sentinel" ]; then
  archive=".zig-cache/llvm-project-$bundle.src.tar.xz"
  url="https://github.com/llvm/llvm-project/releases/download/llvmorg-$bundle/llvm-project-$bundle.src.tar.xz"
  mkdir -p "$(dirname "$archive")" "$source_root"
  echo "downloading LLVM $bundle sources"
  curl --fail --location --retry 3 --silent --show-error "$url" -o "$archive.part"
  mv "$archive.part" "$archive"
  if [ -d "$source_root" ]; then
    find "$source_root" -depth -delete
  fi
  mkdir -p "$source_root"
  tar -xJf "$archive" -C "$source_root" --strip-components=1
fi

targets=(
  aarch64-none-elf
  x86_64-none-elf
  riscv64-none-elf
  riscv32-none-elf
  arm-none-eabi
)
target_args=()
for target in "${targets[@]}"; do
  target_args+=(--target "$target")
done

common_args=(
  --llvm-project "$source_root"
  --output-dir "$dest"
  --build-dir ".zig-cache/compiler-rt-$bundle"
  --clang "$(command -v clang)"
  --llvm-ar "$(command -v llvm-ar)"
  --llvm-ranlib "$(command -v llvm-ranlib)"
)

python3 scripts/build_compiler_rt_builtins.py "${common_args[@]}" \
  --target-flags arm-none-eabi=-march=armv7-a \
  "${target_args[@]}"

python3 scripts/build_compiler_rt_builtins.py "${common_args[@]}" \
  --build-target arm-none-eabi \
  --target thumbv7em-none-eabi \
  --target-flags thumbv7em-none-eabi=-mcpu=cortex-m4

echo "built compiler-rt: $dest"

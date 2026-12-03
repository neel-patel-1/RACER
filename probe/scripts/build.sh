#!/usr/bin/env bash
# Builds one configuration into probe/build/<name>.
#   scripts/build.sh 200    probe about every 200 IR instructions
#   scripts/build.sh 0      probe every loop iteration
#   scripts/build.sh off    no probes (baseline)
# Then runs the pass tests, and writes build-info.txt in the build directory:
# the RACER and third-party commits, the compiler and the preempt_bench sha256.
set -euo pipefail
interval=${1:?usage: build.sh <interval|off>}
probe_dir=$(cd "$(dirname "$0")/.." && pwd)
if [ "$interval" = off ]; then
  build_dir="$probe_dir/build/off"
else
  build_dir="$probe_dir/build/interval-$interval"
fi

# clang picks the newest GCC directory even when it has no libstdc++ (on these
# hosts GCC 14 has none); give it the newest one that does.
newest_gcc_with_libstdcxx=$(ls -d /usr/lib/gcc/x86_64-linux-gnu/*/ |
  while read -r gcc_dir; do
    [ -e "$gcc_dir/libstdc++.so" ] && echo "${gcc_dir%/}"
  done | sort -V | tail -1)
host_flags="--gcc-install-dir=$newest_gcc_with_libstdcxx"

cmake -S "$probe_dir" -B "$build_dir" -G Ninja \
  -DCMAKE_C_COMPILER=clang-17 -DCMAKE_CXX_COMPILER=clang++-17 \
  -DCMAKE_C_FLAGS="$host_flags" -DCMAKE_CXX_FLAGS="$host_flags" \
  -DRACER_PROBE_INTERVAL="$interval"
cmake --build "$build_dir"
ctest --test-dir "$build_dir" --output-on-failure

racer_dir=$(cd "$probe_dir/.." && pwd)
{
  echo "probe interval: $interval"
  echo "RACER commit: $(git -C "$racer_dir" rev-parse HEAD)"
  echo "RACER tracked files changed since the commit: $(git -C "$racer_dir" status --porcelain --untracked-files=no | wc -l)"
  git -C "$racer_dir" submodule status third-party/protobuf third-party/ipp-crypto | sed 's/^ */third-party commit: /'
  echo "compiler: $(clang++-17 --version | head -1)"
  echo "built on: $(hostname), $(date --iso-8601=seconds)"
  echo "preempt_bench sha256: $(sha256sum < "$build_dir/workloads/preempt_bench" | cut -d' ' -f1)"
} > "$build_dir/build-info.txt"

#!/usr/bin/env bash
# Runs preempt_bench of each built configuration (probe/build/off and
# probe/build/interval-*) and writes one CSV for each mode:
#   overhead.csv      OVERHEAD_SWEEPS sweeps over the builds (default 10), one
#                     after the other, so that a slow period of the host falls
#                     on all builds; parse.py takes the median of the sweeps
#   latency.csv       one sweep over the builds; samples-<build>.csv holds
#                     each run of the build
#   signal-floor.csv  one run; the floor does not depend on the probes
#   environment.txt   the host, the clock of the filler CPU, the command, and
#                     the sha256 and build-info.txt of each build
# Build the configurations with probe/scripts/build.sh first. From the root of
# the repo:
#   scripts/fig6/run.sh logs/fig6/2026-11-15 --size 65536 --cpu 2 --accelerator-cpu 4
#   scripts/fig6/parse.py logs/fig6/2026-11-15
# OVERHEAD_ONLY=1 writes only overhead.csv and environment.txt.
# The arguments after the output directory go to every preempt_bench run.
# The filler and accelerator CPUs must be idle: on a loaded host the OS takes
# the accelerator CPU away and late_completions in latency.csv goes up.
# The clock of the filler CPU and of its hyperthread sibling must be fixed:
# with a governor such as ondemand, the clock and so the runtime change from
# process to process. For example, for the filler CPU 2 and its sibling 74:
#   sudo cpupower -c 2,74 frequency-set -g userspace
#   sudo cpupower -c 2,74 frequency-set -f 2200MHz
set -euo pipefail
output_dir=${1:?usage: scripts/fig6/run.sh <output dir> [preempt_bench options]}
shift
overhead_sweeps=${OVERHEAD_SWEEPS:-10}
overhead_only=${OVERHEAD_ONLY:-0}
probe_dir=$(cd "$(dirname "$0")/../../probe" && pwd)

# The CPUs of a sysfs CPU list such as "2,74" or "0-3", one a line.
expand_cpu_list() {
  local part
  for part in ${1//,/ }; do
    if [[ $part == *-* ]]; then seq "${part%-*}" "${part#*-}"; else echo "$part"; fi
  done
}

filler_cpu=2
preempt_bench_options=("$@")
for index in "${!preempt_bench_options[@]}"; do
  [ "${preempt_bench_options[$index]}" = --cpu ] && filler_cpu=${preempt_bench_options[$((index + 1))]}
done
filler_core_cpu_list=$(cat "/sys/devices/system/cpu/cpu$filler_cpu/topology/thread_siblings_list")
for cpu in $(expand_cpu_list "$filler_core_cpu_list"); do
  frequency_dir=/sys/devices/system/cpu/cpu$cpu/cpufreq
  governor=$(cat "$frequency_dir/scaling_governor")
  if [ "$governor" != userspace ] &&
     [ "$(cat "$frequency_dir/scaling_min_freq")" != "$(cat "$frequency_dir/scaling_max_freq")" ]; then
    echo "the clock of CPU $cpu is not fixed (governor $governor); fix the clock of CPUs $filler_core_cpu_list, for example:" >&2
    echo "  sudo cpupower -c $filler_core_cpu_list frequency-set -g userspace" >&2
    echo "  sudo cpupower -c $filler_core_cpu_list frequency-set -f 2200MHz" >&2
    exit 1
  fi
done
mkdir -p "$output_dir"

benches=()
for build_dir in "$probe_dir"/build/off "$probe_dir"/build/interval-*; do
  [ -x "$build_dir/workloads/preempt_bench" ] && benches+=("$build_dir/workloads/preempt_bench")
done
if [ ${#benches[@]} -eq 0 ]; then
  echo "no built preempt_bench under $probe_dir/build; run probe/scripts/build.sh first" >&2
  exit 1
fi

{
  echo "date: $(date --iso-8601=seconds)"
  echo "host: $(hostname)"
  echo "cpu model: $(lscpu | sed -n 's/^Model name: *//p')"
  echo "kernel: $(uname -r)"
  echo "command: OVERHEAD_SWEEPS=$overhead_sweeps OVERHEAD_ONLY=$overhead_only $0 $output_dir $*"
  echo "scheduling policy: $(chrt -p $$ | sed -n 's/.*scheduling policy: *//p')"
  for cpu in $(expand_cpu_list "$filler_core_cpu_list"); do
    frequency_dir=/sys/devices/system/cpu/cpu$cpu/cpufreq
    echo "cpu $cpu clock: governor $(cat "$frequency_dir/scaling_governor")," \
      "set speed $(cat "$frequency_dir/scaling_setspeed") kHz," \
      "min $(cat "$frequency_dir/scaling_min_freq") kHz, max $(cat "$frequency_dir/scaling_max_freq") kHz"
  done
  for bench in "${benches[@]}"; do
    build_dir=$(dirname "$(dirname "$bench")")
    echo
    echo "build $(basename "$build_dir"):"
    echo "preempt_bench run: $bench"
    echo "preempt_bench run sha256: $(sha256sum < "$bench" | cut -d' ' -f1)"
    cat "$build_dir/build-info.txt" 2>/dev/null || echo "no build-info.txt"
  done
} > "$output_dir/environment.txt"

# Runs each bench in the mode once, with one CSV header in all.
sweep() {
  local mode=$1 print_header=$2
  shift 2
  for bench in "${benches[@]}"; do
    header_option=()
    [ "$print_header" = no ] && header_option=(--no-header)
    echo "$mode: $bench" >&2
    "$bench" --mode "$mode" "${header_option[@]}" "$@"
    print_header=no
  done
}

for sweep_number in $(seq 1 "$overhead_sweeps"); do
  print_header=no
  [ "$sweep_number" -eq 1 ] && print_header=yes
  sweep overhead $print_header "$@"
done > "$output_dir/overhead.csv"
if [ "$overhead_only" = 1 ]; then
  echo "wrote overhead.csv and environment.txt in $output_dir" >&2
  exit 0
fi
print_header=yes
for bench in "${benches[@]}"; do
  build_name=$(basename "$(dirname "$(dirname "$bench")")")
  header_option=()
  [ $print_header = no ] && header_option=(--no-header)
  echo "latency: $bench" >&2
  "$bench" --mode latency "${header_option[@]}" --samples "$output_dir/samples-$build_name.csv" "$@"
  print_header=no
done > "$output_dir/latency.csv"
"${benches[0]}" --mode signal-floor "$@" > "$output_dir/signal-floor.csv"
echo "wrote overhead.csv, latency.csv and signal-floor.csv in $output_dir" >&2

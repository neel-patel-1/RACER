### Fig 6 Response Time of Yield Normalized to Preempt

Fig. 6 compares the Yield and Preempt modes of execution. Preempt needs probe
points: the compiler puts them into the filler function, so that a completed
offload can stop the filler. The scripts that measured the bars of Fig. 6 are
not in this repo.

The scripts in this directory test the probe points that Preempt uses. They
run `preempt_bench` (`probe/workloads/`) with each filler library built
without probe points (`off`) and with probe points (`interval-0`,
`interval-200`), and measure:

* overhead: how much the probe points slow each filler
* latency: the time from the completion of the offload to the probe point
  that sees it (detect), and from that probe point to the scheduler (switch)
* signal floor: the least detect time, with no filler

```sh
# from root of repo; the builds need clang-17 and LLVM 17 (see probe/README.md)
probe/scripts/build.sh off
probe/scripts/build.sh 0
probe/scripts/build.sh 200
# fix the clock of the filler core first (run.sh stops if it is not fixed)
sudo cpupower -c 2,74 frequency-set -g userspace
sudo cpupower -c 2,74 frequency-set -f 2200MHz
scripts/fig6/run.sh logs/fig6/today --size 65536 --cpu 2 --accelerator-cpu 4
scripts/fig6/parse.py logs/fig6/today
```

* `run.sh` runs each build in each mode and writes `overhead.csv`,
  `latency.csv`, `samples-<build>.csv`, `signal-floor.csv` and
  `environment.txt` in the output directory. With `OVERHEAD_ONLY=1` it writes
  only `overhead.csv` and `environment.txt`. `OVERHEAD_SWEEPS` sets the number
  of overhead sweeps (default 10).
* `parse.py` prints the overhead table and the latency table in Markdown.
* `probe/README.md` gives the tables, the commands of the published overhead
  run (section Regenerate the overhead table) and what the results show
  (sections Overhead and Latency).

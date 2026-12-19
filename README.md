# RACER: Avoiding End-to-End Slowdowns in Accelerated Chip Multi-Processors

Below are instructions to build all dependencies and configure INTEL(R) XEON(R) PLATINUM 8571N running Ubuntu 24.04 to run RACER

* Build idxd-config
```sh
./build_all.sh
```

* Configure IAA && DSA
```sh
sudo python3 scripts/accel_conf.py --load=scripts/confs/idxd-2n8d64e8w128s-s-n1-n2.conf
```

* Add hugepages
```sh
echo 10 | sudo tee /sys/devices/system/node/node0/hugepages/hugepages-1048576kB/nr_hugepages
### on every node -- e.g., node 2 if doing CXL tests
echo 10 | sudo tee /sys/devices/system/node/node2/hugepages/hugepages-1048576kB/nr_hugepages
```

`scripts/fig*` directories reproduce the figures from [RACER: Avoiding End-to-End Slowdowns in Accelerated Chip Multi-Processors]()

`scripts/fig6` does not reproduce Fig. 6. It measures the cost and the latency of the probe points that the Preempt mode of Fig. 6 uses. See `scripts/fig6/README.md`.

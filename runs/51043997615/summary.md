# iOS CI — run 51043997615 (#86) — **cancelled**

- commit `36124f903e2019dcb8bba825f962e4cfc244f091` on `ci/ios-sim-probe` (push)
- https://github.com/ninmiao/OrangeBrain-Input-AI-Assistance/actions/runs/51043997615

| job | conclusion | duration |
| --- | --- | --- |
| rime-data | success | 0m26s |
| probe-settle | cancelled | 25m46s |
| probe-trim | success | 24m42s |
| probe-live | success | 14m54s |
| probe-baseline | success | 18m16s |

#### probe baseline: 0 of 3 failed
- 0s variant baseline, 3 cores, 7 GB
- 0s boot
- 173s booted
- 251s installed
- 257s shutdown
- 262s boot
- 328s booted
- 329s test 1 starts
- 462s test 1 ends: exit 0, 133 s in all, passed (52.072 seconds)
- 462s shutdown
- 483s boot
- 542s booted
- 542s test 2 starts
- 732s test 2 ends: exit 0, 190 s in all, passed (59.133 seconds)
- 732s shutdown
- 741s boot
- 794s booted
- 794s test 3 starts
- 918s test 3 ends: exit 0, 124 s in all, passed (41.474 seconds)

#### probe live: 0 of 3 failed
- 0s variant live, 3 cores, 7 GB
- 0s boot
- 115s booted
- 194s installed
- 435s still busy after 240 s
- 443s keyboards listed without a reboot
- 443s test 1 starts
- 572s test 1 ends: exit 0, 129 s in all, passed (83.141 seconds)
- 577s keyboards listed without a reboot
- 577s test 2 starts
- 660s test 2 ends: exit 0, 83 s in all, passed (39.184 seconds)
- 668s keyboards listed without a reboot
- 668s test 3 starts
- 746s test 3 ends: exit 0, 78 s in all, passed (36.524 seconds)

#### probe trim: 0 of 3 failed
- 0s variant trim, 3 cores, 7 GB
- 0s boot
- 121s booted
- 199s installed
- 379s trimmed
- 379s shutdown
- 385s boot
- 448s booted
- 689s still busy after 240 s
- 689s test 1 starts
- 829s test 1 ends: exit 0, 140 s in all, passed (76.442 seconds)
- 830s shutdown
- 835s boot
- 898s booted
- 959s quiet
- 959s test 2 starts
- 1070s test 2 ends: exit 0, 111 s in all, passed (47.465 seconds)
- 1070s shutdown
- 1075s boot
- 1118s booted
- 1245s quiet
- 1245s test 3 starts
- 1341s test 3 ends: exit 0, 96 s in all, passed (41.210 seconds)

#### rime-data
- cache hit: true
- compiled with librime 1.17.0, 13 files, 114.4 MiB; dictionary wanxiang v18.1.13
  - 57.85 MiB build/rime_ice.table.bin
  - 55.99 MiB build/orangecell_wanxiang_d_2a94c48aa51e.table.bin
  - 0.26 MiB build/orangecell_wanxiang_d_2a94c48aa51e.reverse.bin
  - 0.17 MiB build/orangecell_wanxiang_d_2a94c48aa51e.prism.bin
  - 0.05 MiB build/rime_ice.reverse.bin
  - 0.02 MiB build/rime_ice.prism.bin
  - 0.01 MiB build/orangecell_wanxiang_lts_exact.schema.yaml
  - 0.01 MiB build/orangecell_wanxiang_lts.schema.yaml
- bundle size: 127M	ios/.rime-data/rime-shared

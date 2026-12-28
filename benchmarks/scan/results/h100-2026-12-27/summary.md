# Scan / segmented-reduction benchmark -- nvidia

Median kernel time in microseconds (lower is better).  Crisp: the best over strategies and group counts,
named `variant@groups`.  Every number is from an output that matched the host reference byte for byte.

## N = 2^20

| workload | dist | Crisp best | Crisp `:auto` | CUB | torch | torch_scatter |
|---|---|---|---|---|---|---|
| scan_f32 | - | 22.8 (scan_f@1056) | 22.8 | 12.5 | 19.4 | n/a |
| scan_u32_excl | - | 22.7 (scan_ux@1056) | 22.7 | 12.6 | 25.5 | n/a |
| seg_csr | giant | 380.5 (seg_workgroup@2112) | 1287.1 | 175.4 | 166.1 | 6260.0 |
| seg_csr | powerlaw | 42.9 (seg_workgroup@2112) | 171.6 | 18.8 | 26.7 | 653.8 |
| seg_csr | uniform1 | 10.2 (seg_thread@528) | 10.7 | 1032.1 | 915.2 | 92.7 |
| seg_csr | uniform1000 | 8.0 (seg_warp@132) | 8.2 | 8.0 | 22.7 | 81.6 |
| seg_csr | uniform32 | 14.7 (seg_thread@132) | 15.6 | 38.0 | 45.2 | 20.2 |
| seg_flags | giant | 20.3 (flags@264) | 20.3 | 12.9 | 937.2 | 52.3 |
| seg_flags | powerlaw | 19.8 (flags@264) | 19.8 | 12.6 | 214.8 | 32.9 |
| seg_flags | uniform1 | 25.8 (flags@528) | 25.8 | 14.9 | 21.2 | 32.6 |
| seg_flags | uniform1000 | 19.2 (flags@264) | 19.2 | 12.8 | 214.0 | 33.2 |
| seg_flags | uniform32 | 19.3 (flags@264) | 19.3 | 12.8 | 40.5 | 32.4 |

## N = 2^24

| workload | dist | Crisp best | Crisp `:auto` | CUB | torch | torch_scatter |
|---|---|---|---|---|---|---|
| scan_f32 | - | 415.6 (scan_f@2112) | 415.6 | 66.5 | 76.4 | n/a |
| scan_u32_excl | - | 402.3 (scan_ux@2112) | 402.3 | 66.6 | 148.1 | n/a |
| seg_csr | giant | 10121.0 (seg_workgroup@2112) | 35557.9 | 4753.8 | 3506.6 | 206887.7 |
| seg_csr | powerlaw | 345.8 (seg_workgroup@2112) | 393.3 | 213.5 | 172.5 | 1393.5 |
| seg_csr | uniform1 | 100.0 (seg_thread@1056) | 121.8 | 24082.5 | 19136.3 | 1345.7 |
| seg_csr | uniform1000 | 36.1 (seg_warp@1056) | 39.2 | 52.2 | 54.1 | 83.6 |
| seg_csr | uniform32 | 76.0 (seg_thread@1056) | 108.7 | 771.8 | 612.0 | 106.3 |
| seg_flags | giant | 210.5 (flags@2112) | 210.5 | 87.8 | 14840.2 | 574.8 |
| seg_flags | powerlaw | 177.1 (flags@1056) | 177.1 | 81.3 | 734.6 | 220.5 |
| seg_flags | uniform1 | 450.4 (flags@2112) | 450.4 | 127.5 | 193.5 | 256.6 |
| seg_flags | uniform1000 | 174.5 (flags@1056) | 174.5 | 79.2 | 651.6 | 219.8 |
| seg_flags | uniform32 | 184.7 (flags@1056) | 184.7 | 88.3 | 309.2 | 218.7 |


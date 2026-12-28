# Scan / segmented-reduction benchmark -- intel

Median kernel time in microseconds (lower is better).  Crisp: the best over strategies and group counts,
named `variant@groups`.  Every number is from an output that matched the host reference byte for byte.

## N = 2^20

| workload | dist | Crisp best | Crisp `:auto` | CUB | torch | torch_scatter |
|---|---|---|---|---|---|---|
| scan_f32 | - | 46.9 (scan_f@128) | 46.9 | n/a | n/a | n/a |
| scan_u32_excl | - | 46.9 (scan_ux@256) | 46.9 | n/a | n/a | n/a |
| seg_csr | giant | 3540.7 (seg_warp@1024) | 3542.7 | n/a | n/a | n/a |
| seg_csr | powerlaw | 248.5 (seg_workgroup@1024) | 382.1 | n/a | n/a | n/a |
| seg_csr | uniform1 | 21.2 (seg_thread@512) | 24.9 | n/a | n/a | n/a |
| seg_csr | uniform1000 | 13.5 (seg_warp@128) | 13.8 | n/a | n/a | n/a |
| seg_csr | uniform32 | 6.2 (seg_thread@64) | 32.1 | n/a | n/a | n/a |
| seg_flags | giant | 41.1 (flags@128) | 41.1 | n/a | n/a | n/a |
| seg_flags | powerlaw | 39.6 (flags@128) | 39.6 | n/a | n/a | n/a |
| seg_flags | uniform1 | 49.1 (flags@256) | 49.1 | n/a | n/a | n/a |
| seg_flags | uniform1000 | 37.9 (flags@128) | 37.9 | n/a | n/a | n/a |
| seg_flags | uniform32 | 37.9 (flags@128) | 37.9 | n/a | n/a | n/a |

## N = 2^24

| workload | dist | Crisp best | Crisp `:auto` | CUB | torch | torch_scatter |
|---|---|---|---|---|---|---|
| scan_f32 | - | 680.1 (scan_f@1024) | 680.1 | n/a | n/a | n/a |
| scan_u32_excl | - | 631.9 (scan_ux@1024) | 631.9 | n/a | n/a | n/a |
| seg_csr | giant | 80688.0 (seg_workgroup@1024) | 86995.0 | n/a | n/a | n/a |
| seg_csr | powerlaw | 699.3 (seg_warp@1024) | 743.5 | n/a | n/a | n/a |
| seg_csr | uniform1 | 637.8 (seg_auto@1024) | 637.8 | n/a | n/a | n/a |
| seg_csr | uniform1000 | 195.4 (seg_thread@1024) | 198.8 | n/a | n/a | n/a |
| seg_csr | uniform32 | 169.6 (seg_thread@1024) | 488.4 | n/a | n/a | n/a |
| seg_flags | giant | 810.5 (flags@1024) | 810.5 | n/a | n/a | n/a |
| seg_flags | powerlaw | 731.5 (flags@1024) | 731.5 | n/a | n/a | n/a |
| seg_flags | uniform1 | 852.6 (flags@1024) | 852.6 | n/a | n/a | n/a |
| seg_flags | uniform1000 | 822.1 (flags@1024) | 822.1 | n/a | n/a | n/a |
| seg_flags | uniform32 | 755.9 (flags@1024) | 755.9 | n/a | n/a | n/a |


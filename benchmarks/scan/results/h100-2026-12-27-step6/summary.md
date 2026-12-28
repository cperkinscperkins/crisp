# Scan / segmented-reduction benchmark -- nvidia

Median kernel time in microseconds (lower is better).  Crisp: the best over strategies and group counts,
named `variant@groups`.  Every number is from an output that matched the host reference byte for byte.

## N = 2^19

| workload | dist | Crisp best | Crisp `:auto` | CUB | torch | torch_scatter |
|---|---|---|---|---|---|---|
| scan_f32 | - | 17.4 (scan_f@132) | 17.4 | 11.7 | 16.0 | n/a |
| scan_lnz_excl | - | 18.8 (scan_lnz@264) | n/a | n/a | n/a | n/a |
| scan_lnz_rev | - | 19.6 (scan_lnzr@132) | n/a | n/a | n/a | n/a |
| scan_u32_excl | - | 17.6 (scan_ux@132) | 17.6 | 11.6 | 20.4 | n/a |
| seg_csr | giant | 38.1 (seg_flat@264) | 1261.6 | 167.9 | 157.3 | 5972.2 |
| seg_csr | powerlaw | 35.1 (seg_flat@264) | 174.7 | 18.4 | 24.0 | 646.3 |
| seg_csr | uniform1 | 12.0 (seg_thread@528) | 12.2 | 977.3 | 875.8 | 87.2 |
| seg_csr | uniform1000 | 8.0 (seg_warp@132) | 8.1 | 7.4 | 18.0 | 80.2 |
| seg_csr | uniform128 | 6.9 (seg_warp@528) | 7.1 | 13.2 | 21.0 | 26.8 |
| seg_csr | uniform256 | 6.7 (seg_warp@528) | 6.8 | 9.7 | 18.5 | 43.3 |
| seg_csr | uniform32 | 14.7 (seg_thread@132) | 15.3 | 36.0 | 41.2 | 18.6 |
| seg_flags | giant | 20.2 (flags@264) | 20.2 | 12.1 | 892.1 | 47.4 |
| seg_flags | powerlaw | 20.0 (flags@264) | 20.0 | 12.1 | 256.7 | 28.9 |
| seg_flags | uniform1 | 26.1 (flags@528) | 26.1 | 13.9 | 17.5 | 29.1 |
| seg_flags | uniform1000 | 19.2 (flags@264) | 19.2 | 12.0 | 191.6 | 28.7 |
| seg_flags | uniform128 | 19.3 (flags@264) | 19.3 | 12.1 | 62.4 | 28.0 |
| seg_flags | uniform256 | 19.3 (flags@264) | 19.3 | 12.0 | 90.1 | 28.2 |
| seg_flags | uniform32 | 19.3 (flags@264) | 19.3 | 12.0 | 36.5 | 28.1 |
| seg_flags_lnz | giant | 20.4 (flags_lnz@264) | n/a | n/a | n/a | n/a |
| seg_flags_lnz | powerlaw | 20.0 (flags_lnz@264) | n/a | n/a | n/a | n/a |
| seg_flags_lnz | uniform1 | 26.3 (flags_lnz@264) | n/a | n/a | n/a | n/a |
| seg_flags_lnz | uniform1000 | 19.4 (flags_lnz@264) | n/a | n/a | n/a | n/a |
| seg_flags_lnz | uniform128 | 19.6 (flags_lnz@264) | n/a | n/a | n/a | n/a |
| seg_flags_lnz | uniform256 | 19.3 (flags_lnz@264) | n/a | n/a | n/a | n/a |
| seg_flags_lnz | uniform32 | 19.5 (flags_lnz@264) | n/a | n/a | n/a | n/a |
| seg_flags_offs | giant | 17.0 (flags_offs@264) | n/a | n/a | n/a | n/a |
| seg_flags_offs | powerlaw | 16.3 (flags_offs@264) | n/a | n/a | n/a | n/a |
| seg_flags_offs | uniform1 | 23.8 (flags_offs@264) | n/a | n/a | n/a | n/a |
| seg_flags_offs | uniform1000 | 16.1 (flags_offs@264) | n/a | n/a | n/a | n/a |
| seg_flags_offs | uniform128 | 16.0 (flags_offs@264) | n/a | n/a | n/a | n/a |
| seg_flags_offs | uniform256 | 16.0 (flags_offs@264) | n/a | n/a | n/a | n/a |
| seg_flags_offs | uniform32 | 16.0 (flags_offs@264) | n/a | n/a | n/a | n/a |

## N = 2^20

| workload | dist | Crisp best | Crisp `:auto` | CUB | torch | torch_scatter |
|---|---|---|---|---|---|---|
| scan_f32 | - | 22.0 (scan_f@132) | 22.0 | 11.8 | 15.6 | n/a |
| scan_lnz_excl | - | 23.1 (scan_lnz@132) | n/a | n/a | n/a | n/a |
| scan_lnz_rev | - | 23.8 (scan_lnzr@132) | n/a | n/a | n/a | n/a |
| scan_u32_excl | - | 21.8 (scan_ux@132) | 21.8 | 11.9 | 19.9 | n/a |
| seg_csr | giant | 38.0 (seg_flat@264) | 1301.2 | 175.8 | 164.0 | 6207.5 |
| seg_csr | powerlaw | 35.2 (seg_flat@264) | 173.6 | 18.6 | 23.9 | 633.9 |
| seg_csr | uniform1 | 14.7 (seg_auto@264) | 14.7 | 1036.6 | 926.6 | 91.0 |
| seg_csr | uniform1000 | 8.0 (seg_warp@132) | 8.1 | 7.6 | 17.9 | 79.9 |
| seg_csr | uniform128 | 7.0 (seg_warp@528) | 7.0 | 13.6 | 21.1 | 26.8 |
| seg_csr | uniform256 | 6.8 (seg_warp@528) | 6.9 | 9.6 | 18.3 | 43.5 |
| seg_csr | uniform32 | 14.7 (seg_thread@132) | 15.5 | 37.8 | 42.2 | 18.6 |
| seg_flags | giant | 20.3 (flags@264) | 20.3 | 12.5 | 935.1 | 48.9 |
| seg_flags | powerlaw | 19.9 (flags@264) | 19.9 | 12.2 | 249.2 | 29.2 |
| seg_flags | uniform1 | 26.5 (flags@132) | 26.5 | 14.1 | 17.4 | 29.8 |
| seg_flags | uniform1000 | 19.1 (flags@264) | 19.1 | 12.2 | 248.2 | 29.6 |
| seg_flags | uniform128 | 19.2 (flags@264) | 19.2 | 12.1 | 59.5 | 28.8 |
| seg_flags | uniform256 | 19.4 (flags@264) | 19.4 | 12.4 | 91.7 | 28.8 |
| seg_flags | uniform32 | 19.2 (flags@264) | 19.2 | 12.3 | 38.7 | 28.8 |
| seg_flags_lnz | giant | 20.4 (flags_lnz@264) | n/a | n/a | n/a | n/a |
| seg_flags_lnz | powerlaw | 20.0 (flags_lnz@264) | n/a | n/a | n/a | n/a |
| seg_flags_lnz | uniform1 | 26.6 (flags_lnz@132) | n/a | n/a | n/a | n/a |
| seg_flags_lnz | uniform1000 | 19.4 (flags_lnz@264) | n/a | n/a | n/a | n/a |
| seg_flags_lnz | uniform128 | 19.4 (flags_lnz@264) | n/a | n/a | n/a | n/a |
| seg_flags_lnz | uniform256 | 19.5 (flags_lnz@264) | n/a | n/a | n/a | n/a |
| seg_flags_lnz | uniform32 | 19.5 (flags_lnz@264) | n/a | n/a | n/a | n/a |
| seg_flags_offs | giant | 16.9 (flags_offs@264) | n/a | n/a | n/a | n/a |
| seg_flags_offs | powerlaw | 16.4 (flags_offs@264) | n/a | n/a | n/a | n/a |
| seg_flags_offs | uniform1 | 24.5 (flags_offs@528) | n/a | n/a | n/a | n/a |
| seg_flags_offs | uniform1000 | 16.0 (flags_offs@264) | n/a | n/a | n/a | n/a |
| seg_flags_offs | uniform128 | 16.1 (flags_offs@264) | n/a | n/a | n/a | n/a |
| seg_flags_offs | uniform256 | 16.0 (flags_offs@264) | n/a | n/a | n/a | n/a |
| seg_flags_offs | uniform32 | 16.1 (flags_offs@264) | n/a | n/a | n/a | n/a |

## N = 2^24

| workload | dist | Crisp best | Crisp `:auto` | CUB | torch | torch_scatter |
|---|---|---|---|---|---|---|
| scan_f32 | - | 90.8 (scan_f@2112) | 90.8 | 65.3 | 75.8 | n/a |
| scan_lnz_excl | - | 95.1 (scan_lnz@2112) | n/a | n/a | n/a | n/a |
| scan_lnz_rev | - | 97.5 (scan_lnzr@2112) | n/a | n/a | n/a | n/a |
| scan_u32_excl | - | 91.6 (scan_ux@2112) | 91.6 | 65.3 | 149.3 | n/a |
| seg_csr | giant | 194.7 (seg_flat@264) | 35521.7 | 4763.0 | 3513.9 | 207742.5 |
| seg_csr | powerlaw | 256.5 (seg_flat@264) | 393.8 | 214.3 | 170.3 | 1393.2 |
| seg_csr | uniform1 | 98.4 (seg_thread@1056) | 120.7 | 24160.7 | 19198.2 | 1344.5 |
| seg_csr | uniform1000 | 34.6 (seg_warp@1056) | 36.7 | 51.8 | 50.4 | 82.1 |
| seg_csr | uniform128 | 32.7 (seg_warp@1056) | 37.3 | 200.3 | 164.9 | 111.4 |
| seg_csr | uniform256 | 33.3 (seg_warp@2112) | 36.0 | 103.9 | 89.1 | 110.5 |
| seg_csr | uniform32 | 75.9 (seg_thread@2112) | 109.8 | 774.2 | 610.7 | 105.3 |
| seg_flags | giant | 110.6 (flags@1056) | 110.6 | 88.3 | 14848.2 | 573.2 |
| seg_flags | powerlaw | 97.6 (flags@1056) | 97.6 | 80.3 | 706.9 | 219.0 |
| seg_flags | uniform1 | 218.4 (flags@2112) | 218.4 | 126.7 | 190.2 | 256.0 |
| seg_flags | uniform1000 | 95.5 (flags@1056) | 95.5 | 78.4 | 668.8 | 217.7 |
| seg_flags | uniform128 | 97.0 (flags@528) | 97.0 | 80.4 | 359.6 | 216.2 |
| seg_flags | uniform256 | 96.8 (flags@1056) | 96.8 | 79.3 | 402.9 | 216.1 |
| seg_flags | uniform32 | 97.9 (flags@1056) | 97.9 | 86.5 | 311.8 | 216.8 |
| seg_flags_lnz | giant | 127.0 (flags_lnz@1056) | n/a | n/a | n/a | n/a |
| seg_flags_lnz | powerlaw | 113.6 (flags_lnz@1056) | n/a | n/a | n/a | n/a |
| seg_flags_lnz | uniform1 | 225.3 (flags_lnz@2112) | n/a | n/a | n/a | n/a |
| seg_flags_lnz | uniform1000 | 110.3 (flags_lnz@1056) | n/a | n/a | n/a | n/a |
| seg_flags_lnz | uniform128 | 111.6 (flags_lnz@1056) | n/a | n/a | n/a | n/a |
| seg_flags_lnz | uniform256 | 111.3 (flags_lnz@1056) | n/a | n/a | n/a | n/a |
| seg_flags_lnz | uniform32 | 112.2 (flags_lnz@1056) | n/a | n/a | n/a | n/a |
| seg_flags_offs | giant | 70.5 (flags_offs@1056) | n/a | n/a | n/a | n/a |
| seg_flags_offs | powerlaw | 54.4 (flags_offs@528) | n/a | n/a | n/a | n/a |
| seg_flags_offs | uniform1 | 197.5 (flags_offs@2112) | n/a | n/a | n/a | n/a |
| seg_flags_offs | uniform1000 | 52.7 (flags_offs@528) | n/a | n/a | n/a | n/a |
| seg_flags_offs | uniform128 | 53.3 (flags_offs@528) | n/a | n/a | n/a | n/a |
| seg_flags_offs | uniform256 | 53.2 (flags_offs@528) | n/a | n/a | n/a | n/a |
| seg_flags_offs | uniform32 | 53.8 (flags_offs@528) | n/a | n/a | n/a | n/a |


# Scan / segmented-reduction benchmark -- nvidia

Median kernel time in microseconds (lower is better).  Crisp: the best over strategies and group counts,
named `variant@groups`.  Every number is from an output that matched the host reference byte for byte.

## N = 2^19

| workload | dist | Crisp best | Crisp `:auto` | CUB | torch | torch_scatter |
|---|---|---|---|---|---|---|
| scan_f32 | - | 16.6 (scan_f@132) | 16.6 | 12.1 | 16.0 | n/a |
| scan_lnz_excl | - | 17.8 (scan_lnz@264) | n/a | n/a | n/a | n/a |
| scan_lnz_rev | - | 18.6 (scan_lnzr@132) | n/a | n/a | n/a | n/a |
| scan_u32_excl | - | 16.8 (scan_ux@132) | 16.8 | 12.3 | 20.8 | n/a |
| seg_csr | giant | 32.8 (seg_flat@264) | 5337.8 | 167.2 | 157.1 | 5809.7 |
| seg_csr | powerlaw | 27.4 (seg_flat@528) | 173.9 | 18.5 | 24.3 | 657.0 |
| seg_csr | uniform1 | 11.3 (seg_auto@528) | 11.3 | 971.3 | 870.6 | 87.7 |
| seg_csr | uniform1000 | 8.2 (seg_warp@132) | 8.3 | 7.6 | 18.5 | 80.4 |
| seg_csr | uniform128 | 7.2 (seg_warp@528) | 7.2 | 13.4 | 21.8 | 27.2 |
| seg_csr | uniform256 | 6.9 (seg_warp@528) | 7.0 | 9.3 | 19.2 | 43.4 |
| seg_csr | uniform32 | 14.5 (seg_auto@132) | 14.5 | 36.0 | 41.9 | 18.9 |
| seg_flags | giant | 20.5 (flags@264) | 20.5 | 12.5 | 892.0 | 48.1 |
| seg_flags | powerlaw | 20.2 (flags@264) | 20.2 | 12.3 | 265.4 | 29.6 |
| seg_flags | uniform1 | 26.3 (flags@528) | 26.3 | 14.1 | 17.9 | 29.7 |
| seg_flags | uniform1000 | 19.6 (flags@264) | 19.6 | 12.3 | 190.0 | 29.9 |
| seg_flags | uniform128 | 19.7 (flags@264) | 19.7 | 12.2 | 62.4 | 29.2 |
| seg_flags | uniform256 | 19.7 (flags@264) | 19.7 | 12.2 | 95.2 | 29.2 |
| seg_flags | uniform32 | 19.5 (flags@264) | 19.5 | 14.8 | 38.4 | 29.0 |
| seg_flags_lnz | giant | 20.6 (flags_lnz@264) | n/a | n/a | n/a | n/a |
| seg_flags_lnz | powerlaw | 20.2 (flags_lnz@264) | n/a | n/a | n/a | n/a |
| seg_flags_lnz | uniform1 | 26.4 (flags_lnz@264) | n/a | n/a | n/a | n/a |
| seg_flags_lnz | uniform1000 | 19.5 (flags_lnz@264) | n/a | n/a | n/a | n/a |
| seg_flags_lnz | uniform128 | 19.6 (flags_lnz@264) | n/a | n/a | n/a | n/a |
| seg_flags_lnz | uniform256 | 19.6 (flags_lnz@264) | n/a | n/a | n/a | n/a |
| seg_flags_lnz | uniform32 | 19.7 (flags_lnz@264) | n/a | n/a | n/a | n/a |
| seg_flags_offs | giant | 17.0 (flags_offs@264) | n/a | n/a | n/a | n/a |
| seg_flags_offs | powerlaw | 16.4 (flags_offs@264) | n/a | n/a | n/a | n/a |
| seg_flags_offs | uniform1 | 24.0 (flags_offs@264) | n/a | n/a | n/a | n/a |
| seg_flags_offs | uniform1000 | 16.1 (flags_offs@264) | n/a | n/a | n/a | n/a |
| seg_flags_offs | uniform128 | 16.1 (flags_offs@264) | n/a | n/a | n/a | n/a |
| seg_flags_offs | uniform256 | 16.1 (flags_offs@264) | n/a | n/a | n/a | n/a |
| seg_flags_offs | uniform32 | 16.0 (flags_offs@264) | n/a | n/a | n/a | n/a |

## N = 2^20

| workload | dist | Crisp best | Crisp `:auto` | CUB | torch | torch_scatter |
|---|---|---|---|---|---|---|
| scan_f32 | - | 22.0 (scan_f@132) | 22.0 | 12.3 | 15.9 | n/a |
| scan_lnz_excl | - | 22.7 (scan_lnz@132) | n/a | n/a | n/a | n/a |
| scan_lnz_rev | - | 23.1 (scan_lnzr@132) | n/a | n/a | n/a | n/a |
| scan_u32_excl | - | 21.6 (scan_ux@132) | 21.6 | 12.3 | 20.5 | n/a |
| seg_csr | giant | 32.5 (seg_flat@264) | 5657.6 | 175.0 | 163.7 | 6193.6 |
| seg_csr | powerlaw | 27.3 (seg_flat@528) | 173.9 | 18.5 | 24.2 | 638.1 |
| seg_csr | uniform1 | 16.0 (seg_thread@1056) | 16.6 | 1030.5 | 921.0 | 91.3 |
| seg_csr | uniform1000 | 8.1 (seg_warp@132) | 8.3 | 7.6 | 18.2 | 80.0 |
| seg_csr | uniform128 | 7.2 (seg_warp@528) | 7.2 | 13.8 | 21.6 | 27.0 |
| seg_csr | uniform256 | 6.9 (seg_warp@528) | 6.9 | 9.8 | 18.7 | 43.5 |
| seg_csr | uniform32 | 14.9 (seg_thread@132) | 15.0 | 37.9 | 42.5 | 18.9 |
| seg_flags | giant | 20.7 (flags@264) | 20.7 | 12.6 | 935.2 | 49.9 |
| seg_flags | powerlaw | 20.2 (flags@264) | 20.2 | 12.5 | 252.0 | 30.1 |
| seg_flags | uniform1 | 26.7 (flags@132) | 26.7 | 14.3 | 17.8 | 30.3 |
| seg_flags | uniform1000 | 19.6 (flags@264) | 19.6 | 12.4 | 257.2 | 30.2 |
| seg_flags | uniform128 | 19.6 (flags@264) | 19.6 | 12.4 | 61.8 | 29.3 |
| seg_flags | uniform256 | 19.6 (flags@264) | 19.6 | 12.4 | 98.0 | 29.3 |
| seg_flags | uniform32 | 19.6 (flags@264) | 19.6 | 12.5 | 38.1 | 29.4 |
| seg_flags_lnz | giant | 20.6 (flags_lnz@264) | n/a | n/a | n/a | n/a |
| seg_flags_lnz | powerlaw | 20.3 (flags_lnz@264) | n/a | n/a | n/a | n/a |
| seg_flags_lnz | uniform1 | 26.7 (flags_lnz@132) | n/a | n/a | n/a | n/a |
| seg_flags_lnz | uniform1000 | 19.6 (flags_lnz@264) | n/a | n/a | n/a | n/a |
| seg_flags_lnz | uniform128 | 19.7 (flags_lnz@264) | n/a | n/a | n/a | n/a |
| seg_flags_lnz | uniform256 | 19.8 (flags_lnz@264) | n/a | n/a | n/a | n/a |
| seg_flags_lnz | uniform32 | 19.6 (flags_lnz@264) | n/a | n/a | n/a | n/a |
| seg_flags_offs | giant | 17.1 (flags_offs@264) | n/a | n/a | n/a | n/a |
| seg_flags_offs | powerlaw | 16.5 (flags_offs@264) | n/a | n/a | n/a | n/a |
| seg_flags_offs | uniform1 | 24.6 (flags_offs@528) | n/a | n/a | n/a | n/a |
| seg_flags_offs | uniform1000 | 16.1 (flags_offs@264) | n/a | n/a | n/a | n/a |
| seg_flags_offs | uniform128 | 16.2 (flags_offs@264) | n/a | n/a | n/a | n/a |
| seg_flags_offs | uniform256 | 16.2 (flags_offs@264) | n/a | n/a | n/a | n/a |
| seg_flags_offs | uniform32 | 16.1 (flags_offs@264) | n/a | n/a | n/a | n/a |

## N = 2^24

| workload | dist | Crisp best | Crisp `:auto` | CUB | torch | torch_scatter |
|---|---|---|---|---|---|---|
| scan_f32 | - | 89.5 (scan_f@2112) | 89.5 | 65.2 | 75.8 | n/a |
| scan_lnz_excl | - | 92.8 (scan_lnz@2112) | n/a | n/a | n/a | n/a |
| scan_lnz_rev | - | 94.0 (scan_lnzr@2112) | n/a | n/a | n/a | n/a |
| scan_u32_excl | - | 88.6 (scan_ux@2112) | 88.6 | 64.8 | 144.1 | n/a |
| seg_csr | giant | 169.8 (seg_flat@528) | 193033.0 | 4767.5 | 3505.4 | 204788.2 |
| seg_csr | powerlaw | 169.1 (seg_flat@528) | 400.3 | 213.3 | 170.7 | 1386.2 |
| seg_csr | uniform1 | 96.3 (seg_thread@1056) | 118.1 | 24066.2 | 19116.8 | 1343.8 |
| seg_csr | uniform1000 | 34.8 (seg_warp@1056) | 37.5 | 52.0 | 51.1 | 82.3 |
| seg_csr | uniform128 | 32.1 (seg_warp@1056) | 37.3 | 199.4 | 165.0 | 111.3 |
| seg_csr | uniform256 | 33.3 (seg_warp@2112) | 36.1 | 103.8 | 89.5 | 110.4 |
| seg_csr | uniform32 | 76.1 (seg_auto@2112) | 76.1 | 771.5 | 608.5 | 105.0 |
| seg_flags | giant | 110.5 (flags@1056) | 110.5 | 87.6 | 14840.8 | 572.7 |
| seg_flags | powerlaw | 98.7 (flags@1056) | 98.7 | 79.6 | 754.8 | 219.0 |
| seg_flags | uniform1 | 218.5 (flags@2112) | 218.5 | 126.6 | 189.9 | 255.2 |
| seg_flags | uniform1000 | 95.8 (flags@1056) | 95.8 | 78.8 | 695.2 | 217.5 |
| seg_flags | uniform128 | 96.9 (flags@528) | 96.9 | 80.1 | 360.4 | 216.0 |
| seg_flags | uniform256 | 97.0 (flags@528) | 97.0 | 80.0 | 407.3 | 216.1 |
| seg_flags | uniform32 | 98.6 (flags@1056) | 98.6 | 86.4 | 309.4 | 216.3 |
| seg_flags_lnz | giant | 127.4 (flags_lnz@1056) | n/a | n/a | n/a | n/a |
| seg_flags_lnz | powerlaw | 113.4 (flags_lnz@1056) | n/a | n/a | n/a | n/a |
| seg_flags_lnz | uniform1 | 227.2 (flags_lnz@2112) | n/a | n/a | n/a | n/a |
| seg_flags_lnz | uniform1000 | 110.4 (flags_lnz@1056) | n/a | n/a | n/a | n/a |
| seg_flags_lnz | uniform128 | 111.6 (flags_lnz@1056) | n/a | n/a | n/a | n/a |
| seg_flags_lnz | uniform256 | 111.6 (flags_lnz@1056) | n/a | n/a | n/a | n/a |
| seg_flags_lnz | uniform32 | 112.5 (flags_lnz@1056) | n/a | n/a | n/a | n/a |
| seg_flags_offs | giant | 71.0 (flags_offs@1056) | n/a | n/a | n/a | n/a |
| seg_flags_offs | powerlaw | 54.7 (flags_offs@528) | n/a | n/a | n/a | n/a |
| seg_flags_offs | uniform1 | 197.8 (flags_offs@2112) | n/a | n/a | n/a | n/a |
| seg_flags_offs | uniform1000 | 52.7 (flags_offs@528) | n/a | n/a | n/a | n/a |
| seg_flags_offs | uniform128 | 53.6 (flags_offs@528) | n/a | n/a | n/a | n/a |
| seg_flags_offs | uniform256 | 53.5 (flags_offs@528) | n/a | n/a | n/a | n/a |
| seg_flags_offs | uniform32 | 54.0 (flags_offs@528) | n/a | n/a | n/a | n/a |


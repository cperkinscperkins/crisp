# Scan / segmented-reduction benchmark -- intel

Median kernel time in microseconds (lower is better).  Crisp: the best over strategies and group counts,
named `variant@groups`.  Every number is from an output that matched the host reference byte for byte.

## N = 2^19

| workload | dist | Crisp best | Crisp `:auto` | CUB | torch | torch_scatter |
|---|---|---|---|---|---|---|
| scan_f32 | - | 36.3 (scan_f@64) | 36.3 | n/a | n/a | n/a |
| scan_lnz_excl | - | 38.6 (scan_lnz@64) | n/a | n/a | n/a | n/a |
| scan_lnz_rev | - | 39.3 (scan_lnzr@64) | n/a | n/a | n/a | n/a |
| scan_u32_excl | - | 37.4 (scan_ux@64) | 37.4 | n/a | n/a | n/a |
| seg_csr | giant | 90.0 (seg_flat@64) | 18067.4 | n/a | n/a | n/a |
| seg_csr | powerlaw | 85.6 (seg_flat@64) | 383.2 | n/a | n/a | n/a |
| seg_csr | uniform1 | 20.5 (seg_thread@64) | 20.7 | n/a | n/a | n/a |
| seg_csr | uniform1000 | 13.4 (seg_warp@64) | 13.7 | n/a | n/a | n/a |
| seg_csr | uniform128 | 7.8 (seg_thread@64) | 14.8 | n/a | n/a | n/a |
| seg_csr | uniform256 | 13.6 (seg_thread@64) | 14.0 | n/a | n/a | n/a |
| seg_csr | uniform32 | 5.7 (seg_thread@64) | 5.9 | n/a | n/a | n/a |
| seg_flags | giant | 50.9 (flags@64) | 50.9 | n/a | n/a | n/a |
| seg_flags | powerlaw | 48.4 (flags@64) | 48.4 | n/a | n/a | n/a |
| seg_flags | uniform1 | 58.9 (flags@64) | 58.9 | n/a | n/a | n/a |
| seg_flags | uniform1000 | 48.2 (flags@64) | 48.2 | n/a | n/a | n/a |
| seg_flags | uniform128 | 48.6 (flags@64) | 48.6 | n/a | n/a | n/a |
| seg_flags | uniform256 | 48.3 (flags@64) | 48.3 | n/a | n/a | n/a |
| seg_flags | uniform32 | 48.5 (flags@64) | 48.5 | n/a | n/a | n/a |
| seg_flags_lnz | giant | 52.5 (flags_lnz@64) | n/a | n/a | n/a | n/a |
| seg_flags_lnz | powerlaw | 50.2 (flags_lnz@64) | n/a | n/a | n/a | n/a |
| seg_flags_lnz | uniform1 | 60.8 (flags_lnz@64) | n/a | n/a | n/a | n/a |
| seg_flags_lnz | uniform1000 | 49.6 (flags_lnz@64) | n/a | n/a | n/a | n/a |
| seg_flags_lnz | uniform128 | 50.0 (flags_lnz@64) | n/a | n/a | n/a | n/a |
| seg_flags_lnz | uniform256 | 49.8 (flags_lnz@64) | n/a | n/a | n/a | n/a |
| seg_flags_lnz | uniform32 | 49.9 (flags_lnz@64) | n/a | n/a | n/a | n/a |
| seg_flags_offs | giant | 34.8 (flags_offs@64) | n/a | n/a | n/a | n/a |
| seg_flags_offs | powerlaw | 33.5 (flags_offs@64) | n/a | n/a | n/a | n/a |
| seg_flags_offs | uniform1 | 46.3 (flags_offs@128) | n/a | n/a | n/a | n/a |
| seg_flags_offs | uniform1000 | 32.7 (flags_offs@64) | n/a | n/a | n/a | n/a |
| seg_flags_offs | uniform128 | 32.9 (flags_offs@64) | n/a | n/a | n/a | n/a |
| seg_flags_offs | uniform256 | 32.8 (flags_offs@64) | n/a | n/a | n/a | n/a |
| seg_flags_offs | uniform32 | 33.0 (flags_offs@64) | n/a | n/a | n/a | n/a |

## N = 2^20

| workload | dist | Crisp best | Crisp `:auto` | CUB | torch | torch_scatter |
|---|---|---|---|---|---|---|
| scan_f32 | - | 35.5 (scan_f@64) | 35.5 | n/a | n/a | n/a |
| scan_lnz_excl | - | 37.6 (scan_lnz@64) | n/a | n/a | n/a | n/a |
| scan_lnz_rev | - | 38.6 (scan_lnzr@64) | n/a | n/a | n/a | n/a |
| scan_u32_excl | - | 36.5 (scan_ux@64) | 36.5 | n/a | n/a | n/a |
| seg_csr | giant | 98.6 (seg_flat@64) | 18963.4 | n/a | n/a | n/a |
| seg_csr | powerlaw | 92.8 (seg_flat@64) | 382.6 | n/a | n/a | n/a |
| seg_csr | uniform1 | 23.3 (seg_thread@512) | 24.0 | n/a | n/a | n/a |
| seg_csr | uniform1000 | 13.5 (seg_warp@128) | 13.8 | n/a | n/a | n/a |
| seg_csr | uniform128 | 7.9 (seg_thread@64) | 15.4 | n/a | n/a | n/a |
| seg_csr | uniform256 | 13.7 (seg_thread@64) | 14.7 | n/a | n/a | n/a |
| seg_csr | uniform32 | 6.2 (seg_thread@64) | 6.4 | n/a | n/a | n/a |
| seg_flags | giant | 50.4 (flags@64) | 50.4 | n/a | n/a | n/a |
| seg_flags | powerlaw | 49.5 (flags@64) | 49.5 | n/a | n/a | n/a |
| seg_flags | uniform1 | 59.2 (flags@64) | 59.2 | n/a | n/a | n/a |
| seg_flags | uniform1000 | 47.6 (flags@64) | 47.6 | n/a | n/a | n/a |
| seg_flags | uniform128 | 48.0 (flags@64) | 48.0 | n/a | n/a | n/a |
| seg_flags | uniform256 | 47.9 (flags@64) | 47.9 | n/a | n/a | n/a |
| seg_flags | uniform32 | 47.9 (flags@64) | 47.9 | n/a | n/a | n/a |
| seg_flags_lnz | giant | 52.0 (flags_lnz@64) | n/a | n/a | n/a | n/a |
| seg_flags_lnz | powerlaw | 50.9 (flags_lnz@64) | n/a | n/a | n/a | n/a |
| seg_flags_lnz | uniform1 | 60.7 (flags_lnz@64) | n/a | n/a | n/a | n/a |
| seg_flags_lnz | uniform1000 | 49.3 (flags_lnz@64) | n/a | n/a | n/a | n/a |
| seg_flags_lnz | uniform128 | 49.5 (flags_lnz@64) | n/a | n/a | n/a | n/a |
| seg_flags_lnz | uniform256 | 49.2 (flags_lnz@64) | n/a | n/a | n/a | n/a |
| seg_flags_lnz | uniform32 | 49.3 (flags_lnz@64) | n/a | n/a | n/a | n/a |
| seg_flags_offs | giant | 34.6 (flags_offs@64) | n/a | n/a | n/a | n/a |
| seg_flags_offs | powerlaw | 33.7 (flags_offs@64) | n/a | n/a | n/a | n/a |
| seg_flags_offs | uniform1 | 44.5 (flags_offs@64) | n/a | n/a | n/a | n/a |
| seg_flags_offs | uniform1000 | 32.5 (flags_offs@64) | n/a | n/a | n/a | n/a |
| seg_flags_offs | uniform128 | 32.7 (flags_offs@64) | n/a | n/a | n/a | n/a |
| seg_flags_offs | uniform256 | 32.5 (flags_offs@64) | n/a | n/a | n/a | n/a |
| seg_flags_offs | uniform32 | 32.7 (flags_offs@64) | n/a | n/a | n/a | n/a |

## N = 2^24

| workload | dist | Crisp best | Crisp `:auto` | CUB | torch | torch_scatter |
|---|---|---|---|---|---|---|
| scan_f32 | - | 536.8 (scan_f@1024) | 536.8 | n/a | n/a | n/a |
| scan_lnz_excl | - | 490.8 (scan_lnz@1024) | n/a | n/a | n/a | n/a |
| scan_lnz_rev | - | 499.4 (scan_lnzr@1024) | n/a | n/a | n/a | n/a |
| scan_u32_excl | - | 473.6 (scan_ux@1024) | 473.6 | n/a | n/a | n/a |
| seg_csr | giant | 1245.5 (seg_flat@512) | 332474.5 | n/a | n/a | n/a |
| seg_csr | powerlaw | 695.2 (seg_warp@1024) | 744.7 | n/a | n/a | n/a |
| seg_csr | uniform1 | 643.8 (seg_thread@1024) | 645.6 | n/a | n/a | n/a |
| seg_csr | uniform1000 | 195.1 (seg_thread@128) | 199.0 | n/a | n/a | n/a |
| seg_csr | uniform128 | 161.7 (seg_thread@1024) | 226.9 | n/a | n/a | n/a |
| seg_csr | uniform256 | 164.6 (seg_thread@1024) | 207.5 | n/a | n/a | n/a |
| seg_csr | uniform32 | 169.1 (seg_thread@1024) | 169.2 | n/a | n/a | n/a |
| seg_flags | giant | 634.7 (flags@512) | 634.7 | n/a | n/a | n/a |
| seg_flags | powerlaw | 595.2 (flags@512) | 595.2 | n/a | n/a | n/a |
| seg_flags | uniform1 | 730.5 (flags@1024) | 730.5 | n/a | n/a | n/a |
| seg_flags | uniform1000 | 596.6 (flags@512) | 596.6 | n/a | n/a | n/a |
| seg_flags | uniform128 | 606.7 (flags@512) | 606.7 | n/a | n/a | n/a |
| seg_flags | uniform256 | 601.8 (flags@512) | 601.8 | n/a | n/a | n/a |
| seg_flags | uniform32 | 607.9 (flags@512) | 607.9 | n/a | n/a | n/a |
| seg_flags_lnz | giant | 645.1 (flags_lnz@512) | n/a | n/a | n/a | n/a |
| seg_flags_lnz | powerlaw | 606.9 (flags_lnz@512) | n/a | n/a | n/a | n/a |
| seg_flags_lnz | uniform1 | 732.4 (flags_lnz@512) | n/a | n/a | n/a | n/a |
| seg_flags_lnz | uniform1000 | 612.8 (flags_lnz@512) | n/a | n/a | n/a | n/a |
| seg_flags_lnz | uniform128 | 621.3 (flags_lnz@512) | n/a | n/a | n/a | n/a |
| seg_flags_lnz | uniform256 | 618.6 (flags_lnz@512) | n/a | n/a | n/a | n/a |
| seg_flags_lnz | uniform32 | 622.4 (flags_lnz@512) | n/a | n/a | n/a | n/a |
| seg_flags_offs | giant | 385.4 (flags_offs@512) | n/a | n/a | n/a | n/a |
| seg_flags_offs | powerlaw | 363.8 (flags_offs@512) | n/a | n/a | n/a | n/a |
| seg_flags_offs | uniform1 | 500.1 (flags_offs@1024) | n/a | n/a | n/a | n/a |
| seg_flags_offs | uniform1000 | 356.2 (flags_offs@512) | n/a | n/a | n/a | n/a |
| seg_flags_offs | uniform128 | 363.5 (flags_offs@512) | n/a | n/a | n/a | n/a |
| seg_flags_offs | uniform256 | 357.9 (flags_offs@512) | n/a | n/a | n/a | n/a |
| seg_flags_offs | uniform32 | 359.4 (flags_offs@512) | n/a | n/a | n/a | n/a |


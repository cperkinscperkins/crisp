# Sorting — Crisp vs CUB and PyTorch

> Written by hand from verified runs (not generated).  Data captured 2026-12-31, Crisp at endeavour 234
> ([sort.md](../tests/spec/234-sort/sort.md) has the design).  Raw rows:
> [results/h100-2026-12-31/](sort/results/h100-2026-12-31/results.jsonl) (everything, radix counting by ballots),
> [results/h100-2026-12-31-atomic-count/](sort/results/h100-2026-12-31-atomic-count/results.jsonl) (the shipped
> prelude: radix counting by atomics), [results/bmg-2026-12-31/](sort/results/bmg-2026-12-31/results.jsonl) and
> [results/bmg-2026-12-31-ballot-count/](sort/results/bmg-2026-12-31-ballot-count/results.jsonl); after the
> BUG 120 fix (SPIR-V helpers inlined, same day): [results/bmg-2026-12-31-bug120/](sort/results/bmg-2026-12-31-bug120/results.jsonl);
> C9 / C10 (H100, same day): [results/h100-2026-12-31-c9/](sort/results/h100-2026-12-31-c9/results.jsonl) (every phase
> re-run: the workgroup and ladder numbers match the table within 1-2%) and its `results-crisp_gpu-sort.jsonl`.

Two levels, as in the design doc's *Sorting* chapter:
- **Workgroup level.**  Many independent sorts of TILE keys, one tile per workgroup at a time: the case
  `sort-workgroup!` is for (a sort inside a kernel, top-k, sorting the keys of a tile).  Crisp uses the
  prelude's `sort-workgroup!` ([wg_sort.crisp](sort/wg_sort.crisp)): radix for `uint` keys, bitonic for `float`
  keys by a comparison function.  CUB uses `BlockRadixSort` (keys in registers, `BlockLoad` / `BlockStore`
  transpose) and `DeviceSegmentedSort` over fixed segments; PyTorch sorts the rows of a `(N/TILE, TILE)` view.
- **Device wide.**  One sort of a whole `float32` vector: a host loop of kernels.  The rungs of the Crisp
  ladder are the GPU MODE `sort_v2` kernels ([contests/gpu-mode/07-sort-v2/](../contests/gpu-mode/07-sort-v2/)).
  CUB uses `DeviceRadixSort::SortKeys`, PyTorch `torch.sort`.

Every output was compared with `torch.sort` (bit for bit) before its time was kept; none was wrong.  Times
are medians of 20 launches (10 for the device-wide sorts), events around the kernel(s), after warmups.  Keys
are the same hash for every contender ([sort_cub.cu](sort/cub/sort_cub.cu), [run_pod.py](sort/run_pod.py)).

## NVIDIA H100 80GB HBM3

PyTorch 2.4.1, CUDA 12.4 (CUB from that toolkit), driver 595.  Crisp PTX for sm_80, JIT-compiled at load.

### Workgroup level: 2^24 keys in tiles

Microseconds (billions of keys per second).

| TILE | Crisp radix, uint | Crisp bitonic, float | CUB BlockRadixSort, uint | CUB DeviceSegmentedSort, uint | torch rows sort, float |
|---|---|---|---|---|---|
| 1024 | 588 (28.5) | 473 (35.5) | **354 (47.3)** | 1347 (12.5) | 579 (29.0) |
| 2048 | 517 (32.4) | 523 (32.1) | **251 (66.8)** | 721 (23.3) | 567 (29.6) |
| 4096 | 516 (32.5) | 589 (28.5) | **232 (72.3)** | 400 (42.0) | 586 (28.7) |

Crisp radix as shipped (step 1 of a pass counts by shared atomics).  Counting by ballots, as first written,
it was 723 / 641 / 636 us: the atomic count is 19-23% faster here (22-31% on the BMG).

- **CUB's BlockRadixSort is 1.7–2.2x faster than Crisp's radix path.**  It holds each thread's keys in
  REGISTERS and touches shared memory only to exchange; `sort-workgroup!` sorts a shared vector, so every
  pass reads and writes every key in shared memory, and it ranks twice per pass (count, then scatter).  This
  is the cost of the small API (decision D2 in sort.md); register-held keys are the follow-up.
- **Crisp's bitonic beats Crisp's radix at 1024 keys** (35 vs 28.5 Gkeys/s), they tie at 2048, and radix
  wins at 4096 (32.5 vs 28.5): n log² n compares in shared memory against 8 radix passes.  Radix is the
  choice for stability, and from a few thousand keys up.
- Against PyTorch's row sort (which also returns indices) both Crisp paths are at parity or ahead; CUB's
  DeviceSegmentedSort, a general segmented sort, is slower than both below 4096.

### Device wide: the radix ladder, float32

Microseconds (billions of keys per second).  `uniform`: floats in [-1, 1), all 32 key bits used.  `narrow`:
floats in [6252, 16255) -- the GPU MODE distribution, where the range reduction leaves 3 passes, not 4.

| rung | 2^24 uniform | 2^24 narrow | 2^27 uniform | 2^27 narrow |
|---|---|---|---|---|
| 0. bitonic (shared tiles + global merges) | 6444 (2.6) | 6438 (2.6) | — | — |
| 1. v1c: 8-bit digits, two 4-bit counting splits (ranked 2026-10-30) | 933 (18.0) | 716 (23.4) | 6454 (20.8) | 4922 (27.3) |
| 2. v1i: tile-major histograms, sqrt-chunked scan (ranked 2026-11-10) | 800 (21.0) | 619 (27.1) | 5395 (24.9) | 4109 (32.7) |
| 3. rotate probe: a literal shift per pass (2026-11-10) | 747 (22.5) | 580 (28.9) | 4920 (27.3) | 3752 (35.8) |
| 4. **warp-ballot ranking** (today's `sort_radix.crisp`) | **648 (25.9)** | **507 (33.1)** | **4292 (31.3)** | **3228 (41.6)** |
| onesweep: decoupled look-back (NVIDIA only) | 1085 (15.5) | 826 (20.3) | 7314 (18.4) | 5529 (24.3) |
| torch.sort (values + indices) | 1255 (13.4) | 1169 (14.4) | 9298 (14.4) | 8643 (15.5) |
| CUB DeviceRadixSort::SortKeys<float> | **474 (35.4)** | 441 (38.0) | **3120 (43.0)** | 2871 (46.7) |
| CUB, narrow data with `end_bit` = 26 (C10) | — | 441 (38.0) | — | 2870 (46.8) |
| **`crisp_gpu.torch.sort`** (rung 4's kernels from Python, C9) | 9220 (1.8) | 7107 (2.4) | 10169 (13.2) | 8024 (16.7) |

- **The ladder climbs 10x**, bitonic to ballot ranking, and every radix rung beats the last by 7–14%.  The
  rungs are what the contest taught, in order: digits wide enough for few passes, then the data layout of
  the histograms, then the ranking within a tile (the hard part, 77% of a pass before ballots).
- **Crisp is 1.37x behind CUB** on the full 32-bit range (648 vs 474 at 2^24, 4292 vs 3120 at 2^27), and
  **2x ahead of torch.sort** at every size (torch.sort also returns indices, so it is not a keys-only sort).
- **Narrow data:** the range reduction (a min/max pass, then only the passes the range needs) brings Crisp
  to 3228 at 2^27, against CUB's 2871: **1.12x behind**, where on uniform data it is 1.37x.
- **C10, CUB with `end_bit`:** no change (441 / 2870).  On this data the keys differ up to bit 25 (the float
  exponent changes between 6252 and 16255), so `end_bit` is 26 and CUB's 8-bit digits still take 4 passes.
  Crisp subtracts kmin first, so its keys span 24 bits: 3 passes.  A bit mask cannot express what a range
  reduction finds; the narrow columns are fair as they stand.
- **C9, `crisp_gpu.torch.sort`** (the wheel, `python/crisp_gpu/sort_radix.crisp`: rung 4's kernels with declared
  grids, float32 / int32 / uint32) is correct on every case tried -- 84 of 84, lengths 0 to 2^24 -- but its
  **host overhead is about 0.5 ms a launch** (`crisp_gpu.cuda.launch`, BUG 227): 9220 us at 2^24 where the same
  kernels launched lean take 654.  At 2^27 the GPU work hides some of it (10169, still behind torch.sort's 9232).
  The kernels are not the problem; the launcher is.  **Fixed by endeavour 236** (BUG 227, 2026-12-31): on
  one H100 pod, 4784 -> **875 us** at 2^24 (torch.sort 1241) and 6339 -> 5377 at 2^27 (torch.sort 9237);
  host time 135 -> 18.6 us a launch.  Rows: `results/h100-2026-12-31-236/`.
- **Onesweep is SLOWER than reduce-then-scan here** (1085 vs 648).  It was written for the contest and never
  tuned; its single launch per pass does not pay for its per-thread look-back.  It also needs forward
  progress that Intel does not promise (BUG 147).  The portable reduce-then-scan is the one to ship (D1).
- The ranked rungs (v1c, v1i, rotate) are the submitted modules with their November PTX; the bitonic,
  ballot and onesweep rungs were rebuilt with today's compiler.  Crisp's device sort includes one host sync
  (the min/max decides the pass count), as it did on the leaderboard.

## Intel Arc B580 (BMG)

Workgroup level only: the device-wide orchestration lives in the GPU MODE modules, which are CUDA.  Measured
through the scan benchmark's Level Zero fixture on this Windows host (as the scan report's BMG numbers were),
2^24 keys, the best of 160 / 320 / 640 / 1280 workgroups (the group count barely matters).  No vendor
contender: oneDPL needs the Linux container.

| TILE | Crisp radix, uint (shipped: atomic count, helpers inlined) | before BUG 120 (helpers noinline) | ballot count, before BUG 120 | Crisp bitonic, float |
|---|---|---|---|---|
| 1024 | **5687 (2.95)** | 7029 (2.39) | 8846 (1.90) | 5917 (2.84) |
| 2048 | **4043 (4.15)** | 5587 (3.00) | 7576 (2.21) | 6083 (2.76) |
| 4096 | **3898 (4.30)** | 6327 (2.65) | 9114 (1.84) | 6620 (2.53) |

- **BUG 120 was the biggest single cost.**  Until 2026-12-31 every shift, popcount and integer floor division
  on SPIR-V went through a noinline helper (a workaround for a BMG miscompile that no longer reproduces on
  driver 32.0.101.9261), so each was an IGC stack call, about 8 a key a pass.  Inlining them made radix
  19-38% faster; radix now beats bitonic at every tile, and 4096 is the best tile, as on the H100.
- **Where the time goes now** (an ablation, tile 2048, `put_temp_files_here/234/ablate/FINDINGS.md`): the atomic
  count 26%, the scan of the counters 23%, the counter walk + scatter 19%, the ballots 17%; moving the keys
  through shared memory is only about 6% (4-9% across tiles), and the global load + store 8%.  So a
  register-held tile would buy little here; there is no single big lever left.
- **The BMG is still about 8x slower than the H100** (4043 against 517 us at 2048) -- far from its memory
  bandwidth (16M keys are 128 MB of traffic, 0.3 ms at 456 GB/s).  The 16-lane warps double the rounds per
  warp.
- The atomic count was 22-31% faster than counting by ballots (measured before BUG 120).

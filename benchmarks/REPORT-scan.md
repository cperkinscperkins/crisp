# Scans and segmented reductions — Crisp vs CUB, PyTorch and torch_scatter

> Written by hand from verified runs of [scan/run.py](scan/run.py) (not generated).  Data captured
> 2026-12-28, Crisp at Endeavour 228, the folded build at its final defaults
> ([scan.md](../tests/spec/228-scan/scan.md) has the design and every tuning step).  Raw tables:
> [results/h100-2026-12-28-final/summary.md](scan/results/h100-2026-12-28-final/summary.md) and
> [results/bmg-2026-12-28-final/summary.md](scan/results/bmg-2026-12-28-final/summary.md).

What is measured:
- **scan.**  An inclusive scan of 32-bit floats, and an exclusive scan of 32-bit uints, over a whole vector.
  Crisp uses `scan-vec`, CUB `DeviceScan`, PyTorch `torch.cumsum`.
- **CSR segmented sum.**  Float values with uint offsets.  Crisp uses `reduce-segments`, CUB
  `DeviceSegmentedReduce::Sum`, PyTorch `segment_reduce`, and torch_scatter `segment_csr`.
- **Flags segmented sum.**  Float values with one head flag per element.  Crisp uses
  `reduce-segments-by-flags` (one pass, which also writes the segment count).  CUB uses
  `DeviceReduce::ReduceByKey`, PyTorch `index_add_`, and torch_scatter `segment_coo`.  The contenders are
  handed a precomputed segment id per element, which their APIs need, so they skip the work of turning
  flags into ids; Crisp starts from the flags.

Seven segment distributions:
- **uniform K**, for K = 1, 32, 128, 256 and 1000;
- **power law:** 20% of the segments empty, the longest about 50,000 elements;
- **giant:** one segment holding half the vector, the rest of length 1–10.

Every number is the median device time of 20 launches, in µs.  Every output was byte-compared against a
host reference, and none was wrong in either run.  For Crisp, "best" is the fastest strategy and group
count; `:auto` is what a kernel gets if it names no strategy.

## Headline — NVIDIA H100 80GB HBM3, N = 2^24

PyTorch 2.4.0, CUDA 12.4 (CUB from that toolkit), torch_scatter from the PyG wheels for that build.

| workload | Crisp | CUB | torch | torch_scatter |
|---|---|---|---|---|
| scan, f32 inclusive | 89.5 | **65.2** | 75.8 | — |
| scan, u32 exclusive | 88.6 | **64.8** | 144.1 | — |
| CSR, uniform 1 | **96.3** (`:thread`) | 24066 | 19117 | 1344 |
| CSR, uniform 32 | **76.1** (`:auto`) | 772 | 609 | 105 |
| CSR, uniform 128 | **32.1** (`:warp`) | 199 | 165 | 111 |
| CSR, uniform 1000 | **34.8** (`:warp`) | 52.0 | 51.1 | 82.3 |
| CSR, power law | **169.1** (`:flat`) | 213.3 | 170.7 | 1386 |
| CSR, giant | **169.8** (`:flat`) | 4768 | 3505 | 204788 |
| flags, uniform 1 | 218.5 | **126.6** | 189.9 | 255.2 |
| flags, power law | 98.7 | **79.6** | 754.8 | 219.0 |
| flags, giant | 110.5 | **87.6** | 14841 | 572.7 |
| flags, other uniforms | 95.8–98.6 | **78.8–86.4** | 309–695 | 216 |

- **CSR: Crisp is fastest on every distribution.**  It beats CUB's segmented reduce by 1.3x (power
  law) to 250x (uniform 1).
  - CUB gives a whole thread block to each segment, so short segments starve it.
  - On skewed data, its block-per-segment cannot balance a giant segment.
  - Crisp's `:flat` splits the merge of elements and segment ends evenly over all threads (a merge path),
    so its time depends on N + S alone.
- **Flags: CUB's ReduceByKey leads by 1.1–1.25x, and by 1.7x at uniform 1.**  Crisp is 3–130x ahead of
  PyTorch's `index_add_` and 2–5x ahead of torch_scatter on six of the seven distributions.  At uniform 1,
  where every element is its own segment, `index_add_` (190 µs) beats Crisp (219 µs), and torch_scatter
  is about level (255 µs).
- **Scan: CUB leads by 1.37x.**  Crisp reads the input twice: one pass for the look-back aggregate, one
  to write (3N traffic against CUB's 2N).  A single pass that keeps each chunk in registers is the
  known way to close it.  Crisp's u32 exclusive scan is 1.6x faster than `torch.cumsum`.
- **`:auto` cannot see skew.**  It chooses from the average segment length, and the giant case has an
  average of 6, so it takes 193 ms: one thread folds the giant segment.  Skewed data must name
  `:strategy :flat` (see "Using it" below).

### Smaller sizes (H100)

Below about 2^22 elements the scans and the flags form are latency-bound, and CUB's lower fixed cost
shows.  N = 2^20:

| workload | Crisp | CUB | torch | torch_scatter |
|---|---|---|---|---|
| scan, f32 inclusive | 22.0 | **12.3** | 15.9 | — |
| CSR, uniform 32 | **14.9** | 37.9 | 42.5 | 18.9 |
| CSR, power law | 27.3 (`:flat`) | **18.5** | 24.2 | 638 |
| CSR, giant | **32.5** (`:flat`) | 175.0 | 163.7 | 6194 |
| flags, giant | 20.7 | **12.6** | 935.2 | 49.9 |

The ragged size N = 1,000,003, labelled "2^19" in the raw table, gives the same picture.

## Intel Arc B580 (BMG), N = 2^24

Level Zero on Windows.  The benchmark driver has no Intel contender yet, so these are Crisp's own
times.  They are the reference for the BMG tuning.

| workload | best | `:auto` |
|---|---|---|
| scan, f32 inclusive | 536.8 | 536.8 |
| scan, u32 exclusive | 473.6 | 473.6 |
| CSR, uniform 1 / 32 | 643.8 / 169.1 (`:thread`) | 645.6 / 169.2 |
| CSR, uniform 128 / 256 / 1000 | 161.7 / 164.6 / 195.1 (`:thread`) | 226.9 / 207.5 / 199.0 |
| CSR, power law | 695.2 (`:warp`) | 744.7 |
| CSR, giant | 1245.5 (`:flat`) | 332475 |
| flags, all distributions | 595–731 | (one strategy) |
| offsets-from-flags | 356–500 | (one strategy) |

On the BMG, `:thread` stays fastest up to an average of 1000.  The `:auto` thresholds (64 1024) were
chosen on the H100, so on the BMG `:auto` gives up to 1.4x at averages of 128–256.  Per-backend
thresholds are a follow-up.

## Using it

| your data | write |
|---|---|
| CSR offsets, lengths roughly regular | `(reduce-segments #'+ vals offsets 0.0 out)` (`:auto`) |
| CSR offsets, lengths may be skewed | `(reduce-segments #'+ vals offsets 0.0 out :strategy :flat)` |
| head flags | `(reduce-segments-by-flags #'+ vals flags 0.0 out :count c)` |
| a prefix sum | `(scan-vec #'+ xs 0.0 ys)`, `:exclusive` / `:reverse t` as needed |

- All take any associative binop; a scan's need not be commutative.
- All are differentiable for `+`.
- `:flat`, `scan-vec` and the flags forms take 32-bit elements.
- Language reference: [writing-crisp.md](../docs/writing-crisp.md) section 19.

## How it got here

At the first benchmark the H100 scan took 415.6 µs.  It now takes 89.5 µs, after two changes:
- **Coalesced loads.**  Each warp walks a contiguous range of the data, 32 x V elements a round, so
  a warp's loads are contiguous.  Before, each thread walked its own contiguous run, so neighbouring
  lanes read far-apart addresses.
- **A tuned per-lane count V:** 4 for scans, 8 for the flags forms and `:flat`.

`:flat` is new in the same step.  Without it, giant CSR took 10 ms under the best fixed strategy; with
it, 170 µs.  Full tables of every step, including the V sweeps, are in
[scan.md](../tests/spec/228-scan/scan.md), "Step 6".

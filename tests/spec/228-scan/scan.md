# Endeavour 228 -- scan, and segmented reduction on top of it

Opened 2026-12-25, branch `scan`.  Agreed with Chris the same day: segmented reduction is the next 1.0 item
(it had been left off the 1.0 list), and it is scoped as **scan first, then segmented reduction built on it**.
1.0 order after this: def-parameter, DLPack, sorting (radix sort reuses the scans).

## Why scan first

What exists today (2026-12-25):

| form | status | note |
|---|---|---|
| `reduce-warp`, `reduce-workgroup`, `grid-reduce!` (+ strategies), `reduce-vec`, multi-variable | ✅ | one result per warp / workgroup / launch |
| `look-back-scan` (endeavour 201) | ✅ | a building block: thread i of tile t gets the prefix of ITS OWN value over earlier tiles |
| `exclusive-scan-workgroup`, `inclusive-scan-workgroup` | 📝 | ideal_001 "Filtering / Prefix-Sum Scan" |
| `global-exclusive-scan`, `global-inclusive-scan` | 📝 | |
| `segmented-reduction` | 📝 | ideal_001's sketch: one atomic per element, plus two hand-written prep passes |

The ideal_001 sketch shows why the segmented API is poor:
- The author must first scan the flags, and the scan forms do not exist.
- The author must count the segments to size the output.
- Every element then does an atomic on its segment's slot: a long segment serialises on one address, a float
  result is not deterministic, and only operators with an atomic (+, min, max; others through CAS) work.

Scan sits under three 1.0 items: segmented reduction, filtering / stream compaction, and radix sort (the
endeavour 200 sort contest wrote its digit scan by hand).

## Plan (TDD, steps)

1. **Measure the gap.**  Write real kernels with TODAY's API and record what can't be written, or can't be
   written well.  That becomes the spec for the new forms.  Candidates:
   - CSR offsets, one workgroup per segment (EmbeddingBag-style sum);
   - one warp per segment (short segments), one thread per segment (tiny segments);
   - row-wise matrix sum (uniform segments);
   - a segment longer than one workgroup;
   - skewed lengths;
   - the flags form (needs a scan);
   - a hand-written workgroup scan and warp scan (how much boilerplate?).
2. **Warp and workgroup scans**, inclusive and exclusive, with their VJPs.
3. **Global scan**: workgroup scan + `look-back-scan` (and the per-workgroup mode 201 deferred to its phase 2).
4. **Segmented reduction over offsets**, strategy by segment length (thread / warp / workgroup per segment;
   an atomic or two-stage path for segments longer than a workgroup).
5. **The flags form** as scan + offsets, replacing the ideal_001 sketch.
6. **Metal** (BMG + H100) and a benchmark against CUB's segmented reduce / torch_scatter.

### API direction (proposed, to be confirmed by step 1)

Segments described by **offsets** (CSR row pointers) as the primary form:
- What the ML side uses: PyTorch `EmbeddingBag` offsets, `segment_csr` (torch_scatter), ragged batches, SpMV.
- Fits DLPack, which is next.
- The segment count is free (`length - 1`), so the author's counting pass disappears.
- The flags form is one scan away from offsets.

## Testing note

The hoist harness gives every global vector 4 elements, filled 0..N-1.  So metal specs that need real
segment data GENERATE it in the kernel (offsets from a formula, values from the index) and check against a
naive computation in the same kernel, reporting a count of bad results -- the 225 FFT specs' pattern
(225/12).  Kernels with realistic signatures (an offsets vector input) are compile-checked.

## Step 1 findings (2026-12-25)

Kernels: `put_temp_files_here/228/gap/` (compile-only, both targets) and two metal baselines in this dir.

**F1 -- expressible today, and correct on the BMG.**
- `01-today-segment-sum-wg-per-segment-metal`: CSR offsets, one workgroup per segment, the workgroups
  striding over the segments (so the launch need not be sized from the offsets), 64 skewed segments:
  `res 0 65 2 3`.
- `02-today-global-inclusive-scan-metal`: a whole-vector inclusive scan = a hand-written workgroup scan +
  `look-back-scan` of each workgroup's total, 4096 elements: `res 0 4097 2 3`.
- G2 (one warp per segment, `reduce-warp`), G7 (warp scan by `shuffle-up`), G8 (workgroup scan) compile
  for SPIR-V and PTX.

**F2 -- but only as boilerplate, and the slow way.**
- 01 is ~20 lines of index math for what should be one form.
- 02's hand scan is Hillis-Steele in shared memory: 8 rounds x 2 barriers, no shuffles.  A built-in would
  scan in registers per warp, then scan the warp totals.
- 02 makes every lane publish the SAME workgroup total to `look-back-scan` (per-thread only, 201 phase 1):
  256x the status words and traffic a per-workgroup look-back needs.

**F3 -- a hand-written scan's gradient is SILENTLY wrong (BUG 073, open since 175).**  The G8 shape on 4
elements, `VERIFY-AUTODIFF` on the BMG: `analytical=1.0 numerical=2.0`.  It compiles under
`--differentiate` with no warning.  The backward pass reverses one thread's instructions and cannot see the
cross-thread edges through scratch.  Built-in scans with a semantic VJP (the adjoint of a scan is a scan
in the opposite direction) are the only way to a correct gradient.  (Probe:
`put_temp_files_here/228/gap/98-probe-hand-scan-grad.crisp`.)  The segment sums' gradient (through
`reduce-workgroup`'s VJP) is NOT yet checked.

**F4 -- not expressible today.**
- A scan with any operator but `+` across workgroups: `look-back-scan` is a sum of 32-bit values.
- A segmented scan across workgroups (its operator carries a flag), so the FLAGS form of a segmented
  reduction whose segments cross a workgroup boundary.
- One segment split over several workgroups, except through atomics (`+`, `min`, `max` only; float
  results not deterministic).
- Load balance under skew: one workgroup per segment gives a 1-element segment a whole workgroup.
  (Performance, unmeasured.)

**F5 -- ideal_001's scan sketch** scans a shared vector in place, with `+` only.  That does not match the
reduce family, which reduces a per-thread VALUE with any binop and an identity.  Its exclusive example
(`#(3 2 7 1) => #(3 5 12 13)`) is an inclusive result.

## Step 2 -- scan-warp and scan-workgroup (2026-12-25)

```lisp
(scan-warp      fn v identity [:inclusive | :exclusive] &key total)
(scan-workgroup fn v identity [:inclusive | :exclusive] &key total local-scratch-vec)
```

**Lowering** (overlay, for src/analysis/ops.lisp):
- `scan-warp`: Kogge-Stone in registers -- log2(warp) rounds of `shuffle-up`, the lower lane's value
  combined on the LEFT (non-commutative binops keep lane order).  The total is the last lane's value,
  broadcast with `shuffle`; `:exclusive` shifts up one more lane, lane 0 taking the identity.
- `scan-workgroup`: each warp scans itself (same mode) and stores its total in shared scratch; after a
  barrier every thread folds the EARLIER warps' totals left to right and combines that on the left of its
  own value; `:total` folds them all; a trailing barrier makes reuse in a loop safe.  Its scratch is
  supplied by the 176 implicit-scratch machinery (typed from the identity) when left out.
- IR checked by hand: BMG spec 13 has the shuffle-up loop, the total's broadcast, 2 `ControlBarrier`;
  spec 11 has 3 shuffles.  PTX spec 13: 2 `bar.sync`, `shfl.sync.up` unrolled for 32 lanes, 1 `shfl.sync.idx`.

**Uniformity.**  The scanned variable becomes divergent (its `set!` of a lane-varying value does that); the
`:total` is marked `:warp-uniform` (scan-warp) / `:uniform` (scan-workgroup), so a collective may be gated
on it (specs 17, 18).

**VJP (+ only)** (overlay, for src/autodiff.lisp).  For an inclusive scan x_adj[j] = T - excl[j] (T the
total of y_adj, excl its exclusive scan); for an exclusive scan x_adj[j] = T - incl[j].  So the backward is
the OPPOSITE-mode scan of the adjoint, subtracted from its total.  A `:total` adds the sum of its adjoints
to every x_adj.  The scans are in `*ad-versioned-reductions*` (BUG 100), so the backward's primal replay
re-runs them: spec 34 (a nonlinear use) got the PRE-scan value without it -- 40.3 against 873.58.

**Results (BMG).**  Specs 10-18 metal: all pass.  Gradients: 30 = 62.0, 31 = 125.0, 32 = 14.0,
34 = 873.58, 35 = 2642.48 (each the derived value).  Errors 01-05 refused with their messages.  Unit
398/398, negative 545/545, 175 / 176 / 212 unchanged (82, 30, 12).

**Follow-ups (not 1.0-blocking).**
- `scan-workgroup` folds the warp totals serially (<= local size / warp reads per thread).  A second-level
  scan-warp of the totals is faster for big workgroups.
- SPIR-V has native subgroup scans for + / min / max (`OpGroupNonUniformIAdd` with InclusiveScan /
  ExclusiveScan); a fast path for those.
- A min / max scan VJP (needs the forward's argmax lanes).

## Decisions log

Agreed with Chris 2026-12-25 (all five step-1 recommendations):

- **D1 -- value-shaped scans like the reduce family.**  `(scan-warp fn v identity ...)`,
  `(scan-workgroup fn v identity ...)`: any binop, a per-thread value, an identity; afterwards each thread's
  `v` is its prefix.  Replaces ideal_001's vector-in-place sketch.
- **D2 -- one form per level, `:exclusive` as a keyword**, inclusive by default (not two names each).
- **D3 -- `:total`** names a variable that receives the scan's total (the workgroup's / warp's), in every thread.
- **D4 -- `scan-vec`** for a whole vector, mirroring `reduce-vec`, over a per-workgroup look-back generalised
  to any binop.  32-bit values first (today's status word packs tag << 32 | value bits); 64-bit a follow-up.
- **D5 -- `(reduce-segments fn vals offsets identity out &key strategy)`** over CSR offsets, the strategy by
  segment length.
- **D6 -- what the binop must satisfy** (2026-12-26).  A scan's binop must be ASSOCIATIVE; it need not be
  commutative (the lowering always combines earlier values on the left; specs 12 and 15 hold it to that).  A
  reduction's binop must be associative AND commutative: `reduce-warp`'s butterfly (`shuffle-xor`) puts a
  later lane on the left in half the lanes.  Decided: DOCUMENT this (writing-crisp, ideal_001) at endeavour
  end, rather than make the reductions order-preserving (a shuffle-down tree + broadcast, one more shuffle:
  a future direction).  Matters for step 4: `reduce-segments`, built on the scan, accepts order-dependent
  binops that `reduce-warp` does not, and its docs say so.

## Step 3 -- `scan-vec`: design (proposed 2026-12-26, for review)

- **S1 Surface.**  `(scan-vec fn vec identity out [:inclusive | :exclusive] &key reverse)`, reduce-vec's
  argument order.  `out` may be `vec` itself (in place).  Any global-size and local-size: every element is
  covered (global-size stays the author's intent).  `:reverse t` scans from the end, defined as
  flip-scan-flip (JAX's `reverse=True`): out[i] combines x[N-1] .. x[i], later elements on the LEFT.
- **S2 Partition.**  Each workgroup owns one contiguous chunk, chosen by its `ordered-workgroup-id` ticket
  (that makes the look-back deadlock-free).  Each thread owns a contiguous run of R = ceil(N / (NT * L))
  elements.  Steps:
  1. Fold the run in order: the thread's aggregate.
  2. `scan-workgroup` the aggregates, `:exclusive` with `:total`.
  3. Look back over the earlier workgroups' totals: the workgroup's prefix.
  4. Walk the run again, combining and writing `out`.
  Ordered at every level, so any associative binop works (D6).  Traffic: the input is read twice and `out`
  written once.  With R = 1 the second read is a cache hit.  Tuning goes to step 6: a striped load through
  shared memory, holding the run in registers.  A workgroup whose chunk is past the end still publishes the
  identity, so later workgroups are not left waiting.
- **S3 The look-back.**  An internal per-workgroup form, `%look-back-workgroup fn value identity tile`, for
  any binop and a 32-bit value.  It keeps 201's status word (`tag << 32 | bits`) and epoch scheme.  It
  differs in three ways:
  - one status word per workgroup (`:match-num-workgroups`), not one per thread;
  - thread 0 walks back, then broadcasts the prefix through local memory;
  - earlier aggregates are combined on the LEFT.
  It is not public yet.  201 phase 2's per-workgroup mode can expose it later.  A parallel warp-wide
  look-back is a step-6 tuning item.
- **S4 Autodiff.**  `+` only, as in step 2.  The VJP is the same scan on the adjoint, the other way round:
  vec_adj += scan-vec(+, out_adj, :reverse (not reverse), same mode).  It is linear and needs no primal
  value, so the backward kernel never replays a forward look-back, which would deadlock (201's LIMIT).  In
  place, it is exactly fft!'s pattern (`%225-fft-vjp`).  The backward needs `:reverse` anyway, so S1 makes
  it public.
- **S5 Types.**  uint, int and float elements.  64-bit values are refused with a message naming the
  follow-up (D4).
- **S6 Limits refused.**  A scan-vec under divergent control is refused by the barrier checks.  A scan-vec
  inside a loop: a fast workgroup's second iteration could read the epoch before the last workgroup bumps
  it, so it is refused (one call per launch per occurrence, as for look-back-scan).
- **S7 Testing.**  The hoist harness's vectors have 4 elements, so the metal specs vary the launch shape
  over 4 elements:
  - L=1, G=4: four workgroups, a 4-long look-back chain;
  - G=2: R=2;
  - G=8, L=2: workgroups past the end;
  - in place, exclusive, non-commutative, reverse.
  Real sizes are covered by the step-6 benchmark.

## Step 3 -- as built (2026-12-26)

Overlay: put_temp_files_here/228/patch/overlay-228d.lisp, then 228e, which supersedes two functions.
- `%228-normalize-scan-vec-form` canonicalises the form to `(scan-vec fn vec id out :mode m :reverse r
  :%accumulate a)`.
- `%228-look-back-workgroup-form` is the per-workgroup look-back, for any binop.
- `%228-scan-vec-expand` is the lowering.
- `%228-scan-vec-check-types` and `%228-analyze-scan-vec` check and analyze it.
- A Pass-1 `scan-operator` method scans the same expansion, so the ticket, status and epoch scratch and
  the inner scan-workgroup's implicit scratch become kernel arguments.
- `%228-vjp-scan-vec` is the VJP.
- The registrations and `*warp-collective-operator-names*` gain SCAN-VEC.

Decisions taken while building it:
- **S2 revised: split over workgroups first.**  The chunk per workgroup is C = ceil(N / NT), and the run
  per thread is R = ceil(C / L).  This balances the workgroups, and it lets 4 elements reach 4 workgroups
  of 32 in the metal specs.
- **The scanned variable is `scan-vec-agg`, not `%sv-agg`.**  The inner scan-workgroup's implicit scratch is
  named after it, and the hoists print that name as a C++ identifier, so a `%` broke the L0 hoist.
- **Open question 1 settled: the gradient of `out` (`OUT_GRAD`) is only read, never written.**
  `OUT_GRAD` is the read-only seed.  The VJP emits
  `(scan-vec #'+ OUT_GRAD 0.0 VEC_GRAD mode :reverse (not r) :%accumulate t)`, which reads it and
  atomic-adds into `VEC_GRAD`, as every input read does.  There is no copy and no overwrite.  The
  internal key `:%accumulate` is used only by the VJP and is not documented.
- **In place is refused under --differentiate** (errors/06).  When `vec` is not a differentiable input,
  the VJP is inert.
- **Open question 2: `:reverse` stays public** (S1, agreed).
- **S6, the loop refusal, is NOT built.**  The analyzer has no loop-depth tracking.  This is the same
  documented limit as look-back-scan: one call per launch per occurrence.  Two calls in sequence are fine
  (spec 48).
- **Step-2 limit found (follow-up): partial warps.**  scan-workgroup, like reduce-workgroup, assumes the
  local size is a multiple of the warp size.  The warp total comes from the last lane.  So metal specs use
  workgroups of 32 or more.

Results (BMG):
- **Specs:**
  - metal 40-48: buffers exact (`0 1 3 6`, `0 0 1 3`, in place, idle workgroups, last-nonzero `0 0 1 2`,
    reverse last-nonzero `1 1 2 3`, reverse exclusive `6 5 3 0`, one workgroup, two calls);
  - errors 06-12: refused with the intended messages;
  - VERIFY-AUTODIFF: 50 = 24.0, 51 = 40.0, 52 = 43.0 (300 elements, R = 5), analytical = numerical.
- **Suites:**
  - 228: 42/42 in the default phase and 42/42 under --differentiate;
  - related E2E: 201 6/6, 175 82/82, 176 30/30, 178 24/24, 181 10/10;
  - unit 398/398, negative 552/552.
- **IR, checked by hand:**
  - forward: 4 `ControlBarrier` (ticket, scan-workgroup x2, look-back broadcast), 2 `atomicrmw` (ticket,
    epoch), 2 atomic loads, the status stores;
  - backward kernel: one scan-vec only (4 barriers, ticket, epoch, `atomicrmw fadd` into `A_GRAD`).  The
    forward look-back is NOT replayed.

Real-size check (BMG, 2026-12-26): put_temp_files_here/228/realsize/run.py, using the reduction fixture.
- **Coverage:**
  - kernels: + inclusive (uint), reverse exclusive (float), last-nonzero exclusive, reverse max;
  - local sizes 256 and 64;
  - N = 1, 255, 256, 1000, 65543 and 2^20;
  - 1, 7, 64 and 512 workgroups.
  Each case runs 7 launches on the same zero-once scratch, then a relaunch with new inputs.  The outputs
  are poisoned before every launch, and every element of both readbacks is checked against a host scan.
- **Result: 192/192 correct, BAD CASES 0.**  This covers the ticket reset and the epoch across launches,
  and runs of thousands of elements per thread.
- **Timing (indicative only; the benchmark is step 6):** 2^20 uint at 512 workgroups takes about
  48-56 us.  That is about 12 MB of traffic (two reads, one write), about 230 GB/s.  With few workgroups
  the long serial runs dominate (1 workgroup: 790 us).

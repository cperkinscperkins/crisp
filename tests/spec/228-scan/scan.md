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

## Step 4 -- `reduce-segments`: design (proposed 2026-12-26, for review)

```lisp
(reduce-segments fn vals offsets identity out &key strategy)
;; out[s] = fn-fold of vals[offsets[s] .. offsets[s+1]), left to right; an empty segment gives identity.
;; S = (length~ offsets) - 1 segments; out has at least S elements.
```

**R1 -- the contract.**
- `fn` must be associative only (D6): every strategy folds a segment left to right, so `last-nonzero`
  and other order-dependent binops give the in-order answer.  Deterministic for a given strategy.
- `offsets` is CSR row pointers: an integer vector (uint, int, ulong or long: PyTorch offsets are
  int64), non-decreasing, `offsets[S] <= (length~ vals)`.  Not checked at runtime (documented).
- `vals` and `out` share the identity's element type.  Unlike scan-vec there is no status word, so any
  scalar type works (64-bit included).
- `out` must not be `vals` (refused): another workgroup may still be reading the element being written.
- Any launch size: each strategy strides over the segments.  Like the other collectives, it must be in
  non-divergent code, and the local size must be a multiple of the warp size.

**R2 -- the strategies** (each one segment per worker, the workers striding over the segments):

| strategy | worker | inside a segment | collectives |
|---|---|---|---|
| `:thread` | one thread | serial fold | none |
| `:warp` | one warp (`warp-id`, a warp-uniform loop) | rounds of W*K consecutive elements: lane l folds its K in a row, then `scan-warp ... :total`; acc = fn(acc, total) | shuffles only |
| `:workgroup` | one workgroup | each warp takes a contiguous 1/nw of the segment in rounds (as `:warp`); then ONE `scan-workgroup ... :total` of the warp aggregates (lane 0 holds it, the other lanes the identity) | 2-3 barriers per segment |

K (items per lane per round) starts at 4, an internal constant, to be tuned in step 6.  Each lane's K are
consecutive, so the order is kept; each round is still a coalesced span of W*K elements.  A `scan-* :total`
is used as an ORDERED reduction: `reduce-warp`'s butterfly is not order-preserving (D6).

**R3 -- the default, `:auto`.**  The compiler can't know the lengths, so `:auto` picks at RUNTIME, by
the average length N/S (both uniform: `length~`).  The provisional thresholds are <= 4 for `:thread`,
<= 1024 for `:warp`, and `:workgroup` above that, to be tuned in step 6.  All three paths are compiled
into the kernel.  The branch is uniform, so the collectives inside stay legal.  An explicit `:strategy`
compiles only one path.  The average is a poor guide when the lengths are skewed, which is one reason for R4.

**R4 -- deferred: a load-balanced `:flat` strategy** for heavy skew (one giant segment among tiny ones;
F4).  It would partition the ELEMENTS evenly over the workgroups.  Each workgroup would write its
interior segments directly and pass its two boundary partials on.  The pass-on would be either:
- atomics, which limit fn to + / min / max and are not deterministic for floats; or
- a look-back over the segmented operator (flag, value), which needs a flag bit in the status word.
Recommendation: not in step 4.  CUB's `DeviceSegmentedReduce` (one block per segment) and torch_scatter's
`segment_csr` have no load balancing either, so step 6 compares like with like.  A segment longer than a
workgroup is already correct under `:workgroup`; it is just serial on one workgroup.  Record `:flat` as a
follow-up, and build it only if step 6 shows the skew cost.

**R5 -- VJP (+ only, like the scans).**  vals_grad[i] += out_grad[s] for each i in segment s: the same
partition, broadcasting instead of folding, `atomic-add!` into `VALS_GRAD` (the X_GRAD convention).
- Refused: any other fn ("supported only for +"; min / max need the argmax, a follow-up, as for the
  scans).
- :inert if `vals` is not an input.
- The backward uses the strategy the forward used; `:auto` re-decides by the same N/S.

**R6 -- multiple values** (sum and count together, as `reduce-workgroup` allows): not in step 4.  A mean
is the sum plus a division by `offsets[s+1]-offsets[s]`, which the author can write.

**R7 -- lowering.**  Analyzed like `scan-vec`: a normalizer, type checks, an expansion analyzed in
place, `scan-operator` methods so pass 1 sees the scratch, a VJP, and a `*warp-collective-operator-names*`
entry.  No new scratch for `:thread` / `:warp`.  `:workgroup` uses `scan-workgroup`'s implicit scratch.
- Risk to check first: that the `:warp` loop, bounded by a length read at a `warp-id` index, analyzes
  as warp-uniform (endeavour 194's join suggests it does).  If not, the warp's segment index goes
  through `to-warp-uniform`.

**R8 -- testing.**
- **4-element metal specs** (the harness fills vals 0..3 and offsets 0..3, so S = 3 one-element segments,
  out = 0 1 2): plumbing only, one spec per strategy plus `:auto`; non-commutative `last-nonzero`; a float
  case; a two-call spec.
- **A real-data metal spec in one workgroup:** thread 0 writes skewed offsets (including empty segments)
  into a scratch vector, then `sync-workgroup`, then `reduce-segments`.  A naive in-kernel check counts
  the bad results (the 225/12 pattern).
- **VERIFY-AUTODIFF:** offsets 0..N-1 give one-element segments, checking the + VJP's indexing for each
  strategy.
- **Error specs:** a non-+ VJP; out = vals; a non-integer offsets; identity type; a matrix; a bad
  strategy keyword; divergent code.
- **The real check is real-size on the BMG** (the step-3 driver, extended to generate CSR offsets):
  - distributions: uniform lengths 1 / 32 / 1000; skewed (power-law, with empties); one giant segment;
    all empty;
  - every strategy, at local sizes 256 and 64;
  - every out element checked on the host.
- **CUDA metal:** in the one H100 batch with step 3's specs 40-48 and 53.

## Step 4 -- as built (2026-12-27)

Agreed with Chris 2026-12-27: the design above as proposed (R1-R8), `:auto` the default, `:flat` deferred.

**Lowering** (overlay 228f / 228g, for src/analysis/ops.lisp and src/autodiff.lisp).
- Analyzed like `scan-vec`:
  - a normalizer: `:strategy`, plus the internal `:%broadcast`;
  - type checks;
  - an expansion analyzed in place;
  - `scan-operator` methods for pass 1;
  - a `*warp-collective-operator-names*` entry;
  - a VJP.
- The workers stride over the segments, so any launch size works.
  - A workgroup's linear id comes from `get-workgroup-id` 0..2, so a workgroup index is uniform.
  - A global warp is `wg * warps + warp-id`.
- `:warp` broadcasts the segment bounds with `to-warp-uniform` (one 64-bit shuffle pair per segment).  A
  read at a warp-uniform index is only `:unknown` to the uniformity analysis (`semantic-aref` joins
  `:uniform` only), and the round loop around its `scan-warp` was refused without it (probe
  `put_temp_files_here/228/seg/p2.crisp`).  `:workgroup`'s bounds are read at a workgroup-uniform index,
  which the analysis already accepts.
- A decreasing offsets pair is treated as an empty segment (the end is clamped to the begin), not a
  2^64-trip loop.
- `:auto` computes a uniform strategy code from N <= 4S / N <= 1024S and runs one of the three bodies
  under `when`; an explicit strategy compiles one.
- The VJP emits `(reduce-segments #'+ OUT_GRAD OFFSETS IDENTITY VALS_GRAD :strategy S :%broadcast t)`.
  That is the same partition, with each worker's threads striding over the segment and `atomic-add!`ing
  `out_grad[s]`; no collectives.

**A gradient gap found and closed by refusal (decided, logged here).**  The first gradient specs built
their offsets in workgroup scratch (VERIFY-AUTODIFF passed only float vectors).
- On the BMG the gradient was 0.0 against a numerical 1.0.
- The backward kernel re-reads the offsets but does not replay the forward writes that computed them.
  The forward's `store i32 177` is absent from `_grad`, and workgroup scratch starts empty in every
  launch.  It is the BUG 177 family: 149's replay reaches scratch TILES only.
- Decision: the VJP REFUSES offsets that are not a kernel input ("are not a kernel input"; errors/21).
  A silently wrong gradient is the worst outcome.
- The runner now passes 32-bit integer vector inputs, so the gradient specs take real `uint` offsets:
  - `tests/verify-autodiff-runner.lisp`: the vector case carries `:uint32` / `:int32`, and
    `%vad-write-int-vector` writes them.  Edited directly: the runner is loaded lazily, after the
    overlay.
  - `overlays/spec-runner-overlay.lisp`: `%vad-elem-bytes-of-type` names uint / int elements.
  - Float and half vectors keep their old writers.  195/06 is the only other VAD spec declaring an
    integer type, and its integer is not an input vector.

**Specs.**
- 60-67 metal: one workgroup builds skewed CSR data (empty segments included) in workgroup scratch,
  runs reduce-segments, and thread 0 counts the wrong results.
  - 60/61/62: each strategy;
  - 63/64/65: `:auto` landing on each path (average lengths 1.5 / 80 / 1333);
  - 66: `last-nonzero` through `:warp` and `:workgroup`;
  - 67: float.
- Negative control: the same kernel with a wrong expected value reports 40/40 wrong, so the check is
  live.
- 68 metal: the VJP's broadcast body per strategy, on the harness (`d: 0 2 4 3` each).
- 70-73 VERIFY-AUTODIFF with uint offsets `0 50 50 177 200`:
  - 70 (`:warp`): an element inside a segment, 1.0 = 1.0;
  - 71 (`:workgroup`): an element in no segment, 0.0 = 0.0;
  - 72 (`:thread`): the last element of segment 0, 1.0 = 1.0;
  - 73: `:auto` on CUDA (H100 batch).
- errors 13-21:
  - 13: a non-+ VJP;
  - 14: out = vals;
  - 15: float offsets;
  - 16: identity type;
  - 17: a matrix;
  - 18: a bad strategy;
  - 19: divergent code;
  - 20: half under `:warp` ("combines lanes with shuffles");
  - 21: scratch offsets under `--differentiate`.

**IR, checked by hand (PTX, h100).**
- `:warp` (61): no workgroup barrier (its 2 `bar.sync` are the spec's own); `shfl.sync.up` for the
  warp scan; 5 `shfl.sync.idx` (the round total, and the two 64-bit bound broadcasts).
- `:workgroup` (62): 4 `bar.sync` (the spec's 2 + `scan-workgroup`'s 2); no `to-warp-uniform`.
- The broadcast (68): atomics only, with no shuffles and no barriers.

**Real-size check (BMG, 2026-12-27).**  Driver: `put_temp_files_here/228/segsize/run.py`.  It runs on a
private copy of the reduction fixture with an `init=file` input, so the CSR offsets are real data.
- **Coverage:**
  - kernels: uint `+`, uint `last-nonzero` and float `+`, under each of the four strategies, at local
    sizes 256 and 64 (24 kernels);
  - N = 2^20, six distributions: uniform 1 / 32 / 1000; power-law (8421 segments, 20% empty, up to
    50000 long); "giant" (one 524288-element segment among 174762 three-element ones); all-empty
    (1000);
  - 1, 64 and 512 workgroups.
  Each case runs 7 launches, then a relaunch with new values; outputs are poisoned before every
  launch; every out[s] of both readbacks is checked against a host fold.
- **Result: 432/432 correct, BAD CASES 0.**
- **Timings** (indicative; `timing-512.txt`): uint `+`, 512 workgroups, local size 256, microseconds:

  | strategy | uniform1 | uniform32 | uniform1000 | powerlaw | giant | allempty |
  |---|---|---|---|---|---|---|
  | thread | 25 | 8 | 55 | 1847 | 19011 | 4 |
  | warp | 858 | 31 | 14 | 354 | 3252 | 5 |
  | workgroup | 31465 | 1009 | 37 | 249 | 5242 | 25 |
  | auto | 26 (thread) | 32 (warp) | 16 (warp) | 354 (warp) | 3261 (warp) | 25 (workgroup) |

- **What the timings say, for step 6:**
  - `:auto` picks the best path at averages 1 and 1000.  At 32 `:thread` beats `:warp` 4x, so the
    first threshold (4) is too low.
  - Under skew, one worker per segment is ~200x slower on "giant" than on the same N in uniform
    segments (3.3 ms vs 16 us).  The power-law case loses ~20x.  That is the measured case for R4's
    load-balanced `:flat`.
  - `:workgroup` at local size 64 beats 256 on many short segments (its per-segment barriers).

**Suites (2026-12-27):** 228 64/64 default and 64/64 under --differentiate; 201 6/6, 175 82/82, 176 30/30;
195 11/11 under --differentiate (the control for the runner change); unit all pass; negative 561/561.

**BUG 216 filed (2026-12-27, agreed with Chris).**  The gradient gap above is the general one: the
backward kernel does not replay a scratch VECTOR the forward filled with `set!` (tiles are replayed).
Because a differentiable kernel's inputs are read-only, forward scratch can always be rebuilt (by replay
or a checkpoint), so it is a fixable bug, not a limitation.  The refusal (errors/21) stays until it is
fixed.

## Step 5 -- the flags form: design (proposed 2026-12-27, for review)

The flags form: `flags[i] != 0` marks element i as the first of a segment ("head flags", as in CUB
and thrust).  Element 0 always starts a segment, flagged or not.  The segment count S is the number
of heads, known only at run time.

**The core constraint.**  To turn flags into offsets, every head needs its segment number k, which
is an exclusive scan of the flags.  Head i then writes `offsets[k] = i`.  The segments' reduction
reads offsets that OTHER workgroups wrote, and Crisp has no grid-wide barrier.  So "scan, then
reduce" over offsets is TWO launches.  One launch needs a single-pass algorithm instead.

**F1 -- two launches (recommended now).**
```lisp
(offsets-from-flags flags offsets count)              ; kernel 1
(reduce-segments fn vals offsets identity out
                 &key strategy segments)              ; kernel 2: :segments is new
```
- `offsets-from-flags`:
  - flags: a uint / int vector (bool when a bool vector exists); offsets: a uint vector of at least
    S + 1 elements (N + 1 always suffices); count: a uint cell;
  - built on `scan-vec`: the exclusive scan of the head bits gives each head its k, and head i writes
    `offsets[k] = i`;
  - the thread holding element N - 1 writes `offsets[S] = N` and `count = S`;
  - one launch, the scan-vec look-back plus a scatter.  Integer only: inert under --differentiate.
- `reduce-segments :segments n`: the segment count, when the offsets vector holds more than S + 1
  entries.  The default stays `(length~ offsets) - 1`.  Kernel 2 passes `(~ count)`, so the count
  never makes a host round trip.  It must be uniform (a cell read is).
- Why it is a good API anyway: the offsets are REUSABLE.  An embedding-bag, a GNN layer or a ragged
  batch reduces many value vectors over one segmentation, so the conversion happens once.  The
  gradient path is the reduce-segments VJP already built, with offsets as a kernel input, so no
  BUG 216.
- Cost: an extra pass over the flags, and the offsets written then read.

**F2 -- one launch (proposed as a follow-up, with R4's `:flat`).**  `(reduce-segments-by-flags fn vals
flags identity out count)` as a single pass:
- Each workgroup owns a contiguous chunk of ELEMENTS, as scan-vec does, so it is load-balanced
  whatever the skew.
- It writes the segments that close inside its chunk directly.  The segment that spans the chunk
  boundary is finished from a look-back over the SEGMENTED operator,
  `(f1,v1) + (f2,v2) = (f1|f2, f2 ? v2 : fn(v1,v2))`, which is associative but not commutative.
- The output slot comes from a second look-back of the head counts.
- It needs the look-back to carry (flag, value) with a count beside it: more than today's 32-bit
  value + 32-bit tag, so two published words or a flag bit in the tag.
- That same segmented look-back is what R4's `:flat` needs for the OFFSETS form (each chunk finds its
  first segment by a binary search of the offsets).  So F2 and `:flat` are one piece of work.
  Step 4's real-size run measured why it matters: skew costs one-worker-per-segment ~20-200x.

**Recommendation: F1 in step 5.  F2 + `:flat` as one follow-up, sized by step 6's benchmark** against
CUB `DeviceSegmentedReduce` (offsets) and torch_scatter `segment_coo` (sorted keys).

**Other decisions.**
- A KEYS form (a sorted segment id per element, torch_scatter's `segment_coo` and PyTorch's
  `index_reduce` over sorted indices) is the flags form with `flags[i] = key[i] != key[i-1]`, and the
  output index IS the key, so no count scan is needed.  Recorded as a future direction, possibly
  F2's first customer; not in step 5.
- `offsets-from-flags` with fewer than S + 1 offsets: undefined (documented).  A `--runtime-checks`
  bound check is a follow-up.

**Testing (F1).**
- Metal (harness): cannot exercise it.  The harness fills flags with 0 1 2 3, so every element is a
  head, S = 4, and the 5 offsets do not fit its 4-element vectors.  Metal specs cover `:segments` on
  reduce-segments: offsets 0 1 2 3 with `:segments` 2 must leave out[2] untouched.  Kernel-1 specs are
  compile-and-IR checks.
- Real-size BMG: the segsize driver with a flags input (`init=file`) produces the offsets and count.
  The check compares offsets and count against the host, then feeds them to reduce-segments (two
  launches) and compares out.  Distributions: every element a head, a single head, the step-4
  power-law and giant, and random 1%.
- VERIFY-AUTODIFF: kernel 2 only, as in step 4.  Kernel 1 under --differentiate is inert, so a
  compile check is enough.
- Errors: flags not an integer vector; count not a cell; offsets not uint; `:segments` not uniform
  (refused, since it drives the strategy and the loops).

## Step 5 -- as built (2026-12-27): F1 and F2 in one pass

Chris approved F1 and asked for F2 to follow at once ("if you feel comfortable, just do them both in a
pass").  Both are built on ONE lowering, so they came together.

### The shared lowering (`%228-flags-expand`)

Both forms are a **segmented scan of the pair (c, v)**: c is the number of heads, v the fold of the
elements since the last head.  The combine is `(c1,v1) . (c2,v2) = (c1+c2, c2>0 ? v2 : fn(v1,v2))`.  It
is associative and not commutative, for any associative `fn` (D6).  scan-vec's shape, with elements (not
segments) split evenly over the workgroups, so the work is balanced whatever the segment lengths:

1. Each thread walks its run: (heads in the run, fold since the run's last head).
2. A segmented exclusive scan over the workgroup.  Kogge-Stone in registers per warp (two shuffle-ups a
   round), the warps' totals through local scratch, folded serially as scan-workgroup does.
3. A look-back over the earlier workgroups (scan-vec's protocol and epoch).  The pair needs **two status
   words per workgroup**, each `(tag << 32) | 32 bits`.  A reader takes a workgroup only when both words
   carry the same tag of this epoch, else it reads both again.  One tag per kind per epoch, so matching
   tags are one publication; no ordering between the two stores is needed.
4. Each thread walks its run again.  A head at j > 0 ENDS segment cnt-1, and the thread holding j writes
   it (only that thread).  The thread holding element N-1 writes the last segment, and the count.

The three users differ only in what step 4 writes and whether v is carried:

| form | v carried | step 4 writes |
|---|---|---|
| `(offsets-from-flags flags offsets count)` | no | `offsets[k]` = position of head k, `offsets[S]` = N, `count` = S |
| `(reduce-segments-by-flags fn vals flags identity out :count c)` | yes | `out[k]` = fold of segment k, `c` = S |
| its VJP (`:%broadcast t`, internal) | no | `vals_grad[j] += out_grad[segment of j]` (atomic-add!) |

Plus `reduce-segments ... :segments n` (F1's second half): the segment count when the offsets vector is
longer than S + 1, as offsets-from-flags leaves it.  Kernel 2 passes `(~ count)`.

### Calls made while coding (Chris away; listed for review)

1. **F1 does not use scan-vec.**  The design said "built on scan-vec of the head bits".  That needs a
   temporary vector of head bits and two passes.  The shared lowering does it in one pass with no
   temporary, and F1 is then F2's machinery without the values.
2. **Element 0 always starts a segment**, whatever its flag.  Every element is in exactly one segment, so
   the flags form cannot express an empty segment.  That is inherent: CSR offsets can.
3. **The offsets are uint and the count a uint cell, both required.**  The scan's counts are 32 bits.  The
   count is required because the offsets alone do not say where they end.
4. **Writes past the end are dropped, not made**: fewer than S + 1 offsets, or fewer than S results.  The
   VJP likewise skips a segment past the end of the gradient it reads.  Spec 89 uses this on purpose
   (5 segments, C of 4).  A `--runtime-checks` report of it is a follow-up.
5. **`reduce-segments-by-flags` has one key, `:count`, and no `:strategy`.**  It balances by elements, so
   there is nothing to choose; `:strategy` is refused (errors/32).
6. **Types.**  Flags: any integer type (uchar in spec 80).  Values: 32-bit uint, int or float, as
   scan-vec (the look-back carries 32 bits).  64-bit is the same follow-up as scan-vec's.
7. **`:segments`** must be an integer, and uniform for `:warp`, `:workgroup` and `:auto`, which loop over
   the segments with collectives inside.  A cell read such as `(~ count)` is uniform; so is a literal.
   `:thread` takes any count.
8. **Under --differentiate the flags must be a kernel input** (the BUG 216 guard, as for offsets).
   offsets-from-flags is integer-only: :inert.

Shared limits, not new: the local size must be a multiple of the warp width (scan-workgroup's).  A flags
form inside a loop has scan-vec's epoch hazard; the scan-vec loop refusal follow-up must cover all three.
vals and flags must have the same length.  That is a run-time fact, not checked (a `--runtime-checks`
candidate).

### Specs (80-91, errors/22-33)

The harness's 4-element vectors cannot hold real flags, so:

- **80-85 build their data in workgroup scratch** (one workgroup of 64), and thread 0 checks every result
  against a serial fold.  They use step 4's segment families as flags (the empty segments vanish).  80:
  sum, skewed, uchar flags.  81: last-nonzero (not commutative).  82: float, tiny segments.  83: two
  long ones.  84: offsets-from-flags.  85: offsets-from-flags, then reduce-segments `:segments (~ cnt)`;
  `out[S]` must stay untouched.  On the BMG: 0 33, 0 33, 0 48, 0 2, 0 34, 0 33, exact.  Negative control:
  80 with a check that adds 1 per element gave `33 33 2 3`.
- **86-87 run on four workgroups**, so the look-back carries.  The flags are the input (every element a
  head) or a never-written global scratch vector (zero: one segment over all four workgroups).  The
  workgroup that finishes last (`when-is-last-workgroup`) folds the results into `res`, so an unwritten
  result shows.  On the BMG: `6 14 321 7` and `14 40 321 4`, exact.
- **VERIFY-AUTODIFF.**  88 and 89 use 16 inputs over 4 workgroups, with flags `1 0 0 0 0 1 0 0 0 0 1 0 1 0 0 1`
  (five segments, C of 4).  88: element 13 (segment 3, whose index needs every earlier workgroup's count),
  1.0/1.0.  89: element 15 (segment 4, dropped), 0.0/0.0.  So a miscounted look-back moves an element
  across the line.  90: the same on CUDA (`[CUDA]`, H100 pending).  91: reduce-segments `:segments 2u`,
  at element 137, 0.0/0.0, where spec 70 without `:segments` gives 1.
- **errors/22-33** cover the following refusals:
  - float flags;
  - int offsets;
  - a count that is a vector;
  - a divergent `:segments`;
  - out = vals;
  - double values;
  - a non-+ VJP;
  - scratch flags under --differentiate;
  - divergent code;
  - a missing count;
  - `:strategy` on the flags form;
  - a float `:segments`.

  Each one's positive control (the kernel the message asks for) compiles among the probes and the specs
  above.

### IR (BMG, by hand)

- **Forward reduce-segments-by-flags (spec 88):** 6 shuffles: two a Kogge-Stone round, the totals, the
  shift.  4 barriers.  10 atomic loads/stores (two words per publication).
- **Backward:** the count-only pass, with 3 shuffles, 4 barriers, 6 atomics and one `atomicrmw fadd`
  into `A_GRAD`.
- `reduce-segments :segments (~ cnt) :strategy :auto` compiles: the cell read is uniform.

### Real-size check on the BMG (`put_temp_files_here/228/flagsize/run.py`)

**Setup**
- N = 2^20; the values are regenerated for a relaunch, and the flags come from a file.
- Kernels:
  - F2, for each fn (`+` uint, last-nonzero, `+` float) at local sizes 256 and 64;
  - F1, at 256 and 64;
  - reduce-segments `:segments` (each strategy, local 256).
    - Its offsets are N + 1 long with garbage past S, and its results vector is S + 64 long.
    - The 64 elements past S must stay poisoned.
- 8 distributions:
  - step 4's uniform1, uniform32, uniform1000, power-law and giant;
  - a single head;
  - random 1% heads;
  - heads only at 0 and N-1.
- Group counts: 1, 64 and 512.

**Result: 288/288 correct, BAD CASES 0.**  `results.txt` and `results-*.txt` are next to the script.

Time at 512 groups (µs).  The step-4 column is the best `reduce-segments` strategy on the same family
(its power-law has empty segments too):

| distribution | F2 + uint, L=256 | F2 + uint, L=64 | F1 offsets, L=64 | step 4 best |
|---|---|---|---|---|
| uniform1 | 66 | 59 | 51 | 25 (thread) |
| uniform32 | 65 | 50 | 40 | 8 (thread) |
| uniform1000 | 64 | 50 | 40 | 14 (warp) |
| power-law | 65 | 51 | 41 | 249 (workgroup) |
| giant | 65 | 53 | 42 | 3252 (warp) |
| single head | 64 | 50 | 40 | -- |

- **The point of F2 shows.**  Its time does not move with the distribution: about 50 µs at L=64, against
  step 4's 249 µs on power-law (5x) and 3252 µs on giant (60x).
- **It loses on regular data.**  With short regular segments it is 2-6x slower than step 4's best
  (8-25 µs).  It reads the flags as well as the values, and every thread's run is contiguous, so the
  lanes' loads are R apart and do not coalesce.  8 MB in 50 µs is about 160 GB/s, a third of the BMG.
- **Step 6 tuning item: a striped load** (lanes read adjacent elements through local memory, then each
  thread scans its run).  scan-vec has the same layout.  That, and `:flat` for CSR offsets (now the same
  machinery: offsets -> head flags is implicit), are sized by the step-6 benchmark.

### Fold note (overlay -> src, at endeavour end)

Take the LAST copy of each function in `overlays/crisp-compiler-overlay.lisp`.  These have more than one
copy, and the earlier ones are dropped:

- `%228-scan-workgroup-expand`, `%228-scan-vec-expand`, `%228-scan-vec-check-types`;
- `register-228-scan-analyzers` (4 copies) and `*warp-collective-operator-names*`;
- `%228-normalize-reduce-segments-form`, `%228-reduce-segments-expand`, `%228-reduce-segments-check-types`,
  `%228-analyze-reduce-segments`, `%228-vjp-reduce-segments` (3 copies);
- `%228-flags-expand` (228j supersedes 228h);
- the repeated `register-vjp` forms.

The step-5 source is in `put_temp_files_here/228/patch/overlay-228h.lisp`, `-228i` and `-228j`.

## Docs (2026-12-27, after step 5)

Written while step 5 was fresh (Chris: "Should we document this while it's fresh in your head?").
- **writing-crisp.md:**
  - new section 19, "Scans and segmented reductions": the binop rule (D6), all six forms, and which form
    to use, with the BMG timings.  Autodiff covers + only and the BUG 216 guard;
  - section 9 now states the reduction binop rule and points to 19.
- **ideal_001.md:**
  - *Segmented Reduction* and *Filtering / Prefix-Sum Scan* are rewritten as built, ✅;
  - *Binop-Type, Commutativity and Associativity* gains the scan contrast;
  - the HOF name index has the new names;
  - `find-indices` and radix sort (`block-scan-u`, `scan-histogram`) have pointers to the scans.
- **Removed from ideal_001: the 📝 sketches the value-shaped scans replace (D1).**  These were
  `prepare-for-scan--value` / `--index`, the vector-in-place `exclusive-` / `inclusive-scan-workgroup`
  (with its Blelloch sketch), the `global-*-scan-upsweep` / `-downsweep` orchestration, and the word-count
  example built on them.  `filter` / `filter-soa` stay 📝, with today's pattern pointed to.
- **Every example compiles** for SPIR-V (bmg) and PTX (h100).  The examples are in
  put_temp_files_here/228/docs/d1-d4.crisp.  The `max` kernels are refused under --differentiate, as
  intended.
- **Regenerated:** chapters (split-docs) and ideal_001_status.csv (84.0% implemented).  reference.md, the
  call graph, the globals and the specials wait for the overlay fold, since they read src.

## CUDA metal (H100, 2026-12-27)

Two rentals through pod-session.sh, each confirmed terminated, with no pods left.  Together about 11
minutes at $4.39/hr, about $0.80.
- **228-scan default phase on CUDA: 88/88.**  Every steps 3-5 CUDA buffer matches the BMG's, read by hand:
  - 40-48: `0 1 3 6`, `0 0 1 3`, in place `0 1 3 6`, idle `0 1 3 6`, `0 0 1 2`, `1 1 2 3`, `6 5 3 0`,
    `0 1 3 6`, two calls `0 1 3 6` / `6 6 5 3`;
  - 60-67: wrong = 0 everywhere; 68 `0 2 4 3` x3;
  - 80-87: `0 33`, `0 33`, `0 48`, `0 2`, `0 34`, `0 33`, `6 14 321 7`, `14 40 321 4`.
- **--differentiate on CUDA:**
  - 33 = 30.0 / 29.99997 and 73 = 1.0 / 1.0, pass;
  - the 14 BMG-pinned VADs fail with "forward compile failed" (the pod has no SPIR-V tools), as in step 2;
  - **53 and 90 fail with a RUNNER error, before any kernel runs**: "this kernel has a :global implicit
    scratch cell, which only the :l0 runtime can allocate today".  scan-vec and the flags forms keep
    their ticket, epoch and status words in :global implicit scratch.  The VAD runner's CUDA side never
    got the BUG 084 global-scratch path.  This is a test-tool gap, not a compiler bug: both kernels
    compile with --differentiate for PTX, and their forward runs pass on the same pod.
  - Patch proposed, not applied: put_temp_files_here/228/patch/vad-cuda-global-scratch.lisp.  It is the
    CUDA twin, using managed memory, zeroed once and freed at shutdown.
  - The first rental's diff-phase.sh kept only `tail -20` and lost the VAD lines.  It now prints them
    all and copies the log back (put_temp_files_here/228/pod/crisp-228-ad-h100.log).
- **Patch applied and verified (2026-12-27, Chris: "Yes, go ahead"):** tests/verify-autodiff-runner.lisp
  gets `cuda-bind-global-scratch-vector-arg` and `-cell-arg`.  The bind dispatchers take :cuda, the zero
  and free steps include CUDA, and `runtime-shutdown :cuda` frees before the context goes.  OpenCL is
  still refused.
  - Local L0 control: 228 --differentiate 88/88, every BMG gradient unchanged; 181 last-man 10/10.
  - H100, third rental: **53 = 43.0 / 43.0 and 90 = 1.0 / 1.0, PASS [cuda]**; 33 and 73 still pass.
    The phase is 74/88, the 14 misses all the BMG-pinned VADs (no SPIR-V on the pod).
  - Total for the three rentals: about 24 minutes at $4.39/hr, about $1.75.
- **Steps 3-5 are now verified on both BMG and H100**, forward and gradient.

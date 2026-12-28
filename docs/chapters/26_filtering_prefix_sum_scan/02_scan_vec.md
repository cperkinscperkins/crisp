# `scan-vec` ✅


```
(scan-vec fn vec identity out [:inclusive | :exclusive] &key reverse)
```

This scans a whole vector in ONE launch, mirroring `reduce-vec`.  It replaces the multi-pass
upsweep / downsweep orchestration this chapter once sketched.

```
(def-type f-vec (vector float :address-space :global :align :compact))

(def-kernel cumsum (xs &out ys)
  (declare #'(f-vec &out f-vec => nil)
           (global-size :set-to 65536)
           (local-size  :set-to 256))
  (scan-vec #'+ xs 0.0 ys))                       ; ys[i] = xs[0] + ... + xs[i]

(def-kernel suffix_sums_exclusive (xs &out ys)
  (declare #'(f-vec &out f-vec => nil)
           (global-size :set-to 65536)
           (local-size  :set-to 256))
  (scan-vec #'+ xs 0.0 ys :exclusive :reverse t)) ; ys[i] = xs[i+1] + ... + xs[N-1]
```

- **Launch:** any global size and local size.  Every element is covered: the global size stays the author's
  intent.
- **`out` may be `vec` itself** (in place).
- **`:reverse t`** scans from the end, defined as flip-scan-flip (JAX's `reverse=True`): `out[i]` combines
  `x[N-1] .. x[i]`, with later elements on the left.
- **Elements** are 32-bit: `uint`, `int` or `float`.  The look-back packs a value with a tag into one 64-bit
  status word, so 64-bit elements are refused for now.
- **At most one call per launch for each `scan-vec` occurrence.**  The look-back's status words carry an
  epoch that advances once per launch.  Two calls one after the other are fine: each occurrence has its
  own scratch.  A `scan-vec` inside a loop can race on its second trip.  Nothing refuses that yet (📝).

**How it works.**  This is a single-pass "decoupled look-back" scan:
1. **Ordering:** each workgroup takes a ticket with `ordered-workgroup-id`.  Workgroup k can only wait on
   workgroups that started before it, so the scan cannot deadlock.
2. **Partition:** the ticket chooses a contiguous chunk of ceil(N / workgroups) elements.  Each thread takes
   a contiguous run of that chunk.
3. **Each thread folds its run** in order.
4. **The workgroup scans the folds** with `scan-workgroup ... :exclusive :total`.
5. **Thread 0 looks back** over the earlier workgroups' published totals, combining them on the left.  It
   publishes its own total, then broadcasts the workgroup's prefix.
6. **Each thread walks its run again**, writing `out`.

Ordered at every level, it accepts any associative binop.  A workgroup whose chunk is past the end still
publishes the identity, so later workgroups are not left waiting.


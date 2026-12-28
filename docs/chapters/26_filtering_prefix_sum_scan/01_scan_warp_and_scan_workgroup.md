# `scan-warp` ✅ and `scan-workgroup` ✅


```
(scan-warp      fn v identity [:inclusive | :exclusive] &key total)
(scan-workgroup fn v identity [:inclusive | :exclusive] &key total local-scratch-vec)
```

- `v` is a variable.  Afterwards it holds the thread's prefix over its warp / workgroup, in lane order /
  local linear id order.  Inclusive is the default.  `:exclusive` gives the first thread `identity`.
- `:total x` sets `x`, in every thread, to the total of the whole warp / workgroup.  The total is
  warp-uniform / workgroup-uniform, so it may gate a later collective.
- Both are collectives, so every thread of the warp / workgroup must reach them.  The local size must be a
  multiple of the warp width.
- `scan-workgroup`'s shared scratch (one slot per warp, typed from the identity) is added to the launch for
  you; `:local-scratch-vec` supplies your own.  It may be called in a loop.

**How they work.**
- `scan-warp` is a Kogge-Stone scan in registers: log2(W) rounds of `shuffle-up`, with the lower lane's
  value combined on the left.
- `scan-workgroup` has each warp scan itself and store its total in shared scratch.  After a barrier, each
  thread folds the earlier warps' totals, left to right, on the left of its own value.  A trailing barrier
  makes reuse safe.

Stream compaction with one element per thread:

```
(def-type f-vec  (vector float :address-space :global :align :compact))
(def-type u-cell (cell uint :address-space :global))

;; keep the positive elements; order within a workgroup is kept, across workgroups it is not
(def-kernel keep_positive (xs &out ys n)
  (declare #'(f-vec &out f-vec u-cell => nil)
           (global-size :set-to 1024)
           (local-size  :set-to 256))
  (let ((i    (get-global-linear-id))
        (x    (if (< i (length~ xs)) (~ xs i) 0.0))
        (slot (if (> x 0.0) 1u 0u))
        (kept 0u)
        (base (make-scratch-cell uint)))
    (scan-workgroup #'+ slot 0u :exclusive :total kept)  ; slot = my place, kept = the workgroup's count
    (when-thread-in-group-is 0
      (set! (~ base) (atomic-add! (~ n) kept)))          ; reserve kept places in ys
    (sync-workgroup)
    (when (> x 0.0)
      (set! (~ ys (+ (to-ulong (~ base)) (to-ulong slot))) x))))
```


# `reduce-segments-by-flags` ✅ and `offsets-from-flags` ✅


```
(reduce-segments-by-flags fn vals flags identity out :count c)   ; one pass
(offsets-from-flags flags offsets count)                         ; flags -> CSR offsets
```

```
(def-type f-vec  (vector float :address-space :global :align :compact))
(def-type u-vec  (vector uint :address-space :global :align :compact))
(def-type b-vec  (vector uchar :address-space :global :align :compact))
(def-type u-cell (cell uint :address-space :global))

;; one pass: a nonzero flag starts a segment (element 0 always does)
(def-kernel segment_sums (vals flags &out out count)
  (declare #'(f-vec b-vec &out f-vec u-cell => nil)
           (global-size :set-to 65536)
           (local-size  :set-to 256))
  (reduce-segments-by-flags #'+ vals flags 0.0 out :count count))

;; or two kernels: flags -> CSR offsets, then any reduce-segments strategy over them
(def-kernel flags_to_offsets (flags &out offsets count)
  (declare #'(b-vec &out u-vec u-cell => nil)
           (global-size :set-to 65536)
           (local-size  :set-to 256))
  (offsets-from-flags flags offsets count))

(def-kernel segment_max (vals offsets count &out out)
  (declare #'(f-vec u-vec u-cell &out f-vec => nil)
           (global-size :set-to 65536)
           (local-size  :set-to 256))
  (reduce-segments #'max vals offsets -1.0e30 out :segments (~ count)))
```

- **Flags** are any integer type; a nonzero flag starts a segment.  **Element 0 always starts one**,
  whatever its flag.  So every element is in exactly one segment, and the flags cannot express an empty
  segment; offsets can.
- **`reduce-segments-by-flags`** writes `out[k]` = the fold of segment k, and stores the segment count S in
  `:count`, which must be a `uint` cell.  Values are 32-bit: `uint`, `int` or `float`.  `out` must not be
  `vals` or `flags`.  It has no `:strategy`: there is nothing to choose.
- **`offsets-from-flags`** writes `uint` offsets.  `offsets[k]` is where segment k starts, and `offsets[S]`
  is N.  The count goes into `count`, a `uint` cell.  Both are required, because the offsets alone do not
  say where they end.
- **Lengths:** a write past the end of `out` or `offsets` is dropped.  `vals` and `flags` must be the same
  length.  Neither is checked at run time.

**How they work.**  Both are one segmented scan of the pair (c, v): c counts the heads seen, and v is the
fold of the elements since the last head.  The pairs combine as

```
(c1, v1) . (c2, v2)  =  (c1 + c2,  if c2 > 0 then v2 else fn(v1, v2))
```

That is associative, though not commutative, for any associative `fn`.  The lowering has `scan-vec`'s
shape:
1. **Partition:** the elements, not the segments, are split evenly over the workgroups, so the work is
   balanced whatever the segment lengths.
2. **Each thread folds its run** to one pair.
3. **The workgroup scans the pairs:** a warp-level scan in registers, then the warps' totals through local
   memory.
4. **The look-back** hands the pair on to the next workgroup.  It needs two status words per workgroup,
   and a reader accepts a workgroup only when both carry the same tag.
5. **Each thread walks its run again.**  A head at j > 0 ends segment c - 1, and the thread holding j writes
   it.  The thread holding element N - 1 writes the last segment and the count.

`offsets-from-flags` is the same pass without the values.

**Choosing a form.**  Measured on the BMG with 2^20 elements and 512 workgroups (endeavour 228).  The
times are indicative, not a benchmark:

| segments | `reduce-segments` (best strategy) | `reduce-segments-by-flags` |
| :--- | :--- | :--- |
| uniform, length 1 / 32 / 1000 | 25 / 8 / 14 us | about 50-65 us |
| power law (20% empty, up to 50000 long) | 249 us | about 50-65 us |
| one giant (half the vector) | 3252 us | about 50-65 us |


# `reduce-segments` ✅


```
(reduce-segments fn vals offsets identity out &key strategy segments)
```

`out[s]` is the fold of segment s, and an empty segment (`offsets[s] = offsets[s+1]`) gives `identity`.
There are S = `(length~ offsets)` - 1 segments, or `:segments` n of them.

```
(def-type f-vec (vector float :address-space :global :align :compact))
(def-type u-vec (vector uint :address-space :global :align :compact))

;; CSR row sums
(def-kernel row_sums (vals offsets &out out)
  (declare #'(f-vec u-vec &out f-vec => nil)
           (global-size :set-to 65536)
           (local-size  :set-to 256))
  (reduce-segments #'+ vals offsets 0.0 out))          ; :strategy :auto

(def-kernel row_max (vals offsets &out out)
  (declare #'(f-vec u-vec &out f-vec => nil)
           (global-size :set-to 65536)
           (local-size  :set-to 256))
  (reduce-segments #'max vals offsets -1.0e30 out :strategy :warp))
```

- **Offsets** are an integer vector: `uint`, `int`, `ulong` or `long` (PyTorch's offsets are int64).  They
  must be non-decreasing, with `offsets[S] <= (length~ vals)`; that is not checked at run time.  A
  decreasing pair is read as an empty segment, not as a huge one.
- **Types:** `vals`, `out` and `identity` share one scalar type, of any width (64-bit included).
- **`out` must not be `vals`:** another workgroup may still be reading the element being overwritten
  (refused).
- **Launch and placement:** any launch size works, because the workers stride over the segments.  Like
  every collective it must be reached in non-divergent code, and the local size must be a multiple of the
  warp width.

**Strategies.**  Each gives one segment to one worker, and the workers stride over the segments:

| `:strategy` | worker | inside a segment | collectives |
| :--- | :--- | :--- | :--- |
| `:thread` | a thread | a serial fold | none |
| `:warp` | a warp | rounds of W x 4 consecutive elements: each lane folds its 4 in a row, then `scan-warp ... :total` | shuffles only |
| `:workgroup` | a workgroup | each warp takes a contiguous share in rounds, as `:warp` does; then one `scan-workgroup ... :total` of the warps' folds | 2-3 barriers per segment |
| `:auto` (default) | picked at run time | | |

`:auto` reads the average length N / S (both uniform) and picks `:thread` up to 4, `:warp` up to 1024,
and `:workgroup` above that.  All three paths are compiled into the kernel, and the branch is uniform, so
the collectives inside stay legal.  An explicit `:strategy` compiles one path.  The thresholds are
provisional.

The `:total` of a scan is used here as an ORDERED reduction.  `reduce-warp`'s butterfly is not one.

**`:segments n`** gives the segment count when the offsets vector is longer than S + 1, as
`offsets-from-flags` leaves it.  The second kernel passes the count cell the first one wrote:
`:segments (~ count)`.  It must be an integer.  Under `:warp`, `:workgroup` and `:auto` it must also be
uniform, because those loop over the segments with collectives inside.  A literal is uniform, and so is a
cell read.  `:thread` takes any count.

**`:flat` 📝.**  One worker per segment is slow when the lengths are skewed.  On the BMG with 2^20 elements,
one segment of 524288 among 174762 short ones takes 3.3 ms against 16 us for uniform segments.  A planned
`:flat` strategy splits the ELEMENTS evenly instead.  It would reuse the flags machinery below.


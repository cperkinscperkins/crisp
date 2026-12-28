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
- **Types:** `vals`, `out` and `identity` share one scalar type, of any width (64-bit included).  `:flat`
  takes 32-bit `uint`, `int` or `float` only (refused otherwise).
- **`out` must not be `vals`:** another workgroup may still be reading the element being overwritten
  (refused).
- **Launch and placement:** any launch size works, because the workers stride over the segments.  Like
  every collective it must be reached in non-divergent code, and the local size must be a multiple of the
  warp width.

**Strategies.**  The first three give one segment to one worker, and the workers stride over the segments.
`:flat` splits the work evenly instead (below):

| `:strategy` | worker | inside a segment | collectives |
| :--- | :--- | :--- | :--- |
| `:thread` | a thread | a serial fold | none |
| `:warp` | a warp | rounds of W x 4 consecutive elements: each lane folds its 4 in a row, then `scan-warp ... :total` | shuffles only |
| `:workgroup` | a workgroup | each warp takes a contiguous share in rounds, as `:warp` does; then one `scan-workgroup ... :total` of the warps' folds | 2-3 barriers per segment |
| `:flat` | every thread | an even share of the merge of elements and segment ends | the flags form's segmented scan and look-back |
| `:auto` (default) | picked at run time | | |

`:auto` reads the average length N / S (both uniform) and picks `:thread` up to 64, `:warp` up to 1024,
and `:workgroup` above that.  All three paths are compiled into the kernel, and the branch is uniform, so
the collectives inside stay legal.  An explicit `:strategy` compiles one path.  The thresholds were
measured on the H100 and the BMG at 2^24 elements: an average of 32 is fastest on `:thread`, 128 on
`:warp`, and `:warp` still beats `:workgroup` at 1000.

`:auto` never picks `:flat`, and it cannot see skew: one giant segment among many short ones still has a
short average.  Name `:strategy :flat` when the lengths may be skewed.  On regular lengths `:flat` costs 2-5x
what `:auto` picks, so it is not the default.  A per-launch skew check that would let `:auto` choose `:flat`
is a future direction 📝.

The `:total` of a scan is used here as an ORDERED reduction.  `reduce-warp`'s butterfly is not one.

**`:segments n`** gives the segment count when the offsets vector is longer than S + 1, as
`offsets-from-flags` leaves it.  The second kernel passes the count cell the first one wrote:
`:segments (~ count)`.  It must be an integer.  Under `:warp`, `:workgroup` and `:auto` it must also be
uniform, because those loop over the segments with collectives inside.  A literal is uniform, and so is a
cell read.  `:thread` takes any count.

**`:flat` ✅.**  One worker per segment is slow when the lengths are skewed: on the H100 with 2^24 elements,
one giant segment among short ones takes 193 ms under `:auto`, because one thread folds it.  `:flat` balances the work whatever the
lengths, after Merrill and Garland's merge-path SpMV:
- **The items** are the merge of the M = (o_S - o_0) elements with the S segment ends: M + S items in all.
  The end of segment s is item (o_{s+1} - o_0) + s.  An empty segment is an end with no elements before it.
- **The partition** splits the items evenly over the workgroups' warps.  Each warp finds its first segment
  with a binary search of the offsets; each lane, per round, searches the window from there.
- **The scan** is the flags form's: each lane folds its items to a pair (ends seen, fold since the last
  end), and the segmented pair scan and the look-back carry an unfinished segment across lanes, warps and
  workgroups.
- **The walk** writes `out[s]` at each end.

Its time depends on M + S, not on the lengths: 170 us on the H100 for the giant case, against 4.8 ms for
CUB's DeviceSegmentedReduce.  Elements are 32-bit because the look-back carries the partial fold in one
32-bit word.


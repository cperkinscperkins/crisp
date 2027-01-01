# Sorting a whole vector ✅


A device-wide radix sort is a loop of "histogram-scan-scatter" passes, each a sequence of kernels.

The easiest way to understand Radix Sort is to think of it like sorting a huge pile of mail by zip code. You don't compare two envelopes directly. Instead:
- You first create piles for the last digit of the zip code (0-9).
- You go through all the mail, putting each envelope in the correct pile.
- You stack the piles back together in order (all the 0s, then all the 1s, etc.).
- You then repeat the entire process for the second-to-last digit, and so on, until the mail is fully sorted.

Radix Sort does this with the bits of your numbers.  It loops over three kernels: histogram, prefix-sum, and scatter.

#### Radix Sort on the GPU

The entire process is a loop that has to be organized host side. For a 32-bit integer, you might loop 4 times, processing 8 bits in each pass. Inside this loop, the host orchestrates a sequence of kernel launches.

##### Step 1: The Histogram Kernel
The first kernel's job is to count the occurrences of each "digit" across the entire dataset.

How it works: Each workgroup computes a local histogram (e.g., a 256-element array for an 8-bit pass) in its fast shared memory. The leader of each workgroup then uses atomic-add! to add its local counts to a small global histogram buffer.

Result: A small array in global memory with the total count for each digit.

##### Step 2: The Prefix-Sum (Scan) Kernel
The second kernel's job is to turn the histogram counts into bucket offsets. It answers the question, "Where does the bucket for digit X begin in the final output array?"

How it works: Since the global histogram is very small (e.g., 256 elements), this is a tiny, fast kernel, often launched with just a single workgroup. It performs an exclusive scan on the histogram. (This step can sometimes even be done on the host CPU because the data size is negligible).

Result: A small array of "bucket pointers" in global memory.

##### Step 3: The Scatter (or Permute) Kernel
The third kernel's job is to actually move the data.

How it works: Each thread reads an element, looks at its current "digit," uses the bucket pointers from Step 2 to find the base address for that digit, and then uses a local counter to find its specific place within that bucket. It then writes the element to a new output buffer.

Result: A new global buffer where the data is sorted according to the current group of bits.

This new output buffer then becomes the input buffer for the next pass of the host-side loop. This is often called "ping-ponging" between two large buffers. After the final pass (on the most significant bits), the data is fully sorted.


#### The shipped radix sort

`contests/gpu-mode/07-sort-v2/sort_radix.crisp` is a complete LSD radix sort of `float`, ranked on the GPU
MODE `sort_v2` board (H100, A100, L4) and bit-exact on the Intel Arc B580.  Its host loop is in
`package_sort.py` (`custom_kernel`).  Per pass, over tiles of 4096 keys, one 256-thread workgroup per tile:

- `sort_upsweep`: each tile's 256-bin histogram, tile-major (`hist[tile * 256 + digit]`);
- `sort_scan_chunks` / `sort_scan_tiles`: the exclusive scan down each digit's column;
- `sort_downsweep`: the tile ranked by warp ballots -- the technique `sort-workgroup!` uses above, with
  8-bit digits -- and each key written to its digit's base + its tile's offset + its rank.

##### Keys

A float's bits become an unsigned key whose unsigned order is the float order -- positive floats flip the
sign bit, negative floats flip every bit -- and back again after the last pass:

```lisp
(def-function float-bits-to-key (b)
  (declare #'(uint => uint))
  (return (if (= (ash b -31) 1u) (lognot b) (logxor b 2147483648u))))

(def-function key-to-float-bits (k)
  (declare #'(uint => uint))
  (return (if (= (ash k -31) 1u) (logxor k 2147483648u) (lognot k))))
```

The kernels read and write the float buffers through a `uint` view: `(make-vector src uint :length n)`.

**Range reduction.**  A first pass finds the smallest and largest key; every pass then sorts
`key - kmin`, so only `ceil(bits(kmax - kmin) / 8)` 8-bit passes are needed.  Values 6252 .. 16251 differ
in their low 24 bits: 3 passes, not 4.  It is correct for any input -- all-equal input needs 0 passes (a
copy).


#### The ladder

What each step bought, on the H100 (`benchmarks/REPORT-sort.md`, 2^24 float keys, uniform):

| rung | us | |
|---|---|---|
| bitonic: shared tiles + global merge passes (the code below) | 6444 | |
| radix, 8-bit digits, two 4-bit counting splits per tile | 933 | 6.9x |
| tile-major histograms, a chunked digit scan | 800 | -14% |
| a literal shift per pass | 747 | -7% |
| warp-ballot ranking within a tile (today's `sort_radix.crisp`) | 648 | -13% |
| CUB `DeviceRadixSort::SortKeys<float>` | 474 | |
| `torch.sort` (values and indices) | 1255 | |

The ranking within a tile is the hard part: before ballots it was 77% of a pass.

#### Onesweep: no upsweep, no scan kernel

`sort_onesweep.crisp` removes the per-pass histogram and scan kernels:

- one read of the input finds kmin / kmax AND pass 0's histogram: `(key - kmin) mod 256` is the raw key's
  low byte rotated by kmin, so the raw low-byte histogram, read with an offset, IS pass 0's;
- each pass is one launch.  A tile takes an in-order ticket (`atomic-inc!` on a counter the last tile
  resets), sorts itself, publishes its 256 digit counts, and each thread looks back over the predecessor
  tiles for its digit -- a decoupled look-back on 64-bit status words `(tag << 32) | count`, with tags
  `epoch * 4 + 1` (this tile's count) and `epoch * 4 + 2` (the running total through this tile).  The
  epoch is unique per launch, so the status words are never re-zeroed;
- while it has its tile sorted, each tile also counts its NEXT digit and adds the 256 totals to the global
  histogram: the next pass has its digit bases without reading the keys again.

It is NOT faster on the H100 as written (1085 us against 648 for the reduce-then-scan sort) and it
needs forward progress -- a later workgroup waits on an earlier one -- which Intel does not promise (on the
BMG it does not launch: BUG 147).  The portable reduce-then-scan sort is the one to use.

#### A bitonic sort of a whole vector

`contests/gpu-mode/07-sort-v2/sort_bitonic_beauty.crisp`, the GPU MODE "beauty" entry, bit-exact on the B580
and the H100.  It is the bottom of the ladder -- O(n log^2 n) -- and the plainest code.

The input is padded with `+inf` to a power of two `P`.  For every stage `k = 2, 4, .. P` and every distance
`j = k/2 .. 1`, element `i` (with bit `j` of `i` clear) is compared with `i + j` and the pair is put in
order: ascending where bit `k` of `i` is clear, descending where it is set.  Distances below one tile
(2048 elements) run in shared memory; each larger one is a global pass.

```lisp
(def-type in-vec  (vector float :address-space :global :align :compact))
(def-type out-vec (vector float :address-space :global :align :compact))
(def-type prm-vec (vector uint  :address-space :global :align :compact))
(def-type s-vec   (vector float :address-space :local  :align :compact))

;; Put (~ s i) and (~ s (+ i j)) in order: ascending when UP is 1.
(def-function order-pair (s i j up)
  (declare #'(s-vec ulong ulong uint => nil))
  (let ((a (~ s i))
        (b (~ s (+ i j))))
    (when (= (if (> a b) 1u 0u) up)
      (set! (~ s i) b)
      (set! (~ s (+ i j)) a)))
  (return))

;; The I of pair Q at distance J: Q with a 0 inserted at bit J.
(def-function pair-index (q j)
  (declare #'(ulong ulong => ulong))
  (return (+ (* (* 2ul j) (/ q j)) (rem q j))))

;; 1 where bit K of the global position G is clear (ascending), else 0.
(def-function ascending (g k)
  (declare #'(ulong ulong => uint))
  (return (if (= (logand g k) 0ul) 1u 0u)))

;; Every distance J = from .. 1 of stage K, in shared memory, for the tile at global position BASE.
(def-grid-function merge-in-tile (s base k from tid)
  (declare #'(s-vec ulong ulong ulong ulong => nil)
           (uniform from))
  (dec-times-by-half+ (j from)
    (let ((i (pair-index tid j)))
      (order-pair s i j (ascending (+ base i) k)))
    (sync-workgroup))
  (return))

(def-kernel bitonic_tiles (src &out dst)          ; stages k = 2 .. 2048, all in shared memory
  (declare #'(in-vec &out out-vec => nil)
           (local-size :set-to 1024))
  (let ((tid  (to-ulong (get-local-id 0)))
        (base (* (to-ulong (get-workgroup-id 0)) 2048ul))
        (s    (make-scratch-vector s-vec 2048)))
    (set! (~ s tid) (~ src (+ base tid)))
    (set! (~ s (+ tid 1024ul)) (~ src (+ base (+ tid 1024ul))))
    (sync-workgroup)
    (do-power-step+ (half 2048ul)
      (merge-in-tile s base (* 2ul half) half tid))
    (set! (~ dst (+ base tid)) (~ s tid))
    (set! (~ dst (+ base (+ tid 1024ul))) (~ s (+ tid 1024ul)))))

(def-kernel bitonic_global (src prm &out dst)     ; one distance j >= 2048 of stage k
  (declare #'(in-vec prm-vec &out out-vec => nil)
           (global-size :derive-from src :strategy :strided)
           (local-size  :set-to 256))
  (let ((j     (to-ulong (~ prm 0ul)))
        (k     (to-ulong (~ prm 1ul)))
        (pairs (/ (length~ src) 2ul)))
    (grid-stride (pairs) (q)
      (let ((i (pair-index q j))
            (a (~ src i))
            (b (~ src (+ i j))))
        (if (= (if (> a b) 1u 0u) (ascending i k))
            (progn (set! (~ dst i) b) (set! (~ dst (+ i j)) a))
            (progn (set! (~ dst i) a) (set! (~ dst (+ i j)) b)))))))
```

`bitonic_finish` (distances 1024 .. 1 of one stage `k`, in shared memory) is `bitonic_tiles` with
`(merge-in-tile s base k 1024ul tid)` in place of the stage loop; `bitonic_pad` / `bitonic_unpad` copy in
and out.  The host loop:

```text
bitonic_pad;  bitonic_tiles
for k = 4096 .. P:   for j = k/2 .. 2048:  bitonic_global [j k]
                     bitonic_finish [k]
bitonic_unpad
```

`bitonic_global` and `bitonic_finish` read and write the same buffer: the host passes it as both `src` and
`dst`.  Each element is read and written by one thread per launch, so the read-only load path is safe.

What writing it taught (each is now in `docs/writing-crisp.md`): a helper that holds a barrier must be a
`def-grid-function`, and a grid function returns nothing; shared scratch passed to a helper is an ordinary
parameter (an `&out` parameter is write-only); a loop bound that is a parameter needs `(declare (uniform
...))` before `dec-times-by-half+` will accept it.


# `sort-workgroup!` ✅


```lisp
(sort-workgroup! keys temp)        ; RADIX: uint, int or float keys, ascending, STABLE
(sort-workgroup! keys #'before?)   ; BITONIC: any element type, by (before? a b) -> bool, NOT stable
```

- `keys` is a SHARED (`:local`) vector, sorted in place.  Every thread of the workgroup calls the form at
  the same point -- it holds barriers -- and afterwards every thread sees the sorted vector.
- Any length: it need not match the workgroup size or be a power of two.  Any workgroup size up to 1024.
- **Radix** takes 32-bit numeric keys and a `temp` vector of the same type and length, which it
  overwrites (the sort ping-pongs through it, as CUB's block sort takes its TempStorage).  It is stable.
  -0.0 sorts just below +0.0; a NaN sorts above +infinity, or below -infinity when its sign bit is set.
- **Bitonic** takes a comparison function: "does `a` go before `b`?".  Any element type -- a struct sorted by
  one member moves the whole struct, which is how to sort keys with values.  Descending, or any other
  order, is a comparison function too.  It is not stable.
- The form chooses by its second argument: a function name (`#'f`) means bitonic.

```lisp
(def-type u-vec (vector uint :address-space :global :align :compact))
(def-type su    (vector uint :address-space :local  :align :compact))

;; Each workgroup sorts its 1024 keys (4 per thread) and writes them back.
(def-kernel sort_tiles (src &out dst)
  (declare #'(u-vec &out u-vec => nil)
           (global-size :set-to 1024)
           (local-size  :set-to 256))
  (let ((tid  (to-ulong (get-local-linear-id)))
        (base (* (to-ulong (get-workgroup-id 0)) 1024ul))
        (keys (make-scratch-vector su 1024))
        (temp (make-scratch-vector su 1024)))
    (dotimes (j 4ul)
      (set! (~ keys (+ (* j 256ul) tid)) (~ src (+ base (* j 256ul) tid))))
    (sync-workgroup)
    (sort-workgroup! keys temp)
    (dotimes (j 4ul)
      (set! (~ dst (+ base (* j 256ul) tid)) (~ keys (+ (* j 256ul) tid))))))
```

The form, its building blocks and everything below are plain Crisp in `src/prelude/sort.crisp`, loaded
as templates (a kernel that does not sort is unchanged).  To write a variant -- 8-bit digits, a key/value
radix sort, a different network -- start from that file.

#### How the radix sort works

A key is first made an unsigned integer whose unsigned order is the value's order.  One rule covers all
three types, folded at compile time:

```lisp
;; (sort-key x) for a 32-bit uint, int or float X: its bits B, XORed with a mask --
;;   uint                      0           unsigned order already
;;   int                       the sign    negatives (sign bit set) go below the positives
;;   float, sign bit clear     the sign    positives go above every negative
;;   float, sign bit set       all ones    negatives below, and a larger magnitude lower
;; SIGNED and FLOATING are facts about KT, folded at compile time: KT is signed when its smallest value
;; is below 0, and floating when adding 1 to its largest value leaves it unchanged (an integer wraps).
;; -0.0 sorts just below +0.0.  A NaN sorts above +infinity (sign clear) or below -infinity (sign set).
(with-template-type (KT)
  (def-function sort-key (x)
    (declare #'(KT => uint))
    (let ((b        (as-uint x))
          (zero     (- (type-max KT) (type-max KT)))      ; 0 and 1 of type KT: a literal
          (one      (/ (type-max KT) (type-max KT)))      ; does not take an unsigned type
          (signed   (< (type-min KT) zero))
          (floating (= (+ (type-max KT) one) (type-max KT)))
          (negative (= (shift-right b 31u) 1u)))
      (return (logxor b (if signed
                            (if (and floating negative) 4294967295u 2147483648u)
                            0u))))))
```

Then 8 passes of 4 bits, low digit first.  The heart of a pass is ranking: for each key, how many keys
before it have the same digit.  A warp finds the lanes that share its digit with one ballot per digit bit:

```lisp
;; The lanes of this warp holding digit D (0..15), as a ballot mask: one ballot per digit bit, each
;; lane keeping the lanes that AGREE with its own bit.  FULL is the warp's real lanes.  The flip is
;; arithmetic, not a per-lane if (BUG 109).
(with-template-type (KT)
  (def-function sort-digit-peers (d full)
    (declare #'(KT KT => KT))
    (let ((peers full))
      (dotimes (b 4u)
        (declare (unroll t))
        (let ((bit (logand (shift-right d b) 1u))
              (v   (warp-ballot (= bit 1u))))
          (set! peers (logand peers (lognot (logxor v (- 0u bit)))))))
      (return peers))))
```

Each warp owns a run of consecutive positions, so ranking by (warp, round, lane) order keeps equal digits in
order -- the sort is stable:

```lisp
;; One stable pass: SRC sorted by the 4-bit digit at SHIFT, into DST.
;;
;; Warp w owns R * ws consecutive positions, round-major: in round j, lane L holds position
;; w R ws + j ws + L (R = rounds, ws = warp size).  The pass ranks twice:
;;   1. count each key into WCNT[digit][warp].
;;   2. an exclusive scan of WCNT in (digit, warp) order makes each entry the first slot of that warp's
;;      run of that digit in the sorted output.
;;   3. rank again: a key goes to WCNT[digit][warp] + (its peers below it), and the lowest peer moves
;;      the counter on.
;; Positions grow with (warp, round, lane) and so do the slots, so equal digits keep their order: the
;; pass is stable, and so the sort is.  A position past the end is not counted; in step 3 it acts as digit
;; 15 (above every real key of its warp) and is never written.
;; Step 1 is a shared atomic per key, not ballots: only step 3 needs the order.  Measured on the BMG
;; (endeavour 234), counting by ballots too made the sort 22-31% slower.
(with-template-type (KT)
  (def-grid-function sort-radix-pass (src dst wcnt shift)
    (declare #'((vector KT :address-space :local :align :compact)
                (vector KT :address-space :local :align :compact)
                (vector uint :address-space :local :align :compact)
                uint => nil))
    (let ((n      (to-uint (length~ src)))
          (tid    (to-uint (get-local-linear-id)))
          (nt     (to-uint (get-local-linear-size)))
          (ws     (warp-size))
          (nw     (/ nt ws))
          (lane   (warp-lane))
          (wid    (warp-id))
          (rounds (to-warp-uniform (/ (+ n (- nt 1u)) nt)))
          (pbase  (* wid (* rounds ws)))
          (lt     (- (shift-left 1u lane) 1u))
          (full   (shift-right (lognot 0u) (- 32u ws)))
          (slots  (* 16u nw)))
      (when (< tid slots)
        (set! (~ wcnt tid) 0u))
      (sync-workgroup)
      ;; 1. count: the ORDER of the counting does not matter, so one shared atomic per key
      (dotimes (j rounds)
        (let ((p (+ pbase (* j ws) lane)))
          (when (< p n)
            (atomic-inc! (~ wcnt (+ (* (sort-digit (sort-key (~ src p)) shift) nw) wid))))))
      (sync-workgroup)
      ;; 2. (digit, warp) order: each counter becomes its run's first slot
      (let ((v (if (< tid slots) (~ wcnt tid) 0u)))
        (scan-workgroup #'+ v 0u :exclusive)
        (when (< tid slots)
          (set! (~ wcnt tid) v)))
      (sync-workgroup)
      ;; 3. rank again, and scatter
      (dotimes (j rounds)
        (let ((p     (+ pbase (* j ws) lane))
              (in    (< p n))
              (k     (~ src (if in p 0u)))
              (d     (if in (sort-digit (sort-key k) shift) 15u))
              (peers (sort-digit-peers d full))
              (below (popcount (logand peers lt)))
              (slot  (+ (* d nw) wid))
              (c     (~ wcnt slot)))
          (when in
            (set! (~ dst (+ c below)) k))
          (sync-warp)
          (when (= below 0u)
            (set! (~ wcnt slot) (+ c (popcount peers))))
          (sync-warp)))
      (sync-workgroup))))
```

```lisp
;; Radix: 4 bits a pass, 8 passes for a 32-bit key, ping-ponging KEYS -> TEMP -> KEYS, so the result
;; ends in KEYS.  WCNT holds 16 counters per warp; it is sized for the largest workgroup (1024 threads),
;; so 2 KB on NVIDIA, 4 KB on BMG.
(with-template-type (KT)
  (def-grid-function sort-radix (keys temp)
    (declare #'((vector KT :address-space :local :align :compact)
                (vector KT :address-space :local :align :compact) => nil))
    (let ((wcnt (make-scratch-vector uint (* 16 (/ 1024 (warp-size))))))
      (dotimes (i 4u)
        (sort-radix-pass keys temp wcnt (* i 8u))
        (sort-radix-pass temp keys wcnt (+ (* i 8u) 4u))))))
```

#### How the bitonic sort works

```lisp
;; The sorting network with ascending comparators only: stage K (2, 4, .. P, P the power of two at or
;; above the length) opens with a MIRROR step -- i against i xor (K - 1), the mirror image in its block
;; of K -- then halves: i against i + J, J = K/4 .. 1.  The earlier element of each pair goes to the
;; lower index.  So a position past the end, which is only ever the HIGHER index of a pair, acts as a
;; largest element and is never moved: any length works.  Each thread takes pairs Q = tid, tid + nt, ..
;; of the P/2 (PAIRS) of the power-of-two network; pair Q at distance J has lower index I = Q with a 0
;; inserted at bit log2(J).  (All P/2: in a mirror step the pairs that are inside the length are the
;; LAST ones of their block, so they are not a prefix of Q.)
(with-template-type (ET)
  (def-grid-function sort-bitonic-step (keys before? mirror k j pairs)
    (declare #'((vector ET :address-space :local :align :compact) #'(ET ET => bool) uint uint uint uint => nil))
    (let ((n     (to-uint (length~ keys)))
          (tid   (to-uint (get-local-linear-id)))
          (nt    (to-uint (get-local-linear-size))))
      (dotimes (r (/ (+ pairs (- nt 1u)) nt))
        (let ((q (+ (* r nt) tid))
              (i (+ (* (/ q j) (* 2u j)) (rem q j)))
              (p (if (= mirror 1u) (logxor i (- k 1u)) (+ i j))))
          (when (< p n)
            (let ((a (~ keys i))
                  (b (~ keys p)))
              (when (funcall before? b a)
                (set! (~ keys i) b)
                (set! (~ keys p) a))))))
      (sync-workgroup))))

(with-template-type (ET)
  (def-grid-function sort-bitonic (keys before?)
    (declare #'((vector ET :address-space :local :align :compact) #'(ET ET => bool) => nil)
             (uniform keys))                         ; one shared vector: its length is uniform
    (let ((n (to-uint (length~ keys)))
          (top 1u))
      (dotimes (s 32u)
        (when (< top n)
          (set! top (* top 2u))))
      (sync-workgroup)
      (do-power-step+ (half top)                     ; stages K = 2 .. P
        (let ((k (* 2u half)))
          (sort-bitonic-step keys before? 1u k half (/ top 2u))
          (dec-times-by-half+ (j (/ half 2u))
            (sort-bitonic-step keys before? 0u k j (/ top 2u))))))))
```

#### Cost, and when to use which

- Shared memory: the vector(s), plus 2 KB (NVIDIA) / 4 KB (BMG) of radix counters.
- Measured on the H100 (`REPORT-sort.md`), sorting many tiles of 1024-4096 keys: bitonic is faster at 1024
  keys (35 vs 28.5 Gkeys/s), they tie at 2048, radix is faster at 4096 (32.5 vs 28.5).  The same on the BMG,
  about 10x slower in absolute terms.  CUB's `BlockRadixSort` is 1.7-2.2x faster than either: it keeps the
  keys in registers and touches shared memory only to exchange them, where `sort-workgroup!` sorts a shared
  vector (the small API, on purpose).  Register-held keys are a future direction.

#### Gradients

A sort moves values between threads through shared memory, which a per-thread backward pass cannot follow.
In a kernel compiled with `--differentiate`:
- sorting INTEGER keys is fine (an integer carries no gradient; the backward re-runs the sort before it
  reads the keys);
- sorting anything else is refused ("sort-workgroup! has no gradient yet").  Declare such a kernel
  `forward-only`, or keep the sort out of the differentiated kernel.  A VJP -- the adjoint of a permutation
  is the inverse permutation -- is a future direction.

#### Future directions 📝

- Keys held in registers (CUB's block-sort shape) for speed.
- Key/value radix sorts, 64-bit keys, a `:descending` key.
- Bitonic stages below a stride of 32 by warp shuffles, without shared memory.
- A VJP for float keys.


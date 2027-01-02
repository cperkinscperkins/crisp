# Writing Crisp

A working guide for writing GPU kernels in Crisp — aimed at an AI agent (or a person) who knows GPU
programming and some Lisp, and needs to produce kernels that compile and run correctly on the first try.
It covers the language as it IS today; the design document (`docs/ideal_001.md`, split into
`docs/chapters/`) also describes features that are planned (marked 📝).  Every complete example below
compiles for both SPIR-V and PTX.

If you are working ON the compiler rather than writing kernels with it, read `CLAUDE.md` /
`ANTIGRAVITY.md` and `docs/crisp-curios.md` instead.

---

## 1. Compiling and running

```text
bin/crisp-compile.exe [flags] kernel.crisp [libdevice.10.bc]
```

| Flag | Meaning |
|---|---|
| `--ir-target=spv` | SPIR-V for Intel GPUs (Level Zero).  Writes `kernel.spv` next to the source. |
| `--ir-target=ptx` | PTX for NVIDIA.  Writes `kernel.ptx`.  Add `--ir-target-arch=sm_90` (etc.) for arch-specific features. |
| (no `--ir-target`) | LLVM IR to standard output — useful for reading what you wrote. |
| `--hardware-profile=NAME` | `bmg` (Intel Arc B580) and `h100` are built in; others are `def-hardware-profile` forms (see `benchmarks/profiles/`). Required for warp collectives on SPIR-V and for the MMA paths. |
| `--math-precision=ieee\|fast` | `ieee` (default): correctly rounded. `fast`: approximate hardware paths. |
| `--hoist=L0` / `--hoist=CUDA` | Also write a host `.cpp` that loads and runs the kernel (Level Zero / CUDA). |
| `--differentiate` | Also compile the BACKWARD (gradient) kernels: the output holds each kernel followed by its `_grad` (file `name_grad.*`) — see §12. |
| `--runtime-checks` | Compile the runtime asserts and bounds checks; a failure stops the thread — see §16. |
| `--logging-output` | Compile `r-t-output` into the log (implies `--runtime-checks`) — see §16. |
| `--logging-size=4M` | The log's size in bytes (`K`/`M`/`G` suffixes; default `4M`). |
| `-DNAME=VALUE` | Override a `def-parameter`'s default (no spaces; repeatable) -- see §20. |

**PTX + transcendentals** (`exp log sin cos tan asin acos atan pow atan2 log2 tanh erf exp2`) need NVIDIA's
`libdevice.10.bc`: pass it as an extra input (`$CUDA_HOME/nvvm/libdevice/libdevice.10.bc`), or as
`--link-bitcode=<path>` (the compile API's spelling; there the path must be absolute).  Python's
`crisp_gpu.compile` finds and links it by itself.  Without it the compiler stops with a clear message naming
the missing `__nv_*` function.  Only the routines a kernel calls reach the PTX.  SPIR-V needs nothing.

`crisp-compile` finds what it needs (LLVM, `llc` / `llvm-spirv`, the hoist programs) in the `bin/` it lives
in, so it runs from any directory.  A script should still check its exit code: a failed compile writes no
output, and a script that does not check then reads the PREVIOUS `.ptx` or `.spv` and reports stale results.

---

## 2. A first kernel

```lisp
;; B[i] = 2 * A[i] for every element, any length.
(def-type in-vec  (vector float :address-space :global :align :compact))
(def-type out-vec (vector float :address-space :global :align :compact))

(def-kernel scale (A &out B)
  (declare #'(in-vec &out out-vec => nil)
           (global-size :derive-from A :strategy :strided))
  (loop-vector-stride A (i)
    (set! (~ B i) (* 2.0 (~ A i)))))
```

- **Storage handles** (`vector`, `matrix`, `tensor`, `cell`) are how a kernel sees memory.  Declare their
  type once with `def-type`; `:align :compact` lets indexing skip strides.
- **`&out`** marks outputs.  Parameters before it are inputs (and get read-only loads on NVIDIA).
- **`(declare #'(... => nil))`** is the signature; kernels return `nil`.
- **`global-size` / `local-size`** say how many threads to launch.  `:derive-from A :strategy :strided`
  sizes the launch from `A` and lets each thread stride over several elements.
- **`loop-vector-stride`** gives each thread its indices; `(~ V i)` reads, `(set! (~ V i) x)` writes.

---

## 3. The rules that trip people up

| Write this | Not this | Why |
|---|---|---|
| `(let ((a 1) (b (+ a 1))) ...)` | `let*` | Crisp's `let` is already sequential (later bindings see earlier ones).  `let*` is an error. |
| `(return q r)` | `(values q r)` | Multiple values are returned with `return`, and bound with `(let ((q r (f x))) ...)`. |
| `(= mode :fast)`, `(!= a b)` | `eq`, `eql`, `equal`, `/=` | One equality, `=`; it compares enum keywords too.  `!=` for not-equal. |
| `(set! x v)`, `(set! (~ v i) x)` | `setf`, `setq`, `incf` | Assignment is `set!`. |
| `(~ v i)` | `aref` | Indexing a storage handle. |
| `(cond (... ) (else default))` | `(cond ... (t default))` | In `cond` the catch-all clause is `else`, not `T`. This is because `T` is often used by users for template types; a bare `t` is refused.  The bool literals are `true` and `false`. |
| `(if (> x 0.0) ...)`, `(if (!= n 0) ...)` | `(if x ...)` with a float `x` | A float is not a condition (refused).  An integer is (nonzero is true), and so is a `bool`. |
| `(pick (to-bool n))`, `(pick (> n 0))` | `(pick n)` with a `bool` parameter | A `bool` widens to `int` implicitly; an `int` never becomes a `bool` implicitly. |
| `(* 2.0 x)` | `(* 2 x)` with a float `x` | No implicit int/float mixing — use float literals, or `(to-float n)`. |
| `(< lid 32ul)` | `(< lid 32)` with a `ulong` | Integer literals are `int`; a literal compared with a `ulong` needs `ul` (see §4). |
| `def-function` at top level | `defun`, nested functions | Functions are top-level forms; no closures, no recursion. |
| `def-grid-function` for a helper holding a barrier | `def-function` around `sync-workgroup` | A `def-function` may not hold a barrier ("only valid inside a kernel"). A grid function returns nothing (`=> nil`): leave results in shared scratch. |
| `dotimes`, stride macros | `loop`, `while`, `dolist` | Every loop is bounded (see §6). |

When you write a Common Lisp form Crisp does not have, the error says what to write instead
(e.g. "Crisp has no EQ: compare values, including enum keywords, with =").

Kernel names come out **lower-cased**: `(def-kernel MyKernel ...)` is the symbol `mykernel` in the SPIR-V /
PTX and the `.metacrisp` (BUG 018).  Look kernels up by the lower-case name, or just name them in lower case.

---

## 4. Types and literals

Scalars: `int uint long ulong short ushort char uchar float double half bfloat16 bool`.  Quantized integers and
block-scaled fp4 / fp8 are in §11.

| Literal | Type |
|---|---|
| `5` | `int` |
| `5u` `5l` `5ul` | `uint` `long` `ulong` |
| `5s` `5us` `5c` `5uc` | `short` `ushort` `char` `uchar` |
| `1.0` or `1.0f` | `float` |
| `1.0d` | `double`, at full double precision (before endeavour 225 its digits were read as a float, BUG 205).  An unsuffixed `1.0` meeting a double operand takes its type, but keeps float precision: write `d` when the digits matter |
| `1.0h` | `half` |

**No silent conversions between integer types or between int and float.**  Convert with `to-TYPE`:
`(to-float i)`, `(to-int (get-workgroup-id 0))`, `(to-ulong n)`.  Float -> int is `(truncate x)`,
`(floor x)`, `(ceil x)` or `(round x)` (round: ties to even).

**`bool`** (endeavour 219): the literals are `true` and `false`, and every comparison is a `bool`.  It is
the one implicit conversion: a `bool` widens to `int` / `uint` / `long` / `ulong` (so `(+ 1 (> x 0))`
and storing a comparison into an `int` element still work).  The reverse is explicit, `(to-bool n)`.
`(not x)` takes a bool or an integer and returns a bool.  A `bool` can be a parameter, a return type, a
struct field and a kernel argument (an `int32_t` in a launcher); a vector / tensor OF bool is not
supported yet -- use `int` or `uchar` elements holding 0 / 1.
```lisp
(def-function in-range (x lo hi)
  (declare #'(int int int => bool))
  (and (>= x lo) (< x hi)))

(def-function count-if-on (on n)
  (declare #'(bool int => int))
  (if on (+ n 1) n))
```

Builtins have fixed types worth knowing: `get-global-id`, `get-local-linear-id`, `get-workgroup-id`,
`get-local-work-size`, `get-global-work-size`, `get-num-groups` return `ulong`; `warp-size`, `warp-lane`,
`warp-id` return `uint`.

**An element holds exactly its own type.**  `(set! (~ v i) x)` with an `x` of any other type is a compile
error ("convert it explicitly") -- the rule a plain variable's `set!` always had.  That includes literals:
a `long` element takes `7l`, a `ulong` one `8ul`, a `double` one `1.0d` or `(to-double x)`.  Narrow a
float into a 16-bit element with `(to-half x)` / `(to-bfloat16 x)`, both round-to-nearest-even (before
endeavour 186 such a store silently wrote 4 bytes into a 2-byte slot, BUG 059).  Avoid the scalar
`bfloat16` literal and scalar `bfloat16` arithmetic on SPIR-V for now (BUG 121); `bfloat16` / `half` are
well supported inside the MMA paths.

---

## 5. Memory and storage handles

```text
(def-type in-vec  (vector float :address-space :global :align :compact))
(def-type mat-t   (matrix float :address-space :global :align :compact :contiguous-term :row-major))
(def-type out-c   (cell float :address-space :global))   ; a single value
```

- `(~ v i)`, `(~ m row col)`, `(~ c)` read; `set!` on the same form writes.
- `(length~ v)` is the element count.
- **Built-in shorthands, no `def-type` needed**: `(in-vec float :compact)` / `(out-vec float :compact)`,
  `(in-mat float :compact)` / `(out-mat float :compact)` and `(in-cell float)` / `(out-cell float)` are
  `:global` handles; the second argument is the align.  Further keys are appended, e.g.
  `(in-vec float :compact :cache :streaming)`.  `in-` and `out-` are the same type -- `&out` still decides
  what is read-only -- and a file's own `(def-type in-vec ...)` replaces the built-in.
- **Kernel parameters must be complete types**: give every `:address-space`, and every compile-time
  property of a struct element.  Storage handles cannot be nested (`(cell (cell ...))` is refused).
- **Scratch memory**: `(make-scratch-vector float :match-workgroup-size)` (also `:match-num-warps-per-workgroup`,
  `make-scratch-matrix`, `make-scratch-cell`).  It is workgroup-local by default and the compiler adds the
  allocation to the kernel's launch for you.
- **Barriers**: `(sync-workgroup)` between writes and reads of shared scratch.
- **Read-only inputs**: put the outputs after `&out`.  Tensors declared before `&out` are read-only, so
  their loads use the read-only path (`ld.global.nc` on NVIDIA) -- a signature with no `&out` gets none.
- **Cache hints**: a `:global` type can add `:cache :streaming`, `:reused`, `:no-l1`, or
  `(:streaming :prefetch 256)`.  The hint is not part of the type, views and tile operations inherit
  it, and it never changes a result.  It is a knob to measure, not a default: about 3% on an H100
  streaming reduction, nothing on B200 (ideal_001, *Cache hints*).

---

## 6. Control flow and loops

- `if` (both branches the same type), `when`, `unless`, `cond`.
- Bounded loops only: `(dotimes (i n) ...)`, `(dec-times-by-half (s 32ul) ...)` (s = 32, 16, ... 1),
  and the other members of the `dotimes` family (chapter 13).
- The **`+` variants** (`dotimes+`, `dec-times-by-half+`, `when+`, `if+`) PROVE the condition / trip count is
  uniform across the workgroup.
- **Two levels of uniform** (Endeavour 194).  A BARRIER (`sync-workgroup`, `to-workgroup-uniform`, a tile
  op, or a call to a function holding one) needs every thread of the WORKGROUP to arrive: only under
  workgroup-uniform conditions and loop bounds.  A WARP COLLECTIVE (shuffle, `reduce-warp`, a vote,
  `to-warp-uniform`, `sync-warp`, or a call reaching one) needs only its WARP: a warp-uniform condition or
  plain-loop bound is enough.  Warp-uniform values: `to-warp-uniform`, `(warp-id)`, a variable after
  `reduce-warp`, a vote's result (`warp-ballot`, `warp-any?`, `warp-all?`), a function whose returns are
  all warp-uniform.  `if+` / `dotimes+` need workgroup-uniform.
- `to-workgroup-uniform` / `to-warp-uniform` BROADCAST (local thread 0 / lane 0) -- each costs a barrier /
  a shuffle and is a collective itself.  `(declare (uniform x))` asserts for free.
- **Strides** hand each thread its work: `loop-vector-stride` (one vector), `grid-stride`, `tile-stride`,
  `matrix-multiply-tile-stride` (§10), `hardware-stride`, `workgroup-stride` (chapter 13).
- `return-from-loop` leaves the innermost `dotimes`-family loop.  No barrier in a loop that holds one;
  warp collectives only if every exit is warp-uniform (and, on SPIR-V, not in a nested loop -- BUG 141).
- No recursion, no `while`.
- A collective gated on a warp: write `(when (= (warp-id) 0u) ...)`.  A `wid` computed from the local id
  is the same number, but the compiler cannot prove it warp-uniform and refuses the shuffle inside.
- **Electing threads** (chapter 13): `when-thread-is` (one thread of the launch), `when-thread-in-group-is`
  (that thread of every workgroup), `when-group-is` (every thread of one workgroup), `when-thread-in-warp-is`
  (that lane of every warp), `when-is-last-workgroup` (every thread of the workgroup that arrives last).
  Ids: an atom is ONE id, the linear id -- `(when-thread-is 0 ...)`, `(when-thread-is n ...)`; a list of 2 or
  3 is one per dimension -- `(when-thread-is (9 5) ...)`.  A computed single id goes in a list of its own,
  `(when-thread-is ((- n 1)) ...)`: bare, `(- n 1)` would be three ids, and is refused.  The linear id is
  workgroup-major (it is the row-major index only in 1-D).  `when-is-last-workgroup` takes BINDINGS:
  `(when-is-last-workgroup () ...)`, `(when-is-last-workgroup (wg) ...)`; everything every workgroup wrote
  before it is visible in its body, and a `sync-workgroup` there is fine.  So is one in `when-group-is`
  with literal ids; in a single-thread election it is refused.

---

## 7. Math

| Available | Notes |
|---|---|
| `+ - * /` | `/` on integers truncates.  `(- x)` negates. |
| `min max clamp abs` | int and float.  `(clamp x lo hi)`. |
| `floor ceil round` | one argument: float -> int.  Two arguments: integer division; `(let ((q r (floor a b))) ...)` gives the remainder too. |
| `rem mod` | `rem` truncates (like C `%`); `mod` floors: `(mod -1 4)` is 3.  Int and float. |
| `sqrt rsqrt` | float / double. |
| `exp log log2 exp2 sin cos tan asin acos atan tanh erf pow atan2` | float / double.  PTX needs libdevice (§1). |
| `ash logand logior logxor lognot popcount op-bit-reverse` | integers.  `(ash x n)`: n > 0 left, n < 0 right, defined for any n.  `op-bit-reverse` reverses all the bits (one `brev` / `OpBitReverse`). |
| `shift-left shift-right rotate-left rotate-right` | integers.  The count is taken MOD the bit width (`(shift-left 1u 33)` is 2; a negative count wraps too, it does not reverse direction).  One instruction, where a run-time `ash` is a select chain: use these in hot loops. |
| `op-fma op-saturate op-min3 op-max3 op-rsqrt-approx` ... | hardware ops, chapter 32/07. |
| `*! +! -! widen` | widening ops; on the basic types they are `* + -` and the identity.  Quantized types: §11. |
| `to-sat` | `(to-sat char x)`: float to integer, nearest (ties to even), saturating, NaN to 0. |
| complex | `+ - * /`, `exp log sqrt sin cos abs`, `conjugate magnitude phase` on `(complex float)` -- §17. |

Not yet: the other chapter 14 bit-twiddling ops (`op-count-leading-zeros`, ...), the chapter 15
pack/unpack ops, `fmin` / `fmax` (use `min` / `max`).

---

## 8. Threads, warps and workgroups

`(get-global-id 0)`, `(get-local-id 0)`, `(get-local-linear-id)`, `(get-workgroup-id 0)`, `(warp-lane)`,
`(warp-id)`, `(warp-size)`; `(sync-workgroup)`; shuffles `shuffle`, `shuffle-up`, `shuffle-down`,
`shuffle-xor`; votes `warp-ballot`, `warp-any?`, `warp-all?`.

**Votes** (Endeavour 212) take one predicate, a condition as for `if` (a comparison, or an integer:
nonzero is true; a float is refused).  `(warp-ballot p)` is a `uint` with bit L set iff lane L's `p` holds
(16 bits used on BMG, 32 on NVIDIA); `(warp-any? p)` / `(warp-all? p)` are 0 / 1 conditions like a
comparison.  Each is ONE instruction (`vote.sync` / `OpGroupNonUniformBallot`, `Any`, `All`), a warp
collective with the shuffles' rules, and its result is warp-uniform.  The radix-sort rank of a lane
among the lanes holding the same digit is a ballot per digit bit, then
`(popcount (logand peers (- (shift-left 1u (warp-lane)) 1u)))` -- see `tests/spec/212-warp-vote/02`.
Build the per-bit flip with arithmetic, `(lognot (logxor v (- 0u bit)))`, not a per-lane `if` (BUG 109).
**`(lognot mask)` on BMG sets bits 16..31 -- lanes that do not exist.**  AND it with the warp's real lanes,
`(shift-right (lognot 0u) (- 32u (warp-size)))`, before you count it.
Per-warp shared state is sized with `(warp-size)` in the scratch size, e.g.
`(make-scratch-vector smem-vec (* 256 (/ 256 (warp-size))))` for 256 words per warp: it folds to a number for
the target being compiled (8 warps x 256 on NVIDIA, 16 x 256 on BMG) -- no shared memory wasted on NVIDIA.

`(warp-size)` comes from the hardware profile: 32 on NVIDIA, 16 on BMG.  **On SPIR-V a warp collective
(shuffle, warp reduction) needs `--hardware-profile=...` AND a literal `(local-size :set-to N)` that is a
multiple of the profile's SIMD width** — Crisp refuses rather than guess the subgroup size.  A kernel
that assumes one warp per workgroup must make `local-size` EQUAL the warp width (32 NVIDIA, 16 BMG).  (Write the
literal; `(local-size :set-to (warp-size))` is not yet accepted there — BUG 118.)

```lisp
;; One warp per workgroup: the warp sums its lanes with a butterfly of shuffles.
;; local-size must be exactly one warp: 32 on NVIDIA -- write 16 for --hardware-profile=bmg.
(def-type in-vec  (vector float :address-space :global :align :compact))
(def-type res-vec (vector float :address-space :global :align :compact))

(def-kernel warp_sum (A &out Res)
  (declare #'(in-vec &out res-vec => nil)
           (global-size :derive-from A :strategy :strided)
           (local-size  :set-to 32))
  (let ((sum 0.0))
    (loop-vector-stride A (i)
      (set! sum (+ sum (~ A i))))
    (dec-times-by-half+ (s (/ (warp-size) 2u))
      (set! sum (+ sum (shuffle-xor sum s))))
    (when (= (warp-lane) 0u)
      (set! (~ Res (get-workgroup-id 0)) sum))))
```

**Atomics** take a place `(~ v i)`.  `atomic-add! atomic-sub! atomic-inc! atomic-dec! atomic-min!
atomic-max! atomic-xchg! atomic-cas! atomic-binop! atomic-op!` read-modify-write it and return the OLD
value; `(atomic-load place)` and `(atomic-store! place v)` are a plain atomic read and write (32- and
64-bit scalars only).  Every one is relaxed at device scope: it **orders nothing**, so a publish is
data, `(mem-fence)`, flag, and a poll is flag, `(mem-fence)`, data.  An atomic may read an `&out`
(a plain `(~ out i)` read may not), so a kernel can poll the flags it publishes into.  A complete
publish / poll kernel, run on metal: `tests/spec/195-atomic-load/05-publish-poll-across-workgroups-metal.crisp`.
`atomic-load` is not differentiable; an integer `atomic-store!` is inert under `--differentiate`.

---

## 9. Reductions

Do not hand-roll a reduction unless you have a reason: `reduce-vec` does the whole thing — per-thread,
per-warp, per-workgroup and across workgroups — and picks the strategy for the hardware.

```lisp
(def-type in-vec (vector float :address-space :global :align :compact))
(def-type out-c  (cell float :address-space :global))

(def-kernel vec_sum (A &out out)
  (declare #'(in-vec &out out-c => nil)
           (global-size :set-to 128)
           (local-size  :set-to 64))
  (reduce-vec #'+ A 0.0 out))
```

Building blocks when you need them: `reduce-warp`, `reduce-workgroup`, `grid-reduce!` (chapters 18-24,
including several values at once).  A reduction's binop must be associative AND commutative: the order
and grouping of the combines are not fixed.  Scans, and the segmented reductions built on them, need only
associativity: see section 19.

---

## 10. Matrix multiplication

`matrix-multiply-tile-stride` walks output tiles and the K dimension for you; you load tiles, multiply,
and store.  A minimal (scalar) version:

```lisp
(def-type mat-t (matrix float :address-space :global :align :compact :contiguous-term :row-major))

(def-kernel mm_tiles (A B &out C)
  (declare #'(mat-t mat-t &out mat-t)
           (global-size :set-to 1)
           (local-size  :set-to 1))
  (let ((A-tile (make-scratch-matrix float (4 4)))
        (B-tile (make-scratch-matrix float (4 4)))
        (C-tile (make-scratch-matrix float (4 4)))
        (K      (inner-dimension A B)))
    (matrix-multiply-tile-stride C C-tile K 4 (grid-y grid-x grid-k)
      (when (= grid-k (to-ulong 0))
        (fill-tile C-tile 0.0))
      (load-tile A A-tile (grid-y grid-k))
      (load-tile B B-tile (grid-k grid-x))
      (dotimes (i 4)
        (dotimes (j 4)
          (dotimes (kk 4)
            (set! (~ C-tile i j)
                  (+ (~ C-tile i j) (* (~ A-tile i kk) (~ B-tile kk j)))))))
      :epilogue
      (store-tile C-tile C (grid-y grid-x)))))
```

For speed, use the tensor-core / XMX paths (register tiles and `mma`), async tile loads, rings and warp
specialization — chapters 57-60, and the tuned kernels in `performance/matmul-bmg/` and the matmul
benchmarks.  These need `--hardware-profile`.

**Scratch-tile shapes for `mma.sync` (NVIDIA).**  A 16-bit `half` / `bfloat16` scratch tile that feeds
`mma-accumulate-via-tile` is read with `ldmatrix` when its row is a multiple of 16 bytes (endeavour 216).
The compiler also XOR-swizzles its layout against shared-memory bank conflicts (endeavour 217) when the
row pitch is a power of two of at least 32 bytes and the whole tile is a multiple of max(1024, 8 x pitch)
bytes.  You write nothing for either, but other shapes silently take the slower path.  `(64 32)` and
`(32 64)` half tiles qualify; `(48 16)` (1536 bytes) and `(16 48)` (a 96-byte pitch) stay unswizzled
(`tests/spec/217-swizzle/02` and `05`).  A tile filled by a TMA (`:block`-barrier) `load-tile`, stored
with `:via`, or passed to a function also stays unswizzled.

**16-bit output.**  A 16-bit MMA accumulates in `float`, and an element holds exactly its own type, so
storing the accumulator into a `half` / `bfloat16` matrix is refused.  Put the conversion on the store's
SOURCE: `(store-tile (to-half C-tile) C (grid-y grid-x))`, `(store-tile-at (to-half D) C (row col))`, or
`to-bfloat16`.  It works on register tiles and wgmma accumulators, PTX only (endeavour 196).  Each
element is converted (round-to-nearest-even) as it is stored -- no half copy of the tile is made -- and
`(to-half X)` is legal there only when X is an MMA accumulator.

**Fused activation: `:transformF` on the store.**  `(store-tile C-tile C (grid-y grid-x) :transformF
#'relu)` applies your function to each element as it is stored.  It works on every accumulator: register
tiles (PTX and SPIR-V), wgmma and tcgen05 (endeavour 210).  It runs before the conversion:
`(store-tile-at (to-half D) C (row col) :transformF #'relu)` is relu, then round.  `map-elements!` on
the accumulator does the same in registers.  An accumulator store takes no other option, so
`:transpose` / `:barrier` on one is refused.  A floating-point `:transformF` is refused under
`--differentiate` (its backward is not built yet).

**Async loads without TMA (A100 / L4).**  `load-tile ... :barrier bar` with a plain `(make-async-barrier)`
lowers to `cp.async`.  It copies the tile's last dimension in 16-byte chunks (8 halves, 4 floats) when a
run-time check finds the layout contiguous and chunk-aligned, else element by element -- so 16-bit tiles
work too.  It assumes the tensor's base address is 16-byte aligned (any allocation is).

**wgmma with a row-major B (H100).**  `wgmma-accumulate-via-tile` reads B as `(N K)` by default.  For
the plain `a @ b` layout -- B `(K N)`, N-contiguous -- stage a `(K N)` tile and add `:b-major :mn`:
`(wgmma-accumulate-via-tile (64 256 64) D A-tile B-tile :swizzle :128b :b-major :mn)`.  Needs a `half` /
`bfloat16` B, `:swizzle :128b`, and N a multiple of 64 (endeavour 198).  No transpose kernel needed.

**Accumulator stores are packed.**  `store-tile` / `store-tile-at` of a register tile or wgmma
accumulator writes each thread's adjacent column pair as one store when a run-time check finds the pair
contiguous and aligned (the normal case), else element by element (endeavour 197).  Carrying both
versions costs a wgmma kernel registers (164-168 against 96 on the H100 sec3 kernels).  If C has an even
number of columns and is declared `:align :compact :contiguous-term :row-major`, `(declare (even-columns
C))` on the kernel drops the fallback for `store-tile` (endeavour 210).  If C's column count is in fact
odd, the kernel faults; it does not write wrong values.  Measure it: fewer registers let more workgroups
share an SM, which helped the multicast matmul 10-14% and slowed the plain cluster one.

**tcgen05 accumulator stores go 16 bytes at a time (B200).**  A tcgen05 thread holds a whole row, so
`store-tile` / `store-tile-at` of a tcgen05 accumulator writes each 32-column chunk as 16-byte vector
stores when a run-time check finds the row contiguous and the chunk 16-byte aligned (the normal case
for a `:row-major` C whose rows start on 16 bytes), else as 197's pairs, else element by element
(endeavour 215).  Nothing to write: it is automatic.  On the B200 matmul it took the kernel from 226 to
175 us; a C whose rows are only 4-byte aligned pays for it (257 us).

**Store a wgmma accumulator through the TMA (H100).**  Add `:via :tma`:
`(store-tile-at (to-half D) C (row col) :via :tma)`.  Each warp stages its rows in shared memory with
`stmatrix` and one lane issues TMA stores, so the stores leave as full 128-byte lines and finish
asynchronously -- on the H100 matmul it is 11% of the whole kernel (endeavour 199).  Rules: the source is
a wgmma accumulator converted with `to-half` / `to-bfloat16`, C is a `:row-major` kernel parameter of
that element type, N is a multiple of 64, and the kernel declares `(local-size :set-to N)`.  The compiler
adds a staging buffer of 16 KB per warpgroup (+1 KB) to the kernel's shared memory -- leave room for it
under the 227 KB limit.

**Blackwell (B200): tcgen05** -- endeavour 208, MMA_CORRECT on a B200.  Compile with
`--ir-target-arch=sm_100a`; plain `sm_100` is refused.  The accumulator lives in tensor memory:
`(make-tcgen05-accumulator float (128 N) 0.0)` in a `let`, or `(make-tcgen05-accumulator-ring float (128 N)
:ring-count 2)` and `(ring-get ACC s)` for two of them.

- **Rules:**
  - M is 128, and N is a multiple of 16 up to 256.
  - A kernel's accumulators fit in 512 columns (N each).
  - The initial value is 0.
- **The accumulate:** `(tcgen05-accumulate-via-tile (128 N K) D A B :swizzle :128b)`.
  - A is `(128 K)` and B is `(N K)`, TMA-loaded with `:swizzle :128b`.
  - B may instead be the row-major `(K N)` tile of a plain `a @ b`: add `:b-major :mn` (half /
    bfloat16 only; endeavour 213).  The B200 matmul_v2 entry dropped a 34 us transpose this way.
  - K is 64 for half / bfloat16, 32 for float (tf32), and 128 for char / uchar.
  - 8-bit operands (char, uchar, a `def-qint`) need an int or `(accum Q)` accumulator:
    `(make-tcgen05-accumulator int (128 N) 0)`.  The qint and sign rules are the other MMA paths'.
  - Without options it is synchronous.  With `:on-complete BAR` it returns at once, and BAR arrives
    when the multiply is done.
  - `(tcgen05-commit BAR)` signals that every multiply so far is done.
- **Storing it back:** `store-tile` / `store-tile-at` (and `:via :tma` with `to-half` / `to-bfloat16`)
  must run on exactly 4 warps, so the storing role is 4 warps, or the kernel is 128 threads.
  `(store-tile-at (to-q-out D 1.0) C (row col))` requantizes an int accumulator as it stores it (direct
  stores only, not `:via :tma`).
  - A fused activation is `:transformF` on the store, not `map-elements!`.  The accumulator is in tensor
    memory, so `map-elements!` on it is refused.  Direct stores only, not `:via :tma` (endeavour 210).
- **Block-scaled microfloats:** a matrix of a `def-microfloat-block` holds its packed codes, `(M K)`
  in elements.  Its scales are a vector of `(scale BLOCK)`.
  - Declare their layout: `(scale-layout SA :of A :blocked-128x4)`.
  - Load a block tile with `(load-tile A A-tile (gy gk) :scales SA :barrier bar :swizzle :128b)`, and
    multiply two of them.
  - The blocks are NVFP4 (fp4, fp8-e4m3, 16), MXFP4 (fp4, fp8-e8m0, 32) and MXFP8 (fp8-e4m3/e5m2,
    fp8-e8m0, 32).
  - K is 256 for fp4 and 128 for fp8.  N is 128 or 256.  The accumulator is float.  The design
    document has the layout.
- **`matrix-multiply-tile-stride`** takes a tcgen05 accumulator as its C-tile, and resets it per tile
  for you.
- **Not built yet:** M = 64, `cta_group::2`.  It is forward-only.

---

## 11. Quantized integers and microfloat blocks

The design document's chapters 33 and 34 have the whole API; this is the working subset.

**Quantized integers.**  `real = scale * q`, symmetric (no zero-point).  The scale is a run-time float you
pass where a conversion needs it.

```lisp
(def-qint q-a :base char :accum int)      ; defines q-a, q-a-accum and to-q-a
(def-type fv (vector float :address-space :global :align :compact))
(def-type qv (vector q-a :address-space :global :align :compact))
(def-type fc (cell float :address-space :global))

(def-kernel qdot (x y s &out qx d)
  (declare #'(fv fv fc &out qv fc => nil) (global-size :set-to 1))
  (let ((sc  (~ s))
        (acc (widen (to q-a 0))))             ; an accumulator, starting at 0
    (dotimes (i (length~ x))
      (let ((a (to-q-a (~ x i) sc))           ; round(x / sc), ties to even, saturating
            (b (to-q-a (~ y i) sc)))
        (set! (~ qx i) a)
        (set! acc (+ acc (*! a b)))))         ; char x char -> int, exact
    (set! (~ d) (to-float acc (* sc sc)))))   ; an accumulator's scale is the product of the scales
```

- **Arithmetic.**  Base values: `*!`, `+!`, `-!` (each widens to the accumulator), `max`, `min`, and
  comparisons.  Accumulators: `+`, `-`, `max`, `min`.  Plain `+ - *` on base values is refused with "use
  `*!`" and similar; `/` is refused.  Narrowing saturates, accumulators wrap.
- **Conversions.**  `(to-q-a x scale)` float to q; `(to-float q scale)` q or accumulator to float, at the
  scale's type; `(to-q-a acc multiplier)` narrows an accumulator, with `multiplier = s_a * s_b / s_out`.
  `(to int q)` and `(to q-a 5)` are raw casts that apply no scale.  `(to-sat char x)` is the saturating
  float-to-integer conversion on plain types.
- **Two `def-qint`s never mix**, even with identical parameters, because the scale belongs to the data.  A
  mixed-sign product must be declared: `(def-qint-product q-dot (q-act q-wt) :accum int)`, and then
  `(accum q-act q-wt)` is `q-dot`.  Different scales meet in float:
  `(to-q-out (+ (to-float x sx) (to-float b sb)) so)`.
- `(accum T)` and `(base T)` work in any type position, including a handle's or register tile's element.
  On the basic types both are `T`.
- **Tensor hardware.**  Integer MMA takes 8-bit operands (`char` / `uchar` or a qint over them) and an `int`
  accumulator.  On BMG it is `mma-accumulate-via-tile` with `(8 16 32)`, and the narrowing is a second
  step: store the `int` tile, then `to-q-a` each element (a direct `(store-tile (to-q-a D m) ..)` is
  refused on SPIR-V).  On NVIDIA Hopper it is `wgmma`, K=32 per slice, with B `:col-major`, and
  `(store-tile-at (to-q-out D m) C (r c))` narrows as it stores.  On A100 / Ada (and Hopper) it is also
  `mma-accumulate-via-tile` with `(16 8 32)` into an `int` register tile, B `:col-major` -- the
  `mma.sync` m16n8k32 instruction.  That tile must be `int` (or an `(accum T)` over `int`): `mma.sync`
  accumulates signed 32-bit.
- **Which accumulator a quantized MMA takes.**  Only operands that ARE qints constrain it; plain `char` /
  `uchar` operands are untyped bytes.  Both plain: any 32-bit integer accumulator, including any
  `(accum T)` (the accumulator's type then asserts the scale; that is your claim).  One qint `T`: the
  accumulator must be `(accum T)`, not plain `int` and not another qint's.  Two different qints: they
  need a `def-qint-product`, and the accumulator is `(accum T U)`.  This is looser than scalar code,
  where `(*! q-a char)` is refused: an MMA operand is usually a raw host buffer.  Typed and plain
  kernels emit the same instructions.
- **Gradients** are straight-through: `to-q` and the narrowing pass the adjoint through, zero when
  saturated.  Train in float with the fake-quant pattern `(to-float (to-q-a x s) s)`, which gives
  `dy/dx = 1`.  Integer MMA has no backward.  Check such gradients with `VERIFY-AUTODIFF ... fd=off
  expect.x=...`, because finite differences see the step function.

**Microfloat blocks.**  Small float codes in blocks that share a scale.  A block type is a record over
two handles, packed codes and one scale per block:

```lisp
(def-microfloat-block mf-w :base fp4 :scale fp8-e4m3 :accum float :shape (16))   ; NVFP4

(def-kernel quant (x &out c s)
  (declare #'(mf-w-floats &out mf-w-codes mf-w-scales)
           (global-size :derive-from s :strategy :strided))   ; one thread per block
  (let ((w (make-mf-w :codes c :scales s)))
    (quantize-to-mf-w x w)))
```

- Formats: `fp4` (E2M1), `fp8-e4m3`, `fp8-e5m2`, and `fp8-e8m0`, which is a scale only.  `:accum` is
  `float`; `:shape` is one block size, even for `fp4`.
- The block defines the handle types `NAME-codes`, `NAME-scales` and `NAME-floats`, and `make-NAME`.
  Take the handles as kernel parameters and build the block inside: a block, or any record holding a
  handle, cannot be a kernel parameter.
- `quantize-to-NAME` strides over the scales, one thread per block, so size the launch from them.
  `dequantize-from-NAME` strides over the floats; launch it from a separate kernel, because each block is
  written by one thread and read by many.
- One element: `(to-float w i)` decodes and scales; `(~ w i)` is the raw code.
- Every handle must hold whole blocks.  This is not checked.
- The scale rounds up, so a block's largest element is never clipped.  `fp4` packs the even element in
  the low nibble.
- No arithmetic on blocks or codes, and `(*! w w)` is refused: dequantize to `half` or `float` and use
  the MMA paths.  Native block-scaled MMA is Blackwell's `tcgen05` (section 10): a matrix of the block
  type, multiplied in hardware, with no dequantize step.
- For training, `(fake-quant-NAME x y)` writes each element of `x` through the format into `y`, with
  `dy/dx = 1` backward.  `quantize-to`, `dequantize-from` and the element reads have no gradient.

---

## 12. Automatic differentiation

`--differentiate` compiles a kernel's backward pass: for every `&out` output it produces gradients for
the inputs.  Most of the language is differentiable (including `sqrt`, `abs`, `clamp`, the
transcendentals, reductions with a declared VJP, matmul).  A kernel needs inputs and at least one `&out`.
Integer results (`floor`, bit ops) carry zero gradient, but quantized conversions are straight-through
(§11).  A store with a floating-point `:transformF` is refused by name (no backward yet, BUG 159); apply
the function with `map-elements!` before the store, which differentiates.  See chapter 44.

Do not name a parameter `<P>_grad` for another parameter `P` (`out_grad` next to `out`).  Symbols are
case-insensitive, so in the backward it *is* the generated gradient of `P`; the compiler refuses it ("has
the name the backward kernel gives the gradient of parameter ...").  Call it `dout`.

**soa-vectors differentiate.**  The gradient of a `(soa-vector S ...)` is a `(soa-vector S_ADJ ...)` with
the same address space and alignment, where `S_ADJ` is the struct's shadow struct (chapter 44).  The
signature is the vector one:

```lisp
(def-struct sample (x float) (w float))

(def-kernel soa_sq (sv &out out)
  (declare #'((soa-vector sample :address-space :global :align :compact)
              &out (vector float :address-space :global :align :compact))
           (global-size :set-to 4))
  (let ((i (get-global-id 0)))
    (set! (~ out i) (+ (* (x~ sv i) (x~ sv i)) (* 3.0 (w~ sv i))))))
;; backward: soa_sq_grad (sv out out_GRAD &out sv_GRAD), sv_GRAD a (soa-vector sample_ADJ ...)
```

- `S_ADJ`'s members have promoted types: integers and `half` / `bfloat16` become `float`, `long` / `ulong`
  become `double`.  A host sizes a gradient soa-vector by `S_ADJ`: a `half` member is 4 bytes per element
  in the gradient.
- These differentiate: member reads; member `set!`, `atomic-add!` and `atomic-sub!` into a soa-vector
  `&out`; member views `(let ((xs (x~ sv))) ... (~ xs i))`; `(get-struct sv i)` read through its members;
  `loop-soa-stride`; scratch soa-vectors; soa-vector parameters of a `def-function`.
- Keep views, `get-struct` copies and scratch soa-vectors simple.  The backward rewrites them to plain
  member accesses only when the name is bound once and never `set!`, and the soa-vector is never rebound.
  Check anything more elaborate with `VERIFY-AUTODIFF`.
- Refused or absent: a member write into a soa-vector *input*; a written `get-struct` copy.  A kernel that
  changes a soa-vector in place has no `&out`, so it has no backward.  Give it an `&out` soa-vector instead.
- A templated `def-function` with a soa-vector parameter, called from a kernel compiled with
  `--differentiate`, needs its instance spelled out: `(gen-sum-xw sample)` after the template.  The forward
  compile deduces `S = sample` from the call, but the backward is built before that deduction (BUG 190).

**Vectors of structs differentiate too** (endeavour 224): the gradient of a `(vector S ...)` is a
`(vector S_ADJ ...)`, and `(m~ v i)` -- member `m` of element `i`, as on a soa-vector -- reads, writes and
scatters its adjoint per member.  Struct VALUES (a `(* z w)` on complexes, a call's result, an element
handed to a function) are scalarized before the backward walk: one real per member, with every template
function or struct operator that takes or returns a struct inlined.  Refused, with a message: a struct
element passed whole to a plain (non-template) `def-function` -- make it a template, or pass members -- and
a `cell` of a struct.

---

## 13. Performance

- Start from the measured guidance in `docs/performance-levers.md`.
- Pick the hardware profile that matches the device; it drives tile shapes, register budgets and the
  warp width.
- `(declare (occupancy-target N))` and the profile's `:stream-occupancy-target` bound registers on NVIDIA
  (registers per thread = 65536 / N).  **Do not hand-set a higher target than the profile's** -- a kernel
  that needs more registers than the bound allows is SPILLED by ptxas, silently (BUG 124).  Leave it to the
  profile, or turn it off with `(occupancy-target nil)`; whatever you choose, check that `ptxas -v` (or a
  contest site's report) shows a stack of 0 bytes.
- A workgroup above 256 threads has a launch limit on registers per thread: 168 at 288 threads, which is
  less than 65536 / 288.  With `(local-size :set-to N)` the compiler tells ptxas the size and ptxas stays
  under the limit by itself.  If a kernel still cannot launch, the harness stops with `too many resources
  requested for launch`.  Fix the workgroup size, or set `(declare (max-registers N))`, which ptxas meets
  by spilling.  `(declare (warn-max-registers N))` only warns.  Both go on a kernel, not on a helper
  function.
- `(declare (unroll t))` / unroll counts on loops.
- Reductions: `reduce-vec`.  Matmul: the MMA paths above.  Elementwise: `loop-vector-stride`.
- Compare against `benchmarks/` and `performance/` before claiming a speedup.

### Memory-bound streaming kernels (elementwise maps, vector add, ...)

The work is moving bytes, so the levers are bytes per instruction and loads in flight -- not occupancy:

```lisp
(def-type in-vec  (vector float :address-space :global :align :compact))
(def-type out-vec (vector float :address-space :global :align :compact))

(def-kernel vector_add (A B &out C)
  (declare #'(in-vec in-vec &out out-vec => nil)
           (global-size :derive-from A :strategy :strided)
           (local-size  :set-to 256))
  (let ((n  (length~ A))
        (n4 (/ n 4ul))
        (a4 (make-vector A float4 :length n4))      ; 128-bit loads and stores
        (b4 (make-vector B float4 :length n4))
        (c4 (make-vector C float4 :length n4)))
    (loop-vector-stride a4 (i)
      (declare (unroll 4))                          ; keeps several loads in flight per thread
      (set! (~ c4 i) (+ (~ a4 i) (~ b4 i))))
    (let ((tail (+ (* n4 4ul) (get-global-id 0))))  ; the 0..3 elements float4 cannot cover
      (when (< tail n)
        (set! (~ C tail) (+ (~ A tail) (~ B tail)))))))
```

Measured on LeetGPU's H100 (challenge 01, 2026-10-16), one change at a time:

| Variant | Registers / stack | Time |
|---|---|---|
| scalar, `unroll 4`, `(occupancy-target 2048)` | 32 / **72 B** (spilled) | 0.16 ms |
| scalar, `unroll 4`, no target | 56 / 0 | 0.12 ms |
| the kernel above (`float4` + `unroll 4`) | 64 / 0 | 0.12 ms |
| `float4`, no unroll | 32 / 0 | 0.13 ms |

So: no hand-set occupancy target, keep the unroll, and prefer `float4` -- it was a wash on H100 but is the
form that matters on older GPUs.  Still open: whether one `float4` per thread
(`:strategy :one-thread-per`, no loop) beats the strided loop on H100.  The `float4` rows were measured
before endeavour 186 fixed BUG 125: a view of a read-only input now keeps the `.nc` read-only load
(`ld.global.nc.v4`), so they may improve.  The CUDA launcher Crisp hoists now prints the registers and
local (spill) bytes the driver reports, so a spill shows up without `ptxas -v`.

---

## 14. What Crisp refuses (on purpose)

Recursion; unbounded loops; `let*`; `eq`-family equality; storage handles inside storage handles; incomplete
types at the kernel boundary; `voidp` as a `def-kernel` parameter; a record holding a handle (including a
microfloat block) as a `def-kernel` parameter; two-argument `floor` on floats; a warp collective on SPIR-V
without a pinned subgroup size; reusing one explicit kernel name for two template instantiations; defining
an operator the compiler lowers directly (`(def-function + ...)`, also `- * / *! < <= > >= = max min`: name
the function instead); plain `+ - *` on quantized base values (§11).  Each refusal is a compile error that
says what to do instead.

---

## 15. Checking your work

1. Compile for BOTH targets: `--ir-target=spv --hardware-profile=bmg` and `--ir-target=ptx`.
2. Read the generated code when performance matters (`.ptx`, or `llvm-spirv -to-text` on the `.spv`).
3. Run it: `--hoist=L0` (Intel) or `--hoist=CUDA` writes a host program; or write a spec in
   `tests/spec/` with `TEST-HOIST[L0]` and `HOIST-EXPECT: BUFFER name: v0 v1 ...` (see `docs/tests.md`).
   Put several cases in ONE kernel and build operands from a run-time value such as
   `(to-int (get-workgroup-id 0))` so nothing is constant-folded away.
4. For gradients: `VERIFY-AUTODIFF: input=1.5 atol=1e-3 expect.input=2.0` checks against finite differences.
5. Known issues live in `plan/bugs.md`; check it when something compiles but computes the wrong thing
   (BUG 120: on Intel drivers older than 32.0.101.9261, some integer operations inline in a kernel body --
   integer floor / round division, popcount, shifts -- misbehaved on the BMG.  Use that driver or newer.)

---

## 16. Debugging: `die`, runtime asserts and the log

None of this changes the host code that launches a kernel.  The die record and the log are module
globals; the generated launchers (`--hoist=L0` / `--hoist=CUDA`) read them back after the kernel and print
them.

**`die` stops the thread that calls it.**  It is always compiled.  The message is optional and must be a
compile-time string.  The first thread to die is recorded, and the launcher prints it:

```lisp
(def-type out-v (vector float :align :compact :address-space :global))

(def-kernel die_report (&out out)
  (declare #'(&out out-v => nil)
           (global-size :set-to 4)
           (local-size  :set-to 4))
  (when (= (get-local-id 0) (to-ulong 2))
    (die "thread two gives up"))
  (set! (~ out (get-local-id 0)) 7.0))
```
```text
BUFFER out: 7 7 2 7
DIE die_report.crisp:8 group 0 local 2: thread two gives up
```
The kernel still finishes: other threads run on (a `die` inside a function stops its callers too, and a
dead thread never hangs a `sync-workgroup` or an `await`).  Results are undefined after a death.

**Runtime asserts disappear unless you compile with `--runtime-checks`** (or `--logging-output`) — test
and all, like C's `assert` under `NDEBUG`.  With the flag, a failed assert dies, and its compile-time
strings become the DIE line's message.  The compiler's own bounds checks (`make-vector` and friends) are
compiled under the same flag and report the same way.
```lisp
(r-t-assert (!= (get-local-id 0) (to-ulong 2)) "lane check")   ; every thread tests
(r-t-assert-0 (<= (get-num-groups 0) (to-ulong 64)) "too many groups")  ; global thread 0 only
```

**`--logging-output` turns on `r-t-output`.**  Each call writes one message: compile-time strings and
scalar values (`int` `uint` `long` `ulong` `float` `double`, and `short` `char` `bool`).  Without the
flag the form and its arguments are compiled away.  `r-t-output-0` writes from global thread 0 only.
```lisp
(when (= (get-local-id 0) (to-ulong 1))
  (r-t-output "lane" (get-local-id 0) "x" 1.5))
```
```text
LOG kernel.crisp:18 group 0 local 1: lane 1 x 1.5
```
Under the flag a failed assert also writes its full message, runtime values included, before it dies.

**Choose who logs** — every thread that reaches an `r-t-output` writes.  Guard it:
`(when-thread-is 0 ...)` (global thread 0, one message per launch), `(when-thread-in-group-is 0 ...)` (one
per workgroup), or any condition of your own.  The log keeps the first messages to arrive, complete, and
when it overflows the launcher says what the launch needed:
```text
LOG FULL: kept 1024 bytes; the launch wanted 1296 (recompile with --logging-size=2K)
```

`(is-logging?)` and `(is-runtime-checking?)` are compile-time truths, for `if+` / `when+`.  Under
`--differentiate` the log is off (the gradient kernels are compiled without it); `--runtime-checks` still
applies.  More: `docs/ideal_001.md`, "Logging and Debugging"; specs in `tests/spec/193-logging-output/`.

---

## 17. Complex numbers

`complex` is built in (endeavour 224): `(complex float)` and `(complex double)`, two members `real` and
`imag`, laid out like C's `float complex` / `std::complex<float>` / `cuFloatComplex` (interleaved, real
first).  It is a template struct defined in Crisp in the compiler's prelude, so nothing is compiled unless
a kernel uses it, and it goes wherever a struct goes: by value, in a vector or tensor, or in a `soa-vector`
(planar: all real parts, then all imaginary parts).

```lisp
(def-kernel cplx_demo (zs &out out)
  (declare #'((vector (complex float) :address-space :global :align :compact)
              &out (vector float :address-space :global :align :compact))
           (global-size :set-to 4))
  (let ((i (get-global-id 0))
        (z (~ zs i))
        (w (make-complex :real 1.0 :imag -1.0))
        (q (/ (+ (* z z) (* 2.0 z)) w)))
    (set! (~ out i) (+ (magnitude q) (phase (conjugate z)) (real~ (exp z))))))
```

- Make one with `(make-complex :real a :imag b)`; read it with `(real~ z)`, `(imag~ z)`.
- `+ - * /` take two complexes, or a complex and a real of the same element type in either order;
  `(- z)` negates.  `exp log sqrt sin cos` and `abs` (= `magnitude`) take a complex.  Also `conjugate`,
  `magnitude`, `magnitude-squared`, `phase`.  `log` and `sqrt` are the principal branches (C99, numpy).
- On a vector of complex, `(real~ zs i)` is element `i`'s real part: readable, a `set!` place, and an
  `atomic-add!` place (a complex scatter-add is two float atomics).  `(real~ zs)` is a strided view of
  all the real parts.  Rank-1 only; on a rank-N tensor write `(real~ (~ t i j))`.
- Operators on any struct follow one rule: an operator or math function with a struct operand of type `S`
  calls `S-add`, `S-sub`, `S-mul`, `S-div`, `S-neg`, `S-exp`, ... (`S-mul-scalar` / `S-scalar-mul` with a
  real on the right / left).  Define `dual-mul` and `(* x y)` on duals works.  `(def-function * ..)` is
  still refused.  The name is the struct's name plus the word, so a hyphenated struct is fine
  (`isoceles-triangle-add`).  One clash: a struct named `S-scalar` and the struct `S` both want
  `S-scalar-add` (`S-scalar` + `S-scalar`, and real + `S`), so avoid a struct name ending in `-scalar`.
- On PTX, `exp log sin cos phase` (complex or not) need libdevice: pass `libdevice.10.bc` to the
  compiler (`$CUDA_HOME/nvvm/libdevice/`).
- `--differentiate` works through all of it; the gradient of a complex is `(dL/dreal, dL/dimag)` (PyTorch's
  convention for a real loss).  `tests/spec/224-complex/` has a `VERIFY-AUTODIFF` check for each function.
  That holds whether the complex values come in as parameters or are built in the kernel (`make-complex`,
  `cis`, `twiddle`; BUG 208, `tests/spec/225-fft/33`).  One gap: a template function of YOUR OWN whose
  body names `T` (`(as T 0.5)`), called on a complex local built from variables, is not differentiable --
  nothing at that point says what `T` is.  Write the constant as a plain `0.5`, which takes its operand's type.
- `(complex half)` / `(complex bfloat16)` are storage types (endeavour 225): host buffers and `fft!` tiles
  hold 16 bits, the transform computes in fp32 (§18).
- Not yet: a type constraint on `T` (`(complex int)` instantiates, uselessly).

## 18. FFT

`fft!` / `ifft!` (endeavour 225) transform a workgroup scratch tile of N `(complex T)` in place -- the
cuFFTDx model: the FFT is a statement inside YOUR kernel, so it fuses with whatever you do before and after
it.  Design doc: the *Fast Fourier Transform* chapter.

```lisp
(def-kernel lowpass_256 (xs &out ys)
  (declare #'((vector (complex float) :address-space :global :align :compact)
              &out (vector (complex float) :address-space :global :align :compact))
           (global-size :set-to 512)
           (local-size  :set-to 128))
  (let ((tile (make-scratch-vector (complex float) 256))
        (base (* (get-workgroup-id 0) 256ul))
        (t0   (get-local-id 0)))
    (dotimes (r 2)
      (let ((i (+ t0 (* (to-ulong r) 128ul))))
        (set! (~ tile i) (~ xs (+ base i)))))
    (fft! tile)
    (dotimes (r 2)
      (let ((k (+ t0 (* (to-ulong r) 128ul))))
        (when (and (> k 32ul) (< k 224ul))
          (set! (~ tile k) (make-complex :real 0.0 :imag 0.0)))))
    (ifft! tile)
    (dotimes (r 2)
      (let ((i (+ t0 (* (to-ulong r) 128ul))))
        (set! (~ ys (+ base i)) (~ tile i))))))
```

- The tile: `(make-scratch-vector (complex T) N)` (AoS) or `(make-scratch-soa-vector (complex T) N)` (SoA),
  N a power of two from 2 to 4096, T `float`, `double`, `half` or `bfloat16`.  Natural-order output.
- The workgroup size must be a literal `(local-size :set-to W)`, W a power of two; every thread of the
  workgroup must reach the `fft!` (it holds barriers).  One transform per workgroup: batch over the grid.
- `:norm` is `:backward` (default: `ifft!` divides by N, numpy's), `:ortho`, `:forward` or `:none`.
- Half / bfloat16 tiles round ONCE: the stages exchange through a compiler-owned fp32 buffer (N x 8 bytes
  of shared memory).
- `--differentiate` works (a semantic VJP: the gradient of `fft!` is an `ifft!`-shaped transform).  Copy
  into and out of the tile member by member -- `(set! (real~ tile i) (real~ xs i))` -- because under
  `--differentiate` a whole complex element is not copied (224).  `tests/spec/225-fft/31` checks the
  gradient of an FNO layer with respect to its weights on metal.
- Real input: put two real signals in one complex tile (z = a + i b) and split the spectrum afterwards
  (A_k = (Z_k + conj Z_{N-k}) / 2, B_k = (Z_k - conj Z_{N-k}) / 2i) -- no `rfft` yet.  The design doc's
  *Real input* section and `benchmarks/fno/crisp/fno_spectral_in.crisp` show it.
- Speed (endeavour 226, `benchmarks/REPORT-fno.md`): BMG at oneMKL's batched transform; H100 1.3-2.6x behind
  cuFFT on its own, and an FNO-1d layer built on it 1.16-4.5x faster than the PyTorch reference.  On NVIDIA
  the transform works in a swizzled shared-memory layout; the tile is in natural order before and after.
- The prelude has the pieces for your own variants: `cis`, `twiddle`, `fft-butterfly`, `reverse-index`
  and `op-bit-reverse`.
- Speed, batched 2^22 points, one transform per workgroup.  BMG: within 1% of oneMKL at N = 64 .. 1024, 90%
  at 4096; an FNO spectral layer fused with it is 2.45x faster than oneMKL's three passes.  H100: 3.2-4.9x
  slower than cuFFT / cuFFTDx (memory-bound at ~2.7 TB/s, which `fft!` does not reach yet), and the fused
  FNO layer is 5.5x slower than cuFFTDx's.  The likely causes (not yet measured) are one transform per workgroup (small N
  leaves most threads idle) and shared-memory bank conflicts in the first stages.

---

## 19. Scans and segmented reductions

Endeavour 228.  The scans are value-shaped, like the reduce family: each thread brings a value, and after
the scan its variable holds its prefix.  Design doc: the *Filtering / Prefix-Sum Scan* and *Segmented
Reduction* chapters.

**The binop rule.**
- A scan's binop must be **associative**.  It need not commute: every scan, at every level, combines the
  earlier values on the LEFT, so `(fn earlier later)` keeps its order.
- A reduction's binop (`reduce-warp`, `reduce-workgroup`, `reduce-vec`, `grid-reduce!`) must be associative
  **and commutative**: `reduce-warp`'s butterfly puts a later lane on the left in half the lanes.
- `reduce-segments` and the flags forms are built on the scans, so they accept an order-dependent binop:
  a "last nonzero wins", for example, gives the in-order answer.

### In a warp or a workgroup

```lisp
(scan-warp      fn v identity [:inclusive | :exclusive] &key total)
(scan-workgroup fn v identity [:inclusive | :exclusive] &key total local-scratch-vec)
```

- Inclusive is the default.  `:total x` sets `x` to the whole warp's / workgroup's total in every thread.
  That total is warp-uniform / workgroup-uniform, so it may gate a collective.
- Both are collectives.  Every thread of the warp / workgroup must reach them, and the local size must be
  a multiple of the warp width.
- `scan-workgroup`'s shared scratch is added for you; `:local-scratch-vec` supplies your own.

Stream compaction, one element per thread:

```lisp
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

### A whole vector: `scan-vec`

```lisp
(scan-vec fn vec identity out [:inclusive | :exclusive] &key reverse)
```

```lisp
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

- It takes one launch, with any global size and local size; every element is covered.  The workgroups
  chain their totals through a single-pass look-back.
- `out` may be `vec` itself (in place).
- `:reverse t` scans from the end, as JAX's `reverse=True` does: out[i] combines x[N-1] .. x[i], with
  later elements on the left.
- Elements are 32-bit: `uint`, `int` or `float`.  64-bit is refused for now.
- **At most one call per launch for each `scan-vec` in the source.**  Two calls one after the other are
  fine.  Do not put one inside a loop: the second trip can race the look-back.  Nothing refuses that
  yet.

### Segmented reductions over CSR offsets: `reduce-segments`

```lisp
(reduce-segments fn vals offsets identity out &key strategy segments)
;; out[s] = the fold of vals[offsets[s]] .. vals[offsets[s+1] - 1], left to right; an empty segment
;; gives identity.  There are S = (length~ offsets) - 1 segments, or :segments n of them.
```

```lisp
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

- **The offsets** are an integer vector (`uint`, `int`, `ulong` or `long`), non-decreasing, ending at or
  before `(length~ vals)`.  This is not checked at run time.
- **Types:** any scalar element type, 64-bit included, except under `:flat`, which takes 32-bit `uint`,
  `int` or `float`.  `out` must not be `vals`.
- **Launch and placement:** any launch size.  Like the other collectives, it must be in non-divergent
  code.
- **The strategy.**  `:thread`, `:warp` and `:workgroup` give one segment to each worker, and the workers
  stride over the segments.  `:flat` splits the work evenly instead:

  | `:strategy` | one segment per | best for |
  |---|---|---|
  | `:thread` | thread (a serial fold) | short segments: an average length up to about 64 |
  | `:warp` | warp (rounds of `scan-warp`) | segments of about 64 to a thousand |
  | `:workgroup` | workgroup (`scan-workgroup` of the warps' folds) | few, very long segments |
  | `:flat` | none: the elements and the segment ends are split evenly over every thread (a merge path) | skewed lengths: a power law, one giant segment, many empty ones |
  | `:auto` (default) | picked at run time from the average length N/S: up to 64 `:thread`, up to 1024 `:warp`, else `:workgroup`.  It never picks `:flat` | |

- **`:auto` cannot see skew.**  It knows only the average, and one giant segment among many short ones
  still has a short average.  On the H100 at 2^24 elements, such data takes 193 ms under `:auto` (one
  thread folds the giant segment) and 0.17 ms under `:flat`.  If the segment lengths may be skewed, write `:strategy :flat`.  On regular
  lengths `:flat` is 2-5x slower than what `:auto` picks, which is why it is not the default.

- **`:segments n`** sets the segment count when the offsets vector is longer than S + 1, as
  `offsets-from-flags` leaves it.  It must be an integer.  Under `:warp`, `:workgroup` and `:auto` it must
  also be uniform; a literal or a cell read such as `(~ count)` is.

### Segments marked by flags

```lisp
(reduce-segments-by-flags fn vals flags identity out :count c)   ; one pass
(offsets-from-flags flags offsets count)                         ; flags -> CSR offsets
```

```lisp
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

- **Flags:** any integer type; nonzero starts a segment.  Element 0 always starts one, so every element is
  in exactly one segment, and flags cannot express an empty segment (offsets can).
- **Values:** `reduce-segments-by-flags` takes 32-bit `uint`, `int` or `float`.  It has no `:strategy`.  It
  splits the ELEMENTS evenly over the workgroups, so its time does not depend on how long the segments are.
- **Outputs:** `offsets-from-flags` writes uint offsets: `offsets[k]` is where segment k starts, and
  `offsets[S]` is N.  `count` must be a `uint` cell, and receives S.
- **Lengths:** a write past the end of `out` or `offsets` is dropped.  `vals` and `flags` must be the same
  length; that is not checked.

**Which one to use** (H100, 2^24 float elements, the best group count; CUB and torch for scale):

| data | best Crisp form | Crisp | CUB | torch |
|---|---|---|---|---|
| CSR, regular, average 128-1000 | `reduce-segments`, `:auto` (`:warp`) | 32-35 us | 52-199 us | 51-165 us |
| CSR, regular, average 1-32 | `reduce-segments`, `:auto` (`:thread`) | 76-96 us | 772-24066 us | 609-19117 us |
| CSR, power law | `reduce-segments :strategy :flat` | 169 us | 213 us | 171 us |
| CSR, one giant segment | `reduce-segments :strategy :flat` | 170 us | 4768 us | 3505 us |
| flags, any distribution | `reduce-segments-by-flags` | 96-111 us (219 at length 1) | 79-127 us | 190-14841 us |

- **CSR offsets you already have:** `reduce-segments`, leaving `:auto` unless the lengths may be skewed,
  and then `:flat`.
- **Flags:** `reduce-segments-by-flags`, one pass whatever the distribution.  Its time does not depend
  on the segment lengths.
- The full tables, the BMG numbers included, are in `benchmarks/REPORT-scan.md`.

**Autodiff.**
- `+` only, for all of these forms; a `min` / `max` gradient is refused.
- **What each gradient is:**
  - a scan's gradient is the opposite scan of the adjoint;
  - `scan-vec`'s is a reverse `scan-vec`;
  - a segment sum hands each element its segment's adjoint.
- **What is refused under `--differentiate`:**
  - offsets or flags that are not a kernel input.  The backward kernel would not rebuild ones you filled
    into scratch (BUG 216), so they are refused rather than differentiated wrongly;
  - an in-place `scan-vec`.
- `offsets-from-flags` is integer-only and has no gradient.

---

## 20. Compile-time parameters: `def-parameter`, `-D`, `#+` / `#-`

A `def-parameter` is a named compile-time constant that the compile can override, as a C macro is
overridden with `-D`.  Use it for anything you want to tune without editing the file: sizes, loop
counts, scale factors, and which variant of a kernel to build.

```lisp
(def-parameter SCALE  3.0)    ; a float
(def-parameter OFFSET 1.0)

(def-type f-vec (vector float :address-space :global :align :compact))

(def-kernel scale_offset (x &out y)
  (declare #'(f-vec &out f-vec => nil)
           (global-size :set-to 4)
           (local-size  :set-to 4))
  (let ((i (get-global-id 0)))
    (set! (~ y i) (+ (* (~ x i) SCALE) OFFSET))))
```

`crisp-compile --ir-target=spv -DSCALE=5 -DOFFSET=0.5 kernel.crisp` builds it with 5.0 and 0.5.  From Python:
`crisp_gpu.compile(src, defines={"SCALE": 5, "OFFSET": 0.5})`, or the same strings in `flags=`.

**The rules:**
- **The default is required, and is a literal; its literal form is the type.**
  - `100ul` is a ulong, `41.1` a float, `0.25d` a double, `0.5h` a half, `7` an int, `true` a bool.
  - No expressions, in the default or in `-D`.
  - `complex` and the quantized storage types are not parameter types.
- **`-D` reads its value as the parameter's type**, so the suffix may be left off: `-DMAX_INDEX=35` for a
  `100ul` parameter is `35ul`.
  - The value must fit: `35.5` for an integer parameter, or `-1` for a ulong, is an error.
  - An integer for a float parameter is fine.
  - Booleans are `true` / `false`; names and values are case-insensitive.
- **Names follow the C identifier rules:** `MAX_INDEX`, not `max-index`.
- **A parameter is a value, not a variable.**  It works anywhere a literal does: expressions, `global-size`
  / `local-size`, `make-scratch-vector` sizes, `dotimes` counts.  Binding its name (a `let`, a function
  parameter, a loop variable) or `set!`-ing it is an error.
- **`def-parameter` is a top-level form, and comes before its first use.**
- **Each of these is a compile error that names the problem:**
  - a `-D` for a name with no `def-parameter`;
  - the same name given twice;
  - a second `def-parameter` of the same name.
- **The `.metacrisp` records** each parameter's type, value and whether `-D` set it.  The compile API's
  module carries the same list as `:parameters`.

**`#+` / `#-`** test parameters.  The next form is read only if the test holds (`#+`) or fails (`#-`):

```lisp
(def-parameter use_square true)

#+use_square
(def-function shape (v)
  (declare #'(float => float))
  (* v v))

#-use_square
(def-function shape (v)
  (declare #'(float => float))
  (+ v 100.0))
```

- **False** is `false` and numeric zero of any type (`0`, `0u`, `0.0`); everything else is true.
- **Tests combine** with `(not ..)`, `(and ..)` and `(or ..)`: `#+(and a_on (not b_on))`.
- **An unknown name is an error.**  In Common Lisp a misspelt feature is silently false.
- **They work wherever a form is read:** around a top-level form, a `let` binding, or an argument.
- **They test parameters only.**  Crisp has no `*features*`, so `#+sbcl` or `#+(target-has :fp64)` is an
  error.

**In a `defmacro`**, a parameter can be used in three places:
- **In the macro's own logic**, as in `(if (> UNROLL 2) ...)`, it needs an unsuffixed default
  (`(def-parameter UNROLL 3)`, not `3u`).
  - A macro body is Common Lisp, where `3u` is a symbol rather than a number.
  - The compiler names the parameter if you get this wrong.
- **Inside the backquoted code it produces**, any parameter works.
- **Unquoted**, `` `(* ,e ,GAIN) `` gives the expansion GAIN's literal (a `0.25d` arrives as the double
  literal).

## 21. Running kernels from Python: `crisp_gpu.cuda` and DLPack

`pip install crisp-gpu` gives the compiler and a launcher.  `crisp_gpu.cuda` runs a kernel on the
CUDA arrays you already have, from any framework that speaks DLPack (PyTorch, CuPy, JAX and others).
Nothing is copied.

```python
import cupy as cp, crisp_gpu.cuda as cc

mod = cc.compile(open("square_scale.crisp").read())     # PTX for this GPU, loaded
x = cp.linspace(-2, 2, 1000, dtype=cp.float32)
w = cp.random.rand(1000, dtype=cp.float32)
y = cp.empty_like(x)
mod.launch("square_scale", x=x, w=w, y=y)                # arguments by parameter name
```

**Arguments go by parameter name.**  Arrays go to tensor parameters and numbers to scalars.  The grid
comes from the kernel's own `global-size` / `local-size`.  The compiler's hidden scratch is allocated
for you.

**What an array must be:**
- on the GPU (a CPU array is refused);
- of the parameter's element type and rank;
- dense and row-major for a `:compact` / `:compact-offset` parameter (`.contiguous()` in PyTorch,
  `cp.ascontiguousarray` in CuPy).  Declare the type `:strided` to accept any view as it is;
- 16-byte aligned at its start.  A slice that skips elements, such as `x[1:]`, is refused: pass a copy;
- writable, if the kernel writes it.

Each refusal names the parameter and the fix.

**JAX arrays are read-only**, so a JAX array cannot be an `&out`.  Let Crisp own the output and hand
it to JAX:

```python
import jax.numpy as jnp
y = cc.empty((1000,), "float")                          # Crisp-owned; "float", "int", "half", ...
mod.launch("square_scale", x=jx, w=jw, y=y)
jy = jnp.from_dlpack(y)                                 # no copy; JAX waits for the kernel
```

This works eagerly, not inside `jax.jit`: traced arrays have no device pointer yet.

**Streams.**  `launch(..., stream=s)` takes a PyTorch or CuPy stream, or a raw `CUstream` handle.
Each array's producer makes its pending writes visible to that stream first.  The arrays must stay
alive until the kernel has finished, as with any asynchronous launch.

**PyTorch extras.**  `crisp_gpu.torch` is the same launcher, defaulting to PyTorch's current stream.
`autograd_function` turns a kernel compiled with `--differentiate` into a function whose backward pass
is the generated gradient kernel:

```python
import torch, crisp_gpu.torch as ct
mod = ct.compile(src, flags=["--differentiate"])
f = ct.autograd_function(mod, "square_scale")
y = f(x, w); y.sum().backward()                          # x.grad, w.grad from square_scale_grad
```

`ct.sort(x, out=None)` sorts a 1-D float32 / int32 / uint32 CUDA tensor ascending (keys only) with Crisp's
device-wide radix sort (`crisp_gpu/sort_radix.crisp`, compiled on first use).  On an H100 it sorts 2^24 float32
keys in about 0.88 ms (torch.sort: 1.24 ms) and 2^27 in 5.4 ms (9.2 ms).

A launch costs about 20 µs of host time on an H100 pod (endeavour 236).  The first launch of a kernel, and
the first at each new shape, asks the compile API for the grid; later ones reuse it.  A PyTorch tensor is
read directly when the launch is on PyTorch's current stream (the default), and through DLPack on any
other stream, about 20 µs more a tensor.
`:strategy :strided` grids are sized from the device's occupancy, as the hoisted launchers do.

CUDA only for now: Intel GPUs from Python are a future direction.

---

## 22. Sorting a shared vector: `sort-workgroup!`

Endeavour 234.  One form, two algorithms, chosen by the second argument.  Design doc: the *Sorting* chapter;
the code is `src/prelude/sort.crisp` (plain Crisp -- read it to write a variant).

```lisp
(sort-workgroup! keys temp)        ; RADIX: uint, int or float keys, ascending, STABLE
(sort-workgroup! keys #'before?)   ; BITONIC: any element type, (before? a b) -> bool, NOT stable
```

- Both sort a SHARED (`:local`) vector in place.  Every thread of the workgroup calls it at the same point
  (it holds barriers); afterwards every thread sees the sorted vector.
- `temp` is a second shared vector of the same type and length (the radix sort ping-pongs through it; it
  is overwritten).  Crisp adds 2 KB (NVIDIA) / 4 KB (BMG) of counters of its own.
- Any length: it need not match the workgroup size or be a power of two.  Any workgroup size up to 1024.
- Radix keys are 32-bit: `uint`, `int`, `float` (-0.0 sorts just below +0.0; NaNs past the infinities).
  Descending, or any other order: a comparison function.  Keys with values: a struct, sorted by a member
  (bitonic) -- the whole element moves.
- `--differentiate`: sorting INTEGER keys in a differentiated kernel is fine.  Sorting floats there is
  refused ("sort-workgroup! has no gradient yet") -- declare the kernel `forward-only`, or keep the sort
  out of the differentiated kernel.
- A whole vector (one sort across workgroups) is a host loop of kernels, not one form: the design doc's
  *Sorting a whole vector* section has the radix sort that does it.

```lisp
(def-type u-vec (vector uint  :address-space :global :align :compact))
(def-type su    (vector uint  :address-space :local  :align :compact))
(def-struct item (key float) (id uint))

(def-function key-before? (a b)
  (declare #'(item item => bool))
  (< (key~ a) (key~ b)))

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
    (sort-workgroup! keys temp)                  ; radix: uint keys, stable
    (dotimes (j 4ul)
      (set! (~ dst (+ base (* j 256ul) tid)) (~ keys (+ (* j 256ul) tid))))))

;; Any element type, by a comparison function: here items by their key (the ids come along).
(def-kernel sort_items (&out dst)
  (declare #'(u-vec &out u-vec => nil)
           (global-size :set-to 256)
           (local-size  :set-to 256))
  (let ((i  (get-local-linear-id))
        (it (make-scratch-vector item 256)))
    (set! (key~ it i) (to-float (rem (* i 37ul) 256ul)))
    (set! (id~ it i) (to-uint i))
    (sync-workgroup)
    (sort-workgroup! it #'key-before?)           ; bitonic: not stable
    (set! (~ dst i) (id~ it i))))
```

## 23. Compile-time checks: `c-t-assert` and `c-t-output`

`(c-t-assert test message...)` stops the compile when `test` is false; `(c-t-output expr...)` prints while
compiling.  Both work at top level and in any body (endeavour 238), and both speak Crisp, not Lisp.

```lisp
(def-parameter BLOCK 256)
(c-t-assert (<= BLOCK 1024) "BLOCK must be at most 1024; it is" BLOCK)   ; checks a -D value

(with-template-type (T)
  (def-function twice (x)
    (declare #'(T => T))
    (c-t-assert (is-floating-point? T) "twice needs a floating-point T")   ; per instantiation
    (c-t-output "twice of" T "is" (sizeof T) "bytes")                     ; twice of float is 4 bytes
    (+ x x)))
```

- **What is known at compile time**: literals, `true` / `false`, keywords, def-parameters, types, and a
  variable's TYPE -- never its value.  `(c-t-assert (< x 3) ..)` is refused: *"x is a runtime value; did you
  mean (type-of x)?"*.
- **Reading the program**: `(type-of x)`; a handle's `(element-type~ v)`, `(address-space~ v)`, `(align~ v)`,
  `(num-dims~ v)`; a struct's own `:c-t` members.
- **`(sizeof T)`** is what the generated code uses, padding included: `(sizeof float3)` is 16, a struct of
  an `int` and a `long` is 16.  A storage handle has no compile-time size (ask `(sizeof (element-type~ v))`).
- **The forms**: `+ - * /` (integer `/` truncates), `min max`, `< <= > >=`, `=` and `!=` (numbers, keywords
  AND types), `and or not`, `if`, `cond` with `else`, `let`.  `eq` / `equal` are refused, as at run time.
- **Type predicates**: `is-scalar?`, `is-integer?` (a qint is one; `bool` is not), `is-floating-point?`,
  `is-signed?`, `is-hardware-vector?`, `is-orderable?`, `is-complex?`, `is-struct?`, `is-record?`,
  `is-enumeration?`, `is-storage-handle?`, `type-equal`; and the generated ones (`(is-color? :red)`,
  `(is-pt2? T)`).
- **A `c-t-assert` test must be `true` or `false`**: at compile time an integer is not a truth value.
- **`c-t-output` prints once per instantiation**: not again from the second pass or the gradient kernel.

## 24. Your own compile-time functions: `def-type-function`, `def-constraint`

A type function is run by the same compile-time evaluator as `c-t-assert` (endeavour 240): it takes types
or compile-time values and returns a TYPE.  A constraint is the same, but returns `true` or `false`.  Neither
emits any code.

```lisp
(def-type-function unsigned-of (T)
  (cond ((<= (sizeof T) (sizeof uint)) 'uint)
        (else 'ulong)))

(def-constraint fits-in-32? (T)
  (<= (sizeof T) 4))

(def-type counts-t (vector (unsigned-of int) :address-space :global :align :compact))

(def-kernel count_positive (A &out B)
  (declare #'((in-vec int :compact) &out counts-t => nil)
           (global-size :derive-from A :strategy :strided))
  (c-t-assert (fits-in-32? (element-type~ B)) "the counts are 32-bit")
  (loop-vector-stride A (i)
    (set! (~ B i) (if (> (~ A i) 0) (to-uint 1) (to-uint 0)))))
```

- **A call stands wherever a type does**: a `def-type`, a handle's element (`(out-vec (unsigned-of long)
  :compact)`), a struct member, a `#'(...)` signature, a scratch element, `sizeof`, `type-max`.  In a
  template, `(unsigned-of T)` is resolved per instantiation.  The kernel compiles exactly as if you had written
  `uint`: same IR, same metadata, same hoist.
- **The body** is the evaluator's language (section 23) plus your other type functions and constraints.  A list
  type in the body is built from the parameters: `(complex T)`, `(vector T :address-space :global ...)`.
- **Several parameters** are fine; an argument is a type or a compile-time value (`(int-of-size 4)`), never a
  runtime variable -- pass `(type-of x)`.
- **A `let` local must not share a parameter's name**: Crisp symbols are case-insensitive, `a` IS `A`.
- **For constraints**: `(type-has-prop? T 'x)` (a member read as `(x~ v)`) and `(is-substitutable-for? S B)`
  (the same type, or a derived type by its `:subst`).
- **Refused**: recursion, a type function that returns a non-type (or a constraint a non-boolean), a wrong
  argument count, and a name already taken -- a built-in, a type, a function, a generated `is-XXXX?`.

In this endeavor I want to realize Fast Fourier Transform. 

Presently, in the docs (ideal_001.md:9170 - 9477)  FFT is just an example implementation (for both vector and soa-vector, if memory serves).  There is no API or anything.

If there is an API opportunity, let's discuss that.    The code in the docs presently is outdated and was never truly completed. It will definitely need updating of some sort. 

I'm realizing, belatedly, that we never did complex<half> or bfloat16.  Would that be a good match for FFT?

---

## 2026-12-17 -- the direction (agreed)

### Where we start from
The FFT chapter (ideal_001.md "Fast Fourier Transform (FFT)", 📝) is a sketch, not a spec:
- Host orchestration: `def-orchestration` is exported from src/package.lisp but has no
  implementation; `launch-sequential`, `loop-host`, `make-temp-vector` and `copy-final` exist
  nowhere in src.
- The tiled soa version calls `load-tile-soa` and `store-complex-soa-tile` (nonexistent), and its
  index lines are literally `...`.
- `reverse-bits` is a loop because there is no bit-reverse builtin (`op-bit-reverse` is listed as
  "not yet" in writing-crisp.md §7).
- The algorithm is a separate bit-reverse kernel plus one global-memory launch per stage.

It gets rewritten, not finished.

### Decisions
- **D1. An in-kernel FFT.**  An FFT you call from inside your own kernel, sized to fit a
  workgroup (roughly 2..4096 points), batched over the grid.  This is the cuFFTDx model.  The
  point is fusion: load -> FFT -> pointwise work -> inverse FFT -> store, with no trip through
  global memory in between.
- **D2. Host-level large N is out of scope.**  Multi-pass / four-step FFTs over global memory
  are "an exercise left to the reader".  Not planned, not deferred.
- **D3. A built-in `fft!` / `ifft!` with a semantic VJP.**  A library FFT is threads exchanging
  values through shared memory or shuffles, which is cross-thread dataflow that A|D cannot see.
  As a user library it would be refused or silently wrong under `--differentiate`.  A built-in
  carries its own VJP.  The FFT is linear, so the backward pass is another FFT.  For the
  unnormalized forward DFT `y = F x` (F_jk = e^(-2*pi*i*jk/N)), with the gradient taken as a
  struct of two reals (224 D5: g = dL/dRe y + i dL/dIm y), the input gradient is
  `F^H g = conj(F) g`, the unnormalized inverse DFT of g.  The inverse's VJP is likewise the
  forward DFT, scaled to match the inverse's normalization.  In general, a transform scaled by
  s has as its VJP the conjugate transform scaled by the same s.  So under `:ortho` (unitary)
  the VJP of `fft!` is exactly `ifft!`.  To be pinned by hand-computed VERIFY-AUTODIFF checks.
- **D4. Two layers.**  Prelude pieces (`fft-butterfly`, twiddle helpers, like
  src/prelude/complex.crisp) for people writing their own variants.  The built-in for everyone
  else.
- **D5. N is a compile-time value** (a template value or constant).  log2 N is known, so the
  stage loop unrolls.  Power of two first.  *Revised:* most twiddles are NOT compile-time
  constants, even with N fixed, because they depend on the thread index.  Only those inside a
  radix-R butterfly are (+-i for radix 4, the 8th roots for radix 8), and those become
  immediates.  The rest come from a table of N/2 entries emitted as constant data at compile
  time (16 KB for N=4096 float), computed on the host in double.  That keeps runtime sin/cos (and
  libdevice on PTX) out of the kernel.
  *Checked 2026-12-17:* nothing in src emits an initialized constant table today.  Every
  module-level global gets a zero or undef initializer.  The bindings have `LLVMConstReal` but
  no `LLVMConstArray2` and no `LLVMSetGlobalConstant`.  The only constant memory is host-filled
  (a `:constant` kernel parameter).  The user-facing `def-const-vec` / `(declare (use +x+))` is
  post-1.0 (docs/future-directions.md) and is NOT built here.  Instead we build the internal piece
  it would later sit on: a compiler-owned emitter that takes a name, an element type and a list
  of values, and emits an initialized global constant in the target's constant address space.
  - PTX: `.const` with an initializer (NVPTX addrspace 4; 64 KB cap).  The largest table,
    N=4096 double, is 32 KB.
  - SPIR-V: `UniformConstant` with an initializer (addrspace 2), loaded with the program by
    Level Zero.
  To check: Crisp maps `:constant` -> 2, the SPIR-V number.  The PTX side may never have needed
  4 before now.
- **D6. Algorithm: data in registers, shared memory only for exchange.**  *Revised.*  As
  cuFFTDx and VkFFT do: each thread holds its radix-R values in registers.  A stage computes, then
  every thread reads its values, barriers, writes them to their new positions, and barriers.
  That needs ONE buffer, and since `fft!` is in place it is the user's own tile, so no extra
  shared memory.  A Stockham ping-pong would need two buffers, which does not fit at large N.
  The cost is two barriers per exchange instead of one.  This makes Stockham vs Cooley-Tukey
  mostly moot.  Radix 2 first, then radix 4/8.
  *The size limit needs no new machinery.*  `fft!` adds no shared memory of its own, so the
  budget is just the user's tile, and scratch tiles are already counted.
  `%hp-check-shared-memory` (src/hardware-profile.lisp) refuses a kernel over the profile's
  `:max-shared-memory-per-block`: bmg is 128 KB, h100 227 KB (the opt-in cap, not the 48 KB
  default).  4096 `(complex double)` (64 KB) passes on both.  With no `--hardware-profile` the
  check is skipped, as for every other kernel.  So a profile is NOT made required.  Where the
  question could come back:
  - registers: N/threads values per thread (4096 points over 256 threads is 16 complex values,
    32 registers).  A small workgroup with a big N could spill, which would be a performance
    warning, not a refusal;
  - bank-conflict padding, if a benchmark demands it (the tile would need over-allocating);
  - `:batch` > 1, if it ever needs extra scratch.
- **D7. `(complex half)`: storage in 16 bits, compute in fp32** (224 D3 widening).  FFT is
  memory-bound, so half storage roughly halves the traffic.  Computing in fp16 is ruled out: the
  error grows with N, and outputs grow up to N times the input against fp16's 65504 maximum.
  Twiddles stay fp32, and normalization is an explicit option.  `bfloat16` is low priority: its
  8-bit mantissa is poor for FFT.  It gets no specs of its own unless it comes free from the
  template.
- **D8. The operand is a workgroup-local tile, AoS or SoA.**  `(fft! tile)` where the tile is
  `(make-scratch-vector (complex T) N)` (interleaved: numpy, torch complex64, cuFFT) or
  `(make-scratch-soa-vector (complex T) N)` (split / planar).  Both already exist in local memory
  (222 step 7, metal spec 222/13), so users copy global data into a tile of their own shape with
  no transpose.  One lowering serves both: it goes through the member views (`real~` / `imag~`),
  which work on both shapes, and 224 made the AoS view cost the same as raw loads.  Tests: AoS is
  the default for float, plus a few SoA specs.  The lowering's internals (registers, padding) are
  the compiler's choice.  Power-of-two strides cause bank conflicts in both layouts, and padding
  is the fix in both.
- **D9. Workgroup-collective.**  Every thread of the workgroup calls `fft!`, with barriers inside.
  The workgroup size must be known at compile time.  The lowering maps the N/R butterflies onto
  it: threads beyond N/R sit idle, and fewer threads than that loop.  `fft!` under a branch that
  not every thread takes would deadlock at a barrier, so it is refused, as for `sync-workgroup`.
  The lowering may specialize small N (subgroup shuffles) without changing the surface form.  A
  warp-scoped or per-thread form (`:scope`) is deferred.
- **D10. Normalization and sign follow numpy / PyTorch / cuFFT.**  The forward transform uses
  e^(-2*pi*i*jk/N); the inverse uses e^(+2*pi*i*jk/N).  `:norm` takes four values:
  - `:backward` (the default): forward unnormalized, inverse scaled by 1/N;
  - `:ortho`: 1/sqrt(N) on both;
  - `:forward`: 1/N on the forward transform, the inverse unnormalized;
  - `:none`: unnormalized on both.  This suits FNO, where the 1/N folds into the learned weights.
- **D11. `:batch` is named in the spec now, default 1.**  `:batch B` partitions the workgroup
  across B FFTs in a B*N tile.  Only `:batch 1` is implemented until step 5's benchmark shows
  small-N occupancy starvation.  Naming it now avoids an API break later.
- **D12. Twiddle helpers are exposed** in the prelude (D4): `twiddle`, `fft-butterfly`, and so on.
  If we find them useful, someone writing a radix-3 or real-input variant will too.  How `fft!`
  itself gets its twiddles (immediates or a table, D5) is a lowering detail, not a user option.

### Steps
0. **BUG 192 first, on its own.**  It has nothing to do with FFT lowering.  The host struct must map
   a 16-bit member to `uint16_t`, encode fp16 on fill, and decode it on print (L0 and CUDA
   hoists).  That also unblocks the L0 host runs of 223/14 and 223/15.  Fixing it first means
   `(complex half)` is ready when step 4 arrives.
   *Done when:* 223/14 and 223/15 run on the L0 host.
1. **Rewrite the doc chapter as the target.**  Replace ideal_001.md's FFT chapter with the in-kernel
   design: the `fft!` / `ifft!` forms, their options, the semantic VJP, an example kernel, and the
   prelude pieces.  Then write the TDD specs in tests/spec/225-fft/ from it, past the ci-stop
   line until implemented.
   *Done when:* the chapter reads as a spec (no `...`, no nonexistent forms) and the specs exist.
2. **`bit-reverse` builtin, and a hand-written FFT with today's Crisp.**  `bit-reverse` is one LLVM
   intrinsic (llvm.bitreverse: PTX `brev`, SPIR-V `OpBitReverse`).  Then a radix-2 FFT in one
   workgroup using only existing features (local memory, `sync-workgroup`, unrolled loops,
   `(complex float)` operators), run on metal against a numpy reference.  This step is a probe:
   it shows what is missing or awkward before we design the built-in, and gives the built-in a
   reference to match.  Findings go here.  Also a constant-table probe, to de-risk D5 early: emit
   a 4-entry table, read it back on L0, and check that the PTX passes ptxas.
   *Done when:* `bit-reverse` has specs on both backends, the hand-written FFT matches numpy on
   L0 (HOIST-EXPECT), the probe reads its table back, and the gaps it all hit are listed.
3. **Built-in `fft!` / `ifft!`, forward and backward.**  First the constant-table emitter (D5:
   bindings plus a per-target address space), then the form, its analysis and lowering (D6,
   radix-2 then higher radix), then the semantic VJP.
   *Done when:* forward matches numpy on metal for each supported N (`(complex float)` and
   `(complex double)`), and VERIFY-AUTODIFF passes against the hand-computed gradient for both
   forms on L0 (CUDA on a pod at the end).
4. **`(complex half)`** (BUG 192 was fixed in step 0).  This is 224's deferred step 5: storage
   in 16 bits with fp32 compute (224 D3), through `fft!`.
   *Done when:* a half `fft!` matches numpy within a stated fp16 tolerance.
5. **Showcase and benchmark.**  A Fourier Neural Operator spectral layer: FFT -> multiply by learned
   complex weights -> inverse FFT, fused in one kernel, with gradients checked by
   VERIFY-AUTODIFF.  Benchmark against cuFFTDx and batched cuFFT on NVIDIA, and against oneMKL in
   Docker on Intel.
   *Done when:* the FNO layer passes forward and VERIFY-AUTODIFF on metal, and the numbers are
   written here.

Later (not this endeavour): real-to-complex input (`rfft`, what ML mostly uses), 2D,
non-power-of-two sizes.

### Settled 2026-12-17, after review
Gemini's comments plus our discussion settled these:
- who participates -> D9;
- normalization and sign -> D10;
- batching -> D11;
- layout -> D8;
- twiddles -> D5 and D12;
- step 4's placement -> step 0.

Gemini's 2x-shared-memory concern about Stockham was right as written.  D6 now avoids it.

### Still open
- Constant data -> answered in D5: not built yet; an internal emitter is a sub-step of step 3,
  probed in step 2.
- Maximum N -> answered in D6: the existing profile check covers it, and no profile is required.
- Step 0's branch -> one branch per endeavour: step 0 (BUG 192) is done on `fft`.

Nothing open right now; the remaining design calls happen in step 1.

## 2026-12-17 -- step 0: BUG 192 (16-bit float struct members on the host)

### Gaps (verified before the patch, on generated code)
L0 and CUDA, both:
1. The struct body spelled the member with its Crisp type name (`half h;`).  That is BUG 192's
   compile error, and `(complex half)` had it too (`half real; half imag;`).
2. 224's `T(size_t)` fill constructor was deliberately NOT emitted for 16-bit members
   (`%hoist-struct-fillable-p`), so a vector of such a struct could not be filled.
3. `operator<<` printed the raw member, i.e. bit patterns.
4. A struct passed by value got `h = 1`: the bit pattern 1, about 6e-8, not 1.0.
5. The f16 helpers were emitted AFTER the structs (L0), and never at all on CUDA.

CUDA only:
6. The soa-vector fill wrote `(uint16_t)_i`.  Its encoder matched `__half`, but the member type
   arrives as `uint16_t`.

Both:
7. A soa-vector's 16-bit member printed its bits.  Its print hook pasted a prefix before
   `((T*)p)[i]`, so a decoder name would have indexed the call's result.

### Fix (src/hoist*, directly -- the hoist overlay hook is broken)
- **One representation on both hosts:** `uint16_t` storage plus the portable endeavour-155
  helpers (`crisp_f32_to_f16` / `crisp_f16_to_f32` and the bf16 pair).  No CUDA headers are
  needed, and the layout is identical on both targets.
- **New shared functions** in src/hoist/codegen-base.lisp:
  - `%hoist-16bit-float-codec` (the helper names for a type);
  - `%hoist-emit-16bit-helpers` (moved out of L0's `generate-cpp-helpers`, and now emitted
    BEFORE the structs by both hoists);
  - `%hoist-scalar-member-cpp-type`;
  - `%hoist-member-print-expr`;
  - `%hoist-fill-value-expr`.
- **The fill constructor, the by-value field setter and arrays of 16-bit members** now encode.
  16-bit members are fillable.
- **Printing:** `operator<<` and the soa-vector printer now decode.  `%soa-emit-print`
  parenthesises the element.
- **DECISION:** a plain 16-bit buffer (`(vector half)`) still prints its BITS.  186/01-02 check
  round-to-nearest-even bit-exactly (`15360 15361`).  Struct members and soa-vector members
  print decoded: their HOIST-EXPECTs should be readable values.

### Specs (225-fft/01..06; ci-stop moved to 225-fft)
- 01: a half member in an AoS input.
- 02: AoS output.
- 03: by value.
- 04: a bfloat16 member.
- 05: a `(complex half)` vector in and out.
- 06: a soa-vector output.

All 6/6 pass on the L0 host.  05 expects `-0`: -0.5 * 0 is IEEE -0, and the sign survives the
binary16 round trip.  223/14 and 223/15 gained `TEST-HOIST[L0]` and print `out: 0 1 4 9`.

### Results
- **E2E, filtered** to the hoisted dirs with structs / soa-vectors, plus 029 and 186: all pass.
  - 029 14/14, 035 27/27, 048 9/9, 056 12/12, 060 22/22, 061 1/1, 186 7/7;
  - 206 24/24, 219 17/17, 222 23/23, 223 16/16, 224 24/24, 225 6/6;
  - 223/1x under `--differentiate` 6/6.
- **Unit** 392/392.  **Negative** 528/528.
- **CUDA:** the host code of 225/01-06, 223/14 and 223/15 compiles with nvcc 12.8.1 (Docker).
  Before the fix none did.  Not yet RUN on NVIDIA; that waits for the next pod (step 3).

### Under --differentiate (VERIFY-AUTODIFF on L0)
- **01 and 04 pass.**  They needed `h=0.25`: the default FD step is below binary16's spacing
  near 2.5, which is why 223/14 sets it.
- **02, 03 and 06 failed in the VERIFY-AUTODIFF runner, not the compiler (BUG 202, fixed below).**
  - 02 and 06: the runner refuses a 16-bit member in an output-aos / output-soa.
  - 03: the runner's struct-by-value binder writes the half member as a 4-byte float.  The
    kernel saw h = 0, but the gradient bytes it wrote are right (h_ADJ = 3.0).

### BUG 202 fixed (the VERIFY-AUTODIFF runner), same day
Test harness only: tests/verify-autodiff-runner.lisp and tests/run-specs.lisp.
- **By-value structs** are packed at their REAL layout.  The spec runner reads the members from the
  backward metacrisp (`%vad-read-struct-members`); `%vad-finalize-struct-desc` gives each field its
  type, offset and shadow-gradient index.  Before, the runner assumed 4 bytes per field and guessed
  the type from the directive value.  The binders (OpenCL, L0, CUDA) write 16-bit fields encoded.
  Finite differences now cover 16-bit fields too.
- **AoS and soa-vector outputs** sum their 16-bit members decoded.  Each member array is walked at
  its own step: a soa-vector half array's elements are 2 bytes apart, which was 06's last failure.
- **02, 03 and 06** needed `h=0.25`, as 01 and 04 did.
- **DECISION: spec 05 lost its `SKIP-WITH[--differentiate]`.**  The skip claimed A|D of a
  `(complex half)` vector was a gap; it is not.  The gradient check passes on L0 (real 2.0,
  imag -0.5, equal to finite differences).
- **docs/tests.md:** the `output-soa` row now allows 16-bit members, and there is a new
  `struct=` row.

### Results
- **225 under `--differentiate`:** 6/6 on L0.
- **The runner change's regression**, every dir whose VERIFY-AUTODIFF uses struct= / output-soa /
  output-aos, under `--differentiate`: 056 12/12, 103 2/2, 223 16/16, 224 24/24, 225 6/6.
  Also 225 forward 6/6.

**Step 0 is done.**  BUG 192 and BUG 202 are fixed; nothing is committed.

## 2026-12-17 -- step 1: the chapter and the specs

### The chapter
`docs/ideal_001.md`, "Fast Fourier Transform (FFT)" (📝), rewritten from scratch: 308 lines of the
old sketch became 211 lines of design.  Sections:
- the opening (in-kernel and fused; large N left to the reader) and a low-pass example;
- `fft!` / `ifft!` (signature, the tile, N, T, `:norm`, `:batch`, workgroup rules);
- Conventions (the numpy sign and the four `:norm`s);
- Precision and element types;
- The tile: AoS or SoA;
- Automatic differentiation (the VJP table, and the Parseval and sign checks);
- Building blocks (the prelude);
- How it is lowered;
- Limits and refusals;
- Not here (yet).

### Calls I made writing it -- for Chris to review
- **C1. `fft!` synchronizes on entry AND on exit**, so a user writes no `sync-workgroup` around it.
  It costs one extra barrier per call, and removes the commonest mistake.
- **C2. The result is in natural order** (element k is frequency k), never bit-reversed.
- **C3. N is the tile's own compile-time length**, 2..4096, a power of two.  There is no N
  argument.
- **C4. W (`local-size`) must be a literal power of two**; threads beyond N/2 sit idle.
- **C5. Twiddles are exact at quarter turns** (1, -i, -1, i), so N = 4 integer FFTs are exact.
  This is a promise of the table generator and of the prelude's `twiddle`.  It made exact specs
  possible.
- **C6. The prelude.**
  - `(cis theta)` (Common Lisp's name) and `(twiddle fraction)` (e^(-2 pi i fraction)), both
    templated on the float type of their argument.  A `(twiddle k n)` could not infer T from two
    integers.
  - `(fft-butterfly a b w)` returns two values.
  - `(reverse-index i bits)` is built on `op-bit-reverse`, the design doc's existing name (chapter
    "Bit twiddling", 📝).
- **C7. The backward passes are written as `fft!` / `ifft!` with a `:norm`**, e.g. the backward of
  `(fft! :backward)` is `(ifft! tile_ADJ :norm :forward)`.  That is exact, and it reuses the
  lowering (memory: reuse a lowering, never a second copy).
- **C8. The refusal messages** are in the chapter's limits table.  The error specs check them.

### Specs written (TDD; ci-stop already includes 225-fft)
- **Step 2:**
  - 07 / 08: `op-bit-reverse` on uint / ulong.
  - 09: the prelude pieces, exact values.
  - (10 is kept for step 2's hand-written FFT.)
- **Step 3:**
  - 11: N = 4, exact.
  - 12: N = 256 against a naive in-kernel DFT.
  - 13: N = 1024 round trip.
  - 14: the four `:norm`s.
  - 15: a planar (soa) tile.
  - 16: double, at 1e-8.
  - 17: 4 workgroups batched over the grid.
  - 18-21: VERIFY-AUTODIFF.  18-20 are Parseval for `fft!`, `ifft!` and `:ortho`, with
    hand-computed values; 21 is the sign check, (0, 1) and not (0, -1).
  - 23: the chapter's example, compile only.
  - errors/01-08: one per row of the limits table.  Each names its positive control.
- **Step 4:** 22: the N = 4 exact transform on a `(complex half)` tile.
- **Found in step 1:** 24 (BUG 203) and 25 (BUG 204), below.

**Positive control on the spec code itself:** each `fft!` spec with its `fft!`/`ifft!` lines
replaced by `(sync-workgroup)` compiles.  That shows the surrounding Crisp is right, and the only
missing piece is `fft!`.  It turned up one mistake of mine: the gradient specs copied whole
complex elements, which A|D refuses (224), so 18-21 now copy member by member.  The chapter now
says so in its A|D section.

### Gaps found (not FFT-specific; fft!'s gradients need both)
- **BUG 203:** A|D of a member access on an AoS scratch tile (`make-scratch-vector` of any struct)
  is refused ("Function W~ is not differentiable").  A soa tile of the same struct differentiates.
- **BUG 204:** a scratch soa-vector of a TEMPLATE struct, `(complex float)`, fails twice:
  - forward on the host: "soa-vector layout: no struct named (complex float)";
  - under A|D: "Function IMAG~ is not differentiable".
  A hand-written two-float struct in the same tile works.

**Proposal: fix both in step 2**, beside `op-bit-reverse` and the prelude.  They do not depend on
`fft!`, and step 3's semantic VJP cannot be checked without them.

### Baseline (L0, forward)
15/32 pass: 01-06, 24 (whose A|D is BUG 203), and the 8 refusal specs.  The refusal specs pass
for now only because `fft!` does not exist; their messages are checked once it does.  Failing:
07, 08, 09, 11-23, 25.

### Review (Chris, 2026-12-17)
- C1-C8 accepted.
- **Fixed:** the Conventions table said "Round trip `(ifft! (fft! x))`", but `fft!` / `ifft!`
  return nothing.  It now says "`(fft! t)` then `(ifft! t)` leaves t holding".
- **C9 (from Chris's question: is half rounded only at the end?).**  As D6 was written, no.  The
  tile doubles as the exchange buffer, so a `(complex half)` tile would have rounded to 16 bits at
  every exchange between stages.
  - **DECISION:** a 16-bit tile gets a compiler-owned fp32 exchange buffer (N x 8 bytes, implicit
    scratch).  The only rounding to 16 bits is the final store into the tile.  This costs shared
    memory, not global traffic, which is half's real saving.
  - **Verify in step 4 with a unit test on the IR:** the exchange stores are f32, and there is one
    fptrunc-to-half per element, at the end.  No exact-value spec can tell the two apart: at N = 4
    with radix 4 there is no intermediate exchange at all.

## 2026-12-17 -- step 2: op-bit-reverse, the prelude, the constant table, a hand-written FFT

### Built (overlays/crisp-compiler-overlay.lisp; src/prelude/fft.crisp is new)
- **`op-bit-reverse`.**
  - Analyzer `analyze-225-bit-reverse`; `%hw-lower` emits `llvm.bitreverse` behind popcount's
    helper, which is noinline on SPIR-V.
  - It joins the integer ops that carry no gradient (`%185-math-backward`).
  - PTX: one `brev.b32` / `brev.b64`.
  - **SPIR-V: one `OpBitReverse`, but only with `+SPV_KHR_bit_instructions`.** Without that
    extension, llvm-spirv emulates it with 23 instructions.  `compile-to-spirv` now adds the
    extension when the module uses `llvm.bitreverse` (`%225-module-uses-bitreverse-p`), and the BMG
    driver accepts it.  Specs 07 and 08.
- **The prelude** (`src/prelude/fft.crisp`, registered after `complex.crisp`).
  - `cis` and `twiddle`: templates on the float type of their argument.
    - `twiddle` splits f into the nearest quarter q/4 plus a remainder r.  cos / sin of the small
      angle, then (-i)^q by swaps, makes it exact at quarter turns.
    - 2 pi is `8 atan(1)` in T, because a double literal cannot narrow.
  - `fft-butterfly` returns two values.
  - `reverse-index` is a MACRO built on op-bit-reverse: it expands before the backward walk.
    Its width is `(popcount (lognot 0))` of i's own type.
  - Spec 09.
- **The constant table (D5 de-risked).**
  - The internal form `(%225-const-table-ref i v0 v1 ...)` makes an internal constant global,
    initialized with `LLVMConstArray2`, in address space 4 (PTX `.const`) or 2 (SPIR-V
    UniformConstant), then a GEP and a load.
  - New bindings: `LLVMConstArray2`, `LLVMSetGlobalConstant`.
  - Spec 26: right on L0, and its `.const` PTX passes ptxas sm_90a.
- **A hand-written 64-point FFT** (spec 10): radix-2 DIT, a bit-reversed load, six stages, each
  thread with one butterfly per stage and a barrier between stages.  It matches a naive DFT on L0
  (bad = 0).  Negative control: with the twiddle sign flipped, 62 of 64 bins miss.

### Gaps it hit, and what happened to each
- **BUG 203 (fixed):** A|D on an AoS scratch tile.  223's per-member split now accepts
  `(make-scratch-vector S n)`.
  - The metacrisp lists a struct used only as a tile's element.
  - The VERIFY-AUTODIFF runner sizes such a tile.
  - 24 passes on L0.
- **BUG 204 (fixed):** a scratch soa-vector of `(complex float)`, on the host and under A|D.
  - The template is instantiated at the tile (BUG 206).
  - The split resolves the instance struct.
  - 25 passes on L0.
- **BUG 205 (fixed): every double literal had float precision.**  `0.1d` compiled to float 0.1
  widened.  The `d` digits are now read as a double.  The corpus changed nowhere, so no existing
  spec had depended on it.
- **BUG 206 (fixed), found writing 09 and the big-N specs:** a template struct's first use other
  than as a parameter failed.  Both `make-complex` and a `(complex float)` scratch tile were
  affected, in any kernel with no complex parameter, which every `fft!` kernel can be.
  - The first fix also captured an INCOMPLETE template's dispatch macro.  The corpus caught it
    (037/07 stopped compiling).
  - The live predicate leaves macros alone, and 037/07 is byte-identical to the fold again.
- **BUG 207 (open, worked around):** on the BMG, a function returning a `make-complex` chosen by
  a nested `if` gave wrong values with a runtime argument.  The IR is correct; the suspect is
  llvm-spirv or IGC.  `twiddle` chooses its members as scalars instead.
- **BUG 208 (FIXED 2026-12-18, see below):** under --differentiate, a kernel with no `(complex T)`
  parameter could not call the prelude's complex templates: the 224 scalarizer took its family from
  the parameters.
  - 09 and 10 skipped --differentiate naming the bug; both skips are gone (10's was stale).
  - It did not block `fft!`: every `fft!` gradient spec takes a complex parameter.
- **The hoist harness gives a global vector 4 elements** (memory note).  So the big-N specs
  (12-17) now MAKE their input in the kernel, `x[g] = g + (g/2)i`, which is the fused case anyway.
  Global copying stays covered at N = 4 (11, 22).

### Docs
- ideal_001.md: `op-bit-reverse` and "Building blocks" are ✅.
- writing-crisp.md §4 (the `d` literal) and §7 (`op-bit-reverse`).

### Results
- **IR corpus** (`after-fold` vs `after-225s2b`): 2581 jobs, 0 changed, 0 with different file
  sets.  The 50 new jobs are 225's.
- **Unit:** 392/392.
- **Negative:** 528/536.  The 8 are 225's own refusal specs, waiting for `fft!`.
- **E2E:**
  - 037 11/11, 087 21/21, 222 23/23, 223 16/16, 224 24/24.
  - 225 21/34, the same forward and under --differentiate.  The 13 failing all use `fft!`
    (11-23 except 09/10).

### Still for step 3
- The integer-size table in `%vad-read-implicit-params` lists `int` as 8 bytes; Crisp's `int` is
  32-bit.  Not touched; it may never have met an int scratch tile.

## 2026-12-17 -- step 3 (in progress): fft! / ifft! forward, and the semantic VJP

### Forward: done (radix-2 first)
- **`fft!` / `ifft!` are an expression analyzer, `analyze-225-fft`, not a macro**, so the backward
  walk still sees them.  The analyzer:
  - checks the tile and the workgroup (each refusal is the chapter's message);
  - generates plain Crisp, `%225-fft-expansion`, and analyzes it.
- **The expansion** is in-place radix-2 DIT on the user's tile, with natural-order output:
  - sync;
  - bit-reversal by disjoint pair swaps (`op-bit-reverse`; no extra buffer);
  - sync;
  - log2 N unrolled stages, each thread one butterfly per stage per round of W, a barrier after
    each stage;
  - the `:norm` scale folded into the last stage's writes.
- **Twiddles:**
  - Two constant tables (re, im) of N/2 entries, computed in double in Lisp and exact at the
    quarter turns.
  - Emitted through `%225-const-table-ref`, which now takes raw values plus a type and makes ONE
    global per table per module, shared by every stage.
  - A double table keeps full precision: 16 passes at 1e-8.
- **N:** a scratch tile's type does not carry its length, so the scratch analyzers record each
  tile's binding, N, layout and element in `*225-scratch-tiles*`.
- **W:** the kernel's literal `local-size`.  For a `NAME_GRAD` kernel it falls back to NAME's
  (`%225-declared-local-size`): the backward kernel's dispatch declarations are stored only after
  its body is analyzed, and it launches with the forward's geometry.
- **Results:**
  - 11-17 and 23 pass on L0: N = 4 exact; 256 against a naive DFT; a 1024 round trip; all four
    norms; a planar tile; double; 4 workgroups batched.
  - errors/01-08 pass with the chapter's messages (negative suite 536/536).
  - 22 (`(complex half)`) is refused with a step-4 message, as designed.
- 11 now copies member by member, so it also differentiates.

### A|D: the semantic VJP works; BUG 209 blocks the nonlinear cases
- **The split.**  Under `--differentiate`, 223's per-member split of a complex scratch tile now
  accepts `(fft! tile ..)` and rewrites it to `(%225-fft-planar! tile__REAL tile__IMAG :inverse ..
  :norm ..)`: the same expansion over two float vectors.
- **The VJP** (`register-vjp "%225-FFT-PLANAR!"`) is the same planar transform on the `_ADJ`
  vectors, with `:inverse` flipped and `:backward` <-> `:forward` (`:ortho` / `:none` kept).
- **21 (the sign) passes on L0:** the gradient of `real(X[1])` is (0, 1), exactly.  The backward
  pass is the conjugate transform, not its mirror.
- **18-20 (Parseval: |X|^2 after the transform) give analytical 0** against numerical 48 / 0.75 / 6.
  The finite-difference numbers confirm the hand-computed expectations exactly.  The cause is
  **BUG 209, pre-existing and not FFT-specific.**
  - The backward kernel replays the forward's BINDINGS but not its STATEMENTS, so a scratch tile
    filled by a statement is empty there.
  - A nonlinear read of it gets a silently wrong gradient.  The minimal kernel (plain float tile,
    no FFT) shows analytical 0 against numerical 6.0.
  - **Decision for Chris: how to fix 209** (see the report).

### Regression (step 3 so far)
- **IR corpus:** 2581 jobs, 0 changed.  1 file-set difference: 105/10, llvm-as "Access is denied",
  the known flake.
- **Unit** 392/392.  **Negative** 536/536.
- **E2E:** 037, 087, 222, 223 and 224 all pass.
- **225 forward:** 33/34; 22 is step 4.  **225 --differentiate:** 18-20 are BUG 209 and 22 is
  step 4.  The 8 refusal specs refuse earlier under --differentiate (whole-element copies), which
  still counts as their expected FAIL.

### Open question from Chris (step 2): the runner's `int` = 8 bytes
Chris: possibly one of the early casual ulong assignments, but "guessing is not remembering".
Left as a question.

### BUG 209 fixed (Chris: "we need to fix it properly")
- **Cause, exact.**  Endeavour 149 already re-runs the statements that fill a scratch tile when the
  backward needs its primal, but only on a REQUEST, and requests came only from
  `%ad-check-unresolved-primals` in `%gfw-process-let` (a NESTED let's reads).  Reads at the
  kernel's TOP level were never checked: no request, no replay, no refusal.
- **Where the refill has to go.**  Those reads are bindings in the primal replay LET at the
  kernel's head, ahead of the whole backward body, so a refill spliced into the body (149's
  top-level `%ad-replay-finish`) would run after them.  It goes INTO the LET, right after the binding
  that preceded it in the forward: BUG 100's `%ad-assemble-primal-replay` mechanism.
- **The fix (overlay):**
  - `%gbw-assemble-backward` plans the top-level replay: `%225-plan-top-level-replay`, with 149's
    slice and safety check over the top-level sequence.
  - `%ad-assemble-primal-replay` merges it with BUG 100's statements, by binding position.
  - Its core now emits a GROUP of statements per binding.  The original looked each later
    statement up AFTER the split, found nothing and dropped it; one statement per binding gives
    the old shape.
  - `%ad-replay-fill-targets` counts `fft!` / `%225-fft-planar!` as filling their tiles, so the
    replay includes the transform.
- **Results:**
  - Spec 27 (the minimal kernel: a plain float tile, no FFT): analytical 6.0, numerical 6.0005.
  - 18 / 19 / 20 pass with the exact hand values: 48 / 40, 0.75 / 0.625, 6 / 5.
  - 21 is still (0, 1).
  - **IR corpus: 0 of 2581 changed**: no existing kernel had a top-level nonlinear tile read, so the
    fix touches nothing that was right.
  - Unit 392/392, negative 536/536; 037, 087, 222, 223 and 224 all pass.
  - 225: 34/35 forward, 33/35 under --differentiate.  22 is step 4; 23 is the chapter example's
    whole-element copies, a 224 gap, now `SKIP-WITH[--differentiate]` naming it.

### Step 3 status
- **Done:** forward `fft!` / `ifft!` (radix-2), the refusals, and the semantic VJP for all four
  norms, on L0.
- **Left in step 3:**
  - radix-4 / radix-8 (fewer stages, so fewer barriers);
  - the CUDA run on a pod, at the end.

### Radix 4 / 8, and the CUDA run
- **Fused radix-2^r stages** (`%225-fft-expansion`, live copy): a fused stage loads 2^r elements
  per thread, runs r radix-2 stages in registers, and writes back, with one barrier where radix 2
  had r.  The arithmetic is exactly radix 2's.
  - `%225-fft-stage-plan` groups the stages (no lone radix-2 unless N = 2).
  - `*225-fft-max-radix*` selects 8 / 4 / 2.
  - The PTX confirms it: N = 64 has 8 barriers at radix 2 and 4 at radix 8.
- **Spec 28** checks every stage plan against a naive DFT: N = 2 .. 2048, eight tiles in one
  kernel, 256 threads.
- **On the BMG, wrong bins (BUG 210):**
  - radix 8 at N = 64 and radix 4 at N = 32, each at W = 128 / 256 and right at W = 64;
  - 28 at ANY radix, radix 2 included (2765 / 2810), though each tile is right alone.
- **CUDA pod run** (RTX A4000, sm_86, driver 595.91.07; about 2.5 min, about $0.01; pod confirmed
  gone): **37 / 37 PASS.**  That is every 225 GPU spec at radix 2, the step-0 half specs (their
  first CUDA run), the per-size and 4-tile probes, and the radix-4 / radix-8 variants of every BMG
  failure.  **The expansion is correct.**
- **The BMG trigger is LLVM's optimization of the SPIR-V IR:** 28 is right on the BMG with
  `+spv-opt-pipeline+` = `default<O0>`, wrong with O1, O2 and O3.  A pass already in O1 produces IR
  the BMG runs wrong; CUDA runs its optimized code right.  BUG 120 / 207 family.
- **BUG 210 root cause (2026-12-18): our barrier is not `convergent`.**  Bisected with LLVM's
  `-opt-bisect-limit`: the first bad pass is a SimplifyCFG on the kernel.  It sees
  `if (tid < k) {A}; barrier; if (tid < k) {B}` and threads A into B, duplicating the barrier onto
  the other path, so lanes reach two different barriers.  SPIR-V makes that undefined; NVIDIA's
  `bar.sync` tolerates it.  Declaring `__spirv_ControlBarrier` convergent stops it: 28 passes at O3,
  and radix 4 / 8 pass everything but 22.  Not an IGC bug.  **Fix: for Chris** (see the report).
- **Live state:** `*225-fft-max-radix*` = 2.  Spec 28 fails on L0.  **Decision for Chris**: see the
  report.
- **Not run on CUDA:** VERIFY-AUTODIFF (it needs the compiler on the pod).  The gradients are
  verified on the BMG.

## 2026-12-18 -- BUG 210 fixed; steps 3, 4 and 5 done

### BUG 210: the narrow fix (Chris: benchmark both, keep the full one unless it costs)
- Three BMG benchmark runs (Docker; every matmul chapter + the reduction suite, `--scratch`): base, narrow
  (`__spirv_ControlBarrier` declared convergent), full (Clang's model: every definition, every collective
  declaration, every inline-asm call).  Files: `put_temp_files_here/210-bench/` (`findings.md`,
  `cmp-all.txt`).
- Code identity settled most of it: narrow changes 4 of 82 Intel kernels (the SLM-tree reductions, which had
  BUG 210 too: 8 barriers duplicated to 15).  Timing: no change except `step1_slm_tree`, 7-10% faster.
- Full: bf16 / fp16 top kernels 3-15% faster, int8 top 6-49% slower (its variants up to 2.4x).  **Kept the
  narrow fix.**  On PTX the full model changed nothing (36 kernels byte-identical).
- Spec 29 (no `fft!`, two branches on one condition around a barrier) fails with the fix off (bad 159),
  passes with it.  Radix 8 is live again; all of 225 passes on the BMG at radix 8.
- Side findings: constant-table names now hash the values (they hashed addresses: different in every
  compile); BUG 211 (two compiles in one process give different code).

### Step 4: `(complex half)` -- done
- A 16-bit tile gets a compiler-owned fp32 exchange buffer, `<TILE>-FFT-EXCHANGE` (2N floats), registered
  in Pass 1 (`scan-operator :before` on `fft!` / `ifft!` / `%225-fft-planar!`) and bound around the
  expansion, so both passes build the same implicit name.  The bit reversal becomes an out-of-place permute
  into it (converting up), every stage works in it, and the last stage writes the tile through `to-half`.
- **C9 verified** by `fft-half-exchange.unit.lisp` (N = 8, pre-opt IR): no half store and no fptrunc before
  the last stage, float stores in the intermediate stages, 4 fptrunc + 4 half stores in the last.
- Specs: 22 (N = 4, exact) and 32 (N = 64, AoS through `fft!` and SoA through `ifft!`, within half's
  spacing) pass on the BMG and on CUDA; 22 passes under `--differentiate` (the planar VJP on half vectors
  gets its own buffer).

### Step 5: FNO and benchmarks -- done
- Spec 30: an FNO spectral layer fused in one kernel (N = 256, 16 + 16 modes, 4 workgroups) against a
  naive in-kernel reference -- BMG and CUDA.  Spec 31: VERIFY-AUTODIFF of the layer with respect to its
  WEIGHTS: analytical 27.313715 / -54.627422, expected 27.3137 / -54.6274 (L0).
- Benchmarks: batched C2C forward, 2^22 points per launch, one transform per workgroup; own fixtures
  (`put_temp_files_here/225/fftbench/`), median of 100 after 20 warm-up, 3 repeats; every row verified
  against a double DFT (max relative error 1e-7 everywhere).

**BMG (Docker, oneMKL 2025):**

| N | W | Crisp us | oneMKL us | Crisp / oneMKL |
|---|---|---|---|---|
| 64 | 32 | 171.0 | 170.1 | 0.99 |
| 256 | 32 | 174.5 | 172.6 | 0.99 |
| 1024 | 128 | 176.8 | 174.7 | 0.99 |
| 4096 | 512 | 194.0 | 175.1 | 0.90 |

FNO layer (N = 256): Crisp fused 183 us; oneMKL forward + multiply kernel + inverse 450 us -- **2.45x**.
(oneMKL aborts in the driver if the descriptor is committed after the buffers are allocated; committing
first works.)

**H100 NVL (two rentals, ~2.5 and ~3.5 min, both pods confirmed gone):**

| N | Crisp us | cuFFT us | cuFFTDx us | Crisp / cuFFTDx |
|---|---|---|---|---|
| 64 | 81.7 | 25.7 | 24.2 | 3.4x slower |
| 256 | 95.6 | 25.5 | 24.2 | 4.0x slower |
| 1024 | 122.9 | 25.6 | 32.1 | 3.8x slower |
| 4096 | 138.9 | 30.1 | 28.1 | 4.9x slower |

FNO layer (N = 256): Crisp fused 179 us, cuFFT three passes 61.6 us, cuFFTDx fused 32.8 us.
- The first rental found the twiddle table in PTX `.const`: a warp's lanes read different entries, which
  the constant cache serializes -- 556 us at N = 4096.  **Call I made (D5 amended): PTX tables live in
  global memory** (`ld.global.nc`); SPIR-V keeps UniformConstant.  4x at N = 4096, 1.5x at 1024, nothing
  at 64.  26/26 225 metal specs pass on CUDA with it.
- What is left on the H100 is not the twiddles.  Likely (NOT measured): one transform per workgroup (at
  N = 64 the 32 threads have 8 radix-8 groups to do; cuFFTDx runs 32 transforms per block), and
  shared-memory bank conflicts in the first fused stage (thread b reads 8 consecutive complex values:
  a 16-way conflict) and the bit-reversal swap.  `:batch` (D11, reserved) is the obvious next lever.

### Calls I made while Chris was away
- Kept the narrow BUG 210 fix (his rule; the numbers are above).
- Radix 8 back to the default.
- PTX twiddle tables in global memory (D5 amended).
- The benchmark is my own fixtures, not a new `scripts/crisp_bench` suite -- a suite is worth building only
  once `:batch` exists and the numbers are worth publishing.
- Two H100 NVL rentals ($3.19/hr): together about 6 minutes.

### Still open
- The H100 gap (above).  BUG 207, 211.  (VERIFY-AUTODIFF on CUDA: done, below.)
- The other SPIR-V collectives are still not convergent (BUG 210's note).
- The fold of the overlay into src.  (Done 2026-12-19, below.)

## 2026-12-18 (evening) -- BUG 208 fixed

Under --differentiate, a kernel whose complex values are all LOCAL (no `(complex T)` parameter) died with
"Function TWIDDLE is not differentiable".  Theories, each checked with a probe that compiles under
--differentiate with the 224 scalarizer's give-ups printed (put_temp_files_here/208/probe*.lisp):
1. **The scalarizer only ran for a kernel with a struct PARAMETER** -- confirmed: no "scalarized" or
   "gives up" line at all for 09.
2. **A multiple-value binding of structs** -- confirmed: with the gate lifted, `(hi lo (fft-butterfly ..))`
   gave up as "a struct is passed to (HI ..)" -- the binding was scalarized as a CALL to HI.
3. **No family for an operand of unknown instance** -- confirmed: `(* a b)` on two `make-complex` locals
   gave up; the family (COMPLEX) came only from the parameters.
4. **T for a body that names it** -- confirmed on 33: `complex-sqrt`'s `(as T 0.5)`, "cannot tell T".

The fix (overlay, src/autodiff.lisp): the scalarizer also runs when the body builds struct values, takes
their family from the body, projects a multiple-value binding value by value (and member by member), and
reads T from literal arguments as the forward pass does (`(twiddle 0.25)`: float), carrying it on the
result's instance.  For 4, the prelude's `(as T 0.5)` / `(as T 0.0)` (complex sqrt, sin, cos) became plain
`0.5` / `0.0`: exact in every float type, and a plain literal already takes its operand's type.

Checked:
- IR corpus, base vs fix: 2644 jobs, every forward kernel byte-identical (so the prelude edit is inert
  forward).  Changed: only 224/17-19's backward kernels (sqrt, sin, cos), IDENTICAL after default<O3>
  apart from value-name numbering; 33's backward kernel is new.
- New spec 33 (all complex values local: fft-butterfly, cis, twiddle, complex multiply, complex sqrt):
  VERIFY-AUTODIFF on the BMG, analytical -1.9498253, by hand -1.949825, finite differences -1.949787.
- 225: 41/41 forward and 41/41 --differentiate (09 and 10 without their skips).  224: 24/24 both ways.
  Unit 392/392, negative 536/536.
- 10's skip was stale: it compiles under --differentiate with the scalarizer OFF too (its one output is a
  uint, so no derivative reaches a template call).  The scalarizer still gives up on 10: it writes a
  whole complex into a scratch tile, which 224 does member-wise only.

Left: a user's own template whose body names T, called on a complex local built from variables, still
gives up (nothing says what T is) and the error still names the function as "not differentiable".
writing-crisp section 17 says so, with the workaround.

## 2026-12-18 (night) -- VERIFY-AUTODIFF on CUDA

All 15 VERIFY-AUTODIFF specs of 225 checked on an H100 NVL, pinned to `[CUDA]` in a shipped copy only:
PASS on every one, the same numbers as the BMG to the printed digits (18: 48 / 40; 31: 27.313715 /
-54.627422 against 27.313599 / -54.62744; 33: -1.9498253 against -1.949787).  225 under --differentiate:
41/41 on the pod.
- 33 calls `cis` / `twiddle` (cos, sin, atan), which on PTX need libdevice, and the VERIFY-AUTODIFF compile
  never linked it (an FFI-LINK spec skips VERIFY-AUTODIFF altogether).  **Call I made:** the spec runner
  (overlay, tests/run-specs.lisp's `%vad-compile-spv`) retries a `:cuda` compile that fails with exactly
  "requires libdevice", with `$CUDA_HOME/nvvm/libdevice/libdevice.10.bc` linked.  Checked locally first
  (libdevice from the CUDA image: 33 compiles both ways, no `.extern` left), and on the pod it fired for
  33's forward and backward compiles and nothing else.  docs/tests.md says so.
- The pins are NOT committed: the runner reads one VERIFY-AUTODIFF line per spec, so a permanent CUDA
  check needs a twin spec file per spec (the deliberate per-spec sweep 147 describes).  Worth doing for
  the 225 gradient specs if we want CUDA AD coverage in every pod run; not done.
- Rental: one H100 NVL, $3.19/hr, 3.5 minutes (about $0.19), confirmed gone, no pods left.  Driver:
  put_temp_files_here/208/pod/on-pod.sh.

## 2026-12-19 -- the fold

Done while Chris slept (he asked for it).  Scripts and logs: `put_temp_files_here/225-fold/`.

- **Inventory:** 99 overlay forms, 75 live.  No capture wrappers, so every live form is a replace in place or
  an append.  The 224 inventory keyed `defmethod` by name only and marked the single `%hw-lower` method for
  `%225-bit-reverse` dead (212's trap again).  225's inventory keys methods by name and specializer.
- **Folded:**
  - 23 defuns replaced in place.
  - 48 forms appended per file: analysis/ops 24, autodiff 13 (with `register-vjp "%225-FFT-PLANAR!"`),
    codegen 6, analysis/structs 2, and one each to compiler, types/validation and macros.
  - `*225-fft-prelude-forms*` goes before `%224-register-builtin-complex`.  `*225-top-level-replay*` goes in
    macros.lisp, before `%ad-assemble-primal-replay`; macros.lisp loads before autodiff.lisp, which sets it.
  - `*225-scratch-tiles*` heads the analysis/ops block, where its readers are.
  - Dropped: `*225-const-table-counter*` (only a dead copy used it) and the 24 dead copies.
- **Also folded:**
  - the llvm-bindings overlay (`LLVMConstArray2`, `LLVMSetGlobalConstant`) into src/llvm-bindings.lisp;
  - the spec-runner overlay (`%vad-compile-spv`, the libdevice retry) into tests/run-specs.lisp.
  - All three overlays are empty.
- **gen-specials:** 7 new proclamations (the `*225-*` globals).  Nothing in the hand-folded tail.
- **Build:** 3 warnings, the same as the 224 fold's final build.  The overlay's redefinition warnings are gone.
- **IR corpus** (`after-208`, the last overlay build, vs `after-225fold`): 2644 jobs, 0 changed, 0 with
  different file sets.  The 2 new jobs are the `-ad` variants of 09 and 10, unskipped after the baseline.
- **After gen-specials** (`after-225fold2`): 2646 jobs, 0 changed.  One file-set difference, 133/06, was the
  Windows "Access is denied" temp-file flake; re-run alone it is byte-identical to both earlier corpora.
- **Suites:** unit tests all pass, negative 536/536, 225 41/41 both ways, 224 24/24 both ways.
- **Docs:**
  - ideal_001's complex A|D paragraph names the remaining BUG 208 gap (a user template whose body names `T`);
  - the chapters were regenerated (only 34/05 changed);
  - reference.md, call_graph.md and the globals matrices were regenerated;
  - `extract_status`: 81.7% implemented, the CSV unchanged.
- bugs.md: 203-206, 208, 209 and 210 are FIXED (folded).
- No CUDA re-run after the fold: the corpus includes the PTX jobs (303 .ptx, all identical), and the H100 ran
  everything the day before.

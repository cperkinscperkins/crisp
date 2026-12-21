This endeavor is sort of two things.

We want to have a nice working FNO example, with benchmarking, using the new in-kernel differentiable FFT support that was added. 

Right now our FFT compares well with MKL, but is being beat strongly by the CUDA  lib ( cuFDX?  I forget its name)

 So that might mean:
- adding an example as a test
- adding the example to the docs, perhaps the "beauty contestant" (maybe)
- benchmarking this on both Intel and NVidia.  
- - Which might mean different optimized versions.
- - and a new benchmark category with it's own report, and linked to from the main benchmarks.
- expanding / exploring the :batch support on an H100 for optimium performance.



## 2026-12-19 -- the direction (agreed)

### Scope
- **Level 1 (this endeavour):** a real FNO-1d layer as Crisp kernels -- correct on metal (BMG and
  CUDA), correct gradients (VERIFY-AUTODIFF), benchmarked against PyTorch and written up.
- **Level 2 (a follow-up endeavour):** training an FNO end to end -- data, the stacked network,
  the loop, an optimizer.  Host-side plumbing, not compiler work.  Not here.

### Where 225 left us
- **BMG:** Crisp and oneMKL are flat at ~171-194 us for N = 64..4096 (2^22 points, ~390 GB/s):
  both are memory-bound.  The FFT itself needs no tuning on Intel; the win there is fusion
  (225's toy FNO: 2.45x over oneMKL's three passes).
- **H100:** cuFFT is flat at ~25 us; Crisp grows 82 -> 139 us with N.  Crisp is compute- or
  latency-bound, not memory-bound.  That gap is ours.  (Those fixtures were built by the
  `crisp-compile` CLI, so BUG 211 did not touch them.)
- 225's spec 30 is a toy: one channel, a weight per mode.  A real FNO layer mixes channels.

### The layer (Li et al., FNO-1d)
Input v[b, i, n] real: batch b, channel i < C (the width), point n < N.  M kept modes.

    u[b, o, n] = GELU( sum_i W[o, i] v[b, i, n] + bias[o] + K(v)[b, o, n] )
    K(v)[b, o]  = irfft( Y[b, o, k] ),  Y[b, o, k] = sum_i R[i, o, k] X[b, i, k]  for k < M, else 0
    X[b, i, k]  = rfft(v[b, i])[k]

R is complex (C x C x M), W real (C x C), bias real (C).  GELU is the exact erf form
(`erf` exists).

**The benchmark shape is 1-D Burgers** -- N = 1024, C = 64, M = 16 -- the first FNO result
everyone knows.  Batch sizes to be swept (Burgers trains at 20).  Specs use small shapes so the
naive references and VERIFY-AUTODIFF stay fast.

### Real input without an rfft: two-for-one
Two real channels go into one complex FFT: z = a + i b.  Then, with Z = fft(z),
A_k = (Z_k + conj(Z_{N-k})) / 2 and B_k = (Z_k - conj(Z_{N-k})) / (2i).  The inverse is the same
trick backwards: put Ya_k + i Yb_k at k and conj(Ya_k) + i conj(Yb_k) at N - k (k = 1..M-1,
DC real), ifft, and the real and imaginary parts are the two real outputs.  User code, no
compiler work, and an idiom worth showing in the docs.  A built-in `rfft` stays "later".

### Two kernels
One sample's activations at the Burgers shape are 64 x 1024 complex = 512 KB: no single
workgroup holds them, so the layer is two kernels.  Neither ever writes the full spectrum to
global memory -- that is the win over PyTorch's rfft -> einsum -> irfft.

1. **`fno_spectral_in`** -- a workgroup per (sample, channel pair): load two channels, `fft!`,
   split two-for-one, write only the M kept modes X[b, i, k < M].  (8 KB per sample at Burgers.)
2. **`fno_layer_out`** -- a workgroup per (sample, group of output channels): mix the modes
   (reads all of X[b] -- small and shared), pack Hermitian, `ifft!`, add W v + bias (reads v[b]),
   GELU, write u.  The group size trades re-reads of v[b] against shared memory; a parameter.

Each kernel's gradient is checked on its own (VERIFY-AUTODIFF); the host chains them.

Known alternative, not pursued here: at small M the truncated DFT is itself a matmul
(N x 2M), which runs on tensor cores; fused FFT-GEMM-iFFT work (e.g. TurboFNO, 2025 -- to check)
is prior art to compare with on H100.  This endeavour is about `fft!`.

### Steps
0. This direction.
1. **Forward.**  Specs for both kernels at small shapes, then at the Burgers shape, each against
   a naive in-kernel reference, on BMG and CUDA.  Compiler gaps go in bugs.md as they show.
2. **Gradients.**  VERIFY-AUTODIFF for `fno_spectral_in` (wrt v) and `fno_layer_out` (wrt R, W,
   bias, X, v).  Expect gaps here: the two-for-one split reads another thread's mode (N - k)
   out of the scratch tile.
3. **H100: measure.**  One pod rental with Nsight Compute on the 225 FFT fixtures (N = 64, 256,
   4096) and the FNO kernels: bank conflicts, occupancy, stall reasons.  Theories from 225:
   one transform per workgroup, the first-stage bank conflict, the bit-reversal swap, two
   barriers per exchange.
4. **H100: fix.**  `:batch` (D11) and/or the layout, depending on step 3.  Re-bench.
5. **Benchmark category.**  `benchmarks/fno/` + `benchmarks/REPORT-fno.md`, linked from the main
   report.  Baseline: the PyTorch FNO layer on the same GPU (H100; BMG via Docker if PyTorch XPU
   runs there -- to check), plus 225's FFT rows vs cuFFT / cuFFTDx / oneMKL.
6. **Docs.**  The worked example (chapter / writing-crisp.md); the beauty contestant if it earns
   it.

### Calls I made (Chris deferred the size to me)
- Burgers N = 1024, C = 64, M = 16 as the benchmark shape.
- Two-for-one instead of a built-in rfft.
- Two kernels, with the channel mix fused into the second.

## 2026-12-19 -- steps 1 and 2 begun: the two kernels, small shapes (BMG)

### Specs (ci-stop moved to 226-working-FNO)
- **01** `fno_spectral_in_small`: two-for-one split at N = 64, C = 4, M = 8, 2 samples, against a naive
  DFT in the kernel.  PASS.  Positive control (one sign flipped): bad 28 / 32.  The first input,
  `& 15`, was periodic in 16 points, so only modes 0 and 4 carried signal and the control caught
  only 4: the input is now a full-period permutation (`& 63`).
- **02** the same at the Burgers shape (N = 1024, C = 64, M = 16).  PASS; control: bad 960 / 1024.
- **03** `fno_layer_out_small`: mix, Hermitian pack, `ifft!`, W v + bias, GELU (exact, `erf`), against
  the layer done naively.  PASS; control (mirror-mode sign): bad 497 / 512.
- **04** `fno_spectral_in` through its real interface, VERIFY-AUTODIFF wrt v.  PASS [l0]:
  analytical -0.41421354, expected 1 - sqrt 2.  So `fft!`'s VJP through the two-for-one read of
  ANOTHER thread's mode (N - k) out of the scratch tile works.
- **05** `fno_layer_out` through its real interface, VERIFY-AUTODIFF wrt X, R, W, bias, v.  FAIL --
  BUG 212 (below).
- **06** the minimal BUG 212 repro.  FAIL (TDD).

### BUG 212 -- found by 05
Bisected with probes (put_temp_files_here/226/probes/): without GELU 05 PASSES (so the ifft! adjoint
and the pack are right); GELU with the spectral path removed fails with the SAME bias gradient,
5.4805074 = 16 * GELU'(-0.2), the bias alone.  Minimal: `(set! s (+ s (* w v)))` in a dotimes, then
`(* s s)` -- the backward sees s at its binding.  Full entry in plan/bugs.md.  This is a general A|D
gap, not FFT: every dense layer (a weighted sum, then an activation) has this shape.

## 2026-12-20 -- BUG 212 fixed (overlay); BUG 213 found

- **BUG 212**, confirmed from the dumped backward and wider than loops: a `set!` inside a `when`, and a
  straight-line `set!` in a nested scope, were silently wrong too.  Fixed by a pre-ANF pass on the AD
  path that versions such writes (`V%Rn`) and replays the compound statement right after the version's
  binding.  Details and checks in plan/bugs.md.  226/06 passes; full `--differentiate` (CI's flags)
  1997/1998.
- **BUG 213** (found by 05 once 212 was fixed): 05's remaining error is the scratch tile read after
  `ifft!` -- `(sa (+ bias (real~ tile j)))` -- seen by the backward as ZERO.  After ANF the read is its own
  binding, and SA, a later binding of the same let, is what the backward uses; 149's replay request
  looks only for the read's own symbol.  Probe p5 (no loop at all) shows it alone.  Not fixed yet --
  waiting on Chris.
- Tooling: put_temp_files_here/226/dump-bwd2.lisp prints every backward kernel AST of a real
  in-process `--differentiate` compile; bt.lisp gets a backtrace through compile-files.


## 2026-12-20 -- BUG 213 fixed (overlay); 05 passes; a stop rule

BUG 213 (a tile read used only through a later binding of the same let was never replayed) is fixed in
the overlay by closing the usage test over later bindings.  226/05 -- the whole fused layer: fft!, mode
mixing, Hermitian pack, ifft!, W v, bias, GELU -- now has a verified gradient on BMG.  Unit 398/398;
full CI-style --differentiate 1998/1998.

Chris asked whether we are thrashing.  The test we agreed: is a bug in the MATH or in the DATA MOVEMENT?
212 was math (a running sum used nonlinearly; any user hits it) and had to be fixed.  213 was data
movement, but a silent-wrong hole in an existing check, and a two-function fix.

STOP RULE for the rest of 226: a further gradient bug in data movement (replay / tiles / scratch) is not
chased.  It is made to REFUSE loudly, and the FNO kernel is restructured along the math instead -- the
pre-activation as its own &out, or a semantic VJP for the spectral convolution (dY = rfft(dy) truncated,
then the mixing adjoint), the same escape that makes fft! differentiable.

Before folding: BUG 212's overlay is 32 forms.  Check whether part of it can be a refusal instead.


## 2026-12-20 -- step 1 at the Burgers shape; steps 1 and 2 on CUDA

- **07** `fno_layer_out_burgers`: spec 03 at N = 1024, C = 64, M = 16, 2 samples (64 workgroups of 128).
  Inputs at FNO-like scales (X x64 like an rfft of a 1024-point field; R, W / 8) so the spectral part of
  the pre-activation matters.  PASS on BMG, bad 0.  Positive control (mode 15 dropped from the pack):
  bad 129976 / 131072.  Passes under --differentiate.
- **CUDA pod run** (RTX A4000, sm_86, $0.25/hr, about 8 minutes, about 3 cents; pod confirmed gone, no
  pods left).  Driver: put_temp_files_here/226/pod/on-pod.sh (forward batch built locally, as 225's;
  then the compiler built on the pod for VERIFY-AUTODIFF pinned to [CUDA] in shipped copies only).
  - Forward 01, 02, 03, 07 on metal: 4 / 4 PASS.  (erf needs libdevice on PTX: added to the batch's
    libdevice trigger; the VERIFY-AUTODIFF compiles retried with libdevice as 225's runner does.)
  - --differentiate over 226: 7 / 7.  VERIFY-AUTODIFF on CUDA: 04 v -0.41421354; 05 all five inputs
    (bias 5.7394376 against 5.739522); 06 w 0.60688007, v 0.023000013 -- the BMG's numbers to 6-7 digits.

Steps 1 and 2 are done on both vendors.


## 2026-12-20 -- the benchmark kernels, BMG tuning, and the first H100 numbers

**Kernels** (`benchmarks/fno/`): `crisp/fno_spectral_in.crisp`, `crisp/fno_layer_out.crisp` (G = 1, real
interface, Burgers shape, the grid's sample count B is the launcher's); `crisp/gen_layer_out.py` writes
`fno_layer_out` with G output-channel pairs per workgroup (`g`), a single-tile loop (`loop`) and a
register-blocked W v (`rb`).  Fixtures `fixture/fno_bench_{cuda,l0}.cpp` + `fno_common.h`: one hash fill, a
double-precision CPU reference of the whole layer on 4 samples (X relative, u absolute), median of 100 after
20 warm-up, kernel attributes (CUDA regs / local bytes; L0 spill / private / SIMD).  `pytorch/fno_layer_torch.py`:
the reference FNO-1d layer (rfft, einsum into a zeroed spectrum, irfft, 1x1 conv, GELU), same fill.

**BMG** (Docker, B = 64; details in put_temp_files_here/226/bench/bmg-findings.md): k1 70 us, k2 ~440 us.
Ablation: W v is ~310 us of k2.  Grouping G pairs per workgroup is SLOWER (G = 4: 770); not spills (0
everywhere, SIMD16), not code size (a one-FFT loop variant is slower still).  Register-blocked W v with G = 4:
**278 us** (1.55x).  PyTorch XPU segfaults under WSL Docker: no BMG baseline.

**Nsight Compute cannot run on RunPod** (ERR_NVGPUCTRPERM, endeavours 154/196) -- step 3's plan missed this.
Measuring by ablation instead.

**H100 NVL** (one rental, about 2 minutes, about 11 cents, pod confirmed gone), median of 3 runs, us:

| B | Crisp G=1 | Crisp G=2 | Crisp G=4 | PyTorch eager | PyTorch compile |
|---|---|---|---|---|---|
| 20 | 82.4 | **78.9** | 114.2 | 214.4 | 303.7 |
| 64 | 227.4 | **198.4** | 213.7 | 221.1 | 295.5 |
| 256 | 796.9 | 709.2 | 779.9 | **477.1** | 516.4 |

- Every Crisp row verifies.  **PyTorch does NOT**: max |u - u64| = 4.4e-4 (B = 20), 0.11 (64), 0.15 (256).
  Unexplained (TF32 in cuDNN's conv is the first suspect, but 0.11 is too large for TF32 alone).  No PyTorch
  number is publishable until that is understood.
- torch.compile is slower than eager: inductor does not generate code for complex ops.
- **The H100 bottleneck is k1, i.e. fft! itself**: at B = 256 k1 takes 224 us for ~67 MB of traffic (~300
  GB/s of ~3.9 TB/s).  225's known gap (3-5x behind cuFFT).  k2 is ~480 us at G = 2.
- Small batch: Crisp is 2.7x faster than eager PyTorch at B = 20 (two kernels against ~8 launches).

## 2026-12-20 -- step 4: where fft!'s H100 time went, and the fix (a swizzled working layout, PTX only)

### Probes (put_temp_files_here/226/fftprobe/, findings.md)
A probe-only copy of `%225-fft-expansion` with switches (never in the overlays), N = 1024, W = 128,
4096 transforms (32 MB in + 32 MB out), median us:

| variant | BMG | H100 NVL |
|---|---|---|
| copy only (no fft!) | 169.6 | 25.4 |
| shipped (radix 8) | 176.6 | 122.6 |
| radix 4 / radix 2 | 175.6 / 196.4 | 122.8 / 131.9 |
| no bit-reversal pass | 172.6 | 83.2 |
| twiddles folded away | 173.3 | 112.4 |
| XOR-swizzled index | 214.5 | 54.3 |
| W = 64 / 256 | -- | 125.8 / 123.6 |
| cuFFT | -- | 25.2 |

- **BMG: fft! is 4% over a copy.  Memory-bound; nothing to gain.**
- **H100: shared-memory bank conflicts are most of the gap** (about 68 us of 97), then the in-place
  bit-reversal swap pass (about 39 us, scattered and conflicting), then the twiddle loads (about 10 us).
  My estimate of the conflicts (about 20 us) was badly wrong; measuring first paid.
- **Threads per transform does not matter (W = 64 .. 256), so `:batch` is NOT the lever at N = 1024.**
  D11 stays reserved.
- Every shared and global access is a scalar 32-bit load / store (real and imag apart), not yet
  looked at.

### The fix (overlay; `;; src/analysis/ops.lisp`)
- `%225-fft-expansion` (redefined) works in a SWIZZLED layout: element i at
  i XOR ((i >> 4) & m), m = min(15, N/16 - 1).
- The swap pass becomes a register-held permute: each thread loads its N/W elements in natural order,
  a barrier, then writes each to swz(reverse(e)).
- Without the 16-bit exchange buffer, a register-held un-swizzle closes the transform.
  **The tile the user sees is unchanged.**  With the exchange buffer, the last stage already writes
  the tile in natural order.
- `%226-fft-swizzle-p`; `*226-fft-swizzle*` (:ptx, the default / T / NIL);
  `*226-fft-swizzle-max-held*` (16: above N/W = 16 elements per thread, 225's layout).
- **PTX only by default: on the BMG it is slower at every size** (N = 64 173.7 -> 283.5,
  1024 178.2 -> 218.8, 4096 195.4 -> 274.0 us; the extra passes cost and there were no conflicts to
  win).  SPIR-V output is byte-identical to before (checked: md5 of the N = 1024 kernel).

### Results, H100 NVL (every row verified against a double DFT)

| fft! us | 225 layout | swizzled | cuFFT |
|---|---|---|---|
| N = 64 | 81.2 | 57.3 | 25.1 |
| N = 256 | 95.7 | 44.2 | 25.3 |
| N = 1024 | 122.7 | 57.3 | 25.2 |
| N = 4096 | 139.7 | 101.7 | 29.8 |

FNO layer, B = 20 / 64 / 256, us:

| kernels | B = 20 | B = 64 | B = 256 |
|---|---|---|---|
| G = 2, 225 fft! (the first H100 table) | 79.2 | 196.1 | 712.0 |
| rb2, 225 fft! | 75.5 | 170.4 | 613.4 |
| **rb2, swizzled fft!** | **52.5** | **114.5** | **462.7** |
| PyTorch eager (TF32 off, same pod) | 185.9 | 231.0 | 554.1 |

The spectral kernel (k1) at B = 256: 224.5 -> 94.7 us.  **Crisp is now ahead at every batch size.**
(PyTorch eager moves 15-30% between rentals: 214 / 221 / 477 in the first, with TF32 on.)

### PyTorch's wrong answer: explained
`--diag` (each stage against float64): with TF32 on, conv1d is off by 4e-4 (B = 20's error).
At B >= 64, irfft alone is off by 0.1, with its input right to 7e-5.  Zeroing the DC bin's imaginary
part before irfft takes it to 7e-7.  The reference FNO code hands irfft a spectrum no real signal has
(einsum makes the DC bin complex).  The CPU FFT and Crisp ignore that imaginary part; cuFFT's
large-batch C2R does not.  For REPORT-fno.md: time PyTorch as written, and say what it computes.

### Checks
- Unit: all pass.  Negative: 536/536.  E2E 225-fft 41/41, 226-working-FNO 7/7 (BMG, default).
- **Swizzle FORCED on for SPIR-V** (`fftprobe/run-specs-swz.lisp`), so the BMG runs the new layout
  through every path (half / bfloat16 exchange, planar, ifft!, the semantic VJP): 225 41/41 and
  226 7/7, forward and under --differentiate.  VERIFY-AUTODIFF 14 + 3 PASS, none fail.
- **CUDA (RTX A4000, sm_86): 31/31** metal specs of 225 + 226 with the shipped default.  16 of them
  take the swizzled path; the rest are N < 32 or do not call fft!.
- VERIFY-AUTODIFF on CUDA: not run.  The gradient's expansion is the same Crisp, checked on L0
  above.
- Rentals: H100 NVL x2 (about 2 min each), A4000 (3 min); every pod confirmed gone, none left.

### Calls I made
- The layout fix, not `:batch`: the probes say threads per transform is not it.
- The swizzle on PTX only (`:ptx` default), because it costs on the BMG.
- Register-held permutes capped at 16 elements per thread; above that, 225's code.
- Not done yet: 64-bit (v2) shared accesses, and the twiddles (about 10 us).  The H100 gap to
  cuFFT is now 1.8x to 3.4x.

## 2026-12-20 -- step 4b: 64-bit shared accesses and one twiddle read per layer (PTX)

Chris: "look at those last two (32-bit shared mem access and twiddles)... If you made a discovery, go ahead
and make the improvement."

### Probe (H100 NVL, N = 1024, B = 4096, us, median of 3)
| variant | us |
|---|---|
| swizzled fft! as shipped in step 4 | 56.6 |
| + 64-bit shared accesses (IR edit: base rebased on the 128-aligned window) | 44.6 |
| twiddle reads replaced by literals (timing only) | 45.7 |
| both | 33.9 |
| cuFFT | 24.9 |

Why every shared access was 32-bit: the tile's base is inttoptr(window + the launcher's offset), and nothing
said the offset was aligned -- hoist-cuda and the C API packed scratch tensors at plain cumulative byte
offsets -- so LLVM could not merge a (complex float)'s two halves.

### The two changes
1. **Shared scratch tensors start on 16 bytes.**  hoist-cuda (%cuda-shared-layout and
   %cuda-emit-local-scratch-tensor-arg, via +cuda-shared-tensor-align+ / %cuda-shared-tensor-offset) and the
   C API (crisp_launch) round each LOCAL scratch TENSOR's offset up to 16; cells are unchanged.  The PTX kernel
   entry (%ptx-entry-restore-shared-ptrs-for-implode, overlay) emits llvm.assume((offset & 15) == 0) for a
   tensor's offset (*226-shared-tensor-align*).  A launcher that broke the rule gets a misaligned-address fault
   from the vector access, never silent aliasing.  benchmarks/fno/fixture/fno_bench_cuda.cpp follows the rule.
   EVERY PTX kernel with a shared scratch tensor is affected, not only fft!.
2. **One twiddle read per radix-2 layer.**  fft! reads W_N^(pos stride) from ONE interleaved (cos, sin) table
   (a single 64-bit read) and makes the layer's other butterflies with the exact constant W_(2^(t+1))^j (a swap
   at the quarter turns): a radix-8 stage reads 3 twiddles, not 7.  *226-fft-twiddle-base*, :ptx by default
   like the swizzle; SPIR-V is byte-identical to 225's (md5 3331a6f5).

### Results (H100 NVL, us, median of 3, every run verified against the fixtures' references)
| N | step 4 | step 4b | cuFFT |
|---|---|---|---|
| 64 | 56.6 | 49.4 | 24.7 |
| 256 | 43.5 | 32.7 | 24.8 |
| 1024 | 56.5 | 42.0 | 24.8 |
| 4096 | 101.3 | 77.6 | 29.3 |

FNO layer, rb2 (k1 + k2): B 20: 51.9 -> 48.3; B 64: 113.9 -> 104.2; B 256: 466.3 -> 433.3 (k1 at B 256:
94.1 -> 66.8; k2 is not fft!-bound).  The twiddle change bought less than the literal probe promised (44.6 ->
42.0, not -> 33.9): what the twiddles cost is not mostly the number of reads.

### Checks
- New exe: fft.crisp PTX byte-identical to the H100-verified candidate; SPIR-V byte-identical to 225's.
- Unit ALL PASSED; negative 536/536; E2E 225 41/41, 226 7/7, 074-scratch 5/5, 162-scratch 3/3, 190-compile-api
  10/10, 224-complex 24/24; C API tests (tests/api, rebuilt crisp.dll) 43 OK.
- BMG with the twiddle path FORCED on: 225 41/41, 226 7/7, 225 --differentiate 41/41 (15 VERIFY-AUTODIFF PASS).
- CUDA metal A/B on an H100 (pod oxhvocrrk41o3d, ~2 min): the 108 scratch-using metal specs that build for
  sm_90a (B200-only and BMG-only ones left out), each with the assume ON, and with it OFF wherever the PTX
  differs (59).  0 regressions: 34 pairs pass both ways, 25 fail both ways; of the 49 whose PTX does not
  change, 41 pass and 8 fail with offsets identical to the old layout.  Those 33 CUDA failures predate 226
  (CUDA runs of specs whose metal home is L0: MMA expectations, 175's workgroup reductions, wgmma "invalid
  argument") -- noted, not chased here.
- Rentals: 3 pods (H100 NVL x3), ~45 s + ~1.5 min + ~2 min, each confirmed gone; none left on the account.

### Calls I made
- Shipped the shared alignment as a LAYOUT RULE (launchers) + an ASSUME (kernel), not an `and -16` mask: a
  mask would silently re-address when a launcher broke the rule; the assume turns it into a fault.
- Twiddle path gated to PTX like the swizzle: the BMG is memory-bound in fft! and keeps byte-identical code.
- Did not chase the 33 pre-existing CUDA metal failures; they are the same with and without the change.

## 2026-12-20 -- step 5: REPORT-fno.md

- **benchmarks/REPORT-fno.md** (hand-written; the index row is in report.py's render_index, so `--all` keeps
  the link) and **benchmarks/fno/README.md** (layout, build, run).  benchmarks/README.md's tree and report list
  mention both.
- Checked in what the report measures: `crisp/fno_layer_out_rb2.crisp` and `_rb4.crisp` (= gen_layer_out.py
  rb 2 / rb 4, byte-identical to the measured ones), and `fno/fft/` -- 225's fft! timers, the cuFFT and oneMKL
  peers, gen_kernels.py and its four kernels (byte-identical to 225's).
- **Fresh numbers, all on the current build** (put_temp_files_here/226/report/): BMG in Docker (G1 / rb2 / rb4
  x B 20 / 64 / 256 x 3, all verify); H100 NVL, ONE pod (f5d2vxxkvfd4zl, ~2.3 min, confirmed gone, none left)
  for Crisp and PyTorch 2.4.1 eager / torch.compile / eager without TF32 / --diag.
- Headline, H100, best Crisp vs PyTorch eager as written: B 20 47.9 vs 213.6 (4.5x); B 64 95.6 vs 224.0
  (2.3x); B 256 406.6 vs 472.3 (1.16x).  rb4 is now the best kernel 2 on the H100 too at B >= 64.
- BMG best: 91.7 / 343.9 / 1305.3 us.  No BMG peer (PyTorch XPU segfaults in WSL Docker; no oneMKL layer).

### Calls I made
- Hand-written report, not a crisp_bench suite: the FNO runs are fixture + pod jobs with one PyTorch peer; a
  harness integration (sweeps, results JSON, a report section) is its own piece of work if wanted.
- PyTorch timed AS WRITTEN (TF32 default) for the headline, its error in the same row, and the DC-bin
  explanation under it; TF32-off times given in a bullet.
- fft! BMG row = 225's numbers, cited as such: the SPIR-V is byte-identical since.

## 2026-12-20 -- step 6: docs

- **Design doc, FFT chapter** (docs/ideal_001.md, re-split with scripts/split-docs.lisp):
  - *How it is lowered*: the NVIDIA twiddles (interleaved table, one read per layer), the bit reversal (the
    swap pass on Intel; the swizzled working layout with register-held entry / exit passes on NVIDIA, why
    NVIDIA only, the N / W <= 16 limit), 64-bit shared accesses and the 16-byte launch rule behind them, and
    where `fft!` stands against cuFFT / oneMKL.
  - *Precision*: what the twiddle-times-constant construction adds (one rounding for some; still ~1e-7).
  - New *Real input: two signals in one transform*: the two-for-one split and its inverse, with
    `fno_spectral_in` (the checked-in benchmark kernel, verbatim) as the example.
- **Design doc, C API chapter**: "PTX local scratch ... not yet done" was stale (190 has
  crisp_launch_shared_bytes / crisp_launch_param_shared_offset); now describes them and the 16-byte rule.
- **c-api/include/crisp.h**: crisp_launch_param_shared_offset's comment states the 16-byte tensor rule.
- **docs/writing-crisp.md §18**: two-for-one for real input; where the speed stands; the NVIDIA layout.

### Left for the fold
- The overlay (BUGs 212 / 213, the swizzle, the twiddle reads, the shared-alignment assume) into src;
  then reference.md and call_graph.md regenerated.
- The 33 CUDA metal specs that fail with and without 4b's change (step 4b checks) are unexamined.

## fold (2026-12-20)
The compiler overlay folded into src/ by script (`put_temp_files_here/226-fold/`: inventory.py, fold.py,
empty_overlay.py on 225's fold_lib; LIVE copies by offset, never retyped). 45 forms, 41 live, no capture
wrappers, so a straight replace + append and the overlay emptied in the same step.
- **Replaced in place (8):** `%generate-backward-kernel-ast-base` (macros); `%gfw-process-let`, `%gfw-process-if`,
  `%ad-check-loop-carried-primals`, `%ad-check-unresolved-primals`, `%225-plan-top-level-replay` (autodiff);
  `%225-fft-expansion` (analysis/ops); `%ptx-entry-restore-shared-ptrs-for-implode` (codegen).
- **New (32):** autodiff.lisp 25 (the `*bug212-*` specials, `%bug212-*`, `%bug213-used-binding-names`);
  analysis/ops.lisp 5 (`*226-fft-swizzle*`, `*226-fft-swizzle-max-held*`, `*226-fft-twiddle-base*` and their
  predicates); codegen.lisp 2 (`*226-shared-tensor-align*`, `%226-assume-offset-aligned`). Every user of a
  `*bug212-*` special is in the autodiff block, so no special needed an earlier home.
- **Dropped:** 4 dead copies (`%bug212-interior`, `%bug212-seq`, `%225-plan-top-level-replay`, `%225-fft-expansion`).
- `scripts/gen-specials.lisp`: +6 proclamations (exactly the six new specials), nothing removed; the generated
  file has no hand-folded tail now.

**Proof.** IR corpus (every non-error spec, its TEST-WITH flags, + `--differentiate`; 2660 jobs: 1896 .ll,
303 .ptx, 2952 SPIR-V texts) byte-compared against the last overlay build: 0 changed, after the fold and again
after gen-specials. The only file-set differences were the parallel tool-invocation flake, one per side
(091/06 before, 175/06 after); each re-run alone matched the side that succeeded. Hoist corpus (305
`--hoist=cuda` jobs): 0 changed. Build warnings 3, as before. Unit ALL PASSED; negative 536/536; E2E 222 23/23,
223 16/16, 224 24/24, 225 41/41, 226 7/7, 074 5/5, 162 3/3, 190 10/10; `--differentiate` 224 24/24, 225 41/41,
226 7/7. reference.md, call_graph.md and the globals matrices regenerated.

Still open: the 33 CUDA metal specs that fail with and without step 4b's change.

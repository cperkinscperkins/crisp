# Endeavour 234 -- sort

Branch `sort`.  Started 2026-12-30.  Background: [plan/sort.md](../../../plan/sort.md); the working GPU MODE
kernels in [contests/gpu-mode/07-sort-v2/](../../../contests/gpu-mode/07-sort-v2/) (endeavour 200); the 📝
"Sorting" chapter of ideal_001 (~L7057).

## Status at the end of the night (2026-12-31, for Chris)

Done:
- `sort-workgroup!` (src/prelude/sort.crisp): radix for uint / int / float keys (stable), bitonic by a comparison
  function (any element type).  13 specs in 234 (9 metal), all passing on the BMG AND the H100, in-process,
  `--single-pass`, `--use-binary --single-pass`, `--debug` and `--differentiate`.
- Seven compiler bugs fixed on the way (171, 168-templated, 220-224) + one hoist bug (225); 219 logged.
- `--differentiate`: integer sorts work (gradient checked on the BMG), float sorts are refused, not wrong.
- Benchmark (`benchmarks/sort/`, `benchmarks/REPORT-sort.md`): H100 workgroup level vs CUB BlockRadixSort,
  DeviceSegmentedSort and torch; the device-wide radix LADDER (bitonic -> v1c -> v1i -> rotate -> ballot,
  onesweep) vs CUB SortKeys and torch.sort; BMG workgroup level.  One optimisation found and adopted (C8).
- Docs: ideal_001 *Sorting* chapter rewritten (quotes the prelude; ✅), chapters regenerated, writing-crisp §22,
  bugs.md, the old 📝 forms removed from the keyword index.
Done the next day (2026-12-31, with Chris): the BMG ablation and BUG 120 (C11); C9 `crisp_gpu.torch.sort`; C10; the
PTX divmod A/B (C12); BUG 226 fixed (C13).  Four H100 sessions, ~9.5 pod-minutes (3.5 + 1.7 + 2.4 + 2.0), ~$0.75, all
confirmed terminated; the first lost its C9 phase to BUG 226.
Not done:
- BUG 227 (crisp_gpu launch overhead) makes `crisp_gpu.torch.sort` slow (9.2 ms at 2^24, kernels 0.65 ms): recorded as
  endeavour 236 (`tests/spec/236-launch-overhead/launch-overhead.md`), after this fold.
- The fold (overlay -> src; map below), then reference.md / call-graph / globals / specials regenerated.
- The full E2E suite: run by CI.  Locally, on the final build: unit (all pass), negative 588/588, and 28 related
  dirs (007-234: templates, AD, reductions, scans, complex / FFT, def-parameter) in normal mode, all passing;
  the same 28 in CI's `--use-binary --single-pass` mode, all passing but ONE: **050/03-record-at-boundary**'s
  `validate-record-grad-metadata` (the grad kernel's physical signature has 5 entries under single-pass, 14
  in multi-pass).  An in-process A/B says it is NOT 234's: with every 234 wrapper restored to its src original,
  the src detect-and-register-implicit-template / %soa-canonical-template-sig / %ad-replay-fill-targets, no
  sort prelude and the src with-template-type, the single-pass grad kernel still has 5 slots
  (`put_temp_files_here/234/ab050*.lisp`).  Only the BUG 171 name spelling was left in, which does not touch
  signatures.  Not checked against a clean main build -- worth one look at CI.
Pods: 5 H100 sessions, each confirmed terminated; 2 wasted on setup (tar ownership, nvcc PATH), one lost its
results to an ssh timeout after running (go.sh now echoes the results into the log).  About 8 pod-minutes
in all (H100 SXM, $4.39/hr): roughly $0.60.

## Decisions log

Agreed with Chris 2026-12-30 (evening, before he left the work to run overnight):

- **D1 -- two levels, only one of them a language API.**
  - A **workgroup-level sort** is a real Crisp form, callable from a user's kernel.
  - A **device-wide sort** is host orchestration (a sequence of launches with temporaries between them):
    a shipped, documented example plus a Python entry point, NOT a Crisp form.  Crisp is kernel-only; a
    device-wide sort needs a grid-wide barrier between digit passes, which needs forward progress the
    BMG does not promise (onesweep does not even launch there: BUG 147).
- **D2 -- keep the API small.**  Shared (`:local`) vector in, sorted in place.  Keys only.  Register-held
  keys (CUB's `BlockRadixSort` shape) and key/value pairs are follow-ups, written down as known limits.
- **D3 -- radix for numeric keys, bitonic for a comparison function.**  One form; the key type and the
  presence of a comparison function pick the algorithm.  `uint` / `int` / `float` keys go through the
  warp-ballot radix ranking already proven in `sort_downsweep` (stable).  A caller-supplied comparison
  sends it to bitonic (unstable, any element type).
- **D4 -- the API lives in a prelude written in Crisp** (`src/prelude/sort.crisp`, the 224 / 225 pattern),
  and the design doc chapter quotes it: the code users call is the code they read.
- **D5 -- a ladder for radix only**, in `benchmarks/sort` + `REPORT-sort.md` (REPORT-scan's format).
  Bitonic gets a paragraph (shuffles below stride 32, shared above), not a ladder.
- **D6 -- fair baselines.**  Keys-only against CUB `DeviceRadixSort::SortKeys`, not only `torch.sort`
  (which returns indices too: a pairs sort).  Narrow-range keys: CUB gets `begin_bit` / `end_bit`.

Chris also: pods are fine overnight (release them); decide and log.

## Plan (steps)

1. **BUG 168** (templated `def-grid-function` silently dropped by `with-template-type`): the prelude's
   sort is a template grid function, so it needs this.  Lazy instantiation from a kernel call first;
   `gen-` with a kernel name second.
2. **`sort-workgroup!` radix path**: uint, then int / float key transforms; BMG metal specs that generate
   data in-kernel and count misplaced keys.
3. **Bitonic path** with a comparison function.
4. **AD**: what `--differentiate` does with it (BUG 073: cross-thread dataflow is invisible).
5. **Device-wide**: the shipped example (portable reduce-then-scan, D1) generalised to the three key
   types; Python orchestration.
6. **Benchmark + ladder** on BMG and H100.
7. **Docs**: ideal_001 chapter rewrite, writing-crisp, reference.

## Step 0 -- BUG 171 (2026-12-30, night): punctuation in a function name

`sort-workgroup!` is a Lisp name; on PTX llc died on it ("Symbol name with unsupported characters").
- ONE spelling rule for every LLVM function name, `%171-llvm-symbol-name`, in place of four hand copies:
  lower-case, `-` and `~` to `_` (as before), any other character outside `[a-z0-9_$]` to `_X<HEX>`
  (`!` -> `_X21`, `?` -> `_X3F`).  The escape is upper-case and everything else lower, so `even?` and `even`
  stay two functions.  Names with no punctuation are unchanged (byte-identical modules).
- A KERNEL name with punctuation is refused on every target (the host looks kernels up by name).
- Specs: `02-bug171-punctuated-names` (PTX + BMG metal, 5 punctuated functions, `res 10`),
  `errors/01-kernel-name-with-punctuation`.
- Not fixed: the HOISTERS build C identifiers from implicit scratch names, which carry the function's name
  (`wcnt_from_sort-workgroup!_3`) -- BUG 219.  The prelude avoids it (scratch lives in `sort-radix`).

## Step 1 -- templates (BUG 168 and four more)

The prelude is templated grid functions over a shared vector; five template gaps stood in the way.
1. **BUG 168 (templated half).**  `with-template-type` silently DROPPED a `def-grid-function`.  Now it is
   templated as the `def-function` + `(declare (grid-function))` it expands to, and registered a grid function;
   any form `with-template-type` cannot template is an error naming it.  (A wrapper around the src MACRO --
   at fold it is patched into `with-template-type` itself.)  Not done: `gen-` on a grid function with a kernel
   name (BUG 168's other half).  Specs: `03-bug168-templated-grid-function-metal` (uint + float instances in
   one kernel, BMG metal), `errors/02-template-unknown-form`.
2. **BUG 220: T from `(vector T :address-space A ...)`.**  Never inferred: the signature was matched as written against
   the argument's canonical `(tensor ELEM 1 A ..)`, failed, and `ensure-template-instantiation`'s fallback used
   the ARGUMENT TYPES as the parameters (T = the whole tensor type), dying in validation.  Now such a signature is
   matched in canonical form (`%soa-canonical-template-sig`, 222's hook, extended).
3. **BUG 221: a function parameter beside an inline storage spec** (`#'((vector float :address-space :local ..)
   #'(float float => bool) => ..)`) had no callable overload, template or not: it becomes an implicit template
   whose signature holds the MANGLED parameter type, which no argument matched.  Same hook: a mangled
   `TENSOR_...` symbol is matched as its unmangled list.  (An alias, `sf`, always worked.)
4. **BUG 222: scratch inside a templated function.**  Pass 1 scanned only the module's own functions, so a template's
   `make-scratch-*` / `scan-workgroup` registered no implicit argument ("Missing implicit argument
   ..._FROM_SORT-RADIX-PASS_1").  Now, as 176 did for generic functions: Pass 1 scans every template the call
   graph reaches (fixed point) and records the scratch counter range per TEMPLATE; Pass 2 compiles each
   instantiated form with the counter rebound to that start, so every instance (uint, float, ...) rebuilds
   the same names.  Not cleared per `analyze-signatures-pass` (there are several under `--differentiate`).
   Limit: scratch whose TYPE names the template parameter is not handled (not needed).
   **Single-pass** (CI runs the whole E2E suite with `--use-binary --single-pass`): there is no Pass 1, and a
   carrier's look-ahead (`scan-for-carriers`) knew nothing of a callee template not yet instantiated ("Carrier
   function SORT-RADIX is missing implicit argument ..."); now the look-ahead scans the callee templates first
   (callees of callees before them), records the same ranges and copies their implicit arguments up.  The
   "already scanned" test is the template's entry in `*implicit-arg-map*` -- initialize-compiler CLRHASHes that
   one table between compiles, so its identity cannot mark a module (the first try did, and only the first spec
   of an in-process run passed).  234: 13/13 single-pass in-process, 13/13 `--use-binary --single-pass`, 13/13
  `--debug`.
5. **BUG 223: an implicit template dropped its declarations** -- `(grid-function)` among them -- so a grid function with
   a function parameter lost its dispatch context ("SYNC-WORKGROUP is only valid inside a kernel").

## Step 2/3 -- the prelude, `src/prelude/sort.crisp`

```lisp
(sort-workgroup! keys temp)        ; radix: uint / int / float keys, ascending, STABLE
(sort-workgroup! keys #'before?)   ; bitonic: any element type, by (before? a b) -> bool, NOT stable
```
- `sort-workgroup!` is a MACRO choosing by the second argument's form (`#'f` -> `sort-bitonic`, else
  `sort-radix`).  Not two overloads of one template: inference is lenient about a second argument once the
  first fixed the type, so the radix template claimed comparison-function calls too (and was instantiated
  for a struct).
- **Radix** (`sort-radix`, `sort-radix-pass`): 4-bit digits, 8 passes ping-ponging KEYS -> TEMP -> KEYS.
  Per pass: count each (digit, warp) by warp ballots, exclusive `scan-workgroup` of the counters in
  (digit, warp) order, rank again and scatter.  Stable.  Any length (positions past the end act as digit
  15 and are never written), any workgroup size up to 1024.  Counters: 16 per warp, sized for 1024 threads
  (2 KB NVIDIA, 4 KB BMG).  The proven `sort_downsweep` ranking, generalised; it counts twice instead of
  parking ranks, so it needs no third buffer.
- **Keys** (`sort-key`): ONE template rule -- XOR the bits with 0 (unsigned), the sign bit (signed), all ones
  (a float with its sign set).  Signed / floating are facts about KT folded at compile time:
  `(< (type-min KT) zero)`, `(= (+ (type-max KT) one) (type-max KT))`.  (Type constraints are 📝, so per-type
  overloads could not be selected; a plain def-function in a prelude never reaches a module, so everything
  is a template.)  -0.0 sorts below +0.0.  32-bit keys only for 1.0 (64-bit: follow-up).
- **Bitonic** (`sort-bitonic`, `sort-bitonic-step`): the ascending-comparator network (a MIRROR step opens
  each stage), so a position past the end is only ever the higher index of a pair and never moves: any length.
  All P/2 pairs are walked (in a mirror step the in-range pairs are the LAST of their block, not a prefix).
- Template parameters are `KT` / `ET`, not `T`: Crisp symbols are case-insensitive, and `T` substituted into
  `(declare (unroll t))` -- and `K` into a variable `k`.
- Specs (BMG metal, all pass): 10 (2048 uint), 11 (uint + int + float, 1000 keys, negatives), 12 (100 / 37 / 1
  keys, 64 threads), 13 (3000 keys, 5 values, 512 threads, sorted twice), 20 (bitonic float, ascending then
  descending), 21 (bitonic struct sorted by a member: a key/value sort by way of the element type).
- BUG 225, hoist fix on the way (src/hoist/codegen-base.lisp): a `uint` struct member was emitted as C `uint` (no such
  C++ type), `long` as `long`, `bool` as `bool`; now through `crisp-type-to-cpp-type`.

## Step 4 -- `--differentiate` (BUG 224)

The sort moves values between threads through shared memory: a per-thread backward cannot follow it (BUG 073).
- No `_GRAD` companion is generated for the sort functions (one was, half-built, and broke the whole _grad
  module even for a forward-only kernel).
- A differentiated kernel that sorts NON-integer elements is REFUSED ("sort-workgroup! has no gradient
  yet ..."); before, the walk passed over the sort and the gradient was silently wrong.  `errors/03`.
- Sorting INTEGER keys in a differentiated kernel is fine -- but the primal replay did not re-run the sort,
  so the backward read the keys unsorted: `30-diff-sort-integer-keys` measured analytical 61 against 2.0
  (silently wrong).  The sort is now a replay filler, as fft! is: analytical 2.0 on the BMG.
- Follow-up: a semantic VJP (the adjoint of a permutation is its inverse) for float sorts.

## Step 5/6 -- benchmark (`benchmarks/sort/`, `benchmarks/REPORT-sort.md`)

Harness: `build.py` (on this machine: PTX + ABI of `wg_sort.crisp` at TILE 1024 / 2048 / 4096, the ladder rungs as
self-contained GPU MODE-style modules, the 234 metal specs as CUDA host programs), `run_pod.py` (on the pod:
PyTorch + nvcc only), `cub/sort_cub.cu` (CUB baselines), `run_bmg.py` (BMG, the scan benchmark's L0 fixture).
The pod cannot clone uncommitted work (run-on-pod.sh begins with `git stash`), so nothing Crisp runs there.

H100 (2^24 keys):
- **CUDA metal: all 9 metal specs pass** (01, 02, 03, 10-13, 20, 21) -- `TEST-HOIST[CUDA]` done by hand.
- Workgroup level (after C8): Crisp radix 28.5-32.5 Gkeys/s, bitonic 28-35, **CUB BlockRadixSort 47-72**
  (1.7-2.2x ahead: registers, not a shared vector), torch rows sort ~29.  Bitonic wins at 1024, tie at 2048,
  radix wins at 4096.  (Before C8, counting by ballots, radix was 23-26.)
- Device wide (float32): the ladder bitonic 6444 us -> v1c 933 -> v1i 800 -> rotate 747 -> **ballot 648**;
  **CUB SortKeys 474** (1.37x ahead), **torch.sort 1255** (Crisp 1.9x ahead).  2^27: 4292 vs CUB 3120 vs
  torch 9298.  Onesweep 1085: slower than reduce-then-scan as written.
BMG (2^24 keys, Windows L0 fixture): radix 1.7-2.2 Gkeys/s, bitonic 2.5-2.8 (shared memory / barriers bound;
no vendor contender here).

**C8 -- counting by atomics.**  Step 1 of a radix pass counted by ballots (as the downsweep did); the order of
the counting does not matter, so one shared `atomic-inc!` per key does it.  BMG A/B (`put_temp_files_here/234/
exp/wg_atomic.crisp`): 22-31% faster at every tile size, outputs bit-exact; with it radix beats bitonic at
2048 and 4096 on the BMG.  Adopted in the prelude; the 234 specs pass on the BMG AND the H100 (re-run); H100
19-23% faster (723 / 641 / 636 -> 588 / 517 / 516 us).

## Fold map (overlay -> src, at endeavour end)

**FOLDED 2026-12-31** by script (`put_temp_files_here/234-fold/fold.py`; overlays emptied with an EMPTY entry).
52 forms, 46 live: 26 copied by text, the nine capture wrappers MERGED into their src definitions (no -base
functions; `%pre-register-hof-templates` keeps the overlay's behaviour exactly -- the scan is appended inside it,
so it also runs where compile-toplevel-form calls it under --differentiate), `*234-sp-scanned*` and 6 dead copies
dropped; `%soa-canonical-template-sig` renamed `%canonical-template-sig`.  Placed by load order, not by the comments
below: `*234-template-scratch-range*` + `%234-callable-template-body-p` in environment.lisp (its single-pass scan
loads first), `*234-form-template*` and `*234-no-gradient-functions*` in analysis/core.lisp.  The `..` of the 171
and two 168 messages fixed (the condition report adds the period).  Proof: IR corpus 2786 jobs + hoist corpus 377
byte-identical to the last overlay build; again (2786) after gen-specials proclaimed the 5 new specials.
The plan below is kept as the record.

All in `overlays/crisp-compiler-overlay.lisp`, after the `Endeavour 234, step 0` header; each form says its file.
- **New** -> `src/mangling.lisp`: `%171-llvm-symbol-name`.  `src/codegen.lisp`: `%171-check-kernel-name`.
  `src/templates.lisp`: `%168-head-name`, `*168-templatable-heads*`, `%168-grid-function-as-def-function`,
  `*234-form-template*`.  `src/analysis/core.lisp`: `*234-template-scratch-range*`,
  `%234-callable-template-body-p`, `%234-scan-reachable-templates` (the SECOND copy is live).
  `src/environment.lisp`: `*234-sp-scanned*` (now unused -- drop it), `%234-sp-template-scanned-p` and
  `%234-peek-callees` (the SECOND copy of each is live), `%234-sp-prescan-templates`.
  `src/compiler.lisp`: `*234-sort-prelude-forms*`.  `src/autodiff.lisp`: `*234-no-gradient-functions*`,
  `%234-sorted-element-type`, `%234-integer-type-p`, `%234-check-sorts-for-backward`.
- **Replaced** (whole-form copies made by script, `put_temp_files_here/234/extract_forms.py`): `%kernel-llvm-name`,
  `generate-function-prototype`, `generate-node-ir (semantic-call)` (codegen); `%lazy-variant-llvm-name`,
  `detect-and-register-implicit-template` (environment); `%soa-canonical-template-sig` (templates -- the SECOND
  copy is live; rename it `%canonical-template-sig`); `%ad-replay-fill-targets` (autodiff).
- **Wrappers to merge** (each captured the src definition in a `*234-original-...*` / `*168-original-...*` var):
  - `with-template-type` (a MACRO: patch the def-grid-function case and the error fallback into src/templates.lisp);
  - `%pre-register-hof-templates` -> call `%234-scan-reachable-templates`, in MULTI-pass mode only, at the end of
    analyze-signatures-pass Step 3 (the SECOND wrapper is live: single-pass calls it per form when
    differentiating, with no call graph);
  - `%register-hof-entry` -> skip `*234-no-gradient-functions*` (the prelude's bitonic templates use funcall);
  - `instantiate-template` -> tag the forms it returns in `*234-form-template*`;
  - `compile-toplevel-form` -> rebind `*scratch-cell-counter*` for a tagged form;
  - `%224-register-builtin-complex` -> evaluate `*234-sort-prelude-forms*` after the FFT forms;
  - `%generate-backward-function-ast` -> return NIL for `*234-no-gradient-functions*`;
  - `generate-backward-walk` -> call `%234-check-sorts-for-backward` first;
  - `scan-for-carriers` -> in single-pass mode, call `%234-sp-prescan-templates` on the body's callees first.
- **BUG 120 (2026-12-31, follow-up)** -> `src/codegen.lisp`: `%185-helper-call` and `%185-divmod-helper` replaced
  (the last two blocks of the compiler overlay; `%185-divmod-helper` has TWO copies there -- fold the LAST, C12).  -> `tests/run-specs.lisp`: `%120-dontinline-crisp-helpers`,
  `%120-check-helpers-inlinable`, `validate-spv-200-helpers-inlinable`, `validate-spv-211-helpers-inlinable`
  (end of `overlays/spec-runner-overlay.lisp`); delete the two old `validate-spv-*-helpers-noinline`.
- **Cosmetic at fold:** `%171-check-kernel-name`'s message ends in `.`, and the printer adds another (`..`).
- **Edited directly:** `src/prelude/sort.crisp` (new), `src/hoist/codegen-base.lisp` (BUG 225),
  `tests/ci-stop.txt`, `docs/ideal_001.md`, `docs/writing-crisp.md`, `plan/bugs.md`; `benchmarks/sort/` (new).

## Calls made while Chris was away (for review)

- C1. `tests/ci-stop.txt` -> `234-sort`.
- C2. TEMP is an explicit argument of the radix sort (CUB's TempStorage shape).  Crisp cannot size an
  implicit buffer from another argument's length, and it is what lets the result end in KEYS.
- C3. 4-bit digits (CUB BlockRadixSort's default): 16 counters a warp, so a 1024-thread workgroup's
  counters fit in 4 KB on BMG.  The same 32 ballots per key as 8-bit digits; twice the passes.
- C4. One form, `sort-workgroup!`, as a macro (D3).  Descending: by a comparison function (bitonic), or reverse
  after a radix sort; no `:descending` key yet.
- C5. 32-bit keys for 1.0 (D-scope: uint / int / float).
- C6. BUG 219 (hoister punctuation) logged, not fixed; the prelude does not hit it.
- C7. The sort is refused in a differentiated kernel unless its keys are integers.
- C8. Radix step 1 counts by shared atomics, not ballots (22-31% faster on the BMG).
- C9. (2026-12-31) `crisp_gpu.torch.sort(x, out=None)`: `python/crisp_gpu/_sort.py` + `python/crisp_gpu/sort_radix.crisp`
  (shipped in the wheel: `scripts/build-wheel.sh` now copies `*.crisp`).  The kernels are the ballot rung's, derived by
  script (`put_temp_files_here/234/c9/derive.py`): each kernel body became a per-tile grid function; new kernels with a
  DECLARED grid (`:set-to`) stride over tiles / chunks; KIND (def-parameter) = float / int / uint keys; the small uint
  vectors are int vectors at the boundary (viewed as uint inside), and int32 / uint32 data is passed as a float32 view,
  so no PyTorch needs torch.uint32 except to sort one.  1-D only, keys only, ascending; compiled on first use per
  (device, dtype).  Verified: BMG 63/63 (all pass counts 0-4, through the L0 fixture, `bmg_check.py`); H100 84/84 plus
  strided / offset / out= views.  sort_minmax's `:strided` grid could not be launched from Python (BUG 226): it got a
  fixed grid too.  SLOW from Python: BUG 227 (launcher overhead).
- C10. (2026-12-31) CUB with `end_bit` on the narrow data: unchanged (end_bit = 26, still 4 passes of 8 bits); Crisp's
  range reduction gets 24 bits.  The report's narrow columns now have CUB numbers: Crisp 1.12x behind there.
- C12. (2026-12-31) PTX divmod: the 185 integer-division specs (hoisted for CUDA) pass on the H100 with the helper
  inlined, and a floor / round micro-benchmark ran 887 -> 713 us.  `%185-divmod-helper` is now inlinable on every
  backend (a second overlay copy; fold only the last).
- C13. (2026-12-31, with Chris) BUG 226 fixed in `python/crisp_gpu/cuda.py` (Python; nothing to fold): a `:strided` grid is
  sized by occupancy x SMs, as the hoists do.  New metal test `Generic.test_strided_grid` (tests/api/test_dlpack_cuda.py):
  fails on the pre-fix launcher with BUG 226's message, passes on the fix; suite 19/19 on the H100; sort 97 rows correct.
  GPU-free check: `put_temp_files_here/234/c9/strided_nogpu.py` (fake libcuda).  sort_minmax keeps its verified fixed grid.
  The re-run's sort was 6141 us at 2^24 against 9220 on the first pod: same kernels and launch path, so the host CPU
  sets BUG 227's number (noted in 236's doc).
- C11. (2026-12-31, with Chris) The BMG ablation (`put_temp_files_here/234/ablate/FINDINGS.md`) found that moving the keys
  through shared memory is only 4-9% of the sort, so a register-held tile was NOT pursued.  Instead it found the BUG 120
  noinline helpers (IGC stack calls).  They were lifted on SPIR-V after the BUG 120 probes and 20 metal dirs
  passed inlined on driver 32.0.101.9261: BMG radix 5587 -> 4043 us (2048), 6327 -> 3898 us (4096).  The minimum
  driver is stated in INSTALL.md and writing-crisp.md.  The PTX divmod helper was measured next: C12.

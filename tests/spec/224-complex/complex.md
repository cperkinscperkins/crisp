Now that we've finished soa-vector we should be able to tackle complex numbers.

Fundamentally, complex numbers are (<T> (def-struct complex (real T) (imag T)))

Which means users can do (soa-vector C ...) or (vector C ...) or (tensor C N). Giving them a lot of flexibility. Though, with the templating, that gives us a bigger test surface to cover. 

We might want to consider a Widening one too (<T W> ...) .  We have the +! and *! ops, but I'm not sure that's realizable because we wouldn't want to store both T and W types.  


We'll want auto-differentiation support as well over the complex number, soa-vector<C> and storage handles.

---

# Endeavour 224 -- complex numbers: the plan (2026-12-15)

## Decisions
- **D1. `complex` is built in, written in Crisp.**  One templated
  `(with-template-type (T) (def-struct complex (real T) (imag T)))` plus its functions, in a Crisp
  source file that ships with the compiler and is loaded automatically.  The same file could later
  be passed as a library instead (`crisp-compile.exe complex.crisp my-kernel.crisp`), so the choice
  stays open.  Being a struct, it gets the existing machinery for free: vector / soa-vector /
  tensor / cell, the shadow struct, and sub-function differentiation (so `conjugate`, `magnitude`
  and the transcendentals, written as `def-function`s, need no hand-written VJP).
- **D2. Operators: option (B).**  `+ - * /` (and `*! +! -!`) dispatch to a user `def-function`
  when an operand is a STRUCT.  Primitive arithmetic still lowers directly, so endeavour 202's
  refusal still holds for primitive signatures.  It is general (dual numbers, quaternions, ...),
  and scalar x complex is just another overload.  A|D goes through the existing sub-function path.
- **D3. Widening is per operation, not a `(T W)` type.**  Only `(complex T)` is ever stored.
  `(*! a b)` on two `(complex half)` operands returns a `(complex float)`, computed in fp32; the
  accumulator is an ordinary `(complex float)` variable.  W is never stored.
- **D4. Element types, in order of priority:**
  1. **`float` (complex64)** -- the workhorse: cuFFT / cuBLAS C2C, numpy and PyTorch defaults, and
     fast on every GPU we target.  Every container and every A|D check is tested with it, on metal.
  2. **`double` (complex128)** -- for scientific users and as a precision reference.  It is slow on
     consumer GPUs (an RTX 4090 runs FP64 at 1/64 of the FP32 rate) but full rate on H100 / B200.
     The template makes it nearly free in code; it gets a few specs to prove the template is
     generic, not the whole matrix.
  3. **`half` / `bfloat16`** -- for memory-bound FFTs, through D3's widening.  A later step; BUG 192
     (the host struct for 16-bit members) blocks it on the host side first.
  4. **fp8 / fp4 -- not planned.**  No complex fp8 / fp4 ecosystem or hardware path exists.  If one
     appears, it would be a quantized storage format dequantized to `(complex float)` (the
     quantized types' model, writing-crisp.md §11), not a new complex type.
- **D5. A|D treats complex as a struct of two reals.**  The gradient is `(dL/dre, dL/dim)` in
  `complex_ADJ`.  For a real-valued loss that should match PyTorch's convention (`|z|^2` gives `2z`);
  JAX's differs by a conjugate.  To be pinned by a hand-computed VERIFY-AUTODIFF check and written
  into the design doc either way.

## Starting point: probes (put_temp_files_here/224/probe/, 2026-12-15)
A templated `(def-struct complex (real T) (imag T))` with `(gen-complex float)`:

| probe | forward | `--differentiate` |
|---|---|---|
| p2: `(vector (complex float))`, `(~ zs i)` | compiles | refused: "no differentiable parameters (all inputs have non-float types)" |
| p1: `(soa-vector (complex float))`, `(real~ zs i)` | **no `REAL~` overload** for `SOA-VECTOR_COMPLEX_FLOAT_...` | Lisp type error: `(COMPLEX FLOAT)` is not a SYMBOL |

None of the three is specific to complex.  Endeavours 222 and 223 were built and tested on plain
structs, and templated structs don't make it through either of them:
- a soa-vector's member accessors aren't generated for a template instance;
- A|D doesn't see a `(complex float)` element as float-bearing;
- somewhere the struct name is assumed to be a symbol.

## Step 1 -- the gaps, and the specs that pin them (2026-12-15)
More probes (p3-p8, plain `cpl` vs templated `complex`) split the failures:

| gap | where | template-only? | evidence |
|---|---|---|---|
| **G1** | a soa-vector of a template instance has no member accessors (read AND write); `--differentiate` dies with a Lisp type error, `(COMPLEX FLOAT)` is not a SYMBOL | yes (plain: 222 / 223) | p1, p5 |
| **G2** | a template instance passed by value: "no differentiable parameters" | yes (plain: 103/02) | p4 |
| **G3** | a vector or tensor of ANY struct: "no differentiable parameters" | **no** -- general | p2, p3, p7 |
| **G4** | the L0 host generator writes `/* TODO: (COMPLEX FLOAT) */` for a template instance's element type | yes (plain: `cpl*`) | 04 / 05 hoist |
| **G5** | the L0 host generator cannot fill a vector of ANY struct: `zs_host[_i] = (cpl)_i` (clang: no conversion from size_t to cpl).  Also seen: `zs BYTE_SIZE = 16` for four 8-byte elements -- to check | **no** -- general | p3 .cpp |

A cell of a struct differentiates, plain and templated (p6, p8; the backwards have the
`(z c c_GRAD &out z_GRAD)` shape) -- not checked on metal: the runner has no cell-of-struct key.

| spec | covers | normal pass | --differentiate |
|---|---|---|---|
| 01-soa-input-metal | G1 read; VAD `soa=` | FAIL: no `REAL~` overload | FAIL: same |
| 02-soa-output-metal | G1 write; VAD `output-soa=` | FAIL: `REAL~` expects 1 argument | FAIL: same |
| 03-by-value-metal | G2; VAD `struct=` | PASS (forward compiles) | FAIL: no differentiable parameters |
| 04-vector-aos-metal | G3, G4, G5 | FAIL: hoist (G4) | FAIL: no differentiable parameters |
| 05-tensor-aos-metal | G3, G4, G5 | FAIL: hoist (G4) | FAIL: no differentiable parameters |
| 06-soa-double-metal | G1 with `(complex double)`; VAD `output-elem=double` | FAIL: no `REAL~` overload | FAIL: same |

- 04 / 05 expect the host to fill element i with every member = i (the soa-vector fill
  convention) -- a G5 decision, written into the specs as an assumption.
- 04 / 05 have no VERIFY-AUTODIFF line: the runner has no key for a vector / tensor of structs.
  Adding one is part of G3; until then, compiling under `--differentiate` proves nothing.
- `tests/ci-stop.txt` stays at 223 while these are red.  To run them locally, set it to
  `224-complex` for the run and restore it (the runner has no flag for this).
- Probes: put_temp_files_here/224/probe/; run logs: put_temp_files_here/224/run1.log, run1-d.log.

`tests/ci-stop.txt` is now `224-complex` (Chris, 2026-12-15: our own branch, so no interference
with main).

### G1 and G2: one root, tested (2026-12-15)
Scripts: put_temp_files_here/224/g1-probe2.lisp, g2-probe.lisp (run through run-probe.lisp; the
inspection runs from an exit hook, because compile-files exits on a compile error).

- **Theory 1, REFUTED: the unmangling is wrong.**  It is right.  BUG 186's token table turns
  `SOA-VECTOR_COMPLEX_FLOAT_GLOBAL_COMPACT` back into `(soa-vector (complex float) :global :compact)`,
  and `%soa-vector-parts` returns S = the LIST `(COMPLEX FLOAT)`.
- **Theory 2, CONFIRMED: a template instance is registered under its mangled name, and the
  lookups are given the list.**

  | call | result |
  |---|---|
  | `(mangle-template-struct-name 'complex '(float))` | `COMPLEX_FLOAT` |
  | `(find-struct-definition-by-name 'COMPLEX_FLOAT)` | found |
  | `(find-struct-definition-by-name '(complex float))` | nil |
  | `(%soa-find-member 'COMPLEX_FLOAT 'real)` | `(REAL FLOAT)` |
  | `(%soa-find-member '(complex float) 'real)` | nil -> G1's "no REAL~ overload" |
  | `(%crisp-struct-type-p 'COMPLEX_FLOAT)` | T |
  | `(%crisp-struct-type-p '(complex float))` | nil -> G2 (it takes the head, COMPLEX, which is not a type) |

- G1 under `--differentiate` is the same root: `%223-soa-vector-adjoint-type` gets S =
  `(COMPLEX FLOAT)` and names the shadow struct from a symbol (frame 0 of the backtrace).
- Not an ordering problem: with `(gen-complex float)` at top level (p9) the forward compiles and
  G2 is unchanged.  But note that the backward signature is built in the signatures pass,
  before a `gen-` INSIDE a kernel body runs -- the shadow `COMPLEX_FLOAT_ADJ` may need minting
  on demand (to check once the names resolve).
- G4 (host) is probably the same root on the hoist side -- not yet tested.

### The resolver (overlay, 2026-12-15) -- option (1), Chris agreed
`%224-struct-instance-symbol`: a symbol is returned unchanged; a template instance list
`(complex float)` returns its mangled instance symbol `COMPLEX_FLOAT` IF that instance is registered
in `*crisp-structs*`, else NIL.  It is pure: it rebuilds the name with
`%224-instance-mangled-string` (the same format as `mangle-template-struct-name`) and uses
`find-symbol`, so a lookup records no BUG 186 tokens and interns nothing.  It never instantiates.

Called from (whole-function overlays): `find-struct-definition-by-name` (a list used to return NIL
at once), `%crisp-struct-type-p` (looked up the head, the template), and
`%223-soa-vector-adjoint-type` (named the shadow from S, now `COMPLEX_FLOAT_ADJ`; an unregistered
element is refused by name instead of crashing).
Corpus for the A/B: put_temp_files_here/224/corpus/ (corpus.py, hoistcorpus.py, compare.py,
copied from 223-fold and re-pointed).

**Result (build r1; run2.log, run2-d.log):**
- Normal pass 3/6 -> **01, 03, 06 PASS, 01 and 06 on L0 metal** (forward G1 fixed, read side).
  02 still fails: the soa member WRITE, `(set! (real~ zs i) ..)`: "Struct accessor REAL~ expects
  exactly 1 argument".  04 / 05 fail at the host (G4 / G5), as expected.
- A soa-vector of `(complex float)` now compiles forward with NO `gen-` at all (p5): naming the
  instance in the signature instantiates it during analysis.
- `--differentiate` 0/6, two new causes:
  - **O1, ordering (as feared above).**  01 / 02 / 06: "The soa-vector element (COMPLEX FLOAT) is not
    a registered struct instance".  The backward kernel's signature is built in the signatures
    pass, BEFORE analysis instantiates the struct -- whether by a `gen-` in the kernel body or by
    use in the signature.  BUG 190's class.  A top-level `(gen-complex float)` registers it in time.
  - **O2, the struct-by-value path takes the head.**  p9 (top-level gen) now gets past G2's
    refusal, then "Malformed let binding: (NIL 0.0)": the struct branch of
    `%expand-record-kernel-inputs` names the shadow from `(first t-spec)` = COMPLEX ->
    `COMPLEX_ADJ`, and the field adjoints come out NIL.  The same `(if (consp t) (first t) t)`
    idiom appears 13 times in autodiff.lisp / macros.lisp (some are for records, some for structs).
- Cosmetic: the new refusal prints "(gen-complex ...).." -- the message's own full stop plus the
  printer's.  Drop the message's.
- **Corpus, before vs after the resolver: 2549 IR jobs, 0 changed; 305 CUDA hoist jobs, 0 changed.**
  File-set differences: 224/01 and 224/06 now produce their .ll (expected); 175/43's after run hit
  "Error opening ...\Temp\tmp*.tmp: Access is denied" in llc (environment) -- rerun alone, its PTX
  is byte-identical to before.

### BUG 193 (general, 222): a soa member write needs an xyzw-like member name
02's write failure is not the template.  A plain `(def-struct cpl (real float) (imag float))` fails
the same way (p10).  set!'s dispatch takes the assignable-lvalue route only when the accessor is in
`*expression-analyzers*`; `X~` and `W~` are there as the small-vector COMPONENT accessors
(`analyze-dvec-component-ref`), so every 222 / 223 write spec (members x and w) worked by
coincidence.  `REAL~` falls to the plain-struct setter.  Tested: w-probe.lisp prints
`REAL~ -> NIL`, `X~ -> ANALYZE-DVEC-COMPONENT-REF`.  Logged in plan/bugs.md.

### The fixes, as recommended (build r3, 2026-12-15) -- Chris agreed; order his to pick
- **BUG 193:** set!'s `%analyze-set!-call-accessor` gets a sub-case 2b' between 2b and 2c: a
  target `(m~ sv i)`, SV a soa-vector with member M, is analyzed in `:write` mode through
  `%222-soa-member-access` (`%224-soa-member-set-target`) -- the route reads already take -- and
  stored like any aref (boundary and element-type checks included).  After 2b, so `x~` / `w~`
  keep their old route.  p10 and 02 compile; 02's IR stores `a*b` and `a+2b` into the two member
  views; **02 PASSES on L0 metal** (`zs.real 0 1 4 9`, `zs.imag 0 3 6 9`).
- **O1 (2a, on demand) + O2 (3a, one canonicalization)**, both at the A|D entry: a wrapper on
  `%generate-backward-kernel-ast` maps `%224-canonicalize-instance-types` over the signature types.
  Each def-struct template instance (`%224-struct-template-p`: a template whose body is a
  `def-struct`) is instantiated if needed (`%224-ensure-struct-instance`, via
  `valid-parameterized-type-p`, as analysis does), given its shadow (`%224-ensure-shadow-struct`:
  the `def-struct S_ADJ` built from the registered members by `%generate-shadow-def-struct-form`,
  compiled as template instantiation compiles), and replaced by its instance symbol.  Records
  (tensor, cell, soa-vector) stay lists; their arguments are walked.  2a hit no problem, so no
  `gen-` is required.
- **`--differentiate`, on L0 metal (VERIFY-AUTODIFF): 01, 02, 03, 06 PASS** with exact analytical
  gradients: 01 6.0 / 5.0, 02 3.5 / 5.0, 03 4.0 / 3.0, 06 2.5 / 3.0.  06's tolerance was 1e-6 and
  its finite difference carries ~2e-4 of single-precision noise, so it is now 1e-3 (the other
  double VAD specs use 1e-2).  p5 (no gen) and p9 (top-level gen) compile under --differentiate.
- **Corpus, pre-224 baseline vs r3: 2549 IR jobs (forward and --differentiate), 0 changed**; file-set
  differences only 224/01, 02, 03, 06 (now produce .ll / _grad.ll).  **305 CUDA hoist jobs, 0
  changed.**  Suites: unit 392/392, negative 526/526, E2E 1931/1933 (only 224/04, 05).
- Still open in step 1: G3 (vector / tensor of structs under A|D, plus a runner key), G4 / G5
  (the host for an AoS vector / tensor) -- 04 and 05.

## The night of 2026-12-15/16 -- Chris away, "finish the endeavour"; decisions made and logged here
Each **DECISION** below is mine, for review.  Everything is in overlays/crisp-compiler-overlay.lisp
(appended, each block headed with the src file it belongs to), plus the src edits listed.

### Step 1 finished: a vector / tensor of structs (G3, G4, G5)
- **G4/G5 (host), src/hoist edits** (the hoist overlay hook is broken -- memory): a template
  instance (COMPLEX FLOAT) names its host struct complex_float (crisp-type-to-cpp-type,
  struct-type-p, %struct-base-type, a struct member of instance type); a vector of structs is
  sized from its members (%elem-type-bytes / %hoist-elem-type-bytes via %hoist-struct-layout:
  BYTE_SIZE 32, was 16).  **DECISION: the fill.**  The host struct gets `T() = default;` and
  `explicit T(size_t v)` setting every member to v, so every existing `(T)_i` fill site works
  unchanged; only for "fillable" structs (arithmetic scalars, arrays of them, nested fillable
  structs; not 16-bit floats, BUG 192).  Trivially copyable still.  Hoist corpus: the only
  changes in 26 files are these constructor lines (138 lines, script-checked).
- **(m~ v i) on a vector of structs** (forward): member m of element i, spelled as on a
  soa-vector; (m~ v) is the member's field view, a :strided (vector F) over the same storage
  (offset off(m)/size(F), stride sizeof(S)/size(F)).  So `(real~ zs i)` reads, is a set! place,
  and is an ATOMIC place (a complex scatter-add is two float atomics).  Rank 1 only; a rank-N
  tensor is refused with a message (read the element instead).  Specs 07, 08 (metal: exact).
- **G3 (A|D of a vector / tensor of structs)**: as 223 did soa-vectors -- the gradient is a
  vector of S_ADJ; (m~ (~ av i)) and element copies used only as (m~ z) become (m~ av i), whose
  adjoint is (atomic-add! (m~ av_GRAD i) adj).  Runner: `aos=` / `output-aos=` (aliases of soa= /
  output-soa=; the compiler's new metacrisp :aos-layout tells them apart).  04, 05, 07, 08 pass
  VERIFY-AUTODIFF on L0 with exact analytical gradients.
- **Refusals (no silent wrong gradients).**  A whole struct element left over after scalarizing
  (below) is refused, as is a cell of a struct -- which "differentiated" before to a WRONG
  gradient (BUG 194, read in the IR of 052/19: x and y adjoints summed into A_GRAD.x).
  **DECISION:** 052/19, 052/21 (compile-only checks) and 031/13 now expect the refusal; nothing
  is refused in a kernel with no inputs (031/15).  errors/01, errors/02.
- BUG 195 (a handle type first met in a backward marshall had no IR: L0 MODULE_UNLINKED) -- worked
  around where the AoS gradient type is made.  BUG 196 (an instance named only as a vector's
  element was never instantiated) -- fixed: kernel and function signatures instantiate the
  instances they name.

### Step 2: complex is built in
- **DECISION: src/prelude/complex.crisp, registered at every initialize-compiler, templates only.**
  A template compiles nothing until used, so a kernel without complex is byte-identical (the IR
  corpus checks this).  The file is read when the system LOADS (the exe carries it; an edit is
  seen by the next build, no stale fasl).  It is ordinary Crisp: it could be passed as a library
  instead.  User code that defines its own `complex` template now collides -- the 224 specs
  dropped their local definitions.
- Contents: (complex T), make-complex, real~ / imag~, conjugate, magnitude, magnitude-squared,
  phase.  No `type-is` constraint (templates have none): (complex int) instantiates; documented.
- **DECISION: (abs z) is |z|** (numpy, C++ std::abs), via complex-abs.

### Step 3: operators (D2, option B)
- **DECISION: the naming convention.**  An operator / math function with a struct operand of
  family S calls S-add S-sub S-mul S-div S-neg (unary -), S-exp S-log S-sqrt S-sin S-cos S-abs;
  a real on the right / left is S-<op>-scalar / S-scalar-<op>.  Named functions, not
  `(def-function + ..)`: + - * / exp log sin cos are CL symbols, a template of one would define
  GEN-+ in COMMON-LISP (package lock), and 202's refusal stays as it is.  Any user struct gets
  operators the same way (dual-add, dual-mul ...).  A missing function is a clear error naming it.
- **DECISION: dispatch after failure.**  The operator's own analyzer runs first and the struct
  dispatch only when it signals (it always does for a struct operand) -- analyzing operands up
  front doubled the work at every nesting level.  Zero cost for primitive arithmetic.
- complex-div is the textbook formula, not Smith's (overflow beyond sqrt(max float)); noted.

### Step 4: transcendentals
exp, log, sqrt, sin, cos (principal branches, as C99 / numpy), as prelude functions.  Two pre-existing
codegen bugs surfaced and were fixed: unary math (sin cos exp log log2 tan asin acos atan) and binary
(pow atan2) codegen looked the operand type up with EQ, and an accessor CALL's type is the list
(FLOAT) -- "NIL is not of type CRISP-TYPE" for (exp (real~ z)) anywhere (BUG 198).

### A|D of complex VALUES (D5)
- **DECISION: scalarize, don't teach the walk structs.**  In the backward pass only
  (%224-scalarize-struct-values, at the A|D entry), every struct-valued local is split into one
  scalar per member, and every TEMPLATE function or struct operator that takes or returns a struct
  is inlined (no recursion in Crisp, so it ends).  What is left is scalars and member accesses the
  walk already differentiates.  A struct passed to a PLAIN def-function cannot be inlined (its body
  is not kept): left alone, refused if it is a whole element (errors/01).  A struct parameter by
  value passed to a plain function now gets its gradient (it got ZERO: the companion returned one
  delta per member, and one went to a scalar nothing read -- fixed in %emit-sub-fn-backward).
- Convention: d/d re and d/d im separately (the struct-of-two-reals gradient); for a real loss that
  is PyTorch's (|z|^2 gives 2z), conjugate of JAX's.  Pinned by 09-19's VERIFY-AUTODIFF values.
- BUG 197 (found here, general): unary (- a) differentiated with the WRONG SIGN (the rule read it
  as binary with b = NIL).  Fixed; spec 12.

### Results (build r12)
- **On metal (L0, BMG), forward: 224/01-22 all pass**; transcendental expectations were computed
  independently (Python cmath, C++ %g formatting), not read off a run.
- **VERIFY-AUTODIFF on L0: every 224 gradient spec passes with the analytical value equal to the
  hand / cmath value** -- conjugate 16/4, magnitude 0.768221/0.640184, phase -0.163934/0.196721,
  unary minus -3, operators 12/2, division -6/2, exp 3.68873/1.08230, log 0.4/1.2, sqrt
  0.351578/0.568864, sin 0.170772/1.047745, cos -1.230414/-0.667316, struct arg 6/3, plus the
  container specs 01-08.  errors/01, errors/02 refuse as written; their positive controls pass.
- **Corpus vs the pre-224 baseline (2549 IR + 305 CUDA-hoist jobs):** IR changes are (a) constructor
  wrapper DEFINITIONS added where the module only declared them (009/07, 009/09, 009/11, 010/10,
  010/13, 010/15, 015, 035/31, 060/12, 060/13, 064) -- BUG 199, those modules called an undefined
  function; (b) an unused companion mf_decode_code_grad added in nine 206 -ad jobs, kernels
  byte-identical -- CORRECTED 2026-12-16: not the operator dispatch (an A/B with dispatch off
  still has it, and no operator fails into the dispatch wrapper in 206/09).  A bisect reverting
  one 224 change at a time pins it on the BUG 197 fix: mf-decode-code ends (- mag) on the sign
  bit, the old unary-minus rule minted a phantom nil_adj, and the companion was dropped; now it is
  valid and defined, uncalled because its argument is a uchar code.  Dead code, accepted; (c) 064 gains an unused POINT_INT_ADJ shadow; (d) the refusals 031/13,
  052/19, 052/21.  182/04 -ad failed in the corpus run with an llc temp-file error and is identical
  rerun alone (the known Windows flake).  Hoist: the T(size_t) constructor lines only.
- Suites (build r12): unit 392/392, negative 528/528, E2E 1949/1949.  Then 21 (dual numbers) and 22
  (abs) were added: 21's FORWARD host run printed garbage -- the hoisted constructor's parameter was
  named `v`, and dual has a member `v` (`v = (float)v` assigned the parameter).  Renamed
  `crisp_fill_` (build r13); 224 24/24, 029-hoist-l0 14/14, 056 12/12 rerun on L0; both specs' VAD
  pass (dual 11/6, abs 0.768221/0.640184).  The CUDA host for 09 and 21 compiles with nvcc 12.8
  (docker nvidia/cuda:12.8.1-devel).  No pod rented: nothing here is NVIDIA-specific beyond what
  the PTX corpus already covers.

### Not done (step 5, and limits)
- **DECISION: step 5 (16-bit complex, widening) deferred** -- blocked on BUG 192 (the host struct
  for 16-bit members), as planned.  Step 6 (host interop): the host struct IS interleaved
  {real, imag}, layout-compatible with std::complex / cuFloatComplex; nothing more done.
- A cell of a struct under A|D (BUG 194), a rank-N tensor's (m~ t i j), a struct-returning PLAIN
  def-function under A|D -- refused with messages.

## 2026-12-16 -- the review follow-ups (Chris back; order agreed: #1 dispatch, #4 is it free, #2 DoD, #3 docs)

- **#1, dispatch failure-first vs check-first: NO CHANGE.**  The case for flipping was the dead
  mf_decode_code_grad; it is not the dispatch (see the corrected corpus note above -- BUG 197's fix).
  No operator fails into the wrapper in 206/09.  Check-first would analyze operands twice per level
  (exponential in nesting depth) for no measured gain.
- **#4, is complex free?**  Three PTX kernels (put_temp_files_here/224/free/): A `(* z w)` on
  (vector (complex float)), B the same by hand with real~/imag~ member accessors, C interleaved
  (vector float).  Findings:
  1. **BUG 201 (pre-existing, Jan 2026):** on PTX a struct-returning function is never defined, so A
     -- and every 224 operator / math spec -- is unloadable PTX (ptxas: unresolved extern).  With the
     skip removed (probe noskip.lisp) A's entry is 29 instructions, complex-mul inlined: identical
     to C's but for C's ld.global.nc.  SPIR-V never had the skip: O3 inlines complex-mul to 4 loads,
     4 fmul, fsub, fadd, 2 stores.  So the language is free; the PTX skip is the cost.
  2. **AoS member accessors cost index math:** B's entry is 46 instructions -- 3 extra 64-bit
     multiplies and 9 handle loads (vs 3): (m~ v i) goes through the strided member view, whose
     stride comes from the kernel's runtime handle fields, so O3 cannot fold it.  `(~ v i)` then a
     member is free.  FIXED (overlay, build r15): a :compact handle's offset and stride are ignored
     by ~ (ideal_001, alignment), so a :compact vector's member view gets LITERAL offset
     off(m)/size(F) and stride sizeof(S)/size(F) (%224-aos-align, %224-aos-member-view-form's new
     ALIGN argument); :compact-offset keeps the runtime offset with a literal stride; :strided is
     unchanged.  B is now 29 instructions, the same mix as A and C.  r15: unit 392/392, negative
     528/528, E2E 1951/1951, 224 --differentiate 24/24 (VERIFY-AUTODIFF on L0, e.g. 04 6.0, 07
     12.0); IR corpus vs r14: only 224 jobs changed (the forward (m~ v i) kernels and every 224
     backward, which scatters through (m~ av_GRAD i)); 105/12 hit the llc temp-file flake, clean
     alone.  All 22 224 PTX modules pass ptxas sm_90a.  Not re-run on NVIDIA metal: the change is in
     the Crisp-level view form, common to both backends, and L0 metal passes.
  3. **No ld.global.nc for a vector of structs:** C's float inputs get the read-only cache path; A's
     struct inputs do not.  Not investigated.
- **BUG 201 FIXED (overlay, build r14):** the PTX skip removed (records too -- 010/05 checked).
  r14: unit 392/392, negative 528/528, E2E 1951/1951 (a first E2E run, alongside the corpus,
  segfaulted SBCL in 126/09; 126 alone 22/22, no GPU reset logged, full rerun alone clean); IR corpus
  vs r12: no output changed.  ON METAL (pod, RTX
  A4000, ~2 min, about $0.01): the CUDA hoist of every 224 spec, 22/22 HOIST-EXPECT -- the first time
  complex has run on NVIDIA.  Batch: put_temp_files_here/224/metal/ (build.sh, run-batch.sh,
  on-pod.sh).  The 224 transcendental specs now need libdevice on PTX (as any exp/sin kernel does).

- **#3 docs (2026-12-16):** ideal_001 FFT chapter (still 📝): `(complex-type T)` -> `(complex T)`,
  keyword `make-complex`, the CT template parameter with the non-existent `is-complex?` -> `(complex T)`
  (the rest of that chapter -- def-grid-function, loop-vector-stride -- predates the language and is
  left for its own endeavour).  Complex Numbers / Arithmetic: the cost (none, measured) and the naming
  rule (hyphens fine, `-scalar` clash).  writing-crisp.md section 17: same, plus libdevice for
  `exp log sin cos phase` on PTX.  **DECISION: 222/06, 08, 12 skip reasons unchanged** -- tried under
  --differentiate, each is refused with exactly "has no '&out' parameter and is not differentiable":
  the structural form, accurate.

- **#2 definition of done (2026-12-16):**
  - Unit test: tests/spec/224-complex/complex-pieces.unit.lisp (32 checks, 6 tests: prelude
    registered, operator names incl. hyphens, AoS layout float/double, :compact member view literal,
    BUG 201 PTX defines struct-returning functions, same on SPIR-V).  Picked up by run-specs
    --only-unit-tests (CI's unit step), like 222's.  NEGATIVE CONTROL: with src's
    generate-function-prototype (the skip) restored, exactly the two PTX checks fail.
  - E2E specs 01-22 + errors/01-02; ci-stop.txt already 224-complex, and ci.yml /
    run-all-tests.bat run every dir up to it in all phases -- nothing to add.
  - Local runs (Chris 2026-12-16: no full E2E locally; filter to 222-224; CI runs the rest):
    r15 had unit 392/392, negative 528/528, E2E 1951/1951, 224 --differentiate 24/24, and no
    compiler change since.  --debug / --single-pass: left to CI.
  - Docs: ideal_001 ✅ emojis (Complex Numbers), chapters regenerated, status CSV regenerated
    (80.9% implemented); defmacro-utils.md: no new crisp-language exports, nothing to add.
  - reference.md / call graph / globals / specials: regenerate AFTER the fold (they read src).
  - On metal: L0 (BMG) every spec + VERIFY-AUTODIFF; CUDA via one pod (RTX A4000) 22/22.
  - Benchmarks: none -- the cost check (#4) is the measurement: (* z w) = hand-written floats.

- **FOLD (2026-12-16):** overlays/crisp-compiler-overlay.lisp emptied into src/ by script
  (put_temp_files_here/224-fold/: inventory.py, plan.py, fold.py, empty_overlay.py; backups in pre-fold/).
  108 forms, 99 live, LIVE copies by offset: 22 defuns replaced in place; 56 new forms appended per file;
  %generate-backward-kernel-ast = the 224 wrapper over %generate-backward-kernel-ast-base;
  register-function-signature and %validate-kernel-parameters begin with the BUG 196 pre-step;
  def-unary-/def-binary-math-codegen look the type up by name (the %224- macro copies dropped);
  *224-backward-inputs*' defvar in macros.lisp (bound there; macros.lisp loads before autodiff.lisp).
  The overlay was emptied in the SAME step (not last): with it still loading, its *224-orig-* captures
  would have wrapped the folded src wrappers a second time.  Proof instead: the IR corpus, 2581 jobs,
  byte-identical to r15 (105/12 flaked in r15; identical to r14).  Unit 392/392, negative 528/528, E2E
  222 23/23, 223 16/16, 224 24/24, 224 --differentiate 24/24.  The folded build showed one style warning
  the overlay load hid: %224-try-struct-operator passed FORMAT 5 args for 4 (name twice) -- removed.
  Then reference.md, call_graph.md, globals matrices and specials.lisp regenerated (the specials tail
  intact; 8 new 224 specials); rebuilt, 224 24/24.

## Steps
1. **Templated structs in soa-vector and A|D** (general; specs with `complex` itself as the struct).
   Forward and `--differentiate`, vector / soa-vector / tensor / cell, on metal.
2. **The built-in `complex`**: the struct, `make-complex`, `real~` / `imag~`, `conjugate`,
   `magnitude`, `phase`, the prelude file and how it is loaded.  Named functions only, no operators
   yet.
3. **Operators (D2).**  Struct-operand dispatch for `+ - * /`, then the complex overloads, including
   scalar x complex.  A|D through the sub-function path.
4. **Transcendentals**: `exp`, `log`, `sqrt`, `sin`, `cos`, ... as `def-function`s.  Branch cuts
   (`log`, `sqrt`, `phase` = atan2) need care, under A|D too.
5. **Widening and 16-bit (D3, D4.3)**, after BUG 192.
6. **Host interop**: the hoisted host struct, layout-compatible with `cuFloatComplex` /
   `std::complex<float>` (interleaved); the planar soa-vector form.

Each step: on-metal specs (`TEST-HOIST[L0]`, `HOIST-EXPECT`) and `VERIFY-AUTODIFF` checks.

## Open questions
- Where the prelude file lives, and how it is loaded (always, or on first mention of `complex`).
- Does `(complex float)` get 8-byte alignment, so an element loads as one 64-bit access like `float2`?
- Chapter 34 tidy-ups: it spells the type `(complex-type double)`, but a templated struct is
  `(complex double)`; the FFT chapter calls `make-complex` positionally; `is-complex?` does not exist.
- `abs` on a complex: an alias for `magnitude`, or refused?


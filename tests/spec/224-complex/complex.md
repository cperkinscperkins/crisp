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


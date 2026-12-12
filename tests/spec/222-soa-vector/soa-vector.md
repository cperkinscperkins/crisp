# MORNING REVIEW (2026-12-12) -- steps 4-8 done and on metal; 9 deferred.  Read "OVERNIGHT DECISIONS".
Items most worth your eye: D7 (property-named members rejected), D9 (soa member access beats a user
x~ on that soa type), D11 (layout plan in the .metacrisp + generated C++ lambda), D12 (A|D deferred),
D15 (scratch soa is ulong-backed, compile-time length).  Bugs found: the silent hoist skip (BUG 184,
open) and the eval'd-template accessors left uncompiled (BUG 185, fixed).

In this endeavor I hope to realize the majority of the soa-vector specification.

If we search for "soa-vector" in the ideal_001.md design doc, we'll find it mentioned in dozens of places. So there are definitely details we need to exhume and double check from lots of different places.  But the main definition is between lines 2230 and 2385. I'm pasting it below for completeness. There are a few ommissions we'll need to fix (like :compact-offset isn't mentioned in every place it should be, etc.).  I've also pasted some of the struct reference ( lines 1110 to 1184 ) because they bear on soa-vector as well. 

The design document makes no mention of any soa-matrix, or soa-tensor N. Those are planned for after 1.0. We don't have an API for them, but I think it should be a fairly obvious extension of the current one. 

Below is a list of things we'll need to implement. It's big. Maybe too much for one endeavor?

- [ ] soa-vector type declarations
- [ ] getter and setters
- [ ] make-soa-vector
- [ ] make-scratch-soa-vector
- [ ] templating
- [ ] property functions ( length~ etc)
- [ ] with-struct-accessors
- [ ] reinterprtation (endeavor 078)
- [ ] view manipulation ( 079 )
- [ ] auto differentiation
- [ ] SoA AoS conversion
- [ ] hoisting
- [ ] stride macros.


# DECISIONS (agreed 2026-12-10)

## D1. Representation: a builtin `def-record`, beside `storage` / `cell` / `tensor`
Registered in `register-builtins` (src/compiler.lisp), templated over the struct, address space and align:

```
(with-template-type ((S T) (Addr address-space :global) (Aln align :compact))
  (def-record soa-vector
    (parent  (storage Addr))
    (offset  ulong)      ; BYTES: where the soa block starts in parent
    (start   ulong)      ; ELEMENTS: first element of a subview within the field arrays
    (length  ulong)      ; element count of this view
    (pitch   ulong)      ; element count the field arrays are laid out for (spacing between arrays)
    (stride  ulong)      ; ELEMENTS between consecutive elements of this view
    (element-type  type-spec     :c-t S)
    (address-space address-space :c-t Addr)
    (align         align         :c-t Aln)))
```

Two offsets are needed and cannot be merged: a subview moved by `e` elements moves
field `k` by `e*size_k` bytes, which no single byte offset expresses.

Align rules:
- `:compact`        : offset = 0, start = 0, pitch = length, stride = 1. All known at compile time; only `length` is read.
- `:compact-offset` : stride = 1; offset, start and pitch are dynamic.
- `:strided`        : everything is dynamic.

`make-soa-vector` with a non-zero `:offset` produces a `:compact-offset` view.

Layout. The base is 16-byte aligned. For field `k` (in declaration order):
```
fieldstart_0 = 0
fieldstart_k = align_up(fieldstart_{k-1} + pitch*size_{k-1}, align_k)
addr(k, i)   = parent.address + offset + fieldstart_k + (start + i*stride)*size_k
```

## D2. `(x~ sv)` returns a `:compact-offset` vector (design doc change)
- `:compact` / `:compact-offset` sv  ->  `:compact-offset` vector; `:strided` sv  ->  `:strided` vector.
- The vector's parent is the soa-vector's parent (identity preserved). Its offset (in elements) is
  `(offset + fieldstart_k)/size_k + start`, its stride is `stride` and its length is `length`.
- Requires `offset + fieldstart_k` to be divisible by `size_k`. True for scalars and power-of-two small vectors.
  VERIFY: the size of 3-component small vectors (`float3`) is 16 bytes, not 12.
- Cost: one read and add of the offset per access (or hoisted out of the loop). Every thread uses the
  same offset, so coalescing is unaffected.
- Consequence: `x-vec` does not satisfy a parameter declared `(vector T :compact ...)`.

## D3. Lowering: field access becomes vector access (reuse, not a second lowering)
`(x~ sv i)`  ->  `(~ (x~ sv) i)` in analysis. Get, `set!`, atomics, the per-align fast paths
and A|D all go through the existing vector code. No new semantic node and no new codegen.
A user overload `(def-function x~ (sv idx) ...)` takes precedence over the rewrite.

## D4. `make-soa-vector` matches 078's `make-vector`
`(make-soa-vector <source> <struct-type> &key length offset)`
- **`:offset` is in BYTES.** This deliberately differs from `make-vector`, whose `:offset` is in elements. Document it loudly.
- `:offset` must be 16-byte aligned: checked at compile time when it is constant, otherwise under `--runtime-checks`.
- `:length` is required at first. Computing it automatically has to account for inter-array padding, so it is deferred.
- The doc's `(make-soa-vector point :address-space :local :align :compact :length 20)` example
  becomes a `make-scratch-soa-vector` call.

## D5. `bytes~` vs `footprint~`
- `bytes~` keeps the tensor meaning: the size of one element. For soa-vector that is `sizeof(S)`.
- NEW `footprint~` for tensor AND soa-vector: **the bytes needed to hold a compact copy of this view**.
  - tensor: `length * sizeof(To)`
  - soa-vector: the compact layout above with pitch = length (padded sum of the field arrays).
  - The hoisting code uses the same formula to size its allocations. Write it once.

## D6. Member rules: the struct limits
Members may be scalars and small vectors only. No `bool` (219), no nested structs, no views.
Branded members: REJECTED with a clear error for now. Revisit after 1.0; allowing them later breaks nothing.

## Property names
`parent~ offset~ start~ length~ pitch~ stride~ align~ address-space~ element-type~ bytes~ footprint~`

## Step 1 details (2026-12-11)
- Canonical form: `(soa-vector S addr align)`, positional in the def-record's template order.
  Like vector, `:address-space` and `:align` have no default. `:direction` is accepted and dropped (220).
  No `:length` key (vector has none either; the design doc's `(soa-vector point :length 4)` is a doc fix).
  No `:cache` key for now.
- Member allow-list: the scalar numeric types and the `:device-vector` entries in `*crisp-types*`.
  Everything else is rejected: bool, structs, arrays, brands, enums, pointers. Enums could be allowed later if wanted.
- Error messages (the specs match these substrings):
  - element: `soa-vector element type must be a def-struct: <S> is <a scalar | a def-record | ...>`
  - member:  `soa-vector of <S>: member <m> has type <T>. soa-vector members must be scalars or small vectors (float4 etc.)`
  - bool:    the member message + ` A bool member is not supported; use an int holding 0 / 1.`
  - brand:   `soa-vector of <S>: member <m> is branded (<B>). Branded members are not supported in a soa-vector yet.`
- Layout helper: `(%soa-field-layout struct-name pitch)` => `(values field-starts footprint)` in bytes.
  Used by `footprint~`, the `(x~ sv)` view and the hoisting code: one formula, one place.
- FINDING: the type registry records `float3` as 96 bits (registry.lisp, `:size (* elem-bits width)`), but
  LLVM's alloc size for `<3 x float>` is 16 bytes, and view indexing strides by `llvm-size-of`.
  The soa layout uses the LLVM alloc size (16). VERIFY in step 5 that the hoist's C typedef for float3 agrees.
- About 15 sites test for a storage handle by a list of base names ("CELL" "VECTOR" "MATRIX" "TENSOR"):
  types/validation, macros, environment, codegen/abi, analysis/core, analysis/structs, metadata-val.
  soa-vector joins the generic ones; the tensor-specific ones are untouched.

Step 1 specs:
- `soa-vector-types.unit.lisp`: canonical form, malformed specs, element/member rules, field layout.
  NOT yet in tests/run-ci.lisp; add it when step 1 is done.
- `errors/01..06`: scalar element, record element, bool / nested struct / array / branded member.
  The positive controls (described in each header) need step 2 (soa-vector kernel parameter) to compile.

## Step 1 status (2026-12-11)
Implemented in overlays/crisp-compiler-overlay.lisp (section "ENDEAVOUR 222"), plus src/package.lisp
patched directly (soa-vector exported from crisp.compiler, imported + exported by crisp-language).
- New: `%soa-type-entry`, `%soa-classify-member`, `%soa-runtime-members`, `%check-soa-vector-members`,
  `%check-soa-vector-element`, `%expand-soa-vector-type-specifier` (types/validation);
  `%soa-member-size-align`, `%soa-field-layout` (structs); `%222-register-soa-vector-record` (compiler).
- Replaced: `expand-storage-handle-type-specifier` (SOA-VECTOR head + dispatch).
- Wrapper (overlay only): `register-builtins` calls `%222-register-soa-vector-record`. FOLD: call it
  inside register-builtins after TENSOR's bytes~, and drop the wrapper + `*222-orig-register-builtins*`.
- The two `%check-soa-vector-*` functions appear twice in the overlay; the LAST copy is live.

Results:
- Unit: 18 / 20. The 2 failures are the `particle` tests, blocked by the struct gap below.
- errors/01..06: each fails with its CHECK-FAIL message (compiled by hand; 222 is past ci-stop).
- Missing `:align` -> `(soa-vector S addr NIL)` (incomplete, like vector). A template parameter element passes through.

FINDING (predates 222): **a def-struct cannot have a small-vector member.** `get-native-size` and
`get-native-base-alignment` (structs.lisp) have no device-vector case, so registration defers and then
fails: "Could not resolve all struct definitions ... (PARTICLE PARTICLE)". The design doc allows small
vectors in structs. Records fail the same way.
DECIDED 2026-12-11: logged as **BUG 183** (plan/bugs.md, with open questions to understand first) and
deferred. The two unit tests are skipped via the parent test's `:skip` (unit: 19 pass, 2 skipped).
Until 183 is fixed, soa-vector specs use scalar members only.

Step 2 preview: the 03 positive control (`(ok int)`) already compiles: the record goes through the
generic record path. But its ABI and metadata are wrong:
- physical signature `(0 (STORAGE GLOBAL)) (1 ULONG) .. (5 ULONG)`: the storage parent is not exploded
  into (c-pointer, byte-size) the way a tensor's is.
- declared-signature ranges: `s` (0 0) and `out` (1 6), but physically `out` is args 6..11.
soa-vector has to join the handle-name lists in codegen/abi.lisp (and the metadata).

Also for step 2: the element-error message prints the spec with `:escape nil`, dropping the keywords'
colons ("address-space global align compact"). Cosmetic.

## Step 2 status (2026-12-11): a soa-vector kernel parameter
ABI (all aligns, D1): 7 slots -- PTR, BYTE_SIZE, OFFSET (bytes), START, LENGTH, PITCH, STRIDE.
- **Codegen needed no change.** soa-vector is a record; its `(storage Addr)` parent explodes like a
  tensor's. Verified BEFORE the step-2 overlay: soa-vector-abi.unit.lisp passed 3/3 unchanged.
  The record's accessors (parent~ offset~ start~ length~ pitch~ stride~ address-space~ align~) are
  already generated with that ABI. Step 3 may be mostly done; to be checked.
- **The metadata was wrong** and is fixed (overlay section "ENDEAVOUR 222 ... step 2"):
  - new: `*soa-vector-physical-width*`, `%soa-vector-parts` (recognizes the list form, the
    canonical form and the mangled record name `SOA-VECTOR_S_ADDR_ALIGN`) (metadata);
    `validate-222-soa-param-metadata` (metadata-val).
  - replaced: `get-physical-width`, `generate-physical-signature`, `generate-declared-signature-base`
    (metadata): a soa-vector branch ahead of the record / storage branches; the declared entry
    carries `:address-space` and `:align`, like a tensor's.
  - The shared `%storage-handle-type-p` (11 callers) is deliberately NOT extended.
  - `%check-soa-vector-element`: third copy, spec printed readably (keyword colons kept).
- Specs: 01 (in), 02 (&out between two vectors), 03 (:compact-offset + :strided), each with
  TEST-WITH[--metadata] validate-222-soa-param-metadata; soa-vector-abi.unit.lisp for the IR.
- Validator negative control: on the pre-fix .metacrisp it reports the 1-slot range, the unexploded
  STORAGE at slot 0, the missing :align and the range/slot mismatch.
- Checked by hand: 02's .metacrisp -- xs (0 5), s (6 12) :out :global :compact, out (13 18); 19 slots, as the IR.
- Positive controls of errors/01..06 all compile (each one line different). 05's control is now four
  scalars: `(xs float4)` is blocked by BUG 183.
- Run locally: `printf 222-soa-vector > tests/ci-stop.txt; sbcl --script tests/run-specs.lisp --filter=222-soa-vector`
  then restore ci-stop.txt. Result: 9/9 + both unit files.

Regression after step 2: unit 392/392, E2E 1888/1888, negative 516/516.
`--differentiate` (filtered 222): 01 and 03 failed "Cannot differentiate kernel ...: no differentiable
parameters (all inputs have non-float types)" -- their only inputs are soa-vectors of an all-float
struct, which A|D does not yet see as differentiable. A real gap, for step 9: both carry
`SKIP-WITH[--differentiate]` naming it (a gap claim, not forward-only). 02 passes (its input is a
float vector). After the directive: 9/9.

## Step 3 status (2026-12-11): the properties
Spec 04-properties.crisp: every property on soa-vectors of all three aligns, both address spaces,
plus footprint~ on a tensor and a vector.  IR checked by hand: each accessor reads its own record
slot (offset 1, start 2, length 3, pitch 4, stride 5); bytes~ of `mix` is sizeof(%MIX) = 16;
footprint~ of `mix` is L*2 -> align 4 -> +L*4 -> align 8 -> +L*8; tensor footprint~ = length * sizeof.
Two gaps found and fixed:
- **`start~ pitch~ stride~` were "Unsupported form".** def-record interns accessors in the RECORD
  NAME's package (crisp.compiler), the kernel reads crisp-language::START~.  offset~/length~ worked only
  because they were already exported.  Fix: src/package.lisp (patched, 3 places, like soa-vector):
  `#:start~ #:pitch~ #:stride~ #:footprint~`.  (Compile-time align~ / address-space~ never needed it:
  c-t-assert resolves them by name.)
- **`length~` has its own analyzer** (array => constant, tensor => accessor) and rejected a soa-vector.
  Fix: `analyze-length-tilde-expression` (analysis/control) gains a soa branch (overlay, script-extracted).
New (overlay section "ENDEAVOUR 222 ... step 3"):
- `%soa-layout-plan` (structs): per member size / align / :pad-p -- pad-p is NIL when every earlier
  size is a multiple of this alignment, so no aligning-up arithmetic is emitted (pt2: none).
  `%soa-field-layout` (numbers) and `%soa-layout-form` (a Crisp form) both read it: one formula.
- `(%soa-layout S pitch [member])`: internal analyzer (registered via a register-struct-analyzers
  wrapper) that expands to ulong arithmetic.  footprint~'s template body is `(%soa-layout To (length~ sv))`;
  step 4's view uses the member form for the field start.
- `%222-register-soa-vector-record` (second copy) also registers bytes~ (sizeof To) and footprint~ for
  soa-vector, and footprint~ for tensor (length * sizeof To).
- soa-vector-types.unit.lisp: + layout-mix, layout-form-agrees (pt2/mixed/mix, pitch 0..9: the form
  evaluated == the numbers), layout-plan-padding, layout-form-unknown-member.  54 pass, 2 skipped (BUG 183).
Pre-existing, noted not fixed: a NON-kernel def-function over a partly given tensor type (no
:address-space) is a template and is never emitted -- spec 04 spells its tensor/vector types in full.
Regression after step 3: unit 392/392, E2E 1888/1888, negative 516/516; filtered 222 10/10 (normal and
--differentiate).  The first full E2E run stopped silently at 193/10-die-report-metal (Hoist[L0]); 193 alone
passed 30/30 and the rerun of the full suite passed -- not reproduced, no GPU-reset event logged.
For step 4: `x~ y~ z~ w~` are ALSO the device-vector component accessors (analyze-dvec-component-ref,
analysis/core.lisp).  NOT a conflict: it handles only a device-vector first argument and falls back to
the function-call path for :struct / :record / unknown types -- and a soa-vector's mangled type is
:record (checked 2026-12-12).  So with (def-struct xx (x float4) (y float4)):
(x~ sv idx) => float4, (x~ (x~ sv idx)) => its first float, (x~ sv) => (vector float4 :compact-offset).
Step 4 must still TEST these, the nested one included.

## Step 4 status (2026-12-12): member access
- `(m~ sv)` / `(m~ sv i)` / `(set! (m~ sv i) v)` / atomics on `(m~ sv i)`: overlay section "step 4"
  (`%soa-find-member`, `%soa-member-view-form`, `%222-soa-member-access`, a copy of
  `analyze-incomplete-type-accessor`; `%check-soa-vector-members` copy adds D7).
- IR checked by hand (strided set!, compact get, atomic, `mix` padding): view offset
  (off + fieldstart)/size + start; field start of w = pitch*4; mix f = align4(L*2)/4, d = align8(..)/8;
  the atomic is an `atomicrmw fadd` on the member's address.
- **Bug found and fixed**: a view type seen only in a kernel body (07: `(w~ sv)` then `length~` of it)
  left the tensor accessor a bare `declare` -> SPIR-V "module unlinked" (zeKernelCreate 0x78000018).
  %marshall-tensor's `%ensure-storage-struct-instantiated` EVALs the template, registering accessors
  without compiling them.  Fix: instantiate the view type via `valid-parameterized-type-p` first.
  (Does a hand-written `%marshall-tensor` of a NEW type anywhere else hit the same?  Kernel entry
  does not: param types are instantiated earlier.  Not chased further.)
- The x~ / y~ / z~ / w~ device-vector analyzer is never reached for a soa-vector (the hook runs first).

## Step 5 status (2026-12-12): hoisting
- Compiler (overlay "step 5"): `%soa-layout-metadata`; `generate-declared-signature-base` copy adds
  `:soa-layout`; `collect-kernel-dependencies` copy leaves the SOA-VECTOR_ record out of :records
  (like STORAGE / CELL_) -- it had made the launcher declare `struct SOA-VECTOR_... { storage parent; ulong ...}`.
- src/hoist/common.lisp + package.lisp (patched, D11): `soa-param-layout`, `%soa-emit-layout-lambda`,
  `%soa-member-cpp-type`, `%soa-emit-fill`, `%soa-emit-print`.
- src/hoist-l0/main.lisp: `%l0-emit-soa-arg`, a soa branch FIRST in generate-kernel-arguments-with-usm,
  a soa print branch in generate-cpp-main.  src/hoist-cuda/main.lisp: `%cuda-emit-soa-arg`, the same two.
- **Hoist finding (pre-existing, NOT fixed):** generate-kernel-arguments-with-usm SILENTLY skips a param
  type it does not recognise -- before step 5 the soa-vector was skipped and every later argument was
  shifted (out landed in the soa-vector's PTR slot).  An `(t (error ...))` arm would have caught it.
- Metal (Intel BMG, L0), all as expected: 05 get (0 2 4 6), 06 set! through :strided (w = 1 3 5 7),
  07 view + loop-vector-stride + length~ (0 3 6 9 / 4 4 4 4), 08 atomic-add! on an int member (4 1 2 3),
  09 char/float/double padding (0 3 6 9), 10 footprint~ 56, bytes~ 16, length~ 4, pitch~ 4.
- CUDA: no nvcc here -- the generated .cu (09) read by hand: same lambda / fill / 13 params / print.
  CI's CUDA phase will be the first real run.
  2026-12-12 morning: the generated .cu of 06 (in-place soa) and 09 (char/float/double) compile clean
  with `nvcc -std=c++17 -c` in docker nvidia/cuda:12.8.1-devel-ubuntu22.04 (compile only -- no GPU run).

## Steps 6-9 status (2026-12-12)
- **6** get-struct, loop-soa-stride (overlay "step 6"; `#:get-struct` added to crisp-language's exports
  next to loop-soa-stride in src/package.lisp).  Metal: 11 (0 3 6 9), 12 (w = 0 10 20 30).
- **7** make-scratch-soa-vector (overlay "step 7": the macro + `%soa-over-scratch`; exported in 3
  places in src/package.lisp).  Metal: 13, a :local tile shared across a barrier (3 4 5 6).
  NOTE for folding: the macro is in the overlay (it works there -- nothing in src uses it); per
  CLAUDE.md macros belong in src/macros.lisp by hand.
- **8** templating (overlay "step 8": match-template-arg wrapper).  Metal: 14 (4 6 8 10), inferred
  instantiation plus an explicit gen-length-of for a second struct.
- **9** deferred (D12).  `--differentiate` filtered: 22/22 with the directives.

**ci-stop.txt slip (Claude, 2026-12-12):** after Chris committed ci-stop = 222-soa-vector, my
"restore" after each filtered run wrote back a stale 220-in-out-xxxx backup -- so the full E2E runs of
steps 3-8 stopped at 220 and did NOT include the 222 specs (those were covered by the filtered runs,
22/22 normal and --differentiate).  Fixed: ci-stop.txt is the committed 222-soa-vector again, and a
full E2E run with it is recorded below.

Regression after steps 4-8 (2026-12-12): unit 392/392, negative 516/516, E2E 1911/1911 WITH ci-stop =
222-soa-vector (1888 + the 23 222 specs, both 222 unit files PASS).  Filtered 222 --differentiate: 22/22.

## FOLDED (2026-12-12)
The overlay is folded into src and emptied (back to its 312-line header).  Scripts:
put_temp_files_here/222/fold.py (paren-aware: the LAST copy of each definition; replaced in place when
src has it, else appended under a 222 banner; new special variables placed before the first replaced
form of their file) and fold_wrappers.py (the three wrappers dissolved: register-builtins calls
%222-register-soa-vector-record at its end; register-struct-analyzers registers %soa-layout,
%soa-over-scratch, get-struct, loop-soa-stride; match-template-arg calls the new
%soa-canonical-template-sig; make-scratch-soa-vector moved to src/macros.lisp).
Build with the overlay still loaded, then emptied: no new warnings (5 duplicate-definition warnings gone).
Suites on the folded, overlay-empty build (ci-stop = 222-soa-vector): unit 392/392, E2E 1911/1911,
negative 525/525, 222 --differentiate 23/23.
The negative suite at first was 523/525: errors/03 and /06's CHECK-FAIL text differed from the message in
CASE ("a bool" / "A bool") -- run-error-specs matches case-sensitively, run-specs does not.  They had never
been run by run-error-specs (ci-stop slip).  Fixed in the specs.

## FILES TOUCHED (for folding)
- src/package.lisp (patched): soa-vector, start~ pitch~ stride~ footprint~, make-scratch-soa-vector
  (3 places each); get-struct (crisp-language exports).
- src/hoist/common.lisp, src/hoist/package.lisp, src/hoist-l0/main.lisp, src/hoist-cuda/main.lisp (patched).
- overlays/crisp-compiler-overlay.lisp: 222 parts 1-12 (each defun headed by its `;; src/...` target;
  LATER copies supersede earlier ones: %check-soa-vector-members x3, %check-soa-vector-element x3,
  %222-register-soa-vector-record x2, register-struct-analyzers wrapper x3,
  %222-soa-member-access x2, analyze-%soa-over-scratch-expression x2, generate-declared-signature-base x2).
  Wrappers to dissolve on folding: register-builtins, register-struct-analyzers, match-template-arg.

Not yet (later steps):
- hoisting a soa-vector parameter (step 5) is untested;
- `%user-record-type-p` (metadata-val) still calls the mangled soa-vector a user record -- harmless
  while the soa branches come first; revisit if a validator walks records;
- `validate-220-handle-types-resolvable` lists VECTOR/MATRIX/CELL/TENSOR only; it would reject a soa-vector.


# OVERNIGHT DECISIONS (2026-12-12, Chris asleep -- made and logged, please review)
- **D7. A member named like a soa-vector property is rejected.** parent offset start length pitch
  stride align address-space element-type bytes footprint: `(length~ sv)` would be ambiguous between
  the property and the member's field array.  Error: "member length has the name of a soa-vector
  property ... Rename the member" (errors/07).  Relaxing later (e.g. member wins when indexed) breaks nothing.
- **D8. `(m~ sv i j ...)` is an error** ("takes 1 or 2 arguments", errors/08): a soa-vector is 1-D.
- **D9. Member access is routed through `analyze-incomplete-type-accessor`**, the hook every NAME~
  call already passes through with its object analyzed -- no extra analysis, inert unless the object
  is a soa-vector AND the name is a member of its struct.  So soa member access wins over a
  same-named user function on that soa type.  The D3 "user overloads take precedence" rule is
  223's (it is in 223's plan with the asymmetry warning).
- **D10. The view is built with `%marshall-tensor`** (the kernel-entry assembler) over the soa-vector's
  parent storage; its element offset = (offset~ + fieldstart(pitch~)) / sizeof(m) + start~,
  stride = stride~ (:strided) or 1, extent = length = length~.  The view's tensor type is
  instantiated through `valid-parameterized-type-p` FIRST (see step 4 status: unlinked module).
- **D11. Hoisting: the compiler writes the layout plan into the .metacrisp** (`:soa-layout` on the
  soa parameter's declared entry); the launcher computes the layout in C++ with a generated lambda
  `NAME_field_start(k, pitch)` (k = member count => footprint), the same arithmetic as
  `%soa-layout-form`.  That lambda is also the "host helper": property k of element i is
  `((T*)(base + NAME_field_start(k, n)))[i]`.  The harness: one buffer of footprint bytes, every
  field array filled 0..3, compact view (offset 0, start 0, pitch = length = 4, stride 1) -- also
  for a :strided param, as for a tensor.  Output: one line per member, `BUFFER sv.x: ...`.
- **D12. A|D of a soa-vector is DEFERRED to its own endeavour.**  Probed first: today it is never
  silently wrong -- a soa-only kernel is refused ("no differentiable parameters") and a kernel mixing a
  float vector with soa reads is refused ("Function X~ is not differentiable", autodiff.lisp:1130,
  a syntactic check that cannot name the soa-vector).  Doing it properly means the record-explosion /
  diff-flat-inputs path in macros.lisp (%expand-record-kernel-inputs, %bkg-*), a gradient soa-vector
  `sv_GRAD` of the same type and layout ("the gradient of a view is the same view over the gradient
  buffer"), the backward of `(m~ sv i)` = accumulate into `(m~ sv_GRAD i)`, and VERIFY-AUTODIFF harness
  support for a soa buffer.  Too large to land unattended.  Every 222 kernel spec carries a
  SKIP-WITH[--differentiate] gap claim naming D12 (or the structural "no &out" one: 06, 08, 12).
- **D13. `get-struct`** = `(%construct-struct S (m1~ sv i) ...)` -- every member read at i.  No
  `set-struct!` yet (the design doc names none); `(set! (m~ sv i) ..)` per member works.
- **D14. `loop-soa-stride`** = `loop-vector-stride` over the first member's view (all field arrays
  have length~ sv), so it inherits that loop's dispatch and unroll behaviour.  The stream-default
  unroll is sized by the first member's type, not the whole struct -- revisit if it matters.
- **D15. `make-scratch-soa-vector`** `(S n &key (address-space :local))` is a MACRO over
  make-scratch-vector of ulong (so pass 1 names the implicit scratch exactly as for a vector), sized
  ceil(footprint(n)/8) words -- 8-byte aligned base.  n must fold to a compile-time integer
  (errors/09).  :match-workgroup-size etc. not yet.  Small-vector members (BUG 183) will need 16.
- **D16. Templating**: `(soa-vector S :address-space .. :align ..)` in a template signature is matched
  in its canonical positional form (a match-template-arg wrapper).  Templating the address space or
  align (template params in those slots) was NOT tested.
- **D17. The 222 unit files stay out of run-ci.lisp** (217 and 219 are not there either; run-specs
  discovers *.unit.lisp up to ci-stop).

# PLAN

## 222: core (this endeavor). TDD order
1. [x] Type spec: `(soa-vector S &key address-space align)` canonicalizes; `def-record`; negative specs for D6.
2. [x] soa-vector as a kernel parameter: ABI and `.metacrisp` metadata.
3. [x] Property functions, including `footprint~` (also for tensor).
4. [x] `(x~ sv)` view, then `(x~ sv i)` get, `set!` and atomics, for all three aligns
       (`:compact-offset` and `:strided` reachable through kernel parameters).
5. [x] Hoisting for L0 and CUDA: allocation size (`footprint~` formula) and host helpers
       (property-to-vector and property-index-to-element). TEST-HOIST on hardware.
       NB: hoist changes go into src/hoist* directly (overlay hook is broken).
6. [x] `get-struct`, `loop-soa-stride` (exported, never defined).
7. [x] `make-scratch-soa-vector` (`:local` SoA tiles are the main use case).
8. [x] Templating over `(soa-vector T)`.
9. [ ] (DEFERRED, D12) A|D. Probe early (the gradient of a view should be the same view over the gradient buffer), then VERIFY-AUTODIFF.

## 223: views and conveniences (next endeavor)
- [ ] `make-soa-vector` (078 reinterpretation, D4)
- [ ] View manipulation (079): `set!` on `length~` / `offset~` / `start~`
- [ ] User overload precedence + asymmetric-overload warning
- [ ] `with-struct-accessors` with a soa variable
- [ ] `convert-aos-to-soa` / `convert-soa-to-aos`

Later (after 1.0): soa-matrix / soa-tensor turn `start` / `stride` / `length` into arrays, the way `tensor` does.

## Design doc fixes (ideal_001.md)
- [ ] Base Properties table: add `start`, `pitch`, `stride`; `offset` is bytes; `align` lists all three.
- [ ] Alignment & Layout: define `:compact-offset` per D1.
- [ ] Line ~2302: `(x~ sv)` returns `:compact-offset` (D2).
- [ ] Creating: the D4 signature and the bytes note; move the `:local` example to `make-scratch-soa-vector`.
- [ ] Helper Functions: `bytes~` vs `footprint~` (D5), and the same for vector/tensor.
- [ ] Member Data Rules: no bool, no branded members (D6); no member named like a property (D7).
- [ ] Element Access: `(m~ sv i j)` is an error (D8); `get-struct` per D13; `loop-soa-stride` per D14.
- [ ] Creating: `make-scratch-soa-vector` per D15 (compile-time length).
- [ ] Hoisting chapter: the soa-vector launcher layout helper `NAME_field_start(k, pitch)` (D11).
- [ ] docs/writing-crisp.md: a soa-vector section once 223 lands (not written tonight).










# DOC EXCERPTS


Lines 1110 - to 1184


#### AoS and SoA

Crisp supports vectors of structs. The standard Crisp `vector` can be used for an "Array of Structs" (AoS) layout, but there is also
`soa-vector` which can be used for "Struct of Arrays" (SoA) layout. See `soa-vector` below.

#### Overload member access and soa-vector

The overload member access functions (like `x~` in the previous section) will NOT WORK for structs in a `soa-vector`. 
If you want to overload access there too, an additional overload function must be defined:

```
;;;  (x~ sv) returns the vector of ALL x values, we are adjusting the one at idx
(def-function x~ (sv idx)
    (declare (type sv (soa-vector point)) (type idx ulong) (return-type float))
    (- (~ (x~ sv) idx)))
```

The compiler will emit a warning if it encounters access on a soa-vector for a struct that has asymmetric property accessor overloads.

In the future, Crisp may handle this automatically. 

#### `with-struct-accessors`  - ADVANCED  ✅

In Crisp, like in C++, the struct type itself is not runtime inspectable. But unlike C++, Crisp has compile time affordances
that help you write macros that generically walk all the properties. One of those affordance is `with-struct-accessors`.

```
(defmacro with-struct-accessors (struct-type (aos-var &optional soa-var) &key (access :public) &body body) ...)
```
This is an iterate-and-bind macro that loops over all the properties of `struct-type`. The return
values of the `body` are gathered up and can be expanded (via `,@`) where needed.  
Each time through the loop `aos-var` will be bound to some  accessor (e.g. `x~` then `y~` for the `point` type) that can take a struct argument.  If provided, `soa-var` will be the soa accessor variant that takes a `soa-vector` and an index `ulong`.  

The `:access` key determines which class of accessor is enumerated. If `:public` it 
enumerates the main public accessors (`x~` etc).  If `:raw` it enumerates the non overrideable
accessors (`~x~`).

See the "possible implementation" of  `convert-aos-to-soa` below for a usage example.




### def-setter ✅

`def-setter` can be used to define an overloaded function to set any property.
It uses the same name of the property but takes an additional argument.  
The return type for all setting functions is always nil.  

If the setter parameters are typed, there is no need for an additonal declare.

```
;; this custom setter function negates x

;;;  x~  (setter)
(def-setter x~ (p newVal)
   (declare #'(point float => nil))
   (set! (~x~ p) (- newVal))) 

(set! (x~ somePoint) 14) ;; <-- the x of somePoint is actually stored as -14 
```

If overloading the setting of a struct property and you wish to use that struct
consistently and correctly in a `soa-vector`, then an additional overload
for that is recommended as well. The compiler will warn if it detects the absence.
In the future, Crisp may handle this automatically. 

```
;; additional overload if we are using soa-vectors.

;;;  x~   (setter soa)
(def-setter x~ (sv idx newVal)
    (declare #'((soa-vector point) ulong float => nil))
    (set! (~ (x~ sv) idx) newVal))
```



Lines 2230 to 2385:



### soa-vector 📝

`soa-vector` is a special type of vector, with a special memory layout. They are used for vectors of structs (only).

`soa-vector` are templated over `S` where `S` is some struct type. But rather than a contiguous block of 
memmory consisting of repeating structs, `soa-vector`s are "Structs of Arrays". 

For example, using our `point` type from before, `(vector point :length 4)` would layout in memory
like this:
`|x0|y0|x1|y1|x2|y2|x3|y3|`.
Or in C++ we can think of it like this:
```
struct Point { float x, y; };
Point points[4];
```


But a `(soa-vector  point :lenth 4)` lays out like this:
`|x0|x1|x2|x3|y0|y1|y2|y3|`.
In C++ with can think of it like this:
```
struct Points {
    float x[4];
    float y[4];
};
```



#### Alignment & Layout 📝
Crisp supports three alignment schemes for `soa-vector`: `:compact`, `:compact-offset` and `:strided`.

`:compact` means the `soa-vector` is a primary allocation. The base pointer is 16-byte aligned. The internal arrays are perfectly contiguous and concatenated back-to-back. The compiler will only insert padding between the arrays if required to satisfy the natural alignment of the next element type.

`:compact-offset` would be a subview into a larger `:compact` view.

`:strided` means the `soa-vector` is a view or a slice. The internal arrays are no longer guaranteed to be perfectly contiguous, and accesses will rely on dynamic strides.

#### Base Properties 📝

A `soa-vector` has these properties:

| Property     | Type         | Description      |
|--------------|--------------|------------------|
| align        | align        | one of `:strided` or `:compact`. This dictates the layout of the inner vectors. |
| length       | ulong        | the number of elements in the `soa-vector`. Its bytes cannot be greater than its parent `storage` |
| parent       | storage      | address of"parent storage |
| offset       | ulong        | offset into parent. |

#### Struct Properties 📝

Additionally,  `soa-vector` also inherits the properties of their struct element type. 


Example
```
(def-struct point (x long) (y long))

(let ((sv      (make-soa-vector point :address-space :local :align :compact :length 20))
      (y       (y~ sv 9))
      (x-vec   (x~ sv)))
    ...)
```

##### `XXXX~` with index. 📝

In the example above, `y` is gotten via `(y~ sv 9)` which means it is the value of the y vector at index 9.

Owning to memory coalesence, when the index is a thread id from parallel threads,  this will be very high-performance access. 

##### `XXXX~` without index 📝

In contrast, `(x~ sv)` returns the ENTIRE VECTOR of X as a standard vector Storage Handle. The returned vector inherits the alignment of the `soa-vector`. If `sv` is `:compact`, `x-vec` will be `(vector long :compact :length 20)`, allowing for ultra-fast vectorized loads. If `sv` is `:strided`, the resulting vector will also be `:strided`. 

Its primary purpose is to pass a single, contiguous stream of data to another high-performance primitive, like `reduce-vec`

#### Element Access

The struct properties (see above) with index arguments are the primary way of accessing `soa-vector` data.
If you want a particular struct as singular construct, it can be gotten with `get-struct`.  Note that this requires
creation of a new structure to hold the value.
`(let ((some-point (get-struct sv 3))))`   

`soa-vector` does NOT support the `~` or `~ref~` element access functions like a regular `vector`.

#### Helper Functions

Like `vector`, `soa-vector`  supports `element-type` and `bytes` helpers.
`(bytes my-soa-vec)` returns the total memory footprint, which is the sum of the sizes of all its tightly-packed component arrays, plus any inter-array alignment padding required by the C ABI. Remember, the `soa-vector` is a view into some storage. Use `(byte-size~ (parent~ someSoaVec))` to get the full storage bytes.

#### Member Data Rules

`soa-vector` are ONLY defined over structs (see `def-struct` above). And any candidate struct type can only consist of either
 - Scalar types (`int`, `float`, etc)
 - Small vector types ( `float4` etc)

Unlike regular structs, they cannot include other structs or views.
This rule is in place to prevent overly complex nested SoA layouts and to ensure a simple, predictable memory model that maps efficiently to the hardware.

#### Defining 

```
(soa-vector element-type &key address-space align length)
```

#### Creating

`soa-vector` have parallel creation routines to `vector` and abide by the same requirements.

- `(make-soa-vector <source> <struct-type> length &optional offset)`



#### Converting between SoA and AoS vectors.

If you put yourself in a situation where you need to convert an AoS `vector` to an SoA `soa-vector`, 
or vice versa, then it might be time to reflect on the decisions in your life that have
brought you to this point. 
Fortunately, this is something that the GPU can do fairly well. Not optimized with perfect memory
coalescing, but well enough. Crisp provides routines that can help you out.

```
(convert-soa-to-aos input-soa-vector output-vector)
(convert-aos-to-soa input-vector output-soa-vector)
```

Possible Implementation
```
;; NOTE: convert-soa-to-aos should be implemented as a macro like convert-aos-to-soa below.
;; The will take the "temporary struct" creation out of runtime, making it marginally faster.
(with-template-type (T)

    ;; -- convert-soa-to-aos --
    (def-function convert-soa-to-aos (input-soa-vector output-vector)
        (declare #((soa-vector T) (vector T) => nil))
        (loop-soa-stride input-soa-vector (i)
            (let ((temp-struct (get-struct input-soa-vector i)))
                (set! (~ output-vector i) temp-struct)))))

;; -- convert-aos-to-soa --
(defmacro convert-aos-to-soa (input-vector output-soa-vector)
    (c-t-assert (type-equal (element-type~ input-vector) (element-type~ output-soa-vector)))
    (let ((T (element-type~ input-vector))
          (set-forms (with-struct-accessors T (aos-accF soa-accF)
                       ;; body generates one form for each member
                       ;; "i" and "temp-struct" TBD below.
                       `(set! (,soa-accF ,output-soa-vector i (,aos-accF temp-struct))))))
        `(def-function convert-aos-to-soa (input-vector output-soa-vector)
            (declare #((vector ,T) (soa-vector ,T)))
            (loop-vector-stride ,input-vector (i)
                (let ((temp-struct (~ ,input-vector i)))
                    ;; expand the forms we gathered
                    ,@set-forms)))))
```

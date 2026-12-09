In this endeavor, I'd like to pursue the "bool" type. It is LOOOONG overdue and by rights should have been done ages ago. 

The basics we need to cover are:

- [x] bool support
- - [x] bool needs to be a real type.  Works in let now, but not as arg or return type.
- - [x] Add true / false literals, as well as "not" form .
- - [x] Proably accept `nil` at runtime as `false`, because macros produce it.


But there are other questions we might need to consider:

- [ ] cells, vectors, matrices, tensors of bool?  -- DEFERRED: refused with a clear error (errors/05)
- [x] autodifferentiation?  -- D-219-4: an active scalar like int; tests are piecewise constant
- [ ] support for bitwise ops?  -- out of scope (integer feature)
- [ ] bool packing?  -- out of scope (warp-ballot is the packing primitive)


As always, we'll want to start with writing TDD tests first and then implementing.


Decisions
---------

**D-219-1 (agreed 2026-12-08): representation.** `bool` is a distinct type to the type checker,
but `i32` 0/1 in codegen -- what comparisons (`bool_ext`) already produce. A bool kernel argument
is a 4-byte int at the ABI (OpenCL C forbids `bool` kernel params; 4 matches the struct field size
in structs.lisp). The hoist side (which appears to size a bool element at 1 byte) must agree.

**D-219-2 (agreed 2026-12-08): float truthiness (BUG 164).** Refused, with the ballot section's
message ("write the comparison you mean, `(> x 0.0)`").  ideal_001 "bool" changes "any zero number"
to "any zero integer".

**D-219-3 (agreed 2026-12-08): conversions.** bool -> int is implicit (C widening).  int -> bool only
where a condition is expected (`if` `when` `unless` `cond` `not` `and` `or`), plus an explicit
`(to-bool x)` (named like `to-int` / `to-float`).  An int passed to a bool parameter is a type error.  Runtime `nil` is `false`; `T` is
refused with a message pointing to `true` (BUG 165 plan, 2026-11-18).

**D-219-4 (Claude's call, delegated 2026-12-08): autodiff.** bool is an ACTIVE scalar, exactly like
`int`: it gets a promoted `float` adjoint, a gradient slot at the kernel boundary, and a `float` in an
FFI VJP signature.  No "can't bool" special cases.
- Gradient flows through a bool *by value*: let, args/returns, struct fields, `if` / `select`
  results, and the bool -> int conversion (identity on 0/1).  So `(* x (int mask))` gives
  d/dmask = x * seed -- the gradient pruning methods (SNIP, movement pruning) actually use.
- Every bool *producer* that tests something is piecewise constant, so it gives its inputs zero: comparisons
  (as today), the int truthiness pun, and `not`.  `not` is defined as `(== x 0)` for bool and int
  alike, so it has the same gradient whichever type its argument has.
- `and` / `or` keep their control-flow meaning (`and` is lowered as an `if`, BUG 092), so AD
  of `if` already gives the right answer: the gradient reaches the operand whose value is returned.
- Rejected: a relaxation (`not b = 1 - b`, `and = a*b`).  It isn't canonical (`a*b` vs `min`), and
  it would make `(not b)` differ from `(not i)` on the same bits.
- Testing note: the on-metal AD check does not finite-difference integer inputs (tests.md) and passes
  only float cells / plain ulong scalars, so a bool input's gradient is checked by a unit test that
  reads the backward signature and IR.

**D-219-5 (Claude, 2026-12-08): a bool kernel argument is normalized at entry.**  The ABI slot is a
4-byte int (D-219-1), so a foreign caller (the C launchers, crisp-gpu from Python) can pass any
nonzero value.  The kernel entry rewrites it to 0/1 (`icmp ne 0` + `zext`), so inside Crisp a bool is
always exactly 0 or 1 and `(to-int b)` / `(+ b 10)` never see a 42.  It costs one compare per bool
param.  The launchers declare the arg `int32_t`, not C `bool` (hoist/codegen-base.lisp maps BOOL ->
"bool", and both backends size a bool element at 1 byte).


Specs
-----

All of these are on metal, through both the L0 and CUDA launchers, unless noted.  The xs buffers are
pre-filled 0 1 2 3.

| spec | covers |
| :--- | :--- |
| 01-bool-literals-metal | `true` / `false`; `let` declared bool |
| 02-bool-param-and-return-metal | bool as a param type and a return type; a bool result inside arithmetic |
| 03-not-metal | `not` of a comparison, a nonzero int, a zero int; `not` used as a value |
| 04-bool-and-or-metal | `and` / `or` over typed bools, used as values |
| 05-nil-is-false-metal | BUG 165: runtime `nil`, both direct and from a macro |
| 06-bool-struct-field-metal | a bool def-struct field: constructor, accessor, bool param |
| 07-bool-kernel-arg-metal | bool kernel argument: 4-byte ABI, normalized at entry (the launcher passes 42) |
| 08-bool-conversions-metal | `to-bool`; implicit bool -> int inside arithmetic |
| 09-bool-branch-diff | on-metal AD: bool-chosen float branches; comparison / `not` give zero gradient |
| 10-bool-param-diff | bool kernel arg under --differentiate; 10-bool-param-diff.unit.lisp checks its gradient (dz/dm = x) in the backward IR |
| 11-neq-branch-diff | on-metal AD: `!=` in a differentiable kernel (D-219-10) |
| errors/01-runtime-t-literal | `t` refused, message points to `true` |
| errors/02-float-as-condition | BUG 164: float in `if` refused |
| errors/03-float-under-not | float under `not` refused |
| errors/04-int-to-bool-param | an int passed to a bool param is a type error |
| errors/05-bool-container | `(vector bool ...)` refused for now |
| errors/06-float-cond-clause | float as a `cond` clause test refused (when / unless / and / or probed too: all expand to `if`) |

**Red baseline (2026-12-08, before any compiler change):** all 10 positive specs fail --
`Unknown variable TRUE/FALSE` (01, 05), `Unknown type 'BOOL'` for a param/return/kernel arg (02, 07,
10), `Unsupported form 'NOT'` (03, 04, 09), `Unsupported form 'TO-BOOL'` (08), and struct
resolution failing on the bool field (06).  The error runner reports 509/514 with exactly the 5
new error specs failing, each for the wrong reason.  Note errors/02: the error runner says *Compiler
SUCCEEDED* -- BUG 164's invalid `icmp ne float .., i32 0` only dies once llc runs, so the IR-only
path accepts it silently.  errors/05 currently crashes in codegen ("Cannot resolve type to LLVM:
BOOL") instead of giving a diagnostic.

(Both "still to add" items are done: 10-bool-param-diff.unit.lisp, and errors/06 plus probes of
when / unless / and / or for the float refusal.)

Docs to update at the end: ideal_001 "bool" (zero *integer*), writing-crisp.md line 78 ("There is no
boolean literal"), and BUGs 164 / 165.


Implementation (2026-12-08)
---------------------------

**The finding that shaped it.**  Before 219 a let's `(declare (type b bool))` was simply IGNORED (the
binding takes its init's type), and `semantic-node-type` hard-coded every comparison as `int` -- so
setting the comparison node's type slot did nothing until that etypecase read the slot.

**Type.**  `bool` is in `*crisp-types*` as `i32`, size 32, category `:unsigned-int`, so every integer
codegen path takes it unchanged (zext widening, `uitofp`, conditions, stores).  Its type IDENTITY is a
node in the derivation graph, `bool -> int uint long ulong`: a bool fits an int parameter / field /
return, an int never fits a bool one.  `get-promoted-type` sends bool x bool to `int` (C promotion:
`(+ b b)` is an int); two bool IF branches never reach it (equal types return early), so
`(if c p q)` stays bool.

**Literals.**  `true` / `false` are matched by symbol NAME in `%try-parse-typed-literal` (they cannot be
exported: parachute exports TRUE and FALSE, and crisp.tests uses both packages).  A bare `t` is refused
with a message pointing to `true` -- in `analyze-expression`, and only when no VARIABLE is named `t`
(194/07 binds one; the first cut refused it before the env lookup and broke that spec).  Runtime `nil` -> false only where a VALUE is required -- an `if`
condition and a `let` init: SBCL's `(unless c x)` is `(if c nil (progn x))`, whose `nil` is a
deliberately VOID branch, so a global nil -> false would have broken every `unless`.

**D-219-6 (Claude): bool through the shuffle.**  `to-warp-uniform` of a bool (a comparison) broadcasts it
as the `int` it was before 219 and casts the result back to bool.  Without it three 194 error specs
regressed (they broadcast a comparison before reaching their own refusal).

**D-219-7 (Claude): a bool fills an int struct field.**  The struct constructor checks `type-equal-p`,
strictly; a comparison into an int field (fine before 219) became a type error.  A bool argument now
gets a value cast to an int / uint / long / ulong member; every other mismatch is exactly as strict as
before.  (`funcall` through a function-typed value has the same strict check, control.lisp ~2515, and
is left alone unless the suite shows a user.)

**AD.**  `to-bool` was already inert (the `TO-<int-type>` suffix rule lists BOOL).  `not` joins the
comparisons (zero gradient).  Two pre-existing gaps surfaced and were fixed because bool code hits them
first:
- **D-219-8: inert functions are pre-registered.**  A function with no differentiable params (`pick`,
  `is-positive`) was registered inert only in the COMPILE pass, but a kernel's backward walk runs in
  the SIGNATURES pass and met the call first: "Function PICK is not differentiable" -- for an
  `int => int` helper too.  `%pre-register-differentiable-fns` now marks it inert, the same decision,
  one pass earlier -- but ONLY when every parameter is an integer scalar (bool included).  The first
  cut marked any no-differentiable-param function inert and broke 137/04: its `stage` (a matrix and a
  tile) is differentiated by INLINING its body (BUG 038), which the inert mark pre-empted
  ("Unknown variable TILE_GRAD").
- **D-219-9: a let's `(declare (type ..))` is stripped before ANF**, as grid-level / workgroup-level
  already were; the forward analyzer ignores it anyway.  Kept, it died "Unsupported form DECLARE" under
  --differentiate.  (Only lets reachable through let / progn nesting, as for the context declares.)
- **D-219-10: `!=` is a comparison to AD.**  The AD comparison lists named only CL's `"/="`, so any
  differentiable kernel that tested `(!= a b)` died "Function != is not differentiable".  `!=` now
  joins `not` in the same zero-gradient path (spec 11, on metal).
- **BUG 180 (new, pre-existing, NOT fixed):** a struct built in a kernel and passed to a user function
  has no field adjoints (`G_ON_ADJ`) -- an all-int struct fails the same way.  Spec 06 carries a
  `SKIP-WITH[--differentiate]` citing it.

**Verified by reading the output** (not only the validators):
- 07's L0 / CUDA launchers declare `int32_t flag_arg` and pass `sizeof(int32_t)`; the PTX tests the
  param (`setp.ne`) and `(to-int flag)` is `selp 1, 0`; the IR has `icmp ne` + `zext` at entry, and
  ONLY for the kernel argument (02's device-function bool param has none).
- 10's backward kernel: `m` widens with `uitofp`, `m_adj += x * z_adj`, `m_adj` is stored to its
  gradient cell -- dz/dm = x.  Now guarded by `10-bool-param-diff.unit.lisp`.
- 09 on metal (L0, --differentiate): analytical 6.0, numerical 5.9996.
- 02 found BUG 171 again (`positive?` crashes llc on PTX); the spec's helper is `is-positive`.

**Suites, final build (2026-12-08):** CI unit 392/392; E2E spine 1879/1879; negative 515/515; 219
under --differentiate 17/17 (06 skipped there for BUG 180).  The first full run caught two regressions
(137/04, 194/07 -- both described above, both fixed) that no 219 spec could have.  Not run locally:
--debug / --single-pass (CI), and CUDA on metal (no nvcc here; every 219 metal spec also has a CUDA
hoist directive for CI / a pod).  CUDA compile-verified 2026-12-08 in the nvidia/cuda:12.8.1-devel
container (no GPU): specs 01-08 emitted with --ir-target=ptx --hoist=cuda; all 8 PTX files pass
ptxas -arch=sm_80, and all 8 _CUDA.cu launchers pass nvcc -c.  07's PTX takes `.param .u32` and
normalizes with setp.ne.b32 / selp.b32 1,0; its launcher declares `int32_t flag_arg`.  Running it is
deferred to the next pod rental.

**Files.**  Overlay: overlays/crisp-compiler-overlay.lisp (each definition headed by its src file; the
three wrappers say what to fold instead).  Patched directly (cannot be overlaid): src/package.lisp
(`bool`, `to-bool` exported / imported) and src/hoist/codegen-base.lisp (`bool` -> `int32_t`; the
crisp-hoist-common overlay hook in systems/crisp-hoist-common.asd loads before the CRISP.HOIST package
exists, so it cannot work as written).
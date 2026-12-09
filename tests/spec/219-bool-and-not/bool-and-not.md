In this endeavor, I'd like to pursue the "bool" type. It is LOOOONG overdue and by rights should have been done ages ago. 

The basics we need to cover are:

- [ ] bool support
- - [ ] bool needs to be a real type.  Works in let now, but not as arg or return type.
- - [ ] Add true / false literals, as well as "not" form .
- - [ ] Proably accept `nil` at runtime as `false`, because macros produce it.


But there are other questions we might need to consider:

- [ ] cells, vectors, matrices, tensors of bool?
- [ ] autodifferentiation?
- [ ] support for bitwise ops? 
- [ ] bool packing?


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
| 10-bool-param-diff | bool kernel arg compiles under --differentiate (the gradient value is checked by a unit test, TBD) |
| errors/01-runtime-t-literal | `t` refused, message points to `true` |
| errors/02-float-as-condition | BUG 164: float in `if` refused |
| errors/03-float-under-not | float under `not` refused |
| errors/04-int-to-bool-param | an int passed to a bool param is a type error |
| errors/05-bool-container | `(vector bool ...)` refused for now |

**Red baseline (2026-12-08, before any compiler change):** all 10 positive specs fail --
`Unknown variable TRUE/FALSE` (01, 05), `Unknown type 'BOOL'` for a param/return/kernel arg (02, 07,
10), `Unsupported form 'NOT'` (03, 04, 09), `Unsupported form 'TO-BOOL'` (08), and struct
resolution failing on the bool field (06).  The error runner reports 509/514 with exactly the 5
new error specs failing, each for the wrong reason.  Note errors/02: the error runner says *Compiler
SUCCEEDED* -- BUG 164's invalid `icmp ne float .., i32 0` only dies once llc runs, so the IR-only
path accepts it silently.  errors/05 currently crashes in codegen ("Cannot resolve type to LLVM:
BOOL") instead of giving a diagnostic.

Still to add during implementation: a `.unit.lisp` for 10's dz/dm = x, and coverage of the
float-condition refusal for `when` / `unless` / `cond` / `and` / `or` (BUG 164 says check them all).

Docs to update at the end: ideal_001 "bool" (zero *integer*), writing-crisp.md line 78 ("There is no
boolean literal"), and BUGs 164 / 165.
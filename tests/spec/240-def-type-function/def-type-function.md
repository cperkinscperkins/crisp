# Endeavour 240: def-type-function (and def-constraint)

Branch `def-type-function`.  Started 2027-01-01.  The second of three:
[238 c-t-evaluations](../238-c-t-evaluations/c-t-evaluations.md) (the evaluator, FOLDED) -> **240** ->
[242 type-constraints](../242-type-constraints/type-constraints.md) (`type-is` / `value-is`).

STATUS (2027-01-01): implemented and FOLDED into src/ (the overlay is empty again): the 240 block at the end of
src/analysis/compile-time.lisp, the macros in src/macros.lisp, their exports in src/package.lisp, and the
wrappers merged into their originals (decision log, FOLDED).  All 240 specs green; Q1-Q4 answered (decision log).
See *What was built* and *Verification*.

## What it gives

- `(def-type-function name (P ...) body...)`: a named function in 238's evaluator, run at compile time
  only, returning a **type**.  Several parameters (agreed 2027-01-01; the doc says one).  No `declare`
  block.  It cannot define types or instantiate anything (chapter 7).
- `(def-constraint name (P ...) body...)`: the same, returning **true or false**; usable wherever a
  built-in predicate is (`c-t-assert` now, `type-is` in 242).  Back from future-directions (Chris:
  nice-to-have; it is the same machinery with a different result check).
- A type function call in a **type position with concrete types** resolves to its type, through the
  registry `resolve-type-accessor` already reads for `(accum T)`, `(base T)`, `(scale T)`
  (src/types/hierarchy.lisp, "the one registry a future def-type-function would fill").

```
(def-type-function unsigned-of (T)
  (cond ((<= (sizeof T) (sizeof uint)) 'uint)
        (else 'ulong)))

(def-constraint fits-in-32? (T) (<= (sizeof T) 4))

(def-type counts-t (vector (unsigned-of int) :address-space :global :align :compact))
(c-t-assert (fits-in-32? (unsigned-of short)))
```

## Decisions the specs encode

- **D1 Definition.**  Top level only.  The body is forms ct-eval runs; the value is the last form's.  It
  is registered when the form is read (before later forms parse their types), it is not evaluated until
  called, and it emits nothing (06).
- **D2 Parameters and arguments.**  Any number.  An argument is evaluated by ct-eval where the call is:
  a type (bare or quoted), a number, a keyword, a def-parameter, another call (01).  A runtime variable is
  refused with 238's message (errors/16); `(type-of x)` is the spelling.  Parameters are ct-eval locals,
  so -- Crisp symbols being case-insensitive -- a `let` local named `a` shadows a parameter `A` (01 says
  so).
- **D3 A type spelled as a list substitutes the parameters**: `(complex T)`, `(vector T :address-space
  :global ...)` in a body are built at T (01).  Without it a type function could only pick among named
  types.
- **D4 Type positions.**  Every one that goes through `parse-type-specifier`: def-type, a handle's element
  (def-type and in-signature in-vec / out-vec), a struct member, `#'(...)` signatures of kernels and
  functions, a scratch element, type-max / sizeof arguments (02, 05).  In a template it resolves per
  instantiation, including a templated def-type whose `(unsigned-of T)` cannot be resolved when the
  template is defined (03).  There is no conversion-target position: conversions are `to-XXXX`.
- **D5 Result checks.**  A type function used as a type must return a type (errors/01); a constraint must
  return true or false (errors/02); a constraint in a type position is refused (errors/12); a type
  function as a c-t-assert test gets 238's not-a-boolean message (errors/13).
- **D6 Calls.**  Exact arity (errors/03).  No recursion, direct or through others, caught at the call
  that would recurse, the message naming the chain (errors/04, 05).  A function defined later may be
  called -- names are looked up when the call is evaluated (errors/05 relies on it).  An error inside a
  body names the call that reached it (errors/14).  Malformed definitions are refused (errors/15).
- **D7 Names.**  Refused: a built-in (`accum`, `base`, `scale`, `sizeof`, `type-of`, the predicates;
  errors/06, 07), a generated `is-XXXX?` (08), a type (09), a second definition (10), a def-function's
  name, in either order (11, 17).
- **D8 Names and metadata.**  Resolved before mangling: the program compiles to the IR of the same program
  spelled with the resolved types, byte for byte, kernel metadata included (06); the hoist sees the
  resolved types and runs on metal (05).
- **D9 Autodiff.**  Nothing new to strip: definitions are top-level, and c-t forms calling them are
  stripped by 238's D7.  Every spec runs under --differentiate except 03 (BUG 229, pre-existing).

## What was built

- **Macros** (src/macros.lisp, edited directly as 238's were): `def-type-function` and `def-constraint`
  expand to `(eval-when (...) (%240-define-ct-function 'form))`; exported in the three package.lisp lists.
- **Registry** (`*240-ct-functions*`, a `ct-function` struct per definition), cleared per compile with the 238
  analyzers.  `%240-define-ct-function` checks the shape and the name (D7).  `%240-names-type-p` asks the type
  tables: `%ct-type-spec-of` is no test of a name, as parse-type-specifier accepts any symbol.
- **Calls** (`%240-call`): arity, recursion (a call stack of names), the arguments by ct-eval where the call
  is, the body with only the parameters in scope, errors re-signalled as `in (call): ...`, the result check.
  `%ct-eval-call` dispatches to it (and to `type-has-prop?` / `is-substitutable-for?`) before 238's forms.
- **D3**: `%ct-type-spec-of` substitutes the bound locals into a list spelling first.
- **D8, the spelling rule**: a call in a type position stands as the SPELLING of its result, remembered in
  `*240-spellings*` when ct-eval parsed it.  parse-type-specifier, canonicalize-type-specifier,
  resolve-type-accessor, a kernel's declare forms (parse-kernel-signature), a templated alias's expansion
  and its specialization's name all substitute it.  Without it a handle-returning type function gave a kernel
  parameter the handle's RECORD name (what parsing a spelled handle yields) instead of the canonical list: 5
  physical slots, not 6, a wrong .metacrisp and different IR (06's second compare).
- **Positions that did not parse**: struct members (parse-struct-member-spec), scratch elements
  (%scratch-tensor-canonical-spec), type-min / type-max / type-infinity (%type-extreme-scalar-info), a def-type
  of a whole call (%resolve-handle-element-accessor).
- **Ahead of the walk**: the autodiff pre-pass (%pre-register-differentiable-fns) parses declared types before
  the walk reaches the definitions; a parse error there silently left a function neither differentiable nor
  inert ("WIDEN-IT is not differentiable").  The definitions are now registered first
  (`%240-pre-register-forms`), provisionally (`*240-provisional*`), so a def-function before a type function of
  the same name is still refused at the type function (errors/11), and after it at the def-function
  (register-function-signature, errors/17).

## Verification

- 240: 25/25 E2E (6 positive + 19 error specs, the unit file) plain and --differentiate (03 skipped: BUGs 229,
  234); every positive spec also --debug and --single-pass; 05 on metal (BMG: `outu 4294967295 7 2 3`, `outl
  18446744073709551615 7 2 3`).  Each error spec's message checked by its CHECK-FAIL.
- Flip test: all 63 c-t-asserts in the positive specs flipped one at a time -- each fails the compile.
- 06 unit: IR byte-identical to the spelled program (two programs: scalar positions, and a handle-returning
  type function as kernel parameters), after a warm-up compile (the first compile in an image takes 29 more
  gensyms -- measured, not 240's).
- By hand: the .metacrisp and the L0 hoist of 02, 03, 05 name no type function and no TODO type; the
  handle probe's .spv is identical to its spelled twin's and the .metacrisp differs only in paths.  Runtime
  `(sizeof (unsigned-of long))` folds to 8, `(type-min (unsigned-of int))` stores 0.
- IR corpus (put_temp_files_here/238-fold: `after` = main before 240, `after240` = 240): 2795 jobs, 0 changed;
  two jobs lost their _grad files to a temp-file collision of parallel llc runs ("Access is denied") and were
  identical rerun alone.
- Unit 399/399; negative 617/617 (598 + 19); E2E 238 16/16, 203 16/16, 206 24/24, 220 9/9.

## Open questions (for Chris)

- **Q1** The doc's `return-type-of`, `type-signature-of`, `is-type-of` (chapter 7 examples, index).
  Recommendation: future-directions.  With templates a function has no single return type, and nothing
  in 242 needs them.
- **Q2** future-directions lists helpers for writing constraints: `type-has-prop?` (a struct / record has
  a member), `is-substitutable-for?` (a derived type's `:subst`), `has-overload?`.  Recommendation: bring
  back the first two with def-constraint (each reads a definition the compiler already has); leave
  `has-overload?` (compile-time overload resolution) in future-directions.  No specs written for them yet.
- **Q3** future-directions says every constraint takes a single type.  The specs allow several (as for
  type functions).  242's `(type-is T #'pred)` can only use a one-parameter constraint; several-parameter
  ones would be for c-t-assert.  OK?
- **Q4** BUG 233 (found here): a def-function named like a built-in operator (`widen`) is silently
  shadowed by it.  D7 refuses that clash for type functions; fix it for def-function here too, or
  separately?

## Specs

| spec | what |
|---|---|
| 01-type-function-basics | top level: quoted / bare results, several parameters, nesting, value arguments, def-parameter, list types built from a parameter |
| 02-type-positions | def-type, handle elements, struct member, signatures, scratch element, in a kernel body's c-t-asserts |
| 03-templates | (unsigned-of T) in a templated function's signature and body, and in a templated def-type; SKIP-WITH BUG 229 |
| 04-def-constraint | constraints at top level and in a template body; calling predicates, type functions, constraints |
| 05-hoist-metal | TEST-HOIST[L0]: buffers typed by a type function, type-max of one |
| 07-constraint-helpers | (Q2) type-has-prop? and is-substitutable-for?, and constraints built from them in a template body |
| 06-same-as-spelled.unit.lisp | IR byte-identical to the spelled program; no trace of the type function |
| errors/01-17 | D5-D7 refusals, each naming its positive control |
| errors/18-19 | (Q2) an unquoted member name; a non-type argument to is-substitutable-for? |

Every positive spec was checked first as a **twin** with the type functions resolved by hand
(put_temp_files_here/240/twins): all compile, plain and --differentiate (03's twin uses separate
functions, as the template cannot be spelled without one).  06's compare was positive-controlled by
compiling the spelled program twice (identical).  Before implementation every 240 spec fails (the forms
are unknown).

## Decision log

- 2027-01-01  Specs written.  Found on the way, logged, not 240's: BUG 232 (type-max in a differentiated
  kernel is refused -- 02 keeps it out), BUG 233 (`widen` user function shadowed by the built-in -- the
  specs' function is `widen-it`).  BUG 229 also hits an identity template at int and long, so 03 skips
  --differentiate.  A def-parameter name is a C identifier (`ACC_BYTES`, not `ACC-BYTES`).
- 2027-01-01  Chris: Q1 yes -- `return-type-of`, `type-signature-of`, `is-type-of` move to
  future-directions (decided earlier, overlooked in the doc); the doc edits are part of 240's doc step.
  Q2 yes -- `type-has-prop?` and `is-substitutable-for?` come back with def-constraint; `has-overload?`
  stays in future-directions.  Q4 -- BUG 233 is separate, not 240's.  Q3 -- shown the three calling
  forms (top-level c-t-assert, template-body c-t-assert, and type-is refusing a two-parameter
  constraint); awaiting his confirmation.  `(type-is (T U) #'same-size?)` noted as a 242 question.
- 2027-01-01  Q2 specs: 07-constraint-helpers, errors/18-19.  `type-has-prop?` answers what `(name~ v)` reads:
  struct / record members, a handle's properties (length, element-type, ...); a scalar has none.
  `is-substitutable-for?` calls the compiler's own check (src/types/hierarchy.lisp:76, the one argument
  passing uses): equal types, else up the derivation graph.  future-directions' table spells :subst
  :pass-derived / :pass-orig; the compiler takes :descendant / :ancestor -- the spec uses today's, and the
  doc step must update the table when it moves back.
- 2027-01-01  Implemented.  Found on the way: the autodiff pre-pass parses declared types before the walk
  (so type functions are pre-registered, provisionally); a handle result must stand as its spelling (D8, the
  spelling rule); the metadata and hoist keep templated-alias expansions unparsed (resolved there too).  BUG 234
  logged (a template whose parameter does not reach its result gets a _GRAD call never generated -- 03 hit it
  alongside 229).  is-substitutable-for? reuses the compiler's own check.  ci-stop.txt -> 240-def-type-function.
  Docs: ideal_001 (def-type-function and def-constraint ✅; Q1's three forms gone; index), future-directions
  (def-constraint and its two helpers out, has-overload? stays, is-type-of noted), writing-crisp section 24,
  crisp-curios.
- 2027-01-01  FOLDED (Chris: "go for it") by script, put_temp_files_here/240-fold/fold.py.  The new functions went
  to the end of src/analysis/compile-time.lisp; every overlay wrapper was merged INTO its original (no
  `*240-original-*` defvars survive): %ct-type-spec-of, %ct-eval-call, register-238-compile-time-analyzers
  (compile-time); %type-accessor-form-p, resolve-type-accessor (types/hierarchy); canonicalize-type-specifier
  (types/validation); parse-type-specifier, register-function-signature, %220-expand-template-alias-application
  (environment); %resolve-handle-element-accessor, parse-kernel-signature (macros); parse-struct-member-spec
  (structs); %type-extreme-scalar-info (analysis/ops); %scratch-tensor-canonical-spec (analysis/structs);
  %pre-register-differentiable-fns (analysis/core); %220-specialization-name (metadata).  Files loaded before
  compile-time.lisp reach 240 only through functions (%240-refuse-function-name-clash, %240-resolve-member,
  %240-resolve-kernel-declares, %240-remember-spelling), never a special variable -- a free reference to a
  defvar in a later file is an undefined-variable WARNING.  Overlay emptied before testing.  Verified: build clean
  (0 warnings, no undefined 240 function); IR corpus folded240 vs after240 (the overlay build): 2806 jobs, 0
  changed (file-set differences: my two hand reruns in after240, and one llvm-as temp-file race in 087/06,
  identical rerun alone); unit 399/399; negative 617/617; E2E 240 25/25 plain and --differentiate (metal
  buffers exact, 06 unit passing), 238 16/16; reference / call graph / globals / specials regenerated.

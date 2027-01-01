# Endeavour 238: compile-time evaluation

**Status (2027-01-01): implemented; BUG 114 fixed.**  Specs 01-06 + 07 (unit) + errors/01-10 green on PTX and
SPV; every one of the 95 positive assertions is live (flipping any one fails the compile).  Suites: see
*Verification* at the end.

Branch `c-t-evaluations`.  First of three:

| # | Endeavour | What it gives |
|---|---|---|
| **238** | **c-t-evaluations** (this) | One compile-time evaluator.  Built-in type predicates, compile-time `sizeof`, comparisons, `cond`/`if`/`and`/`or`/`not`.  `c-t-assert` and `c-t-output` go through it, in a body too (fixes BUG 114). |
| 240 | def-type-function | `def-type-function` and `def-constraint`: named functions in the evaluator.  A type function usable in a type position with concrete types. |
| 242 | type-constraints | `type-is` / `value-is` checked at every template instantiation; type functions resolved inside templates after substitution; the existing code that wants constraints uses them. |

Agreed with Chris on 2027-01-01 (before the branch):

1. The evaluator is a **restricted interpreter**, not Lisp `eval` and not a compiled Lisp `defun`.  A fixed
   set of forms, no recursion: Crisp stays non-Turing-complete and every evaluation terminates.
2. Types are spelled **the way Crisp spells them today**; the design doc's older spellings are updated to
   match.
3. Compile-time `sizeof` of a struct uses **the same layout codegen uses**, padding included, asserted
   against the IR.  `sizeof` of a storage handle is refused.
4. A type function may take **several** parameters (`(def-type-function f (T U) ...)`); docs updated.

## Where we are (surveyed 2027-01-01)

- `c-t-assert` ([src/macros.lisp:1983](../../../src/macros.lisp)) expands to
  `(eval-when (...) (unless ,condition (error ...)))`: **raw Lisp `eval`**.  At top level it runs.  Inside a
  body `analyze-eval-when` ([src/analysis/control.lisp:2610](../../../src/analysis/control.lisp)) turns it
  into a void literal without evaluating it: **BUG 114**.  It takes exactly one message, while the doc
  (chapter 41) promises `<expr1> ... <exprN>`.
- `c-t-output` ([src/macros.lisp:104](../../../src/macros.lisp)) `eval`s each argument at macro-expansion
  time, printing `<x is not known at compile time>` for one that fails.
- The in-body asserts in the spine are therefore **vacuous**: 009/05, 010/11, 015/cell-02-props,
  064/tensor-02-props, 066/02, 066/06 (BUG 114 lists these), and 222/04 (written after it).  Several call `type-equal`, **which does
  not exist** as a Crisp function (only the Lisp `type-equal-p`).  008/errors/c-t-assert-fail passes on an
  unrelated type-mismatch message.  `tests/adversarial/compile-time/adv-022-ct-assert-in-body.crisp` is the
  KNOWN-ISSUE.
- `sizeof` is a runtime expression: `analyze-sizeof-expression` makes a `semantic-sizeof`, codegen emits
  `llvm-size-of`.  There is no compile-time integer for it.
- The generated predicates: `def-enumeration` makes a Lisp `(defun is-XXXX? (x) ...)` over values
  ([src/enums.lisp:27](../../../src/enums.lisp)); `def-struct` and `def-derived-type` make `is-XXXX?` too.
  Top-level `(c-t-assert (is-color? :red) ...)` works only because Lisp `eval` calls that defun.
- The doc's vocabulary for compile-time type questions (index, chapter 63): `type-of`, `is-type-of`,
  `type-equal`, `return-type-of`, `type-signature-of`, `sizeof`, the `is-XXXX?` family, property accessors
  `element-type~`, `address-space~`, `align~` ...  None of the first five exists in the analyzer.

### Step 1 probe (2027-01-01, `put_temp_files_here/238/probe5.crisp`, the built compiler)

- `c-t-output` in a body can evaluate **none** of the compile-time facts:
  - `(element-type~ c)`, `(address-space~ c)` on a `(cell long)`;
  - `(element-type~ v)`, `(address-space~ v)`, `(align~ v)` on a `(vector float :address-space :local)`;
  - `(sizeof float4)`.

  All of them print `<... is not known at compile time>`.  Lisp `eval` sees neither the variables nor
  Crisp's accessors.
- A `:c-t` record member with a value becomes a **global macro that ignores its argument**
  ([src/macros.lisp:1631](../../../src/macros.lisp) `%generate-struct-accessor`).  So ct-eval must answer
  `(prop~ x)` from **x's type** (the record definition's `:c-t` member, the instantiated type's
  arguments), not by expanding the accessor.
- A body's `c-t-output` prints at **macro-expansion**, and more than once:

  | | plain | `--differentiate` |
  |---|---|---|
  | a `def-function` body | 1 | 2 |
  | a `def-kernel` body | 2 | 4 |

  On ct-eval, a c-t form is evaluated when its body is **analyzed**.  The rule (D8): print once per
  (form, instantiation) per compile, and never from an adjoint copy.
- Side observation: a `def-kernel` naming an **undefined type alias** (`in-vec` without its `def-type`)
  fails with *"The lists of keys and data are of unequal length."*  It is a pairlis inside the compiler,
  not a message about the type.  Log as a bug; not 238's.

## The surface (proposed; Chris to bless the names)

`(c-t-assert <test> <expr>...)` and `(c-t-output <expr>...)`, at top level and in any body, evaluate with
**ct-eval**.  The same evaluator is what 240's type functions and 242's constraints run on.

(The surface as built is in the design doc, *What the compiler can evaluate*, chapter 41.  Differences from
this proposal: equality is Crisp's `=` / `!=` -- `eq` / `equal` / `/=` are refused as they are at run time --
and `=` compares types too; `type-equal` stays as the doc's name.)

**Values** the evaluator knows: integers, floats, booleans (`true`/`false`; Lisp `T`/`NIL` inside), keywords
(enum literals, address spaces), strings (messages only), and **types**.

**A type** is any type spelling Crisp accepts today: `float`, `uint`, `float4`, `(complex half)`,
`(vector float)`, `(array float 8)`, a struct, a derived type, a qint, a microfloat block ...  Spelled bare
where a type is expected (`(sizeof float)`, `(is-integer? uint)`) and quoted anywhere (`'long`, as the
existing specs write it).

**Reading the program**

| Form | Gives |
|---|---|
| `(type-of x)` | the type of variable `x` (in a body).  A bare runtime variable where a value is wanted is refused: *"x is a runtime value; did you mean (type-of x)?"* |
| `(element-type~ v)` `(address-space~ v)` `(align~ v)` ... | the property, when the handle's type fixes it (it always does for these). |
| a def-parameter name | its value (230: always a literal). |
| a `:c-t` struct property accessor on a variable | its compile-time value (009/05, 010/11). |

**Built-in predicates** (types in, boolean out)

| Predicate | True for |
|---|---|
| `is-scalar?` | a base numeric type: the integers, the floats, half/bfloat16, qints?  (decision D3) |
| `is-integer?` | the signed and unsigned integers (and a qint?  D3) |
| `is-floating-point?` | float, double, half, bfloat16 (microfloat block?  D3) |
| `is-signed?` | the signed integers and the floats |
| `is-hardware-vector?` | `float4`, `long2`, ... |
| `is-orderable?` | types with `<` and `>`: the scalars; not complex, not hardware vectors |
| `is-complex?` | `(complex T)` (224) |
| `is-struct?` `is-record?` `is-enumeration?` | by category |
| `is-storage-handle?` | cell, vector, matrix, tensor, soa-vector, array? |
| `is-address-space?` `is-XXXX?` (generated) | as today, on values |
| `type-equal` | same type after aliases resolve (`type-equal-p`) |

`is-numeric?` is dropped in favour of `is-scalar?` (the doc's own "<-- replace with is-scalar?").

**Arithmetic and logic**: `+ - * /` (integer `/` truncates, as Crisp's), `min max`, `= /= < <= > >=`, `eq`
`equal` (kept: the spine uses them), `and or not`, `if`, `cond` (with Crisp's `else`), `let`.

**`sizeof`** in the evaluator is an integer: the ABI size from LLVM's own target data for the type codegen
would emit (D4).  `(sizeof float4)` 16, `(sizeof (complex half))` 4, a struct with its padding.

Not evaluable -> `c-t-assert` refuses to compile naming the sub-form (chapter 41 already says so);
`c-t-output` prints `<form is not known at compile time>` as today.

## Decisions for Chris

- **D1** The names above: `type-of`, `type-equal`, `is-scalar?` (dropping `is-numeric?`), the category
  predicates.  `return-type-of` / `type-signature-of` / `is-type-of` from the index: in 240 with the
  functions, or future-directions?  (Default: 240 looks at them; not 238.)
- **D2** `c-t-assert` and `c-t-output` become **analyzers** (like `sizeof`), no longer Lisp macros that
  `eval`.  At top level the compile-files walk hands them to the same evaluator.  They are macros today, so
  this is a src edit, not an overlay (default: I edit src directly and say so; CLAUDE.md asks for macros to
  go through you -- your call).
- **D3** Where qints, microfloat blocks and `bool` fall in the predicates.  Default: a qint is
  `is-integer?` and `is-scalar?` (it is an integer at heart, 205); a microfloat block is neither scalar nor
  floating-point (it is a record); `bool` is scalar but not integer.
- **D4** `sizeof` through LLVM's `LLVMABISizeOfType` with the target's data layout (PTX and SPV), so the
  compile-time number IS codegen's number -- reuse, not a second layout computation.  Verified by a unit
  comparing it with the emitted IR for a set of types.
- **D5** `c-t-assert` takes `<test> <expr>...` as the doc says (today exactly one message).  Both forms
  keep working.
- **D6** What an in-body `c-t-assert` sees in a **template** body: the instantiated types.  That is 242's
  real consumer, but it falls out here for free (the analyzer sees instantiated bodies), so 238 tests it.
- **D7** Under `--differentiate`, the _GRAD function's copy of a body must not re-fire an assert against
  adjoint types.  Default: c-t forms are evaluated in the primal only and dropped from the adjoint.
- **D8** `c-t-output` prints once per (form, instantiation) per compile.  A template body prints once for
  each distinct instantiation: that is the useful behaviour for templates.

## Steps

1. **Probe.**  What do `(element-type~ v)`, `(address-space~ v)`, a `:c-t` accessor and `(sizeof T)`
   analyze to today; where top-level forms go; whether two-pass compiles (BUG 211) analyze a body twice,
   which would print `c-t-output` twice.  Findings into this doc.
2. **Specs red** (below), the in-body vacuous asserts made real, adv-022 moved into the spine.
3. **ct-eval** in a new `src/analysis/compile-time.lisp` (new file, so src -- no overlay to fold):
   values, types, the forms, the predicates, `sizeof`.  Unit tests per predicate and per form, with a
   positive control for each refusal.
4. **c-t-assert / c-t-output** on ct-eval, top level and body (D2, D5).  BUG 114 closed; adv-022 green.
5. **The vacuous specs**: each either passes for real or is fixed to say what it meant (e.g. `type-equal`
   now exists).  008/errors/c-t-assert-fail gets its true CHECK-FAIL.
6. **`--differentiate`** on every new spec (D7); error specs positive-controlled.
7. **Docs**: chapter 41 (`c-t-assert`, `c-t-output`), a new "Compile-time evaluation" section listing the
   vocabulary, the type-constraints index, `writing-crisp.md`, `crisp-curios.md` if it earns a line.
   Status CSV rows.
8. **Definition of done**, ci-stop.txt to 238.

## Specs (to write in step 2)

```
01-ct-assert-literals            ;; (= 1 1), (< 2 3), and/or/not, cond/else -- top level and in a body
02-ct-assert-in-body-fires       ;; errors/: a false in-body assert stops compilation (was adv-022)
03-type-predicates               ;; every built-in predicate, true and false cases, bare and quoted types
04-sizeof                        ;; scalars, hardware vectors, complex, array, a padded struct, in arithmetic
05-type-of-and-properties        ;; (type-of x), element-type~ / address-space~ / align~ of handles
06-def-parameter-values          ;; (c-t-assert (<= BLOCK 1024)) with -D overrides
07-template-bodies               ;; an in-body assert sees the instantiated T (D6)
08-ct-output                     ;; c-t-output of types, sizes, predicates; unknown forms noted
errors/ not-evaluable            ;; (c-t-assert (< x 3)) with runtime x -> names x, suggests type-of
errors/ sizeof-of-handle         ;; refused
errors/ message-with-exprs       ;; the message's extra expressions appear in the error
```

## What was built

- **src/analysis/compile-time.lisp** (new; in crisp.asd after analysis/structs):
  - `ct-eval`, the interpreter.  Values are integers, floats, T / NIL, keywords, strings and `ct-type`
    (a parsed type spec).
  - `%ct-property` answers `(prop~ x)` from x's record definition, `(MEMBER TYPE :c-t VALUE)`.
  - `%ct-sizeof`: `LLVMABISizeOfType` under the module's data layout.  At top level there is no session, so it
    binds a temporary one around a temporary module.  Types belong to the context and a struct's type is cached
    on its definition, so codegen reuses it.
  - The predicates, `%c-t-form` (the top-level entry), `analyze-c-t-form` (the body entry) and
    `%238-strip-c-t-forms` (the AD path).
- **src/macros.lisp** (D2, edited in src): `c-t-assert` and `c-t-output` expand to `(%c-t-form 'form)`.
- **Overlays**:
  - `initialize-expression-analyzers` (src/analysis/core.lisp): also `register-238-compile-time-analyzers`,
    which resets what c-t-output printed, once per compile.
  - `anf-transform` (src/anf-transform.lisp): strips c-t forms first (D7).
  - bindings (src/llvm-bindings.lisp): `LLVMCreateTargetData`, `LLVMDisposeTargetData`, `LLVMABISizeOfType`.
- **Spine updates** (the asserts BUG 114 made vacuous, now real):
  - 009/05, 010/11, 222/04: `equal` / `eq` -> `=`.
  - 008/test-enums: the `is-access?` asserts named an enumeration Crisp no longer has -> `is-align?`.
  - 008/errors/c-t-assert-fail: its true CHECK-FAIL.
  - adv-022 graduated to errors/02, and tests/adversarial/issues.md moved it to Resolved.

## Verification

- **Every positive assertion is live**: `put_temp_files_here/238/flip_each.py` flips each of the 95 (test ->
  (not test)); all 95 then fail the compile with "Compile-Time Assertion Failed".
- **No code**: PTX with and without the c-t forms is byte-identical for 01, 04 and 06.  For 03 the c-t version
  also carries `complex double`'s accessor functions.  Its top-level `(sizeof (complex double))` instantiates
  the type, and any mention of a complex type does that; the stripped version carries `complex half`'s for the
  same reason.  Logged, not changed.
- **sizeof = codegen's number**: 03's final PTX and SPV store 16 12 16 4 8 28 (pad-il, pad-ci, float3,
  (complex half), long, (array float 7)), the values its compile-time asserts claim.
- **Print-once**: 07 (unit) -- every kind of value, a kernel body once (was 2), once under --differentiate (was
  4), one line per instantiation.  Positive control: with print-once disabled it fails.
- **--differentiate**: 01, 02 and 05 green.  03, 04 and 06 fail the same way with every c-t form stripped:
  BUGs 228 / 230 / 229, each a SKIP-WITH[--differentiate] naming it.

## Decision log

- 2027-01-01  Three endeavours (238 / 240 / 242); interpreter, today's type spellings, codegen's layout for
  `sizeof`, several-parameter type functions -- agreed with Chris.
- 2027-01-01  `def-constraint` comes back from future-directions in 240 if it is as cheap as it looks
  (a type function returning a boolean); Chris: nice-to-have, leave it out if hard.
- 2027-01-01  D1-D8 confirmed by Chris ("Confirmed"), D2 as its default: the macros edited in src.
- 2027-01-01  Equality is Crisp's `=` / `!=` (writing-crisp: "One equality, ="), extended to types; `eq` /
  `equal` refused with the runtime's message.  The spine's vacuous asserts used Lisp's, and were updated.
- 2027-01-01  c-t forms on the AD path are STRIPPED (D7), not passed through.  Passing them whole cannot work:
  the backward walk reads a two-element statement as a (var expr) binding.  The forward analyzes the original
  body, so each assert still runs once, in the primal.
- 2027-01-01  A type a c-t form names is instantiated like any other mention (complex brings its accessors).
  Left as is; a side-effect-free "peek" would be new machinery for no failing case.
- 2027-01-01  sizeof is NOT a skip-list entry for BUG 228: it is a value (a constant), and the skip list is for
  non-values.
- 2027-01-01  FOLDED (put_temp_files_here/238-fold/fold.py).  initialize-expression-analyzers ->
  src/analysis/core.lisp; anf-transform -> src/anf-transform.lisp; the three LLVM bindings ->
  src/llvm-bindings.lisp.  Both overlays emptied.  IR corpus before / after: 2795 jobs, 0 changed.  Unit 399/399,
  negative 598/598, the c-t directories plain and --differentiate green.  compile-time.lisp went to CRLF like
  the rest of src, which made the source-hygiene test catch a docstring line ending in `~`; rewrapped.

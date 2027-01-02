# Endeavour 240: def-type-function (and def-constraint)

Branch `def-type-function`.  Started 2027-01-01.  The second of three:
[238 c-t-evaluations](../238-c-t-evaluations/c-t-evaluations.md) (the evaluator, FOLDED) -> **240** ->
[242 type-constraints](../242-type-constraints/type-constraints.md) (`type-is` / `value-is`).

STATUS: TDD specs written (below), nothing implemented.  The decisions D1-D9 are what the specs encode;
Q1-Q4 are open for Chris.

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

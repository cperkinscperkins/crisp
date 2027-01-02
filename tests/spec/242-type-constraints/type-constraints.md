# Endeavour 242: type constraints

SKETCH -- written 2027-01-01 at the start of 238 so the three endeavours are seen together.  Not started.
Builds on [238](../238-c-t-evaluations/c-t-evaluations.md) (the evaluator) and
[240](../240-def-type-function/def-type-function.md) (type functions, `def-constraint`).

## Where it starts from

`with-template-type` already parses `(declare (type-is ...) (value-is ...))` into each template's
`constraints` slot ([src/templates.lisp:112](../../../src/templates.lisp),
[src/struct-definitions.lisp:42](../../../src/struct-definitions.lisp)).  Nothing reads it: a constraint is
accepted and ignored today.  `get-template-signature` takes the first template of the right arity ("For
now, just take the first match").

## What it gives

- `type-is` and `value-is` **checked at every instantiation path**: explicit `gen-XXXX`, inference from a
  call, the `(<T> ...)` sugar, templated `def-struct` / `def-record` / `def-kernel` /
  `def-grid-function` (BUG 168's path).  A failure names the template, the parameter, the predicate and
  the type it was given.
- Predicates: 238's built-ins, the generated `is-XXXX?`, 240's `def-constraint`s.
- **Type functions inside templates**, resolved after substitution: `(=> (unsigned-of T))`, a
  `let` type, a conversion target.
- **Inference rule**: `T` cannot be inferred back through `(unsigned-of T)`.  An argument typed that way
  needs an explicit `gen-`, with an error that says so.
- The code that already wants constraints uses them: spec 170's illustrative `type-is`; `(complex int)`
  (224 documents that it instantiates); the sort / fft / complex preludes where a constraint says what a
  comment says today.

## Design questions seen so far

- The design doc's appendix `average-pool` combines constraints: `(declare (value-is A #'is-alignment?) (or
  (type-is T #'is-scalar?) (type-is T #'is-quantized-int?)))`.  So `or` (and `and`?) over `type-is` clauses,
  and the predicates `is-alignment?` (the `align` enumeration's generated one is `is-align?`) and
  `is-quantized-int?` (238 has no such predicate; a qint is `is-integer?`).  Decide the spellings.
- 240 allows several-parameter constraints, e.g. `(def-constraint same-size? (A B) ...)`.  As the doc spells
  it, `(type-is T #'pred)` gives the predicate one type, so it refuses `same-size?`; those are used through
  c-t-assert.  Should type-is accept `(type-is (T U) #'same-size?)`?  (Raised 2027-01-01, 240 Q3.)

## Risks

- Template inference and mangling (BUGs 220-225 lived there).
- `--differentiate`: gradient instantiations use promoted adjoint types; a constraint must not refuse
  those wrongly.

## Probably future-directions (decide when it starts)

- **Choosing between templates by constraint** (same name, integer body and float body).  The doc promises
  refusal, not selection; selection brings ambiguity rules and interacts with inference.
- A compile-time `if` whose untaken branch need not type-check ("static if").  238's evaluator makes the
  condition easy; the branch pruning before analysis is the hard part.
- `has-overload?`, `type-has-prop?`, `is-substitutable-for?` (index only, not in the chapter).

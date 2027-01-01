# Endeavour 240: def-type-function (and def-constraint)

SKETCH -- written 2027-01-01 at the start of 238 so the three endeavours are seen together.  Not started.
See [238's plan](../238-c-t-evaluations/c-t-evaluations.md) for the evaluator this builds on.

## What it gives

- `(def-type-function name (T ...) body)`: a named function in 238's evaluator, evaluated at compile time
  only, returning a **type**.  Several parameters allowed (agreed 2027-01-01; the doc says one).  No
  `declare` block.  It cannot define types or instantiate anything (chapter 7).
- `(def-constraint name (T ...) body)`: the same, returning a **boolean**; usable wherever a built-in
  predicate is (`c-t-assert` now, `type-is` in 242).  Back from future-directions if it stays this cheap
  (Chris: nice-to-have).
- Either may call the built-ins and other type functions / constraints; **no recursion**, direct or mutual
  (refused at definition, or at the first call that would recurse).
- A type function call in a **type position with concrete types** resolves to its type: `let` types,
  `declare` return types, conversion targets, `make-scratch-XXXX` element types.  Resolved through
  `resolve-type-accessor` in src/types/hierarchy.lisp ("the one registry a future def-type-function would
  fill"), beside `(accum T)`, `(base T)`, `(scale T)`.

```
(def-type-function unsigned-of (T)
  (cond ((<= (sizeof T) (sizeof uint)) 'uint)
        (else 'ulong)))

(def-constraint fits-in-32? (T) (<= (sizeof T) 4))
```

## Open questions for when it starts

- The doc's `return-type-of`, `type-signature-of`, `is-type-of` (index): here, or future-directions?
- How a type function's result is mangled into names (a kernel taking `(vector (unsigned-of int))`).
- Errors: a type function that returns a non-type; a constraint that returns a non-boolean; a call with the
  wrong arity; a name clash with a built-in predicate or a struct's `is-XXXX?`.
- Does a type function in a **kernel** signature survive the hoist and the C API reflection unchanged
  (it should: it is resolved before either sees it)?

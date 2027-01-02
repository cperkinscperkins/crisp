# def-type-function ✅


 `def-type-function` is not a regular function.
A type function takes types (or compile-time values) and returns a type. That's it. Having such is just
useful enough to make certain macro and meta-programming tasks possible and palatable. It does not require
a `(declare ..)` block.

Type functions are evaluated at compile time (only), by the evaluator `c-t-assert` uses (see *What the
compiler can evaluate*). They cannot perform other actions like defining types or generating
specializations.

```
;; -- unsigned-of --
(def-type-function unsigned-of (T)
  (cond ((<= (sizeof T) (sizeof uint)) 'uint)
        (else 'ulong)))

(def-type counts-t (vector (unsigned-of int) :address-space :global :align :compact))

(with-template-type (T)
  (def-function top-of (x)
    (declare #'(T => (unsigned-of T)))
    (type-max (unsigned-of T))))
```

- **The body** is what the compile-time evaluator runs: `cond` / `if` / `let`, `sizeof`, the type predicates,
  `def-parameter` values, other type functions and constraints.  The last form's value is the result.  A type is
  returned bare (`uint`) or quoted (`'uint`).
- **A type spelled as a list** in the body is built from the parameters: `(complex T)`,
  `(vector T :address-space :global :align :compact)`.
- **Parameters**: any number.  An argument is a type or a compile-time value (an integer, a keyword, a
  `def-parameter`).  A runtime variable is not; `(unsigned-of (type-of x))` is.  Crisp symbols are
  case-insensitive, so a `let` local named `a` hides a parameter named `A`.
- **Where a call can stand**: wherever a type can -- a `def-type`, a handle's element type, a struct member, a
  signature, a scratch element type, `sizeof`, `type-min` / `type-max`.  In a template it is resolved per
  instantiation.  It is resolved before anything else sees it: the kernel, its metadata and its hoist are those
  of the program written with the resolved types.
- **Refused**: recursion (direct, or through other type functions and constraints); a result that is not a
  type; the name of a built-in, a type, a function, or a generated `is-XXXX?`; a second definition.


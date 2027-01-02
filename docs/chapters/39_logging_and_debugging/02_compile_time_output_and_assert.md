# Compile Time Output and Assert ✅


#### `c-t-output`  ✅

`(c-t-output <expr1> ... <exprN>)`
"c-t" stands for "compile time".  This variadic form takes a series of expressions, evaluates them at compile
time and prints them when compiling, separated by spaces.  It can appear at top level or in any body.  This can
be particularly handy when used with `macroexpand` or `macroexpand-1`.  If any of the expressions is not
evaluable at compile time, that is merely noted in its place: `<x is not known at compile time>`.

In a body it prints once for each instantiation: a template body prints a line for each type it is instantiated
with, and the compiler's second pass and the gradient kernel (`--differentiate`) print nothing again.

```lisp
(with-template-type (T)
  (def-function twice (x)
    (declare #'(T => T))
    (c-t-output "twice of" T "size" (sizeof T))    ; twice of float size 4
    (+ x x)))
```

#### `c-t-assert` ✅

`(c-t-assert <testExpression>  <expr1> ... <exprN>)`
This is akin to `static_assert` from C.  The `<testExpression>` is evaluated by the compiler and must be `true`
or `false`.  If it is true the compilation continues undisturbed.  If it is false, the compiler errors and
ceases compilation.  The remaining arguments are output along with the error, separated by spaces, each
evaluated at compile time; one that is not evaluable at compile time is noted in the output.

If `<testExpression>` is not evaluable at compile time, that is a compilation error naming the part that is
not.  A variable's *value* is never known at compile time -- its *type* is: `(c-t-assert (< x 3) ..)` is refused
with *"x is a runtime value; did you mean (type-of x)?"*.

`c-t-assert` works at top level and in any body.  In a template body it is checked for every instantiation,
with the template's types bound:

```lisp
(def-parameter BLOCK 256)
(c-t-assert (<= BLOCK 1024) "BLOCK must be at most" 1024 "and it is" BLOCK)

(with-template-type (T)
  (def-function twice (x)
    (declare #'(T => T))
    (c-t-assert (is-floating-point? T) "twice needs a floating-point T")
    (+ x x)))
```

#### What the compiler can evaluate ✅

`c-t-assert`, `c-t-output`, `def-type-function` and `def-constraint` share one compile-time
evaluator.  It is deliberately small: a fixed set of forms and no recursion, so every evaluation finishes.  It
speaks Crisp, not Lisp.

- **Values**: integers, floats, the typed literals (`100ul`, `0.5h`), `true` / `false`, keywords (`:global`,
  enumeration members), strings (in messages), and **types**.
- **Types** are spelled as anywhere else in Crisp: `float`, `float4`, `(complex half)`, `(vector float)`,
  `(array float 7)`, a struct, a derived type, a qint.  Bare where a type is expected (`(sizeof float)`), or
  quoted (`'long`).
- **Forms**: `+ - * /` (`/` truncates two integers, as Crisp's does), `min max`, `< <= > >=`, `=` and `!=` (on
  numbers, keywords and types), `and or not`, `if`, `cond` (with `else`), and `let` (sequential, as Crisp's).
  `eq`, `eql`, `equal` and `/=` are refused, as they are at run time: use `=`.
- **Reading the program**: `(type-of x)` is the type of variable `x`; a storage handle's properties --
  `(element-type~ v)`, `(address-space~ v)`, `(align~ v)`, `(num-dims~ v)` -- are known at compile time, as is
  a struct's own `:c-t` member.  A `def-parameter` is its value.
- **`(sizeof T)`** is the byte size of `T`, padding included -- exactly what the generated code uses:
  `(sizeof float3)` is 16.  A storage handle has no compile-time size: `(sizeof (element-type~ v))` is its
  element's.
- **Type predicates**, each taking a type:

| Predicate | True for |
|---|---|
| `is-scalar?` | the integers, the floats, `bool`, and a qint or derived type built on one |
| `is-integer?` | the signed and unsigned integers and a qint; not `bool` |
| `is-floating-point?` | `half`, `bfloat16`, `float`, `double` |
| `is-signed?` | the signed integers and the floats |
| `is-hardware-vector?` | `float4`, `long2`, `uchar3` ... |
| `is-orderable?` | types with `<` and `>`: the scalars but `bool` |
| `is-complex?` | `(complex T)` |
| `is-struct?` / `is-record?` / `is-enumeration?` | by what defined the type |
| `is-storage-handle?` | cell, vector, matrix, tensor, soa-vector |
| `type-equal` | the same type once aliases are resolved (`=` on two types says the same) |

  The predicates `def-enumeration`, `def-struct` and `def-derived-type` generate (`is-color?`, ...) work too:
  an enumeration's on a value (`(is-color? :red)`), a struct's or derived type's on a type.
- **Your own**: a `def-type-function` or `def-constraint` is called like a built-in, as are the constraint
  helpers `type-has-prop?` and `is-substitutable-for?` (see *def-type-function* and *def-constraint*).


# Other Basic Types


#### bool  ✅  
- `bool` is a type: a `let` binding, a parameter, a return type, a struct field, and a kernel argument.
- its values are `true` and `false`.  A comparison (`<` `>` `<=` `>=` `=` `!=`) is a `bool`.
- where a condition is expected (`if` `when` `unless` `cond` `and` `or` `not`), any zero *integer*
  puns as `false` and any non-zero integer as `true`.
- a float is NOT a condition -- it is refused.  Write the comparison you mean, `(> x 0.0)` or `(!= x 0.0)`.
- `nil` in runtime code puns as `false` (macros produce it: a compile-time switch that computed to NIL).
  `T` is refused -- it is the template type name; write `true`.
- `(not x)` takes a bool or an integer and returns a bool.  It is `(= x 0)`.
- a bool widens implicitly to `int` / `uint` / `long` / `ulong`, as in C: `(+ 1 (> x 0))`, an int
  parameter, an int struct field.  The other way is explicit: `(to-bool x)` -- an int passed to a
  bool parameter is a type error.  Arithmetic on two bools happens in `int`.
- in codegen a bool is a 4-byte integer that is always exactly 0 or 1.  A bool KERNEL argument is a
  4-byte int at the ABI (`int32_t` in a launcher), normalized to 0 / 1 on entry, so a caller may pass
  any non-zero value for `true`.
- under `--differentiate` a bool is an active scalar, like an int: it gets a promoted `float`
  gradient (a mask's gradient, `(* x (to-float m))` -> d/dm = x).  The operations that TEST a value --
  comparisons, `not`, `to-bool` -- are piecewise constant and pass no gradient to their inputs.
- containers of bool (cell / vector / matrix / tensor) are not supported yet 📝 -- their element size
  is undecided (`torch.bool` is 1 byte).  Use an int or uchar element holding 0 / 1.


#### symbols ✅

Common Lisp has a symbol type and it is repelete with them. Crisp does not support these
in the runtime. Note that the only known implementation of Crips uses Common Lisp 
for macro evaluation. And, so, in that context, symbols are allowed.

You'll also see that types are passed to macros, they are usually quoted like symbols (`'int`).

But as a general rule, symbols are not support in Crisp and the compiler will error if you
try to use them in runtime code. See `keyword symbols` below for the exception to this rule.

#### keyword symbols ✅

keyword symbols (`:some-key` ) ARE supported, but are only usable as values if
they appear in an enumartion. 
(Note, they don't need to be in an enumeration if they are simply function parameter keys)

                            
#### higher order functions ✅
`#'someFunction` are supported. But must be compile-time determinable.  See [Higher Order Functions](#higher-order-function-operations)




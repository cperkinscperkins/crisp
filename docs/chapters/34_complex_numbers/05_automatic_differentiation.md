# Automatic differentiation ✅


A complex differentiates as a struct of two reals: the gradient of a complex is
$(\partial L/\partial a, \partial L/\partial b)$, held in the shadow struct `complex_ADJ`.  For a
real-valued loss this is PyTorch's convention ($\lvert z\rvert^2$ has gradient $2z$); JAX's differs
by a conjugate.  The gradient of a vector of complex is a vector of `complex_ADJ`, of a `soa-vector`
a `soa-vector` of it.

Under `--differentiate`, complex values are scalarized before the backward walk: each complex local
becomes two reals, and every template function or operator that takes or returns a complex (all of
the prelude, and your own templates) is inlined.  So `(magnitude (* z w))` differentiates like the
real arithmetic it stands for.  Not differentiated, with a message: a complex element passed whole to
a plain (non-template) `def-function` -- write it as a template, or pass members; a `cell` of a
complex; `(m~ t i j)` on a rank-N tensor; a template of your own whose body names `T` (say
`(as T 0.5)`) called on a complex built in the kernel from real variables, where nothing fixes `T` --
write the constant as a plain `0.5`, which takes its type from the operand it meets.


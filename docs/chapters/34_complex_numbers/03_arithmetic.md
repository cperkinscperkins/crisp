# Arithmetic ✅


`+ - * /` work on complex operands, and on a complex and a real (of the same `T`) in either order;
`(- z)` negates.

```lisp
(let ((q (/ (+ (* z z) (* 2.0 z)) w)))      ; (z^2 + 2z) / w
  (magnitude q))
```

This is a general rule, not a special case for complex: **an arithmetic operator or math function
with a struct operand of type `S` calls the function named after `S` and the operation** --
`S-add`, `S-sub`, `S-mul`, `S-div`, `S-neg` (unary `-`), `S-exp`, `S-log`, `S-sqrt`, `S-sin`,
`S-cos`, `S-abs` -- with `S-<op>-scalar` / `S-scalar-<op>` when a real is on the right / left.
The prelude defines `complex-add`, `complex-mul`, `complex-scalar-mul`, ...; a struct of your own
(dual numbers, quaternions) gets operators the same way:

```lisp
(def-struct dual (v float) (d float))
(def-function dual-mul (x y)
  (declare #'(dual dual => dual))
  (make-dual :v (* (v~ x) (v~ y)) :d (+ (* (v~ x) (d~ y)) (* (d~ x) (v~ y)))))
;; now (* x y) on two duals calls dual-mul
```

On primitive operands the operators lower directly, as always -- `(def-function + ..)` is still
refused (see [Function Overloading](#function-overloading-)).  A missing function is an error that
names the function the operation wanted.

`complex-div` is the textbook formula; it overflows for $\lvert w\rvert$ beyond the square root of
the largest float, where Smith's algorithm would not.

A complex costs nothing at run time: the prelude functions inline, so an elementwise `(* z w)` on a
`:compact` vector of `(complex float)` compiles to the same instructions as the four multiplies
written out over an interleaved float array (4 loads, 4 multiplies, a subtract, an add, 2 stores),
and so does member access, `(real~ zs i)` (one difference: on PTX the float array's loads take the
read-only cache path, `ld.global.nc`, and a vector of structs' do not yet).  The hyphen in a struct's name is no problem
(`isoceles-triangle-add`); a struct whose name ends in `-scalar` is -- `S-scalar` + `S-scalar` and
real + `S` would both call `S-scalar-add`.


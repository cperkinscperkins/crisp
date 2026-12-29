# Conditional Compilation ✅


Crisp uses the `#+` and `#-` reader macros for conditional compilation.  Unlike Common Lisp, they are not
keyed off `*features*` (which is not supported) but off parameters, defined with `def-parameter` and
set with the `-D` compiler flag.

`#+` tests the parameter that follows it.  If its value is true, the next form is read and compiled.  If
it is false, the reader skips the next form entirely.  C/C++ programmers can think of it as an `#if` that
applies to exactly one form, so it needs no `#endif`.  `#-` is the reverse of `#+`.

- **False** is `false` and numeric zero of any type (`0`, `0u`, `0.0` ...).  Every other value is true.
- The test is a parameter name, or a combination of them with `(not e)`, `(and e ...)` and `(or e ...)`:
  `#+(and use_fast (not debug_build))`.
- **An unknown name is an error.**  In Common Lisp a misspelt feature is silently false; in Crisp it names
  the misspelling.
- The `def-parameter` must come before the `#+` that tests it.
- `#+` and `#-` work wherever a form is read: around a top-level form, a `let` binding, an argument.

Example.
```
(def-parameter full_ride   true)
(def-parameter sleigh_ride false)
(def-parameter over_ride   0)

#+full_ride
(def-type A ...)

#+sleigh_ride
(def-type B ...)

#+over_ride
(def-type C ...)
```
In the above example, `A` is defined because `full_ride` is `true`.
But `B` is NOT defined, because `sleigh_ride` is `false`.
And `C` is also NOT defined, because `0` is false.

And the following compilation line reverses those completely:
```
crisp-compile -Dfull_ride=false -Dsleigh_ride=true -Dover_ride=1  ... etc
```


#### another example

```
(def-parameter high_precision false)

;; -- calculate --
(def-function calculate (x)
  (declare #'(float => float))
  (let (#+high_precision
        (precision   (get-high-precision-v))

        #-high_precision
        (precision   (get-low-precision-v)))
      ...))

```
Choosing code by what the target supports (`#+(target-has :fp64)`) is a
[future direction](future-directions.md#target-has--device-has).


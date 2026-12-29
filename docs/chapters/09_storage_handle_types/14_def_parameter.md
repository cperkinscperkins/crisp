# def-parameter ✅


`def-parameter` names a compile-time constant whose value can be overridden when the compiler is
invoked, with the `-D` flag, much like a C/C++ macro given with `-D`.

`(def-parameter <name> <default-value>)`

- **The default is required, and it is a literal.**  Its literal form is the parameter's type: `100ul` is
  a `ulong`, `41.1` a `float`, `0.0d` a `double`, `7` an `int`, `true` a `bool`.  The suffixes are
  `u` `l` `ul` `s` `us` `c` `uc` on integers, `f` `d` `h` on floats.  No expressions: `(def-parameter X (+ 1 2))` is an error.  Struct types such
  as `complex`, and the quantized / block-scaled storage types (fp4, fp8, q4 ...), are not parameter
  types.
- **Names follow the C identifier rules**: letters, digits and underscores, not starting with a digit,
  and no dashes (`MAX_INDEX`, not `max-index`).  Like every Crisp name they are not case-sensitive, so
  `max_index` is the same parameter.
- **A parameter is a value, not a variable.**  Wherever its name appears after the `def-parameter`, its
  value is put in its place: in expressions, in declarations and sizes (`global-size`, `local-size`,
  `make-scratch-vector`, a `dotimes` count), and in `defmacro`, both in the code a macro produces and in
  the macro's own logic.  It cannot be `set!` or rebound (by a `let`, a function parameter or a `dotimes`
  variable): that is a compile error.
- **In a macro's own logic, give the parameter an unsuffixed default.**  A `defmacro` body is Common
  Lisp, and to Common Lisp `3u` or `100ul` is a symbol, not a number (the compiler says so if you try), so `(> UNROLL 2)` works for
  `(def-parameter UNROLL 3)` but not for `(def-parameter UNROLL 3u)`.  Inside the backquoted code a
  macro produces, any parameter is fine, and unquoted (`` `(* ,e ,GAIN) ``) it gives the parameter's literal.
- **`def-parameter` is a top-level form, and comes before its first use.**  A parameter is visible to
  every later form, and to later files of the same compile.  Defining the same name twice is an error.
- The value each parameter was compiled with, and whether it came from `-D`, is recorded in the
  `.metacrisp` file.

**The `-D` flag** is followed by the parameter name, an equal sign and a value, without spaces:
`-DMAX_INDEX=40`.
- The value is a literal: a number, or `true` / `false`.  Expressions are not accepted.
- It is read as the parameter's type, so the suffix may be left off: `-DMAX_INDEX=35` for a `100ul`
  parameter is `35ul`.  It must fit that type: `-1` for a `ulong`, or `35.5` for any integer type, is an
  error; an integer for a `float` parameter is fine.  A suffix, if given, must match the parameter's type.
- A `-D` for a name with no matching `def-parameter`, or the same name given twice, is a compile error.

```
;; in the .crisp file
(def-parameter MAX_INDEX 100ul)   ;; a ulong, 100 unless the compiler invocation says otherwise
(def-parameter START_LOC 41.1)    ;; a float
(def-parameter USE_FAST  false)   ;; a bool, for #+ / #- (see Conditional Compilation)

(def-kernel walk (xs &out ys)
  (declare #'(in-vec out-vec => nil)
           (global-size :set-to MAX_INDEX))
  ...)


# the compiler invocation
crisp-compile -DMAX_INDEX=35 -DUSE_FAST=true  my_kernels.crisp
```

From Python, `crisp_gpu.compile(source, defines={"MAX_INDEX": 35})`, or the same `-D` strings in `flags=`.

A `def-parameter` with no default, one that must be given with `-D`, is a [future direction](future-directions.md).





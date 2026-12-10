# Reduce Boilerplate: `in-XXXX` and `out-XXXX` ✅


```
(in-cell T)
(out-cell T)
(in-vec T A)
(out-vec T A)
(in-mat T A)
(out-mat T A)
```

Storage Handle type declarations can be long, but for most kernel arguments there are
two common choices:  global readable Storage Handles for input parameters, and global writeable Storage Handles
for output parameters.  Crisp has built-in pairs of `def-type` aliases to make this easier.
Just specialize them with the element type and align and you are set.

Example:
```
(def-kernel my_kernel (A B &out C)
  (declare #'((in-vec float :compact) (in-vec float :compact) &out (out-vec float :compact)))
  ...)
```

They are templated `def-type` aliases, exactly as if every file began with:
```
(with-template-type (element-type align)
  (def-type in-vec  (vector element-type :align align :address-space :global))
  (def-type out-vec (vector element-type :align align :address-space :global))
  (def-type in-mat  (matrix element-type :align align :address-space :global))
  (def-type out-mat (matrix element-type :align align :address-space :global)))
(with-template-type (element-type)
  (def-type in-cell  (cell element-type :address-space :global))
  (def-type out-cell (cell element-type :address-space :global)))
```

- **`in-` and `out-` are the same type.**  The prefix is for the reader.  Read-only loads are still
  inferred from the parameter's position before `&out`.
- **Further keys are appended.**  `(in-vec float :compact :cache :streaming)` is
  `(vector float :align :compact :address-space :global :cache :streaming)`, and
  `(in-mat float :compact :contiguous-term :first)` is a column-major matrix.
- **A file may define its own.**  A `(def-type in-vec ...)` in a file replaces the built-in for that
  compile, so existing kernels that declare their own `in-vec` keep working unchanged.
- **The align is required** for `in-vec`, `out-vec`, `in-mat` and `out-mat`: a kernel parameter must name its align.
  `(in-vec float)` is refused: "the type (in-vec float) is missing template arguments: in-vec takes 2,
  (in-vec element-type align), but 1 was given.  The align is one of :compact, :strided or :compact-offset".

In the kernel's metadata (the `.metacrisp`), a specialization such as `(in-vec float :compact)` is written
under a name of its own, `in-vec_float_compact`, the way a templated struct `(point int)` becomes
`point_int`.  This holds for any templated `def-type`, not only the built-ins.



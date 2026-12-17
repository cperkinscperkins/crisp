# Complex Numbers ✅


Crisp has complex numbers built in.  They are written in Crisp itself: a template struct and a set
of template functions in the compiler's prelude (`src/prelude/complex.crisp`), registered before any
user source.  Nothing in it is compiled until a kernel uses it.

```lisp
(with-template-type (T)
  (def-struct complex (real T) (imag T)))
```

The type is `(complex float)` (complex64) or `(complex double)` (complex128).  A complex is two `T`
side by side, real first -- the layout of C's `float complex`, C++'s `std::complex<float>`, CUDA's
`cuFloatComplex` and numpy's `complex64`, so a buffer of them is interchangeable with those.  16-bit
members are not supported yet (the host struct, BUG 192).


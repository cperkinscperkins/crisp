# Containers ✅


A complex goes anywhere a struct does: by value, in a `cell`, in a `vector` / `tensor` (the
interleaved layout above), or in a `soa-vector` (the planar layout: all real parts, then all
imaginary parts -- see below).

On a vector of complex, `(real~ zs i)` is the real part of element `i`, spelled as on a
`soa-vector`.  It is readable, a `set!` place, and an atomic place:

```lisp
(set! (imag~ out i) (real~ zs i))           ; write one member
(atomic-add! (real~ acc 0) (real~ zs i))    ; a complex scatter-add is two float atomics
```

`(real~ zs)` alone is the member's view: a strided `(vector float ..)` over the same storage.
Member access by index is for vectors (rank 1); on a rank-N tensor, read the element:
`(real~ (~ t i j))`.


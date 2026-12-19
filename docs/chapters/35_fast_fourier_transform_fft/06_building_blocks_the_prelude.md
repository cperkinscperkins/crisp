# Building blocks (the prelude) ✅


For writing your own variants -- a radix-3 stage, a real-input FFT, an FFT across a warp -- the
pieces `fft!` is built from are available as ordinary Crisp, in the compiler's prelude (like
`complex`):

| Form | Returns |
|---|---|
| `(cis theta)` | `(complex T)`: cos(theta) + i sin(theta), T the type of `theta` |
| `(twiddle fraction)` | `(complex T)`: e^(-2*pi*i*fraction), T the type of `fraction`.  Exact (0 and +-1) when `fraction` is a multiple of 1/4 |
| `(fft-butterfly a b w)` | two `(complex T)` values: `a + w*b` and `a - w*b` -- one radix-2 butterfly |
| `(reverse-index i bits)` | the low `bits` bits of `i` (any integer type; `bits` the same type) in reverse order: the bit-reversed index of a radix-2 FFT.  A macro, so it expands before `--differentiate` sees it |

`reverse-index` is built on `op-bit-reverse` (chapter *Bit twiddling*), which reverses all 32 or 64
bits in one instruction.  They live in `src/prelude/fft.crisp`.  `tests/spec/225-fft/10` is a
complete hand-written 64-point FFT built from them, checked on metal against a naive DFT.

```lisp
;; One radix-2 butterfly.  w = (twiddle 0.25) is exactly -i.
(let ((a (make-complex :real 1.0 :imag 2.0))
      (b (make-complex :real 3.0 :imag 4.0))
      (hi lo (fft-butterfly a b (twiddle 0.25))))   ; hi = 5 - 1i, lo = -3 + 5i
  (set! (~ out 0) hi)
  (set! (~ out 1) lo))
```

Unlike `fft!`, a hand-written FFT that exchanges values between threads through scratch is
cross-thread dataflow, and `--differentiate` cannot see it.  Use `fft!` when you need gradients.


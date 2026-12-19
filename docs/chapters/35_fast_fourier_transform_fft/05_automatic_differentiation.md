# Automatic differentiation ✅


`fft!` and `ifft!` carry their own gradient (a semantic VJP), so `--differentiate` does not trace
through their internal shuffles and barriers.  The FFT is linear: a transform `y = s * F x` (F the
DFT matrix, s its scale) has the backward pass `x_bar = s * F^H y_bar`, where `F^H` is the conjugate
transpose -- the *inverse* DFT without its 1/N.  So:

| forward | backward (in place on the tile's gradient) |
|---|---|
| `(fft! tile :norm :backward)` | unnormalized inverse transform: `(ifft! tile_ADJ :norm :forward)` |
| `(ifft! tile :norm :backward)` | forward transform scaled by 1/N: `(fft! tile_ADJ :norm :forward)` |
| `(fft! tile :norm :ortho)` | `(ifft! tile_ADJ :norm :ortho)` -- the transform is unitary |
| `(ifft! tile :norm :ortho)` | `(fft! tile_ADJ :norm :ortho)` |

The gradient of a complex value is the pair `(dL/dreal, dL/dimag)` (PyTorch's convention for a real
loss, `writing-crisp.md` §17).  Two checks that pin the rule down, and are specs:

- **Parseval**: with `:backward`, `sum_k |X[k]|^2 = N * sum_j |x[j]|^2`, so the gradient of
  `sum |X|^2` with respect to x[j] is `2N * x[j]`.
- **The sign**: the gradient of `real(X[1])` with respect to x[j] is
  `(cos(2*pi*j/N), sin(2*pi*j/N))` -- at N = 8, j = 2 that is (0, 1).  The wrong sign convention
  gives (0, -1).

The forward values are not needed to run the backward pass (the transform is linear), so `fft!`
stores nothing for it.

Under `--differentiate`, copy complex values into and out of the tile member by member --
`(set! (real~ tile i) (real~ zs i))` -- as everywhere under A|D: a whole struct element is not
copied (`writing-crisp.md` §17).


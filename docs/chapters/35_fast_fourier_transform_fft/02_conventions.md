# Conventions ✅


Crisp follows numpy, PyTorch and cuFFT.  For N points, with w = e^(-2*pi*i/N):

- forward: X[k] = s_f * sum_j x[j] * w^(j*k)
- inverse: x[j] = s_i * sum_k X[k] * w^(-j*k)

| `:norm`           | s_f (fft!)  | s_i (ifft!) | `(fft! t)` then `(ifft! t)` leaves t holding |
|---|---|---|---|
| `:backward` (default) | 1        | 1/N         | x |
| `:ortho`          | 1/sqrt(N)   | 1/sqrt(N)   | x (and each transform is unitary) |
| `:forward`        | 1/N         | 1           | x |
| `:none`           | 1           | 1           | N * x |

`:none` is for fused kernels that fold the scale into something else: in a Fourier Neural Operator
layer the 1/N can live in the learned weights.  Pair the same `:norm` on both sides of a round
trip.


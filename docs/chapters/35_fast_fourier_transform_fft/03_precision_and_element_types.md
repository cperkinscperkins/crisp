# Precision and element types ✅


- **`(complex float)`** is the workhorse; **`(complex double)`** is supported for precision work
  (fast on H100 / B200, slow on consumer GPUs).
- **`(complex half)` / `(complex bfloat16)`** are STORAGE types: the tile holds 16-bit values, which
  halves the memory traffic, but the whole transform computes in fp32 (widening, endeavour 224 D3)
  and rounds ONCE, when the result is stored back into the tile.  Between stages the values are
  exchanged through a compiler-owned fp32 buffer (N x 8 bytes of shared memory), not through the
  16-bit tile, so no intermediate stage is rounded to 16 bits.  An fp16 accumulation is ruled out: the error grows with N, and an
  FFT's outputs grow up to N times its inputs, against half's 65504 maximum -- choose `:norm`
  accordingly (`:ortho` keeps magnitudes put).  `bfloat16` works, but its 8-bit mantissa is poor
  for FFT.
- **Twiddle factors** are computed at compile time, in double, and rounded to the compute type.
  They are exact where the mathematics is exact: w^0 = 1 and the quarter turns (-i, -1, i) have no
  rounding error, so an FFT of small integers at N = 4 is exact.  The error of the whole transform
  grows like O(eps * log N).  On NVIDIA most twiddles are a table entry times an exact constant (see
  *How it is lowered*): one more rounding for some of them, the same O(eps * log N); measured max relative
  error ~1e-7 in float at N = 64 .. 4096, as before.


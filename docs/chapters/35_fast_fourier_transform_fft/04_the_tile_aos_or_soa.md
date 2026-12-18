# The tile: AoS or SoA ✅


Use the shape your data already has.  An interleaved global array (`(vector (complex float))`,
the layout numpy, `torch.complex64` and cuFFT use) copies into a `make-scratch-vector` tile element
by element; a planar one (`(soa-vector (complex float))`) copies into a `make-scratch-soa-vector`
tile member by member.  `fft!` works on both through the member views (`real~` / `imag~`); the
copy is never a transpose.


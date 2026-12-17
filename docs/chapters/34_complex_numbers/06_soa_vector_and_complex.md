# soa-vector and complex ✅


Because complex numbers are Crisp structs, they can take advantage of `soa-vector` support: a
`(soa-vector (complex float) ..)` holds all the real parts in one array and all the imaginary parts
in another, which is what split-complex FFT kernels want.  `(real~ zs i)` reads it exactly as it
reads a vector of complex.



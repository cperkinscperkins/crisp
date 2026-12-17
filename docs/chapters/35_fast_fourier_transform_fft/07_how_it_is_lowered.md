# How it is lowered 📝


- **Data in registers, shared memory only for exchange.**  Each thread holds its radix-R values in
  registers.  A stage computes its butterflies in registers; then every thread writes its values to
  their new positions in the tile, the workgroup synchronizes, and every thread reads the values for
  the next stage.  Only one buffer is needed, and it is the user's own tile.  (A textbook Stockham
  ping-pong would need two.)  A 16-bit tile is the exception: its exchanges go through a
  compiler-owned fp32 buffer, so the only rounding to 16 bits is the final store (see *Precision*).
- **Radix 2 first, then radix 4 and 8**: fewer stages, so fewer exchanges and barriers.  The radix-4
  and radix-8 internal twiddles (+-i, the 8th roots of unity) are immediates.
- **The rest of the twiddles come from a table** of N/2 entries, computed at compile time and emitted
  as constant data with the kernel (PTX `.const`, SPIR-V `UniformConstant`): 16 KB at N = 4096 in
  float.  No sin / cos runs in the kernel, so PTX needs no libdevice for `fft!`.
- **The stage loop is unrolled**: N, and so log2 N, is known at compile time.


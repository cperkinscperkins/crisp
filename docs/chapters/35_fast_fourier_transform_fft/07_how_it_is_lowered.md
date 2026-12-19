# How it is lowered ✅


- **Data in registers, shared memory only for exchange.**  Each thread holds its radix-R values in
  registers.  A stage computes its butterflies in registers; then every thread writes its values to
  their new positions in the tile, the workgroup synchronizes, and every thread reads the values for
  the next stage.  Only one buffer is needed, and it is the user's own tile.  (A textbook Stockham
  ping-pong would need two.)  A 16-bit tile is the exception: its exchanges go through a
  compiler-owned fp32 buffer, so the only rounding to 16 bits is the final store (see *Precision*).
- **Radix 8, then 4, fused from radix-2 stages**: a thread loads the 8 (or 4) elements of a group
  into registers, runs 3 (or 2) radix-2 stages on them there, and writes them back -- one exchange
  and one barrier where plain radix 2 takes three.  log2 N stages are grouped 8, 8, ..., then a 4
  for the remainder (a lone radix 2 only at N = 2).  The arithmetic is exactly radix 2's.
- **The rest of the twiddles come from a table** of N/2 entries, computed at compile time and emitted
  as read-only data with the kernel (PTX: a constant global read through the cache, `ld.global.nc`;
  SPIR-V: `UniformConstant`): 16 KB at N = 4096 in float.  Not PTX `.const`: the lanes of a warp read
  different twiddles, which the constant cache serializes (4x slower at N = 4096 on an H100).  No sin / cos runs in the kernel, so PTX needs no libdevice for `fft!`.
- **The stage loop is unrolled**: N, and so log2 N, is known at compile time.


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
  On NVIDIA the table interleaves (cos, sin), so a twiddle is one 64-bit read, and each radix-2 layer of a
  fused stage reads only one: the layer's other twiddles are that one times an exact constant (a swap at
  the quarter turns).  A radix-8 stage reads 3 twiddles instead of 7.
- **The bit reversal.**  On Intel the stages are preceded by an in-place pass that swaps element e
  with element reverse(e).  On NVIDIA the transform works in a **swizzled** order instead: element i lives
  at `i XOR ((i >> 4) & m)` (m = min(15, N/16 - 1)), which keeps every butterfly stage free of shared-memory
  bank conflicts.  Each thread loads its N/W elements in natural order, the workgroup synchronizes, and
  each is written to its swizzled, bit-reversed slot; after the last stage the same register-held pass
  undoes the swizzle.  The tile is in natural order before `fft!` and after it (no user code runs in
  between), and the swizzle needs no extra shared memory.  It applies while a thread holds at most 16
  elements (N / W <= 16), otherwise the swap pass is used.  NVIDIA only, by measurement: on the BMG `fft!`
  already runs at the speed of a plain copy of the tile and the extra passes cost 5-63%; on the H100 the
  bank conflicts and the swap were most of its time (Endeavour 226).
- **64-bit shared-memory accesses on NVIDIA.**  A `(complex float)` moves between registers and the tile
  in one 64-bit access, not two 32-bit ones.  That rests on a launch rule: every workgroup-local scratch
  tensor starts on a 16-byte boundary of the dynamic shared block (the CUDA hoist and the C API lay them
  out so, and the kernel relies on it -- chapter *C API for runtime compilation*).
- **Where that leaves it** (batched C2C, one transform per workgroup, `benchmarks/REPORT-fno.md`): on the
  BMG at the speed of oneMKL's batched transform; on an H100 1.3-2.6x behind cuFFT's (N = 64 .. 4096), down
  from 3.2-4.9x before the swizzle, the 64-bit accesses and the twiddle reads.
- **The stage loop is unrolled**: N, and so log2 N, is known at compile time.


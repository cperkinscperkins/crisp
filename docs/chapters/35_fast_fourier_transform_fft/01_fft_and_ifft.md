# `fft!` and `ifft!` 📝


```
(fft!  tile &key (norm :backward) (batch 1))
(ifft! tile &key (norm :backward) (batch 1))
```

- **`tile`** is workgroup scratch holding N elements of `(complex T)`: either
  `(make-scratch-vector (complex T) N)` (interleaved real/imag, AoS) or
  `(make-scratch-soa-vector (complex T) N)` (all real parts, then all imaginary parts, SoA).  The
  transform is in place, and the result is in **natural order** (element k is frequency k -- not
  bit-reversed).
- **N** is the tile's length, known at compile time: a power of two from 2 to 4096.  The tile has
  to fit the workgroup's shared memory; with `--hardware-profile` the usual shared-memory check
  (`:max-shared-memory-per-block`) applies to it like any other scratch.  `fft!` itself takes no
  extra shared memory, except on a 16-bit tile (an fp32 exchange buffer of N x 8 bytes).
- **`T`** is `float`, `double`, `half` or `bfloat16` (see *Precision* below).
- **`:norm`** chooses where the 1/N goes (see *Conventions*).
- **`:batch`** is reserved for several FFTs in one tile (B transforms of N points in a B*N tile).
  Only `:batch 1` is supported today.
- Both return nothing.

The workgroup:

- **Every thread of the workgroup calls it**, under workgroup-uniform control flow.  `fft!` contains
  barriers, so it follows the barrier rules: not inside a thread-divergent `if` / `when` / `cond`
  (`when+`, `if+` and conditions on `get-workgroup-id` are fine), and only in loops whose trip count is
  workgroup-uniform.
- **The workgroup size must be a literal**: `(local-size :set-to W)`, W a power of two.  The
  lowering spreads the transform's N/R butterflies (R is the radix) over the W threads.  Threads
  beyond N/2 sit idle, so W larger than N/2 gains nothing.
- **Batching is over the grid**: each workgroup transforms its own tile, so 1000 signals are 1000
  workgroups (or fewer workgroups that loop over signals, with a workgroup-uniform loop).


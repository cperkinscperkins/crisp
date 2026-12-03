Yes to a sort for 1.0, but at two levels, and only one of them should be a language API. You already have the hard part: a ranked, bit-exact radix sort written in Crisp. It's in [contests/gpu-mode/07-sort-v2/](contests/gpu-mode/07-sort-v2/), ranked on H100, A100 and L4, and bit-exact on BMG across 36 edge cases according to RESUME-NOTES.

**1. A workgroup-level sort (bitonic): yes, a real API for 1.0.**
- Sorting a tile held in shared memory is a genuine building block: top-k, small sorts, sorting inside a tile. It's the level Triton exposes as `tl.sort`.
- It fits in one kernel, needs no host orchestration, and its interface is simple: sort this scratch vector, optionally with a comparison function.
- It would be **generated with `gen-` per element type**, which makes it a natural test for BUG 167/168. One more 1.0 item that ends up exercising the template work.

**2. A device-wide sort (radix): a shipped, documented example and library, not a language API.**
- A device-wide sort is a sequence of launches with temporary buffers between them: histogram, scan and scatter for each digit. Crisp is deliberately kernel-only, and `def-orchestration` is already deferred. A Crisp-level `(sort v)` would have nobody to orchestrate it.
- That orchestration belongs on the host, which you already have in two forms. `package_sort.py` does it for GPU MODE, and the same thing could become `crisp_gpu.sort(tensor)` in the Python layer.
- The doc then becomes a chapter walking through the real kernel, not the 📝 `histogram-pass` / `scan-histogram` / `scatter-pass` forms. Those were designed before the code taught you what the hard part is: ranking within a tile.

**For the shipped example, choose the portable version (v1i: upsweep, scan, downsweep) over onesweep.**
- Onesweep's decoupled lookback relies on earlier workgroups making progress while later ones wait. NVIDIA effectively guarantees that; Intel and other vendors don't promise it.
- v1i is the version that's bit-exact on BMG and is also faster than what was ranked.
- I didn't check whether `sort_onesweep.crisp` was ever run on BMG. If you want onesweep in the docs, it should come with a note about that portability limit.

**Scope to settle in the rewrite:**
- Key types: `uint`/`int`/`float` keys, with the float sign-flip transform documented.
- Stability: radix is stable, bitonic isn't.
- Keys only or key/value pairs: I'd do keys-only for 1.0 and add pairs after.
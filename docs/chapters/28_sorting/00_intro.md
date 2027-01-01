# Sorting ✅


Sorting comes at two levels, and only one of them is a language form (endeavour 234; the decisions are in
`tests/spec/234-sort/sort.md`, the background in `plan/sort.md`):

- **Inside a workgroup**: `sort-workgroup!` sorts a shared vector in place, from your own kernel.  ✅
- **A whole vector**: a sequence of kernels with buffers between them -- histogram, scan and scatter for
  each digit -- orchestrated by the host.  Crisp is kernel-only, and a single kernel cannot sort a vector:
  it would need a barrier across the whole grid between digit passes, which needs the GPU to keep earlier
  workgroups running while later ones wait -- NVIDIA effectively does, Intel does not promise it.  So the
  device-wide sort is a shipped, documented example (below), not a form.  A Python entry point,
  `crisp_gpu.sort(tensor)`, is 📝.

Numbers for both: `benchmarks/REPORT-sort.md`.


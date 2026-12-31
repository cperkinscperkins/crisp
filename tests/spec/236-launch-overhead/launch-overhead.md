# Endeavour 236: launch overhead (BUG 227)

Recorded 2026-12-31, during 234 (sort); not started.  Branch to be made when it starts.  Python only, like 232.
Order: after 234 is folded.

**The problem.** `crisp_gpu.cuda.CudaModule.launch` costs about 0.5 ms of host time per launch.  On one
launch that hides behind the GPU work; on a pipeline of short kernels it is the whole cost:

| H100, 2^24 keys | µs |
|---|---|
| `crisp_gpu.torch.sort` (about 17 launches) | 9220 |
| the same kernels, launched lean (the GPU MODE module: one cached argument array per launch) | 654 |
| `torch.sort` | 1252 |

At 2^27 the sort is 10169 µs against 4315 µs lean.  The kernels are identical, so the difference is host time.
Raw rows: `benchmarks/sort/results/h100-2026-12-31-c9/`.

**The goal.** Close most of that gap without changing what `launch` accepts.  A first target:
`crisp_gpu.torch.sort` within 1.2x of the lean module at 2^24.  This affects every multi-launch user of
`crisp_gpu`, not only sort.

## What is known

- **The C API is not the problem.** Measured in Docker without a GPU (`put_temp_files_here/234/c9/capi_timing.py`):
  - the C API calls one launch makes cost about 185 µs for a 78-slot kernel, about 1 µs per call;
  - of that: slot sizes and types 98 µs, `crisp_param_slot` 68 µs, the launch object 19 µs.

  It is not an IPC round trip.  All of it is the same questions about the same kernel, asked on every
  launch, so it is cacheable.
- **The host CPU sets the number.** The same sort, with the same kernels and the same launch path (`:set-to`
  grids, which BUG 226's fix leaves alone), took 9220 µs at 2^24 on one H100 pod and 6141 µs on another
  (2026-12-31, `benchmarks/sort/results/h100-2026-12-31-226/`); torch.sort was 1252 and 1245.  So:
  every before/after must be measured on ONE pod, in one session.
- **About 300 µs a launch is unmeasured.**  Suspects, in `python/crisp_gpu/cuda.py`:
  - **DLPack on every tensor of every launch:** `_dlpack.from_dlpack(v, stream=...)`.  PyTorch's
    `__dlpack__` with a stream records an event and makes the stream wait on it, every time.
  - **Implicit scratch:** `_alloc_scratch` does a `cuMemAllocAsync`, a `cuMemsetD8Async` and a
    `cuMemFreeAsync` per scratch parameter per launch.
  - **ctypes and struct packing:** a fresh `create_string_buffer` per slot, and `struct.pack_into` per value.
  - Since BUG 226 (fixed in 234), a `:strided` kernel computes three times per launch.  The occupancy query
    is cached; the computes are C and cheap, but they count.

## Plan (steps, measure first)

1. **Profile without a GPU.** Extend the fake-driver harness (`put_temp_files_here/234/c9/strided_nogpu.py`)
   to run the real `launch` under `cProfile`.  It separates the Python and C API host time from the driver
   calls.
2. **Profile on a pod.** A per-step timing of one `launch` on the H100, with real PyTorch tensors.  This
   prices DLPack and the driver calls that step 1 fakes.  It is one short rental, batched.
3. **Cache what does not change**, per kernel: slot count, sizes and types, the param-to-slot map, and the
   pack formats.  Then decide from the profile:
   - **DLPack:** a fast path for a tensor of a known framework type (for torch, `data_ptr()`, strides and
     dtype, plus one stream ordering), or the DLPack 1.3 C exchange API (`__dlpack_c_exchange_api__`, see
     `tests/spec/232-dlpack/dlpack.md`);
   - **scratch:** a per-module pool, zeroed with one memset per launch;
   - **a prepared launch:** a `bind(kernel, shapes...)` object that keeps the launch object and the slot
     buffers for repeated launches of the same shapes.  This is an API addition; discuss it before building.
   - **CUDA graphs:** for `crisp_gpu.torch.sort`, all its launches captured once per size.  Possibly later.
4. **Re-time** `crisp_gpu.torch.sort` at 2^24 and 2^27, and update `benchmarks/REPORT-sort.md` and BUG 227.

## Tests

- `tests/api/test_dlpack_cuda.py` (pod) must stay green: it covers PyTorch, CuPy and JAX, side streams,
  strided views and scratch.
- Any cache must be invalidated by a shape change: add a test that launches the same kernel at two sizes,
  alternating.
- GPU-free: the fake-driver harness checks the launch geometry and the calls.  Consider moving it into the
  repo (`tests/api/`), run by `scripts/test-wheel.sh`.

## Decision log

(empty: not started)

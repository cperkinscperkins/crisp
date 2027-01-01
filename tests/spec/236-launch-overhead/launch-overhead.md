# Endeavour 236: launch overhead (BUG 227)

Recorded 2026-12-31, during 234 (sort).  Started 2026-12-31 on branch `launch-overhead`.  Python only, like 232.
Status: DONE 2026-12-31, BUG 227 fixed.  On the H100, `crisp_gpu.torch.sort` at 2^24 went from 4784 to
**875 µs** (torch.sort 1241), 1.26x the replay floor.  Tested with the dev236 wheel on one pod, and GPU-free
in `scripts/test-wheel.sh`.  Steps 1-2 and the prototype are below, then step 3, the patch.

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

## Steps 1 and 2: measured (2026-12-31, branch launch-overhead)

**Step 1, GPU-free** (`put_temp_files_here/236/prof_nogpu.py`, Docker, libcuda faked, the real `launch` on
`Buffer` arrays, the sort's 17 launches at 2^24).  Today's launcher spends **276 µs a launch** in Python and
C API calls alone (478 µs for the 78-slot `sort_downsweep`).  cProfile: `put` (27 calls a launch, two C
API calls each), the two per-launch slot lists (`create_string_buffer` per slot, `_enum` per slot type),
the `ctypes.cast` pointer array, and the DLPack export/read/release (about 25%).  Almost all of it is
the same facts about the same kernel, asked on every launch.

**The prototype** (scratch, not in `python/`: `put_temp_files_here/236/make_proto.py` splices
`proto_plan.py`, `proto_bind.py`, `proto_launch.py`, `proto_torch.py` into copies of `cuda.py` / `torch.py`):
- a per-kernel `_Plan`: the slot count, one `struct.Struct` for every slot, and each parameter's slots,
  read once;
- a per-kernel geometry cache keyed by exactly what the launch object is given, (integer scalars, tensor
  extents), holding the grid, local size, shared bytes and implicit-parameter sizes.  The BUG 226 retry
  runs only on a miss.  At most 256 entries per kernel;
- one `pack_into` into a per-thread argument block, whose pointer array is made once (cuLaunchKernel copies
  the arguments, so the block is free again when it returns);
- `cuFuncSetAttribute` (shared opt-in) once per kernel and size, not every launch;
- `Buffer` read directly, with no capsule (it still waits on its write event, as its `__dlpack__` does);
- **PyTorch fast path** (`crisp_gpu.torch`): a tensor read from `data_ptr()`, shape, strides and dtype,
  and checked by the same `Array.check_for`, *only* when the launch stream is PyTorch's current stream.
  There DLPack's stream handshake has nothing to order.  Any other stream, a conjugate or negative view,
  or a dtype with no DLPack code goes through DLPack as before.

**Equivalence, GPU-free** (`eq_nogpu.py`, `eq_compare.py`, `run_eq.sh`): every driver call of 99 launches,
covering the sort at two sizes, the `test_dlpack_cuda.py` kernels at alternating sizes, the `:strided` kernels,
global scratch, a strided DLPack view, explicit streams, a matrix with int and float scalars, and 6 error
cases.  The old and new launchers produce the same calls in the same order: the same packed argument bytes,
geometry, streams and error messages.  The only difference is `cuFuncSetAttribute`, 12 calls against 1.  GPU-free the sort's host time falls
from 4689 to 351 µs (21 µs a launch).

**Step 2, one H100 pod** (`put_temp_files_here/236/pod/go-236.sh`, about $1.10; rows in
`benchmarks/sort/results/h100-2026-12-31-236-proto/`).  A = today, B = plan + geometry cache, C = B + the
PyTorch fast path; A was run again last (A2) to check the pod's CPU did not drift.

| µs | A | A2 | B | C |
|---|---|---|---|---|
| `crisp_gpu.torch.sort` 2^24 | 6022 | 6008 | 2692 | **1218** |
| `crisp_gpu.torch.sort` 2^27 | 6927 | 6908 | 5783 | **5464** |
| host per launch, `sort_scan_chunks` (2 tensors) | 173 | 178 | 87 | **30** |
| host per launch, `sort_downsweep` (6 tensors, 78 slots) | 602 | 606 | 217 | **71** |
| host per launch, on another stream (DLPack path) | 200 | 181 | 95 | 106 |

`torch.sort`: 1245 (2^24), 9250 (2^27).  The floor (one sort's 17 launches replayed with bare
`cuLaunchKernel`, already packed, no host sync): **699 µs** at 2^24.

Per-call costs on this pod (A): PyTorch `__dlpack__` + read + release **21.3 µs a tensor**;
`torch.cuda.current_stream()` 3.4 µs; `detach` 0.9; `data_ptr`+shape+stride 0.4; `cuCtxSetCurrent` 0.2.

Correctness under C: `test_dlpack_cuda.py` 19/19 (5 skipped: no CuPy/JAX on the image); `run_pod.py
--only c9` 84/84 correct (3 dtypes, 9 lengths, 3 data kinds, strided / offset / `out=`).  c9's own timing
under C: float32 uniform 2^24 **1128 µs vs torch.sort 1242**; narrow 913 vs 1160; int32 1129 vs 1236; at
2^27 uniform 5486 vs 9241.

**Where that leaves the target.** The sort is now ahead of `torch.sort` at both sizes.  It is 1.74x the
replay floor at 2^24, and some of that is the sort's one host sync (it reads the key range), which no
launcher can remove.  What remains per launch: `torch.cuda.current_stream()` once per *tensor* (3.4 µs x 6
on `sort_downsweep`, asked once per launch would save about 17 µs), `check_for` per tensor, and about 21 µs of
Python.

## Step 3: the patch (2026-12-31, agreed with Chris)

- `python/crisp_gpu/_dlpack.py`: `Array.direct(device_type, device_id, dtype, shape, strides, data,
  read_only=False)`, an Array read without a capsule; `check_for`, `slots` and `span_bytes` are unchanged.
- `python/crisp_gpu/cuda.py`: the prototype's `_Plan`, `_geometry`, `_allow_shared` and `launch`, as proven
  equivalent.  `_bind_tensor` is now `_read_array` (a Buffer via `Array.direct`, anything else through DLPack)
  plus `_checked`.  The module docstring gains a paragraph on launch cost.
- `python/crisp_gpu/torch.py`: the fast path, with `launch` asking `torch.cuda.current_stream` once per launch
  and not once per tensor (3.4 µs each).  The stream it finds is also the launch's default stream.
- Tests:
  - **`tests/api/test_launch_nogpu.py`** (new, GPU-free, libcuda faked).  It checks:
    - warm = cold: every driver call of 40 launches, packed bytes included, with the caches warm and with
      them emptied before each launch;
    - a repeated launch makes 0 compile-API calls;
    - the geometry follows alternating sizes, `:strided` included;
    - the 5 refusals, on every launch;
    - 4 threads x 300 launches.

    Positive controls: against HEAD's launcher, "asks nothing" fails (90 calls a repeat); against a cache
    keyed without the extents, 3 of the 5 fail.  It runs in `scripts/test-wheel.sh`.
  - `tests/api/test_dlpack.py`: `Array.direct` matches the capsule read for 5 layouts, the refusals included.
  - `tests/api/test_dlpack_cuda.py` (pod), 3 new tests:
    - alternating sizes in both layers;
    - the torch layer on a current side stream, and on `stream=` another stream while the current one is
      still writing;
    - the direct read's refusals and `requires_grad`.
- `scripts/test-wheel.sh`: now `pip install --pre`.  Without it pip skipped the dev wheel and tested 0.5.0,
  the last release.

**The dev236 wheel on one H100 pod** (`put_temp_files_here/236/pod/go-236b.sh`, about $0.20; rows in
`benchmarks/sort/results/h100-2026-12-31-236/`).  A = HEAD's three files over the wheel, N = the wheel:

| µs | A | N |
|---|---|---|
| `crisp_gpu.torch.sort` 2^24 | 4784 | **875** |
| `crisp_gpu.torch.sort` 2^27 | 6339 | **5377** |
| host per launch, `sort_scan_chunks` | 135 | **18.6** |
| host per launch, `sort_downsweep` | 485 | **37.8** |
| host per launch, on another stream (DLPack path) | 145 | 83.6 |

`torch.sort` 1241 / 9237; the floor 695 µs (2^24), so the sort is at **1.26x** of it, its one host sync
included.  c9's timing under N: float32 uniform 2^24 879 vs 1241, narrow 716 vs 1158, int32 864 vs 1234,
uint32 847; at 2^27 5418 vs 9229 (uniform) and 4166 vs 8583 (narrow).  Correctness under N:
`test_dlpack_cuda.py` 22/22 (5 skipped, no CuPy/JAX), `test_launch_nogpu.py` OK, c9 84/84, and the intro
notebook's code cells run (the `%%bash` cell and `!` lines dropped): gradient error 3.6e-7.

This pod's CPU (Xeon Platinum 8470) was faster than the first's: A was 4784 here, 6022 there.  Compare only
within a pod.

**Not done, and why:**
- the prepared-launch API and CUDA graphs: the cache does what they would, with no API change;
- a scratch pool: the sort has no global scratch, and no user has measured one;
- `torch._C._cuda_getCurrentRawStream`, about 0.2 µs where the public call is 3.4 µs: it is private API.

## Decision log

- 2026-12-31: measured before building (steps 1, 2), with the prototype kept in `put_temp_files_here/236/`
  until Chris agreed the patch.
- 2026-12-31: the patch is the prototype as proven, except that the Buffer / tensor reads use the new
  `Array.direct` and the current stream is asked once per launch.  `run_local.sh` re-ran the equivalence
  (HEAD vs the patched `cuda.py`, 99 launches): identical.
- 2026-12-31: a thread-local argument block per kernel (not a lock): `cuLaunchKernel` copies the arguments,
  and no user code runs between the pack and the launch.
- 2026-12-31: the geometry key is exactly the launch object's inputs (integer scalars via
  `crisp_launch_set_scalar`, extents via `crisp_launch_set_extent`), so a cached answer is by construction
  the one a fresh compute would give.  Resident groups are per device, and a module is loaded on one device.
- 2026-12-31: the PyTorch fast path is taken only on the current stream, so the stream semantics are
  DLPack's unchanged (it is a no-op there); off the current stream the DLPack path is kept.

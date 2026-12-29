# Endeavour 232: DLPack

Branch `DLPack`.  Started 2026-12-29.  1.0 order: def-parameter (230, done), **DLPack**, then sorting.

The goal: a Crisp kernel takes, and gives back, arrays from any framework that speaks DLPack, with no copies.
That means PyTorch, CuPy and JAX, and also TensorFlow, Numba and others.
Positioning: Crisp as a runtime kernel compiler that slots into whatever framework a user already has.

## What DLPack is

DLPack (https://dmlc.github.io/dlpack/latest/, spec 1.3 at the time of writing) is a small C struct that
describes an array already on a device.
- **`DLTensor`** holds:
  - `data`, the device pointer;
  - `device`, a `{device_type, device_id}` pair (kDLCUDA, kDLCUDAManaged, kDLOneAPI, kDLCPU, ...);
  - `ndim`;
  - `dtype`, a `{code, bits, lanes}` triple.  The codes include int, uint, float, bfloat, complex and bool,
    plus float8 / float6 / float4 variants;
  - `shape`;
  - `strides`, counted in elements.  Since v1.2 they may be NULL only when ndim = 0;
  - `byte_offset`.
- **`DLManagedTensorVersioned`** wraps a `DLTensor` with a version, an owner and a deleter.  Its flags
  include READ_ONLY and IS_COPIED.
- **Python protocol:** `x.__dlpack__(stream=..., max_version=..., dl_device=..., copy=...)` returns a
  PyCapsule named `"dltensor_versioned"`; `x.__dlpack_device__()` names the device.
  The consumer passes the stream it will launch on, and the producer synchronizes with it.
- **DLPack 1.3** adds a C exchange API (`__dlpack_c_exchange_api__`), a faster path for consumers.

## Where the work is

- **The compiler: no change.** The compile API already reports, for each kernel parameter:
  - its element type, rank, layout, direction, purpose and adjoint pairing;
  - its slot roles: pointer, extent, stride, offset, byte-size, length.

  A DLTensor carries exactly that information.  The parameter's `:align` (`:compact`, `:compact-offset`,
  `:strided`) is already reported as `crisp_param_layout`; it is a layout, not a byte alignment.
  Byte alignment is covered by decision 5, with no compiler change.
- **Python: most of the work.**
  - `crisp_gpu.torch` already launches Crisp kernels on PyTorch CUDA tensors through the CUDA driver API.
  - Its launcher becomes framework-neutral: a new `crisp_gpu.cuda`.
  - Its tensor binding (`_put_tensor`) becomes a DLPack reader.
  - `crisp_gpu.torch` keeps the PyTorch-specific part on top: `autograd_function`.
- **The hoist apps: no change.** They are standalone programs that own their buffers; they never
  exchange arrays with a framework.  A "library" hoist that emits a C entry point taking `DLTensor*` for
  C++ hosts is a future direction.

## Decisions

1. **CUDA only for 1.0 (Chris, 2026-12-29).** Intel (kDLOneAPI) comes later, or is deferred outright.
   - Python has no Level Zero launcher today.
   - A oneAPI DLPack pointer is valid only inside the producer's own Level Zero / SYCL context, so Crisp
     would have to obtain that context from the framework.
   - It may be work Intel should do.  Chris may take it up at his day job.
2. **Callers pass the arrays they can write; Crisp allocates only what nobody else can (Chris,
   2026-12-29).**  Background below.
3. **Frameworks tested: PyTorch, CuPy and JAX (Chris, 2026-12-29).**  JAX is eager only; see below.
4. **Where tests run (Chris, 2026-12-29: rent pods as needed, always terminated).**  Local and CI: the
   reader against CPU arrays (NumPy; PyTorch and JAX CPU builds, in Docker if not installed locally).
   One H100 pod session for CUDA metal.  This machine has no NVIDIA GPU, so the CUDA dev container can
   compile but not launch.

5. **Tensor base pointers must be 16-byte aligned (Claude, 2026-12-29; for Chris to review).**
   - DLPack does not guarantee alignment.  The spec says frameworks pass `byte_offset = 0` with
     arbitrary pointers, so a slice such as `x[1:]` arrives 4 bytes off.
   - Crisp's generated code assumes more than element alignment in places.  The 230 IR corpus (2775
     compiles) has 22 global accesses claiming `align 16` (4-float loads, 2-double stores) and 954
     claiming `align 8` (2-float MMA epilogue stores); 136 PTX files use `ld/st.global.v2/.v4`.  16 is the
     maximum.  A misaligned pointer there is a CUDA "misaligned address" fault, which poisons the context.
   - So the binding requires 16 for every tensor and refuses a misaligned one by name, suggesting a copy
     (`.clone()`, `cupy.ascontiguousarray`).  This also closes the same gap in `crisp_gpu.torch` today,
     which never checks.
   - A per-kernel figure (element alignment would do for a kernel with no vector accesses) needs the
     compiler to report what it assumed.  That is a future direction if 16 proves too strict.
   - TMA kernels (111 corpus PTX files) need a host-built `CUtensorMap`, which `crisp_gpu.torch` does not
     build today.  They stay unsupported from Python, as now.

### Why allocation is a question at all (decision 2)

Callers pass arrays, but `crisp_gpu.torch` quietly allocates three things today, and a neutral launcher must
decide who allocates each:
- **Implicit scratch** (the compiler's `__STORAGE_*` buffers, `torch.py` line 166): the caller never sees
  them, so Crisp must allocate them.  Under PyTorch it borrows PyTorch's allocator.  Framework-neutral, it
  has to call `cuMemAlloc` itself.  JAX by default preallocates most of the GPU's memory, so Crisp's
  allocations should stay small and cached, with a `scratch=` override.
- **autograd outputs and gradient buffers** (`torch.empty_like` / `zeros_like`, lines 271 and 294):
  these stay PyTorch's.  `autograd_function` is PyTorch-only anyway.
- **Outputs for JAX.**  JAX arrays are immutable.  Writing into one through its DLPack pointer breaks
  JAX's model: XLA may share or reuse that buffer.  So a JAX caller cannot pass an `&out` array to fill.
  Crisp must allocate the output and hand it back with its own `__dlpack__`, for `jax.dlpack.from_dlpack`.
  - **To check on the pod:** whether JAX sets READ_ONLY on what it exports.

So the proposal is:
- user-visible arrays are always the caller's, from PyTorch / CuPy / anything mutable;
- Crisp allocates its scratch;
- Crisp allocates and exports outputs only when asked, the case JAX needs.  As built, the caller asks
  for one explicitly: `y = crisp_gpu.cuda.empty(shape, "float")`.  It passes `y` to `launch` and gives it
  to JAX with `jnp.from_dlpack(y)`.  Crisp cannot know an output's shape on its own, so a `mod.call`
  that guessed was dropped.

### Why JAX, and its limit (decision 3)

DLPack gives JAX interop for the data, but only **eagerly**.  Inside `jax.jit` arrays are tracers with no
device pointer, so `__dlpack__` cannot be called on them.  A jit-compatible Crisp kernel means a JAX FFI
custom call (`jax.ffi`), which is a separate and larger integration.  It is a future direction, and a good
one: it is how Triton and Pallas kernels sit inside JAX programs.

Testing JAX costs one more framework install on the pod (`jax[cuda12]`, matched to the driver).  Its test
cases are the same kernels: JAX arrays in, a Crisp-allocated array out to JAX.  Because of decision 2 it is
also the test that proves export works.

## Plan (steps, in order)

1. The 16-byte base-alignment contract (decision 5): documented in crisp.h and enforced in the binding.
2. A DLPack reader in `crisp_gpu`: capsule to `DLManagedTensorVersioned` via ctypes, with the legacy
   `"dltensor"` capsule accepted too.  Mark the capsule used, and call the deleter when the launch is done.
3. A neutral CUDA launcher (`crisp_gpu.cuda`).  The binding checks, each with a clear error:
   - the device type (kDLCUDA / kDLCUDAManaged) and the device id, against the context;
   - the dtype, mapped to Crisp's element types.  complex64 should match Crisp's {re, im} complex.  The
     float8 / float4 codes are matched to Crisp's microfloats where they agree;
   - the strides against the parameter's layout (compact means row-major contiguous);
   - `byte_offset` added to the pointer;
   - the pointer (after `byte_offset`) 16-byte aligned (decision 5);
   - READ_ONLY refused for an `&out` / `&inout` parameter;
   - the stream passed to `__dlpack__`.
4. `crisp_gpu.torch` rebuilt on step 3.  Its behaviour is unchanged, and `autograd_function` stays.
5. Crisp-allocated scratch (`cuMemAlloc`, cached) and, on request, outputs exported via `__dlpack__` /
   `__dlpack_device__`.
6. Docs: writing-crisp.md (a Python section), ideal_001 (the DLPack entry, ✅), future-directions (Intel /
   oneAPI, `jax.ffi`, the hoist library mode, the DLPack 1.3 C exchange API).

## Testing

- **Local, no GPU:** the reader and its checks.  NumPy exports DLPack for CPU arrays, so dtype, shape,
  strides and offset can be checked against `np.from_dlpack`-style arrays.  The device-type refusal is
  exactly what a CPU array exercises.  These fit CI's "Compile API (C library + Python ctypes)" step.
- **H100 pod, one session:** the same small kernels with arrays from PyTorch, CuPy and JAX:
  - in-place `&out` with PyTorch and CuPy;
  - Crisp-allocated output to all three;
  - a strided / offset slice;
  - a misaligned slice refused;
  - autograd through `crisp_gpu.torch`;
  - stream synchronization (a producer stream that is not the default).

## Progress

### Step 2: the reader (2026-12-29)

`python/crisp_gpu/_dlpack.py`: pure ctypes, no framework imported; values from dlpack.h 1.4.
- `from_dlpack(x, stream=)` takes anything with `__dlpack__`, or a capsule.  It renames the capsule
  `used_dltensor[_versioned]` and calls the producer's deleter on `release()`, exactly once.
- A 1.x versioned or legacy capsule is accepted.  A legacy NULL `strides` means row-major.  Another
  major version is refused, with the deleter called, as the header says the consumer must.
- `Array.check_for(param)` checks:
  - the device;
  - the element type (the 12 the compile API names, lanes 1);
  - the rank;
  - compact / compact-offset against row-major strides (an extent-1 axis may carry any stride);
  - the 16-byte base alignment, skipped for an empty array;
  - read-only against an `&out` parameter.
- `Array.slots()` gives the role values:
  - pointer = data + byte_offset;
  - offsets 0;
  - strides and extents in elements;
  - byte-size = the span the strides reach (so negative strides are counted).

`tests/api/test_dlpack.py`: 16 tests on hand-built capsules (no framework needed; they fit CI's
Compile API step) plus NumPy / PyTorch / JAX CPU tests that skip when the framework is absent.
- Locally: 16/16, 3 skipped.
- Docker `python:3.13-slim` with numpy 2.6.0, jax 0.12.2, torch 2.16.0+cpu: 19/19.

**What the real producers showed:**
- **JAX exports every array READ_ONLY** (flags = 1).  That confirms decision 2: a JAX array can never
  be an `&out`, and the reader refuses one by name.  A read-only NumPy array is flagged the same way.
- **PyTorch and JAX answer with DLPack 1.3** although asked for `max_version=(1, 0)`.  Minor versions
  are layout-compatible, so any 1.x is accepted.
- Element types not mapped yet: complex, bool, the microfloats.  The compile API reports those tensors as
  `aggregate` or not at all, so mapping them needs the API to name them.  That is a follow-up.

### Steps 3-5: the neutral launcher, crisp_gpu.torch on top, Crisp-owned arrays (2026-12-29)

- `python/crisp_gpu/cuda.py`: the launcher from `torch.py`, now framework-neutral.
  - Tensors arrive through `_dlpack`.
  - The stream is an int handle, an object with `.cuda_stream` / `.ptr` / `__cuda_stream__`, or None
    (the legacy default stream).  Each producer is asked to sync to it.
  - Global scratch comes from `cuMemAllocAsync` (zeroed) and is freed with `cuMemFreeAsync`.
  - `Buffer` / `empty` / `zeros` are Crisp-owned arrays with `__dlpack__` / `__dlpack_device__`.  A
    consumer's stream waits on the event of the last kernel that wrote the Buffer.
- `python/crisp_gpu/torch.py` is a subclass of it (302 -> 141 lines), with the same public API.  It adds
  PyTorch's current stream as the default, PyTorch's allocator for scratch, and `autograd_function`.
- `tests/api/test_dlpack_cuda.py`: Generic (Buffers only), Torch, CuPy and Jax classes.

### Pod run 1 (H100, driver 595.112.07, cu128 image; ~9.5 min, ~$0.70)

14 of 18 errors, all "CUDA error: an illegal instruction was encountered": one early kernel poisoned
the context.  The JAX venv aborted inside XLA.  The log tails were too short to show which test came
first.  `test_dlpack.py` could not find the reader by repo path on the pod.

### Pod run 2 (L4, same driver; ~4.5 min, ~$0.05): the diagnosis

Every step and every test ran in its own process with `CUDA_LAUNCH_BLOCKING=1`.
- **The plain path passes:**
  - the minimal kernel on Crisp Buffers, with and without --differentiate;
  - chained Buffers;
  - `crisp_gpu.torch`;
  - `compute-sanitizer` memcheck: 0 errors;
  - crisp-gpu 0.5.0 from PyPI on the same kernel: also correct.
  - CuPy arrays in, Buffers out to CuPy / PyTorch / JAX, the JAX read-only refusal, strided views, the
    misaligned refusal, side streams: all pass.
- **Three real failures:**
  1. **Every scan-vec test** (CuPy, Generic, the PyTorch allocator): an illegal memory access.
     - The scan's `agg-local-scratch` is WORKGROUP-LOCAL scratch.  On PTX its pointer slot takes its byte
       offset in the dynamic shared block (`crisp_launch_param_shared_offset`, crisp.h), not a device
       pointer.
     - Both the new launcher and 0.5.0's `torch.py` gave every scratch parameter a global allocation.
       So this predates 232: no Python test had launched a kernel with local scratch.
     - Run 1's "illegal instruction" was this too.  The first scan test (CuPy's, third alphabetically)
       poisoned the context.
     - **Fixed:** local scratch gets its shared offset, and nothing is allocated for it.
  2. **autograd:** PyTorch refuses to DLPack-export a tensor that requires grad.  The old path read
     `data_ptr()`.  **Fixed:** the torch layer binds `v.detach()`, which shares the storage.
  3. **test_dlpack.py segfaulted on the pod's Python 3.12** (it passed on 3.13).  The hand-built
     `Producer(...)` was a temporary, freed before the reader used the struct and deleter its capsule
     points at.  **Fixed:** the test keeps every producer alive, as a real producer's `manager_ctx`
     does.  The reader-path fallback to the installed `crisp_gpu._dlpack` was also added.

### Pod run 3 (L4; ~4 min, ~$0.05): the fixes, test by test

The rebuilt wheel, each test in its own process:
- PyTorch + CuPy environment: 18/18;
- JAX environment: Generic + JAX 6/6;
- the CPU reader tests: 19 run, 1 skip, in both;
- `compute-sanitizer`: 0 errors;
- 0.5.0 on the same kernel: still correct.

### Pod run 4 (RTX A4000, sm_86; ~5.5 min, ~$0.02): whole suites, one process per environment

PyTorch, CuPy and Crisp sharing one process and one primary context, as users run them:
- env A (PyTorch + CuPy): 16 pass, the 2 JAX tests skip;
- env B (JAX): the 6 Generic + JAX tests pass, the 12 PyTorch / CuPy tests skip;
- the CPU tests pass in both.

Three architectures in all (sm_90 in run 1, sm_89, sm_86).  Every pod was confirmed terminated.  Total
pod spend for 232: about $0.82, most of it run 1 on the H100 fallback (the cheap cards were out of stock).

### Step 6: docs

- ideal_001:
  - the intro's DLPack claim is corrected (it listed NumPy, whose arrays are on the CPU) and marked ✅;
  - a new "From Python: `crisp_gpu` and DLPack ✅" section closes the C API chapter.
- writing-crisp.md §21: "Running kernels from Python".
- future-directions.md: "DLPack beyond CUDA arrays" (Intel / oneAPI, `jax.ffi`, more element types, a
  per-kernel alignment figure, clusters / TMA from Python, a library hoist, the 1.3 C exchange API).
- CI: step 13.5 runs `tests/api/test_dlpack.py`.  Its frameworks are optional; the hand-built capsules
  need none.

## Finishing 232 (definition of done)

- Compiler: untouched, so there is nothing to fold and the reference / call-graph / globals / specials
  regenerators have nothing new to see.  No E2E or negative spec: the tests are Python
  (`tests/api/test_dlpack.py` in CI and `tests/run-all-tests.bat`; `tests/api/test_dlpack_cuda.py` on pods).
- The local-scratch launch bug is logged as BUG 218 (fixed) in plan/bugs.md.  0.5.0 on PyPI has it.
- User-facing: `python/README-pypi.md` (the PyPI page) and `INSTALL.md` now mention `crisp_gpu.cuda`.
- Open for Chris: decision 5 (16-byte base alignment); whether to publish a 0.5.1 wheel with the fix.

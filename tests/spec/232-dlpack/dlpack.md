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

- **The compiler: one small addition.** The compile API already reports, for each kernel parameter:
  - its element type, rank, layout, direction, purpose and adjoint pairing;
  - its slot roles: pointer, extent, stride, offset, byte-size, length.

  A DLTensor carries exactly that information.  The one gap: the API does not report a parameter's
  `:align`, and DLPack does not guarantee alignment (the spec says frameworks pass `byte_offset = 0` and
  arbitrary pointers).  So the API gets a small new query, `crisp_param_align`.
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
2. **Callers pass the arrays they can write; Crisp allocates only what nobody else can (proposed,
   pending Chris).**  Background below.
3. **Frameworks tested: PyTorch, CuPy and JAX (proposed, pending Chris).**  JAX is eager only; see below.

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
- Crisp allocates and exports outputs only when asked, the case JAX needs: `mod.call(...)` returns the
  outputs.

### Why JAX, and its limit (decision 3)

DLPack gives JAX interop for the data, but only **eagerly**.  Inside `jax.jit` arrays are tracers with no
device pointer, so `__dlpack__` cannot be called on them.  A jit-compatible Crisp kernel means a JAX FFI
custom call (`jax.ffi`), which is a separate and larger integration.  It is a future direction, and a good
one: it is how Triton and Pallas kernels sit inside JAX programs.

Testing JAX costs one more framework install on the pod (`jax[cuda12]`, matched to the driver).  Its test
cases are the same kernels: JAX arrays in, a Crisp-allocated array out to JAX.  Because of decision 2 it is
also the test that proves export works.

## Plan (steps, in order)

1. `crisp_param_align` in the compile API (src/api.lisp + crisp_api.h + Python's Param).
2. A DLPack reader in `crisp_gpu`: capsule to `DLManagedTensorVersioned` via ctypes, with the legacy
   `"dltensor"` capsule accepted too.  Mark the capsule used, and call the deleter when the launch is done.
3. A neutral CUDA launcher (`crisp_gpu.cuda`).  The binding checks, each with a clear error:
   - the device type (kDLCUDA / kDLCUDAManaged) and the device id, against the context;
   - the dtype, mapped to Crisp's element types.  complex64 should match Crisp's {re, im} complex.  The
     float8 / float4 codes are matched to Crisp's microfloats where they agree;
   - the strides against the parameter's layout (compact means row-major contiguous);
   - `byte_offset` added to the pointer;
   - the pointer's alignment against `:align`;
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

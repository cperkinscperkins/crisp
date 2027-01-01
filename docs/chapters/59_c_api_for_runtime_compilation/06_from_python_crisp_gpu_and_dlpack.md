# From Python: `crisp_gpu` and DLPack ✅


The `crisp_gpu` wheel drives this API.  `crisp_gpu.cuda` loads a module's PTX into the device's primary
CUDA context (the one PyTorch, CuPy and JAX use) and launches kernels on any framework's arrays through
**DLPack**: no copies, and no framework is imported.

```python
import crisp_gpu.cuda as cc
mod = cc.compile(src)                          # PTX for this GPU, loaded
mod.launch("square_scale", x=x, w=w, y=y)      # PyTorch / CuPy / JAX / ... CUDA arrays, by parameter name
y = cc.empty((n,), "float")                    # an array Crisp owns, for frameworks whose arrays are immutable
mod.launch("square_scale", x=jx, w=jw, y=y)
jy = jax.numpy.from_dlpack(y)                  # no copy
```

- **Each array is checked against the parameter the API describes**, and refused by name:
  - its device (CUDA);
  - its element type, rank and layout (`:compact` / `:compact-offset` need dense row-major data;
    `:strided` takes a view's strides as they are);
  - a **16-byte aligned** start: generated code assumes up to 16 (4-float loads, 2-double stores), so
    a slice such as `x[1:]` is refused rather than faulting;
  - writability: a read-only array, such as every JAX array, cannot be an `&out`.
- **Arguments are placed by role** (`crisp_param_slot`); the grid comes from the launch object.
- **A repeated launch is cheap** (about 20 µs of host time).  What the compile API says about a kernel is read
  on its first launch, and the grid once per shape.  A `Buffer`, and a PyTorch tensor launched on PyTorch's
  current stream, are read directly rather than through a DLPack capsule.
- **The compiler's implicit scratch is handled here.**  Global scratch comes from CUDA's stream-ordered
  allocator.  Workgroup-local scratch is placed in the dynamic shared block at its offset.
- **Streams.**  A launch runs on the stream given (an int handle, or a PyTorch / CuPy stream), and each
  array's producer is asked to make its pending writes visible to that stream first.
- **Crisp-owned arrays.**  `cc.empty` / `cc.zeros` give `Buffer`s that export DLPack themselves.  A
  consumer waits for the last kernel that wrote one.
- **`crisp_gpu.torch`** is the same launcher with PyTorch's current stream and allocator, plus
  `autograd_function`: forward and gradient both run as Crisp kernels.
- CUDA only for now.  Intel (oneAPI DLPack arrays), JAX inside `jax.jit`, and complex / bool /
  microfloat element types are future directions.


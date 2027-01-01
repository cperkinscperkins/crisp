"""Endeavour 232: crisp_gpu.cuda / crisp_gpu.torch on a real CUDA GPU, with PyTorch, CuPy and JAX arrays.

    python3 tests/api/test_dlpack_cuda.py          (needs crisp_gpu importable and an NVIDIA GPU)

Each framework's tests skip when it is not installed.  JAX is told not to preallocate most of the GPU
(XLA_PYTHON_CLIENT_PREALLOCATE=false) so it can share the device with PyTorch and CuPy.
"""
import importlib.util
import os
import struct
import unittest

os.environ.setdefault("XLA_PYTHON_CLIENT_PREALLOCATE", "false")

import crisp_gpu                     # noqa: E402
import crisp_gpu.cuda as cc          # noqa: E402
from crisp_gpu.cuda import DLPackError  # noqa: E402


def have(mod):
    return importlib.util.find_spec(mod) is not None


SRC = r'''
(def-type vec-t (vector float :address-space :global :align :compact))
(def-type svec-t (vector float :address-space :global :align :strided))
(def-type u-vec (vector uint :address-space :global :align :compact))

(def-kernel square_scale (X W &out Y)
  (declare #'(vec-t vec-t &out vec-t => nil)
           (global-size :derive-from X :strategy :one-thread-per)
           (local-size  :set-to 256))
  (loop-vector-stride X (i)
    (set! (~ Y i) (* (~ X i) (~ X i) (~ W i)))))

(def-kernel strided_double (X &out Y)
  (declare #'(svec-t &out svec-t => nil)
           (global-size :derive-from X :strategy :one-thread-per)
           (local-size  :set-to 64))
  (loop-vector-stride X (i)
    (set! (~ Y i) (* 2.0 (~ X i)))))

;; BUG 226: a grid sized by occupancy.  scale is the guide's first kernel, exactly (no local-size);
;; grid_stride_256 has 256-thread groups.  Both grids are smaller than the work, so the stride loop runs.
(def-kernel scale (A &out B)
  (declare #'(vec-t &out vec-t => nil)
           (global-size :derive-from A :strategy :strided))
  (loop-vector-stride A (i)
    (set! (~ B i) (* 2.0 (~ A i)))))

(def-kernel grid_stride_256 (A &out B)
  (declare #'(vec-t &out vec-t => nil)
           (global-size :derive-from A :strategy :strided)
           (local-size  :set-to 256))
  (loop-vector-stride A (i)
    (set! (~ B i) (+ 1.0 (~ A i)))))

(def-kernel scan_vec_inclusive (a &out out)
  (declare #'(u-vec &out u-vec => nil)
           (global-size :set-to 128)
           (local-size  :set-to 32))
  (scan-vec #'+ a 0u out))
'''

MOD = cc.compile(SRC, flags=["--differentiate"])
N = 1000


def floats(b):
    return list(struct.unpack(f"<{len(b) // 4}f", b))


class Generic(unittest.TestCase):
    """crisp_gpu.cuda with only Crisp's own Buffers: no framework at all."""

    def test_buffers_only(self):
        x = cc.empty((N,)).from_bytes(struct.pack(f"<{N}f", *[i * 0.5 for i in range(N)]))
        w = cc.empty((N,)).from_bytes(struct.pack(f"<{N}f", *[3.0] * N))
        y = cc.zeros((N,))
        MOD.launch("square_scale", x=x, w=w, y=y)
        got = floats(y.to_bytes())
        self.assertEqual(got[:4], [0.0, 0.75, 3.0, 6.75])
        self.assertAlmostEqual(got[-1], (999 * 0.5) ** 2 * 3.0, places=1)

    def test_buffer_output_feeds_the_next_launch(self):
        x = cc.empty((N,)).from_bytes(struct.pack(f"<{N}f", *[2.0] * N))
        y, z = cc.empty((N,)), cc.empty((N,))
        MOD.launch("square_scale", x=x, w=x, y=y)      # 8
        MOD.launch("square_scale", x=y, w=x, y=z)      # 8 * 8 * 2
        self.assertEqual(set(floats(z.to_bytes())), {128.0})

    def test_scratch_twice(self):
        n = 128
        a = cc.empty((n,), "uint").from_bytes(struct.pack(f"<{n}I", *range(n)))
        for _ in range(3):                             # decoupled look-back needs zeroed scratch each time
            out = cc.zeros((n,), "uint")
            MOD.launch("scan_vec_inclusive", a=a, out=out)
            got = list(struct.unpack(f"<{n}I", out.to_bytes()))
            self.assertEqual(got, [i * (i + 1) // 2 for i in range(n)])

    def test_strided_grid(self):
        """BUG 226: a :strategy :strided kernel launches, with a grid of (blocks per SM x SMs) groups --
        asked of the driver here, not of the launcher -- and its stride loop covers the rest."""
        import ctypes
        n = 1 << 22
        x = cc.empty((n,)).from_bytes(struct.pack(f"<{n}f", *[float(i % 1000) for i in range(n)]))
        # the driver is asked directly, with this test's own bindings, so the test also runs (and fails at
        # the launch, with BUG 226's message) against a launcher from before the fix: the positive control
        cuda = cc._driver()
        occupancy = cuda.cuOccupancyMaxActiveBlocksPerMultiprocessor
        occupancy.argtypes = [ctypes.POINTER(ctypes.c_int), ctypes.c_void_p, ctypes.c_int, ctypes.c_size_t]
        occupancy.restype = ctypes.c_int
        sms = ctypes.c_int()
        cc._cu(cuda.cuDeviceGetAttribute(ctypes.byref(sms), 16,       # CU_DEVICE_ATTRIBUTE_MULTIPROCESSOR_COUNT
                                         MOD.device_index), "cuDeviceGetAttribute")
        for name, f in (("scale", lambda v: 2.0 * v), ("grid_stride_256", lambda v: v + 1.0)):
            y = cc.zeros((n,))
            g, b = MOD.launch(name, a=x, b=y)
            per_sm = ctypes.c_int()
            cc._cu(occupancy(ctypes.byref(per_sm), MOD._fns[name], b[0] * b[1] * b[2], 0), "occupancy")
            self.assertEqual(g, (per_sm.value * sms.value, 1, 1), name)
            self.assertLess(g[0] * b[0], n, f"{name}: the grid covers the work; the stride loop is untested")
            got = floats(y.to_bytes())
            bad = [i for i in range(n) if got[i] != f(float(i % 1000))]
            self.assertEqual(bad[:5], [], f"{name}: {len(bad)} wrong of {n}")

    def test_missing_and_wrong_type(self):
        with self.assertRaisesRegex(TypeError, "missing argument 'w'"):
            MOD.launch("square_scale", x=cc.empty((4,)), y=cc.empty((4,)))
        with self.assertRaisesRegex(DLPackError, "is float; got a uint array"):
            MOD.launch("square_scale", x=cc.empty((4,), "uint"), w=cc.empty((4,)), y=cc.empty((4,)))


@unittest.skipUnless(have("torch"), "torch not installed")
class Torch(unittest.TestCase):

    def setUp(self):
        import torch
        self.torch = torch
        self.x = torch.linspace(-2, 2, N, device="cuda")
        self.w = torch.rand(N, device="cuda")

    def test_generic_launcher_on_torch_tensors(self):
        y = self.torch.empty_like(self.x)
        MOD.launch("square_scale", x=self.x, w=self.w, y=y)
        self.torch.testing.assert_close(y, self.x * self.x * self.w)

    def test_torch_layer_unchanged(self):
        import crisp_gpu.torch as ct
        tm = ct.load(MOD.module)
        y = self.torch.empty_like(self.x)
        tm.launch("square_scale", x=self.x, w=self.w, y=y)
        self.torch.testing.assert_close(y, self.x * self.x * self.w)
        with self.assertRaisesRegex(TypeError, "must be a CUDA tensor"):
            tm.launch("square_scale", x=self.x.cpu(), w=self.w, y=y)

    def test_alternating_sizes(self):
        """BUG 227: the launcher keeps each kernel's geometry per shape; alternating sizes must follow it,
        in the torch layer (tensors read directly) and the generic one (through DLPack)."""
        import crisp_gpu.torch as ct
        torch = self.torch
        tm = ct.load(MOD.module)
        for m in (tm, MOD):
            for n in (N, 3 * N + 7, N, 3 * N + 7, 1):
                x = torch.linspace(-1, 1, n, device="cuda")
                w = torch.rand(n, device="cuda")
                y = torch.full((n + 64,), -7.0, device="cuda")      # a tail past n that must stay untouched
                g, b = m.launch("square_scale", x=x, w=w, y=y[:n])
                self.assertEqual(g[0], (n + b[0] - 1) // b[0])
                torch.testing.assert_close(y[:n], x * x * w)
                self.assertEqual(float(y[n:].sub(-7.0).abs().sum()), 0.0)

    def test_torch_layer_streams(self):
        """The torch layer reads a tensor directly only on PyTorch's current stream (a side stream made
        current included); with stream= another one, DLPack orders the tensor's writes first."""
        import crisp_gpu.torch as ct
        torch = self.torch
        tm = ct.load(MOD.module)
        s = torch.cuda.Stream()
        with torch.cuda.stream(s):                                  # current: the direct read
            x = torch.full((N,), 3.0, device="cuda") * 1.0
            y = torch.empty_like(x)
            tm.launch("square_scale", x=x, w=x, y=y)
        s.synchronize()
        self.assertEqual(float(y.min()), 27.0)
        big = torch.rand(1 << 24, device="cuda")                    # keep the current stream busy ...
        x = (big.sort().values[:N] * 0.0 + 2.0).contiguous()        # ... and write x at its end
        y = torch.empty_like(x)
        tm.launch("square_scale", x=x, w=x, y=y, stream=s)          # not current: through DLPack
        s.synchronize()
        self.assertEqual((float(y.min()), float(y.max())), (8.0, 8.0))

    def test_torch_layer_direct_read_checks(self):
        """The direct read is checked like a DLPack one: the same refusals; requires_grad is fine."""
        import crisp_gpu.torch as ct
        torch = self.torch
        tm = ct.load(MOD.module)
        y = torch.empty_like(self.x)
        tm.launch("square_scale", x=self.x.clone().requires_grad_(), w=self.w, y=y)
        torch.testing.assert_close(y, self.x * self.x * self.w)
        with self.assertRaisesRegex(DLPackError, "row-major"):
            tm.launch("square_scale", x=self.x[::2], w=self.w[::2], y=torch.empty(N // 2, device="cuda"))
        with self.assertRaisesRegex(DLPackError, "not 16-byte aligned"):
            tm.launch("square_scale", x=self.x[1:], w=self.w[1:], y=torch.zeros(N - 1, device="cuda"))
        with self.assertRaisesRegex(DLPackError, "x is float; got a int array"):
            tm.launch("square_scale", x=torch.zeros(N, dtype=torch.int32, device="cuda"), w=self.w, y=y)
        xs = torch.arange(3 * N, dtype=torch.float32, device="cuda")[::3]
        ys = torch.zeros(N, device="cuda")
        tm.launch("strided_double", x=xs, y=ys)
        torch.testing.assert_close(ys, 2 * xs)

    def test_autograd(self):
        import crisp_gpu.torch as ct
        f = ct.autograd_function(ct.load(MOD.module), "square_scale")
        x, w = self.x.clone().requires_grad_(), self.w.clone().requires_grad_()
        g = self.torch.rand(N, device="cuda")
        y = f(x, w)
        y.backward(g)
        self.torch.testing.assert_close(x.grad, 2 * self.x * self.w * g)
        self.torch.testing.assert_close(w.grad, self.x * self.x * g)

    def test_strided_views(self):
        xs = self.torch.arange(3 * N, dtype=self.torch.float32, device="cuda")[::3]   # stride 3
        big = self.torch.zeros(2 * N, device="cuda")
        ys = big[::2]                                                                   # stride 2
        MOD.launch("strided_double", x=xs, y=ys)
        self.torch.testing.assert_close(ys, 2 * xs)
        self.assertEqual(float(big[1::2].abs().sum()), 0.0)                             # gaps untouched

    def test_compact_refuses_a_strided_view(self):
        with self.assertRaisesRegex(DLPackError, "row-major"):
            MOD.launch("square_scale", x=self.x[::2], w=self.w[::2], y=self.torch.empty(N // 2, device="cuda"))

    def test_misaligned_slice_refused(self):
        y = self.torch.zeros(N - 1, device="cuda")
        with self.assertRaisesRegex(DLPackError, "not 16-byte aligned"):
            MOD.launch("square_scale", x=self.x[1:], w=self.w[1:], y=y)
        self.assertEqual(float(y.abs().sum()), 0.0)

    def test_side_stream(self):
        torch = self.torch
        s = torch.cuda.Stream()
        with torch.cuda.stream(s):
            x = torch.full((N,), 3.0, device="cuda") * 1.0        # produced on s
            y = torch.empty_like(x)
        MOD.launch("square_scale", x=x, w=x, y=y, stream=s)
        s.synchronize()
        self.assertEqual(float(y.min()), 27.0)

    def test_buffer_to_torch(self):
        y = cc.empty((N,))
        MOD.launch("square_scale", x=self.x, w=self.w, y=y)
        t = self.torch.from_dlpack(y)
        self.torch.testing.assert_close(t, self.x * self.x * self.w)

    def test_scratch_with_torch_allocator(self):
        import crisp_gpu.torch as ct
        tm = ct.load(MOD.module)                     # scratch from PyTorch's allocator, not cuMemAllocAsync
        a = cc.empty((128,), "uint").from_bytes(struct.pack("<128I", *range(128)))
        for _ in range(2):
            out = cc.zeros((128,), "uint")
            tm.launch("scan_vec_inclusive", a=a, out=out)
            self.torch.cuda.synchronize()
            self.assertEqual(list(struct.unpack("<128I", out.to_bytes())), [i * (i + 1) // 2 for i in range(128)])


@unittest.skipUnless(have("cupy"), "cupy not installed")
class CuPy(unittest.TestCase):

    def test_cupy_arrays(self):
        import cupy as cp
        x = cp.linspace(-2, 2, N, dtype=cp.float32)
        w = cp.random.rand(N, dtype=cp.float32)
        y = cp.empty_like(x)
        MOD.launch("square_scale", x=x, w=w, y=y)
        cp.testing.assert_allclose(y, x * x * w, rtol=1e-6)

    def test_cupy_scan_and_stream(self):
        import cupy as cp
        s = cp.cuda.Stream(non_blocking=True)
        with s:
            a = cp.arange(128, dtype=cp.uint32)
            out = cp.zeros(128, dtype=cp.uint32)
        MOD.launch("scan_vec_inclusive", a=a, out=out, stream=s)
        s.synchronize()
        cp.testing.assert_array_equal(out, cp.cumsum(cp.arange(128, dtype=cp.uint32)))

    def test_buffer_to_cupy(self):
        import cupy as cp
        x = cp.full(N, 2.0, dtype=cp.float32)
        y = cc.empty((N,))
        MOD.launch("square_scale", x=x, w=x, y=y)
        cp.testing.assert_array_equal(cp.from_dlpack(y), cp.full(N, 8.0, dtype=cp.float32))


@unittest.skipUnless(have("jax"), "jax not installed")
class Jax(unittest.TestCase):

    def test_jax_in_buffer_out(self):
        import jax
        import jax.numpy as jnp
        if not any(d.platform == "gpu" for d in jax.devices()):
            self.skipTest("jax has no GPU backend here")
        x = jnp.linspace(-2, 2, N, dtype=jnp.float32)
        w = jnp.full((N,), 0.5, dtype=jnp.float32)
        y = cc.empty((N,))
        MOD.launch("square_scale", x=x, w=w, y=y)
        jy = jnp.from_dlpack(y)
        self.assertTrue(bool(jnp.allclose(jy, x * x * w)))
        self.assertEqual(jy.devices(), x.devices())

    def test_jax_array_cannot_be_an_output(self):
        import jax
        import jax.numpy as jnp
        if not any(d.platform == "gpu" for d in jax.devices()):
            self.skipTest("jax has no GPU backend here")
        x = jnp.ones((N,), dtype=jnp.float32)
        with self.assertRaisesRegex(DLPackError, "read-only"):
            MOD.launch("square_scale", x=x, w=x, y=jnp.zeros((N,), dtype=jnp.float32))


if __name__ == "__main__":
    print("crisp_gpu", crisp_gpu.__version__, "on", cc.arch(), flush=True)
    for m in ("torch", "cupy", "jax"):
        if have(m):
            mod = __import__(m)
            print(f"  {m} {mod.__version__}", flush=True)
    unittest.main(verbosity=2)

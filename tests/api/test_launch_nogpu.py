"""crisp_gpu.cuda.CudaModule.launch with libcuda replaced by a fake: no GPU needed (endeavours 226, 236).

The launcher keeps what the compile API says about a kernel (its slots) and the launch object's answer
(grid, shared bytes, scratch sizes) per the inputs it was given (BUG 227).  These tests hold it to:
  - warm = cold: every driver call a launch makes, packed argument bytes included, is the same with the
    caches warm as with them emptied before each launch;
  - a repeated launch asks the compile API nothing;
  - the geometry follows the shapes (alternating sizes), :strided grids included (BUG 226);
  - the argument checks, and their messages, on every launch;
  - two threads launching one kernel at once each launch what they asked for.
Run against an installed crisp_gpu (it compiles through the wheel):  python tests/api/test_launch_nogpu.py
"""
import ctypes
import threading
import unittest

import crisp_gpu
import crisp_gpu.cuda as cc
from crisp_gpu._dlpack import DLPackError

SMS = 100
LOG = []
SCRATCH = 0x7000000


def _plain(a):
    if isinstance(a, ctypes.Array):                     # cuLaunchKernel's params: 8 bytes per slot
        return tuple(ctypes.string_at(p, 8).hex() for p in a)
    if isinstance(a, (ctypes.c_void_p, ctypes.c_int, ctypes.c_uint64, ctypes.c_size_t)):
        return a.value
    if isinstance(a, bytes):
        return a.decode(errors="replace")
    if type(a).__name__ == "CArgObject":                # byref(x): an out-parameter
        return "&"
    return a


def _set(ref, value):
    ref._obj.value = value
    return 0


class FakeCuda:
    """Every libcuda entry crisp_gpu.cuda calls, returning CUDA_SUCCESS; each call is logged."""
    def __init__(self):
        self.next = 0x10000

    def __getattr__(self, name):
        def f(*a):
            LOG.append((name,) + tuple(_plain(x) for x in a))
            return 0
        return f

    def cuDeviceGetAttribute(self, ref, attr, dev):
        return _set(ref, {75: 9, 76: 0, 16: SMS}.get(attr, 1))

    def cuCtxGetCurrent(self, ref):
        return _set(ref, 0x1)

    def cuCtxGetDevice(self, ref):
        return _set(ref, 0)

    def cuDevicePrimaryCtxRetain(self, ref, dev):
        return _set(ref, 0x1)

    def cuModuleLoadData(self, ref, data):
        return _set(ref, 0x2)

    def _addr(self, ref, n=1):
        self.next += (max(n, 1) + 255) // 256 * 256
        return _set(ref, self.next)

    def cuModuleGetFunction(self, ref, mod, name):
        return self._addr(ref)

    def cuMemAlloc_v2(self, ref, n):
        return self._addr(ref, n)

    def cuEventCreate(self, ref, flags):
        return self._addr(ref)

    def cuMemAllocAsync(self, ref, n, stream):          # one address, so two runs compare equal
        LOG.append(("cuMemAllocAsync", n, _plain(stream)))
        return _set(ref, SCRATCH)

    def cuOccupancyMaxActiveBlocksPerMultiprocessor(self, ref, fn, threads, shared):
        LOG.append(("cuOccupancyMaxActiveBlocksPerMultiprocessor", _plain(fn), threads, shared))
        return _set(ref, 4 if threads == 256 else 8)


class CountingLib:
    """The compile API library, counting the calls made through it."""
    def __init__(self, lib):
        self._lib, self.calls = lib, 0

    def __getattr__(self, name):
        f = getattr(self._lib, name)

        def counted(*a):
            self.calls += 1
            return f(*a)
        return counted


class View:
    """A DLPack producer for any shape / strides / element offset over a Buffer (not itself a Buffer, so
    it goes through the DLPack reader)."""
    def __init__(self, buf, shape, strides, offset=0):
        self.buf, self.shape, self.strides, self.offset = buf, tuple(shape), tuple(strides), offset

    def __dlpack_device__(self):
        return (cc._dlpack.CUDA, 0)

    def __dlpack__(self, *, stream=None, max_version=None, dl_device=None, copy=None):
        m = cc._dlpack.DLManagedTensorVersioned()
        shape = (ctypes.c_int64 * len(self.shape))(*self.shape)
        strides = (ctypes.c_int64 * len(self.shape))(*self.strides)
        t = m.dl_tensor
        t.data = self.buf.ptr
        t.device.device_type, t.device.device_id = cc._dlpack.CUDA, 0
        t.ndim = len(self.shape)
        t.dtype.code, t.dtype.bits = cc._dlpack.CRISP_TO_DL[self.buf.dtype]
        t.dtype.lanes = 1
        t.shape, t.strides, t.byte_offset = shape, strides, self.offset * self.buf.itemsize
        m.version.major, m.version.minor, m.flags = 1, 0, 0
        m.deleter = cc._EXPORT_DELETER_ADDR
        addr = ctypes.addressof(m)
        cc._exports[addr] = (self, m, shape, strides)
        return cc._PyCapsule_New(addr, cc._dlpack._NAME_V, ctypes.cast(cc._CAPSULE_DESTRUCTOR, cc._P))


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
(def-kernel mscale (M s k &out R)
  (declare #'((in-mat float :compact) float int &out (out-mat float :compact) => nil)
           (global-size :set-to 64)
           (local-size  :set-to 64))
  (when-thread-is 0
    (set! (~ R 0 k) (* s (~ M 0 k)))))
'''

cc._cuda = FakeCuda()
cc._driver = lambda: cc._cuda
MOD = cc.CudaModule(crisp_gpu.compile(SRC, target="ptx", flags=["--ir-target-arch=sm_90"],
                                      name="test_launch_nogpu.crisp"), device=0)
B = cc.empty


def _script():
    """A fixed list of launches (name, kwargs): every kind of parameter, alternating sizes."""
    out = []
    for n in (4096, 1000, 4096, 1000, 77):
        x, w, y = B((n,)), B((n,)), B((n,))
        big = B((2 * n + 4,))
        out += [("square_scale", dict(x=x, w=w, y=y)),
                ("square_scale", dict(x=View(x, (n,), (1,)), w=w, y=View(y, (n,), (1,)))),
                ("square_scale", dict(x=x, w=x, y=y, stream=0x5000)),
                ("scale", dict(a=x, b=y)),
                ("grid_stride_256", dict(a=x, b=y)),
                ("scan_vec_inclusive", dict(a=B((n,), "uint"), out=B((n,), "uint"))),
                ("strided_double", dict(x=View(big, (n,), (2,)), y=View(big, (n,), (2,), 4)))]
    m, r = B((4, 16)), B((4, 16))
    for s, k in ((2.0, 3), (2.5, 3), (2.0, 7), (3, 7), (2.0, 3)):
        out.append(("mscale", dict(m=m, s=s, k=k, r=r)))
    return out


def _run(script, cold):
    """The driver calls SCRIPT makes, the launcher's caches emptied before every launch when COLD."""
    del LOG[:]
    for name, kw in script:
        if cold:
            MOD._plans.clear()
        LOG.append(("launch", name, repr(MOD.launch(name, **kw))))
    return [r for r in LOG if r[0] != "cuFuncSetAttribute"]   # a warm launch opts in to shared once


class Launch(unittest.TestCase):

    def test_warm_equals_cold(self):
        script = _script()
        _run(script, cold=False)          # first: the occupancy answers (per module, BUG 226) are asked, and
        #                                   each output Buffer gets its write event, so both runs below start alike
        warm = _run(script, cold=False)
        cold = _run(script, cold=True)
        self.assertEqual(sum(r[0] == "cuLaunchKernel" for r in cold), 40)
        self.assertEqual(warm, cold)

    def test_warm_launch_asks_nothing(self):
        lib = MOD.module._lib
        counting = MOD.module._lib = CountingLib(lib)
        try:
            for name, kw in _script():
                MOD.launch(name, **kw)                 # warm: plan and this geometry known
                counting.calls = 0
                MOD.launch(name, **kw)
                self.assertEqual(counting.calls, 0, f"{name}: {counting.calls} compile-API calls on a repeat")
            x, y = B((12345,)), B((12345,))
            counting.calls = 0
            MOD.launch("square_scale", x=x, w=x, y=y)   # a new size: the launch object, but no slot queries
            self.assertGreater(counting.calls, 0)
            self.assertLess(counting.calls, 30)
        finally:
            MOD.module._lib = lib

    def test_geometry_follows_the_shapes(self):
        for n in (1 << 20, 1000, 1 << 20, 1000):
            a, b = B((n,)), B((n,))
            self.assertEqual(MOD.launch("square_scale", x=a, w=a, y=b), (((n + 255) // 256, 1, 1), (256, 1, 1)))
            self.assertEqual(MOD.launch("scale", a=a, b=b), ((SMS * 8, 1, 1), (1, 1, 1)))
            self.assertEqual(MOD.launch("grid_stride_256", a=a, b=b), ((SMS * 4, 1, 1), (256, 1, 1)))

    def test_checks_on_every_launch(self):
        for _ in range(2):
            with self.assertRaisesRegex(TypeError, "square_scale: missing argument 'w'"):
                MOD.launch("square_scale", x=B((4,)), y=B((4,)))
            with self.assertRaisesRegex(DLPackError, "x is float; got a uint array"):
                MOD.launch("square_scale", x=B((4,), "uint"), w=B((4,)), y=B((4,)))
            with self.assertRaisesRegex(DLPackError, "x has rank 1; got a 2-d array"):
                MOD.launch("square_scale", x=B((4, 4)), w=B((4,)), y=B((4,)))
            with self.assertRaisesRegex(DLPackError, "row-major"):
                MOD.launch("square_scale", x=View(B((8,)), (4,), (2,)), w=B((4,)), y=B((4,)))
            with self.assertRaisesRegex(DLPackError, "not 16-byte aligned"):
                MOD.launch("square_scale", x=View(B((8,)), (4,), (1,), 1), w=B((4,)), y=B((4,)))
            MOD.launch("square_scale", x=B((4,)), w=B((4,)), y=B((4,)))     # and then it still launches

    def test_threads(self):
        sizes = (4096, 1000)
        bufs = {n: (B((n,)), B((n,))) for n in sizes}
        want = {}
        for n in sizes:                               # what one launch of each size sends, alone
            del LOG[:]
            MOD.launch("square_scale", x=bufs[n][0], w=bufs[n][0], y=bufs[n][1])
            want[n] = [r for r in LOG if r[0] == "cuLaunchKernel"][0]
        del LOG[:]
        errors = []

        def work(n):
            try:
                for _ in range(300):
                    MOD.launch("square_scale", x=bufs[n][0], w=bufs[n][0], y=bufs[n][1])
            except Exception as e:                    # noqa: BLE001 -- reported below
                errors.append(e)
        ts = [threading.Thread(target=work, args=(n,)) for n in sizes for _ in range(2)]
        for t in ts:
            t.start()
        for t in ts:
            t.join()
        self.assertEqual(errors, [])
        got = [r for r in LOG if r[0] == "cuLaunchKernel"]
        self.assertEqual(len(got), 1200)
        self.assertEqual([r for r in got if r not in (want[4096], want[1000])][:2], [])


if __name__ == "__main__":
    unittest.main(verbosity=2)

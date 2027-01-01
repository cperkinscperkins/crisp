"""Endeavour 232: crisp_gpu._dlpack, the DLPack reader and its parameter checks.  No GPU needed.

    python3 tests/api/test_dlpack.py

Hand-built capsules (ctypes) cover what no framework produces on demand -- the read-only flag, the
legacy unversioned capsule, a 2.x version, the deleter running exactly once.  NumPy / PyTorch / JAX
CPU arrays, when those are installed, check the reader against real producers.
"""
import ctypes
import importlib.util
import os
import sys
import unittest
from collections import namedtuple

HERE = os.path.dirname(os.path.abspath(__file__))
# Load the reader on its own: crisp_gpu/__init__ needs the compiled C library, the reader does not.
# In the repo it is read from python/crisp_gpu; elsewhere (a pod with the wheel) the installed copy.
_path = os.path.join(HERE, "..", "..", "python", "crisp_gpu", "_dlpack.py")
if os.path.exists(_path):
    _spec = importlib.util.spec_from_file_location("crisp_dlpack", _path)
    D = importlib.util.module_from_spec(_spec)
    _spec.loader.exec_module(D)
else:
    import crisp_gpu._dlpack as D  # noqa: E402

Param = namedtuple("Param", "name element_type rank layout direction")


def have(mod):
    return importlib.util.find_spec(mod) is not None


# ---- a hand-built producer ---------------------------------------------------------------------
_api = ctypes.pythonapi
_api.PyCapsule_New.restype = ctypes.py_object
_api.PyCapsule_New.argtypes = [ctypes.c_void_p, ctypes.c_char_p, ctypes.c_void_p]


_LIVE = []   # every hand-built producer, alive for the whole run (the capsules point into them)


class Producer:
    """A DLPack producer over a ctypes buffer: SHAPE / STRIDES in elements, OFFSET in elements from
    the buffer start, FLAGS, VERSION (None = the legacy unversioned capsule)."""

    def __init__(self, code, bits, shape, strides=None, offset=0, flags=0, version=(1, 0), device=D.CPU,
                 lanes=1, nbytes=4096):
        self.buf = ctypes.create_string_buffer(nbytes + 64)
        base = ctypes.addressof(self.buf)
        self.base = (base + 63) & ~63                          # a 64-byte aligned start
        self.itemsize = (bits * lanes + 7) // 8
        self.shape = (ctypes.c_int64 * len(shape))(*shape)
        self.strides = (ctypes.c_int64 * len(shape))(*strides) if strides is not None else None
        self.deleted = 0
        self._deleter = D._DELETER(self._delete)
        if version is None:
            self.m = D.DLManagedTensor()
        else:
            self.m = D.DLManagedTensorVersioned()
            self.m.version.major, self.m.version.minor = version
            self.m.flags = flags
        t = self.m.dl_tensor
        t.data = self.base
        t.byte_offset = offset * self.itemsize
        t.device.device_type, t.device.device_id = device, 0
        t.ndim = len(shape)
        t.dtype.code, t.dtype.bits, t.dtype.lanes = code, bits, lanes
        t.shape = self.shape
        t.strides = self.strides
        self.m.deleter = ctypes.cast(self._deleter, ctypes.c_void_p)
        self.versioned = version is not None
        _LIVE.append(self)       # a real producer's manager_ctx keeps its memory alive; so must this one

    def _delete(self, _ptr):
        self.deleted += 1

    def capsule(self):
        name = D._NAME_V if self.versioned else D._NAME
        return _api.PyCapsule_New(ctypes.addressof(self.m), name, None)


F32 = (D.FLOAT, 32)


class HandBuilt(unittest.TestCase):

    def test_reads_shape_strides_type(self):
        p = Producer(*F32, shape=(3, 4), strides=(4, 1))
        with D.from_dlpack(p.capsule()) as a:
            self.assertEqual((a.shape, a.strides, a.crisp_type, a.version), ((3, 4), (4, 1), "float", (1, 0)))
            self.assertEqual(a.data, p.base)
            self.assertTrue(a.is_row_major())
            self.assertEqual(a.slots()["byte-size"], 48)
        self.assertEqual(p.deleted, 1)

    def test_deleter_runs_once(self):
        p = Producer(*F32, shape=(4,), strides=(1,))
        a = D.from_dlpack(p.capsule())
        a.release(); a.release(); del a
        self.assertEqual(p.deleted, 1)

    def test_capsule_is_consumed(self):
        p = Producer(*F32, shape=(4,), strides=(1,))
        cap = p.capsule()
        D.from_dlpack(cap).release()
        with self.assertRaisesRegex(D.DLPackError, "already consumed"):
            D.from_dlpack(cap)

    def test_legacy_capsule_and_null_strides(self):
        p = Producer(*F32, shape=(2, 3), strides=None, version=None)
        with D.from_dlpack(p.capsule()) as a:
            self.assertEqual((a.strides, a.version, a.read_only), ((3, 1), (0, 0), False))
        self.assertEqual(p.deleted, 1)

    def test_major_version_2_refused_and_deleted(self):
        p = Producer(*F32, shape=(4,), strides=(1,), version=(2, 0))
        with self.assertRaisesRegex(D.DLPackError, "version 2"):
            D.from_dlpack(p.capsule())
        self.assertEqual(p.deleted, 1)

    def test_byte_offset_moves_the_pointer(self):
        p = Producer(*F32, shape=(4,), strides=(1,), offset=4)          # 16 bytes in: still aligned
        with D.from_dlpack(p.capsule()) as a:
            self.assertEqual(a.data, p.base + 16)
            a.check_for(Param("x", "float", 1, "compact", "in"), devices=None)

    def test_misaligned_refused(self):
        p = Producer(*F32, shape=(4,), strides=(1,), offset=1)          # x[1:]: 4 bytes in
        with D.from_dlpack(p.capsule()) as a:
            with self.assertRaisesRegex(D.DLPackError, "not 16-byte aligned"):
                a.check_for(Param("x", "float", 1, "compact", "in"), "k", devices=None)

    def test_empty_array_skips_alignment(self):
        p = Producer(*F32, shape=(0,), strides=(1,), offset=1)
        with D.from_dlpack(p.capsule()) as a:
            a.check_for(Param("x", "float", 1, "strided", "in"), devices=None)
            self.assertEqual(a.slots()["byte-size"], 0)

    def test_read_only_refused_for_out(self):
        p = Producer(*F32, shape=(4,), strides=(1,), flags=D.FLAG_READ_ONLY)
        with D.from_dlpack(p.capsule()) as a:
            a.check_for(Param("x", "float", 1, "compact", "in"), devices=None)
            with self.assertRaisesRegex(D.DLPackError, "read-only"):
                a.check_for(Param("y", "float", 1, "compact", "out"), devices=None)

    def test_transposed_view(self):
        p = Producer(*F32, shape=(4, 3), strides=(1, 4))                # the transpose of a 3x4
        with D.from_dlpack(p.capsule()) as a:
            self.assertFalse(a.is_row_major())
            with self.assertRaisesRegex(D.DLPackError, "row-major"):
                a.check_for(Param("m", "float", 2, "compact", "in"), devices=None)
            a.check_for(Param("m", "float", 2, "strided", "in"), devices=None)
            self.assertEqual(a.slots()["stride"], [1, 4])

    def test_extent_one_axis_any_stride(self):
        p = Producer(*F32, shape=(1, 4), strides=(999, 1))
        with D.from_dlpack(p.capsule()) as a:
            self.assertTrue(a.is_row_major())

    def test_negative_stride_span(self):
        p = Producer(*F32, shape=(4,), strides=(-1,), offset=3)        # x[::-1]
        with D.from_dlpack(p.capsule()) as a:
            self.assertEqual(a.slots()["byte-size"], 16)

    def test_type_and_rank_and_device(self):
        k = Param("x", "float", 1, "compact", "in")
        with D.from_dlpack(Producer(D.FLOAT, 64, shape=(4,), strides=(1,)).capsule()) as a:
            with self.assertRaisesRegex(D.DLPackError, "is float; got a double"):
                a.check_for(k, devices=None)
        with D.from_dlpack(Producer(D.COMPLEX, 64, shape=(4,), strides=(1,)).capsule()) as a:
            with self.assertRaisesRegex(D.DLPackError, "complex64 array"):
                a.check_for(k, devices=None)
        with D.from_dlpack(Producer(*F32, shape=(2, 2), strides=(2, 1)).capsule()) as a:
            with self.assertRaisesRegex(D.DLPackError, "rank 1; got a 2-d"):
                a.check_for(k, devices=None)
        with D.from_dlpack(Producer(*F32, shape=(4,), strides=(1,)).capsule()) as a:
            with self.assertRaisesRegex(D.DLPackError, "must be a CUDA array; this one is on cpu"):
                a.check_for(k)
        with D.from_dlpack(Producer(*F32, shape=(4,), strides=(1,), device=D.CUDA_MANAGED).capsule()) as a:
            a.check_for(k)

    def test_every_crisp_type_round_trips(self):
        for crisp, (code, bits) in D.CRISP_TO_DL.items():
            with D.from_dlpack(Producer(code, bits, shape=(4,), strides=(1,)).capsule()) as a:
                self.assertEqual(a.crisp_type, crisp)

    def test_vector_lanes_have_no_crisp_type(self):
        with D.from_dlpack(Producer(D.FLOAT, 32, shape=(4,), strides=(1,), lanes=4).capsule()) as a:
            self.assertIsNone(a.crisp_type)
            self.assertEqual(a.dtype_name(), "float32x4")

    def test_not_an_array(self):
        with self.assertRaisesRegex(D.DLPackError, "not a DLPack array"):
            D.from_dlpack([1, 2, 3])

    def test_direct_reads_like_a_capsule(self):
        """Array.direct (BUG 227: crisp_gpu's own Buffer, a torch tensor on the current stream) answers
        every question the launcher asks exactly as the capsule read of the same array does."""
        cases = [dict(shape=(3, 4), strides=(4, 1)), dict(shape=(4,), strides=(1,), offset=1),
                 dict(shape=(4, 3), strides=(1, 4)), dict(shape=(0,), strides=(1,)), dict(shape=(5,), strides=(-1,))]
        for c in cases:
            p = Producer(*F32, **c)
            with D.from_dlpack(p.capsule()) as a:
                d = D.Array.direct(a.device_type, a.device_id, a.dtype, a.shape, a.strides, a.data, a.read_only)
                for f in ("device_type", "device_id", "dtype", "crisp_type", "ndim", "shape", "strides", "data",
                          "itemsize", "read_only", "numel"):
                    self.assertEqual(getattr(d, f), getattr(a, f), f"{c}: {f}")
                self.assertEqual((d.slots(), d.span_bytes(), d.is_row_major()),
                                 (a.slots(), a.span_bytes(), a.is_row_major()), str(c))
                for prm in (Param("x", "float", len(c["shape"]), "compact", "out"),
                            Param("x", "float", len(c["shape"]), "strided", "out"), Param("x", "int", 1, "strided", "in")):
                    errs = []
                    for arr in (a, d):
                        try:
                            arr.check_for(prm, "k", devices=None)
                            errs.append(None)
                        except D.DLPackError as e:
                            errs.append(str(e))
                    self.assertEqual(errs[0], errs[1], f"{c} {prm}")
                d.release()                            # no capsule: nothing to do, and no error
        r = D.Array.direct(D.CUDA, 0, (2, 32, 1), (4,), (1,), 0x1000, read_only=True)
        with self.assertRaisesRegex(D.DLPackError, "read-only"):
            r.check_for(Param("y", "float", 1, "compact", "out"), "k")


# ---- real producers (CPU), when installed -------------------------------------------------------
@unittest.skipUnless(have("numpy"), "numpy not installed")
class NumPy(unittest.TestCase):
    def test_numpy(self):
        import numpy as np
        x = np.arange(12, dtype=np.float32).reshape(3, 4)
        with D.from_dlpack(x) as a:
            self.assertEqual((a.shape, a.strides, a.crisp_type, a.device), ((3, 4), (4, 1), "float", "cpu"))
            self.assertEqual(a.data, x.ctypes.data)
        with D.from_dlpack(x.T) as a:
            self.assertEqual(a.strides, (1, 4))
        with D.from_dlpack(x[:, 1:]) as a:
            self.assertEqual(a.data, x.ctypes.data + 4)
            with self.assertRaisesRegex(D.DLPackError, "not 16-byte aligned"):
                a.check_for(Param("m", "float", 2, "strided", "in"), devices=None)
        y = np.ones(4, dtype=np.float64); y.flags.writeable = False
        try:
            with D.from_dlpack(y) as a:
                print(f"\n  numpy read-only array -> flags {a.flags}, version {a.version}", file=sys.stderr)
        except (BufferError, D.DLPackError) as e:     # numpy refuses to export a read-only array
            print(f"\n  numpy read-only array -> {type(e).__name__}: {e}", file=sys.stderr)


@unittest.skipUnless(have("torch"), "torch not installed")
class Torch(unittest.TestCase):
    def test_torch_cpu(self):
        import torch
        x = torch.arange(12, dtype=torch.float32).reshape(3, 4)
        with D.from_dlpack(x) as a:
            self.assertEqual((a.shape, a.strides, a.crisp_type, a.data), ((3, 4), (4, 1), "float", x.data_ptr()))
        with D.from_dlpack(x.t()) as a:
            self.assertEqual(a.strides, (1, 4))
        with D.from_dlpack(torch.zeros(4, dtype=torch.bfloat16)) as a:
            self.assertEqual(a.crisp_type, "bfloat16")
        with D.from_dlpack(x[1:]) as a:                               # one row in: 16 bytes, aligned
            self.assertEqual(a.data, x.data_ptr() + 16)
        print(f"\n  torch {torch.__version__}: version {D.from_dlpack(x).version}", file=sys.stderr)


@unittest.skipUnless(have("jax"), "jax not installed")
class Jax(unittest.TestCase):
    def test_jax_cpu(self):
        import jax.numpy as jnp
        x = jnp.arange(12, dtype=jnp.float32).reshape(3, 4)
        with D.from_dlpack(x) as a:
            self.assertEqual((a.shape, a.crisp_type), ((3, 4), "float"))
            print(f"\n  jax array -> version {a.version}, flags {a.flags}, read_only {a.read_only}, "
                  f"aligned {a.data % 16 == 0}", file=sys.stderr)


if __name__ == "__main__":
    unittest.main(verbosity=2)

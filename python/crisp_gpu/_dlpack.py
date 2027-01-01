"""crisp_gpu._dlpack -- read any framework's array through DLPack, and check it against a kernel parameter.

    arr = from_dlpack(x, stream=s)      # x: a torch / cupy / jax / numpy array, or a DLPack capsule
    slots = arr.slots_for(param, "square_scale")   # pointer, byte-size, strides, extents, length
    ...launch...
    arr.release()                       # hands the array back to its producer (or: with from_dlpack(x) as arr:)

Endeavour 232 (tests/spec/232-dlpack/dlpack.md).  Pure ctypes: no framework is imported.  Values are
from dlpack.h 1.4 (https://github.com/dmlc/dlpack/blob/main/include/dlpack/dlpack.h).

The array stays the producer's: from_dlpack takes ownership of the DLPack capsule (renaming it
"used_dltensor[_versioned]", as the protocol says a consumer must), so release() must call the
producer's deleter once the kernel no longer needs the memory.  Nothing is copied.
"""
import ctypes

# ---- dlpack.h 1.4 -----------------------------------------------------------------------------
CPU, CUDA, CUDA_HOST, OPENCL, VULKAN, METAL, VPI, ROCM, ROCM_HOST, EXT_DEV, CUDA_MANAGED, ONEAPI = \
    1, 2, 3, 4, 7, 8, 9, 10, 11, 12, 13, 14
DEVICE_NAMES = {1: "cpu", 2: "cuda", 3: "cuda-host", 4: "opencl", 7: "vulkan", 8: "metal", 9: "vpi",
                10: "rocm", 11: "rocm-host", 12: "ext-dev", 13: "cuda-managed", 14: "oneapi",
                15: "webgpu", 16: "hexagon", 17: "maia", 18: "trn", 19: "tpu", 20: "tpu-host", 21: "ascend"}

INT, UINT, FLOAT, OPAQUE_HANDLE, BFLOAT, COMPLEX, BOOL = 0, 1, 2, 3, 4, 5, 6
CODE_NAMES = {0: "int", 1: "uint", 2: "float", 3: "opaque-handle", 4: "bfloat", 5: "complex", 6: "bool",
              7: "float8_e3m4", 8: "float8_e4m3", 9: "float8_e4m3b11fnuz", 10: "float8_e4m3fn",
              11: "float8_e4m3fnuz", 12: "float8_e5m2", 13: "float8_e5m2fnuz", 14: "float8_e8m0fnu",
              15: "float6_e2m3fn", 16: "float6_e3m2fn", 17: "float4_e2m1fn", 18: "bcomplex"}

FLAG_READ_ONLY, FLAG_IS_COPIED, FLAG_IS_SUBBYTE_TYPE_PADDED = 1 << 0, 1 << 1, 1 << 2

# Crisp element type (as the compile API names it) <-> DLPack (code, bits), lanes always 1.
CRISP_TO_DL = {"char": (INT, 8), "uchar": (UINT, 8), "short": (INT, 16), "ushort": (UINT, 16),
               "int": (INT, 32), "uint": (UINT, 32), "long": (INT, 64), "ulong": (UINT, 64),
               "half": (FLOAT, 16), "bfloat16": (BFLOAT, 16), "float": (FLOAT, 32), "double": (FLOAT, 64)}
DL_TO_CRISP = {v: k for k, v in CRISP_TO_DL.items()}

# Decision 5: Crisp's generated code assumes at most 16-byte alignment of a tensor's base (4-float
# loads, 2-double stores); every tensor pointer handed to a kernel must meet it.
BASE_ALIGNMENT = 16


class DLDevice(ctypes.Structure):
    _fields_ = [("device_type", ctypes.c_int), ("device_id", ctypes.c_int32)]


class DLDataType(ctypes.Structure):
    _fields_ = [("code", ctypes.c_uint8), ("bits", ctypes.c_uint8), ("lanes", ctypes.c_uint16)]


class DLTensor(ctypes.Structure):
    _fields_ = [("data", ctypes.c_void_p), ("device", DLDevice), ("ndim", ctypes.c_int32),
                ("dtype", DLDataType), ("shape", ctypes.POINTER(ctypes.c_int64)),
                ("strides", ctypes.POINTER(ctypes.c_int64)), ("byte_offset", ctypes.c_uint64)]


class DLPackVersion(ctypes.Structure):
    _fields_ = [("major", ctypes.c_uint32), ("minor", ctypes.c_uint32)]


_DELETER = ctypes.CFUNCTYPE(None, ctypes.c_void_p)


class DLManagedTensor(ctypes.Structure):
    _fields_ = [("dl_tensor", DLTensor), ("manager_ctx", ctypes.c_void_p), ("deleter", ctypes.c_void_p)]


class DLManagedTensorVersioned(ctypes.Structure):
    _fields_ = [("version", DLPackVersion), ("manager_ctx", ctypes.c_void_p), ("deleter", ctypes.c_void_p),
                ("flags", ctypes.c_uint64), ("dl_tensor", DLTensor)]


# ---- PyCapsule access (CPython C API through ctypes) ---------------------------------------------
_api = ctypes.pythonapi
_api.PyCapsule_IsValid.restype = ctypes.c_int
_api.PyCapsule_IsValid.argtypes = [ctypes.py_object, ctypes.c_char_p]
_api.PyCapsule_GetPointer.restype = ctypes.c_void_p
_api.PyCapsule_GetPointer.argtypes = [ctypes.py_object, ctypes.c_char_p]
_api.PyCapsule_SetName.restype = ctypes.c_int
_api.PyCapsule_SetName.argtypes = [ctypes.py_object, ctypes.c_char_p]
# The capsule keeps a POINTER to its name, so the names must live as long as the module.
_NAME_V, _USED_V = b"dltensor_versioned", b"used_dltensor_versioned"
_NAME, _USED = b"dltensor", b"used_dltensor"


class DLPackError(TypeError):
    """An array that cannot be handed to this kernel parameter as it is."""


class Array:
    """A DLPack array, read: where it lives, its element type, shape and strides (in ELEMENTS).

    DATA is the address of element [0, .., 0] (DLPack's data + byte_offset).  CRISP_TYPE is the Crisp
    element type name, or None when Crisp has no matching type.  Owns the producer's managed tensor
    until release()."""

    def __init__(self, capsule, managed, versioned):
        self._capsule, self._managed, self._versioned = capsule, managed, versioned
        t = managed.contents.dl_tensor
        self.version = ((managed.contents.version.major, managed.contents.version.minor)
                        if versioned else (0, 0))
        self.flags = managed.contents.flags if versioned else 0
        self.device_type, self.device_id = t.device.device_type, t.device.device_id
        self.dtype = (t.dtype.code, t.dtype.bits, t.dtype.lanes)
        self.crisp_type = DL_TO_CRISP.get((t.dtype.code, t.dtype.bits)) if t.dtype.lanes == 1 else None
        self.ndim = t.ndim
        self.shape = tuple(t.shape[i] for i in range(t.ndim))
        if t.ndim and not t.strides:           # legacy producers (DLPack < 1.2): NULL means row-major
            s, acc = [], 1
            for n in reversed(self.shape):
                s.append(acc); acc *= max(n, 1)
            self.strides = tuple(reversed(s))
        else:
            self.strides = tuple(t.strides[i] for i in range(t.ndim))
        self.byte_offset = t.byte_offset
        self.data = (t.data or 0) + t.byte_offset
        self.itemsize = (t.dtype.bits * t.dtype.lanes + 7) // 8
        self.read_only = bool(self.flags & FLAG_READ_ONLY)

    @classmethod
    def direct(cls, device_type, device_id, dtype, shape, strides, data, read_only=False):
        """An Array read from a producer's own fields, with no capsule (release() has nothing to do):
        DTYPE is (code, bits, lanes), SHAPE and STRIDES are in elements, DATA is the address of element
        [0, .., 0].  It is checked by check_for like any other.  crisp_gpu.cuda reads its own Buffer
        this way, and crisp_gpu.torch a tensor on PyTorch's current stream (BUG 227: a DLPack capsule
        costs about 20 us a tensor)."""
        a = cls.__new__(cls)
        a._capsule = a._managed = None
        a._versioned, a.version = False, (0, 0)
        a.flags = FLAG_READ_ONLY if read_only else 0
        a.device_type, a.device_id = device_type, device_id
        a.dtype = tuple(dtype)
        a.crisp_type = DL_TO_CRISP.get((dtype[0], dtype[1])) if dtype[2] == 1 else None
        a.ndim, a.shape, a.strides = len(shape), tuple(shape), tuple(strides)
        a.byte_offset, a.data = 0, data
        a.itemsize = (dtype[1] * dtype[2] + 7) // 8
        a.read_only = bool(read_only)
        return a

    # -- facts -----------------------------------------------------------------------------------
    @property
    def numel(self):
        n = 1
        for e in self.shape:
            n *= e
        return n

    @property
    def device(self):
        return DEVICE_NAMES.get(self.device_type, f"device-type-{self.device_type}")

    def dtype_name(self):
        code, bits, lanes = self.dtype
        base = f"{CODE_NAMES.get(code, f'code-{code}')}{bits}"
        return base if lanes == 1 else f"{base}x{lanes}"

    def is_row_major(self):
        """Dense and row-major (C order).  Axes of extent 1 may carry any stride."""
        acc = 1
        for n, s in zip(reversed(self.shape), reversed(self.strides)):
            if n != 1 and s != acc:
                return False
            acc *= n
        return True

    def span_bytes(self):
        """Bytes from the lowest to one past the highest element the strides reach (0 when empty)."""
        if self.numel == 0:
            return 0
        lo = sum((n - 1) * s for n, s in zip(self.shape, self.strides) if s < 0)
        hi = sum((n - 1) * s for n, s in zip(self.shape, self.strides) if s > 0)
        return (hi - lo + 1) * self.itemsize

    # -- the binding ------------------------------------------------------------------------------
    def check_for(self, param, kernel="kernel", devices=(CUDA, CUDA_MANAGED)):
        """Raise DLPackError unless this array can be passed as tensor PARAM (a crisp_gpu Param) of
        KERNEL as it is: device, element type, rank, layout, base alignment, writability."""
        who = f"{kernel}: {param.name}"
        if devices is not None and self.device_type not in devices:
            raise DLPackError(f"{who} must be a CUDA array; this one is on {self.device}")
        if self.crisp_type is None:
            raise DLPackError(f"{who} is {param.element_type}; got a {self.dtype_name()} array "
                              "(Crisp has no matching element type)")
        if param.element_type in CRISP_TO_DL and self.crisp_type != param.element_type:
            raise DLPackError(f"{who} is {param.element_type}; got a {self.crisp_type} array "
                              f"({self.dtype_name()})")
        if self.ndim != param.rank:
            raise DLPackError(f"{who} has rank {param.rank}; got a {self.ndim}-d array")
        if param.layout in ("compact", "compact-offset") and not self.is_row_major():
            raise DLPackError(f"{who} is {param.layout}: pass a dense, row-major array (strides "
                              f"{self.strides} for shape {self.shape} are not) -- e.g. .contiguous() "
                              "in PyTorch, cupy.ascontiguousarray")
        if self.numel and self.data % BASE_ALIGNMENT:
            raise DLPackError(f"{who} starts at 0x{self.data:x}, which is not {BASE_ALIGNMENT}-byte "
                              "aligned (a slice that skips elements?); pass a copy -- e.g. .clone()")
        if self.read_only and param.direction == "out":
            raise DLPackError(f"{who} is written by the kernel, but this array is read-only")

    def slots(self):
        """The values a tensor parameter's slots take: role -> value, per axis where it has one."""
        return {"pointer": self.data, "byte-size": self.span_bytes(), "length": self.numel,
                "offset": [0] * self.ndim, "stride": list(self.strides), "extent": list(self.shape)}

    # -- ownership --------------------------------------------------------------------------------
    def release(self):
        """Return the array to its producer (calls its deleter once; safe to call again)."""
        m, self._managed = self._managed, None
        if m is not None and m.contents.deleter:
            _DELETER(m.contents.deleter)(ctypes.cast(m, ctypes.c_void_p))
        self._capsule = None

    def __enter__(self):
        return self

    def __exit__(self, *exc):
        self.release()

    def __del__(self):
        try:
            self.release()
        except Exception:            # interpreter shutdown: ctypes may be gone
            pass

    def __repr__(self):
        return (f"<dlpack {self.dtype_name()} {self.shape} strides={self.strides} on {self.device}:"
                f"{self.device_id} at 0x{self.data:x}{' read-only' if self.read_only else ''}>")


def _is_capsule(obj):
    return type(obj).__name__ == "PyCapsule"


def from_dlpack(obj, stream=None):
    """Read OBJ (anything with __dlpack__, or a DLPack PyCapsule) as an Array, without copying.

    STREAM is the CUDA stream the kernel will run on, as an int (a CUstream handle; per the protocol
    1 = the legacy default stream, 2 = the per-thread default): the producer makes its pending work
    on the array visible to that stream before returning.  Not passed for CPU arrays."""
    if _is_capsule(obj):
        cap = obj
    elif hasattr(obj, "__dlpack__"):
        dev = obj.__dlpack_device__()[0] if hasattr(obj, "__dlpack_device__") else None
        kw = {} if dev in (CPU, CUDA_HOST, None) or stream is None else {"stream": stream}
        try:
            cap = obj.__dlpack__(max_version=(1, 0), **kw)
        except TypeError:            # a producer from before the versioned protocol
            cap = obj.__dlpack__(**kw)
    else:
        raise DLPackError(f"{type(obj).__name__} is not a DLPack array (no __dlpack__)")
    if _api.PyCapsule_IsValid(cap, _NAME_V):
        ptr = _api.PyCapsule_GetPointer(cap, _NAME_V)
        managed = ctypes.cast(ptr, ctypes.POINTER(DLManagedTensorVersioned))
        if managed.contents.version.major != 1:
            if managed.contents.deleter:     # the spec: on a major-version mismatch the consumer deletes
                _DELETER(managed.contents.deleter)(ptr)
            _api.PyCapsule_SetName(cap, _USED_V)
            raise DLPackError(f"DLPack version {managed.contents.version.major}.x is not supported (1.x is)")
        _api.PyCapsule_SetName(cap, _USED_V)
        return Array(cap, managed, True)
    if _api.PyCapsule_IsValid(cap, _NAME):
        ptr = _api.PyCapsule_GetPointer(cap, _NAME)
        _api.PyCapsule_SetName(cap, _USED)
        return Array(cap, ctypes.cast(ptr, ctypes.POINTER(DLManagedTensor)), False)
    raise DLPackError("not an unused DLPack capsule (already consumed?)")

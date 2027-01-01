"""crisp_gpu.cuda -- run compiled Crisp kernels on any framework's CUDA arrays, through DLPack.

    import crisp_gpu.cuda as cc
    mod = cc.compile(src)                                  # PTX for this GPU, loaded
    mod.launch("square_scale", x=x, w=w, y=y)              # torch / cupy / jax / ... arrays, by name
    y = cc.empty((n,), "float")                            # an array Crisp owns, e.g. for JAX outputs
    mod.launch("square_scale", x=jx, w=jw, y=y)
    jy = jax.numpy.from_dlpack(y)                          # no copy

Endeavour 232 (tests/spec/232-dlpack/dlpack.md).  Every tensor argument is read through DLPack
(crisp_gpu._dlpack; a Buffer, Crisp's own, is read directly), checked against the parameter the compile
API describes, and placed by ROLE (crisp_param_slot).  The grid comes from the API's launch object.
Nothing here imports a framework.

Launch cost (endeavour 236, BUG 227): what the compile API says about a kernel's slots is read on its
first launch and kept, and the launch object's answer (grid, shared bytes, scratch sizes) is kept per
the inputs it was given -- the tensor extents and integer scalars -- so a repeated launch asks the API
nothing and packs its arguments with one struct call.

Streams: STREAM is a CUstream handle (an int), or any object with .cuda_stream (PyTorch), .ptr (CuPy)
or __cuda_stream__.  None is the legacy default stream.  Each array's producer is asked, through
__dlpack__(stream=...), to make its pending writes visible to that stream first.  The arrays must stay
alive until the kernel has finished, as with any asynchronous launch.

The compiler's implicit GLOBAL scratch is allocated with the stream-ordered allocator (cuMemAllocAsync,
zeroed) and freed after the kernel (cuMemFreeAsync), so nothing waits.  Workgroup-local scratch lives in
the dynamic shared block (crisp_launch_shared_bytes); its slot takes its offset in that block.
Thread-block clusters and TMA tensor maps are not launched from here yet.
"""
import ctypes
import logging
import re
import struct
import threading

from . import _capi, Module
from . import compile as _compile
from . import _dlpack
from ._dlpack import DLPackError

__all__ = ["CudaModule", "Buffer", "empty", "zeros", "load", "compile", "arch", "DLPackError"]

_P, _U, _SZ, _DP = ctypes.c_void_p, ctypes.c_uint, ctypes.c_size_t, ctypes.c_uint64
_cuda = None
_log = logging.getLogger(__name__)

# struct formats by slot type, for scalar values
_PACK = {"char": "b", "uchar": "B", "short": "h", "ushort": "H", "int": "i", "uint": "I",
         "long": "q", "ulong": "Q", "half": "e", "float": "f", "double": "d", "pointer": "Q"}

_CU_FUNC_ATTRIBUTE_MAX_DYNAMIC_SHARED_SIZE_BYTES = 8
_CU_DEVICE_ATTRIBUTE_COMPUTE_CAPABILITY_MAJOR, _CU_DEVICE_ATTRIBUTE_COMPUTE_CAPABILITY_MINOR = 75, 76
_CU_DEVICE_ATTRIBUTE_MULTIPROCESSOR_COUNT = 16
_CU_EVENT_DISABLE_TIMING = 2
_CU_STREAM_LEGACY = 1          # the driver's handle for the legacy default stream (also DLPack's "1")


def _driver():
    """libcuda, with every function this module calls given its argument types (64-bit handles)."""
    global _cuda
    if _cuda is None:
        cuda = ctypes.CDLL("libcuda.so.1" if not hasattr(ctypes, "WinDLL") else "nvcuda.dll")
        ip, pp, dp = ctypes.POINTER(ctypes.c_int), ctypes.POINTER(_P), ctypes.POINTER(_DP)
        for name, args in (("cuInit", [_U]),
                           ("cuDeviceGet", [ip, ctypes.c_int]),
                           ("cuDeviceGetAttribute", [ip, ctypes.c_int, ctypes.c_int]),
                           ("cuDevicePrimaryCtxRetain", [pp, ctypes.c_int]),
                           ("cuCtxSetCurrent", [_P]),
                           ("cuCtxGetCurrent", [pp]),
                           ("cuCtxGetDevice", [ip]),
                           ("cuModuleLoadData", [pp, ctypes.c_char_p]),
                           ("cuModuleUnload", [_P]),
                           ("cuModuleGetFunction", [pp, _P, ctypes.c_char_p]),
                           ("cuFuncSetAttribute", [_P, ctypes.c_int, ctypes.c_int]),
                           ("cuOccupancyMaxActiveBlocksPerMultiprocessor", [ip, _P, ctypes.c_int, _SZ]),
                           ("cuGetErrorString", [ctypes.c_int, ctypes.POINTER(ctypes.c_char_p)]),
                           ("cuLaunchKernel", [_P, _U, _U, _U, _U, _U, _U, _U, _P, pp, pp]),
                           ("cuMemAlloc_v2", [dp, _SZ]),
                           ("cuMemFree_v2", [_DP]),
                           ("cuMemAllocAsync", [dp, _SZ, _P]),
                           ("cuMemFreeAsync", [_DP, _P]),
                           ("cuMemsetD8Async", [_DP, ctypes.c_ubyte, _SZ, _P]),
                           ("cuMemcpyDtoH_v2", [_P, _DP, _SZ]),
                           ("cuMemcpyHtoD_v2", [_DP, _P, _SZ]),
                           ("cuEventCreate", [pp, _U]),
                           ("cuEventRecord", [_P, _P]),
                           ("cuEventSynchronize", [_P]),
                           ("cuEventDestroy_v2", [_P]),
                           ("cuStreamWaitEvent", [_P, _P, _U]),
                           ("cuStreamSynchronize", [_P])):
            getattr(cuda, name).argtypes = args      # 64-bit handles: never ctypes' default int
            getattr(cuda, name).restype = ctypes.c_int
        _cu(cuda.cuInit(0), "cuInit", cuda)
        _cuda = cuda
    return _cuda


def _cu(rc, what, cuda=None):
    if rc != 0:
        msg = ctypes.c_char_p()
        (cuda or _driver()).cuGetErrorString(rc, ctypes.byref(msg))
        raise RuntimeError(f"{what} failed: CUresult {rc} ({msg.value.decode() if msg.value else '?'})")


_contexts = {}


def _context(device):
    """Make DEVICE's primary context current (the one PyTorch, CuPy and JAX use); returns it."""
    cuda = _driver()
    if device not in _contexts:
        dev = ctypes.c_int()
        _cu(cuda.cuDeviceGet(ctypes.byref(dev), device), "cuDeviceGet")
        pctx = _P()
        _cu(cuda.cuDevicePrimaryCtxRetain(ctypes.byref(pctx), dev), "cuDevicePrimaryCtxRetain")
        _contexts[device] = pctx
    _cu(cuda.cuCtxSetCurrent(_contexts[device]), "cuCtxSetCurrent")
    return _contexts[device]


def _current_device():
    """The device of the context current on this thread (a framework may have made one), else 0."""
    cuda = _driver()
    ctx = _P()
    if cuda.cuCtxGetCurrent(ctypes.byref(ctx)) == 0 and ctx.value:
        dev = ctypes.c_int()
        if cuda.cuCtxGetDevice(ctypes.byref(dev)) == 0:
            return dev.value
    return 0


def arch(device=None):
    """The --ir-target-arch for a CUDA device (default: the current one): 'sm_75' on a T4, 'sm_90' on
    an H100.  (Kernels using sm_90a / sm_100a features name that arch in their own flags.)"""
    cuda = _driver()
    major, minor = ctypes.c_int(), ctypes.c_int()
    d = _current_device() if device is None else device
    _cu(cuda.cuDeviceGetAttribute(ctypes.byref(major), _CU_DEVICE_ATTRIBUTE_COMPUTE_CAPABILITY_MAJOR, d),
        "cuDeviceGetAttribute")
    _cu(cuda.cuDeviceGetAttribute(ctypes.byref(minor), _CU_DEVICE_ATTRIBUTE_COMPUTE_CAPABILITY_MINOR, d),
        "cuDeviceGetAttribute")
    return f"sm_{major.value}{minor.value}"


def stream_handle(stream):
    """STREAM as a CUstream handle (an int): None -> 0 (the legacy default stream)."""
    if stream is None:
        return 0
    if isinstance(stream, int):
        return stream
    if hasattr(stream, "__cuda_stream__"):           # the CUDA Python stream protocol: (version, handle)
        return int(stream.__cuda_stream__()[1])
    for attr in ("cuda_stream", "ptr", "handle"):    # PyTorch, CuPy, others
        if hasattr(stream, attr):
            return int(getattr(stream, attr))
    raise TypeError(f"cannot read a CUDA stream handle from {type(stream).__name__}")


def _dlpack_stream(handle):
    """The stream= value for __dlpack__: DLPack spells the legacy default stream 1, not 0."""
    return _CU_STREAM_LEGACY if handle == 0 else handle


def _enum(table, value):
    for k, v in table.items():
        if v == value:
            return k
    return None


# ---- arrays Crisp owns ------------------------------------------------------------------------------
_PyCapsule_New = ctypes.pythonapi.PyCapsule_New
_PyCapsule_New.restype = ctypes.py_object
_PyCapsule_New.argtypes = [_P, ctypes.c_char_p, _P]
# raw-pointer variants, for the capsule destructor (it runs while the capsule is being freed)
_IsValid_raw = ctypes.PYFUNCTYPE(ctypes.c_int, _P, ctypes.c_char_p)(("PyCapsule_IsValid", ctypes.pythonapi))
_GetPointer_raw = ctypes.PYFUNCTYPE(_P, _P, ctypes.c_char_p)(("PyCapsule_GetPointer", ctypes.pythonapi))

_exports = {}        # managed-tensor address -> (Buffer, the ctypes structs): alive until the deleter runs


def _export_deleter(addr):
    _exports.pop(addr, None)


_EXPORT_DELETER = _dlpack._DELETER(_export_deleter)
_EXPORT_DELETER_ADDR = ctypes.cast(_EXPORT_DELETER, _P).value


def _capsule_destructor(capsule):
    """A capsule nobody consumed (still named dltensor[_versioned]) gives its tensor back."""
    for name in (_dlpack._NAME_V, _dlpack._NAME):
        if _IsValid_raw(capsule, name):
            _export_deleter(_GetPointer_raw(capsule, name))
            return


_CAPSULE_DESTRUCTOR = ctypes.CFUNCTYPE(None, _P)(_capsule_destructor)


class Buffer:
    """Device memory Crisp allocated: a dense, row-major array of SHAPE and Crisp element type DTYPE on
    DEVICE.  It can be passed to CudaModule.launch like any array, and handed to any framework with
    no copy: torch.from_dlpack(b), cupy.from_dlpack(b), jax.numpy.from_dlpack(b).  The memory lives
    until the Buffer and every array made from it are gone."""

    def __init__(self, shape, dtype="float", device=None, zero=False):
        if dtype not in _dlpack.CRISP_TO_DL:
            raise TypeError(f"no such Crisp element type {dtype!r}; one of {', '.join(_dlpack.CRISP_TO_DL)}")
        self.shape = tuple(int(n) for n in (shape if isinstance(shape, (tuple, list)) else (shape,)))
        self.dtype, self.device = dtype, _current_device() if device is None else device
        code, bits = _dlpack.CRISP_TO_DL[dtype]
        self.itemsize = bits // 8
        self.numel = 1
        for n in self.shape:
            self.numel *= n
        self.nbytes = self.numel * self.itemsize
        strides, acc = [], 1
        for n in reversed(self.shape):
            strides.append(acc); acc *= n
        self._strides = tuple(reversed(strides))     # row-major, in elements
        _context(self.device)
        cuda = _driver()
        self.ptr, self._event = 0, None
        if self.nbytes:
            p = _DP()
            _cu(cuda.cuMemAlloc_v2(ctypes.byref(p), self.nbytes), f"cuMemAlloc({self.nbytes} B)")
            self.ptr = p.value
            if zero:
                _cu(cuda.cuMemsetD8Async(self.ptr, 0, self.nbytes, None), "cuMemsetD8Async")
                self._written_on(0)          # a consumer on any stream waits for the clear

    def _written_on(self, handle):
        """Record that a kernel on stream HANDLE writes this buffer (consumers then wait for it)."""
        cuda = _driver()
        if self._event is None:
            ev = _P()
            _cu(cuda.cuEventCreate(ctypes.byref(ev), _CU_EVENT_DISABLE_TIMING), "cuEventCreate")
            self._event = ev
        _cu(cuda.cuEventRecord(self._event, _P(handle or None)), "cuEventRecord")

    def __dlpack_device__(self):
        return (_dlpack.CUDA, self.device)

    def __dlpack__(self, *, stream=None, max_version=None, dl_device=None, copy=None):
        if dl_device is not None and tuple(dl_device) != self.__dlpack_device__():
            raise BufferError(f"a crisp_gpu.cuda.Buffer lives on cuda:{self.device}; it is not copied to {dl_device}")
        if copy:
            raise BufferError("a crisp_gpu.cuda.Buffer is exported without copying (copy=True is not supported)")
        if stream is not None and stream != -1 and self._event is not None:
            _cu(_driver().cuStreamWaitEvent(_P(stream_handle(stream)), self._event, 0), "cuStreamWaitEvent")
        versioned = max_version is not None and max_version[0] >= 1
        m = _dlpack.DLManagedTensorVersioned() if versioned else _dlpack.DLManagedTensor()
        shape = (ctypes.c_int64 * len(self.shape))(*self.shape)
        strides, acc = [], 1
        for n in reversed(self.shape):
            strides.append(acc); acc *= n
        strides = (ctypes.c_int64 * len(self.shape))(*reversed(strides))
        t = m.dl_tensor
        t.data = self.ptr or None
        t.device.device_type, t.device.device_id = _dlpack.CUDA, self.device
        t.ndim = len(self.shape)
        t.dtype.code, t.dtype.bits = _dlpack.CRISP_TO_DL[self.dtype]
        t.dtype.lanes = 1
        t.shape, t.strides, t.byte_offset = shape, strides, 0
        if versioned:
            m.version.major, m.version.minor = 1, 0
            m.flags = 0
        m.deleter = _EXPORT_DELETER_ADDR
        addr = ctypes.addressof(m)
        _exports[addr] = (self, m, shape, strides)
        return _PyCapsule_New(addr, _dlpack._NAME_V if versioned else _dlpack._NAME,
                              ctypes.cast(_CAPSULE_DESTRUCTOR, _P))

    def to_bytes(self):
        """The contents, copied to the host (waits for the last kernel that wrote it)."""
        cuda = _driver()
        _context(self.device)
        if self._event is not None:
            _cu(cuda.cuEventSynchronize(self._event), "cuEventSynchronize")
        out = ctypes.create_string_buffer(self.nbytes)
        if self.nbytes:
            _cu(cuda.cuMemcpyDtoH_v2(out, self.ptr, self.nbytes), "cuMemcpyDtoH")
        return out.raw

    def from_bytes(self, data):
        """Copy DATA (bytes, exactly nbytes long) from the host into the buffer."""
        if len(data) != self.nbytes:
            raise ValueError(f"{len(data)} bytes for a {self.nbytes}-byte buffer")
        _context(self.device)
        if self.nbytes:
            _cu(_driver().cuMemcpyHtoD_v2(self.ptr, ctypes.c_char_p(bytes(data)), self.nbytes), "cuMemcpyHtoD")
        return self

    def __del__(self):
        try:
            cuda = _driver()
            if self._event is not None:
                cuda.cuEventDestroy_v2(self._event)
            if self.ptr:
                cuda.cuMemFree_v2(self.ptr)
        except Exception:
            pass

    def __repr__(self):
        return f"<crisp_gpu.cuda.Buffer {self.dtype} {self.shape} on cuda:{self.device}>"


def empty(shape, dtype="float", device=None):
    """A new, uninitialised Buffer."""
    return Buffer(shape, dtype, device)


def zeros(shape, dtype="float", device=None):
    """A new Buffer, zeroed."""
    return Buffer(shape, dtype, device, zero=True)


# ---- the launcher ---------------------------------------------------------------------------------
_GEOMETRY_CACHE = 256         # launch geometries kept per kernel (distinct extents / integer scalars)


class _Plan:
    """What the compile API says about kernel K's slots, read once (BUG 227): how each slot is packed,
    and which slots each parameter fills.  DECLARED holds, per declared parameter in order,
    ("t", param, name, pointer slot, byte-size slot, ((stride slot, extent slot) per axis), length slot)
    for a tensor, ("s", param, name, value slot, integer?) for a scalar, ("x", param, name) otherwise;
    a slot the kernel does not have is None; offset slots are never written, so they stay 0 (views are
    passed by their own data address).  IMPLICIT holds (param, pointer slot, byte-size slot).
    GEOMETRY: (integer scalars, tensor extents) -> (groups, local size, shared bytes, implicit sizes)."""

    def __init__(self, module, k):
        lib, ctx, m = module._lib, module._ctx, 0

        def slot(p, role, axis=0, required=False):
            s = lib.crisp_param_slot(ctx, m, k.index, p.index, _capi.ROLE[role], axis)
            if s == _capi.NO_SLOT:
                if required:
                    raise RuntimeError(f"{k.name}: {p.name} has no {role} slot (axis {axis})")
                return None
            return s

        self.nslots = n = lib.crisp_slot_count(ctx, m, k.index)
        fmt, offsets, at, ints = "<", [], 0, []
        for s in range(n):
            size = lib.crisp_slot_size(ctx, m, k.index, s)
            f = _PACK.get(_enum(_capi.TYPE, lib.crisp_slot_type(ctx, m, k.index, s))) or \
                {1: "B", 2: "H", 4: "I", 8: "Q"}[size]
            width = max(8, size)                     # as many bytes as the slot, at least 8
            fmt += f + (f"{width - size}x" if width > size else "")
            offsets.append(at)
            at += width
            ints.append(f in "bBhHiIqQ")
        self.packer = struct.Struct(fmt)
        self.offsets = offsets
        self.declared, self.implicit = [], []
        for p in k.params:
            if p.purpose != "declared":
                self.implicit.append((p, slot(p, "pointer", required=True), slot(p, "byte-size")))
            elif p.kind == "tensor":
                self.declared.append(("t", p, p.name.lower(), slot(p, "pointer", required=True),
                                      slot(p, "byte-size"),
                                      tuple((slot(p, "stride", a), slot(p, "extent", a)) for a in range(p.rank)),
                                      slot(p, "length")))
            elif p.kind == "scalar":
                s = slot(p, "value", required=True)
                self.declared.append(("s", p, p.name.lower(), s, ints[s]))
            else:
                self.declared.append(("x", p, p.name.lower()))
        self.geometry = {}
        self.shared_allowed = 48 * 1024
        self._tls = threading.local()

    def buffers(self):
        """This thread's argument block and the pointer array cuLaunchKernel takes (made once per
        thread; cuLaunchKernel copies the arguments, so the block is free again when it returns)."""
        bp = getattr(self._tls, "bp", None)
        if bp is None:
            buf = ctypes.create_string_buffer(max(8, self.packer.size))
            base = ctypes.addressof(buf)
            bp = self._tls.bp = (buf, (_P * max(1, self.nslots))(*[base + o for o in self.offsets]))
        return bp


class CudaModule:
    """A crisp_gpu.Module (target 'ptx') loaded into DEVICE's primary CUDA context (the context
    PyTorch, CuPy and JAX use).  DEVICE defaults to the current context's device, else 0."""

    def __init__(self, module, device=None):
        if not isinstance(module, Module) or module.target != "ptx":
            raise TypeError("crisp_gpu.cuda.load needs a Module compiled with target='ptx'")
        cuda = _driver()
        self.module = module
        self.device_index = _current_device() if device is None else int(device)
        _context(self.device_index)
        # PTX for a newer architecture than the device fails to load with an opaque CUresult; say why
        target = re.search(rb"\.target\s+sm_(\d+)", module.binary)
        have = arch(self.device_index)
        if target and int(target.group(1)) > int(have[3:]):
            raise RuntimeError(f"this PTX targets sm_{target.group(1).decode()} but cuda:{self.device_index} is "
                               f"{have}: compile with flags=['--ir-target-arch={have}'], or use crisp_gpu.cuda.compile")
        self._handle = _P()
        _cu(cuda.cuModuleLoadData(ctypes.byref(self._handle), module.binary + b"\0"), "cuModuleLoadData")
        self._fns = {}
        for k in module.kernels:
            fn = _P()
            _cu(cuda.cuModuleGetFunction(ctypes.byref(fn), self._handle, k.name.encode()),
                f"cuModuleGetFunction({k.name})")
            self._fns[k.name] = fn
        self._resident = {}      # (kernel name, threads, shared bytes) -> resident groups (BUG 226)
        self._plans = {}         # kernel name -> _Plan (BUG 227)

    def kernel(self, name):
        return self.module.kernel(name)

    # -- hooks a framework layer may override (crisp_gpu.torch does) -------------------------------
    def _default_stream(self):
        """The stream used when launch() is given none: the legacy default stream."""
        return None

    def _alloc_scratch(self, nbytes, handle, keep):
        """Zeroed device memory for an implicit scratch parameter, usable by a kernel on stream HANDLE.
        Returns its address; anything appended to KEEP lives until the launch is enqueued; cleanups
        appended to keep as callables run after the kernel is enqueued."""
        cuda = _driver()
        p = _DP()
        _cu(cuda.cuMemAllocAsync(ctypes.byref(p), max(1, nbytes), _P(handle or None)), f"cuMemAllocAsync({nbytes} B)")
        _cu(cuda.cuMemsetD8Async(p.value, 0, max(1, nbytes), _P(handle or None)), "cuMemsetD8Async")
        keep.append(lambda: _cu(cuda.cuMemFreeAsync(p.value, _P(handle or None)), "cuMemFreeAsync"))
        return p.value

    def _resident_groups(self, k, threads, shared):
        """How many workgroups of kernel K (THREADS each, SHARED bytes of dynamic shared memory) can be
        resident on the device at once: blocks per SM at full occupancy x the SM count -- the number
        the CUDA hoist's launcher passes for a :strategy :strided grid (BUG 226; crisp.h,
        crisp_launch_set_resident_groups).  Cached per (kernel, threads, shared)."""
        key = (k.name, threads, shared)
        if key not in self._resident:
            cuda = _driver()
            per_sm, sms = ctypes.c_int(), ctypes.c_int()
            _cu(cuda.cuOccupancyMaxActiveBlocksPerMultiprocessor(ctypes.byref(per_sm), self._fns[k.name],
                                                                 threads, shared),
                f"cuOccupancyMaxActiveBlocksPerMultiprocessor({k.name})")
            _cu(cuda.cuDeviceGetAttribute(ctypes.byref(sms), _CU_DEVICE_ATTRIBUTE_MULTIPROCESSOR_COUNT,
                                          self.device_index), "cuDeviceGetAttribute(MULTIPROCESSOR_COUNT)")
            if per_sm.value < 1:
                raise RuntimeError(f"{k.name}: no workgroup of {threads} threads with {shared} B of shared "
                                   f"memory fits on an SM of cuda:{self.device_index}")
            self._resident[key] = per_sm.value * sms.value
            _log.debug("%s: %d resident groups (%d per SM x %d SMs; %d threads, %d B shared)",
                       k.name, self._resident[key], per_sm.value, sms.value, threads, shared)
        return self._resident[key]

    def _bind_tensor(self, k, p, v, handle):
        """V (any DLPack array) read and checked for tensor parameter P: returns a crisp_gpu._dlpack.Array."""
        return self._checked(k, p, self._read_array(v, handle))

    def _read_array(self, v, handle):
        """V as a crisp_gpu._dlpack.Array, its producer's pending writes ordered before stream HANDLE."""
        if type(v) is Buffer:        # Crisp's own array: read directly, ordered as its __dlpack__ orders it
            if v._event is not None:
                _cu(_driver().cuStreamWaitEvent(_P(_dlpack_stream(handle)), v._event, 0), "cuStreamWaitEvent")
            return _dlpack.Array.direct(_dlpack.CUDA, v.device, (*_dlpack.CRISP_TO_DL[v.dtype], 1), v.shape,
                                        v._strides, v.ptr)
        return _dlpack.from_dlpack(v, stream=_dlpack_stream(handle))

    def _checked(self, k, p, arr):
        """ARR, if it can be passed as tensor parameter P of kernel K; else it is released and this raises."""
        try:
            arr.check_for(p, k.name)
            if arr.device_id != self.device_index:
                raise DLPackError(f"{k.name}: {p.name} is on cuda:{arr.device_id}; this module is loaded on "
                                  f"cuda:{self.device_index}")
        except Exception:
            arr.release()
            raise
        return arr

    # -- launch -----------------------------------------------------------------------------------
    # BUG 227: everything the compile API says about a kernel's slots is fixed for the kernel, so it is
    # read once (_Plan); the launch object's answers depend only on what launch feeds it (tensor extents,
    # integer scalars), so they are kept per those inputs (_Geometry).  A launch then reads its arrays,
    # packs every slot with one struct call into a per-thread buffer, and calls cuLaunchKernel.

    def _plan(self, k):
        """The kernel's _Plan, made on its first launch."""
        plan = self._plans.get(k.name)
        if plan is None:
            plan = self._plans[k.name] = _Plan(self.module, k)
            _log.debug("%s: launch plan, %d slots, %d bytes", k.name, plan.nslots, plan.packer.size)
        return plan

    def _geometry(self, k, plan, scalars, extents):
        """Ask the launch object for the grid and the implicit parameters' sizes, given the integer
        SCALARS ((param index, value) ...) and tensor EXTENTS ((param index, shape) ...)."""
        lib, ctx, m = self.module._lib, self.module._ctx, 0
        L = _P()
        st = lib.crisp_launch_create(ctx, m, k.index, ctypes.byref(L))
        if st != _capi.OK:
            raise RuntimeError(f"{k.name}: crisp_launch_create: {lib.crisp_status_string(st).decode()}")
        try:
            for i, v in scalars:
                lib.crisp_launch_set_scalar(L, i, v)
            for i, shape in extents:
                for a, n in enumerate(shape):
                    lib.crisp_launch_set_extent(L, i, a, n)
            st = lib.crisp_launch_compute(L)
            if st != _capi.OK:
                # BUG 226: a :strategy :strided grid is sized by occupancy, and occupancy needs the
                # launch's shared bytes, known only after a compute.  So: compute once with a
                # provisional resident count, ask CUDA how many such groups fit, compute again.
                # Resident groups are read only on the :strided path (crisp.c), so any other
                # failure fails the provisional compute too and is reported with its first message.
                first = lib.crisp_launch_message(L).decode()
                lib.crisp_launch_set_resident_groups(L, 1)
                if lib.crisp_launch_compute(L) != _capi.OK:
                    raise RuntimeError(f"{k.name}: launch: {first}")
                shared = lib.crisp_launch_shared_bytes(L)
                threads = 1
                for a in range(3):
                    threads *= max(1, lib.crisp_launch_local_size(L, a))
                self._allow_shared(k, plan, shared)   # the occupancy query counts the opt-in as well
                lib.crisp_launch_set_resident_groups(L, self._resident_groups(k, threads, shared))
                st = lib.crisp_launch_compute(L)
                if st != _capi.OK:
                    raise RuntimeError(f"{k.name}: launch: {lib.crisp_launch_message(L).decode()}")
            if not lib.crisp_launch_declared(L):
                raise RuntimeError(f"{k.name}: the kernel declares no launch geometry "
                                   "(add a global-size / local-size declaration)")
            implicit = []
            for p, _s_ptr, _s_bytes in plan.implicit:
                if p.purpose != "scratch":
                    raise NotImplementedError(f"{k.name}: implicit parameter {p.name} ({p.purpose})")
                implicit.append((lib.crisp_launch_param_bytes(L, p.index),
                                 lib.crisp_launch_param_shared_offset(L, p.index)))
            if any(lib.crisp_launch_cluster_size(L, a) > 1 for a in range(3)):
                raise NotImplementedError(f"{k.name}: thread-block clusters are not launched from Python yet")
            geo = (tuple(lib.crisp_launch_group_count(L, a) for a in range(3)),
                   tuple(lib.crisp_launch_local_size(L, a) for a in range(3)),
                   lib.crisp_launch_shared_bytes(L), tuple(implicit))
        finally:
            lib.crisp_launch_destroy(L)
        if len(plan.geometry) >= _GEOMETRY_CACHE:
            plan.geometry.clear()
        _log.debug("%s: geometry %s for extents %s, scalars %s", k.name, geo[:3], extents, scalars)
        return geo

    def _allow_shared(self, k, plan, shared):
        """Opt the kernel in to SHARED bytes of dynamic shared memory, when above the 48 KB default."""
        if shared > 48 * 1024 and shared > plan.shared_allowed:
            _cu(_driver().cuFuncSetAttribute(self._fns[k.name], _CU_FUNC_ATTRIBUTE_MAX_DYNAMIC_SHARED_SIZE_BYTES,
                                             shared), f"cuFuncSetAttribute({k.name}, {shared} B shared)")
            plan.shared_allowed = shared

    def launch(self, kernel, args=None, stream=None, **kwargs):
        """Launch KERNEL (a name or a Kernel).  Arguments are given by parameter name, as a dict
        ARGS and/or keywords: CUDA arrays from any DLPack framework (or crisp_gpu.cuda.Buffer) for
        tensor parameters, numbers for scalars.  The compiler's implicit parameters (scratch) are
        allocated here.  STREAM: see the module docstring.  Returns ((gx, gy, gz), (bx, by, bz))."""
        k = self.module.kernel(kernel) if isinstance(kernel, str) else kernel
        given = {n.lower(): v for n, v in {**(args or {}), **kwargs}.items()} if args else \
            {n.lower(): v for n, v in kwargs.items()}
        _context(self.device_index)
        handle = stream_handle(stream if stream is not None else self._default_stream())
        plan = self._plan(k)
        vals = [0] * plan.nslots
        scalars, extents, keep, arrays, buffers = [], [], [], [], []
        try:
            for e in plan.declared:
                p = e[1]
                if e[2] not in given:
                    raise TypeError(f"{k.name}: missing argument {p.name!r}")
                v = given[e[2]]
                if e[0] == "t":
                    arr = self._bind_tensor(k, p, v, handle)
                    arrays.append(arr)
                    if p.direction == "out" and isinstance(v, Buffer):
                        buffers.append(v)
                    _, _, _, s_ptr, s_bytes, axes, s_len = e
                    vals[s_ptr] = arr.data
                    if s_bytes is not None:
                        vals[s_bytes] = arr.span_bytes()
                    for a, (s_str, s_ext) in enumerate(axes):
                        if s_str is not None:
                            vals[s_str] = arr.strides[a]
                        if s_ext is not None:
                            vals[s_ext] = arr.shape[a]
                    if s_len is not None:
                        vals[s_len] = arr.numel
                    extents.append((p.index, arr.shape))
                elif e[0] == "s":
                    vals[e[3]] = int(v) if e[4] else v
                    if isinstance(v, int) or (hasattr(v, "is_integer") and float(v).is_integer()):
                        scalars.append((p.index, int(v) & 0xFFFFFFFFFFFFFFFF))
                else:
                    raise NotImplementedError(f"{k.name}: parameter {p.name} is a {p.kind}; "
                                              "crisp_gpu.cuda launches tensors and scalars")
            key = (tuple(scalars), tuple(extents))
            geo = plan.geometry.get(key)
            if geo is None:
                geo = plan.geometry[key] = self._geometry(k, plan, scalars, extents)
            g, b, shared, implicit = geo
            for (p, s_ptr, s_bytes), (nbytes, off) in zip(plan.implicit, implicit):
                # workgroup-LOCAL scratch: its POINTER slot takes its byte offset in the dynamic shared
                # block (crisp.h), not a device pointer -- nothing to allocate
                vals[s_ptr] = off if off != _capi.NO_SHARED_OFFSET else self._alloc_scratch(nbytes, handle, keep)
                if s_bytes is not None:
                    vals[s_bytes] = nbytes
            self._allow_shared(k, plan, shared)
            buf, params = plan.buffers()
            plan.packer.pack_into(buf, 0, *vals)
            _cu(_driver().cuLaunchKernel(self._fns[k.name], g[0], g[1], g[2], b[0], b[1], b[2], shared,
                                         _P(handle or None), params, None), f"cuLaunchKernel({k.name})")
            for buf in buffers:
                buf._written_on(handle)
        finally:
            for item in keep:
                if callable(item):
                    item()
            for arr in arrays:
                arr.release()
        return g, b

    def __del__(self):
        try:
            if self._handle:
                _driver().cuModuleUnload(self._handle)
        except Exception:
            pass


def load(module, device=None):
    """Load a ptx Module into DEVICE's primary CUDA context: returns a CudaModule."""
    return CudaModule(module, device)


def compile(source, flags=(), device=None, name="kernel.crisp", libdevice="auto", defines=None):
    """crisp_gpu.compile to PTX for DEVICE's architecture (unless FLAGS give --ir-target-arch),
    loaded: returns a CudaModule.  Raises crisp_gpu.CompileError.  LIBDEVICE, DEFINES: as
    crisp_gpu.compile takes them."""
    flags = list(flags)
    if not any(f.startswith("--ir-target-arch=") for f in flags):
        flags.append(f"--ir-target-arch={arch(device)}")
    return load(_compile(source, target="ptx", flags=flags, name=name, libdevice=libdevice,
                         defines=defines), device)

"""crisp_gpu.torch -- run compiled Crisp kernels on PyTorch CUDA tensors.

    import torch, crisp_gpu.torch as ct
    mod = ct.compile(src, flags=["--differentiate"])        # PTX for this GPU, loaded
    mod.launch("square_scale", x=x, w=w, y=y)              # by parameter name
    f = ct.autograd_function(mod, "square_scale")           # forward AND gradient are Crisp kernels
    y = f(x, w); y.sum().backward()
    y = ct.sort(x)                                          # Crisp's device-wide radix sort (1-D)

Built on crisp_gpu.cuda (endeavour 232): a tensor is read like any framework's array -- directly when
the launch is on PyTorch's current stream, through DLPack otherwise (endeavour 236) -- checked against
the parameter the compile API describes, and placed by ROLE (crisp_param_slot); the grid comes from the
compile API's launch object, and a gradient kernel is wired by the API's adjoint pairing.  This layer
adds what is PyTorch's: its current stream as the default stream, its allocator for the compiler's
implicit scratch, and autograd_function.  Supported parameters: tensors (any element type the API
reports), scalars, and implicit scratch.  Thread-block clusters (sm_90 DSMEM kernels) are not launched
from here yet.  sort (crisp_gpu/_sort.py, endeavour 234) is a ready-made Crisp module: sort_radix.crisp,
compiled on first use.
"""
import threading

import torch

from . import Module
from . import compile as _compile
from . import _dlpack
from . import cuda as _cuda_layer
from .cuda import _driver, _cu  # noqa: F401  (the names this module had before endeavour 232)

_DTYPES = {"float": torch.float32, "double": torch.float64, "half": torch.float16,
           "bfloat16": torch.bfloat16, "char": torch.int8, "uchar": torch.uint8,
           "short": torch.int16, "int": torch.int32, "long": torch.int64}
for _n, _a in (("ushort", "uint16"), ("uint", "uint32"), ("ulong", "uint64")):
    if hasattr(torch, _a):
        _DTYPES[_n] = getattr(torch, _a)


def dtype_of(param):
    """The torch dtype matching a Param's element_type (None when there is no single one)."""
    return _DTYPES.get(param.element_type)


class CudaModule(_cuda_layer.CudaModule):
    """A crisp_gpu.Module (target 'ptx') loaded into PyTorch's CUDA context on DEVICE."""

    def __init__(self, module, device=None):
        torch.cuda.init()
        self.device = torch.device("cuda", torch.cuda.current_device() if device is None
                                   else torch.device(device).index or 0)
        super().__init__(module, self.device.index)
        self._tls = threading.local()    # .current: PyTorch's current stream handle, read once per launch

    def _default_stream(self):
        """PyTorch's current stream on this module's device."""
        return torch.cuda.current_stream(self.device)

    def launch(self, kernel, args=None, stream=None, **kwargs):
        """As crisp_gpu.cuda.CudaModule.launch, on PyTorch's current stream unless STREAM is given.
        The current stream is asked once here (3-4 us a call), for every tensor's fast path below."""
        current = torch.cuda.current_stream(self.device)
        self._tls.current = current.cuda_stream
        return super().launch(kernel, args, current if stream is None else stream, **kwargs)

    def _alloc_scratch(self, nbytes, handle, keep):
        """Implicit scratch from PyTorch's caching allocator (zeroed), kept alive through the launch."""
        buf = torch.zeros(max(1, nbytes), dtype=torch.uint8, device=self.device)
        keep.append(buf)
        return buf.data_ptr()

    def _bind_tensor(self, k, p, v, handle):
        """A torch.Tensor on PyTorch's current stream is read directly (BUG 227): its data pointer, shape,
        strides and dtype, with no DLPack capsule (about 20 us a tensor), and checked like any array.
        DLPack would order the tensor's pending writes before stream HANDLE; when HANDLE is PyTorch's
        current stream there is nothing to order.  A launch on any other stream, a dtype with no DLPack
        code, or a conjugate or negative view goes through DLPack as before."""
        if isinstance(v, torch.Tensor):
            if not v.is_cuda:
                raise TypeError(f"{k.name}: {p.name} must be a CUDA tensor")
            dl = _TORCH_DL.get(v.dtype)
            if dl is not None and handle == getattr(self._tls, "current", None) \
                    and not v.is_conj() and not v.is_neg():
                return self._checked(k, p, _dlpack.Array.direct(_dlpack.CUDA, v.get_device(), dl, v.shape,
                                                                v.stride(), v.data_ptr()))
            v = v.detach()           # DLPack refuses a tensor that requires grad; detach shares storage
        return super()._bind_tensor(k, p, v, handle)


# torch dtype -> DLPack (code, bits, lanes): what PyTorch's own __dlpack__ reports
_TORCH_DL = {torch.float16: (2, 16, 1), torch.float32: (2, 32, 1), torch.float64: (2, 64, 1),
             torch.bfloat16: (4, 16, 1), torch.int8: (0, 8, 1), torch.int16: (0, 16, 1),
             torch.int32: (0, 32, 1), torch.int64: (0, 64, 1), torch.uint8: (1, 8, 1), torch.bool: (6, 8, 1)}
for _n, _bits in (("uint16", 16), ("uint32", 32), ("uint64", 64)):
    if hasattr(torch, _n):
        _TORCH_DL[getattr(torch, _n)] = (1, _bits, 1)


def arch(device=None):
    """The --ir-target-arch for a CUDA device (default: the current one): 'sm_75' on a T4, 'sm_90' on
    an H100.  (Kernels using sm_90a / sm_100a features name that arch in their own flags.)"""
    major, minor = torch.cuda.get_device_capability(device)
    return f"sm_{major}{minor}"


def load(module, device=None):
    """Load a ptx Module into PyTorch's CUDA context: returns a CudaModule."""
    return CudaModule(module, device)


def compile(source, flags=(), device=None, name="kernel.crisp", libdevice="auto", defines=None):
    """crisp_gpu.compile to PTX for DEVICE's architecture (unless FLAGS give --ir-target-arch),
    loaded into PyTorch's CUDA context: returns a CudaModule.  Raises crisp_gpu.CompileError.
    LIBDEVICE: see crisp_gpu.compile (on Colab, Triton's copy is found).  DEFINES: def-parameter
    values, as crisp_gpu.compile takes them (endeavour 230)."""
    flags = list(flags)
    if not any(f.startswith("--ir-target-arch=") for f in flags):
        flags.append(f"--ir-target-arch={arch(device)}")
    return load(_compile(source, target="ptx", flags=flags, name=name, libdevice=libdevice,
                         defines=defines), device)


def autograd_function(cmod, forward, outputs=None):
    """A function of the FORWARD kernel's declared inputs (positionally, in parameter order) that
    returns its outputs, with the gradient kernel --differentiate made as its backward.

    OUTPUTS maps an output parameter's name to a function of the input tensors returning a new
    tensor for it; by default each output is torch.empty_like(the first tensor input)."""
    if isinstance(cmod, Module):
        cmod = load(cmod)
    fk = cmod.module.kernel(forward)
    gk = cmod.module.grad_kernel(fk.name)
    ins = [p for p in fk.params if p.purpose == "declared" and p.direction != "out"]
    outs = [p for p in fk.params if p.purpose == "declared" and p.direction == "out"]
    outputs = {n.lower(): f for n, f in (outputs or {}).items()}

    class _Fn(torch.autograd.Function):
        @staticmethod
        def forward(ctx, *xs):
            if len(xs) != len(ins):
                raise TypeError(f"{fk.name} takes {len(ins)} inputs ({', '.join(p.name for p in ins)}); got {len(xs)}")
            xs = [x.contiguous() if isinstance(x, torch.Tensor) else x for x in xs]
            first = next((x for x in xs if isinstance(x, torch.Tensor)), None)
            made = {}
            for p in outs:
                f = outputs.get(p.name.lower())
                made[p.name] = f(*xs) if f else torch.empty_like(first, dtype=dtype_of(p) or first.dtype)
            cmod.launch(fk, {**{p.name: x for p, x in zip(ins, xs)}, **made})
            ctx.save_for_backward(*[x for x in xs if isinstance(x, torch.Tensor)], *made.values())
            ctx.scalars = {p.name: x for p, x in zip(ins, xs) if not isinstance(x, torch.Tensor)}
            ctx.names = [p.name for p, x in zip(ins, xs) if isinstance(x, torch.Tensor)] + list(made)
            return tuple(made.values()) if len(made) != 1 else next(iter(made.values()))

        @staticmethod
        def backward(ctx, *gouts):
            primal = {**dict(zip(ctx.names, ctx.saved_tensors)), **ctx.scalars}
            primal = {n.lower(): v for n, v in primal.items()}
            incoming = {p.name.lower(): g.contiguous() for p, g in zip(outs, gouts)}
            args, results = {}, {}
            # a primal parameter -> its saved forward value; an IN adjoint of output q -> q's incoming
            # gradient; an OUT adjoint of input q -> a zeroed buffer that receives q's gradient
            for p in gk.params:
                if p.purpose != "declared":
                    continue
                if p.adjoint_of is None:
                    args[p.name] = primal[p.name.lower()]
                elif p.direction == "in":
                    args[p.name] = incoming[p.adjoint_of.lower()]
                else:
                    results[p.adjoint_of.lower()] = args[p.name] = torch.zeros_like(primal[p.adjoint_of.lower()])
            cmod.launch(gk, args)
            return tuple(results.get(p.name.lower()) for p in ins)

    def apply(*xs):
        return _Fn.apply(*xs)
    apply.__name__ = fk.name
    apply.__doc__ = f"Crisp kernel {fk.name} ({', '.join(p.name for p in ins)}) with gradient {gk.name}."
    return apply


from ._sort import sort  # noqa: E402,F401  (crisp_gpu.torch.sort; endeavour 234, C9)

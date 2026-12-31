"""crisp_gpu.torch.sort: sort a 1-D CUDA tensor with Crisp's device-wide radix sort (endeavour 234, C9).

    import torch, crisp_gpu.torch as ct
    y = ct.sort(x)            # x: 1-D float32 / int32 / uint32 CUDA tensor -> a new sorted tensor
    ct.sort(x, out=y)         # into a preallocated tensor (same dtype and length, not x itself)

The kernels are sort_radix.crisp, beside this file: an LSD radix sort, reduce-then-scan, 8-bit digits over
4096-key tiles, with range-reduced keys -- after one min / max kernel the host reads kmin / kmax (the one
sync) and runs only ceil(bits(kmax - kmin) / 8) passes, never more than 4.  Each pass is four kernels:
upsweep (per-tile histograms), two scans down each digit's column, downsweep (a stable local sort of the
tile by warp-ballot ranking, then the scatter).  benchmarks/REPORT-sort.md has the measurements.

The module is compiled on first use, once per (device, dtype), with KIND as a def-parameter.  Ascending
order.  float32: -0.0 sorts before +0.0, and a NaN goes by its bits (a NaN with the sign bit set first,
one without it last) -- torch.sort puts every NaN last.  Keys only (no indices, no values) for now.
"""
import math
import threading
from pathlib import Path

import torch

_SRC = Path(__file__).with_name("sort_radix.crisp")
_KINDS = {torch.float32: 0, torch.int32: 1}
if hasattr(torch, "uint32"):
    _KINDS[torch.uint32] = 2
_TILE = 4096
_MODULES = {}                # (device index, kind) -> crisp_gpu.torch.CudaModule
_LOCK = threading.Lock()


def _module(device, kind):
    """The compiled sort for DEVICE and KIND (0 float, 1 int, 2 uint), compiled and loaded once."""
    key = (device.index, kind)
    with _LOCK:
        mod = _MODULES.get(key)
        if mod is None:
            from . import torch as ct
            mod = ct.compile(_SRC.read_text(encoding="utf-8"), device=device, name="sort_radix.crisp",
                             defines={"KIND": kind})
            _MODULES[key] = mod
        return mod


def _aligned(t):
    """T itself if it is contiguous with a 16-byte-aligned base (crisp_gpu's DLPack rule), else a copy."""
    if t.is_contiguous() and t.data_ptr() % 16 == 0:
        return t
    return t.contiguous().clone()


def sort(x, *, out=None):
    """X sorted ascending: a new tensor, or OUT (filled and returned).  X is a 1-D CUDA tensor of
    float32, int32 or uint32 (uint32 needs a PyTorch with torch.uint32).  Runs on PyTorch's current
    stream; it synchronizes once, to read the key range."""
    if not isinstance(x, torch.Tensor) or not x.is_cuda:
        raise TypeError("crisp_gpu.torch.sort: x must be a CUDA tensor")
    if x.dim() != 1:
        raise ValueError(f"crisp_gpu.torch.sort: x must be 1-D, got shape {tuple(x.shape)}")
    kind = _KINDS.get(x.dtype)
    if kind is None:
        raise TypeError(f"crisp_gpu.torch.sort: x is {x.dtype}; supported: "
                        + ", ".join(str(d) for d in _KINDS))
    if out is None:
        out = torch.empty_like(x, memory_format=torch.contiguous_format)
    else:
        if out.dtype != x.dtype or out.shape != x.shape or out.device != x.device:
            raise ValueError("crisp_gpu.torch.sort: out must match x's dtype, length and device")
        if not out.is_contiguous() or out.data_ptr() % 16 != 0:
            raise ValueError("crisp_gpu.torch.sort: out must be contiguous with a 16-byte-aligned base")
        if out.data_ptr() == x.data_ptr():
            raise ValueError("crisp_gpu.torch.sort: out must not be x (the sort is not in place)")
    n = x.numel()
    if n == 0:
        return out
    x = _aligned(x.detach())
    dev = x.device
    mod = _module(dev, kind)
    xf = x.view(torch.float32)                 # the kernels see the bits through float vectors
    of = out.view(torch.float32)
    ntiles = (n + _TILE - 1) // _TILE
    nchunks = math.isqrt(ntiles - 1) + 1        # ceil(sqrt(tiles)) column-scan chunks
    i32 = dict(dtype=torch.int32, device=dev)
    mm = torch.tensor([-1, 0], **i32)           # kmin <- ~0, kmax <- 0
    mod.launch("sort_minmax", input=xf, mm=mm)
    lo, hi = (v & 0xFFFFFFFF for v in mm.tolist())   # the one host sync
    passes = ((hi - lo).bit_length() + 7) // 8
    if passes == 0:                              # every key equal
        out.copy_(x)
        return out
    prm = torch.tensor([[8 * i, int(i == 0), int(i == passes - 1), 0] for i in range(passes)], **i32)
    hist = torch.empty(256 * ntiles, **i32)
    scanned = torch.empty(256 * ntiles, **i32)
    csum = torch.empty(256 * nchunks, **i32)
    totals = torch.empty(256, **i32)
    tmp = torch.empty(n, dtype=torch.float32, device=dev) if passes > 1 else None
    src = xf
    for i in range(passes):
        dst = of if (passes - 1 - i) % 2 == 0 else tmp     # the last pass lands in out
        p = prm[i]
        mod.launch("sort_upsweep", src=src, mm=mm, prm=p, hist=hist)
        mod.launch("sort_scan_chunks", hist=hist, csum=csum)
        mod.launch("sort_scan_tiles", hist=hist, csum=csum, scanned=scanned, totals=totals)
        mod.launch("sort_downsweep", src=src, mm=mm, prm=p, scanned=scanned, totals=totals, dst=dst)
        src = dst
    return out

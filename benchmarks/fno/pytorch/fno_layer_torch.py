"""Endeavour 226: the PyTorch baseline for the FNO-1d layer benchmark.

The layer exactly as the reference FNO-1d code writes it (Li et al.; neuraloperator's SpectralConv1d):
    x_ft = rfft(v); out_ft = zeros(B, C, N/2+1); out_ft[..., :M] = einsum("bix,iox->box", x_ft[..., :M], R)
    u = GELU(irfft(out_ft, n=N) + conv1d(v, W, bias))           (W a 1x1 convolution)
Same shape, same fill (fno_common.h's hash), same layouts as the Crisp fixtures.  Timed forward only, CUDA /
XPU events, median of ITERS after WARMUP, the whole layer (one call), eager and (if it compiles) torch.compile.
Checked against the same layer in float64 on the CPU, on 4 samples: max |u - u64|.
Prints one JSON line per variant, in fno_common.h's format (k1/k2 are not separable here: null).

usage: python fno_layer_torch.py [--device cuda|xpu|cpu] [--batch 64] [--warmup 20] [--iters 100] [--no-compile]
                                 [--no-tf32] [--diag]
  --no-tf32  turns TF32 off in cuDNN (conv1d) and cuBLAS (matmul) -- on by default in cuDNN
  --diag     also prints the max error of each stage (rfft modes, irfft, conv1d) against float64
"""
import argparse
import json

import numpy as np
import torch
import torch.nn.functional as F

N, C, M = 1024, 64, 16


def hash01(count, stream):
    """fno_common.h's hash01 for indices 0..count-1, as float32 in [-1, 1)."""
    i = np.arange(count, dtype=np.uint64)
    mask = np.uint64(0xFFFFFFFF)
    a = (i * np.uint64(2654435761) + np.uint64((stream * 2246822519) & 0xFFFFFFFF) + np.uint64(12345)) & mask
    a ^= a >> np.uint64(15)
    a = (a * np.uint64(2246822519)) & mask
    a ^= a >> np.uint64(13)
    return (((a >> np.uint64(8)) & np.uint64(0xFFFF)).astype(np.float32) / np.float32(32768.0)) - np.float32(1.0)


def problem(B):
    v = hash01(B * C * N, 1).reshape(B, C, N)
    rs = (hash01(2 * C * C * M, 2) * np.float32(0.5)).reshape(C, C, M, 2)
    R = rs[..., 0] + 1j * rs[..., 1]                      # R[i, o, k]
    W = (hash01(C * C, 3) * np.float32(0.125)).reshape(C, C)   # W[o, i]
    bias = hash01(C, 4) * np.float32(0.5)
    return v, R.astype(np.complex64), W, bias


def layer(v, R, W, bias):
    B = v.shape[0]
    x_ft = torch.fft.rfft(v)
    out_ft = torch.zeros(B, C, N // 2 + 1, dtype=x_ft.dtype, device=v.device)
    out_ft[:, :, :M] = torch.einsum("bix,iox->box", x_ft[:, :, :M], R)
    y = torch.fft.irfft(out_ft, n=N)
    return F.gelu(y + F.conv1d(v, W.unsqueeze(-1), bias))


def stages(v, R, W, bias):
    """The layer's intermediate values: the kept rfft modes, the irfft output, the 1x1 convolution."""
    x_ft = torch.fft.rfft(v)[:, :, :M]
    B = v.shape[0]
    out_ft = torch.zeros(B, C, N // 2 + 1, dtype=x_ft.dtype, device=v.device)
    out_ft[:, :, :M] = torch.einsum("bix,iox->box", x_ft, R)
    dc_real = out_ft.clone()
    dc_real[:, :, 0] = dc_real[:, :, 0].real.to(dc_real.dtype)   # a real signal's spectrum has a real DC bin
    return {"rfft_modes": x_ft, "einsum": out_ft[:, :, :M], "irfft": torch.fft.irfft(out_ft, n=N),
            "irfft_dc_real": torch.fft.irfft(dc_real, n=N), "conv1d": F.conv1d(v, W.unsqueeze(-1), bias)}


def timed(fn, dev, warmup, iters):
    if dev == "cpu":  # a smoke test of the script, not a benchmark
        import time
        us = []
        for it in range(warmup + iters):
            t0 = time.perf_counter()
            out = fn()
            if it >= warmup:
                us.append((time.perf_counter() - t0) * 1e6)
        return float(np.median(us)), out
    sync = torch.cuda.synchronize if dev == "cuda" else torch.xpu.synchronize
    Event = torch.cuda.Event if dev == "cuda" else torch.xpu.Event
    us = []
    for it in range(warmup + iters):
        e0, e1 = Event(enable_timing=True), Event(enable_timing=True)
        e0.record()
        out = fn()
        e1.record()
        sync()
        if it >= warmup:
            us.append(e0.elapsed_time(e1) * 1000.0)
    return float(np.median(us)), out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--device", default="cuda")
    ap.add_argument("--batch", type=int, default=64)
    ap.add_argument("--warmup", type=int, default=20)
    ap.add_argument("--iters", type=int, default=100)
    ap.add_argument("--no-compile", action="store_true")
    ap.add_argument("--no-tf32", action="store_true")
    ap.add_argument("--diag", action="store_true")
    a = ap.parse_args()
    dev, B = a.device, a.batch
    if a.no_tf32:
        torch.backends.cudnn.allow_tf32 = False
        torch.backends.cuda.matmul.allow_tf32 = False
    v, R, W, bias = problem(B)
    tv, tR, tW, tb = (torch.from_numpy(x).to(dev) for x in (v, R, W, bias))
    samples = sorted({0, B // 3, (2 * B) // 3, B - 1})
    with torch.no_grad():
        ref = layer(*(torch.from_numpy(x[samples] if x is v else x).to(torch.complex128 if np.iscomplexobj(x) else torch.float64)
                      for x in (v, R, W, bias))).numpy()
        if a.diag:
            ref_parts = stages(*(torch.from_numpy(x[samples] if x is v else x).to(
                torch.complex128 if np.iscomplexobj(x) else torch.float64) for x in (v, R, W, bias)))
            parts = stages(tv, tR, tW, tb)
            print(json.dumps({"diag": {k: float(f"{float((parts[k][samples].cpu().to(ref_parts[k].dtype) - ref_parts[k]).abs().max()):.3e}")
                                       for k in parts}, "batch": B, "no_tf32": a.no_tf32}))
        name = {"cuda": torch.cuda.get_device_name, "xpu": lambda: torch.xpu.get_device_name()}.get(dev, lambda: "cpu")()
        variants = [("PyTorch_eager", lambda: layer(tv, tR, tW, tb))]
        if not a.no_compile:
            compiled = torch.compile(layer)
            variants.append(("PyTorch_compile", lambda: compiled(tv, tR, tW, tb)))
        for impl, fn in variants:
            try:
                t, out = timed(fn, dev, a.warmup, a.iters)
            except Exception as e:  # torch.compile may not handle complex einsum on every backend
                print(json.dumps({"impl": impl, "device": name, "error": str(e)[:300]}))
                continue
            err = float(np.abs(out[samples].double().cpu().numpy() - ref).max())
            print(json.dumps({"impl": impl, "device": name, "n": N, "c": C, "m": M, "batch": B,
                              "k1_us": None, "k2_us": None, "layer_us": round(t, 3),
                              "torch": torch.__version__, "no_tf32": a.no_tf32, "u_max_abs_err": float(f"{err:.3e}")}))


if __name__ == "__main__":
    main()

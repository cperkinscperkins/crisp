# FNO-1d layer benchmark

One layer of a Fourier Neural Operator (Li et al., FNO-1d), written in Crisp on top of the in-kernel,
differentiable `fft!`, timed against the same layer in PyTorch.  Results: [../REPORT-fno.md](../REPORT-fno.md).
Unlike the matmul and reduction suites this one is run by hand (no `crisp_bench` sweep, nothing in `results/`).

```
u[b, o, n] = GELU( sum_i W[o, i] v[b, i, n] + bias[o] + irfft(Y[b, o])[n] )
Y[b, o, k] = sum_i R[i, o, k] rfft(v[b, i])[k]   for k < M, else 0
```

Shape: 1-D Burgers, **N = 1024 points, C = 64 channels, M = 16 modes**, fp32, B samples (20 / 64 / 256).

## Layout

```
crisp/
  fno_spectral_in.crisp     kernel 1: per (sample, channel pair) -- fft! of two real channels at once
                            (two-for-one), keep the M lowest modes, write X[b, i, k < M]
  fno_layer_out.crisp       kernel 2, G = 1: per (sample, output-channel pair) -- mix the modes (R),
                            Hermitian pack, ifft!, + W v + bias, GELU, write u
  gen_layer_out.py          writes kernel 2 with G output-channel pairs per workgroup:
                              python gen_layer_out.py rb G out.crisp   (register-blocked W v; the fast one)
                              python gen_layer_out.py G out.crisp      (plain), ... loop G ...
  fno_layer_out_rb2.crisp   = gen_layer_out.py rb 2   (the benchmarked G = 2 kernel)
  fno_layer_out_rb4.crisp   = gen_layer_out.py rb 4   (the benchmarked G = 4 kernel)
fixture/
  fno_common.h              shapes, the deterministic hash fill, a float64 CPU reference of the whole layer
                            (4 samples), the JSON line every timer prints
  fno_bench_cuda.cpp        CUDA driver API timer (PTX)
  fno_bench_l0.cpp          Level Zero timer (SPIR-V)
pytorch/
  fno_layer_torch.py        the reference layer exactly as the FNO code writes it (rfft, einsum into a zeroed
                            spectrum, irfft, 1x1 conv1d, GELU): eager and torch.compile
fft/                        fft! on its own: batched C2C, one transform per workgroup, 2^22 points per launch
  gen_kernels.py            writes fft_n{64,256,1024,4096}.crisp
  fft_fixture_cuda.cpp      CUDA timer (+ common.h);  cufft_bench.cu  the cuFFT peer
  fft_fixture_l0.cpp        Level Zero timer;         onemkl_fft.cpp  the oneMKL peer
```

The layer is two kernels because one sample's activations (64 x 1024 complex, 512 KB) do not fit one
workgroup.  Neither kernel writes the full spectrum to global memory: kernel 1 keeps 16 of 1024 modes.

## Build

From the repo root, after building the compiler (`sbcl --non-interactive --load build/build.lisp`).
`crisp-compile` writes its output next to the source; copy the `.crisp` files somewhere first if you want
them elsewhere.  Kernel 2 calls `erf`, so the PTX build links libdevice (from the CUDA toolkit,
`nvvm/libdevice/libdevice.10.bc`).

```
# NVIDIA (sm_90a = H100)
bin/crisp-compile --ir-target=ptx --ir-target-arch=sm_90a benchmarks/fno/crisp/fno_spectral_in.crisp
bin/crisp-compile --ir-target=ptx --ir-target-arch=sm_90a <libdevice.10.bc> benchmarks/fno/crisp/fno_layer_out_rb2.crisp
nvcc -O2 -std=c++17 benchmarks/fno/fixture/fno_bench_cuda.cpp -lcuda -o fno_bench_cuda

# Intel (Level Zero)
bin/crisp-compile --ir-target=spv benchmarks/fno/crisp/fno_spectral_in.crisp
bin/crisp-compile --ir-target=spv benchmarks/fno/crisp/fno_layer_out_rb4.crisp
icpx -O2 -std=c++17 -Ibenchmarks/fno/fixture benchmarks/fno/fixture/fno_bench_l0.cpp -lze_loader -o fno_bench_l0
```

## Run

```
fno_bench_cuda K1.ptx K2.ptx [B=64] [WARMUP=20] [ITERS=100] [G=1]
fno_bench_l0   K1.spv K2.spv [B=64] [WARMUP=20] [ITERS=100] [G=1]
python benchmarks/fno/pytorch/fno_layer_torch.py --device cuda --batch B [--no-compile] [--no-tf32] [--diag]
```

G must match kernel 2 (1 for `fno_layer_out`, 2 for `_rb2`, 4 for `_rb4`).  Each prints one JSON line:
`k1_us`, `k2_us`, `layer_us` (medians of ITERS after WARMUP, device time), `x_max_rel_err` (kernel 1's modes),
`u_max_abs_err` (the layer's output against the float64 reference), and the kernels' register / spill
attributes.  The Crisp timers exit 3 if verification fails.  PyTorch's `--diag` prints each stage's error
against float64; `--no-tf32` turns TF32 off in cuDNN and cuBLAS (PyTorch's default leaves it on in cuDNN).

`fft/`: `fft_fixture_cuda PTX N W BATCH TILE_BYTES WARMUP ITERS` (W = 32 / 32 / 128 / 512 for N = 64 / 256 /
1024 / 4096, BATCH = 2^22 / N, TILE_BYTES = 8 N), `cufft_bench N BATCH WARMUP ITERS`; the Level Zero and
oneMKL pair take the same arguments.

The Intel numbers in the report come from the `crisp-bench-intel` Docker image (oneAPI, `--device=/dev/dxg`
under WSL2); the NVIDIA ones from a rented H100 NVL (`scripts/pod-session.sh`).

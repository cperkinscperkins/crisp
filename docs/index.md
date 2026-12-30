---
hide:
  - navigation
  - toc
---

<div class="hero" markdown>

![Crisp](assets/crisp-logo-light.png#only-light){ width="240" }
![Crisp](assets/crisp-logo-dark.png#only-dark){ width="240" }

# GPU kernels, said directly

Crisp is a language for writing GPU kernels. Its compiler targets NVIDIA (PTX) and Intel (SPIR-V),
differentiates your kernels for you, and compiles fast enough to do it at runtime.

`pip install crisp-gpu`

[Try it in Colab](https://colab.research.google.com/github/cperkinscperkins/crisp/blob/main/notebooks/crisp-gpu-intro.ipynb){ .md-button .md-button--primary }
[Get started](https://github.com/cperkinscperkins/crisp/blob/main/INSTALL.md){ .md-button }
[GitHub](https://github.com/cperkinscperkins/crisp){ .md-button }

<!-- RELEASE LINE: update at each release (docs/releases/HOW-TO-RELEASE.md, step 2). Add the date once 1.0 ships. -->
<span class="release">Latest release: **Crisp 1.0** · [release notes](https://github.com/cperkinscperkins/crisp/releases) · open source, Apache 2.0</span>

</div>

---

## What makes Crisp different

<div class="grid cards five" markdown>

-   :material-chip:{ .lg .middle } __GPU idioms are the language__

    ---

    Grid and tile strides, shuffles, reductions, warp specialization and tensor-core
    matrix multiplies are first-class forms, not library calls or intrinsics bolted
    onto a CPU language.

-   :material-function-variant:{ .lg .middle } __Automatic differentiation in the compiler__

    ---

    Pass `--differentiate` and the compiler writes the backward kernel too. It is a
    compiler pass with full type information: no framework, no tracing.

-   :material-lightning-bolt:{ .lg .middle } __Fast compiles, plus a C API__

    ---

    A kernel held in a string is compiled, loaded and launched in a fraction of a
    second, from Python or C/C++. Specialize kernels to the shapes of the moment.

-   :material-flag-checkered:{ .lg .middle } __Not Turing-complete, on purpose__

    ---

    Every loop is bounded, so every kernel terminates. That is also what makes
    compile-time differentiation and uniformity checks possible.

-   :material-memory:{ .lg .middle } __Portable where the hardware agrees, native where it doesn't__

    ---

    Crisp surfaces each vendor's own idioms, including the non-portable ones:
    `wgmma`, `tcgen05`, `prefetch`, Intel XMX.

</div>

<div class="expected" markdown>

## Everything you'd expect

<span class="chip">Python wheel & Colab</span>
<span class="chip">quantized ints & microfloat blocks</span>
<span class="chip">complex numbers & FFT</span>
<span class="chip">type templating</span>
<span class="chip">tensor cores: `mma.sync` `wgmma` `tcgen05` XMX</span>
<span class="chip">DLPack</span>

</div>

## And some things you might not

<div class="grid cards two" markdown>

-   :material-code-parentheses:{ .lg .middle } __`defmacro`__

    ---

    Extend the language yourself: write your own strides, reductions and strategies.
    This is why Crisp looks like a Lisp.

-   :material-arrow-collapse-all:{ .lg .middle } __Zero-cost functions as arguments__

    ---

    Pass a function to a function and the compiler specializes and inlines it,
    as it does `&optional` and `&key` arguments.

-   :material-shield-check:{ .lg .middle } __The compiler checks GPU correctness__

    ---

    Thread-versus-grid function hygiene, uniformity checks, and derived and branded
    types catch mistakes before a kernel ever runs.

-   :material-package-variant-closed:{ .lg .middle } __No runtime library__

    ---

    Nothing to link against. The compiler can instead write the host code (CUDA or
    Level Zero) that loads and launches your exact kernel.

</div>

## Results

<div class="grid stats" markdown>

<div markdown>
<span class="stat">715 TFLOPS</span>
<span class="stat-what">bf16 matrix multiply on H100</span>

98% of cuBLAS and 1.28× CUTLASS at 4096². On Intel BMG: 107.5 TFLOPS, matching oneMKL.

[Matmul report →](https://github.com/cperkinscperkins/crisp/blob/main/benchmarks/REPORT-matmul.md)
</div>

<div markdown>
<span class="stat">99%</span>
<span class="stat-what">of measured memory bandwidth</span>

Sum, argmax and Welford reductions on Intel BMG; 96–97% on H100.

[Reduction report →](https://github.com/cperkinscperkins/crisp/blob/main/benchmarks/REPORT-reduction.md)
</div>

<div markdown>
<span class="stat">20–39×</span>
<span class="stat-what">faster to compile than CUTLASS</span>

Device code for the same matrix multiply on B200; 33× faster than SYCL-TLA on BMG.

[Matmul report →](https://github.com/cperkinscperkins/crisp/blob/main/benchmarks/REPORT-matmul.md)
</div>

<div markdown>
<span class="stat">up to 4.5×</span>
<span class="stat-what">faster than PyTorch</span>

A fused Fourier Neural Operator layer on H100: 1.16–4.5× over PyTorch eager, depending on batch size.

[FNO report →](https://github.com/cperkinscperkins/crisp/blob/main/benchmarks/REPORT-fno.md)
</div>

</div>

Crisp kernels are also entered on all eight open [GPU MODE](https://www.gpumode.com) leaderboards:
[see our entries](https://github.com/cperkinscperkins/crisp/blob/main/contests/gpu-mode/README.md).

## A taste

Compile a kernel from a Python string, run it on PyTorch tensors, and use the gradient
kernel Crisp derives as the `torch.autograd` backward:

```python
import torch, crisp_gpu.torch as ct

src = """
(def-type vec-t (vector float :address-space :global :align :compact))

(def-kernel square_scale (X W &out Y)
  (declare #'(vec-t vec-t &out vec-t => nil)
           (global-size :derive-from X :strategy :one-thread-per)
           (local-size  :set-to 256))
  (loop-vector-stride X (i)
    (set! (~ Y i) (* (~ X i) (~ X i) (~ W i)))))
"""
mod = ct.compile(src, flags=["--differentiate"])   # square_scale and square_scale_grad
f = ct.autograd_function(mod, "square_scale")
x = torch.randn(1 << 20, device="cuda", requires_grad=True)
w = torch.randn(1 << 20, device="cuda", requires_grad=True)
f(x, w).sum().backward()                           # gradients come from Crisp's kernel
```

## Get started

[Runtime Compilation](https://colab.research.google.com/github/cperkinscperkins/crisp/blob/main/notebooks/crisp-gpu-intro.ipynb){ .md-button .md-button--primary }
<!-- Planned Colab notebooks (deliverable 7); uncomment once each exists:
[Matrix Multiply](https://colab.research.google.com/github/cperkinscperkins/crisp/blob/main/notebooks/crisp-gpu-matmul.ipynb){ .md-button .md-button--primary }
[Reductions](https://colab.research.google.com/github/cperkinscperkins/crisp/blob/main/notebooks/crisp-gpu-reductions.ipynb){ .md-button .md-button--primary }
[FNO](https://colab.research.google.com/github/cperkinscperkins/crisp/blob/main/notebooks/crisp-gpu-fno.ipynb){ .md-button .md-button--primary }
-->

- **[Install](https://github.com/cperkinscperkins/crisp/blob/main/INSTALL.md)**: pip, Colab, binary downloads, or build from source.
- **[Writing Crisp](writing-crisp.md)**: the toolchain, the idioms, and the rules that trip people up.
- **[Language Specification](ideal_001.md)**: syntax, memory model, compiler APIs and hardware mappings, with every feature marked ✅ implemented, ⚠️ partial or 📝 planned.

## Join in

Questions, ideas, or a kernel to show off? Start a thread in
**[Discussions](https://github.com/cperkinscperkins/crisp/discussions)**.
Found a bug? Open an **[issue](https://github.com/cperkinscperkins/crisp/issues)**.
Want to help? Read **[Contributing](CONTRIBUTING.md)**.

---

<small>Crisp is open source under the Apache License v2.0 with LLVM Exceptions ·
[GitHub](https://github.com/cperkinscperkins/crisp) · [PyPI](https://pypi.org/project/crisp-gpu/)</small>

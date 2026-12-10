# Crisp

A Lisp for High-Performance GPU Kernel Development

### Current Status: Approaching 1.0
Crisp is in the late implementation phase, heading toward a 1.0 release.  Version 0.5 is available now: `pip install crisp-gpu`.

### The Vision 💡
Crisp is a Lisp dialect for writing GPU kernels that are fast, safe and correct.  One kernel source compiles to PTX for NVIDIA GPUs and to SPIR-V for Intel GPUs.

* **GPU idioms are the language.** Shuffles, reductions, grid and tile strides, memory layouts and tensor-core matrix multiplies are first-class forms, not library calls or intrinsics bolted onto a CPU language.
* **Every kernel terminates.** Crisp is deliberately not Turing-complete: every loop is bounded, so a kernel cannot hang.  Optional debug logging is switched on by recompiling, and is absent from the kernel otherwise.
* **Kernel-first.** You write the kernel; the compiler can write the host program that allocates its buffers and launches it (Level Zero or CUDA).  You focus on the algorithm.

Two more strengths matter most to anyone who compiles kernels at runtime:
- **Fast compilation.** Crisp kernels compile much faster than their CUTLASS or SYCL-TLA equivalents, and faster than hand-written CUDA or SYCL too.
- **Automatic differentiation.** The compiler can differentiate a forward kernel and emit its backward kernel.  It is a compiler pass that uses full type information: no extra framework, no tracing, no guesswork.

### The Specification
The design document is the language specification: syntax, memory model, compiler APIs and hardware mappings.  Each feature is tagged with its implementation status (✅ Completed, ⚠️ Partially Implemented, 📝 Planned).

👉 **[View the Language Specification](ideal_001.md)**

👉 **[Writing Crisp](writing-crisp.md)**, a practical guide: the toolchain, the idioms, and the rules that trip people up.

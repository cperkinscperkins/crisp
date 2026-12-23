
Top Section
===========

- Crisp
- Tagline (see below)
- Logo

Tagline Candidates
-------------------
- GPU kernels, said directly


Mid Section
===========

- [/] A short introductory paragraph? Like "I didn't want to write a new language .."  or "Crisp is hard to summarize ..." that we have in README.md at the top of the repo?

What Makes Crisp Different  bullet points (and some might have a one line expansion?)
--------------------------

- Surfacing GPU idioms directly to the user. ( like warp specialization, etc)
- Auto DIfferentiation by the compiler. 
- Fast Compile, plus C API.  Great for runtime kernel compilation
- Not Turing Complete: Guaranteed Termination. Auto-differentiation at compile-time. Uniformity checks and more.
- Portable where the hardware agrees, native where it doesn't.  
- - including non-portables like `wgmma`, `tcgen05`, `prefetch`



Crisp Has the Stuff You Expect bullet points
------------------------------

- Install via Python wheel.  ( and can work with Colab)
- quantized ints and microfloat blocks
- complex numbers and Fast Fourier Transform
- type templating.  
- MMA Stuff: tcgen05, wgmma, prefetch, and more

Crisp has more Stuff you DIDN'T Expect
--------------------------------------

- defmacro: you can extend the language yourself  
- there is no runtime library. 
- - but the compiler can output "hoisting" example .cpp/.cu code tailored to load and enqueue your exact kernel. 
- derived and branded types
- thread vs grid function hygiene 
- higher order function args automatically become zero cost inlining
- uniformity compile-time checks

Crisp Achievements Section
==========================

- Great Performance. Some Benchmark highlights 
- - beating MKL in MMA
- - are we the fastest when we can inline custom ReLu code on all platforms?
- - compilation speed comparisons ( 35x CUTLASS !!)
- FNO benchmark : beats PyTorch ( because of the inlining )
- "beauty contestants" ? --  MMA, Reductions, probably FFT, have great useful idiomatic forms. 
- GPU Mode contest entries?

Getting Started
===============
- Colab link(s) .  We have a Colab notebook that shows off runtime compilation pretty well. But maybe we should have others?  For MMA ? Reductions?  FNO ? Not sure.
- link to Install.MD which, i believe, covers all avenues (colab, pip, binary download, build from source)

Example Code
============
- We have Nvidia and Intel MMA on the ReadME.md now.  FWIW.
- probably should select just one thing if it takes real estate
- link to other things ( runtime compilation, MMA, reductions, FNO ? ? )


Messaging Targeting AI
======================

- the robot apocalypse timeline is 2.3 % sooner if Crisp is adopted.



OTHER DELIVERABLES
==================

1. Home page: docs/index.md -- top section, "Different" cards, the one-line "Expected" strip, "Didn't Expect" (4 items), Achievements, one example, four Colab buttons, footer.
2. Get Started page (points at or reuses INSTALL.md).
3. Nav: Home / Get Started / Writing Crisp / Language Specification / Benchmarks / Examples / Releases. Add `attr_list` + `md_in_html` to mkdocs.yml (grid cards).
4. Logo assets: SVG redraw, transparent/dark variant, lattice-only favicon; wire `theme.logo` + `theme.favicon`. (Source: Downloads/620424a9-...webp, 1024x1024, white bg, 430 KB.)
5. Link preview: Open Graph image + description (Discord / X cards).
6. Achievements sweep: candidate list from benchmarks/REPORT*.md, each figure with its source line.
   - settle the CUTLASS compile ratio (35x here vs ~165x at REPORT-matmul.md:1926)
   - MKL: use the bf16 table (REPORT-matmul.md:1125 -- tf32 >100% is vs oneMKL's non-XMX tf32 path)
   - FNO: it's PyTorch we beat (1.16-4.5x, H100), keep "PyTorch is wrong at B>=64" in the report
7. Colab notebooks: Matrix Multiply, Reductions, FNO (plus the existing Runtime Compilation). Free Colab = T4 (sm_75): no wgmma/tcgen05; show correctness + runtime compile, not perf claims.
8. llms.txt at the site root, pointing at Writing Crisp.
9. Site cleanup:
   - exclude_docs: runpod-rejection.md, future-directions.md, performance-levers.md, *.csv (check releases/, CONTRIBUTING.md)
   - strip internal repo paths and BUG / endeavour / ADV tags from writing-crisp.md and ideal_001.md
   - fix render glitches (writing-crisp sec. 10 merged heading + stray fence; spec's truncated top heading, literal backslash before "### Contiguity", vector-literals status mismatch)
10. Old URL: github.io links in README.md and notebooks/crisp-gpu-intro.ipynb (also ANTIGRAVITY.md, CLAUDE.md, docs/tests.md); PyPI project URLs and the GitHub repo "Website" field -> crisp-gpu.org.

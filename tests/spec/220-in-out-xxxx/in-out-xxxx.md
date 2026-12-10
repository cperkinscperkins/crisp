This should be a simple endeavor (hopefully).


The Crisp design has some helper forms to declare generic input and output vectors (as well as cells and matrices).  

Relevant section of the Design Doc is pasted below.

I'd like to get these realized and under test.








### Reduce Boilerplate: `in-XXXX` and `out-XXXX` 📝

```
(in-cell T)
(out-cell T)
(in-vec T A)
(out-vec T A)
(in-mat T A)
(out-mat T A)
```

Storage Handler type declarations can be long, but for most kernel arguments there are 
 two common choices:  global readable Storage Handles for input paramters, and global writeable Storage Handles
for output parrameters.  Crisp has prepared pairs of `def-type` aliases to make this easier.
 Just specialize them with the element type and align and you are set.

Example:
```
(def-kernel my_kernel (A B &out C)
  (declare #'((in-vec float :compact) (in-vec float :compact) (out-vec float :compact)))
  ...)
```

Possible Implmenetionat
```
(<T A>   ;; <-- shorthand notation for with-template-type
  (def-type in-vec (vector T :align A :address-space :global))
  (def-type out-vec (vector T :align A :address-space :global)))
```


Findings (2026-12-09, before any code)
--------------------------------------

Probe: put_temp_files_here/220/probe.crisp (the "possible implementation" written as user code) and
plain.crisp (the same kernel with ordinary non-templated aliases).

1. The mechanism already works as user code.  `(<T A> (def-type in-vec (vector T :align A ...)))`
   takes `:compact` as a template value; `(in-vec float :compact)` lowers to
   `TENSOR_FLOAT_1_GLOBAL_COMPACT_LAST`; `--differentiate` emits `_grad` kernels.  (018/03 and 068/07
   already exercise templated def-type, but never hoist.)

2. OBSTACLE: everything downstream of the .metacrisp drops the arguments, silently.
   `--hoist=L0` on the probe writes a launcher that sets up NO kernel arguments (1 matching line vs 34
   for plain.crisp), with exit 0.  Cause: the .metacrisp `:aliases` block holds only non-templated
   aliases, the declared-signature `:type` is the unexpanded `(in-vec float :compact)`, and the hoist's
   `resolve-type-alias` (src/hoist/codegen-base.lisp) only resolves SYMBOL types.  The Python API
   (`%api-kernels-of-metacrisp`, src/api.lisp) reads the same `:aliases` block.  This is a pre-existing
   bug for ANY user-templated alias at a kernel boundary; 220 would make it the common case.
   Likely fix (compiler side, overlay-able): write the expanded concrete spec into the metacrisp
   instead of the template application.

3. Name collision is benign.  ~130 spec files (and most contest/benchmark kernels) define their own
   `in-vec` / `out-vec` / `in-cell` / `out-cell`.  `def-type` is a silent setf, so a user definition
   simply replaces the built-in for that compile.  `initialize-compiler` clrhashes both alias tables
   (src/compiler.lisp ~1852), so the built-ins must be re-seeded right after the clear.

4. in-X and out-X are the same type; "in"/"out" is documentation.  Read-only (.nc) is inferred from
   the `&out` position, as before.


Decisions (2026-12-09)
----------------------

- D-220-1 (Chris): option (b).  A specialization at the kernel boundary gets an implicit NAME --
  (in-vec float :compact) => IN-VEC_FLOAT_COMPACT, like a templated struct's POINT_INT -- registered as
  a plain alias and written to the .metacrisp :aliases.  No metacrisp reader changes.
- D-220-2 (mine, recommended, no objection): the align stays REQUIRED.  (in-vec float) is refused with a
  message naming both template parameters and the legal aligns (errors/01).
- D-220-3 (mine): extra keys after the template arguments are appended (the existing alias behaviour), so
  :cache and :contiguous-term work (spec 05; 192/01's PTX validator reused).
- D-220-4 (mine): no in-tensor / out-tensor -- not in the design; easy to add later.
- D-220-5 (mine): the built-ins' template parameters are named ELEMENT-TYPE and ALIGN, not T and A,
  because the arity error prints them.
- D-220-6 (mine): alias TARGETS in the .metacrisp are written fully EXPANDED; names appear only as a
  parameter's :type.  A symbol target is emitted by the L0 hoist as a C++ typedef (meant for scalar
  aliases), which broke spec 07's launcher.


What was found and fixed along the way
--------------------------------------

- BUG 181: a templated def-type at a kernel boundary -> launcher with no argument setup (finding 2).
- BUG 182 (older than 220): a storage-handle type used only INLINE or via a template never had its
  record accessors instantiated; the module imported length__tensor_.. and zeKernelCreate failed
  (ZE_RESULT_ERROR_INVALID_KERNEL_NAME).  Accessors were instantiated only as a side effect of a def-type
  form's valid-type-p.  Fix: visit-toplevel-form runs the same valid-type-p on every handle type a
  def-kernel (before it explodes its handles) or def-function declares.  Spec 08.
- Self-inflicted, recorded so it is not repeated: the first cut called valid-type-p INSIDE log:debug's
  arguments; log4cl evaluates those only at debug level, so the fix "worked" only with --log-level=debug.


Status (2026-12-09)
-------------------

- Implementation: FOLDED into src/ on 2026-12-09 (put_temp_files_here/220-fold/fold.py; the overlay is
  empty again, its header lists what went where).  New helpers in environment, metadata, compiler,
  metadata-val and analysis/core; serialize-aliases and visit-toplevel-form replaced; the three capture
  wrappers merged into %host-visible-type, collect-kernel-dependencies and initialize-compiler; and
  parse-type-specifier's template-alias branch now calls %220-expand-template-alias-application instead of
  keeping its own copy of the expansion.  Proof: a 2483-job IR corpus and a 282-job CUDA-hoist corpus,
  byte-identical before and after (bar one before-side "Access is denied" temp-file flake), and the
  suites below on the folded build.
- The pre-instantiation hook touches ONLY written-out handles (cell / vector / matrix / tensor) and
  applications of TEMPLATED aliases.  Its first cut also took applications of plain aliases, so
  026/errors/05-06's #'(bar => bar) with (def-type bar bar) overflowed the stack inside valid-type-p
  before the analyzer could say "Recursive type alias detected" (and crashed the E2E and negative runs).
- Suites (folded build): unit 392/392; E2E 1888/1888; negative 516/516.  220 under --differentiate 9/9
  (pre-fold; the corpus's --differentiate jobs are identical across the fold).
- Not yet: CUDA launchers on metal (compile-only specs SKIP locally without nvcc; CI / a pod).
- Specs 01-08 + errors/01: forward pass 9/9, --differentiate 9/9 (VERIFY-AUTODIFF on L0 for 02 and 03).
  L0 launchers run on the local Intel GPU; CUDA launchers are compile-only and SKIP without nvcc.
- ci-stop.txt advanced to 220-in-out-xxxx.
- Docs: ideal_001 section -> ✅ (plus the missing &out in its example), writing-crisp.md bullet, chapters
  regenerated.  reference.md, call_graph.md and the globals matrices regenerated at the fold;
  specials.lisp regenerated (proclaims *220-builtin-handle-aliases-source*).
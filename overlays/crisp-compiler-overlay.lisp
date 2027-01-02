;;;; HOT-PATCH OVERLAY for CRISP.COMPILER
;;;;
;;;; INSTRUCTIONS:
;;;; 1. APPEND new/fixed function definitions to the end of this file.
;;;; 2. Add a comment naming the original file (e.g. ;; src/compiler.lisp).
;;;; 3. Do not modify the original file in src/ until cleanup time.
;;;;
;;;; EMPTY as of 2027-01-01 -- endeavour 238 (compile-time evaluation: ct-eval, c-t-assert / c-t-output in bodies;
;;;; BUG 114) folded into src/ by script (put_temp_files_here/238-fold/fold.py; 2 forms, both live):
;;;;   * initialize-expression-analyzers -> src/analysis/core.lisp (calls register-238-compile-time-analyzers)
;;;;   * anf-transform                   -> src/anf-transform.lisp (strips c-t forms first, D7)
;;;; The evaluator itself was written in src/analysis/compile-time.lisp, the macros in src/macros.lisp.
;;;;
;;;; EMPTY as of 2026-12-31 -- endeavour 234 (sort-workgroup!: the sort prelude src/prelude/sort.crisp; BUGs 171,
;;;; 168, 220-225) and its 12-31 follow-ups (BUG 120 lifted on SPIR-V, the PTX divmod helper inlinable) folded
;;;; into src/ by script (put_temp_files_here/234-fold/fold.py: LIVE copies by text; 52 forms, 46 live):
;;;;   * new      -> mangling (%171-llvm-symbol-name), codegen (%171-check-kernel-name), environment (the
;;;;                 single-pass template scan + *234-template-scratch-range*), analysis/core (*234-form-template*,
;;;;                 *234-no-gradient-functions*, %234-scan-reachable-templates), compiler (*234-sort-prelude-forms*),
;;;;                 autodiff (the sort refusal), templates (the BUG 168 helpers + %168-templatable-body,
;;;;                 %168-mark-grid-functions)
;;;;   * replaced -> %kernel-llvm-name, generate-function-prototype, generate-node-ir (semantic-call),
;;;;                 %185-helper-call, %185-divmod-helper (codegen); %lazy-variant-llvm-name,
;;;;                 detect-and-register-implicit-template (environment); %ad-replay-fill-targets (autodiff);
;;;;                 %soa-canonical-template-sig, renamed %canonical-template-sig (templates)
;;;;   * merged   -> the nine capture wrappers, into their src definitions: prepends (%generate-backward-function-ast,
;;;;                 %register-hof-entry, generate-backward-walk, scan-for-carriers), appends
;;;;                 (%pre-register-hof-templates, %224-register-builtin-complex), instantiate-template (body in a
;;;;                 let*), compile-toplevel-form (body as a local function), the with-template-type MACRO
;;;;   * dropped  -> 6 dead copies, *234-sp-scanned* (unused)
;;;;   Folded alongside: the spec-runner overlay (the BUG 120 *-helpers-inlinable validators).
;;;;
;;;; EMPTY as of 2026-12-28 -- endeavour 230 (def-parameter NAME DEFAULT, -DNAME=VALUE, #+ / #- on parameters,
;;;; the macroexpand hook for parameters in macro logic, the .metacrisp :parameters record) folded into src/ by
;;;; script (put_temp_files_here/230-fold/fold.py: LIVE copies by text; 54 forms, 49 live):
;;;;   * new      -> src/reader.lisp: one 230 block after endeavour 193's (35 forms, then the four installs:
;;;;                 `(`, #+, #-, *macroexpand-hook*); src/api.lisp: %230-api-parameters
;;;;   * replaced -> initialize-compiler (compiler), compile-module (analysis/core), generate-metadata-for-file
;;;;                 (metadata), %read-crisp-forms / %compile-files-single-pass / main (main),
;;;;                 %api-parse-flags / %api-compile-in-dir (api)
;;;;   * dropped  -> 2 dead copies (%230-d-token, %230-macroexpand-hook) and the hook's re-registration
;;;;   Folded alongside: the spec-runner overlay (-D in spec directives -> tests/run-specs.lisp).
;;;;   Patched directly during the endeavour: python/crisp_gpu/__init__.py, torch.py (defines=).
;;;;
;;;; EMPTY as of 2026-12-28 -- endeavour 228 (scan-warp / scan-workgroup, scan-vec, reduce-segments with
;;;; :thread / :warp / :workgroup / :flat / :auto, offsets-from-flags, reduce-segments-by-flags) folded into
;;;; src/ by script (put_temp_files_here/228-fold/fold.py: LIVE copies by offset; 92 forms, 65 live, one
;;;; capture wrapper MERGED):
;;;;   * new      -> src/analysis/ops.lisp: one 228 block at the end (the specials, the %228-* lowerings and
;;;;                 checks, register-228-scan-analyzers, the four scan-operator macrolets);
;;;;                 src/autodiff.lisp: the five %228-vjp-* + ONE eval-when of six register-vjp
;;;;   * replaced -> *176-implicit-scratch-specs* (ops), *warp-collective-operator-names* (codegen),
;;;;                 *ad-versioned-reductions* (macros)
;;;;   * merged   -> the register-ops-analyzers wrapper: (register-228-scan-analyzers) is its last call
;;;;   * dropped  -> 27 dead copies, *228-original-register-ops-analyzers*, the TEMPORARY probes
;;;;                 (CRISP_228_PER_LANE / _PROBE / _NO_SLP / _PIPELINE; kept in 228-fold/overlay-with-probes.lisp)
;;;;   Patched directly during the endeavour: tests/verify-autodiff-runner.lisp.
;;;;
;;;; EMPTY as of 2026-12-24 -- endeavour 227 (the when-thread-is family's one spelling, when-group-is,
;;;; when-is-last-workgroup, BUG 174's quoted :set-to) folded into src/ by script (put_temp_files_here/227-fold/fold.py:
;;;; LIVE copies by offset; 19 forms, 16 live, one capture wrapper MERGED):
;;;;   * new      -> src/macros.lisp: the %227-* id helpers (%227-fail, %227-election-ids, ...), under the 227 header;
;;;;                 src/analysis/ops.lisp: %last-workgroup-ticket-form; src/analysis/core.lisp: %227-unquote-set-to
;;;;   * replaced -> %fused-grid-reduce-last-man-form, %fused-grid-reduce-dependent-form,
;;;;                 %grid-reduce-last-man-expand (src/analysis/ops.lisp: the ticket is now the shared helper)
;;;;   * merged   -> the internal-def-function wrapper became its first body form (setf declarations ...)
;;;;   * dropped  -> 3 dead copies, *227-original-internal-def-function*
;;;;   Patched directly during the endeavour: src/macros.lisp (the macros), src/package.lisp (exports),
;;;;   src/hoist-l0/main.lisp + src/hoist-cuda/main.lisp (BUG 173).
;;;;
;;;; EMPTY as of 2026-12-20 -- endeavour 226 (working FNO: BUG 212 scalar set! versioning for the primal replay,
;;;; BUG 213 unresolved-primal check, the fft! bit-reversal swizzle, twiddle-per-layer reads, the PTX shared-tensor
;;;; alignment assume) folded into src/ by script (put_temp_files_here/226-fold/fold.py: LIVE copies by offset;
;;;; 45 forms, 41 live, no capture wrappers):
;;;;   * replaced -> 8 defuns in place: %generate-backward-kernel-ast-base (macros); %gfw-process-let,
;;;;                 %gfw-process-if, %ad-check-loop-carried-primals, %ad-check-unresolved-primals,
;;;;                 %225-plan-top-level-replay (autodiff); %225-fft-expansion (analysis/ops);
;;;;                 %ptx-entry-restore-shared-ptrs-for-implode (codegen)
;;;;   * new      -> 32 forms appended per file: autodiff 25 (*bug212-* specials, %bug212-*, %bug213-used-binding-names),
;;;;                 analysis/ops 5 (*226-fft-swizzle*, *226-fft-swizzle-max-held*, *226-fft-twiddle-base* + predicates),
;;;;                 codegen 2 (*226-shared-tensor-align*, %226-assume-offset-aligned)
;;;;   * dropped  -> 4 dead copies
;;;;   Patched directly during the endeavour: src/hoist-cuda/main.lisp, c-api/src/crisp.c (16-byte tensor offsets).
;;;;
;;;; EMPTY as of 2026-12-19 -- endeavour 225 (in-kernel FFT: fft!/ifft! + their semantic VJP, %225-fft-planar!,
;;;; compile-time twiddle tables (%225-const-table-ref, global .nc on PTX), bit-reverse, the (complex half) fp32
;;;; exchange buffer, the BUG 209 top-level primal replay, the BUG 208 scalarizer extensions, BUG 210's convergent
;;;; SPIR-V barriers; BUGs 192, 202-206, 208-210) folded into src/ by script (put_temp_files_here/225-fold/fold.py:
;;;; LIVE copies by offset, defmethods keyed by specializer; 99 forms, 75 live):
;;;;   * replaced -> 23 defuns in place (see fold-log.txt)
;;;;   * new      -> 48 forms appended per file (analysis/ops 24, autodiff 13, codegen 6, analysis/structs 2,
;;;;                 compiler, types/validation, macros 1 each); *225-fft-prelude-forms* before
;;;;                 %224-register-builtin-complex (compiler); *225-top-level-replay* before
;;;;                 %ad-assemble-primal-replay (macros.lisp loads before autodiff.lisp)
;;;;   * dropped  -> *225-const-table-counter* (used only by a dead copy); 24 dead copies
;;;;   Folded alongside: the llvm-bindings overlay (LLVMConstArray2, LLVMSetGlobalConstant) and the spec-runner
;;;;   overlay (%vad-compile-spv's libdevice retry -> tests/run-specs.lisp).
;;;;
;;;; EMPTY as of 2026-12-16 -- endeavour 224 (built-in complex: prelude src/prelude/complex.crisp, struct operators
;;;; by name, vectors of structs (AoS) member access + A|D, the A|D struct-value scalarizer; BUGs 193-201) folded
;;;; into src/ by script (put_temp_files_here/224-fold/fold.py: LIVE copies by offset; 108 forms, 99 live):
;;;;   * new      -> 56 forms appended per file (structs, analysis/structs, autodiff, metadata, compiler,
;;;;                 analysis/ops, environment, codegen, templates); *224-backward-inputs* in macros.lisp
;;;;                 (bound there; macros.lisp loads before autodiff.lisp)
;;;;   * replaced -> 22 defuns in place (see fold-log.txt), incl. initialize-compiler, generate-function-prototype
;;;;                 (BUG 201), %emit-sub-fn-backward, %handle-math-and-trig-backward, %222-soa-member-access
;;;;   * merged   -> %generate-backward-kernel-ast = 224 wrapper over %generate-backward-kernel-ast-base (macros);
;;;;                 register-function-signature (environment) and %validate-kernel-parameters (macros) begin
;;;;                 with %224-instantiate-signature-structs; def-unary-/def-binary-math-codegen look the operand
;;;;                 type up by name (%224-crisp-type-by-name) (codegen)
;;;;   * dropped  -> the three *224-orig-* capture defvars; the %224-def-*-math-codegen copies + 11 invocations
;;;;                 (identical to src's); 9 dead copies
;;;;   Patched directly during the endeavour: src/hoist/*, src/hoist-l0/main.lisp, src/hoist-cuda/main.lisp.
;;;;
;;;; EMPTY as of 2026-12-09 (2) -- endeavour 220 (built-in in-/out- aliases, named specializations in the
;;;; .metacrisp, BUGs 181 / 182) folded into src/ by script (put_temp_files_here/220-fold/fold.py):
;;;;   * new      -> %220-expand-template-alias-application, %220-template-alias-application-p (environment);
;;;;                 %220-specialization-name, %220-expand-specializations,
;;;;                 %220-name-template-alias-applications (metadata); *220-builtin-handle-aliases-source*,
;;;;                 %220-register-builtin-handle-aliases (compiler); validate-220-handle-types-resolvable
;;;;                 (metadata-val); %220-templated-alias-application-p, %220-storage-handle-spec-p,
;;;;                 %220-check-template-alias-arity, %220-instantiate-declared-handle-types (analysis/core)
;;;;   * replaced -> serialize-aliases (metadata); visit-toplevel-form (analysis/core)
;;;;   * merged   -> %host-visible-type names specializations first; collect-kernel-dependencies runs the 220
;;;;                 walk before its (values ..); initialize-compiler registers the built-ins; parse-type-specifier's
;;;;                 template-alias branch calls %220-expand-template-alias-application (metadata, compiler,
;;;;                 environment)
;;;;   * dropped  -> the three capture defvars; the dead (T A) copy of *220-builtin-handle-aliases-source*
;;;;
;;;; EMPTY as of 2026-12-09 -- endeavour 219 (bool, true / false, not, to-bool) folded into src/ by script
;;;; (put_temp_files_here/219-fold/fold.py: LIVE copies by offset):
;;;;   * new      -> %bool-type-p (types/registry); %219-refuse-float-condition, %219-truth-operand,
;;;;                 analyze-not-expression, analyze-to-bool-expression, register-bool-analyzers (analysis/ops);
;;;;                 %219-bool-param-hint (type-checker)
;;;;   * replaced -> initialize-crisp-types (types/registry), initialize-type-hierarchy (types/hierarchy),
;;;;                 expand-storage-handle-type-specifier (types/validation), get-promoted-type,
;;;;                 resolve-best-signature (type-checker), def-comparison-analyzer MACRO + try-constant-fold
;;;;                 (analysis/ops), analyze-if-expression-impl, analyze-let-expression, analyze-to-warp-uniform
;;;;                 (analysis/control), %try-parse-typed-literal, semantic-node-type,
;;;;                 %pre-register-differentiable-fns (analysis/core), analyze-struct-construction
;;;;                 (analysis/structs), initialize-function-parameters (codegen), %strip-ctx-declares (anf-transform)
;;;;   * merged   -> register-ops-analyzers calls register-bool-analyzers; "!=" and "NOT" joined the comparison
;;;;                 lists of %handle-single-value-backward / %active-scalar-vars (autodiff); the bare-T refusal
;;;;                 sits in analyze-expression's symbol branch (analysis/core)
;;;;   * dropped  -> capture defvars, the six re-expanded comparison analyzers (identical in src)
;;;;   Patched directly during the endeavour: src/package.lisp (bool / to-bool), src/hoist/codegen-base.lisp.
;;;;
;;;; EMPTY as of 2026-11-15 (2) -- 0.5 --link-bitcode= and BUG 089 folded into src/ by script
;;;; (put_temp_files_here/libdevice/fold2.py: LIVE copies):
;;;;   * new      -> %link-bitcode-file (before link-foreign-bitcode), %expand-link-bitcode-flags (before main) (main)
;;;;   * replaced -> link-foreign-bitcode, main (main); %api-parse-flags, %api-compile-in-dir (api)
;;;;
;;;; EMPTY as of 2026-11-15 -- the 0.5 wheel's install-root fix folded into src/ by script
;;;; (put_temp_files_here/wheel/fold.py):
;;;;   * new      -> crisp-install-root + (pushnew '(crisp-install-root) cffi:*foreign-library-directories*)
;;;;                 before resolve-tool-executable (compiler)
;;;;   * replaced -> resolve-tool-executable (compiler); get-hoister-binary-path (main)
;;;;
;;;; EMPTY as of 2026-11-14 -- endeavours 216 (ldmatrix for 16-bit mma.sync fragments) and 217 (compiler-owned
;;;; XOR swizzle of ldmatrix scratch tiles, D-217-6; F-217-2 count-correct cp.async ring await) folded into
;;;; src/ by script (put_temp_files_here/217-fold/fold.py: LIVE copies by offset):
;;;;   * new      -> 216 block before analyze-load-fragment-a-base (mma); 217 swizzle block before
;;;;                 analyze-let-with-tile-explosion (mma); swizzle state + F-217-2 state (analysis/control);
;;;;                 %217-tag-ring-await (control); *217-ring-counters*, %217-ring-counter,
;;;;                 %217-emit-counted-wait and the commit / wait :around methods (codegen)
;;;;   * replaced -> analyze-let-with-tile-explosion (mma), %aref-tensor-ir (codegen)
;;;;   * wrapped  -> NAME-base + NAME: analyze-load-fragment-a/-b, %216-ldmatrix-node (mma);
;;;;                 analyze-let-expression, analyze-load-tile-at-expression, analyze-%cp-async-commit-expression
;;;;                 (control); analyze-aref-expression (structs); generate-function-body (codegen)
;;;;   * merged   -> the TMA guard prepended to %analyze-nvvm-tma-load-tile-at; the ring-await tag called
;;;;                 in analyze-await-expression
;;;;   * dropped  -> dead copies, capture defvars, the overlay-only re-registration hook
;;;;
;;;; EMPTY as of 2026-11-11 -- the typed-GEP tensor addressing, endeavour 213 (tcgen05 :b-major :mn) and
;;;; endeavour 215 (16-byte tcgen05 epilogue stores) folded into src/ by script
;;;; (put_temp_files_here/215-fold/fold.py: LIVE copies by offset; no capture wrappers):
;;;;   * new      -> *213-tcgen05-b-mn* (mma); %213-smem-desc-mn (codegen); semantic-store-run,
;;;;                 semantic-run-ok-p (semantic, :include the 197 structs); analyze-%run-ok-p-expression,
;;;;                 analyze-%store-run-expression (analysis/control); generate-node-ir methods for
;;;;                 semantic-run-ok-p / semantic-store-run (codegen, after the 197 %store-pair method)
;;;;   * replaced -> %aref-tensor-ir, %208-gen-mma-plain (codegen); analyze-tcgen05-accumulate-via-tile-base,
;;;;                 analyze-%tcgen05-mma, %tcgen05-store-rewrite-origin (mma);
;;;;                 register-197-pair-store-analyzers (analysis/control)
;;;;
;;;; EMPTY as of 2026-11-11 -- endeavours 211 (shift-left / shift-right / rotate-left / rotate-right) and
;;;; 212 (warp-ballot / warp-any? / warp-all?; scratch sized by a folded expression) folded into src/ by
;;;; script (put_temp_files_here/212-fold/fold.py: LIVE copies by offset; no capture wrappers):
;;;;   * new      -> *211-shift-op-names*, analyze-211-shift-op, *212-vote-op-names*, analyze-212-vote-op
;;;;                 (analysis/ops); %211-shift-rotate-body, %211-lower, %212-pred-i1, %212-vote-lower and
;;;;                 seven %hw-lower methods (codegen, after %185-fmod); %212-vote-node-p (analysis/core);
;;;;                 %fold-scratch-size-expr (analysis/structs)
;;;;   * replaced -> %185-register-math-op-analyzers (ops), *warp-collective-operator-names* (codegen),
;;;;                 calculate-uniformity-state (core), %185-math-backward (autodiff),
;;;;                 %extract-scratch-size-expr (structs)
;;;;   * dropped  -> the dead 211 copies of %185-math-backward / %185-register-math-op-analyzers
;;;;
;;;; EMPTY as of 2026-11-09 -- endeavour 210 (tcgen05-misc: item 6 TMA descriptors by value, item 2
;;;; :transformF on accumulator stores, item 4 (even-columns C)) folded into src/ by script
;;;; (put_temp_files_here/210-fold/fold.py: LIVE copies by offset):
;;;;   * new            -> %210-tensor-map-spec-p, +210-tensor-map-bytes/align+,
;;;;                       %210-mark-grid-constant-tensor-maps (codegen); *210-store-transform*,
;;;;                       %210-split-transformF, %210-accumulator-kind, %210-replace-store-source,
;;;;                       %210-store-front, %210-map-store-fragment-sources, *210-pairs-only*,
;;;;                       %210-even-columns-names, %210-pairs-only-dest-p (mma);
;;;;                       %210-floating-transform-p, %210-find-store-transform (autodiff)
;;;;   * replaced       -> %tma-lookup-descriptor-ptr (codegen), %tcgen05-store-rewrite-origin,
;;;;                       %wgmma-store-rewrite-origin (mma), analyze-%store-pair-expression (control)
;;;;   * clauses        -> resolve-type-to-llvm's TENSOR-MAP clause (validation, addrspace 0);
;;;;                       generate-implicit-signature's TENSOR-MAP entry (metadata, by-value keys)
;;;;   * prepended      -> analyze-map-elements (control), generate-backward-walk (autodiff)
;;;;   * base + wrapper -> ensure-opencl-kernel-metadata (codegen), %208-analyze-store-tile(-at),
;;;;                       analyze-store-tile-mma (mma)
;;;;   * merged         -> %explode-rewrite-body-form: 196's wrapper body is the 210 wrapper's else arm
;;;;   * dropped        -> every *210-orig-* capture, the dead first copies
;;;;
;;;; EMPTY as of 2026-11-08 -- endeavour 209 (B200 MMA bench: BUG 157 / F-209-3 persistent flat walk;
;;;; F-209-4 / D-209-13 signal fence) folded into src/ by script (put_temp_files_here/209-fold/fold.py:
;;;; LIVE copies by offset; no capture wrappers):
;;;;   * new     -> %ts-persistent-grid-p (src/analysis/control.lisp), %gen-nvvm-fence-acq-rel (src/codegen.lisp)
;;;;   * replaced -> %expand-tile-stride-form (control), generate-node-ir semantic-signal (codegen)
;;;;   * then D-209-14 (F-209-9: the signal fence is always fence.acq_rel.cta) -> generate-node-ir
;;;;     semantic-signal replaced again in src/codegen.lisp (put_temp_files_here/209-fold2/fold.py)
;;;;
;;;; EMPTY as of 2026-11-06 -- endeavour 208 (tcgen05 on the B200: phases 1-4, D-208-17 mmts, BUG 156
;;;; per-slot ring phase bits) folded into src/ by script (put_temp_files_here/208-fold/fold.py: LIVE
;;;; copies by offset; capture wrappers split base + wrapper):
;;;;   * new            -> semantic-tcgen05-op (src/semantic.lisp); the tcgen05 analyzers, block rewrite
;;;;                       and scale layouts (src/mma.lisp); the tcgen05 lowering (src/codegen.lisp);
;;;;                       %156-await-slot (codegen), %ll-needs-ptx87-p (compiler), *mmts-tcgen05-tile*
;;;;                       (control), %208-param-block-info (metadata)
;;;;   * replaced       -> %lower-warp-specialization, ensure-branch-compatibility, %mmts-reset-forms,
;;;;                       analyze-matrix-multiply-tile-stride-expression, analyze-await-expression-base
;;;;                       (control); generate-function-body, generate-node-ir semantic-nvvm-tma-wait
;;;;                       (codegen); %qint-mma-binding-elems, %qint-mma-walk, register-mma-analyzers
;;;;                       (mma); compile-to-ptx (compiler)
;;;;   * base + wrapper -> visit-toplevel-form (core), %tlc-check-elem-match (control),
;;;;                       generate-declared-signature (metadata), analyze-tcgen05-accumulate-via-tile (mma)
;;;;   * clauses        -> semantic-node-type / -source-location (core); def-microfloat-block passes
;;;;                       :shape to register-microfloat-block (macros)
;;;;   * dropped        -> every *208-orig-* capture, the %208-mma-kind declaim, the dead copies
;;;;
;;;; EMPTY as of 2026-11-04 -- endeavour 207 (int8 MMA lane: mma.sync m16n8k32, 1-byte prefetch, derived
;;;; register-tile gaps, scratch-ring width; then qint roles at the MMA and four typed mma.sync gaps) folded
;;;; into src/ by script (put_temp_files_here/207-fold/fold.py: LIVE copies by offset; no capture wrappers):
;;;;   * replaced in place -> 23 defuns in src/mma.lisp, src/codegen.lisp (%coop-coerce-scalar),
;;;;                          src/metadata.lisp (generate-implicit-signature),
;;;;                          src/analysis/control.lisp (%197-pair-elem-bytes)
;;;;   * new, src/mma.lisp -> *nvvm-int8-signs* + %nvvm-int8-signs-of + %emit-nvvm-mma-int8 + the
;;;;                          generate-node-ir :around (before %emit-nvvm-mma); the qint-role check
;;;;                          (before analyze-let-with-tile-explosion); %frag-src-derived-p / %frag8-read;
;;;;                          %store-frag-elem-cast
;;;;
;;;; EMPTY as of 2026-11-02 -- endeavours 202-206 (derived types through handles, accumulator types, integer
;;;; MMA, quantized integers, microfloat blocks) and BUG 135 (register budgets, launch bounds) folded into src/
;;;; by script (put_temp_files_here/206-fold/fold.py: LIVE copies by offset, plus the earlier copies an
;;;; (fdefinition 'x) capture kept alive; every *...-206* / -204 / -135 capture defvar dropped):
;;;;   * prepended    -> internal-def-function (%mf-refuse-block-at-boundary, %record-register-budgets),
;;;;                     generate-backward-walk, %analyze-min/max-expression, register-struct-definition,
;;;;                     analyze-accum-op, %check-qint-arith
;;;;   * first clause -> analyze-scaled-float-cast, analyze-aref-expression, resolve-type-accessor,
;;;;                     %185-math-backward (two clauses), %register-accum-analyzers (merged)
;;;;   * base+wrapper -> canonicalize-type-specifier-base, %expand-stride-macros-in-form-base
;;;;   * replaced / new -> everything else, under per-endeavour headers in the file its comment named
;;;; EMPTY as of 2026-10-30 -- endeavours 200 (sort_v2 contest: BUG 138 / 145 / 148 / 149) and 201 (look-back-scan,
;;;; phase 1) folded into src/ (put_temp_files_here/201-fold/fold.py: verbatim copies; wrappers folded, their
;;;; *200-orig-* / *201-orig-* defvars dropped):
;;;;   * BUG 138  -> %185-helper-call (noinline on SPIR-V only) replaced (src/codegen.lisp)
;;;;   * BUG 145  -> semantic-while clauses in semantic-node-type / -source-location (src/analysis/core.lisp)
;;;;   * BUG 148  -> WHILE hint in *unsupported-form-hints* (src/errors.lisp); register-control-analyzers registers
;;;;                 only %WHILE (src/analysis/control.lisp); anf-normalize refuses WHILE / %WHILE at the top of
;;;;                 its cons branch (src/anf-transform.lisp); sync-wait spins with %while (src/macros.lisp)
;;;;   * BUG 149  -> make-scratch-cell keeps its keywords in anf-normalize; SYNC-ARRIVE / SYNC-WAIT in
;;;;                 *anf-unexpanded-macros* and *anf-opaque-statement-names* (src/anf-transform.lisp); the
;;;;                 %200-vjp-* rules and their register-vjp blocks at the end of src/autodiff.lisp
;;;;   * 201      -> ordered-workgroup-id / look-back-scan macros after sync-wait (src/macros.lisp), exported from
;;;;                 crisp.compiler and imported into crisp-language (src/package.lisp, all three lists); the
;;;;                 %lbs-* / analyze-lbs-* helpers at the end of src/analysis/ops.lisp, registered in
;;;;                 register-control-analyzers; both names in *anf-unexpanded-macros*; %201-vjp-* at the end
;;;;                 of src/autodiff.lisp
;;;;   (spec-runner-overlay.lisp -> tests/run-specs.lisp the same day: the 200 helper validators before main,
;;;;    %vad-resolve-symbolic-size with :match-global-size; the hoist overlays -> src/hoist-*/main.lisp)
;;;; EMPTY as of 2026-10-29 -- endeavours 196-199 (matmul contest: 16-bit stores, packed stores, wgmma transB,
;;;; :via :tma) folded into src/ by script (put_temp_files_here/199-fold/fold.py: LIVE copies by offset; wrappers
;;;; folded, their *orig* defvars dropped):
;;;;   * clean folds   -> semantic-node-type / -source-location (three etypecase clauses), register-control-
;;;;                      analyzers (a trailing call), %tlc-bwd-adj-name (a first COND clause, D-196-12), the
;;;;                      scan-operator :before (a STORE-TILE-AT clause beside LOAD-TILE in the default method)
;;;;   * base+wrapper  -> X-base + X for %explode-rewrite-body-form, %explode-register-tiles,
;;;;                      analyze-await-expression, analyze-wgmma-accumulate, %gen-nvvm-tma-bulk-tensor-g2s-2d;
;;;;                      resolve-tma-descriptors-base -> %resolve-tma-load-descriptors -> resolve-tma-descriptors;
;;;;                      %analyze-nvvm-tma-load-tile-at-base (152) -> -multicast -> %analyze-nvvm-tma-load-tile-at
;;;;   * replaced      -> analyze-store-fragment, %wgmma-store-rewrite[-origin], analyze-store-tile[-at]-mma,
;;;;                      %register-tile-fit-check, %check-wgmma-operands, analyze-wgmma-accumulate-via-tile,
;;;;                      %emit-wgmma-mma-only, %emit-nvvm-wgmma, the semantic-mma-accumulate method (mma.lisp);
;;;;                      analyze-%cp-async-copy-elem-expression, analyze-load-tile-at-expression (control.lisp);
;;;;                      %mma-vjp-mma-admissible-p (autodiff.lisp)
;;;;   * new           -> %196-* / %197-* / %198-* / %199-* helpers, three structs (semantic.lisp), the 197 / 199
;;;;                      codegen methods and 198's :around (codegen.lisp)
;;;;   (spec-runner-overlay.lisp -> tests/run-specs.lisp the same day: the 196-199 validators)
;;;; EMPTY as of 2026-10-27 -- endeavour 195 (atomic-load / atomic-store!) folded into src/ (only the LAST copy
;;;; of %195-vjp-atomic-store was taken; both wrappers merged into their originals, *195-orig-* dropped):
;;;;   * analyzers  -> %195-check-* / %195-analyze-atomic-place, analyze-atomic-load-expression,
;;;;                   analyze-atomic-store!-expression, register-195-atomic-access-analyzers after
;;;;                   analyze-atomic-set!-expression; called at the end of register-ops-analyzers (src/analysis/ops.lisp)
;;;;   * ANF        -> *anf-atomic-op-names* (src/anf-transform.lisp)
;;;;   * codegen    -> %195-atomic-alignment, %195-make-relaxed-device, %195-build-atomic-load / -store after
;;;;                   %184-device-sync-scope; the :load / :store CASE in generate-node-ir semantic-atomic-rmw (src/codegen.lisp)
;;;;   * AD         -> "ATOMIC-STORE!" in %ad-replay-fill-targets / %ad-replay-read-syms; *195-ad-param-types*
;;;;                   (defvar before generate-backward-walk, bound in its outer LET); the %195-* VJP helpers
;;;;                   and their register-vjp block at the end of src/autodiff.lisp
;;;;   * semantic   -> semantic-atomic-rmw docstring (src/semantic.lisp)
;;;;   * bindings   -> LLVMSetAtomicSyncScopeID after LLVMSetOrdering (src/llvm-bindings.lisp)
;;;;   (spec-runner-overlay.lisp -> tests/run-specs.lisp the same day: %195-ptx-lines-with,
;;;;    %195-check-ptx-relaxed, validate-ptx-relaxed-load-store(-shared), validate-spv-relaxed-load-store)
;;;;
;;;; EMPTY as of 2026-10-26 -- endeavour 194 (two-level uniformity) folded into src/ (one copy of each
;;;; definition existed; the six wrappers merged into their originals, *194-orig-* scaffolding dropped):
;;;;   * state, structs, lattice, summaries, (/ tid K) inference -> top of src/analysis/core.lisp, with a
;;;;                          (declaim (special ...)) for the specials internal-compile-function binds
;;;;   * calculate-uniformity-state, %uniformity-join, internal-compile-function (fresh context + summary),
;;;;     analyze-function-call (call-site check)                  -> src/analysis/core.lisp
;;;;   * %194-call-in-scope / -note / -judge-loop / refusals, the if / dotimes / loop-variant / unroll-loop /
;;;;     return-from-loop / to-*-uniform / sync / shuffle / tile checks, analyze-return-expression,
;;;;     analyze-let-expression                                   -> src/analysis/control.lisp
;;;;   * %analyze-set!-simple-variable                            -> src/analysis/structs.lisp
;;;;   * %194-reduced-variables, %analyze-reduce-warp            -> src/analysis/ops.lisp
;;;;   * initialize-compiler calls %194-clear-summaries           -> src/compiler.lisp
;;;;   * the two broadcasts, %194-workgroup-slot / -barrier      -> src/codegen.lisp
;;;;
;;;; EMPTY as of 2026-10-25 -- endeavour 193 (logging-output) folded into src/ (only the LAST copy of each
;;;; re-appended function was taken; wrappers folded into their originals, *193-orig-* scaffolding dropped):
;;;;   * state + helpers   -> the die / log defvars, %193-die-symbol-p, %193-may-die-p, %193-body-dies-directly-p,
;;;;                          %193-parse-size, %193-log-capacity-words; :logging-output / :logging-size on
;;;;                          initialize-compiler (src/compiler.lisp)
;;;;   * analysis          -> %193-compute-may-die-functions (called from propagate-implicit-arguments),
;;;;                          %193-current-function, %193-site-of; analyze-function-call marks callers;
;;;;                          analyze-expression tracks the enclosing site (src/analysis/core.lisp)
;;;;   * analyzers         -> +193-die-id-forms+, analyze-die-expression, %193-log-kind,
;;;;                          analyze-log-message-expression, registered in register-ops-analyzers (src/analysis/ops.lisp)
;;;;   * macros            -> when-thread-is, %193-assert-message, r-t-assert, r-t-assert-0, r-t-output(-0),
;;;;                          is-logging?, is-runtime-checking? (src/macros.lisp; exported/imported in src/package.lisp)
;;;;   * codegen           -> the %193-* die / check / log lowering block replacing %handle-die-intrinsic; die and
;;;;                          the log message in generate-node-ir (semantic-call); %build-function-call,
;;;;                          generate-function-prototype; the die flag in generate-function-body; the die check in
;;;;                          %gen-nvvm-mbarrier-try-wait-parity (src/codegen.lisp)
;;;;   * AD                -> the inactive clause in %active-scalar-vars (src/autodiff.lisp)
;;;;   * metadata          -> %193-serialize-die-sites / -log-sites, called from serialize-kernels (src/metadata.lisp)
;;;;   * reader            -> the `(` reader that records source lines, %193-with-read-file (src/reader.lisp);
;;;;                          used by %read-crisp-forms / %compile-files-single-pass; parse-cli-args (src/main.lisp)
;;;;   * bindings          -> LLVMCountParamTypes, GetParamTypes, CountParams, SetOrdering, GetGlobalParent
;;;;                          (src/llvm-bindings.lisp)
;;;; EMPTY as of 2026-10-24 -- endeavour 192 (cache hints) folded into src/ (only the LAST copy of each
;;;; re-appended function was taken; wrappers folded as one call each, their defvar scaffolding dropped):
;;;;   * :cache parsing      -> +cache-intents+, %cache-intent-keyword, %parse-cache-hint,
;;;;                            %check-cache-hint-address-space, %cache-hint-of-type, and a CACHE clause in
;;;;                            the four %expand-*-type-specifier (src/types/validation.lisp)
;;;;   * hint table          -> *kernel-cache-hint-table*, %kernel-llvm-name, %compute-kernel-cache-hints;
;;;;                            ensure-opencl-kernel-metadata records it (src/codegen.lisp)
;;;;   * post-opt pass       -> the %ll-* / %ptx-* / %spv-cache-controls block + %apply-cache-hints-to-ll,
;;;;                            called from compile-to-ptx (+ptx74) and compile-to-spirv (src/compiler.lisp)
;;;;   * tile ops            -> %refuse-per-operation-cache, called by analyze-load-tile-at-expression /
;;;;                            analyze-store-tile-at-expression (src/analysis/control.lisp) and
;;;;                            analyze-prefetch-tile (src/mma.lisp)
;;;;   * spec validators     -> %spv-cache-control-census + validate-spv-cache-* (src/mma.lisp)
;;;;   (spec-runner-overlay.lisp -> tests/run-specs.lisp the same day: the %c192-* / validate-ptx-cache-*
;;;;    validators)
;;;; Before that, EMPTY as of 2026-10-22 -- endeavour 190 (compile API) folded into src/:
;;;;   * BUG 066 on PTX  -> ensure-opencl-kernel-metadata calls %173-ensure-grad-dispatch-decls on every backend (src/codegen.lisp)
;;;;   * BUG 133         -> %physical-array-split (new), %enumerate-physical-types (src/metadata-val.lisp);
;;;;                        get-physical-width, generate-physical-signature (src/metadata.lisp)
;;;;   (spec-runner-overlay.lisp -> tests/run-specs.lisp the same day: --hoist-kernel=source)
;;;; Before that, EMPTY as of 2026-10-13 -- the "/=" entry in *unsupported-form-hints* folded into src/errors.lisp.
;;;; Before that, 2026-10-12 (later) -- endeavour 185 (math-ops) folded into src/:
;;;;   * overrides          -> analyze-let-expression (src/analysis/control.lisp); register-ops-analyzers,
;;;;                           analyze-mod-expression, analyze-rem-expression (src/analysis/ops.lisp);
;;;;                           %handle-single-value-backward (src/autodiff.lisp); semantic-div written out
;;;;                           in place of its def-binary-op-codegen line (src/codegen.lisp)
;;;;   * analyzers          -> the %185-* / analyze-185-* block before register-ops-analyzers (src/analysis/ops.lisp)
;;;;   * lowering           -> the %185-* block + %hw-lower methods after %hw-sat-interior (src/codegen.lisp)
;;;;   * AD                 -> %185-math-backward (src/autodiff.lisp)
;;;;   * bindings           -> select xor srem urem ashr not enum-attribute frem (src/llvm-bindings.lisp)
;;;; EMPTY as of 2026-10-12 -- adversarial sweep (tests/adversarial/issues.md, Resolved) folded:
;;;;   * c-t struct values (ADV-018) -> validate-and-reorder-struct-args, %split-ct-props-args,
;;;;                                  %member-access-struct-name (src/structs.lisp); analyze-struct-construction,
;;;;                                  analyze-extract/insert-struct-member-expression, get-struct-member-index
;;;;                                  (src/analysis/structs.lisp); generate-node-ir semantic-struct-construction
;;;;                                  (src/codegen.lisp); %generate-struct-accessor (src/macros.lisp);
;;;;                                  types-compatible-p (src/type-checker.lisp); types-assignable-p +
;;;;                                  %ct-qualified-arg-fits-bare-param-p (src/types/hierarchy.lisp)
;;;;   * enums (ADV-005/007)       -> ensure-template-instantiation, %keyword-literal-type->enum (src/templates.lisp);
;;;;                                  ensure-branch-compatibility, %enum-type-for-branch (src/analysis/control.lisp);
;;;;                                  %promote-to-float-adjoint, %ad-enum-type-p, %backward-value-expr (src/autodiff.lisp);
;;;;                                  crisp-unsupported-form-error + *unsupported-form-hints* (src/errors.lisp)
;;;;   * kernel boundary (014/015/019/020) -> %validate-kernel-parameters, marshall-cell/-tensor + helpers
;;;;                                  (src/macros.lisp); %instantiate-callable-template, initialize-templates,
;;;;                                  *explicit-instantiation-names* (src/templates.lisp)
;;;;   * c-t-output (ADV-006)      -> src/macros.lisp
;;;;   * shadowed lets in AD (ADV-001/002) -> anf-transform + %alpha-rename-shadowed-lets (src/anf-transform.lisp)
;;;; Before that, 2026-10-10 -- endeavour 183 (last-man fence; BUG 082) folded: %warp-spec-check-sync
;;;;   (src/analysis/control.lisp) and the three last-man lowerings (src/analysis/ops.lisp).
;;;; Before that, 2026-10-08 -- endeavours 181 (last-man sweep) and 182 (NVIDIA register budget)
;;;; folded into src/:
;;;;   * strided final sweep      -> %181-strided-sweep-form (new), %grid-reduce-last-man-expand,
;;;;                                  %fused-grid-reduce-form, %fused-grid-reduce-dependent-form,
;;;;                                  %implicit-scratch-alloc-form (:match-num-workgroups) (src/analysis/ops.lisp)
;;;;   * profile key              -> *hardware-profile-schema* :stream-occupancy-target (src/hardware-profile.lisp)
;;;;   * occupancy target         -> *kernel-occupancy-targets*, *stream-functions*, *analyzing-function*
;;;;                                  (src/compiler.lisp); %declared-local-size-dims, %parse-occupancy-target-decl,
;;;;                                  internal-def-function binds/parses (src/analysis/core.lisp);
;;;;                                  %expand-loop-vector-stride-form marks the stream (src/analysis/control.lisp)
;;;;   * launch bounds            -> %effective-occupancy-target, %apply-occupancy-bound, called beside
;;;;                                  %apply-cluster-dims-attribute (src/codegen.lisp)
;;;;   * spec validators          -> %ptx-minnctapersm, validate-ptx-minnctapersm-4/-2, validate-ptx-no-minnctapersm
;;;;                                  (src/mma.lisp)




(in-package :crisp.compiler)

;;;; ======================================================================
;;;; Endeavour 240 -- def-type-function and def-constraint
;;;; See tests/spec/240-def-type-function/def-type-function.md.  The macros are in src/macros.lisp.
;;;; Wrappers below (each keeps the original in a defvar) are merged into their src function at the fold.
;;;; ======================================================================

;; src/analysis/compile-time.lisp
(defstruct (ct-function (:constructor %make-ct-function (name kind params body form)))
  "Endeavour 240.  A def-type-function (KIND :type) or def-constraint (KIND :constraint): its NAME (a
   symbol), PARAMS (symbols), BODY (the forms ct-eval runs) and its defining FORM."
  name kind params body form)

;; src/analysis/compile-time.lisp
(defvar *240-ct-functions* (make-hash-table :test 'equal)
  "Endeavour 240.  This compile's def-type-functions and def-constraints, by symbol name.  Cleared per
   compile, with the analyzers (register-238-compile-time-analyzers).")

;; src/analysis/compile-time.lisp
(defvar *240-call-stack* nil
  "Endeavour 240.  The names (strings) of the type functions and constraints being evaluated, innermost
   first.  A call of one already here would recurse (D6).")

;; src/analysis/compile-time.lisp
(defparameter *240-built-in-names*
  '("ACCUM" "BASE" "SCALE" "SIZEOF" "TYPE-OF" "TYPE-EQUAL" "TYPE-HAS-PROP?" "IS-SUBSTITUTABLE-FOR?"
    "QUOTE" "AND" "OR" "NOT" "IF" "COND" "LET" "ELSE" "TRUE" "FALSE"
    "+" "-" "*" "/" "MIN" "MAX" "<" "<=" ">" ">=" "=" "!="
    "C-T-ASSERT" "C-T-OUTPUT" "DEF-TYPE-FUNCTION" "DEF-CONSTRAINT")
  "Endeavour 240 (D7).  The names ct-eval gives a meaning of its own -- with the predicates of
   *238-type-predicates*.  A type function or constraint cannot take one.")

;; src/analysis/compile-time.lisp
(defun %240-entry (name)
  "The ct-function (a def-type-function or def-constraint) named NAME, a symbol or a string, or NIL."
  (and name (or (symbolp name) (stringp name))
       (gethash (if (symbolp name) (symbol-name name) name) *240-ct-functions*)))

;; src/analysis/compile-time.lisp
(defun %240-kind-name (kind)
  "KIND (:type or :constraint) as a message says it."
  (if (eq kind :type) "a type function" "a constraint"))

;; src/analysis/compile-time.lisp
(defun %240-define-ct-function (form)
  "Endeavour 240.  Registers FORM, a (def-type-function name (P ...) body...) or (def-constraint ...),
   after checking its shape (D1) and its name (D7): not a built-in, a generated is-XXXX?, a type, a
   function, nor another definition.  The walk may visit the same form again (in another pass): the
   same form re-registers quietly.  The body is not evaluated until a call."
  (let* ((kind (if (equal (%ct-head form) "DEF-CONSTRAINT") :constraint :type))
         (who (if (eq kind :type) "def-type-function" "def-constraint"))
         (name (second form))
         (params (third form))
         (body (cdddr form)))
    (unless (and name (symbolp name) (not (keywordp name)))
      (%ct-fail "~a: the name must be a symbol, as in (~a name (T) body)" who who))
    (unless (and (listp params)
                 (every (lambda (p) (and p (symbolp p) (not (keywordp p))
                                         (not (cl:char= #\& (cl:char (symbol-name p) 0)))))
                        params))
      (%ct-fail "~a ~(~a~): the parameters must be a list of names, as in (~a name (T) body)" who name who))
    (unless body
      (%ct-fail "~a ~(~a~) has no body" who name))
    (let* ((key (symbol-name name))
           (old (gethash key *240-ct-functions*))
           (target (%ct-generated-predicate-target key)))
      (cl:cond
        ((or (member key *240-built-in-names* :test #'string=)
             (assoc key *238-type-predicates* :test #'string=))
         (%ct-fail "~(~a~) is built in: ~a cannot redefine it" name who))
        ((and (> (length key) 1) (cl:char= #\~ (cl:char key (1- (length key)))))
         (%ct-fail "~(~a~) ends in ~~, which reads a property: ~a cannot use it" name who))
        (target
         (%ct-fail "~(~a~) is the predicate Crisp generates for ~(~a~): ~a cannot redefine it" name target who))
        ((%ct-type-spec-of name)
         (%ct-fail "~(~a~) names a type: ~a cannot redefine it" name who))
        ((gethash name *function-table*)
         (%ct-fail "~(~a~) is already defined as a function" name))
        ((and old (not (equal (ct-function-form old) form)))
         (%ct-fail "~(~a~) is already defined as ~a" name (%240-kind-name (ct-function-kind old)))))
      (setf (gethash key *240-ct-functions*) (%make-ct-function name kind params body form))
      (log:debug "240: ~a ~(~a~) ~(~a~)~:[~; (again)~]" who name params old)
      name)))

;; src/analysis/compile-time.lisp
(defun %240-call (entry form)
  "Endeavour 240.  Evaluates FORM, a call of ENTRY (a type function or constraint): the arguments by
   ct-eval where the call is (D2), then the body with the parameters bound to them and no runtime
   variables in scope.  Exact arity; a call that would recurse is refused (D6); an error inside names
   the call; the result must be a type, or true / false (D5)."
  (let* ((name (ct-function-name entry))
         (key (symbol-name name))
         (params (ct-function-params entry))
         (args (rest form)))
    (unless (= (length args) (length params))
      (%ct-fail "~(~a~) takes ~d argument~:p; ~a has ~d" name (length params) (%ct-text form) (length args)))
    (let ((seen (position key *240-call-stack* :test #'string=)))
      (when seen
        (%ct-fail "~(~a~) calls itself~@[ through ~{~(~a~)~^, ~}~]: type functions and constraints cannot recurse"
                  name (reverse (subseq *240-call-stack* 0 seen)))))
    (let* ((values (mapcar #'ct-eval args))
           (result (let ((*ct-locals* (mapcar (lambda (p v) (cons (symbol-name p) v)) params values))
                         (*ct-env* nil)
                         (*240-call-stack* (cons key *240-call-stack*)))
                     (handler-case
                         (let ((r nil))
                           (dolist (f (ct-function-body entry) r)
                             (setf r (ct-eval f))))
                       (crisp-compiler-error (e)
                         (%ct-fail "in ~a: ~a" (%ct-text form) (error-message e)))))))
      (if (eq (ct-function-kind entry) :constraint)
          (unless (or (eq result t) (null result))
            (%ct-fail "~a is ~a: a constraint must return true or false" (%ct-text form) (%ct-show-value result)))
          (unless (ct-type-p result)
            (%ct-fail "~a is ~a, not a type: a type function must return a type" (%ct-text form) (%ct-show-value result))))
      (log:debug "240: ~a -> ~a" (%ct-text form) (%ct-show-value result))
      result)))

;; src/analysis/compile-time.lisp
(defun %240-resolve-type (entry spec)
  "Endeavour 240.  The parsed type SPEC, a call of ENTRY in a type position, names.  A constraint there
   is refused (D5)."
  (when (eq (ct-function-kind entry) :constraint)
    (%ct-fail "~(~a~) is a constraint: it returns true or false, not a type" (ct-function-name entry)))
  (ct-type-spec (%240-call entry spec)))

;; src/analysis/compile-time.lisp
(defun %240-substitute-locals (form)
  "Endeavour 240 (D3).  FORM, a type spelled as a list, with each symbol bound in *ct-locals* replaced by
   its value -- a type by its spec, a number or keyword by itself -- at any depth.  The head is kept."
  (cons (first form)
        (mapcar (lambda (x)
                  (cl:cond
                    ((consp x) (%240-substitute-locals x))
                    ((and x (symbolp x) (not (keywordp x)))
                     (let ((b (assoc (symbol-name x) *ct-locals* :test #'string=)))
                       (cl:cond ((null b) x)
                                ((ct-type-p (cdr b)) (ct-type-spec (cdr b)))
                                ((or (numberp (cdr b)) (keywordp (cdr b))) (cdr b))
                                (t x))))
                    (t x)))
                (rest form))))

;; src/analysis/compile-time.lisp
(defun %ct-type-spec-of (form)
  "The parsed type specifier FORM spells, or NIL if FORM does not spell a type.
   Endeavour 240 (D3): with ct-eval locals bound (a type function's parameters, a let), a list spelling
   has them substituted first, so (complex T) is built at T."
  (let ((form (if (and (consp form) *ct-locals*) (%240-substitute-locals form) form)))
    (and (or (symbolp form) (consp form))
         (not (keywordp form))
         (handler-case (let ((spec (parse-type-specifier form)))
                         (and spec (valid-type-p spec) spec))
           (error () nil)))))

;; src/analysis/compile-time.lisp
(defun %240-type-has-prop (form)
  "Endeavour 240 (Q2).  (type-has-prop? T 'name): true when a value of type T has a member read as
   (name~ v) -- a struct's or record's member, a storage handle's property.  A scalar has none."
  (unless (= (length form) 3)
    (%ct-fail "type-has-prop? expects a type and a quoted member name, as in (type-has-prop? T 'x)"))
  (let ((spec (%ct-type-arg (second form) "type-has-prop?"))
        (q (third form)))
    (unless (and (equal (%ct-head q) "QUOTE") (second q) (symbolp (second q)) (not (keywordp (second q))))
      (%ct-fail "type-has-prop? expects a quoted member name, as in (type-has-prop? ~a '~a); ~a is not quoted"
                (%ct-text (second form)) (%ct-text q) (%ct-text q)))
    (let* ((prop (symbol-name (second q)))
           (canon (%ct-canonical spec))
           (sd (and (symbolp canon) (ignore-errors (lookup-struct-definition canon)))))
      (log:debug "240: type-has-prop? ~a ~a: ~a" canon prop (and sd (mapcar (lambda (m) (if (consp m) (first m) m)) (crisp-struct-definition-members sd))))
      (and sd
           (find prop (crisp-struct-definition-members sd)
                 :key (lambda (m) (and (consp m) (symbolp (first m)) (symbol-name (first m))))
                 :test #'equal)
           t))))

;; src/analysis/compile-time.lisp
(defun %240-substitutable (form)
  "Endeavour 240 (Q2).  (is-substitutable-for? S B): true when a value of type S may be passed where B is
   expected -- the compiler's own check (is-substitutable-for?, src/types/hierarchy.lisp): the same type,
   or up the derivation graph by :subst."
  (unless (= (length form) 3)
    (%ct-fail "is-substitutable-for? expects two types: (is-substitutable-for? S B)"))
  (let ((s (%ct-type-arg (second form) "is-substitutable-for?"))
        (b (%ct-type-arg (third form) "is-substitutable-for?")))
    (log:debug "240: is-substitutable-for? ~s ~s" s b)
    (and (or (%ct-type= s b)
             (ignore-errors (is-substitutable-for? (%ct-canonical s) (%ct-canonical b))))
         t)))

;; src/analysis/compile-time.lisp
(defvar *240-original-ct-eval-call* (fdefinition '%ct-eval-call)
  "Endeavour 240.  238's %ct-eval-call, which the wrapper below calls for every other form.")

;; src/analysis/compile-time.lisp
(defun %ct-eval-call (form)
  "A list form: a form the evaluator knows, or a type spelled as a list, or an error naming it.
   Endeavour 240: a call of a def-type-function / def-constraint, and the constraint helpers
   type-has-prop? and is-substitutable-for? (their names are refused to definitions, so this order is
   the original's)."
  (let* ((name (%ct-head form))
         (entry (%240-entry name)))
    (cl:cond (entry (%240-call entry form))
             ((equal name "TYPE-HAS-PROP?") (%240-type-has-prop form))
             ((equal name "IS-SUBSTITUTABLE-FOR?") (%240-substitutable form))
             (t (funcall *240-original-ct-eval-call* form)))))

;; src/analysis/compile-time.lisp
(defvar *240-original-register-238* (fdefinition 'register-238-compile-time-analyzers)
  "Endeavour 240.  238's register-238-compile-time-analyzers.")

;; src/analysis/compile-time.lisp
(defun register-238-compile-time-analyzers ()
  "Registers the c-t forms' analyzers (endeavour 238), under both packages' symbols.
   Endeavour 240: also clears the compile's type functions and constraints (once per compile, from
   initialize-compiler)."
  (funcall *240-original-register-238*)
  (clrhash *240-ct-functions*)
  (setf *240-call-stack* nil))

;; src/types/hierarchy.lisp
(defvar *240-original-type-accessor-form-p* (fdefinition '%type-accessor-form-p)
  "Endeavour 240.  The accessor test before type functions.")

;; src/types/hierarchy.lisp
(defun %type-accessor-form-p (spec)
  "T for the type forms (accum T), (accum A B), (base T) and (scale T).
   Endeavour 240: and a call of a def-type-function -- or of a def-constraint, to be refused as a type."
  (or (funcall *240-original-type-accessor-form-p* spec)
      (and (consp spec) (first spec) (symbolp (first spec)) (%240-entry (first spec)) t)))

;; src/types/hierarchy.lisp
(defvar *240-original-resolve-type-accessor* (fdefinition 'resolve-type-accessor)
  "Endeavour 240.  The accessor resolver before type functions.")

;; src/types/hierarchy.lisp
(defun resolve-type-accessor (spec)
  "The type named by the accessor form SPEC.  The one registry a future def-type-function would fill.
   Endeavour 206: a microfloat block answers (accum T), (base T) and (scale T) from its own definition.
   Only a block has a scale.
   Endeavour 240: a def-type-function call is evaluated (its arguments must be known at compile time)."
  (let ((entry (and (consp spec) (first spec) (symbolp (first spec)) (%240-entry (first spec)))))
    (if entry
        (let ((result (%240-resolve-type entry spec)))
          (log:debug "resolve-type-accessor (240): ~s -> ~s" spec result)
          result)
        (funcall *240-original-resolve-type-accessor* spec))))

;; src/macros.lisp
(defvar *240-original-resolve-handle-element-accessor* (fdefinition '%resolve-handle-element-accessor)
  "Endeavour 240.  def-type's accessor resolution before type functions.")

;; src/macros.lisp
(defun %resolve-handle-element-accessor (spec)
  "Endeavour 206.  SPEC with an accessor element resolved, as in (vector (base T) ...), so that the
   compiler and the metadata both see the real type.
   Endeavour 240: a def-type of a type function call, (def-type wide-t (unsigned-of long)), is resolved
   whole, for the same reason."
  (if (and (consp spec) (first spec) (symbolp (first spec)) (%240-entry (first spec)))
      (resolve-type-accessor spec)
      (funcall *240-original-resolve-handle-element-accessor* spec)))

;; src/environment.lisp
(defvar *240-original-register-function-signature* (fdefinition 'register-function-signature)
  "Endeavour 240.  register-function-signature before the type-function name check.")

;; src/environment.lisp
(defun register-function-signature (form location)
  "Registers the signature of a def-function / def-kernel FORM in the environment.
   Endeavour 240 (D7): a def-function / def-kernel cannot take the name of a type function or constraint
   (errors/17; the other order is checked by %240-define-ct-function)."
  (let ((entry (and (consp form) (symbolp (car form))
                    (member (symbol-name (car form)) '("DEF-FUNCTION" "DEF-KERNEL" "DEF-KERNEL-EXACT") :test #'string-equal)
                    (symbolp (second form))
                    (%240-entry (second form)))))
    (when entry
      (error 'crisp-compiler-error
             :message (format nil "~(~a~) is already defined as ~a" (second form) (%240-kind-name (ct-function-kind entry)))
             :source-location location)))
  (funcall *240-original-register-function-signature* form location))

;; src/analysis/compile-time.lisp
(defun %240-names-type-p (name)
  "Endeavour 240 (D7).  T when the symbol NAME is a type's name: a built-in type, a def-type alias
   (templated or not), a struct or record, an enumeration or a derived type.  (%ct-type-spec-of is no
   test: parse-type-specifier accepts any symbol.)"
  (and (or (%ct-crisp-type name)
           (nth-value 1 (gethash name *crisp-type-aliases*))
           (nth-value 1 (gethash name *crisp-template-aliases*))
           (ignore-errors (lookup-struct-definition name))
           (%ct-enumeration name)
           (nth-value 1 (gethash name *type-derivation-graph*)))
       t))

;; src/analysis/compile-time.lisp
(defun %240-define-ct-function (form)
  "Endeavour 240.  Registers FORM, a (def-type-function name (P ...) body...) or (def-constraint ...),
   after checking its shape (D1) and its name (D7): not a built-in, a generated is-XXXX?, a type, a
   function, nor another definition.  The walk may visit the same form again (in another pass): the
   same form re-registers quietly.  The body is not evaluated until a call."
  (let* ((kind (if (equal (%ct-head form) "DEF-CONSTRAINT") :constraint :type))
         (who (if (eq kind :type) "def-type-function" "def-constraint"))
         (name (second form))
         (params (third form))
         (body (cdddr form)))
    (unless (and name (symbolp name) (not (keywordp name)))
      (%ct-fail "~a: the name must be a symbol, as in (~a name (T) body)" who who))
    (unless (and (listp params)
                 (every (lambda (p) (and p (symbolp p) (not (keywordp p))
                                         (not (cl:char= #\& (cl:char (symbol-name p) 0)))))
                        params))
      (%ct-fail "~a ~(~a~): the parameters must be a list of names, as in (~a name (T) body)" who name who))
    (unless body
      (%ct-fail "~a ~(~a~) has no body" who name))
    (let* ((key (symbol-name name))
           (old (gethash key *240-ct-functions*))
           (target (%ct-generated-predicate-target key)))
      (cl:cond
        ((or (member key *240-built-in-names* :test #'string=)
             (assoc key *238-type-predicates* :test #'string=))
         (%ct-fail "~(~a~) is built in: ~a cannot redefine it" name who))
        ((and (> (length key) 1) (cl:char= #\~ (cl:char key (1- (length key)))))
         (%ct-fail "~(~a~) ends in ~~, which reads a property: ~a cannot use it" name who))
        (target
         (%ct-fail "~(~a~) is the predicate Crisp generates for ~(~a~): ~a cannot redefine it" name target who))
        ((%240-names-type-p name)
         (%ct-fail "~(~a~) names a type: ~a cannot redefine it" name who))
        ((gethash name *function-table*)
         (%ct-fail "~(~a~) is already defined as a function" name))
        ((and old (not (equal (ct-function-form old) form)))
         (%ct-fail "~(~a~) is already defined as ~a" name (%240-kind-name (ct-function-kind old)))))
      (setf (gethash key *240-ct-functions*) (%make-ct-function name kind params body form))
      (log:debug "240: ~a ~(~a~) ~(~a~)~:[~; (again)~]" who name params old)
      name)))

;; src/analysis/compile-time.lisp
(defun %240-call-form-p (spec)
  "Endeavour 240.  T when SPEC is a call of a def-type-function or def-constraint."
  (and (consp spec) (first spec) (symbolp (first spec)) (%240-entry (first spec)) t))

;; src/analysis/compile-time.lisp
(defun %240-mentions-call-p (spec)
  "Endeavour 240.  T when the type SPEC is a type-function call, or a handle whose element is one."
  (or (%240-call-form-p spec)
      (and (consp spec) (consp (cdr spec)) (%240-call-form-p (second spec)))))

;; src/structs.lisp
(defvar *240-original-parse-struct-member-spec* (fdefinition 'parse-struct-member-spec)
  "Endeavour 240.  parse-struct-member-spec before type-function members.")

;; src/structs.lisp
(defun parse-struct-member-spec (spec)
  "Parses a struct member specification.
   Supports (name type) and (name type :c-t [value]).
   Endeavour 240: a member typed by a type function, (n (unsigned-of long)), has it resolved here, so the
   layout, the constructor and the accessors all see the real type."
  (let ((m (funcall *240-original-parse-struct-member-spec* spec)))
    (if (and (consp m) (consp (cdr m)) (%240-mentions-call-p (second m)))
        (let ((resolved (%resolve-handle-element-accessor (second m))))
          (log:debug "240: struct member ~s -> ~s" (second m) resolved)
          (list* (first m) resolved (cddr m)))
        m)))

;; src/analysis/ops.lisp
(defvar *240-original-type-extreme-scalar-info* (fdefinition '%type-extreme-scalar-info)
  "Endeavour 240.  %type-extreme-scalar-info before type-function arguments.")

;; src/analysis/ops.lisp
(defun %type-extreme-scalar-info (expr location)
  "Validate (type-min|type-max|type-infinity T) and return (values T category bits) for T's scalar
   type, where category is :signed-int, :unsigned-int or :float and bits its width.  Refuses, naming
   what the argument must be, when T is missing or not a numeric scalar type.
   Endeavour 240: T may be a type-function call, (type-max (unsigned-of int)); it is resolved first."
  (if (and (= (length expr) 2) (%240-call-form-p (second expr)))
      (funcall *240-original-type-extreme-scalar-info*
               (list (first expr) (resolve-type-accessor (second expr))) location)
      (funcall *240-original-type-extreme-scalar-info* expr location)))

;; src/analysis/structs.lisp
(defvar *240-original-scratch-tensor-canonical-spec* (fdefinition '%scratch-tensor-canonical-spec)
  "Endeavour 240.  %scratch-tensor-canonical-spec before type-function element types.")

;; src/analysis/structs.lisp
(defun %scratch-tensor-canonical-spec (op args)
  "honours :address-space instead of hardcoding :local (see the original).
   Endeavour 240: the element type may be a type-function call, (make-scratch-vector (unsigned-of int)
   ...); it is resolved first, so the scratch's type names the real element."
  (if (and args (%240-call-form-p (first args)))
      (funcall *240-original-scratch-tensor-canonical-spec*
               op (cons (resolve-type-accessor (first args)) (rest args)))
      (funcall *240-original-scratch-tensor-canonical-spec* op args)))

;; src/analysis/compile-time.lisp
(defun %240-pre-register-forms (forms)
  "Endeavour 240.  Registers the def-type-function / def-constraint forms among FORMS (top level, and in a
   progn), in order, ahead of the walk -- for passes that read declared types before the walk reaches the
   definitions (the autodiff pre-registration).  An error is skipped here: the walk registers the same
   form again, in place, and reports it there."
  (dolist (form forms)
    (when (consp form)
      (let ((head (%ct-head form)))
        (cl:cond
          ((member head '("DEF-TYPE-FUNCTION" "DEF-CONSTRAINT") :test #'equal)
           (handler-case (%240-define-ct-function form)
             (error (e) (log:debug "240: pre-registration of ~a skipped: ~a" (second form) e))))
          ((equal head "PROGN") (%240-pre-register-forms (rest form))))))))

;; src/analysis/core.lisp
(defvar *240-original-pre-register-differentiable-fns* (fdefinition '%pre-register-differentiable-fns)
  "Endeavour 240.  %pre-register-differentiable-fns before type functions were registered ahead of it.")

;; src/analysis/core.lisp
(defun %pre-register-differentiable-fns (forms &optional record-info)
  "When *differentiate-p* is T, walk FORMS for def-function forms and pre-register them in
   *differentiable-functions* (see the original).
   Endeavour 240: the type functions and constraints among FORMS are registered first, so a declared
   type spelled by one parses here (else the parse error skipped the function, and its call was 'not
   differentiable')."
  (unless record-info
    (%240-pre-register-forms forms))
  (funcall *240-original-pre-register-differentiable-fns* forms record-info))

;; src/analysis/compile-time.lisp
(defvar *240-provisional* (make-hash-table :test 'equal)
  "Endeavour 240.  Names registered only by %240-pre-register-forms, ahead of the walk.  The walk's own
   registration clears the mark; until then a def-function of the name is not yet a clash (the source
   order decides which definition is refused, errors/11 and 17).")

;; src/analysis/compile-time.lisp
(defun register-238-compile-time-analyzers ()
  "Registers the c-t forms' analyzers (endeavour 238), under both packages' symbols.
   Endeavour 240: also clears the compile's type functions and constraints (once per compile, from
   initialize-compiler), and their provisional marks."
  (funcall *240-original-register-238*)
  (clrhash *240-ct-functions*)
  (clrhash *240-provisional*)
  (setf *240-call-stack* nil))

;; src/analysis/compile-time.lisp
(defun %240-pre-register-forms (forms)
  "Endeavour 240.  Registers the def-type-function / def-constraint forms among FORMS (top level, and in a
   progn), in order, ahead of the walk -- for passes that read declared types before the walk reaches the
   definitions (the autodiff pre-registration).  Such a registration is provisional (*240-provisional*)
   until the walk reaches the form.  A name already registered is left alone; an error is skipped here:
   the walk registers the same form again, in place, and reports it there."
  (dolist (form forms)
    (when (consp form)
      (let ((head (%ct-head form)))
        (cl:cond
          ((member head '("DEF-TYPE-FUNCTION" "DEF-CONSTRAINT") :test #'equal)
           (let ((name (second form)))
             (unless (and name (symbolp name) (%240-entry name))
               (handler-case
                   (progn (%240-define-ct-function form)
                          (setf (gethash (symbol-name name) *240-provisional*) t))
                 (error (e) (log:debug "240: pre-registration of ~a skipped: ~a" name e))))))
          ((equal head "PROGN") (%240-pre-register-forms (rest form))))))))

;; src/analysis/compile-time.lisp
(defvar *240-original-define-ct-function* (fdefinition '%240-define-ct-function)
  "Endeavour 240.  The definer, before the provisional marks.")

;; src/analysis/compile-time.lisp
(defun %240-define-ct-function (form)
  "Endeavour 240.  Registers FORM, a def-type-function or def-constraint (see the checks in the copy this
   wraps), and clears the name's provisional mark: the walk has reached it."
  (prog1 (funcall *240-original-define-ct-function* form)
    (when (and (second form) (symbolp (second form)))
      (remhash (symbol-name (second form)) *240-provisional*))))

;; src/environment.lisp
(defun register-function-signature (form location)
  "Registers the signature of a def-function / def-kernel FORM in the environment.
   Endeavour 240 (D7): a def-function / def-kernel cannot take the name of a type function or constraint
   the walk has already defined (errors/17; the other order is checked by %240-define-ct-function).  A
   provisional registration, ahead of the walk, is not yet a definition."
  (let ((entry (and (consp form) (symbolp (car form))
                    (member (symbol-name (car form)) '("DEF-FUNCTION" "DEF-KERNEL" "DEF-KERNEL-EXACT") :test #'string-equal)
                    (symbolp (second form))
                    (not (gethash (symbol-name (second form)) *240-provisional*))
                    (%240-entry (second form)))))
    (when entry
      (error 'crisp-compiler-error
             :message (format nil "~(~a~) is already defined as ~a" (second form) (%240-kind-name (ct-function-kind entry)))
             :source-location location)))
  (funcall *240-original-register-function-signature* form location))

;; src/analysis/compile-time.lisp
(defun %240-resolve-calls (spec)
  "Endeavour 240 (D8).  SPEC, a type spelled as source, with every type-function call in it replaced by the
   type it names -- for the places that keep a spelling rather than parse it (a templated alias's
   expansion, the name of its specialization, the .metacrisp, the hoist).  A call that cannot be resolved
   here (a template parameter not yet bound) is left as it is; the parse that follows reports it."
  (cl:cond
    ((%240-call-form-p spec)
     (handler-case (resolve-type-accessor spec)
       (crisp-compiler-error (e)
         (log:debug "240: ~s left unresolved here: ~a" spec (error-message e))
         spec)))
    ((consp spec) (mapcar #'%240-resolve-calls spec))
    (t spec)))

;; src/environment.lisp
(defvar *240-original-expand-template-alias-application* (fdefinition '%220-expand-template-alias-application)
  "Endeavour 240.  The templated-alias expansion before type functions.")

;; src/environment.lisp
(defun %220-expand-template-alias-application (spec)
  "Endeavour 220.  The expansion of SPEC, an application of a (templated) def-type such as
   (in-vec float :compact): the alias body with its template parameters replaced by the leading
   arguments, and any further arguments appended (see the original).
   Endeavour 240: with the type-function calls in it resolved, (out-vec (unsigned-of long) :compact) =>
   (vector ulong ...), so the .metacrisp and the hoist see the real type."
  (%240-resolve-calls (funcall *240-original-expand-template-alias-application* spec)))

;; src/metadata.lisp
(defvar *240-original-specialization-name* (fdefinition '%220-specialization-name)
  "Endeavour 240.  The specialization name before type functions.")

;; src/metadata.lisp
(defun %220-specialization-name (spec)
  "Endeavour 220.  The implicit name of the specialization SPEC: the alias name and every argument joined
   by underscores (see the original).
   Endeavour 240: the arguments' type-function calls are resolved first, so (out-vec (unsigned-of long)
   :compact) is named OUT-VEC_ULONG_COMPACT, as the program spelled with ulong names it."
  (funcall *240-original-specialization-name* (%240-resolve-calls spec)))

;; src/analysis/compile-time.lisp
(defvar *240-spellings* (make-hash-table :test 'equal)
  "Endeavour 240 (D8).  Parsed type spec -> the list spelling it was parsed from in ct-eval, e.g.
   TENSOR_FLOAT_1_GLOBAL_COMPACT_LAST -> (vector float :address-space :global :align :compact).  A type
   function's result stands in a type position as its SPELLING, so each place treats it exactly as if it
   were written out (a kernel parameter canonicalizes a spelled handle to a list; parsing gives its
   record name).  Cleared per compile.")

;; src/analysis/compile-time.lisp
(defun %ct-type-spec-of (form)
  "The parsed type specifier FORM spells, or NIL if FORM does not spell a type.
   Endeavour 240 (D3): with ct-eval locals bound (a type function's parameters, a let), a list spelling
   has them substituted first, so (complex T) is built at T.  (D8) A list spelling is remembered in
   *240-spellings*, for the type positions a type function's result reaches."
  (let ((form (if (and (consp form) *ct-locals*) (%240-substitute-locals form) form)))
    (and (or (symbolp form) (consp form))
         (not (keywordp form))
         (handler-case (let ((spec (parse-type-specifier form)))
                         (when (and spec (valid-type-p spec))
                           (when (and (consp form) (not (%240-call-form-p form)))
                             (setf (gethash spec *240-spellings*) form))
                           spec))
           (error () nil)))))

;; src/analysis/compile-time.lisp
(defun %240-resolve-type (entry spec)
  "Endeavour 240.  The type SPEC, a call of ENTRY in a type position, names -- as its spelling (D8): a
   type named by a symbol is that symbol; a list type is the list it was spelled as (*240-spellings*).  A
   constraint there is refused (D5)."
  (when (eq (ct-function-kind entry) :constraint)
    (%ct-fail "~(~a~) is a constraint: it returns true or false, not a type" (ct-function-name entry)))
  (let ((parsed (ct-type-spec (%240-call entry spec))))
    (multiple-value-bind (spelling found) (gethash parsed *240-spellings*)
      (if found spelling parsed))))

;; src/types/hierarchy.lisp
(defun resolve-type-accessor (spec)
  "The type named by the accessor form SPEC.  The one registry a future def-type-function would fill.
   Endeavour 206: a microfloat block answers (accum T), (base T) and (scale T) from its own definition.
   Only a block has a scale.
   Endeavour 240: a def-type-function call is evaluated (its arguments must be known at compile time)
   and stands as the spelling of its result (%240-resolve-type)."
  (let ((entry (and (consp spec) (first spec) (symbolp (first spec)) (%240-entry (first spec)))))
    (if entry
        (let ((result (%240-resolve-type entry spec)))
          (log:debug "resolve-type-accessor (240): ~s -> ~s" spec result)
          result)
        (funcall *240-original-resolve-type-accessor* spec))))

;; src/analysis/compile-time.lisp
(defun %240-resolve-calls (spec)
  "Endeavour 240 (D8).  SPEC, a type spelled as source, with every type-function call in it replaced by the
   spelling of the type it names, at any depth -- for the places that keep a spelling rather than parse
   it (a templated alias's expansion, its specialization's name, a kernel's declared signature).  A call
   that cannot be resolved here (a template parameter not yet bound) is left as it is; the parse that
   follows reports it."
  (cl:cond
    ((%240-call-form-p spec)
     (handler-case (%240-resolve-calls (resolve-type-accessor spec))
       (crisp-compiler-error (e)
         (log:debug "240: ~s left unresolved here: ~a" spec (error-message e))
         spec)))
    ((consp spec) (mapcar #'%240-resolve-calls spec))
    (t spec)))

;; src/environment.lisp
(defvar *240-original-parse-type-specifier* (fdefinition 'parse-type-specifier)
  "Endeavour 240.  parse-type-specifier before type-function calls.")

;; src/environment.lisp
(defun parse-type-specifier (spec)
  "Parses a single type specifier (see the original, src/environment.lisp).
   Endeavour 240: a type-function call parses as the spelling of its result."
  (if (%240-call-form-p spec)
      (parse-type-specifier (resolve-type-accessor spec))
      (funcall *240-original-parse-type-specifier* spec)))

;; src/types/validation.lisp
(defvar *240-original-canonicalize-type-specifier* (fdefinition 'canonicalize-type-specifier)
  "Endeavour 240.  canonicalize-type-specifier before type-function calls.")

;; src/types/validation.lisp
(defun canonicalize-type-specifier (spec)
  "Endeavour 206: a handle's element type may be an accessor, as in (vector (accum T) ...).
   Endeavour 240: a type-function call canonicalizes as the spelling of its result, so a handle from a
   type function is the same canonical list a spelled handle is."
  (if (%240-call-form-p spec)
      (canonicalize-type-specifier (resolve-type-accessor spec))
      (funcall *240-original-canonicalize-type-specifier* spec)))

;; src/macros.lisp
(defvar *240-original-parse-kernel-signature* (fdefinition 'parse-kernel-signature)
  "Endeavour 240.  parse-kernel-signature before type-function calls.")

;; src/macros.lisp
(defun parse-kernel-signature (name params body)
  "Parses and validates a def-kernel's signature (see the original, src/macros.lisp).
   Endeavour 240 (D8): the type-function calls in the kernel's leading declare forms are resolved to
   their spellings first, so the exploded parameters, the declared signature (.metacrisp) and the hoist
   see the kernel as if it were spelled out."
  (funcall *240-original-parse-kernel-signature* name params
           (let ((leading t))
             (mapcar (lambda (f)
                       (if (and leading (consp f) (eq (car f) 'declare))
                           (%240-resolve-calls f)
                           (progn (setf leading nil) f)))
                     body))))

;; src/analysis/compile-time.lisp
(defun register-238-compile-time-analyzers ()
  "Registers the c-t forms' analyzers (endeavour 238), under both packages' symbols.
   Endeavour 240: also clears the compile's type functions and constraints (once per compile, from
   initialize-compiler), their provisional marks and the remembered spellings."
  (funcall *240-original-register-238*)
  (clrhash *240-ct-functions*)
  (clrhash *240-provisional*)
  (clrhash *240-spellings*)
  (setf *240-call-stack* nil))

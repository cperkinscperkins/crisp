;;;; HOT-PATCH OVERLAY for CRISP.COMPILER
;;;;
;;;; INSTRUCTIONS:
;;;; 1. APPEND new/fixed function definitions to the end of this file.
;;;; 2. Add a comment naming the original file (e.g. ;; src/compiler.lisp).
;;;; 3. Do not modify the original file in src/ until cleanup time.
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


;;;; ----------------------------------------------------------------------
;;;; Endeavour 234, step 0 -- BUG 171: Lisp punctuation in a function name crashed llc on PTX.
;;;; One spelling rule for every LLVM function name, in place of four hand-copied
;;;; (substitute #\_ #\~ (substitute #\_ #\- (string-downcase ..))).  See tests/spec/234-sort/sort.md.
;;;; ----------------------------------------------------------------------

;; src/mangling.lisp (new, next to mangle-type-spec)
(defun %171-llvm-symbol-name (name)
  "BUG 171 (endeavour 234).  The LLVM symbol for the Crisp function spelled NAME (a string, already
   carrying its mangled parameter types): lower-cased, - and ~ become _ (as before 234), and every other
   character outside [a-z0-9_$] becomes _X followed by its char code in UPPER-case hex (! -> _X21,
   ? -> _X3F, * -> _X2A, % -> _X25).  PTX identifiers allow only [A-Za-z0-9_$]: llc died on is-even?
   or reset! with 'Symbol name with unsupported characters'.  The escape is upper-case and everything
   else is lower-cased, so it cannot collide with a user's name: is-even? and is-even stay distinct.
   Names with no punctuation are unchanged, so existing modules are byte-identical."
  (let ((s (substitute #\_ #\~ (substitute #\_ #\- (string-downcase name)))))
    (if (every (lambda (c) (or (char<= #\a c #\z) (char<= #\0 c #\9) (char= c #\_) (char= c #\$))) s)
        s
        (with-output-to-string (out)
          (loop for c across s
                do (if (or (char<= #\a c #\z) (char<= #\0 c #\9) (char= c #\_) (char= c #\$))
                       (write-char c out)
                       (format out "_X~:@(~2,'0x~)" (char-code c))))))))

;; src/codegen.lisp (new, before %kernel-llvm-name)
(defun %171-check-kernel-name (name)
  "BUG 171 (endeavour 234).  A KERNEL's name is host-visible -- the .metacrisp, both hoisters, the C API
   and crisp_gpu look the entry point up by it -- so it is not escaped like a function's: a kernel name
   with punctuation other than - and ~ is refused, naming it, on every target."
  (let ((s (symbol-name name)))
    (unless (every (lambda (c) (or (alphanumericp c) (member c '(#\- #\~ #\_)))) s)
      (error 'crisp-compiler-error
             :message (format nil "Kernel name ~(~a~) has the character ~s, which a kernel name cannot have: the host looks kernels up by name.  Use letters, digits, - and _ (a def-function or def-grid-function may use any Lisp name)."
                              s (find-if-not (lambda (c) (or (alphanumericp c) (member c '(#\- #\~ #\_)))) s))))))

;; src/codegen.lisp
(defun %kernel-llvm-name (semantic-function)
  "Endeavour 192.  The LLVM function name generate-function-prototype gives an ENTRY POINT."
  (%171-llvm-symbol-name (symbol-name (semantic-function-name semantic-function))))

;; src/codegen.lisp
(defun generate-function-prototype (semantic-function module di-builder di-compile-unit location-map)
  "Generates the LLVM function prototype and debug info.
   For PTX entry points, threads IS-ENTRY-POINT and FN-NAME into
   CREATE-LLVM-FUNCTION-TYPE so shared/local pointer params get demoted
   to i64 at the kernel boundary, and the post-demotion verifier can
   error with the kernel name (see header comment).
   Endeavour 193: a non-entry function that may die gets the trailing die-flag parameter."
  (let* ((return-types (semantic-function-return-type semantic-function))
         (crisp-return-type (first return-types))
         (base-name (semantic-function-name semantic-function))
         (is-entry-point (semantic-function-is-entry-point semantic-function))

         (mangled-name (if is-entry-point
                           (string-downcase (symbol-name base-name))
                           (let ((param-type-specs (mapcar #'semantic-param-type (semantic-function-param-list semantic-function))))
                             (format nil "~a~{_~a~}" base-name (mapcar #'mangle-type-spec param-type-specs)))))

         (fn-name (progn
                    (when is-entry-point (%171-check-kernel-name base-name))
                    (%171-llvm-symbol-name mangled-name)))
         (fn-loc (semantic-function-source-location semantic-function))
         (param-nodes (semantic-function-param-list semantic-function))
         (fn-type (create-llvm-function-type module return-types param-nodes is-entry-point fn-name)))

    (when (and (not is-entry-point) (%193-may-die-p base-name))
      (log:info "193: ~a may die -- adding the die-flag parameter" fn-name)
      (setf fn-type (%193-append-flag-param fn-type)))

    (log:info "llvm-add-function: ~a Module: ~a" fn-name module)

    (setf *cached-int32-type* (llvm-int32-type))
    (setf *cached-int64-type* (llvm-int64-type))
    (log:debug "Cached INT32 (Global): ~a" *cached-int32-type*)

    ;; BUG 201 (endeavour 224): a struct / record return on PTX is GENERATED.  It used to return early
    ;; here ("unsupported", 2026-01-17) while the call was still emitted -- the module declared the
    ;; function and never defined it, and ptxas refused it (unresolved extern).  LLVM 21 NVPTX
    ;; returns an aggregate through .param retval (checked with ptxas, sm_90a).
    (when (eq *target-backend* :ptx)
          (let ((type-obj (gethash crisp-return-type *crisp-types*)))
            (when (and type-obj (member (crisp-type-category type-obj) '(:struct :record)))
                  (log:debug "201: ~a returns a ~(~a~) on PTX -- generated" fn-name (crisp-type-category type-obj)))))

    (let ((existing (llvm-get-named-function module fn-name)))
      (if (and existing (not (cffi:null-pointer-p existing)))
          (%check-existing-function existing fn-name di-builder di-compile-unit
                                    (llvm-add-function module fn-name fn-type)
                                    crisp-return-type param-nodes location-map fn-loc module fn-type)
          (%create-new-function fn-name fn-type module di-builder di-compile-unit
                                crisp-return-type param-nodes location-map fn-loc)))))

;; src/codegen.lisp
(defmethod generate-node-ir ((node semantic-call) builder module var-env di-builder di-scope location-map)
  "Generates IR for a function call.

   Endeavor 122 (FFI): a call to a function registered in *foreign-functions*
   uses its verbatim C name (no Crisp type-mangling), and its external
   declaration is given the target's device calling convention (SPIR_FUNC=75 on
   SPV; default on PTX) so the call instruction (which copies the callee's CC)
   matches the definition merged in from the linked .bc."
  ;; Endeavour 193: die (exit/unwind + the die record) and the log message.
  (when (eq (semantic-call-name node) 'die)
        (return-from generate-node-ir
          (%193-emit-die builder module (semantic-call-source-location node)
                         node var-env di-builder di-scope location-map)))
  (when (eq (semantic-call-name node) '%193-log-message)
        (return-from generate-node-ir
          (%193-emit-log-message node builder module var-env di-builder di-scope location-map)))

  (let* ((sig (semantic-call-signature node))
         (return-type-names (function-signature-return-types sig))
         (param-types (mapcar #'parameter-def-type (function-signature-parameters sig))))

    (multiple-value-bind (llvm-fn-type param-count)
        (%build-llvm-function-type module return-type-names param-types)

      (let* ((foreign-c-name (gethash (semantic-call-name node) *foreign-functions*))
             (callee-name
              (if foreign-c-name
                  foreign-c-name
                  (let ((mangled-name (format nil "~a~{_~a~}" (semantic-call-name node)
                                        (mapcar #'mangle-type-spec param-types))))
                    (%171-llvm-symbol-name mangled-name)))))

        ;; Foreign: pre-declare with the device calling convention so the call's
        ;; propagated CC matches the linked definition.
        (when foreign-c-name
          (let ((f (llvm-get-named-function module callee-name)))
            (when (cffi:null-pointer-p f)
              (setf f (llvm-add-function module callee-name llvm-fn-type)))
            (when (eq *target-backend* :spirv)
              (llvm-set-function-call-conv f 75))))

        (%build-function-call builder module var-env di-builder di-scope location-map node sig
                              callee-name llvm-fn-type param-types param-count return-type-names)))))

;; src/environment.lisp
(defun %lazy-variant-llvm-name (variant-name param-types)
  "The LLVM function name generate-function-prototype (codegen.lisp) gives a non-entry function
   named VARIANT-NAME with PARAM-TYPES: lower-cased, types appended with mangle-type-spec, and
   - and ~ replaced by _.  Kept in step with that function by hand -- if the two ever disagree, the
   memo below simply misses and the variant is generated again, which then collides loudly."
  (%171-llvm-symbol-name (format nil "~a~{_~a~}" variant-name
                                 (mapcar #'mangle-type-spec param-types))))

;;;; ----------------------------------------------------------------------
;;;; Endeavour 234, step 1 -- BUG 168 (templated half): with-template-type silently DROPPED a
;;;; def-grid-function (its cond had no case for it, and no fallback), so a templated grid function
;;;; never existed ("Unsupported form").  The sort prelude is made of templated grid functions.
;;;; A MACRO: written here as a wrapper around the src macro so it is live for every form evaluated
;;;; after load (the prelude, user files, compiler.lisp's own (eval '(with-template-type ...))).
;;;; AT FOLD: patch it INTO with-template-type in src/templates.lisp (a Case for def-grid-function, and
;;;; the error as the cond's fallback) -- see tests/spec/234-sort/sort.md.
;;;; ----------------------------------------------------------------------

;; src/templates.lisp (new)
(defun %168-head-name (form)
  "The upper-case name of FORM's head symbol, or NIL when FORM is not a list headed by a symbol."
  (and (consp form) (symbolp (car form)) (symbol-name (car form))))

;; src/templates.lisp (new)
(defparameter *168-templatable-heads*
  '("DEF-FUNCTION" "DEF-GRID-FUNCTION" "DEF-KERNEL" "DEF-KERNEL-EXACT" "DEF-STRUCT" "DEF-RECORD" "DEF-TYPE")
  "BUG 168.  The forms with-template-type can template.  Anything else in its body was silently dropped
   before endeavour 234; now it is an error naming the form.")

;; src/templates.lisp (new)
(defun %168-grid-function-as-def-function (form)
  "BUG 168.  (def-grid-function NAME PARAMS decls... body...) as the def-function it expands to --
   the same shape def-grid-function's own macro produces (src/macros.lisp): the declarations, then
   (declare (grid-function)), the body, and a trailing (return).  As a def-function, with-template-type
   registers it as a template, and a call from a kernel instantiates it lazily like any templated
   function."
  (destructuring-bind (head name params &rest body) form
    (declare (ignore head))
    (let* ((decls (loop for f in body while (and (consp f) (eq (car f) 'declare)) collect f))
           (forms (nthcdr (length decls) body)))
      `(def-function ,name ,params ,@decls (declare (grid-function)) ,@forms (return)))))

;; src/templates.lisp (wrapper; at fold, merge into with-template-type)
;; EVAL-WHEN: the defmacro below takes effect at COMPILE time, so a plain defvar (load time) would
;; capture the wrapper itself and recurse forever.
(eval-when (:compile-toplevel :load-toplevel :execute)
  (defvar *168-original-with-template-type* (macro-function 'with-template-type)
    "BUG 168.  The src definition of with-template-type, captured once, before the wrapper replaces it."))

;; src/templates.lisp
(defmacro with-template-type (params &body body &environment env)
  "Defines templates for the enclosed forms.  BUG 168 (endeavour 234): a def-grid-function is templated
   as the def-function it expands to, and marked a grid function; a form with-template-type cannot
   template is an error naming it (it used to vanish without a word)."
  (let* ((declare-form (when (and (consp (first body)) (eq (car (first body)) 'declare)) (first body)))
         (real-body (if declare-form (rest body) body))
         (grid-names '())
         (new-body
           (loop for form in real-body
                 for head = (%168-head-name form)
                 collect (cond
                           ((null head)
                            (error 'crisp-compiler-error
                                   :message (format nil "with-template-type cannot template ~s: its body holds definitions (~{~(~a~)~^, ~})." form *168-templatable-heads*)))
                           ((string= head "DEF-GRID-FUNCTION")
                            (log:debug "168: templating grid function ~a" (second form))
                            (push (second form) grid-names)
                            (%168-grid-function-as-def-function form))
                           ((member head *168-templatable-heads* :test #'string=) form)
                           (t
                            (error 'crisp-compiler-error
                                   :message (format nil "with-template-type cannot template a ~(~a~) form (~(~a~)).  It templates ~{~(~a~)~^, ~}."
                                                    head (if (consp (cdr form)) (second form) "") *168-templatable-heads*)))))))
    `(progn
       ,@(loop for name in (reverse grid-names)
               collect `(eval-when (:compile-toplevel :load-toplevel :execute)
                          (setf (gethash ',name *grid-functions*) t)))
       ,(funcall *168-original-with-template-type*
                 `(with-template-type ,params ,@(when declare-form (list declare-form)) ,@new-body)
                 env))))

;;;; ----------------------------------------------------------------------
;;;; Endeavour 234, step 1b -- a template can INFER T from a (vector T :address-space A :align L)
;;;; argument.  The signature was matched in its written form against the argument's canonical
;;;; (tensor ELEM 1 A L :last); that failed, and ensure-template-instantiation's fallback then used the
;;;; argument types AS the type parameters (T = the whole tensor type), which died in validation
;;;; ("Template argument mismatch for N ... got 1 (SYMBOL)").  The sort prelude takes such vectors.
;;;; ----------------------------------------------------------------------

;; src/templates.lisp  (at fold: rename to %canonical-template-sig; its two callers are match-template-arg)
(defun %soa-canonical-template-sig (sig)
  "Endeavour 222: a template signature type (soa-vector S :address-space A :align L) in its
   canonical positional form (soa-vector S A L) -- the shape an unmangled soa-vector argument type
   has, so match-template-arg can infer S.
   Endeavour 234: likewise a (vector T ...), (matrix T ...) or (tensor T N ...) written WITH keyword
   properties is matched in its canonical (tensor T RANK ADDR ALIGN LAYOUT) form -- the form a storage
   handle argument's type has -- so T is inferred from a shared or global vector.  The bare (vector T)
   is left alone: its canonical form has NIL slots that no concrete argument matches (it is used with an
   explicit gen-).  Any other SIG is returned unchanged."
  (cond
    ((and (consp sig) (symbolp (first sig))
          (string-equal (symbol-name (first sig)) "SOA-VECTOR")
          (some #'keywordp (cddr sig)))
     (let ((canon (ignore-errors (%expand-soa-vector-type-specifier (second sig) (cddr sig) sig))))
       (if canon
           (progn (log:debug "222: template signature ~s matched as ~s" sig canon) canon)
           sig)))
    ((and (consp sig) (symbolp (first sig))
          (member (symbol-name (first sig)) '("VECTOR" "MATRIX" "TENSOR") :test #'string-equal)
          (some #'keywordp (cddr sig)))
     (let ((canon (ignore-errors (canonicalize-type-specifier sig))))
       (if (and canon (consp canon))
           (progn (log:debug "234: template signature ~s matched as ~s" sig canon) canon)
           sig)))
    (t sig)))

;;;; ----------------------------------------------------------------------
;;;; Endeavour 234, step 1c -- SCRATCH INSIDE A TEMPLATED FUNCTION.  Pass 1 scans only the module's own
;;;; def-functions, so a template's body was never scanned: a make-scratch-* or an implicit-scratch form
;;;; (scan-workgroup, reduce-workgroup ...) in it registered no implicit argument, and Pass 2 died with
;;;; "Missing implicit argument V-LOCAL-SCRATCH_FROM_<fn>_<n>".  The sort prelude's templated grid
;;;; functions hold both.  The fix mirrors endeavour 176's generic-function ranges:
;;;;   Pass 1  after the module walk, every template REACHABLE from the call graph has its body scanned
;;;;           under its own name (fixed point: templates calling templates), and the scratch counter's
;;;;           range is recorded per TEMPLATE (two templates may share a name -- sort-workgroup!).
;;;;   Pass 2  instantiate-template tags the forms it makes with their template; compiling a tagged
;;;;           form rebinds the counter to the template's recorded start, so EVERY instantiation (uint,
;;;;           float ...) rebuilds the names Pass 1 registered.  The rebinding is dynamic, so the
;;;;           caller's counter -- and with it every module function's names -- is untouched.
;;;; LIMIT: scratch whose TYPE names a template parameter (make-scratch-vector T ..) is registered with T
;;;; unresolved; the variants share one buffer per name.  Not needed by the prelude; not handled.
;;;; ----------------------------------------------------------------------

;; src/analysis/core.lisp (new)
(defvar *234-template-scratch-range* (make-hash-table :test 'eq)
  "Endeavour 234.  TEMPLATE-DATA -> (START . COUNT): the scratch counter before Pass 1 scanned that
   template's body, and how far the scan advanced it.  Cleared per module by %234-scan-reachable-templates.")

;; src/templates.lisp (new)
(defvar *234-form-template* (make-hash-table :test 'eq :weakness :key)
  "Endeavour 234.  An instantiated top-level form (the fresh cons instantiate-template made) -> the
   TEMPLATE-DATA it came from, so Pass 2 can replay that template's scratch counter range.  Weak, and
   never cleared (see the clrhash-of-a-weak-table note in MEMORY: SBCL 2.5.11 corrupts it).")

;; src/analysis/core.lisp (new)
(defun %234-callable-template-body-p (body)
  "T when template BODY is a (def-function NAME PARAMS ...) -- a callable template whose body Pass 1 can
   scan (def-grid-function bodies are def-functions too, BUG 168)."
  (and (consp body) (symbolp (first body)) (string-equal (symbol-name (first body)) "DEF-FUNCTION")))

;; src/analysis/core.lisp (new)
(defun %234-scan-reachable-templates ()
  "Endeavour 234, Pass 1.  Scans the body of every callable template reachable from *call-graph* (a
   callee that is a template, not a module function), records its callees under its name in *call-graph*,
   marks it an originator when its body allocates scratch, and records its scratch counter range in
   *234-template-scratch-range*.  Repeats until no new template is reached, so templates calling templates
   are followed.  Runs after walk-code-forms, so every module function's range comes first and the module's
   own names are unchanged."
  (clrhash *234-template-scratch-range*)
  (let ((scanned (make-hash-table :test 'eq))
        (changed t))
    (loop while changed
          do (setf changed nil)
             (let ((reached '()))
               (maphash (lambda (caller callees) (declare (ignore caller))
                          (dolist (c callees) (pushnew c reached)))
                        *call-graph*)
               (dolist (name (sort reached #'string< :key #'symbol-name))   ; deterministic order
                 (when (and (symbolp name)
                            (not (gethash name scanned))
                            (not (gethash name *call-graph*))
                            (gethash name *template-registry*))
                   (setf (gethash name scanned) t
                         changed t)
                   (let ((all-callees '())
                         (originator nil))
                     (dolist (tmpl (reverse (gethash name *template-registry*)))
                       (let ((body (template-data-body tmpl)))
                         (when (%234-callable-template-body-p body)
                           (let ((*compiler-context* (make-compiler-context))
                                 (before *scratch-cell-counter*))
                             (setf (compiler-context-scanning-function-name *compiler-context*) name)
                             (multiple-value-bind (is-originator callees)
                                 (shallow-analyze-body (cdddr body))
                               (setf all-callees (union all-callees callees))
                               (when is-originator (setf originator t))
                               (setf (gethash tmpl *234-template-scratch-range*)
                                     (cons before (- *scratch-cell-counter* before)))
                               (log:debug "234: Pass 1 scanned template ~a: scratch ~d..~d, callees ~s"
                                          name before *scratch-cell-counter* callees))))))
                     (when (or originator (gethash name *implicit-arg-map*))
                       (setf (gethash name *originator-functions*) t))
                     (setf (gethash name *call-graph*) all-callees)))))))
  (log:info "234: Pass 1 template scan: ~d template(s) with a scratch range"
            (hash-table-count *234-template-scratch-range*)))

;; src/analysis/core.lisp (wrapper; at fold, call %234-scan-reachable-templates from analyze-signatures-pass
;; right after its Step 3 call of %pre-register-hof-templates, and drop the wrapper)
(defvar *234-original-pre-register-hof-templates* (fdefinition '%pre-register-hof-templates))

;; src/analysis/core.lisp
(defun %pre-register-hof-templates ()
  "When *differentiate-p* is T, scan *template-registry* for def-function templates that use (funcall
   <param> ...) in their body, indicating a HOF parameter, and pre-register them.  Endeavour 234: then
   (always) scan the reachable templates' bodies for Pass 1 -- %234-scan-reachable-templates."
  (funcall *234-original-pre-register-hof-templates*)
  (%234-scan-reachable-templates))

;; src/templates.lisp (wrapper; at fold, tag inside instantiate-template)
(defvar *234-original-instantiate-template* (fdefinition 'instantiate-template))

;; src/templates.lisp
(defun instantiate-template (name-or-tmpl concrete-types &optional override-name)
  "Generates the specialized code for a template (the src definition: *234-original-instantiate-template*).
   Endeavour 234: each top-level form of the result is tagged with its TEMPLATE-DATA in *234-form-template*,
   so Pass 2 can replay the template's scratch counter range when it compiles the form."
  (let ((code (funcall *234-original-instantiate-template* name-or-tmpl concrete-types override-name))
        (tmpl (if (template-data-p name-or-tmpl)
                  name-or-tmpl
                  (let ((ts (gethash name-or-tmpl *template-registry*)))
                    (and ts (null (cdr ts)) (first ts))))))
    (when (and tmpl (consp code))
      (dolist (form (if (eq (car code) 'progn) (cdr code) (list code)))
        (when (consp form)
          (setf (gethash form *234-form-template*) tmpl))))
    code))

;; src/analysis/core.lisp (wrapper; at fold, rebind inside compile-toplevel-form)
(defvar *234-original-compile-toplevel-form* (fdefinition 'compile-toplevel-form))

;; src/analysis/core.lisp
(defun compile-toplevel-form (form location module builder di-builder di-compile-unit location-map)
  "Compiles one top-level form (the src definition: *234-original-compile-toplevel-form*).  Endeavour 234:
   a form instantiated from a template whose body Pass 1 scanned is compiled with *scratch-cell-counter*
   rebound to that template's recorded start, so its scratch rebuilds the implicit names Pass 1
   registered -- for every instantiation alike, and without moving the caller's counter."
  (let* ((tmpl (and (consp form) (gethash form *234-form-template*)))
         (range (and tmpl (gethash tmpl *234-template-scratch-range*))))
    (if range
        (let ((*scratch-cell-counter* (car range)))
          (log:debug "234: Pass 2 compiles ~a with the scratch counter at ~d" (second form) (car range))
          (funcall *234-original-compile-toplevel-form* form location module builder di-builder di-compile-unit location-map))
        (funcall *234-original-compile-toplevel-form* form location module builder di-builder di-compile-unit location-map))))

;;;; ----------------------------------------------------------------------
;;;; Endeavour 234, step 2 -- the sort prelude (src/prelude/sort.crisp): sort-workgroup! (radix for
;;;; uint / int / float keys, bitonic for a comparison function) and its building blocks, all templates.
;;;; ----------------------------------------------------------------------

;; src/compiler.lisp (new, after *225-fft-prelude-forms*)
(defparameter *234-sort-prelude-forms* (%224-read-prelude "src/prelude/sort.crisp")
  "Endeavour 234: the forms of src/prelude/sort.crisp (sort-workgroup! and its building blocks), read at
   load time.  Every one is a template, so a kernel that does not sort is unchanged.")

;; src/compiler.lisp (wrapper; at fold: evaluate *234-sort-prelude-forms* inside
;; %224-register-builtin-complex, after the FFT forms, and drop the wrapper)
(defvar *234-original-register-builtin-complex* (fdefinition '%224-register-builtin-complex))

;; src/compiler.lisp
(defun %224-register-builtin-complex ()
  "Endeavour 224: registers the built-in complex numbers and (225) the FFT building blocks -- the src
   definition, *234-original-register-builtin-complex*.  Endeavour 234: then the sort prelude,
   *234-sort-prelude-forms* -- templates too.  Redefinition warnings (each initialize-compiler redefines
   the GEN- / -TYPE helper macros) are muffled, as for complex."
  (funcall *234-original-register-builtin-complex*)
  (let ((*package* (find-package :crisp-language)))
    (handler-bind ((warning #'muffle-warning))
      (dolist (form *234-sort-prelude-forms*)
        (eval form))))
  (log:debug "234: sort prelude registered (~d forms)" (length *234-sort-prelude-forms*)))

;;;; Endeavour 234, step 3 -- a function taking a FUNCTION parameter beside an inline storage-handle spec,
;;;; e.g. #'((vector float :address-space :local :align :compact) #'(float float => bool) => uint), had
;;;; no callable overload: such a function becomes an implicit template (detect-and-register-implicit-
;;;; template), whose signature holds the PARSED parameter type -- the mangled symbol
;;;; TENSOR_FLOAT_1_LOCAL_COMPACT_LAST -- which no (TENSOR FLOAT 1 :LOCAL ...) argument matched.  With a
;;;; def-type alias (sf) it worked, through the alias path.  (Pre-existing; the bitonic sort's
;;;; sort-bitonic has exactly this signature once instantiated.)  This copy supersedes the one above.

;; src/templates.lisp  (at fold: rename to %canonical-template-sig)
(defun %soa-canonical-template-sig (sig)
  "Endeavour 222: a template signature type (soa-vector S :address-space A :align L) in its
   canonical positional form (soa-vector S A L) -- the shape an unmangled soa-vector argument type
   has, so match-template-arg can infer S.
   Endeavour 234: likewise a (vector T ...), (matrix T ...) or (tensor T N ...) written WITH keyword
   properties is matched in its canonical (tensor T RANK ADDR ALIGN LAYOUT) form -- the form a storage
   handle argument's type has -- so T is inferred from a shared or global vector.  The bare (vector T)
   is left alone: its canonical form has NIL slots that no concrete argument matches (it is used with an
   explicit gen-).  And a MANGLED storage-handle symbol (TENSOR_FLOAT_1_LOCAL_COMPACT_LAST -- what an
   implicit template's signature holds for an inline spec) is matched as its unmangled list.  Any other
   SIG is returned unchanged."
  (cond
    ((and (consp sig) (symbolp (first sig))
          (string-equal (symbol-name (first sig)) "SOA-VECTOR")
          (some #'keywordp (cddr sig)))
     (let ((canon (ignore-errors (%expand-soa-vector-type-specifier (second sig) (cddr sig) sig))))
       (if canon
           (progn (log:debug "222: template signature ~s matched as ~s" sig canon) canon)
           sig)))
    ((and (consp sig) (symbolp (first sig))
          (member (symbol-name (first sig)) '("VECTOR" "MATRIX" "TENSOR") :test #'string-equal)
          (some #'keywordp (cddr sig)))
     (let ((canon (ignore-errors (canonicalize-type-specifier sig))))
       (if (and canon (consp canon))
           (progn (log:debug "234: template signature ~s matched as ~s" sig canon) canon)
           sig)))
    ((and (symbolp sig) sig (not (keywordp sig))
          (let ((n (symbol-name sig))) (and (> (length n) 7) (string-equal "TENSOR_" n :end2 7))))
     (let ((unmangled (ignore-errors (unmangle-template-struct-name sig))))
       (if (and (consp unmangled) (symbolp (first unmangled))
                (string-equal (symbol-name (first unmangled)) "TENSOR"))
           (progn (log:debug "234: mangled template signature ~s matched as ~s" sig unmangled) unmangled)
           sig)))
    (t sig)))

;;;; Endeavour 234, step 3 -- an implicit template (a function with a function parameter) dropped every
;;;; declaration but its signature, (grid-function) included: "SYNC-WORKGROUP is only valid inside a kernel".

;; src/environment.lisp
(defun detect-and-register-implicit-template (name explicit-env return-type params body declarations)
  "Detects if a function is an implicit template (e.g. has function-type args
   or incomplete-type parameters), and if so registers it as a template and
   returns T.  Otherwise returns NIL.

   A type is treated as incomplete only if incomplete-type-p says so AND the
   type is NOT a mangled/instantiated concrete struct (i.e. its name contains
   an underscore AND has a registered struct definition).  Bare base names such
   as PANTS and SHIRT have no underscore and remain eligible as implicit
   template parameters even though they are in *crisp-structs*.

   Endeavour 234: the registered def-function keeps the function's other DECLARATIONS (it used to keep
   only the new signature), so a grid function with a function parameter -- the bitonic sort -- is still
   a grid function when it is instantiated."
  (when (or (find 'crisp-system-generated body
                  :key (lambda (x) (if (listp x) (car x) x)) :test #'eq)
            (find 'crisp-system-generated declarations
                  :key (lambda (x) (if (listp x) (car x) x)) :test #'eq))
        (return-from detect-and-register-implicit-template nil))

  (let ((implicit-args
          (loop for p in explicit-env
                for pname = (parameter-def-name p)
                for ptype = (parameter-def-type p)
                  when (or (and (listp ptype) (eq (first ptype) :function-type))
                           ;; Only exclude as complete if it is a MANGLED concrete type.
                           ;; Mangled instantiated types (FAKE-CELL_INT, SHIRT_INT_...) have '_'
                           ;; in their name.  Bare template/base names (PANTS, SHIRT) do not,
                           ;; so they remain incomplete and eligible as implicit template params.
                           (and (incomplete-type-p ptype)
                                (not (and (symbolp ptype)
                                          (find #\_ (symbol-name ptype))
                                          (find-struct-definition-by-name ptype)))))
                collect p)))
    (when implicit-args
          (log:info "Detected implicit template candidates in function ~a: ~a" name implicit-args)
          ;; REMOVE from function table because register-function-signature already put it there!
          (remhash name *function-table*)

          ;; Convert to template
          (let* ((template-params
                   (loop for i from 0 repeat (length implicit-args)
                         collect (intern (format nil "<IMPLICIT-F-~a>" i))))
                 (subst-map
                   (loop for p in implicit-args
                         for tparam in template-params
                         collect (cons (parameter-def-name p) tparam)))
                 ;; Reconstruct environment with template params substituted in
                 (new-env
                   (loop for p in explicit-env
                         collect (let ((match (assoc (parameter-def-name p) subst-map)))
                                   (if match
                                       (make-parameter-def
                                        :name (parameter-def-name p)
                                        :type (cdr match)
                                        :kind (parameter-def-kind p)
                                        :is-optional (parameter-def-is-optional p)
                                        :is-key (parameter-def-is-key p)
                                        :default-value (parameter-def-default-value p)
                                        :source-location (parameter-def-source-location p))
                                       p))))
                 ;; Construct signature for inference
                 (signature-list
                   (append (mapcar #'parameter-def-type new-env) '(=>) return-type))
                 ;; Reconstruct the def-function form for the template registry
                 (new-def-form
                   `(def-function ,name ,params
                      (declare (function ,signature-list)
                               ;; 234: keep every OTHER declaration -- (grid-function) above all, or
                               ;; an instantiated grid function loses its dispatch context
                               ,@(remove-if (lambda (d) (and (consp d) (eq (car d) 'function)))
                                            declarations))
                      ,@body)))

            (log:info "Registering implicit template ~a with params ~a" name template-params)
            (register-template name template-params nil new-def-form signature-list)
            t))))


;;;; Endeavour 234, step 4 -- the template scratch ranges survived only the LAST analyze-signatures-pass;
;;;; under --differentiate there are several per module.  This copy supersedes the one above.

;; src/analysis/core.lisp (new)
(defun %234-scan-reachable-templates ()
  "Endeavour 234, Pass 1.  Scans the body of every callable template reachable from *call-graph* (a
   callee that is a template, not a module function), records its callees under its name in *call-graph*,
   marks it an originator when its body allocates scratch, and records its scratch counter range in
   *234-template-scratch-range*.  Repeats until no new template is reached, so templates calling templates
   are followed.  Runs after walk-code-forms, so every module function's range comes first and the module's
   own names are unchanged.
   NOT cleared per call: under --differentiate analyze-signatures-pass runs SEVERAL times for one module,
   and the later runs reach no new template -- clearing lost the ranges the first run recorded ("Missing
   implicit argument ..._1").  A range is overwritten when its template is scanned again; a template the
   call graph does not reach is never instantiated, so an old entry is never read."
  (let ((scanned (make-hash-table :test 'eq))
        (changed t))
    (loop while changed
          do (setf changed nil)
             (let ((reached '()))
               (maphash (lambda (caller callees) (declare (ignore caller))
                          (dolist (c callees) (pushnew c reached)))
                        *call-graph*)
               (dolist (name (sort reached #'string< :key #'symbol-name))   ; deterministic order
                 (when (and (symbolp name)
                            (not (gethash name scanned))
                            (not (gethash name *call-graph*))
                            (gethash name *template-registry*))
                   (setf (gethash name scanned) t
                         changed t)
                   (let ((all-callees '())
                         (originator nil))
                     (dolist (tmpl (reverse (gethash name *template-registry*)))
                       (let ((body (template-data-body tmpl)))
                         (when (%234-callable-template-body-p body)
                           (let ((*compiler-context* (make-compiler-context))
                                 (before *scratch-cell-counter*))
                             (setf (compiler-context-scanning-function-name *compiler-context*) name)
                             (multiple-value-bind (is-originator callees)
                                 (shallow-analyze-body (cdddr body))
                               (setf all-callees (union all-callees callees))
                               (when is-originator (setf originator t))
                               (setf (gethash tmpl *234-template-scratch-range*)
                                     (cons before (- *scratch-cell-counter* before)))
                               (log:debug "234: Pass 1 scanned template ~a: scratch ~d..~d, callees ~s"
                                          name before *scratch-cell-counter* callees))))))
                     (when (or originator (gethash name *implicit-arg-map*))
                       (setf (gethash name *originator-functions*) t))
                     (setf (gethash name *call-graph*) all-callees)))))))
  (log:info "234: Pass 1 template scan: ~d template(s) with a scratch range"
            (hash-table-count *234-template-scratch-range*)))


;;;; ----------------------------------------------------------------------
;;;; Endeavour 234, step 4 -- the workgroup sort has NO GRADIENT (yet).  It moves values between threads
;;;; through shared memory, which a per-thread backward cannot see (BUG 073), so no _GRAD companion is
;;;; generated for the prelude's sort functions.  Before this, --differentiate tried, and SORT-RADIX_GRAD
;;;; failed half-built (its scratch had no implicit argument) and left a function with no terminator in
;;;; the module: llvm-as refused the whole _grad module, EVEN WHEN the sorting kernel was forward-only.
;;;; Now a forward-only kernel that sorts compiles under --differentiate, and a differentiated one gets
;;;; the existing "not differentiable ... forward-only" error.  A semantic VJP (a permutation's adjoint is
;;;; the inverse permutation) is a follow-up: sort.md.
;;;; ----------------------------------------------------------------------

;; src/autodiff.lisp (new)
(defparameter *234-no-gradient-functions*
  '("SORT-RADIX" "SORT-RADIX-PASS" "SORT-BITONIC" "SORT-BITONIC-STEP")
  "Endeavour 234.  The sort prelude's grid functions: no _GRAD companion is generated for them.")

;; src/autodiff.lisp (wrapper; at fold, the check goes at the top of %generate-backward-function-ast)
(defvar *234-original-generate-backward-function-ast* (fdefinition '%generate-backward-function-ast))

;; src/autodiff.lisp
(defun %generate-backward-function-ast (name params declarations body-forms)
  "The _GRAD companion AST for def-function NAME (the src definition:
   *234-original-generate-backward-function-ast*), or NIL.  Endeavour 234: NIL for the sort prelude's
   grid functions (*234-no-gradient-functions*) -- they move values between threads through shared
   memory, which a per-thread backward cannot follow (BUG 073)."
  (if (and (symbolp name)
           (member (symbol-name name) *234-no-gradient-functions* :test #'string=))
      (progn
        (log:info "234: ~a has no gradient (the workgroup sort) -- no _GRAD companion" name)
        nil)
      (funcall *234-original-generate-backward-function-ast* name params declarations body-forms)))

;;;; Endeavour 234, step 4b -- a differentiated kernel that sorts FLOATS got a SILENTLY WRONG gradient: the
;;;; backward walk passed over the (sort-radix s tm) statement as if it moved nothing (x_grad[i] came out
;;;; as y_grad[i] * (i + 1), the permutation ignored -- BUG 073's shape).  Now it is refused, naming the
;;;; gap.  Sorting INTEGER keys is let through: an integer vector carries no gradient, so passing over
;;;; the sort is exact there.

;; src/autodiff.lisp (new)
(defun %234-sorted-element-type (vec flat-anf)
  "Endeavour 234.  The element type of the shared vector VEC (a symbol) that a sort in FLAT-ANF sorts,
   read from VEC's (make-scratch-vector TYPE ..) binding there: TYPE resolved through a def-type alias,
   the element of a (vector E ..) / (tensor E ..), or TYPE itself.  NIL when it cannot be told."
  (let ((binding (find-if (lambda (f) (and (consp f) (eq (car f) vec) (consp (cdr f)))) flat-anf)))
    (when binding
      (let ((value (second binding)))
        (when (and (consp value) (symbolp (car value))
                   (string-equal (symbol-name (car value)) "MAKE-SCRATCH-VECTOR"))
          (let* ((ty (second value))
                 (resolved (if (symbolp ty) (or (ignore-errors (resolve-type-alias ty)) ty) ty)))
            (cond ((and (consp resolved) (symbolp (second resolved))) (second resolved))
                  ((symbolp resolved) resolved)
                  (t nil))))))))

;; src/autodiff.lisp (new)
(defun %234-integer-type-p (ty)
  "Endeavour 234.  T when TY names a signed or unsigned integer Crisp type."
  (let ((info (and (symbolp ty) (gethash ty *crisp-types*))))
    (and info (member (crisp-type-category info) '(:signed-int :unsigned-int)) t)))

;; src/autodiff.lisp (new)
(defun %234-check-sorts-for-backward (flat-anf)
  "Endeavour 234.  Refuses a differentiated kernel whose FLAT-ANF sorts anything but integers with the
   workgroup sort (sort-radix / sort-bitonic, what sort-workgroup! expands to): no VJP is registered and
   the backward walk cannot follow values moved between threads through shared memory (BUG 073)."
  (labels ((walk (x)
             (when (consp x)
               (when (and (symbolp (car x))
                          (member (symbol-name (car x)) '("SORT-RADIX" "SORT-BITONIC") :test #'string=))
                 (let ((elem (and (symbolp (second x)) (%234-sorted-element-type (second x) flat-anf))))
                   (log:debug "234: backward walk meets ~a of ~a (element ~a)" (car x) (second x) elem)
                   (unless (and elem (%234-integer-type-p elem))
                     (error 'crisp-compiler-error
                            :message (format nil "sort-workgroup! has no gradient yet: it moves values between threads through shared memory, which the backward pass cannot follow, and no VJP is registered for it (~(~a~) of ~(~a~), elements ~(~a~)).  Sorting integer keys is fine.  If this kernel needs no gradient, declare it (forward-only) or give its spec SKIP-WITH[--differentiate]"
                                             (car x) (second x) (or elem "unknown"))))))
               (mapc #'walk x))))
    (walk flat-anf)))

;; src/autodiff.lisp (wrapper; at fold, call the check at the top of generate-backward-walk)
(defvar *234-original-generate-backward-walk* (fdefinition 'generate-backward-walk))

;; src/autodiff.lisp
(defun generate-backward-walk (flat-anf inputs outputs input-types output-types &key kernel-pkg)
  "Walks an ANF body backwards to accumulate adjoints (the src definition:
   *234-original-generate-backward-walk*).  Endeavour 234: first refuses a workgroup sort of non-integer
   elements, which it would otherwise pass over silently (%234-check-sorts-for-backward)."
  (%234-check-sorts-for-backward flat-anf)
  (funcall *234-original-generate-backward-walk* flat-anf inputs outputs input-types output-types
           :kernel-pkg kernel-pkg))

;;;; Endeavour 234, step 4c -- the primal replay did not re-run a workgroup sort, so a differentiated kernel
;;;; that sorted integer keys and then read them got a SILENTLY WRONG gradient (analytical 61 against 2.0,
;;;; 234/30): the backward read the keys unsorted.

;; src/autodiff.lisp
(defun %ad-replay-fill-targets (form)
  "Symbols FORM writes through an INDEXED or whole-tile store, at any depth.

   These are the writes that can FILL a tile, so this drives slice selection; it is
   also what decides observability, since an indexed write to something that is not
   scratch is a write to memory somebody else can see.

   Bare `(set! SYM v)` is deliberately NOT collected here -- an ANF scalar temp is
   assigned constantly and none of it is observable.  Scalar writes are checked
   separately, and only against the &out list.
   Endeavour 234: the workgroup sort (sort-radix / sort-bitonic) is a filler of its vector(s), as
   fft! is (225)."
  (let ((acc nil))
    (labels ((walk (f)
               (when (consp f)
                 (let ((op (and (symbolp (car f)) (symbol-name (car f)))))
                   (cond
                     ((and op (member op '("SET!" "ATOMIC-ADD!" "ATOMIC-SUB!" "ATOMIC-MIN!"
                                           "ATOMIC-MAX!" "ATOMIC-EXCHANGE!" "ATOMIC-CAS!"
                                           "%ATOMIC-CAS-OK!" "ATOMIC-BINOP!" "ATOMIC-OP!"
                                           ;; Endeavour 195
                                           "ATOMIC-STORE!")
                                      :test #'string=))
                      (let ((s (%ad-replay-place-sym (second f))))
                        (when s (pushnew s acc))))
                     ;; (store-tile SRC DST ...) / (store-tile-at SRC DST ...)
                     ((and op (member op '("STORE-TILE" "STORE-TILE-AT") :test #'string=))
                      (let ((dst (third f)))
                        (cond ((symbolp dst) (when dst (pushnew dst acc)))
                              (t (let ((s (%ad-replay-place-sym dst)))
                                   (when s (pushnew s acc)))))))
                     ((and op (string= op "FILL-TILE"))
                      (let ((dst (second f)))
                        (when (symbolp dst) (pushnew dst acc))))
                     ;; Endeavour 225: a transform rewrites its tile(s) in place -- the planar form
                     ;; both of its vectors, fft! / ifft! its one tile.  Without this a replay slice
                     ;; ended at the last set! and replayed UNtransformed values.
                     ((and op (string= op "%225-FFT-PLANAR!"))
                      (dolist (s (list (second f) (third f)))
                        (when (and s (symbolp s)) (pushnew s acc))))
                     ((and op (member op '("FFT!" "IFFT!") :test #'string=))
                      (when (and (second f) (symbolp (second f))) (pushnew (second f) acc)))
                     ;; Endeavour 234: the workgroup sort rewrites its vector in place -- sort-radix
                     ;; KEYS and its TEMP, sort-bitonic KEYS.  Without this the replay ended at the
                     ;; set! that filled the keys and the backward read them UNsorted (234/30).
                     ((and op (string= op "SORT-RADIX"))
                      (dolist (s (list (second f) (third f)))
                        (when (and s (symbolp s)) (pushnew s acc))))
                     ((and op (string= op "SORT-BITONIC"))
                      (when (and (second f) (symbolp (second f))) (pushnew (second f) acc))))
                   ;; Descend into EVERY element, the head included.  Not (cdr f):
                   ;; a LET's binding list is itself a list whose CAR is the first
                   ;; binding, so skipping cars makes single-binding LETs -- which is
                   ;; what ANF produces constantly -- invisible to the walk.
                   (loop for sub = f then (cdr sub)
                         while (consp sub)
                         do (walk (car sub)))))))
      (walk form))
    acc))


;;;; ----------------------------------------------------------------------
;;;; Endeavour 234, step 1d -- the same template-scratch gap under --single-pass (CI runs the whole E2E
;;;; suite that way): there is no Pass 1, and a carrier's look-ahead (scan-for-carriers) knew nothing of a
;;;; callee TEMPLATE not yet instantiated -- "Carrier function SORT-RADIX is missing implicit argument
;;;; V-LOCAL-SCRATCH_FROM_SORT-RADIX-PASS_7".  Now, in single-pass mode, a body's callee templates are
;;;; scanned first (callees of callees before them), each one's scratch counter range recorded as in
;;;; multi-pass (*234-template-scratch-range*, replayed by the compile-toplevel-form wrapper), and its
;;;; callees' implicit arguments copied into it.  Once per template per module.
;;;; ----------------------------------------------------------------------

;; src/environment.lisp (new)
(defvar *234-sp-scanned* nil
  "Endeavour 234.  (IMPLICIT-ARG-MAP . TABLE): the templates scanned for single-pass compilation, for the
   module whose *implicit-arg-map* is IMPLICIT-ARG-MAP (a new map means a new module, and a fresh table).")

;; src/environment.lisp (new)
(defun %234-sp-template-scanned-p (name)
  "Endeavour 234.  T when template NAME was already scanned for this module; marks it scanned otherwise."
  (unless (and *234-sp-scanned* (eq (car *234-sp-scanned*) *implicit-arg-map*))
    (setf *234-sp-scanned* (cons *implicit-arg-map* (make-hash-table :test 'eq))))
  (or (gethash name (cdr *234-sp-scanned*))
      (progn (setf (gethash name (cdr *234-sp-scanned*)) t) nil)))

;; src/environment.lisp (new)
(defun %234-peek-callees (name forms)
  "Endeavour 234.  The callees of FORMS, scanned under NAME without moving the scratch counter or
   registering anything that survives (the implicit-arg-map entries a peek makes are rebuilt by the real
   scan, under the same names)."
  (let ((*compiler-context* (make-compiler-context)))
    (setf (compiler-context-scanning-function-name *compiler-context*) name)
    (with-peek-scratch-counter
      (nth-value 1 (shallow-analyze-body forms)))))

;; src/environment.lisp (new)
(defun %234-sp-prescan-templates (callees)
  "Endeavour 234, single-pass.  Scans every callable template among CALLEES (and, first, the templates
   THEY call) once per module: records its scratch counter range and copies its callees' implicit
   arguments into its own entry of *implicit-arg-map*, so a carrier's look-ahead sees them."
  (dolist (c callees)
    (when (and (symbolp c) (gethash c *template-registry*) (not (%234-sp-template-scanned-p c)))
      (dolist (tmpl (reverse (gethash c *template-registry*)))
        (let ((body (template-data-body tmpl)))
          (when (%234-callable-template-body-p body)
            (%234-sp-prescan-templates (%234-peek-callees c (cdddr body)))
            (let ((*compiler-context* (make-compiler-context))
                  (before *scratch-cell-counter*))
              (setf (compiler-context-scanning-function-name *compiler-context*) c)
              (let ((sub (nth-value 1 (shallow-analyze-body (cdddr body)))))
                (setf (gethash tmpl *234-template-scratch-range*)
                      (cons before (- *scratch-cell-counter* before)))
                (dolist (s sub)
                  (let ((imps (gethash s *implicit-arg-map*)))
                    (when imps
                      (setf (gethash c *implicit-arg-map*)
                            (union (gethash c *implicit-arg-map*) imps :test #'equal)))))
                (log:debug "234: single-pass scan of template ~a: scratch ~d..~d, implicit ~s"
                           c before *scratch-cell-counter* (mapcar #'car (gethash c *implicit-arg-map*)))))))))))

;; src/environment.lisp (wrapper; at fold, call the prescan at the top of scan-for-carriers' single-pass branch)
(defvar *234-original-scan-for-carriers* (fdefinition 'scan-for-carriers))

;; src/environment.lisp
(defun scan-for-carriers (name body)
  "Single-pass look-ahead: is NAME a carrier (the src definition: *234-original-scan-for-carriers*).
   Endeavour 234: first, the callee templates of BODY are scanned (%234-sp-prescan-templates), so their
   scratch reaches this function's implicit arguments."
  (when (single-pass-mode-p)
    (%234-sp-prescan-templates (%234-peek-callees name body)))
  (funcall *234-original-scan-for-carriers* name body))

;; src/environment.lisp  (supersedes the copy above: initialize-compiler CLRHASHes the one global
;; *implicit-arg-map* between compiles, so its identity does not mark a new module -- the in-process spec
;; runner then skipped every template after the first spec)
(defun %234-sp-template-scanned-p (name)
  "Endeavour 234.  T when template NAME already has implicit arguments registered in this module (it was
   scanned, or a callee's were copied into it).  A template with no scratch anywhere below it never gets an
   entry and is simply scanned again -- harmless: its scan registers nothing and moves no counter."
  (nth-value 1 (gethash name *implicit-arg-map*)))

;;;; Endeavour 234, step 4d -- under --differentiate, %pre-register-hof-templates walks EVERY template
;;;; with a (funcall f ..) -- which now includes the prelude's sort-bitonic / sort-bitonic-step -- and
;;;; registered them as differentiable HOFs.  Under --single-pass that crashed ("The value NIL is not of
;;;; type HASH-TABLE") for ANY differentiated module, sorting or not (052 failed 14 of 21).  The sort
;;;; functions take no part in AD (*234-no-gradient-functions*): they are not registered.

;; src/analysis/core.lisp (wrapper; at fold, the check goes at the top of %register-hof-entry)
(defvar *234-original-register-hof-entry* (fdefinition '%register-hof-entry))

;; src/analysis/core.lisp
(defun %register-hof-entry (name type-desc params fn-param-idx fn-param-sym float-param-syms clean-body n-float-params n-return)
  "Registers NAME as a differentiable higher-order function (the src definition:
   *234-original-register-hof-entry*).  Endeavour 234: not for the sort prelude's functions
   (*234-no-gradient-functions*), which have no gradient."
  (if (and (symbolp name) (member (symbol-name name) *234-no-gradient-functions* :test #'string=))
      (progn (log:debug "234: ~a is a sort function -- not registered as a differentiable HOF" name) nil)
      (funcall *234-original-register-hof-entry* name type-desc params fn-param-idx fn-param-sym
               float-param-syms clean-body n-float-params n-return)))

;; src/analysis/core.lisp  (supersedes the wrapper above: under --single-pass, %pre-register-hof-templates is
;; also called per top-level form when differentiating, and *call-graph* is NIL there -- the template scan
;; is a MULTI-pass Pass 1 step; single-pass has its own, in scan-for-carriers)
(defun %pre-register-hof-templates ()
  "When *differentiate-p* is T, scan *template-registry* for def-function templates that use (funcall
   <param> ...) in their body, indicating a HOF parameter, and pre-register them.  Endeavour 234: then, in
   MULTI-pass mode, scan the reachable templates' bodies for Pass 1 -- %234-scan-reachable-templates."
  (funcall *234-original-pre-register-hof-templates*)
  (when (multi-pass-mode-p)
    (%234-scan-reachable-templates)))

;; src/environment.lisp  (supersedes the copy above: the peek must not REGISTER anything.  A scan pushes
;; each make-scratch it meets onto *implicit-arg-map*; the original look-ahead then scanned the same body,
;; so every originator got its scratch twice -- 022/13's IR validator counted the extra parameters under
;; --single-pass.  The peek now scans into a throwaway copy of the map.)
(defun %234-peek-callees (name forms)
  "Endeavour 234.  The callees of FORMS, scanned under NAME without moving the scratch counter and without
   registering anything: the scan runs against a copy of *implicit-arg-map*, which is dropped."
  (let ((*compiler-context* (make-compiler-context))
        (*implicit-arg-map* (alexandria:copy-hash-table *implicit-arg-map*)))
    (setf (compiler-context-scanning-function-name *compiler-context*) name)
    (with-peek-scratch-counter
      (nth-value 1 (shallow-analyze-body forms)))))


;;;; ---------------------------------------------------------------------------------------------
;;;; BUG 120 (2026-12-31, 234 follow-up): the BMG noinline workaround lifted on SPIR-V.
;;;; Measured: put_temp_files_here/234/ablate/FINDINGS.md (probes + 20 metal dirs green inlined).
;;;; ---------------------------------------------------------------------------------------------

;; src/codegen.lisp
(defun %185-helper-call (builder module name ret-type arg-vals body-fn)
  "Call the internal helper NAME : RET-TYPE(types of ARG-VALS), creating it in MODULE on first use with a
   body built by BODY-FN, called as (BODY-FN helper-builder param-values) and returning the value to ret.
   SPIR_FUNC on SPIR-V; the call site gets the callee's CC.

   BUG 120 (2026-12-31): no longer noinline on ANY backend.  The BMG miscompiles that made the helper
   noinline do not reproduce on Intel driver 32.0.101.9261 (Arc B580), and the noinline made every shift /
   popcount an IGC stack call (the 234 radix sort ran 20-39% slower for it).  History:
   Endeavour 200 (BUG 138): the helper was noinline ON SPIR-V ONLY.  The noinline exists for the BMG,
   which failed zeModuleCreate when these bodies were inlined (BUG 120 family).  On PTX it bought nothing
   and cost a call per ash / popcount in the hottest loops -- and kept ptxas from fusing (logand (ash w -8)
   255u) into bfe.u32.  With internal linkage and no noinline, LLVM inlines the helper on PTX."
  (let* ((n (length arg-vals))
         (existing (crisp.llvm-bindings::llvm-get-named-function module name))
         (fnty (cffi:with-foreign-objects ((ptypes :pointer (max 1 n)))
                 (loop for i from 0 for v in arg-vals
                       do (setf (cffi:mem-aref ptypes :pointer i) (llvm-type-of v)))
                 (crisp.llvm-bindings::llvm-function-type ret-type ptypes n nil)))
         (fn (if (not (cffi:null-pointer-p existing))
                 existing
                 (let ((fn (crisp.llvm-bindings::llvm-add-function module name fnty))
                       (tmp (llvm-create-builder)))
                   (log:debug "%185-helper-call: creating ~a (inlinable, backend ~a)" name *target-backend*)
                   (crisp.llvm-bindings::llvm-set-linkage fn 8)            ; LLVMInternalLinkage
                   (when (eq *target-backend* :spirv)
                     (llvm-set-function-call-conv fn 75))                 ; SPIR_FUNC
                   (unwind-protect
                        (progn
                          (llvm-position-builder-at-end tmp (llvm-append-basic-block fn "entry"))
                          (llvm-build-ret tmp (funcall body-fn tmp
                                                       (loop for i below n
                                                             collect (crisp.llvm-bindings::llvm-get-param fn i)))))
                     (llvm-dispose-builder tmp))
                   fn)))
         (call (cffi:with-foreign-objects ((avals :pointer (max 1 n)))
                 (loop for i from 0 for v in arg-vals do (setf (cffi:mem-aref avals :pointer i) v))
                 (crisp.llvm-bindings::llvm-build-call2 builder fnty fn avals n "helper_call"))))
    (%propagate-callee-cc-to-call call fn)
    call))


;; src/codegen.lisp
(defun %185-divmod-helper (module mode type-name two-values-p)
  "The internal helper function computing integer division MODE on TYPE-NAME, returning the
   quotient, or {quotient, remainder} when TWO-VALUES-P.  Created on first use in MODULE:
   internal linkage, SPIR_FUNC on SPIR-V; noinline on PTX only.
   BUG 120 (2026-12-31): no longer noinline on SPIR-V -- the BMG miscompile it worked around does not
   reproduce on Intel driver 32.0.101.9261, and as a stack call it cost every BMG integer division.
   PTX keeps the noinline until an H100 run says otherwise.  Its body is %185-int-divmod."
  (let* ((name (format nil "__crisp_idiv_~(~a~)_~(~a~)~:[~;_qr~]" mode type-name two-values-p))
         (existing (crisp.llvm-bindings::llvm-get-named-function module name)))
    (if (not (cffi:null-pointer-p existing))
        existing
        (let* ((ity (crisp-type-to-llvm-type type-name module))
               (ret-type (if two-values-p (get-llvm-return-type module (list type-name type-name)) ity))
               (fn (cffi:with-foreign-objects ((ptypes :pointer 2))
                     (setf (cffi:mem-aref ptypes :pointer 0) ity
                           (cffi:mem-aref ptypes :pointer 1) ity)
                     (crisp.llvm-bindings::llvm-add-function
                      module name (crisp.llvm-bindings::llvm-function-type ret-type ptypes 2 nil))))
               (ctx (llvm-get-module-context module))
               (kind (crisp.llvm-bindings::llvm-get-enum-attribute-kind-for-name "noinline" 8))
               (tmp (llvm-create-builder)))
          (log:debug "%185-divmod-helper: creating ~a (noinline: ~a)" name (not (eq *target-backend* :spirv)))
          (crisp.llvm-bindings::llvm-set-linkage fn 8)                 ; LLVMInternalLinkage
          (unless (eq *target-backend* :spirv)
            (llvm-add-attribute-at-index fn +llvm-attribute-function-index+
                                         (crisp.llvm-bindings::llvm-create-enum-attribute ctx kind 0)))
          (when (eq *target-backend* :spirv)
            (llvm-set-function-call-conv fn 75))                      ; SPIR_FUNC
          (unwind-protect
               (progn
                 (llvm-position-builder-at-end tmp (llvm-append-basic-block fn "entry"))
                 (multiple-value-bind (q r)
                     (%185-int-divmod tmp module mode
                                      (crisp.llvm-bindings::llvm-get-param fn 0)
                                      (crisp.llvm-bindings::llvm-get-param fn 1)
                                      type-name)
                   (llvm-build-ret tmp (if two-values-p
                                           (let ((agg (llvm-get-undef ret-type)))
                                             (setf agg (llvm-build-insert-value tmp agg q 0 "idivmod_q"))
                                             (llvm-build-insert-value tmp agg r 1 "idivmod_r"))
                                           q))))
            (llvm-dispose-builder tmp))
          fn))))



;;;; BUG 120 follow-up (2026-12-31, H100 A/B): %185-divmod-helper inlinable on PTX too.  REPLACES the copy above
;;;; (the last copy is live; fold only this one).
;; src/codegen.lisp
(defun %185-divmod-helper (module mode type-name two-values-p)
  "The internal helper function computing integer division MODE on TYPE-NAME, returning the
   quotient, or {quotient, remainder} when TWO-VALUES-P.  Created on first use in MODULE:
   internal linkage, SPIR_FUNC on SPIR-V, inlinable on every backend.  Its body is %185-int-divmod.
   BUG 120 (2026-12-31): no longer noinline on SPIR-V -- the BMG miscompile it worked around does not
   reproduce on Intel driver 32.0.101.9261, and as a stack call it cost every BMG integer division.
   Nor on PTX (same day, H100 A/B): the 185 integer-division specs pass inlined, and a floor / round
   division micro-benchmark ran 887 -> 713 us (-20%)."
  (let* ((name (format nil "__crisp_idiv_~(~a~)_~(~a~)~:[~;_qr~]" mode type-name two-values-p))
         (existing (crisp.llvm-bindings::llvm-get-named-function module name)))
    (if (not (cffi:null-pointer-p existing))
        existing
        (let* ((ity (crisp-type-to-llvm-type type-name module))
               (ret-type (if two-values-p (get-llvm-return-type module (list type-name type-name)) ity))
               (fn (cffi:with-foreign-objects ((ptypes :pointer 2))
                     (setf (cffi:mem-aref ptypes :pointer 0) ity
                           (cffi:mem-aref ptypes :pointer 1) ity)
                     (crisp.llvm-bindings::llvm-add-function
                      module name (crisp.llvm-bindings::llvm-function-type ret-type ptypes 2 nil))))
               (tmp (llvm-create-builder)))
          (log:debug "%185-divmod-helper: creating ~a (inlinable, backend ~a)" name *target-backend*)
          (crisp.llvm-bindings::llvm-set-linkage fn 8)                 ; LLVMInternalLinkage
          (when (eq *target-backend* :spirv)
            (llvm-set-function-call-conv fn 75))                      ; SPIR_FUNC
          (unwind-protect
               (progn
                 (llvm-position-builder-at-end tmp (llvm-append-basic-block fn "entry"))
                 (multiple-value-bind (q r)
                     (%185-int-divmod tmp module mode
                                      (crisp.llvm-bindings::llvm-get-param fn 0)
                                      (crisp.llvm-bindings::llvm-get-param fn 1)
                                      type-name)
                   (llvm-build-ret tmp (if two-values-p
                                           (let ((agg (llvm-get-undef ret-type)))
                                             (setf agg (llvm-build-insert-value tmp agg q 0 "idivmod_q"))
                                             (llvm-build-insert-value tmp agg r 1 "idivmod_r"))
                                           q))))
            (llvm-dispose-builder tmp))
          fn))))


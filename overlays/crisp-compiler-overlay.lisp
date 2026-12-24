;;;; HOT-PATCH OVERLAY for CRISP.COMPILER
;;;;
;;;; INSTRUCTIONS:
;;;; 1. APPEND new/fixed function definitions to the end of this file.
;;;; 2. Add a comment naming the original file (e.g. ;; src/compiler.lisp).
;;;; 3. Do not modify the original file in src/ until cleanup time.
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


;;;; ===========================================================================================
;;;; Endeavour 227 -- the when-thread-is family (one spelling), when-group-is, when-is-last-workgroup,
;;;; BUG 174 (a quoted :set-to).  tests/spec/227-when-thread-is/when-thread-is.md.
;;;; (BUG 173 was fixed directly in src/hoist-l0/main.lisp and src/hoist-cuda/main.lisp; the macros
;;;; themselves are in src/macros.lisp and their exports in src/package.lisp.)
;;;; ===========================================================================================

;; src/macros.lisp
(defun %227-names-a-call-p (x)
  "Endeavour 227.  True when X, the FIRST element of a list of ids, names something callable -- a Lisp
   function or macro, a special operator, a Crisp analyzed form or builtin, or a def-function -- rather
   than a value.  It is how (when-thread-is (- n 1) ...) is told from per-dimension ids (x 5): the
   former is a computed one-id that needs a list of its own, ((- n 1))."
  (and (symbolp x) x (not (keywordp x))
       (or (fboundp x)
           (special-operator-p x)
           (nth-value 1 (gethash x *expression-analyzers*))
           (nth-value 1 (gethash x *function-table*)))
       t))

;; src/macros.lisp
(defun %227-election-ids (form-name ids body)
  "Endeavour 227.  Parses the id argument IDS of the election FORM-NAME (a string, for messages), whose
   body is BODY.  Returns (VALUES :ONE id) for one id -- an atom, or a one-element list ((- n 1)) --
   or (VALUES :PER-DIM ids) for a list of 2 or 3 per-dimension ids.  Refuses: no ids or more than three;
   a list headed by a function name (a bare computed id, which would read as several ids); and the
   pre-227 flat spelling (when-thread-is 3 2 ...), spotted as a body that starts with an integer."
  (cond
    ((null ids)
     (error "~a takes 1 to 3 ids: an id (or a computed id in a list of its own, ((- n 1))) for one id, or a list of 2 or 3 for one id per dimension, (x y) or (x y z).  Got ()."
            form-name))
    ((atom ids)
     (when (and (consp body) (integerp (first body)))
       (let ((all (cons ids (loop for b in body while (integerp b) collect b))))
         (error "~a takes several ids as one list: write (~a (~{~s~^ ~}) ...), not (~a ~{~s~^ ~} ...).  One id per dimension goes in a list; a single id (the linear id) is written bare."
                form-name form-name all form-name all)))
     (log:debug "227: ~a one id ~s" form-name ids)
     (values :one ids))
    ((%227-names-a-call-p (first ids))
     (error "~a: ~s would read as ~d per-dimension ids, because a list of ids gives one id per dimension, and ~s names a function.  A computed id goes in a list of its own: (~a (~s) ...)."
            form-name ids (length ids) (first ids) form-name ids))
    ((= (length ids) 1)
     (log:debug "227: ~a one id ~s (listed)" form-name (first ids))
     (values :one (first ids)))
    ((<= 2 (length ids) 3)
     (log:debug "227: ~a per-dimension ids ~s" form-name ids)
     (values :per-dim ids))
    (t
     (error "~a takes 1 to 3 ids (a launch has at most three dimensions), got ~d: ~s."
            form-name (length ids) ids))))

;; src/macros.lisp
(defun %227-warp-lane-id (lane)
  "Endeavour 227.  The lane expression of (when-thread-in-warp-is LANE ...): an atom, or the one element
   of a one-element list (a computed lane in a list of its own, ((- n 1))).  Lanes are numbered in one
   dimension, so a longer list is refused."
  (cond ((atom lane) lane)
        ((= (length lane) 1) (first lane))
        (t (error "when-thread-in-warp-is: a warp lane is a single id, got ~s.  Lanes are numbered in one dimension, so there are no per-dimension ids; a computed lane goes in a list of its own, ((- n 1))."
                  lane))))

;; src/macros.lisp
(defun %227-local-coordinates-test (ids)
  "Endeavour 227.  The condition for (when-thread-in-group-is (x y [z]) ...): the LINEAR local id equals
   the coordinates' linear index x + lsx*(y + lsy*z), with x and y range-checked so an out-of-range
   coordinate cannot alias another thread.  Never a comparison against (get-local-id d): BUG 079."
  (destructuring-bind (x y &optional z) ids
    `(and (< (to-ulong ,x) (get-local-work-size 0))
          (< (to-ulong ,y) (get-local-work-size 1))
          (= (get-local-linear-id)
             (+ (to-ulong ,x)
                (* (get-local-work-size 0)
                   ,(if z
                        `(+ (to-ulong ,y) (* (get-local-work-size 1) (to-ulong ,z)))
                        `(to-ulong ,y))))))))

;; src/macros.lisp
(defun %227-linear-group-id-form ()
  "Endeavour 227.  The linear workgroup id, wg0 + ng0*(wg1 + ng1*wg2), as a ulong form.  Shared by
   when-group-is (one id) and when-is-last-workgroup ((wg) binding)."
  '(+ (get-workgroup-id 0)
      (* (get-num-groups 0)
         (+ (get-workgroup-id 1)
            (* (get-num-groups 1) (get-workgroup-id 2))))))

;; src/macros.lisp
(defun %227-check-last-workgroup-bindings (bindings)
  "Endeavour 227.  Refuses a when-is-last-workgroup BINDINGS that is not () or a list of 1 to 3 names."
  (unless (listp bindings)
    (error "when-is-last-workgroup names its bindings in a list: write (when-is-last-workgroup (~s) ...) to bind the elected workgroup's linear id, or () to bind nothing."
           bindings))
  (unless (and (<= (length bindings) 3)
               (every (lambda (b) (and (symbolp b) b (not (keywordp b)))) bindings))
    (error "when-is-last-workgroup takes () or a list of 1 to 3 names -- (wg) for the elected workgroup's linear id, (gx gy) or (gx gy gz) for its per-dimension ids -- got ~s."
           bindings))
  t)

;; src/macros.lisp
(defun %227-last-workgroup-body (bindings body)
  "Endeavour 227.  BODY of when-is-last-workgroup with BINDINGS bound to the elected group's ids: none,
   (wg) its linear id, or (gx gy [gz]) its (get-workgroup-id d)."
  (cond ((null bindings) `(progn ,@body))
        ((= (length bindings) 1)
         `(let ((,(first bindings) ,(%227-linear-group-id-form))) ,@body))
        (t
         `(let ,(loop for b in bindings for d from 0 collect `(,b (get-workgroup-id ,d)))
            ,@body))))

;; src/analysis/ops.lisp
(defun %last-workgroup-ticket-form (counter flag total-groups)
  "Endeavour 227.  The 'last workgroup standing' ticket, run by thread 0 of each workgroup: draw a ticket
   from the global COUNTER cell and set the local FLAG cell to 1u when it is the last one, TOTAL-GROUPS
   minus 1 (a uint form), else 0u.  atomic-add! yields the value BEFORE the addition, so exactly one
   workgroup in the grid draws TOTAL-GROUPS - 1 (verified on hardware, not assumed).  Shared by
   grid-reduce!'s three last-man lowerings and when-is-last-workgroup -- one copy of the subtle part."
  `(set! (~ ,flag)
         (if (= (atomic-add! (~ ,counter) 1u)
                (- ,total-groups 1u))
             1u 0u)))

;; src/analysis/core.lisp
(defun %227-unquote-set-to (decl)
  "BUG 174.  DECL with a quoted :set-to -- (local-size :set-to '(16 8)), read as (QUOTE (16 8)) --
   replaced by the list itself, when DECL is a global-size / local-size / num-groups declaration;
   anything else unchanged.  The analysis accepted the quote, but both hoisters crashed on it ('The value
   QUOTE is not of type REAL'); normalised here, once, nothing downstream ever sees it."
  (if (and (consp decl) (symbolp (car decl))
           (member (symbol-name (car decl)) '("GLOBAL-SIZE" "LOCAL-SIZE" "NUM-GROUPS") :test #'string-equal)
           (evenp (length (cdr decl))))
      (let ((v (getf (cdr decl) :set-to)))
        (if (and (consp v) (symbolp (car v)) (string-equal (symbol-name (car v)) "QUOTE")
                 (consp (cdr v)) (null (cddr v)))
            (progn
              (log:debug "BUG 174: ~a :set-to ~s unquoted to ~s" (car decl) v (second v))
              (cons (car decl)
                    (loop for (k val) on (cdr decl) by #'cddr
                          append (list k (if (eq k :set-to) (second v) val)))))
            decl))
      decl))

;; src/analysis/core.lisp -- FOLD: instead of this wrapper, put
;;     (setf declarations (mapcar #'%227-unquote-set-to declarations))
;; first in internal-def-function's body (the overlay wraps rather than copy a 200-line defun).
(defvar *227-original-internal-def-function* (fdefinition 'internal-def-function))
(defun internal-def-function (name params declarations body location)
  "BUG 174 wrapper (overlay only): the src internal-def-function, with every dispatch declaration's quoted
   :set-to normalised first (%227-unquote-set-to).  See the src definition for the function itself."
  (funcall *227-original-internal-def-function*
           name params (mapcar #'%227-unquote-set-to declarations) body location))
;; src/analysis/ops.lisp -- 227: only change, the ticket is %last-workgroup-ticket-form (was inline)
(defun %fused-grid-reduce-last-man-form (clauses rest rwg)
  ":last-man-standing -- every workgroup's partial written, ONE ticket from ONE counter, ONE election
   flag, and the last workgroup's ONE fused strided sweep writing every return cell.  Scratch the call
   leaves out is allocated implicitly (see SUPPLY)."
  (let ((lets '()) (checks '())
        (v1 (second (first clauses))))
    (labels ((supply (given var identity key)
               ;; GIVEN scratch, or an implicit LET binding with a deterministic name, typed from
               ;; IDENTITY (the counter and flag are always uint)
               (or given
                   (let ((elem-type (if (member key '(:atomic-counter :election-flag-cell))
                                        'uint
                                        (%identity-scan-type identity))))
                     (unless elem-type
                       (%grid-reduce-refuse "grid-reduce!: cannot tell the type of the identity ~s before analysis, so Crisp cannot allocate the scratch memory for you.  Write the identity with a visible type -- 0.0, 0ul, (type-max int), (to-ulong x) -- or pass that clause's scratch yourself." identity))
                     (let ((name (%implicit-scratch-binding-name var key)))
                       (push (list name (%implicit-scratch-alloc-form key elem-type)) lets)
                       (unless (member key '(:atomic-counter :election-flag-cell))
                         (pushnew `(%check-reduction-identity "grid-reduce!" ,var ,identity ,elem-type)
                                  checks :test #'equal))
                       name)))))
      (let* ((svs (loop for c in clauses
                        collect (supply (%clause-key c 4 :local-scratch-vec) (second c) (third c) :local-scratch-vec)))
             (gvs (loop for c in clauses
                        collect (supply (%clause-key c 4 :global-scratch-vec) (second c) (third c) :global-scratch-vec)))
             (ctr (supply (getf rest :atomic-counter) v1 nil :atomic-counter))
             (flag (supply (getf rest :election-flag-cell) v1 nil :election-flag-cell))
             (lid (gensym "LM-LID"))
             (ng (gensym "LM-NG"))
             (ls (gensym "LM-LS"))
             (vals (loop repeat (length clauses) collect (gensym "LM-VAL")))
             (body
               `(progn
                  ,@(reverse checks)
                  ;; 181: one partial per workgroup in EVERY clause's buffer (the sweep is strided,
                  ;; so the local size no longer caps the group count)
                  ,@(loop for gv in (remove-duplicates gvs)
                          collect `(r-t-assert-0 (<= (get-num-groups 0) (length~ ,gv))
                                                 "grid-reduce!: a last-man :global-scratch-vec has fewer elements than there are workgroups; it needs one per workgroup (:match-num-workgroups)."))
                  ;; Phase 1 -- ONE fused workgroup reduction of every clause
                  (,rwg ,(loop for c in clauses for sv in svs
                               collect `(,(first c) ,(second c) ,(third c) :local-scratch-vec ,sv)))
                  ;; every partial written, then ONE ticket, ONE election
                  ;; 183: thread 0's program order is the RELEASE -- every partial stored, ONE fence, ONE ticket
                  (when-thread-in-group-is 0
                    ,@(loop for c in clauses for gv in gvs
                            collect `(set! (~ ,gv (to-int (get-workgroup-id 0))) ,(second c)))
                    (mem-fence)
                    ,(%last-workgroup-ticket-form ctr flag '(to-uint (get-num-groups 0))))
                  (sync-workgroup)
                  ;; the LAST workgroup sweeps every clause's partials in ONE fused reduction
                  (when+ (= (~ ,flag) 1u)
                    ;; 183: the ACQUIRE half of publish-then-signal -- every thread of the elected workgroup
                    ;; fences once before reading the partials other workgroups published.
                    (mem-fence)
                    (let ((,lid (to-int (get-local-linear-id)))
                          (,ng  (to-int (get-num-groups 0)))
                          (,ls  (to-int (get-local-linear-size))))
                      (let ,(loop for c in clauses for val in vals
                                  collect `(,val ,(third c)))
                        ;; 181: fold every partial, strided, every clause in one loop
                        ,(%181-strided-sweep-form
                          lid ng ls
                          (lambda (p)
                            (loop for c in clauses for gv in gvs for val in vals
                                  collect `(set! ,val ,(%175-apply-binop (first c) val `(~ ,gv ,p))))))
                        (,rwg ,(loop for c in clauses for sv in svs for val in vals
                                     collect `(,(first c) ,val ,(third c) :local-scratch-vec ,sv)))
                        (when-thread-in-group-is 0
                          ,@(loop for c in clauses for val in vals
                                  collect `(set! (~ ,(fourth c) 0) ,val))
                          ;; 179: put the ticket counter back for the next launch.  Safe here: every workgroup
                          ;; has already drawn its ticket -- that is how this one knows it is last.
                          (set! (~ ,ctr) 0u)))))
                  (compiler-no-op))))
        (if lets `(let ,(nreverse lets) ,body) body)))))

;; src/analysis/ops.lisp -- 227: only change, the ticket is %last-workgroup-ticket-form (was inline)
(defun %fused-grid-reduce-dependent-form (form)
  "Endeavour 176 Phase 3.  A dependent grid-reduce!: :last-man-standing only (:atomic and :cas commit one
   word at a time, so they cannot keep a state together -- a Crisp limitation; packing a small state into
   one 64-bit CAS is possible in principle).  Phase 1 is a dependent reduce-workgroup; every variable's
   partial is written, ONE ticket from ONE counter decides the last workgroup, which runs a dependent
   reduce-workgroup over the partials and writes every return cell.  Scratch left out is implicit."
  (let* ((op (car form))
         (pkg (or (symbol-package op) (find-package :crisp-language)))
         (combiner (second form))
         (clauses (%dependent-reduction-validate form))
         (rest (cdddr form))
         (strategy-given (loop for (k v) on rest by #'cddr thereis (and (eq k :strategy) (list v))))
         (strategy (if strategy-given (first strategy-given) :last-man-standing))
         (rwg (intern "REDUCE-WORKGROUP" pkg))
         (lets '()) (checks '())
         (v1 (first (first clauses))))
    (flet ((fail (fmt &rest args)
             (error 'crisp-compiler-error :message (apply #'format nil fmt args) :source-location nil)))
      (unless (keywordp strategy)
        (fail "grid-reduce!: :strategy ~s must be known at compile time -- write :last-man-standing (the only strategy a dependent reduction allows)." strategy))
      (unless (eq strategy :last-man-standing)
        (fail "grid-reduce!: a dependent reduction works only with :last-man-standing, not ~s.  :atomic and :cas commit one word at a time, so they cannot keep a state's values together (a Crisp limitation: packing a small state into one 64-bit CAS is possible in principle, but Crisp does not do it)." strategy))
      (labels ((supply (given var identity key)
                 (or given
                     (let ((elem-type (if (member key '(:atomic-counter :election-flag-cell))
                                          'uint
                                          (%identity-scan-type identity))))
                       (unless elem-type
                         (fail "grid-reduce!: cannot tell the type of the identity ~s before analysis, so Crisp cannot allocate the scratch memory for you.  Write the identity with a visible type -- 0.0, 0ul, (type-max int), (to-ulong x) -- or pass that clause's scratch yourself." identity))
                       (let ((name (%implicit-scratch-binding-name var key)))
                         (push (list name (%implicit-scratch-alloc-form key elem-type)) lets)
                         (unless (member key '(:atomic-counter :election-flag-cell))
                           (pushnew `(%check-reduction-identity "grid-reduce!" ,var ,identity ,elem-type)
                                    checks :test #'equal))
                         name)))))
        (let* ((svs (loop for c in clauses
                          collect (supply (%clause-key c 3 :local-scratch-vec) (first c) (second c) :local-scratch-vec)))
               (gvs (loop for c in clauses
                          collect (supply (%clause-key c 3 :global-scratch-vec) (first c) (second c) :global-scratch-vec)))
               (ctr (supply (getf rest :atomic-counter) v1 nil :atomic-counter))
               (flag (supply (getf rest :election-flag-cell) v1 nil :election-flag-cell))
               (lid (gensym "LMD-LID"))
               (ng (gensym "LMD-NG"))
               (ls (gensym "LMD-LS"))
               (vals (loop repeat (length clauses) collect (gensym "LMD-VAL")))
               (news (loop repeat (length clauses) collect (gensym "LMD-NEW")))
               (body
                 `(progn
                    ,@(reverse checks)
                    ;; 181: one partial per workgroup in EVERY clause's buffer (the sweep is strided,
                    ;; so the local size no longer caps the group count)
                    ,@(loop for gv in (remove-duplicates gvs)
                            collect `(r-t-assert-0 (<= (get-num-groups 0) (length~ ,gv))
                                                   "grid-reduce!: a last-man :global-scratch-vec has fewer elements than there are workgroups; it needs one per workgroup (:match-num-workgroups)."))
                    (,rwg ,combiner ,(loop for c in clauses for sv in svs
                                           collect `(,(first c) ,(second c) :local-scratch-vec ,sv)))
                    ;; 183: thread 0's program order is the RELEASE -- every partial stored, ONE fence, ONE ticket
                    (when-thread-in-group-is 0
                      ,@(loop for c in clauses for gv in gvs
                              collect `(set! (~ ,gv (to-int (get-workgroup-id 0))) ,(first c)))
                      (mem-fence)
                      ,(%last-workgroup-ticket-form ctr flag '(to-uint (get-num-groups 0))))
                    (sync-workgroup)
                    (when+ (= (~ ,flag) 1u)
                      ;; 183: the ACQUIRE half of publish-then-signal -- every thread of the elected workgroup
                      ;; fences once before reading the partials other workgroups published.
                      (mem-fence)
                      (let ((,lid (to-int (get-local-linear-id)))
                            (,ng  (to-int (get-num-groups 0)))
                            (,ls  (to-int (get-local-linear-size))))
                        (let ,(loop for c in clauses for val in vals
                                    collect `(,val ,(second c)))
                          ;; 181: fold every partial, strided -- ONE combiner call per partial index,
                          ;; carrying every variable of the state together
                          ,(%181-strided-sweep-form
                            lid ng ls
                            (lambda (p)
                              (list
                               `(let ((,@news ,(%combiner-call combiner
                                                              (append vals
                                                                      (loop for gv in gvs collect `(~ ,gv ,p))))))
                                  ,@(loop for val in vals for n in news collect `(set! ,val ,n))))))
                          (,rwg ,combiner ,(loop for c in clauses for sv in svs for val in vals
                                                 collect `(,val ,(second c) :local-scratch-vec ,sv)))
                          (when-thread-in-group-is 0
                            ,@(loop for c in clauses for val in vals
                                    collect `(set! (~ ,(third c) 0) ,val))
                            ;; 179: put the ticket counter back for the next launch.  Safe here: every workgroup
                            ;; has already drawn its ticket -- that is how this one knows it is last.
                            (set! (~ ,ctr) 0u)))))
                    (compiler-no-op))))
          (if lets `(let ,(nreverse lets) ,body) body))))))

;; src/analysis/ops.lisp -- 227: only change, the ticket is %last-workgroup-ticket-form (was inline)
(defun %grid-reduce-last-man-expand (expr)
  "The forward lowering.  A plain function, not a macro: keeping the construct unexpanded is what
   lets the VJP registry see it (BUG 073/077/081)."
  (multiple-value-bind (fn var identity return-vec sv gv ctr flag)
      (%grid-reduce-last-man-parts expr)
    (dolist (pair (list (list return-vec "a return-vec" "the single global element the grid reduces into")
                        (list sv ":local-scratch-vec" "one element per warp, for the per-workgroup reduction")
                        (list gv ":global-scratch-vec" "one element per WORKGROUP, holding the partials")
                        (list ctr ":atomic-counter"   "a zero-initialised GLOBAL uint cell, used to draw tickets")
                        (list flag ":election-flag-cell" "a LOCAL uint cell, broadcasting the ticket result from thread 0 to its workgroup")))
      (unless (first pair)
        (error 'crisp-compiler-error
               :message (format nil "grid-reduce-last-man!: ~a is required -- ~a.  It must be allocated in the CALLER's scope: scratch created inside an analyzer's expansion is invisible to the Pass-1 scanner that builds implicit parameters."
                                (second pair) (third pair))
               :source-location nil)))
    (let ((lid (gensym "LM-LID"))
          (ng  (gensym "LM-NG"))
          (ls  (gensym "LM-LS"))
          (val (gensym "LM-VAL")))
      `(progn
         ;; 181: workgroup g writes partial g, so the partials buffer must have a slot per workgroup.
         ;; (The final sweep is strided, so the local size no longer caps the group count.)
         (r-t-assert-0 (<= (get-num-groups 0) (length~ ,gv))
                       "grid-reduce-last-man!: the :global-scratch-vec has fewer elements than there are workgroups; it needs one per workgroup (:match-num-workgroups)")
         ;; Phase 1 -- every thread of this workgroup ends up holding the workgroup's total.
         (reduce-workgroup ,fn ,var ,identity :local-scratch-vec ,sv)
         ;; Phase 2 -- thread 0 publishes this workgroup's partial and draws its ticket.  183: the
         ;; RELEASE half of publish-then-signal is thread 0's own program order -- store, fence,
         ;; ticket -- so only thread 0 fences.  (BUG 082 used to refuse a fence in this block, which
         ;; made every thread fence; a fence is not a collective.)
         (when-thread-in-group-is 0
           (set! (~ ,gv (to-int (get-workgroup-id 0))) ,var)
           (mem-fence)
           ;; atomic-add! yields the value BEFORE the addition, so exactly one workgroup in the
           ;; grid draws num_groups-1.  Verified on hardware, not assumed.
           ,(%last-workgroup-ticket-form ctr flag '(to-uint (get-num-groups 0))))
         ;; Publish the verdict to the rest of the workgroup.
         (sync-workgroup)
         ;; Uniform by construction -- every thread reads the same cell after a barrier.  It has
         ;; to be when+ rather than when: the body contains a reduce-workgroup, and a workgroup
         ;; collective inside a merely thread-divergent conditional is refused.
         ;; THE LOSERS FALL STRAIGHT THROUGH HERE AND RETIRE.
         (when+ (= (~ ,flag) 1u)
           ;; 183: the ACQUIRE half of publish-then-signal -- every thread of the elected workgroup
           ;; fences once before reading the partials other workgroups published.
           (mem-fence)
           (let ((,lid (to-int (get-local-linear-id)))
                 (,ng  (to-int (get-num-groups 0)))
                 (,ls  (to-int (get-local-linear-size))))
             (let ((,val ,identity))
               ,(%181-strided-sweep-form lid ng ls
                                         (lambda (p)
                                           (list `(set! ,val ,(%175-apply-binop fn val `(~ ,gv ,p))))))
               (reduce-workgroup ,fn ,val ,identity :local-scratch-vec ,sv)
               (when-thread-in-group-is 0
                 (set! (~ ,return-vec 0) ,val)
                 ;; 179: put the ticket counter back for the next launch.  Safe here: every workgroup
                 ;; has already drawn its ticket -- that is how this one knows it is last.
                 (set! (~ ,ctr) 0u)))))
         (compiler-no-op)))))

;; src/macros.lisp
(defun %227-fail (control &rest args)
  "Endeavour 227.  Signals an error whose message is CONTROL formatted with ARGS, printing the user's
   forms as they wrote them: in :crisp-language and lower case, so (- n 1) rather than
   (- CRISP-LANGUAGE::N 1)."
  (let ((*package* (or (find-package :crisp-language) *package*))
        (*print-case* :downcase))
    (error "~a" (apply #'format nil control args))))

;; src/macros.lisp -- 227: supersedes the copy above; its refusals now go through %227-fail.
(defun %227-election-ids (form-name ids body)
  "Endeavour 227.  Parses the id argument IDS of the election FORM-NAME (a string, for messages), whose
   body is BODY.  Returns (VALUES :ONE id) for one id -- an atom, or a one-element list ((- n 1)) --
   or (VALUES :PER-DIM ids) for a list of 2 or 3 per-dimension ids.  Refuses: no ids or more than three;
   a list headed by a function name (a bare computed id, which would read as several ids); and the
   pre-227 flat spelling (when-thread-is 3 2 ...), spotted as a body that starts with an integer."
  (cond
    ((null ids)
     (%227-fail "~a takes 1 to 3 ids: an id (or a computed id in a list of its own, ((- n 1))) for one id, or a list of 2 or 3 for one id per dimension, (x y) or (x y z).  Got ()."
                form-name))
    ((atom ids)
     (when (and (consp body) (integerp (first body)))
       (let ((all (cons ids (loop for b in body while (integerp b) collect b))))
         (%227-fail "~a takes several ids as one list: write (~a (~{~s~^ ~}) ...), not (~a ~{~s~^ ~} ...).  One id per dimension goes in a list; a single id (the linear id) is written bare."
                    form-name form-name all form-name all)))
     (log:debug "227: ~a one id ~s" form-name ids)
     (values :one ids))
    ((%227-names-a-call-p (first ids))
     (%227-fail "~a: ~s would read as ~d per-dimension ids, because a list of ids gives one id per dimension, and ~s names a function.  A computed id goes in a list of its own: (~a (~s) ...)."
                form-name ids (length ids) (first ids) form-name ids))
    ((= (length ids) 1)
     (log:debug "227: ~a one id ~s (listed)" form-name (first ids))
     (values :one (first ids)))
    ((<= 2 (length ids) 3)
     (log:debug "227: ~a per-dimension ids ~s" form-name ids)
     (values :per-dim ids))
    (t
     (%227-fail "~a takes 1 to 3 ids (a launch has at most three dimensions), got ~d: ~s."
                form-name (length ids) ids))))

;; src/macros.lisp -- 227: supersedes the copy above (refusal via %227-fail).
(defun %227-warp-lane-id (lane)
  "Endeavour 227.  The lane expression of (when-thread-in-warp-is LANE ...): an atom, or the one element
   of a one-element list (a computed lane in a list of its own, ((- n 1))).  Lanes are numbered in one
   dimension, so a longer list is refused."
  (cond ((atom lane) lane)
        ((= (length lane) 1) (first lane))
        (t (%227-fail "when-thread-in-warp-is: a warp lane is a single id, got ~s.  Lanes are numbered in one dimension, so there are no per-dimension ids; a computed lane goes in a list of its own, ((- n 1))."
                      lane))))

;; src/macros.lisp -- 227: supersedes the copy above (refusals via %227-fail).
(defun %227-check-last-workgroup-bindings (bindings)
  "Endeavour 227.  Refuses a when-is-last-workgroup BINDINGS that is not () or a list of 1 to 3 names."
  (unless (listp bindings)
    (%227-fail "when-is-last-workgroup names its bindings in a list: write (when-is-last-workgroup (~s) ...) to bind the elected workgroup's linear id, or () to bind nothing."
               bindings))
  (unless (and (<= (length bindings) 3)
               (every (lambda (b) (and (symbolp b) b (not (keywordp b)))) bindings))
    (%227-fail "when-is-last-workgroup takes () or a list of 1 to 3 names -- (wg) for the elected workgroup's linear id, (gx gy) or (gx gy gz) for its per-dimension ids -- got ~s."
               bindings))
  t)

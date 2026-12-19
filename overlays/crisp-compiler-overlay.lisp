;;;; HOT-PATCH OVERLAY for CRISP.COMPILER
;;;;
;;;; INSTRUCTIONS:
;;;; 1. APPEND new/fixed function definitions to the end of this file.
;;;; 2. Add a comment naming the original file (e.g. ;; src/compiler.lisp).
;;;; 3. Do not modify the original file in src/ until cleanup time.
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
;;;; Endeavour 225, step 2 -- op-bit-reverse.  tests/spec/225-fft/fft.md.
;;;; Design doc, chapter "Bit twiddling": (op-bit-reverse x) reverses x's bits.
;;;; ======================================================================

;; src/analysis/ops.lisp
(defun analyze-225-bit-reverse (expr env context location)
  "Endeavour 225 (step 2): (op-bit-reverse x) -- the bits of integer X in reverse order (bit 0 swaps
   with the top bit), the result of X's own type.  ONE instruction: llvm.bitreverse, which is PTX
   brev.b32 / brev.b64 and SPIR-V OpBitReverse.  The radix-2 FFT's bit-reversed index of i over
   B bits is (shift-right (op-bit-reverse i) (- width B)) -- the prelude's reverse-index."
  (let ((args (rest expr)))
    (unless (= (length args) 1)
      (error 'crisp-compiler-error
             :message (format nil "op-bit-reverse takes 1 argument; got ~a" (length args))
             :source-location location))
    (let* ((node (analyze-expression (first args) env context (append location (list 1))))
           (ty (get-single-value-type node)))
      (unless (%185-int-category-p ty)
        (error 'crisp-compiler-error
               :message (format nil "op-bit-reverse: the operand must be an integer; got ~(~a~)" ty)
               :source-location location))
      (log:debug "225: op-bit-reverse on a ~(~a~)" ty)
      (make-semantic-hw-op :op '%225-bit-reverse :type ty :args (list node)
                           :source-location location))))

;; src/codegen.lisp
(defmethod %hw-lower ((op (eql '%225-bit-reverse)) builder module arg-vals arg-types result-type)
  "op-bit-reverse (endeavour 225): llvm.bitreverse.iN.  Behind the same helper as popcount
   (%185-helper-call): noinline on SPIR-V, where inline integer bodies gave the BMG wrong lanes
   (BUG 120 family); inlined on PTX."
  (declare (ignore result-type))
  (multiple-value-bind (cat bits lanes) (%hw-type-parts (first arg-types))
    (let ((ity (%hw-int-llvm-type bits lanes))
          (iname (format nil "llvm.bitreverse.~a" (%hw-intrinsic-suffix cat bits lanes nil))))
      (log:debug "225: lowering op-bit-reverse to ~a" iname)
      (%185-helper-call builder module (format nil "__crisp_bitreverse_~(~a~)" (first arg-types)) ity arg-vals
                        (lambda (b params) (%hw-call b module iname ity params "bitreverse"))))))

;; src/analysis/ops.lisp  (REPLACES %185-register-math-op-analyzers: adds endeavour 225's op-bit-reverse)
(defun %185-register-math-op-analyzers ()
  "Registers analyze-185-math-op under every *185-math-op-names* name, in both :crisp-language
   and :crisp.compiler.  Called from register-ops-analyzers.
   Endeavour 211: also analyze-211-shift-op under every *211-shift-op-names* name.
   Endeavour 212: also analyze-212-vote-op under every *212-vote-op-names* name.
   Endeavour 225: also analyze-225-bit-reverse under OP-BIT-REVERSE."
  (let ((cl-pkg (find-package :crisp-language))
        (cc-pkg (find-package :crisp.compiler)))
    (dolist (name *185-math-op-names*)
      (setf (gethash (intern name cl-pkg) *expression-analyzers*) 'analyze-185-math-op)
      (setf (gethash (intern name cc-pkg) *expression-analyzers*) 'analyze-185-math-op))
    ;; P2: the integer bit operations
    (dolist (name *185-bit-op-names*)
      (setf (gethash (intern name cl-pkg) *expression-analyzers*) 'analyze-185-bit-op)
      (setf (gethash (intern name cc-pkg) *expression-analyzers*) 'analyze-185-bit-op))
    ;; Endeavour 211: shifts and rotates, count modulo the width
    (dolist (name *211-shift-op-names*)
      (setf (gethash (intern name cl-pkg) *expression-analyzers*) 'analyze-211-shift-op)
      (setf (gethash (intern name cc-pkg) *expression-analyzers*) 'analyze-211-shift-op))
    ;; Endeavour 212: the warp votes
    (dolist (entry *212-vote-op-names*)
      (setf (gethash (intern (car entry) cl-pkg) *expression-analyzers*) 'analyze-212-vote-op)
      (setf (gethash (intern (car entry) cc-pkg) *expression-analyzers*) 'analyze-212-vote-op))
    ;; Endeavour 225: op-bit-reverse
    (setf (gethash (intern "OP-BIT-REVERSE" cl-pkg) *expression-analyzers*) 'analyze-225-bit-reverse)
    (setf (gethash (intern "OP-BIT-REVERSE" cc-pkg) *expression-analyzers*) 'analyze-225-bit-reverse))
  (%register-accum-analyzers))


;; src/compiler.lisp
(defun %225-module-uses-bitreverse-p (module)
  "Endeavour 225: T if MODULE declares the llvm.bitreverse intrinsic (op-bit-reverse) -- used to add
   --spirv-ext=+SPV_KHR_bit_instructions only when needed, as %module-uses-coop-matrix-p does for
   its extension."
  (let ((fn (crisp.llvm-bindings::llvm-get-first-function module)))
    (loop until (cffi:null-pointer-p fn) do
      (let ((name (crisp.llvm-bindings::llvm-get-value-name fn)))
        (when (and name (search "llvm.bitreverse" name))
          (log:debug "225: ~a uses llvm.bitreverse -> SPV_KHR_bit_instructions" name)
          (return-from %225-module-uses-bitreverse-p t)))
      (setf fn (crisp.llvm-bindings::llvm-get-next-function fn)))
    nil))

;; src/compiler.lisp  (REPLACES compile-to-spirv: adds SPV_KHR_bit_instructions for op-bit-reverse)
(defun compile-to-spirv (module output-path &key debug-p)
  "Compiles an LLVM Module to SPIR-V via opt (full -O3) -> llvm-as -> llvm-spirv."
  (let* ((base-path (uiop:pathname-directory-pathname output-path))
         (name (pathname-name output-path))
         (ll-file     (merge-pathnames (format nil "~a.temp.ll" name) base-path))
         (ll-opt-file (merge-pathnames (format nil "~a.opt.ll"  name) base-path))
         (bc-file     (merge-pathnames (format nil "~a.temp.bc" name) base-path))
         (spv-file output-path))
    (%remove-dead-array-returning-functions module)
    (llvm-set-target module "spir64-unknown-unknown")
    (when (or (%module-uses-native-builtin-p module)
              (%module-uses-async-copy-builtin-p module))
      (%emit-opencl-version-metadata module))
    (let* ((ir (cffi:foreign-string-to-lisp (llvm-print-module-to-string module)))
           (ir-with-metadata (inject-spir-kernel-metadata ir)))
      (with-open-file (stream ll-file :direction :output :if-exists :supersede)
        (write-string ir-with-metadata stream)))
    (let* ((opt-ok        (%run-opt-pipeline ll-file ll-opt-file +spv-opt-pipeline+))
           (llvm-as-input (if opt-ok ll-opt-file ll-file)))
      ;; ARM A: -O3 has just discarded the decorations codegen attached, so put them back on
      ;; the FINAL address arithmetic.  Inert unless CRISP_CACHE_CONTROL is set.
      (%inject-cache-control-decorations llvm-as-input)
      ;; Endeavour 192: :cache hints -> CacheControl{Load,Store}INTEL on the post-opt IR.
      (%apply-cache-hints-to-ll llvm-as-input :spirv)
      (let ((tool (resolve-tool-executable "llvm-as")))
        (run-tool-command
         (list tool (namestring llvm-as-input) "-o" (namestring bc-file))
         :log-prefix "[SPIR-V] ")))
    (let* ((tool (resolve-tool-executable "llvm-spirv"))
           (debug-flags (if debug-p '("--spirv-debug-info-version=ocl-100") nil))
           (ext-flags (append '("--spirv-ext=+SPV_EXT_shader_atomic_float_add")
                              (when (%ll-uses-fp16-atomic-fadd-p
                                     (if (probe-file ll-opt-file) ll-opt-file ll-file))
                                '("--spirv-ext=+SPV_EXT_shader_atomic_float16_add"))
                              ;; Endeavour 175: a FLOAT atomic min/max needs its own extension.
                              ;; Without it llvm-spirv exits 18 on any kernel using atomic-min! /
                              ;; atomic-max! on floats -- i.e. every grid-reduce-atomic! with
                              ;; #'min or #'max.
                              (when (%175-ll-uses-float-atomic-minmax-p
                                     (if (probe-file ll-opt-file) ll-opt-file ll-file))
                                '("--spirv-ext=+SPV_EXT_shader_atomic_float_min_max"))
                              (when (%module-uses-coop-matrix-p module)
                                '("--spirv-ext=+SPV_KHR_cooperative_matrix"))
                              (when (%module-uses-2d-block-io-p module)
                                '("--spirv-ext=+SPV_INTEL_2d_block_io"))
                              (when (%module-uses-subgroup-mma-p module)
                                '("--spirv-ext=+SPV_INTEL_subgroup_matrix_multiply_accumulate"))
                              (when (%module-uses-split-barrier-p module)
                                '("--spirv-ext=+SPV_INTEL_split_barrier"))
                              (when (%module-uses-bfloat-p module)
                                '("--spirv-ext=+SPV_KHR_bfloat16"))
                              ;; Endeavour 225: op-bit-reverse -> llvm.bitreverse.  Without this the
                              ;; translator EMULATES it (a 23-instruction swap network per call);
                              ;; with it, one OpBitReverse.  The BMG driver accepts it (225 step 2).
                              (when (%225-module-uses-bitreverse-p module)
                                '("--spirv-ext=+SPV_KHR_bit_instructions"))
                              (when (or (and (%cache-control-spec)
                                             (%module-uses-coop-matrix-p module))
                                        ;; Endeavour 192: :cache hints decorated the IR.
                                        (%ll-uses-cache-control-decorations-p
                                         (if (probe-file ll-opt-file) ll-opt-file ll-file)))
                                '("--spirv-ext=+SPV_INTEL_cache_controls"))))
           (flags (append debug-flags ext-flags)))
      (run-tool-command
       (append (list tool) flags (list (namestring bc-file) "-o" (namestring spv-file)))
       :log-prefix "[SPIR-V] "))
    (unless debug-p
      (when (probe-file ll-file)     (delete-file ll-file))
      (when (probe-file ll-opt-file) (delete-file ll-opt-file))
      (when (probe-file bc-file)     (delete-file bc-file)))
    (log:info "Generated SPIR-V: ~a" spv-file)))


;; src/analysis/core.lisp  (REPLACES %try-parse-typed-literal: a D literal is read as a double, BUG 205)
(defun %try-parse-typed-literal (expr location)
  "If EXPR is a symbol whose name matches <integer><suffix> or <number><suffix>,
   returns a semantic-literal node with the appropriate Crisp type and value.
   Suffixes (symbols are already upcased by the SBCL reader):
     BF -> bfloat16   UC -> uchar   UL -> ulong   US -> ushort
     U  -> uint       S  -> short   L  -> long     C  -> char
     H  -> half       F  -> float   D  -> double
   Multi-character suffixes are tested first to avoid BF matching F,
   UL matching L, etc.  Returns NIL if EXPR does not match."
  (unless (symbolp expr)
    (return-from %try-parse-typed-literal nil))
  ;; Endeavour 219: the bool literals.  TRUE / FALSE are reserved words (a literal wins over any
  ;; variable of that name).  (A bare T is refused in analyze-expression, only when no variable is
  ;; named T -- 194/07 binds one.)
  (let ((name (symbol-name expr)))
    (cond
      ((string= name "TRUE")
       (return-from %try-parse-typed-literal
         (make-semantic-literal :value-type 'bool :value 1 :source-location location)))
      ((string= name "FALSE")
       (return-from %try-parse-typed-literal
         (make-semantic-literal :value-type 'bool :value 0 :source-location location)))))
  (let ((name (symbol-name expr)))
    (flet ((try-int (suffix type)
             (let ((slen (length suffix)))
               (when (and (> (length name) slen)
                          (string= name suffix :start1 (- (length name) slen)))
                 (let ((num-str (subseq name 0 (- (length name) slen))))
                   (multiple-value-bind (val end)
                       (parse-integer num-str :junk-allowed t)
                     (when (and val (= end (length num-str)))
                       (log:debug "%try-parse-typed-literal: ~a -> (~a ~a)" name type val)
                       (make-semantic-literal :value-type type
                                              :value val
                                              :source-location location)))))))
           (try-float (suffix type)
             (let ((slen (length suffix)))
               (when (and (> (length name) slen)
                          (string= name suffix :start1 (- (length name) slen)))
                 (let* ((num-str (subseq name 0 (- (length name) slen)))
                        ;; Endeavour 225 (BUG 205): the digits of a D literal are read as a
                        ;; DOUBLE.  Read with the default format (single-float), 2*pi became
                        ;; 0d401921FB60000000 -- float precision widened -- for every 1.5d.
                        (val (ignore-errors
                               (let ((v (let ((*read-default-float-format*
                                                (if (eq type 'double) 'double-float
                                                    *read-default-float-format*)))
                                          (with-input-from-string (in num-str)
                                            (read in nil nil)))))
                                 (when (realp v) v)))))
                   (when val
                     (log:debug "%try-parse-typed-literal: ~a -> (~a ~a)" name type val)
                     (make-semantic-literal :value-type type
                                            :value val
                                            :source-location location)))))))
      ;; Multi-char suffixes first to prevent substring ambiguity
      (or (try-float "BF" 'bfloat16)
          (try-int   "UC" 'uchar)
          (try-int   "UL" 'ulong)
          (try-int   "US" 'ushort)
          (try-int   "U"  'uint)
          (try-int   "S"  'short)
          (try-int   "L"  'long)
          (try-int   "C"  'char)
          (try-float "H"  'half)
          (try-float "F"  'float)
          (try-float "D"  'double)))))


;; src/compiler.lisp
(defparameter *225-fft-prelude-forms* (%224-read-prelude "src/prelude/fft.crisp")
  "Endeavour 225: the forms of src/prelude/fft.crisp (cis, twiddle, fft-butterfly, reverse-index),
   read at load time.  Evaluated after complex.crisp, which they use.")

;; src/compiler.lisp  (REPLACES %224-register-builtin-complex: also registers the FFT prelude, 225)
(defun %224-register-builtin-complex ()
  "Endeavour 224: registers the built-in complex numbers -- the (complex T) struct template and its
   function templates -- by evaluating *224-complex-prelude-forms*.  Templates compile nothing until
   instantiated, so a kernel that does not use complex is unchanged.  The redefinition warnings for
   the GEN- / -TYPE helper macros (each initialize-compiler redefines them) are muffled.  Then the
   struct operator dispatch (%224-install-struct-operator-dispatch), which the reset un-did.
   Endeavour 225: then the FFT building blocks, *225-fft-prelude-forms* -- templates too."
  (let ((*package* (find-package :crisp-language)))
    (handler-bind ((warning #'muffle-warning))
      (dolist (form *224-complex-prelude-forms*)
        (eval form))
      (dolist (form *225-fft-prelude-forms*)
        (eval form))))
  ;; Steps 3 / 4: an operator or math function with a struct operand calls S-<word>.
  (%224-install-struct-operator-dispatch)
  (log:debug "224: built-in complex registered (~d prelude forms); 225: FFT prelude (~d forms)"
             (length *224-complex-prelude-forms*) (length *225-fft-prelude-forms*)))


;; src/analysis/structs.lisp
(defun %225-uninstantiated-template-constructor-p (op)
  "Endeavour 225 (BUG 206): T when OP is MAKE-X%DISPATCH -- the constructor alias of struct template
   X, which (make-x ...) expands to -- and no overload of it exists yet (no instance of X has been
   made in this compilation), while X itself is a registered template.  Such a call is a template
   instantiation waiting for its argument types, not an unknown form."
  (and (symbolp op)
       (alexandria:ends-with-subseq "%DISPATCH" (symbol-name op))
       (null (gethash op *function-table*))
       (let ((tname (%resolve-template-name op)))
         (and tname (gethash tname *template-registry*) t))))

;; src/analysis/structs.lisp  (REPLACES analyze-incomplete-type-accessor: BUG 206 pre-step)
(defun analyze-incomplete-type-accessor (op expr env context location)
  "Attempts to resolve a call like (color~ obj) where obj is (shirt :color :blue).
   Returns a semantic-node (literal) if resolved, or NIL if not applicable.

   Fix: float values now return value-type 'float instead of 'quote.
   Endeavour 222: (m~ sv [i]) on a soa-vector is a member access (%222-soa-member-access).
   Endeavour 225 (BUG 206): first, a template struct's constructor before any instance of it
   (%225-uninstantiated-template-constructor-p) is analyzed as a template function call."
  ;; Endeavour 225 (BUG 206): (make-complex ...) in a kernel where nothing has instantiated
  ;; (complex T) yet.  make-complex expands to MAKE-COMPLEX%DISPATCH, whose overloads exist only
  ;; once an instance does, so analyze-expression's call cases fell through to "Unsupported form".
  ;; Send it to analyze-function-call, whose type checker instantiates the template from the
  ;; argument types (ensure-template-instantiation maps the %DISPATCH name back to the template).
  (when (%225-uninstantiated-template-constructor-p op)
    (log:debug "225: ~a before any instance of its template -- analyzing as a template call" op)
    (return-from analyze-incomplete-type-accessor
      (analyze-function-call op expr env context location)))
  (let ((op-name (symbol-name op)))
    (when (and (> (length op-name) 1) (alexandria:ends-with #\~ op-name))
          (let* ((member-name (intern (string-trim "~" op-name) (symbol-package op)))
                 (obj-expr (second expr)))
            (when obj-expr
                  (let* ((obj-node (analyze-expression obj-expr env context (append location '(1))))
                         (obj-type (semantic-node-type obj-node)))
                    ;; Endeavour 222: a member of a soa-vector's element struct.
                    (let ((soa (%222-soa-member-access op member-name expr obj-type env context location)))
                      (when soa (return-from analyze-incomplete-type-accessor soa)))
                    (when (and (consp obj-type) (valid-type-p obj-type))
                          (let* ((canon (canonicalize-type-specifier obj-type))
                                 (base (first canon))
                                 (params (rest canon)))
                            (log:info "  ObjType: ~s Canon: ~s Params: ~s" obj-type canon params)
                            (when (or (gethash base *crisp-structs*) (gethash base *crisp-types*))
                                  (let ((kw (intern (symbol-name member-name) "KEYWORD")))
                                    (let ((val (getf params kw)))
                                      (when val
                                            (cond
                                             ((keywordp val) (make-semantic-literal :value-type 'keyword :value val :source-location location))
                                             ((symbolp val)  (make-semantic-literal :value-type 'symbol  :value val :source-location location))
                                             ((integerp val) (make-semantic-literal :value-type 'int     :value val :source-location location))
                                             ((floatp val)   (make-semantic-literal :value-type 'float   :value val :source-location location))
                                             (t (make-semantic-literal :value-type 'quote :value val :source-location location)))))))))))))))


;; src/types/validation.lisp
(defun %225-ensure-template-struct-instantiated (type)
  "Endeavour 225 (BUG 206): when TYPE is a template struct instance such as (complex float) whose
   struct is not defined yet -- no parameter or earlier form of the kernel made one -- instantiate
   it now through %resolve-template-struct-name (as a parameter's type is).  A kernel whose first
   complex value is a scratch tile, which every fft! kernel can be, otherwise fails: (real~ tile i)
   is not recognized as a member access.  Anything else, or an instance that exists, is left alone."
  (when (and (consp type) (symbolp (first type))
             (ignore-errors (%template-struct-type-spec-p type)))
    (let ((mangled (ignore-errors (mangle-template-struct-name (first type) (rest type)))))
      (unless (and mangled (find-struct-definition-by-name mangled))
        (log:debug "225: instantiating ~s for its first use (a scratch tile)" type)
        (%resolve-template-struct-name type)))))

;; src/analysis/structs.lisp  (REPLACES analyze-scratch-tensor-expression: BUG 206 pre-step)
(defun analyze-scratch-tensor-expression (expr env context location)
  "Analyzes a (make-scratch-{vector,matrix,tensor} ...) expression.
   Stores canonical-list type in *implicit-arg-map* and size-expr in
   *implicit-scratch-size-expr-map*.
   Endeavour 225 (BUG 206): a template-struct element type is instantiated first."
  (declare (ignore env))
  (let* ((op (first expr))
         (args (rest expr)))

    (unless args
      (error "Malformed ~a form: expected at least a type argument." op))

    (let ((canonical-spec (%scratch-tensor-canonical-spec op args)))
      (unless canonical-spec
        (error "Could not resolve type spec for ~a form: ~a" op expr))
      ;; Endeavour 225 (BUG 206): a tile of a template struct, (complex float), may be the first use
      ;; of that instance in the kernel; instantiate it now, as a parameter's type would be, or a
      ;; member access on the tile (real~ tile i) is not recognized.
      (%225-ensure-template-struct-instantiated (and (consp canonical-spec) (second canonical-spec)))

      ;; Register in *implicit-arg-map* if not already there (single-pass or two-pass pass 2).
      (let* ((fn-name (compiler-context-current-compiling-function context))
             (implicit-name (or (compiler-context-current-binding-name context) '__storage))
             (existing (gethash fn-name *implicit-arg-map*))
             (size-expr (%extract-scratch-size-expr op args)))
        (if existing
            (log:warn "Structs: implicit-arg-map already has entries for ~a: ~a (adding ~a)"
                      fn-name existing implicit-name)
            (progn
              (log:warn "Structs: Detected ~a in ~a (implicit name: ~a, type: ~a, size-expr: ~a)"
                        op fn-name implicit-name canonical-spec size-expr)
              (setf (gethash fn-name *implicit-arg-map*)
                    (list (cons implicit-name canonical-spec)))
              (when size-expr
                (setf (gethash implicit-name *implicit-scratch-size-expr-map*) size-expr)))))

      (unless (valid-parameterized-type-p canonical-spec)
        (error "Failed to instantiate template for ~a (from ~a)" canonical-spec expr))

      (log:debug "analyze-scratch-tensor-expression: ~a -> ~a" op canonical-spec)

      (make-semantic-literal :value-type canonical-spec
                             :value nil
                             :source-location location))))

;; src/types/validation.lisp  (REPLACES %check-soa-vector-element: BUG 206 pre-step)
(defun %check-soa-vector-element (element-type spec)
  "Endeavour 222 (D6): signals crisp-compiler-error unless ELEMENT-TYPE is a def-struct whose
   members are all scalars or small vectors.  An element we cannot resolve yet (a template
   parameter, a templated struct, a struct registered later) is let through: it is checked
   again when the type is used.
   Endeavour 225 (BUG 206): a template-struct element is instantiated first, so it resolves."
  ;; Endeavour 225 (BUG 206): a template-struct element, (complex float), is instantiated here --
  ;; make-scratch-soa-vector (a macro) calls this first, before it lays the struct out.
  (%225-ensure-template-struct-instantiated element-type)
  (let* ((resolved (if (symbolp element-type)
                       (or (ignore-errors (resolve-type-alias element-type)) element-type)
                       element-type))
         (entry    (and (symbolp resolved) (%soa-type-entry resolved)))
         (category (and entry (crisp-type-category entry))))
    (log:debug "222: soa-vector element ~s -> ~s category ~s" element-type resolved category)
    (cond
      ((null entry) nil)
      ((eq category :struct) (%check-soa-vector-members resolved spec))
      (t
       (error 'crisp-compiler-error
              :message (format nil "soa-vector element type must be a def-struct: ~(~a~) is ~a, in ~a"
                               element-type
                               (case category
                                 (:record "a def-record")
                                 (:device-vector "a small vector")
                                 ((:float :signed-int :unsigned-int) "a scalar")
                                 (t "not a struct"))
                               (let ((*package* (find-package :crisp-language)))
                                 (string-downcase (write-to-string spec :pretty nil)))))))))


;; src/autodiff.lisp  (REPLACES %185-math-backward: OP-BIT-REVERSE joins the integer ops, endeavour 225)
(defun %185-math-backward (v expr emit-fn local-adj-fn)
  "Backward rules for the endeavour-185 P1 ops, matched by NAME.  Returns T when EXPR is one of
   them (the clause handled it), else NIL.
   Endeavour 206: %mf-block-scale is a constant and %mf-ste is straight-through."
  (flet ((local-adj (x) (funcall local-adj-fn x))
         (emit (x) (funcall emit-fn x))
         (sym (n) (%185-crisp-sym n)))
    (let ((op (car expr)))
      (cond
        ;; Endeavour 206: (%mf-block-scale ..) is a constant; (%mf-ste NAME X SV) passes V's adjoint to X.
        ((%185-op-named-p op "%MF-BLOCK-SCALE") t)
        ((%185-op-named-p op "%MF-STE")
         (let ((x (third expr)))
           (when (symbolp x)
             (funcall emit-fn `(set! ,(funcall local-adj-fn x)
                                     (+ ,(funcall local-adj-fn x) ,(funcall local-adj-fn v)))))
           t))
        ((and (%qint-narrowing-target op) (= (length expr) 2)) ; endeavour 205: a raw cast truncates
         (when (symbolp (cadr expr))           ; here, not the skip list: q-int ends in INT, a silent zero
           (error 'crisp-compiler-error
                  :message (format nil "(~(~a~) ~(~a~)): a raw cast has no gradient.  Use (~(~a~) x scale) or (~(~a~) acc multiplier)."
                                   op (cadr expr) op op)))
         t)
        ((or (%185-op-named-p op "MAX") (%185-op-named-p op "MIN")) ; endeavour 205: follows the winner
         (let* ((a (cadr expr)) (b (caddr expr)) (v-adj (local-adj v))
                (ge (%185-crisp-sym ">=")) (lt (%185-crisp-sym "<"))
                (if-sym (%185-crisp-sym "IF"))
                (a-wins (if (%185-op-named-p op "MAX") `(,ge ,a ,b) `(,lt ,a ,b)))
                (a-share `(%q-raw-float (,if-sym ,a-wins 1 0) ,v-adj))
                (b-share `(%q-raw-float (,if-sym ,a-wins 0 1) ,v-adj)))
           (when (symbolp a) (emit `(set! ,(local-adj a) (+ ,(local-adj a) (* ,a-share ,v-adj)))))
           (when (symbolp b) (emit `(set! ,(local-adj b) (+ ,(local-adj b) (* ,b-share ,v-adj)))))
           t))
        ((and (%qint-narrowing-target op) (= (length expr) 3)) ; endeavour 205: straight-through
         (let ((x (cadr expr)) (y (caddr expr)) (q (%qint-narrowing-target op)) (v-adj (local-adj v)))
           (when (symbolp x)
             (emit `(set! ,(local-adj x) (+ ,(local-adj x) (* (%q-ste :value ,q ,x ,y) ,v-adj)))))
           (when (symbolp y)
             (emit `(set! ,(local-adj y) (+ ,(local-adj y) (* (%q-ste :scale ,q ,x ,y) ,v-adj)))))
           t))
        ((and (%185-op-named-p op "TO-FLOAT") (= (length expr) 3)) ; endeavour 205: scale * q is exact
         (let ((q (cadr expr)) (s (caddr expr)) (v-adj (local-adj v)))
           (when (symbolp q) (emit `(set! ,(local-adj q) (+ ,(local-adj q) (* ,s ,v-adj)))))
           (when (symbolp s) (emit `(set! ,(local-adj s) (+ ,(local-adj s) (* (%q-raw-float ,q ,s) ,v-adj)))))
           t))
        ((%185-op-named-p op "SQRT")            ; d/da sqrt(a) = 0.5 / sqrt(a)
         (let ((a (cadr expr)) (v-adj (local-adj v)))
           (when (symbolp a)
             (emit `(set! ,(local-adj a) (+ ,(local-adj a) (* (/ 0.5 (,(sym "SQRT") ,a)) ,v-adj)))))
           t))
        ((%185-op-named-p op "RSQRT")           ; d/da a^-1/2 = -0.5 rsqrt(a) / a
         (let ((a (cadr expr)) (v-adj (local-adj v)))
           (when (symbolp a)
             (emit `(set! ,(local-adj a) (+ ,(local-adj a) (* (* -0.5 (/ (,(sym "RSQRT") ,a) ,a)) ,v-adj)))))
           t))
        ((%185-op-named-p op "TANH")            ; d/da tanh(a) = 1 - tanh(a)^2
         (let ((a (cadr expr)) (v-adj (local-adj v)))
           (when (symbolp a)
             (emit `(set! ,(local-adj a) (+ ,(local-adj a) (* (- 1.0 (* (,(sym "TANH") ,a) (,(sym "TANH") ,a))) ,v-adj)))))
           t))
        ((%185-op-named-p op "ERF")             ; d/da erf(a) = 2/sqrt(pi) exp(-a^2)
         (let ((a (cadr expr)) (v-adj (local-adj v)))
           (when (symbolp a)
             (emit `(set! ,(local-adj a) (+ ,(local-adj a) (* (* 1.1283791670955126 (exp (- 0.0 (* ,a ,a)))) ,v-adj)))))
           t))
        ((%185-op-named-p op "EXP2")            ; d/da 2^a = ln2 2^a
         (let ((a (cadr expr)) (v-adj (local-adj v)))
           (when (symbolp a)
             (emit `(set! ,(local-adj a) (+ ,(local-adj a) (* (* 0.6931471805599453 (,(sym "EXP2") ,a)) ,v-adj)))))
           t))
        ((%185-op-named-p op "ABS")             ; d/da |a| = sign(a)  (0 at 0)
         (let ((a (cadr expr)) (v-adj (local-adj v)))
           (when (symbolp a)
             (emit `(set! ,(local-adj a) (+ ,(local-adj a)
                                            (* (- (to-float (> ,a 0.0)) (to-float (< ,a 0.0))) ,v-adj)))))
           t))
        ((%185-op-named-p op "CLAMP")           ; x passes through inside [lo,hi]; lo below; hi above
         (destructuring-bind (x lo hi) (cdr expr)
           (let ((v-adj (local-adj v)))
             (when (symbolp x)
               (emit `(set! ,(local-adj x) (+ ,(local-adj x) (* (to-float (* (>= ,x ,lo) (<= ,x ,hi))) ,v-adj)))))
             (when (symbolp lo)
               (emit `(set! ,(local-adj lo) (+ ,(local-adj lo) (* (to-float (< ,x ,lo)) ,v-adj)))))
             (when (symbolp hi)
               (emit `(set! ,(local-adj hi) (+ ,(local-adj hi) (* (to-float (> ,x ,hi)) ,v-adj)))))
             t)))
        ((%185-op-named-p op "+!")              ; endeavour 203: on the basic types +! is +
         (let* ((a (cadr expr)) (b (caddr expr)) (v-adj (local-adj v)))
           (when (symbolp a) (emit `(set! ,(local-adj a) (+ ,(local-adj a) ,v-adj))))
           (when (symbolp b) (emit `(set! ,(local-adj b) (+ ,(local-adj b) ,v-adj))))
           t))
        ((%185-op-named-p op "-!")              ; endeavour 203: on the basic types -! is -
         (let* ((a (cadr expr)) (b (caddr expr)) (v-adj (local-adj v)))
           (when (symbolp a) (emit `(set! ,(local-adj a) (+ ,(local-adj a) ,v-adj))))
           (when (symbolp b) (emit `(set! ,(local-adj b) (- ,(local-adj b) ,v-adj))))
           t))
        ((%185-op-named-p op "WIDEN")           ; endeavour 203: the identity on basic types
         (let ((a (cadr expr)) (v-adj (local-adj v)))
           (when (symbolp a) (emit `(set! ,(local-adj a) (+ ,(local-adj a) ,v-adj))))
           t))
        ((%185-op-named-p op "*!")              ; D6: *! is *
         (let* ((a (cadr expr)) (b (caddr expr)) (v-adj (local-adj v)))
           (when (symbolp a) (emit `(set! ,(local-adj a) (+ ,(local-adj a) (* (%q-raw-float ,b ,v-adj) ,v-adj)))))
           (when (symbolp b) (emit `(set! ,(local-adj b) (+ ,(local-adj b) (* (%q-raw-float ,a ,v-adj) ,v-adj)))))
           t))
        ;; P2 + P0: integer results carry no gradient -- the bit operations, and floor / ceil /
        ;; round (float -> int rounding is piecewise constant: derivative 0 almost everywhere).
        ((some (lambda (n) (%185-op-named-p op n))
               '("ASH" "LOGAND" "LOGIOR" "LOGXOR" "LOGNOT" "POPCOUNT" "FLOOR" "CEIL" "ROUND" "TO-SAT"
                 "SHIFT-LEFT" "SHIFT-RIGHT" "ROTATE-LEFT" "ROTATE-RIGHT"     ; endeavour 211
                 "WARP-BALLOT" "WARP-ANY?" "WARP-ALL?"                  ; endeavour 212: a mask / a 0-1 int
                 "OP-BIT-REVERSE"))                                     ; endeavour 225: a permuted integer
         t)
        (t nil)))))


;;;; ----------------------------------------------------------------------
;;;; Endeavour 225 (BUGs 203, 204) -- A|D of member accesses on struct scratch tiles.
;;;; 223 splits a scratch soa-vector of a struct into one scratch VECTOR per member before the
;;;; backward walk.  The same split serves an AoS tile (make-scratch-vector S n): scratch is
;;;; private to the kernel, so the backward kernel may lay it out as it likes.  And a template
;;;; struct, (complex float), is resolved to its instance struct so it qualifies too.
;;;; ----------------------------------------------------------------------

;; src/autodiff.lisp
(defun %225-scratch-struct-name (type)
  "Endeavour 225 (BUGs 203, 204): the def-struct symbol a scratch tile of element TYPE holds -- TYPE
   itself when it names a struct, or the instance struct (COMPLEX_FLOAT) of a template instance
   such as (complex float), instantiated on demand (BUG 206) -- or NIL when TYPE is not a struct
   (float, ulong, :match-workgroup-size, ...)."
  (cl:cond
    ((and (symbolp type) type (not (keywordp type))
          (ignore-errors (find-struct-definition-by-name type)))
     type)
    ((and (consp type) (symbolp (first type))
          (ignore-errors (%template-struct-type-spec-p type)))
     (%225-ensure-template-struct-instantiated type)
     (let ((m (ignore-errors (mangle-template-struct-name (first type) (rest type)))))
       (and m (ignore-errors (find-struct-definition-by-name m)) m)))
    (t nil)))

;; src/autodiff.lisp  (REPLACES %223-scratch-soa-ctor-parts: AoS tiles and template structs, 225)
(defun %223-scratch-soa-ctor-parts (form)
  "Endeavour 223: (values STRUCT N ADDRESS-SPACE) when FORM constructs a scratch soa-vector --
   (make-scratch-soa-vector S N [:address-space AS]) as written, or its expansion
   (%soa-over-scratch S AS N (make-scratch-vector ..)) -- with N an integer.  Otherwise NIL.
   Endeavour 225: also an AoS scratch tile of a struct, (make-scratch-vector S N [:address-space
   AS]) (BUG 203), and S a template instance such as (complex float), returned as its instance
   struct COMPLEX_FLOAT (BUG 204) -- %225-scratch-struct-name.  A make-scratch-vector of a scalar
   is not a struct tile and stays NIL."
  (when (and (consp form) (symbolp (car form)) (car form))
    (let ((head (symbol-name (car form))))
      (cl:cond
        ((and (or (string= head "MAKE-SCRATCH-SOA-VECTOR")
                  (string= head "MAKE-SCRATCH-VECTOR"))          ; 225: the AoS tile
              (consp (cdr form)) (consp (cddr form))
              (integerp (third form)))
         (let ((struct (%225-scratch-struct-name (second form)))
               (as (or (getf (cdddr form) :address-space) :local)))
           (when struct
             (log:debug "225: scratch tile ~s of ~s -> struct ~s" head (second form) struct)
             (values struct (third form) as))))
        ((and (string= head "%SOA-OVER-SCRATCH")
              (= (length form) 5)
              (keywordp (third form)) (integerp (fourth form)))
         (let ((struct (%225-scratch-struct-name (second form))))
           (when struct
             (values struct (fourth form) (third form)))))
        (t nil)))))


;; src/metadata.lisp  (REPLACES collect-kernel-dependencies: implicit scratch param types too, 225)
(defun collect-kernel-dependencies (kernel-names)
  "Returns (values used-aliases used-structs) for KERNEL-NAMES: the def-type aliases and structs their
   declared parameter types reach, for the .metacrisp.

   Endeavour 220: after the original walk, every specialization of a templated alias in a declared
   parameter type, e.g. (in-vec float :compact), is NAMED (%220-name-template-alias-applications) and the
   name marked used, so :aliases carries it.  The name's target is fully expanded, so nothing further is
   needed for it; specializations inside other aliases' targets are expanded by serialize-aliases.
   Endeavour 222: a soa-vector's own record is not collected (like storage and cell).
   Endeavour 225 (BUG 203): the kernels' implicit scratch params are walked too, so a struct used only
   as a scratch tile's element is listed."
  (let ((used-aliases (make-hash-table :test 'eq))
        (used-structs (make-hash-table :test 'eq))
        (seen-types (make-hash-table :test 'equal))
        (work-list nil))

    (dolist (k-name kernel-names)
      (let ((sigs (gethash k-name *function-table*)))
        (let ((declared-types (gethash k-name *kernel-declared-signatures*)))
          (if declared-types
              (dolist (param-pair declared-types)
                (let ((t-spec (if (consp param-pair) (cdr param-pair) param-pair)))
                  (push t-spec work-list)))
              (dolist (sig sigs)
                (dolist (param-def (function-signature-parameters sig))
                  (let ((param-type (parameter-def-type param-def)))
                    (push param-type work-list)))))))
      ;; Endeavour 225 (BUG 203): the types of the kernel's IMPLICIT scratch params too.  A struct used
      ;; only as a scratch tile's element -- (make-scratch-vector sample 4) -- reached no declared
      ;; type, so :structs omitted it and nothing on the host could size the tile.
      (dolist (entry (gethash k-name *implicit-arg-map*))
        (when (and (consp entry) (cdr entry))
          (log:debug "225: ~a implicit param ~a : ~s -> struct collection" k-name (car entry) (cdr entry))
          (push (cdr entry) work-list))))

    (loop while work-list do
            (let ((type-spec (pop work-list)))
              (unless (gethash type-spec seen-types)
                (setf (gethash type-spec seen-types) t)
                (when (and (symbolp type-spec) (string-equal (symbol-name type-spec) "&OUT")))
                (cond
                 ((symbolp type-spec)
                   ;; Handle type aliases (def-type)
                   (let ((target (gethash type-spec *crisp-type-aliases*)))
                     (when target
                           (setf (gethash type-spec used-aliases) t)
                           (push target work-list)))

                   ;; Resolve derived types to their base type for struct lookup
                   ;; This ensures the base struct is included in metadata, not the derived type
                   (let* ((base-type (get-type-base type-spec))
                          ;; Package-agnostic struct lookup
                          (def-direct (gethash base-type *crisp-structs*))
                          (def-alt (when (and (not def-direct) (symbolp base-type))
                                     (gethash (intern (symbol-name base-type)
                                                      (find-package :crisp-language))
                                              *crisp-structs*)))
                          (def (or def-direct def-alt))
                          ;; Use the actual key that was found
                          (struct-key (if def-direct base-type
                                        (intern (symbol-name base-type)
                                                (find-package :crisp-language)))))
                     (when def
                           ;; Register the BASE struct, not the derived type
                           (setf (gethash struct-key used-structs) t)
                           (loop for (name m-type) in (crisp-struct-definition-members def)
                                 do (push m-type work-list)))))
                 ((consp type-spec)
                   (dolist (sub (rest type-spec))
                     (push sub work-list))
                   (let* ((canon (canonicalize-type-specifier type-spec))
                          (base (first canon))
                          (args (rest canon)))
                     (when (symbolp base)
                           (let ((mangled (mangle-template-struct-name base args)))
                             (when (and (gethash mangled *crisp-structs*)
                                        (not (string-equal (symbol-name mangled) "STORAGE"))
                                        (not (alexandria:starts-with-subseq "CELL_" (symbol-name mangled)))
                                        ;; Endeavour 222: a soa-vector is a storage handle, not a user
                                        ;; record -- its element struct is reached through its arguments.
                                        (not (alexandria:starts-with-subseq "SOA-VECTOR_" (symbol-name mangled))))
                                   (push mangled work-list))))))))))
    ;; Endeavour 220: name each specialization in a declared parameter type, and mark the name used.
    (labels ((visit (spec)
               (cond
                 ((%220-template-alias-application-p spec)
                  (let ((name (%220-name-template-alias-applications spec)))
                    (log:debug "220: ~a uses specialization ~s -> ~a" kernel-names spec name)
                    (setf (gethash name used-aliases) t)))
                 ((consp spec) (mapc #'visit spec)))))
      (dolist (k-name kernel-names)
        (let ((declared-types (gethash k-name *kernel-declared-signatures*)))
          (if declared-types
              (dolist (param-pair declared-types)
                (visit (if (consp param-pair) (cdr param-pair) param-pair)))
              (dolist (sig (gethash k-name *function-table*))
                (dolist (param-def (function-signature-parameters sig))
                  (visit (parameter-def-type param-def))))))))
    (values used-aliases used-structs)))


;; src/metadata.lisp  (REPLACES collect-kernel-dependencies -- the LIVE copy: implicit params from the signature, 225)
(defun collect-kernel-dependencies (kernel-names)
  "Returns (values used-aliases used-structs) for KERNEL-NAMES: the def-type aliases and structs their
   declared parameter types reach, for the .metacrisp.

   Endeavour 220: after the original walk, every specialization of a templated alias in a declared
   parameter type, e.g. (in-vec float :compact), is NAMED (%220-name-template-alias-applications) and the
   name marked used, so :aliases carries it.  The name's target is fully expanded, so nothing further is
   needed for it; specializations inside other aliases' targets are expanded by serialize-aliases.
   Endeavour 222: a soa-vector's own record is not collected (like storage and cell).
   Endeavour 225 (BUG 203): the kernels' implicit scratch params are walked too, so a struct used only
   as a scratch tile's element is listed."
  (let ((used-aliases (make-hash-table :test 'eq))
        (used-structs (make-hash-table :test 'eq))
        (seen-types (make-hash-table :test 'equal))
        (work-list nil))

    (dolist (k-name kernel-names)
      (let ((sigs (gethash k-name *function-table*)))
        (let ((declared-types (gethash k-name *kernel-declared-signatures*)))
          (if declared-types
              (dolist (param-pair declared-types)
                (let ((t-spec (if (consp param-pair) (cdr param-pair) param-pair)))
                  (push t-spec work-list)))
              (dolist (sig sigs)
                (dolist (param-def (function-signature-parameters sig))
                  (let ((param-type (parameter-def-type param-def)))
                    (push param-type work-list)))))))
      ;; Endeavour 225 (BUG 203): the types of the kernel's IMPLICIT scratch params too.  A struct used
      ;; only as a scratch tile's element -- (make-scratch-vector sample 4) -- reached no declared
      ;; type, so :structs omitted it and nothing on the host could size the tile.
      ;; (The signature's implicit params, the source metadata's :implicit-params is written from.)
      (dolist (sig (gethash k-name *function-table*))
        (dolist (pd (function-signature-implicit-parameters sig))
          (let ((ty (parameter-def-type pd)))
            (when ty
              (log:debug "225: ~a implicit param ~a : ~s -> struct collection"
                         k-name (parameter-def-name pd) ty)
              (push ty work-list))))))

    (loop while work-list do
            (let ((type-spec (pop work-list)))
              (unless (gethash type-spec seen-types)
                (setf (gethash type-spec seen-types) t)
                (when (and (symbolp type-spec) (string-equal (symbol-name type-spec) "&OUT")))
                (cond
                 ((symbolp type-spec)
                   ;; Handle type aliases (def-type)
                   (let ((target (gethash type-spec *crisp-type-aliases*)))
                     (when target
                           (setf (gethash type-spec used-aliases) t)
                           (push target work-list)))

                   ;; Resolve derived types to their base type for struct lookup
                   ;; This ensures the base struct is included in metadata, not the derived type
                   (let* ((base-type (get-type-base type-spec))
                          ;; Package-agnostic struct lookup
                          (def-direct (gethash base-type *crisp-structs*))
                          (def-alt (when (and (not def-direct) (symbolp base-type))
                                     (gethash (intern (symbol-name base-type)
                                                      (find-package :crisp-language))
                                              *crisp-structs*)))
                          (def (or def-direct def-alt))
                          ;; Use the actual key that was found
                          (struct-key (if def-direct base-type
                                        (intern (symbol-name base-type)
                                                (find-package :crisp-language)))))
                     (when def
                           ;; Register the BASE struct, not the derived type
                           (setf (gethash struct-key used-structs) t)
                           (loop for (name m-type) in (crisp-struct-definition-members def)
                                 do (push m-type work-list)))))
                 ((consp type-spec)
                   (dolist (sub (rest type-spec))
                     (push sub work-list))
                   (let* ((canon (canonicalize-type-specifier type-spec))
                          (base (first canon))
                          (args (rest canon)))
                     (when (symbolp base)
                           (let ((mangled (mangle-template-struct-name base args)))
                             (when (and (gethash mangled *crisp-structs*)
                                        (not (string-equal (symbol-name mangled) "STORAGE"))
                                        (not (alexandria:starts-with-subseq "CELL_" (symbol-name mangled)))
                                        ;; Endeavour 222: a soa-vector is a storage handle, not a user
                                        ;; record -- its element struct is reached through its arguments.
                                        (not (alexandria:starts-with-subseq "SOA-VECTOR_" (symbol-name mangled))))
                                   (push mangled work-list))))))))))
    ;; Endeavour 220: name each specialization in a declared parameter type, and mark the name used.
    (labels ((visit (spec)
               (cond
                 ((%220-template-alias-application-p spec)
                  (let ((name (%220-name-template-alias-applications spec)))
                    (log:debug "220: ~a uses specialization ~s -> ~a" kernel-names spec name)
                    (setf (gethash name used-aliases) t)))
                 ((consp spec) (mapc #'visit spec)))))
      (dolist (k-name kernel-names)
        (let ((declared-types (gethash k-name *kernel-declared-signatures*)))
          (if declared-types
              (dolist (param-pair declared-types)
                (visit (if (consp param-pair) (cdr param-pair) param-pair)))
              (dolist (sig (gethash k-name *function-table*))
                (dolist (param-def (function-signature-parameters sig))
                  (visit (parameter-def-type param-def))))))))
    (values used-aliases used-structs)))


;; src/metadata.lisp  (REPLACES collect-kernel-dependencies -- the LIVE copy: implicit tiles' ELEMENT types only, 225)
(defun collect-kernel-dependencies (kernel-names)
  "Returns (values used-aliases used-structs) for KERNEL-NAMES: the def-type aliases and structs their
   declared parameter types reach, for the .metacrisp.

   Endeavour 220: after the original walk, every specialization of a templated alias in a declared
   parameter type, e.g. (in-vec float :compact), is NAMED (%220-name-template-alias-applications) and the
   name marked used, so :aliases carries it.  The name's target is fully expanded, so nothing further is
   needed for it; specializations inside other aliases' targets are expanded by serialize-aliases.
   Endeavour 222: a soa-vector's own record is not collected (like storage and cell).
   Endeavour 225 (BUG 203): the kernels' implicit scratch params are walked too, so a struct used only
   as a scratch tile's element is listed."
  (let ((used-aliases (make-hash-table :test 'eq))
        (used-structs (make-hash-table :test 'eq))
        (seen-types (make-hash-table :test 'equal))
        (work-list nil))

    (dolist (k-name kernel-names)
      (let ((sigs (gethash k-name *function-table*)))
        (let ((declared-types (gethash k-name *kernel-declared-signatures*)))
          (if declared-types
              (dolist (param-pair declared-types)
                (let ((t-spec (if (consp param-pair) (cdr param-pair) param-pair)))
                  (push t-spec work-list)))
              (dolist (sig sigs)
                (dolist (param-def (function-signature-parameters sig))
                  (let ((param-type (parameter-def-type param-def)))
                    (push param-type work-list)))))))
      ;; Endeavour 225 (BUG 203): the types of the kernel's IMPLICIT scratch params too.  A struct used
      ;; only as a scratch tile's element -- (make-scratch-vector sample 4) -- reached no declared
      ;; type, so :structs omitted it and nothing on the host could size the tile.
      ;; (The signature's implicit params, the source metadata's :implicit-params is written from.)
      (dolist (sig (gethash k-name *function-table*))
        (dolist (pd (function-signature-implicit-parameters sig))
          ;; Only the tile's ELEMENT type: the tile's own tensor / storage records are not the
          ;; host's business (the hoists skip TENSOR_ / STORAGE_ records anyway), and listing them
          ;; would change the metadata of every kernel with a scratch tile.
          (let* ((ty (parameter-def-type pd))
                 (elem (and (consp ty) (second ty))))
            (when elem
              (log:debug "225: ~a implicit param ~a : element ~s -> struct collection"
                         k-name (parameter-def-name pd) elem)
              (push elem work-list))))))

    (loop while work-list do
            (let ((type-spec (pop work-list)))
              (unless (gethash type-spec seen-types)
                (setf (gethash type-spec seen-types) t)
                (when (and (symbolp type-spec) (string-equal (symbol-name type-spec) "&OUT")))
                (cond
                 ((symbolp type-spec)
                   ;; Handle type aliases (def-type)
                   (let ((target (gethash type-spec *crisp-type-aliases*)))
                     (when target
                           (setf (gethash type-spec used-aliases) t)
                           (push target work-list)))

                   ;; Resolve derived types to their base type for struct lookup
                   ;; This ensures the base struct is included in metadata, not the derived type
                   (let* ((base-type (get-type-base type-spec))
                          ;; Package-agnostic struct lookup
                          (def-direct (gethash base-type *crisp-structs*))
                          (def-alt (when (and (not def-direct) (symbolp base-type))
                                     (gethash (intern (symbol-name base-type)
                                                      (find-package :crisp-language))
                                              *crisp-structs*)))
                          (def (or def-direct def-alt))
                          ;; Use the actual key that was found
                          (struct-key (if def-direct base-type
                                        (intern (symbol-name base-type)
                                                (find-package :crisp-language)))))
                     (when def
                           ;; Register the BASE struct, not the derived type
                           (setf (gethash struct-key used-structs) t)
                           (loop for (name m-type) in (crisp-struct-definition-members def)
                                 do (push m-type work-list)))))
                 ((consp type-spec)
                   (dolist (sub (rest type-spec))
                     (push sub work-list))
                   (let* ((canon (canonicalize-type-specifier type-spec))
                          (base (first canon))
                          (args (rest canon)))
                     (when (symbolp base)
                           (let ((mangled (mangle-template-struct-name base args)))
                             (when (and (gethash mangled *crisp-structs*)
                                        (not (string-equal (symbol-name mangled) "STORAGE"))
                                        (not (alexandria:starts-with-subseq "CELL_" (symbol-name mangled)))
                                        ;; Endeavour 222: a soa-vector is a storage handle, not a user
                                        ;; record -- its element struct is reached through its arguments.
                                        (not (alexandria:starts-with-subseq "SOA-VECTOR_" (symbol-name mangled))))
                                   (push mangled work-list))))))))))
    ;; Endeavour 220: name each specialization in a declared parameter type, and mark the name used.
    (labels ((visit (spec)
               (cond
                 ((%220-template-alias-application-p spec)
                  (let ((name (%220-name-template-alias-applications spec)))
                    (log:debug "220: ~a uses specialization ~s -> ~a" kernel-names spec name)
                    (setf (gethash name used-aliases) t)))
                 ((consp spec) (mapc #'visit spec)))))
      (dolist (k-name kernel-names)
        (let ((declared-types (gethash k-name *kernel-declared-signatures*)))
          (if declared-types
              (dolist (param-pair declared-types)
                (visit (if (consp param-pair) (cdr param-pair) param-pair)))
              (dolist (sig (gethash k-name *function-table*))
                (dolist (param-def (function-signature-parameters sig))
                  (visit (parameter-def-type param-def))))))))
    (values used-aliases used-structs)))


;;;; ----------------------------------------------------------------------
;;;; Endeavour 225, step 2 -- the compile-time constant table (design doc, FFT chapter, "How it is
;;;; lowered": fft!'s twiddles live in constant memory).  An INTERNAL form for now -- fft! will
;;;; emit its tables directly; this is the probe that the mechanism works on both targets.
;;;; ----------------------------------------------------------------------

;; src/analysis/ops.lisp
(defun analyze-225-const-table-ref (expr env context location)
  "Endeavour 225 (step 2): (%225-const-table-ref i v0 v1 ...) -- element I (a ulong) of the table of
   the float or double LITERALS v0 v1 ..., stored as an initialized constant in the target's
   constant address space (PTX .const, SPIR-V UniformConstant).  Internal: fft!'s twiddle table is
   the user.  The result has the literals' type."
  (destructuring-bind (op idx &rest vals) expr
    (declare (ignore op))
    (unless vals
      (error 'crisp-compiler-error :message "%225-const-table-ref needs at least one value"
                                   :source-location location))
    (let* ((inode (analyze-expression idx env context (append location (list 1))))
           (vnodes (loop for v in vals for k from 2
                         collect (analyze-expression v env context (append location (list k)))))
           (ty (get-single-value-type (first vnodes))))
      (unless (eq (get-single-value-type inode) 'ulong)
        (error 'crisp-compiler-error
               :message (format nil "%225-const-table-ref: the index must be a ulong; got ~(~a~)"
                                (get-single-value-type inode))
               :source-location location))
      (unless (and (member ty '(float double))
                   (every (lambda (n) (and (semantic-literal-p n) (eq (get-single-value-type n) ty)))
                          vnodes))
        (error 'crisp-compiler-error
               :message "%225-const-table-ref: the values must be float or double literals, all one type"
               :source-location location))
      (log:debug "225: constant table of ~d ~(~a~)" (length vnodes) ty)
      (make-semantic-hw-op :op '%225-const-table-ref :type ty :args (cons inode vnodes)
                           :source-location location))))

(defvar *225-const-table-counter* 0
  "Endeavour 225: names the module's constant tables __crisp_const_table_<n>.")

;; src/codegen.lisp
(defmethod %hw-lower ((op (eql '%225-const-table-ref)) builder module arg-vals arg-types result-type)
  "Endeavour 225: a load of element ARG-VALS[0] (a ulong) from an internal, constant, initialized global
   [N x T] holding the constants ARG-VALS[1..] -- in address space 4 on PTX (.const) and 2 on SPIR-V
   (UniformConstant), the targets' constant memory.  Read-only, broadcast-friendly, and needs no
   kernel argument: the table travels with the module."
  (declare (ignore arg-types result-type))
  (let* ((idx (first arg-vals))
         (consts (rest arg-vals))
         (n (length consts))
         (elem (llvm-type-of (first consts)))
         (arr-ty (crisp.llvm-bindings:llvm-array-type elem n))
         (as (if (eq *target-backend* :ptx) 4 2))
         (name (format nil "__crisp_const_table_~d" (incf *225-const-table-counter*)))
         (g (crisp.llvm-bindings:llvm-add-global-in-addrspace module arr-ty name as)))
    (cffi:with-foreign-object (vals :pointer n)
      (loop for c in consts for k from 0 do (setf (cffi:mem-aref vals :pointer k) c))
      (crisp.llvm-bindings:llvm-set-initializer g (crisp.llvm-bindings::llvm-const-array2 elem vals n)))
    (crisp.llvm-bindings::llvm-set-global-constant g 1)
    (crisp.llvm-bindings:llvm-set-linkage g 8)                      ; internal
    (crisp.llvm-bindings::llvm-set-alignment g 16)
    (log:debug "225: ~a = [~d x ~a] in addrspace ~d" name n (if (eq elem (llvm-float-type)) "float" "T") as)
    (cffi:with-foreign-object (ix :pointer 2)
      (setf (cffi:mem-aref ix :pointer 0) (llvm-const-int (llvm-int64-type) 0 0)
            (cffi:mem-aref ix :pointer 1) idx)
      (let ((ptr (crisp.llvm-bindings:llvm-build-in-bounds-gep2 builder arr-ty g ix 2 "ctab_ptr")))
        (crisp.llvm-bindings:llvm-build-load2 builder elem ptr "ctab_val")))))

;; src/analysis/ops.lisp  (REPLACES %185-register-math-op-analyzers -- the LIVE copy: + %225-const-table-ref)
(defun %185-register-math-op-analyzers ()
  "Registers analyze-185-math-op under every *185-math-op-names* name, in both :crisp-language
   and :crisp.compiler.  Called from register-ops-analyzers.
   Endeavour 211: also analyze-211-shift-op under every *211-shift-op-names* name.
   Endeavour 212: also analyze-212-vote-op under every *212-vote-op-names* name.
   Endeavour 225: also analyze-225-bit-reverse under OP-BIT-REVERSE, and analyze-225-const-table-ref
   under %225-CONST-TABLE-REF."
  (let ((cl-pkg (find-package :crisp-language))
        (cc-pkg (find-package :crisp.compiler)))
    (dolist (name *185-math-op-names*)
      (setf (gethash (intern name cl-pkg) *expression-analyzers*) 'analyze-185-math-op)
      (setf (gethash (intern name cc-pkg) *expression-analyzers*) 'analyze-185-math-op))
    ;; P2: the integer bit operations
    (dolist (name *185-bit-op-names*)
      (setf (gethash (intern name cl-pkg) *expression-analyzers*) 'analyze-185-bit-op)
      (setf (gethash (intern name cc-pkg) *expression-analyzers*) 'analyze-185-bit-op))
    ;; Endeavour 211: shifts and rotates, count modulo the width
    (dolist (name *211-shift-op-names*)
      (setf (gethash (intern name cl-pkg) *expression-analyzers*) 'analyze-211-shift-op)
      (setf (gethash (intern name cc-pkg) *expression-analyzers*) 'analyze-211-shift-op))
    ;; Endeavour 212: the warp votes
    (dolist (entry *212-vote-op-names*)
      (setf (gethash (intern (car entry) cl-pkg) *expression-analyzers*) 'analyze-212-vote-op)
      (setf (gethash (intern (car entry) cc-pkg) *expression-analyzers*) 'analyze-212-vote-op))
    ;; Endeavour 225: op-bit-reverse
    (setf (gethash (intern "OP-BIT-REVERSE" cl-pkg) *expression-analyzers*) 'analyze-225-bit-reverse)
    (setf (gethash (intern "OP-BIT-REVERSE" cc-pkg) *expression-analyzers*) 'analyze-225-bit-reverse)
    ;; Endeavour 225: the internal compile-time constant table (fft!'s twiddles)
    (setf (gethash (intern "%225-CONST-TABLE-REF" cl-pkg) *expression-analyzers*) 'analyze-225-const-table-ref)
    (setf (gethash (intern "%225-CONST-TABLE-REF" cc-pkg) *expression-analyzers*) 'analyze-225-const-table-ref))
  (%register-accum-analyzers))

;; src/autodiff.lisp  (REPLACES %185-math-backward -- the LIVE copy: + %225-CONST-TABLE-REF)
(defun %185-math-backward (v expr emit-fn local-adj-fn)
  "Backward rules for the endeavour-185 P1 ops, matched by NAME.  Returns T when EXPR is one of
   them (the clause handled it), else NIL.
   Endeavour 206: %mf-block-scale is a constant and %mf-ste is straight-through."
  (flet ((local-adj (x) (funcall local-adj-fn x))
         (emit (x) (funcall emit-fn x))
         (sym (n) (%185-crisp-sym n)))
    (let ((op (car expr)))
      (cond
        ;; Endeavour 206: (%mf-block-scale ..) is a constant; (%mf-ste NAME X SV) passes V's adjoint to X.
        ((%185-op-named-p op "%MF-BLOCK-SCALE") t)
        ((%185-op-named-p op "%MF-STE")
         (let ((x (third expr)))
           (when (symbolp x)
             (funcall emit-fn `(set! ,(funcall local-adj-fn x)
                                     (+ ,(funcall local-adj-fn x) ,(funcall local-adj-fn v)))))
           t))
        ((and (%qint-narrowing-target op) (= (length expr) 2)) ; endeavour 205: a raw cast truncates
         (when (symbolp (cadr expr))           ; here, not the skip list: q-int ends in INT, a silent zero
           (error 'crisp-compiler-error
                  :message (format nil "(~(~a~) ~(~a~)): a raw cast has no gradient.  Use (~(~a~) x scale) or (~(~a~) acc multiplier)."
                                   op (cadr expr) op op)))
         t)
        ((or (%185-op-named-p op "MAX") (%185-op-named-p op "MIN")) ; endeavour 205: follows the winner
         (let* ((a (cadr expr)) (b (caddr expr)) (v-adj (local-adj v))
                (ge (%185-crisp-sym ">=")) (lt (%185-crisp-sym "<"))
                (if-sym (%185-crisp-sym "IF"))
                (a-wins (if (%185-op-named-p op "MAX") `(,ge ,a ,b) `(,lt ,a ,b)))
                (a-share `(%q-raw-float (,if-sym ,a-wins 1 0) ,v-adj))
                (b-share `(%q-raw-float (,if-sym ,a-wins 0 1) ,v-adj)))
           (when (symbolp a) (emit `(set! ,(local-adj a) (+ ,(local-adj a) (* ,a-share ,v-adj)))))
           (when (symbolp b) (emit `(set! ,(local-adj b) (+ ,(local-adj b) (* ,b-share ,v-adj)))))
           t))
        ((and (%qint-narrowing-target op) (= (length expr) 3)) ; endeavour 205: straight-through
         (let ((x (cadr expr)) (y (caddr expr)) (q (%qint-narrowing-target op)) (v-adj (local-adj v)))
           (when (symbolp x)
             (emit `(set! ,(local-adj x) (+ ,(local-adj x) (* (%q-ste :value ,q ,x ,y) ,v-adj)))))
           (when (symbolp y)
             (emit `(set! ,(local-adj y) (+ ,(local-adj y) (* (%q-ste :scale ,q ,x ,y) ,v-adj)))))
           t))
        ((and (%185-op-named-p op "TO-FLOAT") (= (length expr) 3)) ; endeavour 205: scale * q is exact
         (let ((q (cadr expr)) (s (caddr expr)) (v-adj (local-adj v)))
           (when (symbolp q) (emit `(set! ,(local-adj q) (+ ,(local-adj q) (* ,s ,v-adj)))))
           (when (symbolp s) (emit `(set! ,(local-adj s) (+ ,(local-adj s) (* (%q-raw-float ,q ,s) ,v-adj)))))
           t))
        ((%185-op-named-p op "SQRT")            ; d/da sqrt(a) = 0.5 / sqrt(a)
         (let ((a (cadr expr)) (v-adj (local-adj v)))
           (when (symbolp a)
             (emit `(set! ,(local-adj a) (+ ,(local-adj a) (* (/ 0.5 (,(sym "SQRT") ,a)) ,v-adj)))))
           t))
        ((%185-op-named-p op "RSQRT")           ; d/da a^-1/2 = -0.5 rsqrt(a) / a
         (let ((a (cadr expr)) (v-adj (local-adj v)))
           (when (symbolp a)
             (emit `(set! ,(local-adj a) (+ ,(local-adj a) (* (* -0.5 (/ (,(sym "RSQRT") ,a) ,a)) ,v-adj)))))
           t))
        ((%185-op-named-p op "TANH")            ; d/da tanh(a) = 1 - tanh(a)^2
         (let ((a (cadr expr)) (v-adj (local-adj v)))
           (when (symbolp a)
             (emit `(set! ,(local-adj a) (+ ,(local-adj a) (* (- 1.0 (* (,(sym "TANH") ,a) (,(sym "TANH") ,a))) ,v-adj)))))
           t))
        ((%185-op-named-p op "ERF")             ; d/da erf(a) = 2/sqrt(pi) exp(-a^2)
         (let ((a (cadr expr)) (v-adj (local-adj v)))
           (when (symbolp a)
             (emit `(set! ,(local-adj a) (+ ,(local-adj a) (* (* 1.1283791670955126 (exp (- 0.0 (* ,a ,a)))) ,v-adj)))))
           t))
        ((%185-op-named-p op "EXP2")            ; d/da 2^a = ln2 2^a
         (let ((a (cadr expr)) (v-adj (local-adj v)))
           (when (symbolp a)
             (emit `(set! ,(local-adj a) (+ ,(local-adj a) (* (* 0.6931471805599453 (,(sym "EXP2") ,a)) ,v-adj)))))
           t))
        ((%185-op-named-p op "ABS")             ; d/da |a| = sign(a)  (0 at 0)
         (let ((a (cadr expr)) (v-adj (local-adj v)))
           (when (symbolp a)
             (emit `(set! ,(local-adj a) (+ ,(local-adj a)
                                            (* (- (to-float (> ,a 0.0)) (to-float (< ,a 0.0))) ,v-adj)))))
           t))
        ((%185-op-named-p op "CLAMP")           ; x passes through inside [lo,hi]; lo below; hi above
         (destructuring-bind (x lo hi) (cdr expr)
           (let ((v-adj (local-adj v)))
             (when (symbolp x)
               (emit `(set! ,(local-adj x) (+ ,(local-adj x) (* (to-float (* (>= ,x ,lo) (<= ,x ,hi))) ,v-adj)))))
             (when (symbolp lo)
               (emit `(set! ,(local-adj lo) (+ ,(local-adj lo) (* (to-float (< ,x ,lo)) ,v-adj)))))
             (when (symbolp hi)
               (emit `(set! ,(local-adj hi) (+ ,(local-adj hi) (* (to-float (> ,x ,hi)) ,v-adj)))))
             t)))
        ((%185-op-named-p op "+!")              ; endeavour 203: on the basic types +! is +
         (let* ((a (cadr expr)) (b (caddr expr)) (v-adj (local-adj v)))
           (when (symbolp a) (emit `(set! ,(local-adj a) (+ ,(local-adj a) ,v-adj))))
           (when (symbolp b) (emit `(set! ,(local-adj b) (+ ,(local-adj b) ,v-adj))))
           t))
        ((%185-op-named-p op "-!")              ; endeavour 203: on the basic types -! is -
         (let* ((a (cadr expr)) (b (caddr expr)) (v-adj (local-adj v)))
           (when (symbolp a) (emit `(set! ,(local-adj a) (+ ,(local-adj a) ,v-adj))))
           (when (symbolp b) (emit `(set! ,(local-adj b) (- ,(local-adj b) ,v-adj))))
           t))
        ((%185-op-named-p op "WIDEN")           ; endeavour 203: the identity on basic types
         (let ((a (cadr expr)) (v-adj (local-adj v)))
           (when (symbolp a) (emit `(set! ,(local-adj a) (+ ,(local-adj a) ,v-adj))))
           t))
        ((%185-op-named-p op "*!")              ; D6: *! is *
         (let* ((a (cadr expr)) (b (caddr expr)) (v-adj (local-adj v)))
           (when (symbolp a) (emit `(set! ,(local-adj a) (+ ,(local-adj a) (* (%q-raw-float ,b ,v-adj) ,v-adj)))))
           (when (symbolp b) (emit `(set! ,(local-adj b) (+ ,(local-adj b) (* (%q-raw-float ,a ,v-adj) ,v-adj)))))
           t))
        ;; P2 + P0: integer results carry no gradient -- the bit operations, and floor / ceil /
        ;; round (float -> int rounding is piecewise constant: derivative 0 almost everywhere).
        ((some (lambda (n) (%185-op-named-p op n))
               '("ASH" "LOGAND" "LOGIOR" "LOGXOR" "LOGNOT" "POPCOUNT" "FLOOR" "CEIL" "ROUND" "TO-SAT"
                 "SHIFT-LEFT" "SHIFT-RIGHT" "ROTATE-LEFT" "ROTATE-RIGHT"     ; endeavour 211
                 "WARP-BALLOT" "WARP-ANY?" "WARP-ALL?"                  ; endeavour 212: a mask / a 0-1 int
                 "OP-BIT-REVERSE"                                       ; endeavour 225: a permuted integer
                 "%225-CONST-TABLE-REF"))                               ; 225: a constant chosen by an integer
         t)
        (t nil)))))


;; src/analysis/structs.lisp  (REPLACES %225-uninstantiated-template-constructor-p -- the LIVE copy)
(defun %225-uninstantiated-template-constructor-p (op)
  "Endeavour 225 (BUG 206): T when OP is MAKE-X%DISPATCH -- the constructor alias of struct template
   X, which (make-x ...) expands to -- and no overload of it exists yet (no instance of X has been
   made in this compilation), while X itself is a registered template.  Such a call is a template
   instantiation waiting for its argument types, not an unknown form.
   NIL when MAKE-X%DISPATCH is a MACRO: an INCOMPLETE template (a :c-t field with no default, 037/07's
   fake-cell) installs it as one at partial instantiation, and analyze-expression macroexpands it
   (the corpus caught the first version sending 037/07 to analyze-function-call)."
  (and (symbolp op)
       (alexandria:ends-with-subseq "%DISPATCH" (symbol-name op))
       (null (macro-function op))
       (null (gethash op *expression-analyzers*))
       (null (gethash op *function-table*))
       (let ((tname (%resolve-template-name op)))
         (and tname (gethash tname *template-registry*) t))))


;;;; ======================================================================
;;;; Endeavour 225, step 3 -- fft! / ifft! (design doc, chapter "Fast Fourier Transform (FFT)";
;;;; tests/spec/225-fft/fft.md).  First lowering: radix-2 decimation-in-time, IN PLACE on the
;;;; user's workgroup tile, natural-order output:
;;;;   sync; bit-reversal by disjoint pair swaps; sync; log2 N unrolled stages, each a barrier;
;;;;   the :norm scale folded into the last stage's writes.
;;;; fft! is an EXPRESSION ANALYZER, not a macro: it generates ordinary Crisp (member reads and
;;;; writes, barriers, constant-table lookups) and analyzes that, so --differentiate's backward
;;;; walk still sees (fft! tile) and can apply its semantic VJP.
;;;; ======================================================================

;; src/analysis/structs.lisp
(defvar *225-scratch-tiles* (make-hash-table :test 'equal)
  "Endeavour 225: (FUNCTION . TILE-SYMBOL) -> plist (:n N :elem ELEM-TYPE :layout :aos|:soa
   :address-space AS) for each scratch tile a function binds, recorded by the scratch analyzers.
   fft! reads its tile's compile-time length here: a scratch tile's TYPE does not carry it.")

;; src/analysis/structs.lisp
(defun %225-record-scratch-tile (context n elem layout as)
  "Endeavour 225: records the scratch tile being bound (the context's current binding name) in
   *225-scratch-tiles*: N elements of ELEM, LAYOUT :aos or :soa, address space AS."
  (let ((f (and context (compiler-context-current-compiling-function context)))
        (b (and context (compiler-context-current-binding-name context))))
    (when (and f b (integerp n))
      (log:debug "225: scratch tile ~a in ~a: ~d x ~s (~(~a~), ~(~a~))" b f n elem layout as)
      (setf (gethash (cons f b) *225-scratch-tiles*)
            (list :n n :elem elem :layout layout :address-space as)))))

;; src/analysis/structs.lisp  (REPLACES analyze-scratch-tensor-expression -- the LIVE copy: + tile record)
(defun analyze-scratch-tensor-expression (expr env context location)
  "Analyzes a (make-scratch-{vector,matrix,tensor} ...) expression.
   Stores canonical-list type in *implicit-arg-map* and size-expr in
   *implicit-scratch-size-expr-map*.
   Endeavour 225 (BUG 206): a template-struct element type is instantiated first.
   Endeavour 225: a rank-1 tile with a literal length is recorded for fft! (%225-record-scratch-tile)."
  (declare (ignore env))
  (let* ((op (first expr))
         (args (rest expr)))

    (unless args
      (error "Malformed ~a form: expected at least a type argument." op))

    (let ((canonical-spec (%scratch-tensor-canonical-spec op args)))
      (unless canonical-spec
        (error "Could not resolve type spec for ~a form: ~a" op expr))
      ;; Endeavour 225 (BUG 206): a tile of a template struct, (complex float), may be the first use
      ;; of that instance in the kernel; instantiate it now, as a parameter's type would be, or a
      ;; member access on the tile (real~ tile i) is not recognized.
      (%225-ensure-template-struct-instantiated (and (consp canonical-spec) (second canonical-spec)))

      ;; Register in *implicit-arg-map* if not already there (single-pass or two-pass pass 2).
      (let* ((fn-name (compiler-context-current-compiling-function context))
             (implicit-name (or (compiler-context-current-binding-name context) '__storage))
             (existing (gethash fn-name *implicit-arg-map*))
             (size-expr (%extract-scratch-size-expr op args)))
        (if existing
            (log:warn "Structs: implicit-arg-map already has entries for ~a: ~a (adding ~a)"
                      fn-name existing implicit-name)
            (progn
              (log:warn "Structs: Detected ~a in ~a (implicit name: ~a, type: ~a, size-expr: ~a)"
                        op fn-name implicit-name canonical-spec size-expr)
              (setf (gethash fn-name *implicit-arg-map*)
                    (list (cons implicit-name canonical-spec)))
              (when size-expr
                (setf (gethash implicit-name *implicit-scratch-size-expr-map*) size-expr))))
        ;; Endeavour 225: remember a rank-1 tile's literal length for fft!.
        (when (and (string-equal (symbol-name op) "MAKE-SCRATCH-VECTOR") (integerp size-expr)
                   (consp canonical-spec))
          (%225-record-scratch-tile context size-expr (second canonical-spec) :aos
                                    (or (find-if #'keywordp (cddr canonical-spec)) :local))))

      (unless (valid-parameterized-type-p canonical-spec)
        (error "Failed to instantiate template for ~a (from ~a)" canonical-spec expr))

      (log:debug "analyze-scratch-tensor-expression: ~a -> ~a" op canonical-spec)

      (make-semantic-literal :value-type canonical-spec
                             :value nil
                             :source-location location))))

;; src/analysis/structs.lisp  (REPLACES analyze-%soa-over-scratch-expression: + tile record, 225)
(defun analyze-%soa-over-scratch-expression (expr env context location)
  "Endeavour 222: (%soa-over-scratch S addr n scratch-form) -- the compact soa-vector of N
   elements of S over SCRATCH-FORM's storage.  Written by make-scratch-soa-vector only.
   The soa-vector type is instantiated through the compiler first (step 4's lesson: an eval'd
   template leaves its accessors uncompiled).
   Endeavour 225: the tile is recorded for fft! (%225-record-scratch-tile), after its inner
   make-scratch-vector of ulong words recorded itself under the same binding."
  (destructuring-bind (struct addr n scratch-form) (rest expr)
    (let* ((head    (find-symbol "SOA-VECTOR" :crisp.compiler))
           (keys    (list :address-space addr :align :compact))
           (spec    (%expand-soa-vector-type-specifier struct keys (list* head struct keys)))
           (mangled (progn
                      (unless (valid-parameterized-type-p spec)
                        (error 'crisp-compiler-error
                               :message (format nil "make-scratch-soa-vector: cannot instantiate ~(~s~)" spec)
                               :source-location location))
                      (mangle-template-struct-name (first spec) (rest spec))))
           (parent~ (find-symbol "PARENT~" :crisp.compiler))
           (form    `(%construct-struct ,mangled
                                        (,parent~ ,scratch-form)
                                        ,(%soa-ulong-literal 0) ,(%soa-ulong-literal 0)
                                        ,(%soa-ulong-literal n) ,(%soa-ulong-literal n)
                                        ,(%soa-ulong-literal 1))))
      (log:debug "222: %soa-over-scratch ~s => ~s" spec form)
      (prog1 (analyze-expression form env context location)
        (%225-record-scratch-tile context n struct :soa addr)))))

;; src/analysis/ops.lisp
(defun %225-cl (name)
  "Endeavour 225: the crisp-language symbol NAME -- the package user Crisp, and so generated Crisp, is
   read in."
  (intern name :crisp-language))

;; src/analysis/ops.lisp
(defun %225-ul (n)
  "Endeavour 225: the Crisp ulong literal N (the symbol 5UL)."
  (%225-cl (format nil "~DUL" n)))

;; src/analysis/ops.lisp
(defun %225-real-literal (x type)
  "Endeavour 225: the Crisp literal of real X as TYPE: a single-float for float, a D literal (read as
   a full double since BUG 205) for double."
  (if (eq type 'double)
      (%225-cl (let ((*read-default-float-format* 'double-float))
                 (format nil "~AD" (coerce x 'double-float))))
      (coerce x 'single-float)))

;; src/analysis/ops.lisp
(defun %225-twiddle-tables (n inverse)
  "Endeavour 225: two lists of N/2 doubles, the real and imaginary parts of w^k, k = 0 .. N/2-1, where
   w = e^(-2 pi i/N) (or e^(+2 pi i/N) when INVERSE).  Computed in double; EXACT at the quarter turns
   (k = 0 and k = N/4), where the rounded cos / sin would leave a 6e-17 residue."
  (let ((re nil) (im nil) (sign (if inverse 1d0 -1d0)))
    (dotimes (k (floor n 2))
      (cond ((zerop k) (push 1d0 re) (push 0d0 im))
            ((= (* 4 k) n) (push 0d0 re) (push sign im))
            (t (let ((a (/ (* 2 pi k) n)))
                 (push (cos a) re)
                 (push (* sign (sin a)) im)))))
    (values (nreverse re) (nreverse im))))

;; src/analysis/ops.lisp
(defun %225-fft-scale (n norm inverse)
  "Endeavour 225: the scale of the transform (design doc, FFT chapter, \"Conventions\"): for fft!
   :backward 1, :ortho 1/sqrt(N), :forward 1/N, :none 1; ifft! :backward 1/N, :ortho 1/sqrt(N),
   :forward 1, :none 1."
  (ecase norm
    (:backward (if inverse (/ 1d0 n) 1d0))
    (:ortho (/ 1d0 (sqrt (coerce n 'double-float))))
    (:forward (if inverse 1d0 (/ 1d0 n)))
    (:none 1d0)))

;; src/analysis/ops.lisp
(defvar *225-fft-counter* 0 "Endeavour 225: fresh-name counter for fft! expansions.")

;; src/analysis/ops.lisp
(defun %225-fft-expansion (tile n w type inverse scale re-acc im-acc)
  "Endeavour 225: the Crisp code of an in-place radix-2 DIT FFT of TILE's N points by a workgroup of W
   threads (W a power of two), element type TYPE (float / double).  RE-ACC / IM-ACC are the accessor
   symbols of the real and imaginary parts, (real~ tile i) / (imag~ tile i).  Natural-order output.
     sync -> swap (e, reverse(e)) for e < reverse(e) -> sync -> per stage s (half = 2^s): each of the
     N/2 butterflies pairs i0 = 2 half (b >> s) + (b mod half) with i1 = i0 + half, w = W_N^(pos N/2half)
     from the twiddle tables -> sync.
   The pairs of one stage are disjoint, so a thread reads and writes its own pair with no barrier in
   between.  SCALE multiplies the last stage's results (omitted when 1)."
  (let* ((id (incf *225-fft-counter*))
         (log2n (1- (integer-length n)))
         (half-n (floor n 2))
         (lid (%225-cl (format nil "%FFT~D-LID" id)))
         (tname (format nil "~(~a~)_~d~:[~;_inv~]" type n inverse))
         (tkey (if (eq type 'double) :double :float)))
    (multiple-value-bind (tre tim) (%225-twiddle-tables n inverse)
      (labels ((s (name) (%225-cl (format nil "%FFT~D-~A" id name)))
               (re (i) (list re-acc tile i))
               (im (i) (list im-acc tile i))
               (lit (x) (%225-real-literal x type))
               (over-threads (count var body-fn)
                 ;; VAR runs over 0 .. COUNT-1, W at a time, with a guard when W does not divide it.
                 (let ((rounds (ceiling count w)))
                   (if (= rounds 1)
                       `(,(%225-cl "LET") ((,var ,lid))
                         ,(if (< count w)
                              `(,(%225-cl "WHEN") (,(%225-cl "<") ,var ,(%225-ul count)) ,(funcall body-fn))
                              (funcall body-fn)))
                       (let ((j (s "J")))
                         `(,(%225-cl "DOTIMES") (,j ,rounds)
                           (,(%225-cl "LET") ((,var (,(%225-cl "+") ,lid
                                                     (,(%225-cl "*") (,(%225-cl "TO-ULONG") ,j) ,(%225-ul w)))))
                            ,(funcall body-fn)))))))
               (table (k name values)
                 `(,(%225-cl "%225-CONST-TABLE-REF") ,k ,tkey ,(format nil "__crisp_fft_~a_~a" name tname)
                   ,@values))
               (stage (st)
                 (let* ((half (expt 2 st))
                        (stride (floor n (* 2 half)))
                        (last (= st (1- log2n)))
                        (b (s (format nil "B~D" st))))
                   (over-threads
                    half-n b
                    (lambda ()
                      (let ((pos (s "POS")) (i0 (s "I0")) (i1 (s "I1")) (k (s "K"))
                            (wr (s "WR")) (wi (s "WI")) (ar (s "AR")) (ai (s "AI"))
                            (br (s "BR")) (bi (s "BI")) (tr (s "TR")) (ti (s "TI")))
                        (flet ((out (x) (if (and last (/= scale 1d0))
                                            `(,(%225-cl "*") ,(lit scale) ,x)
                                            x)))
                          `(,(%225-cl "LET")
                            ((,pos (,(%225-cl "LOGAND") ,b ,(%225-ul (1- half))))
                             (,i0 (,(%225-cl "+") (,(%225-cl "*") (,(%225-cl "SHIFT-RIGHT") ,b ,(%225-ul st))
                                                    ,(%225-ul (* 2 half)))
                                   ,pos))
                             (,i1 (,(%225-cl "+") ,i0 ,(%225-ul half)))
                             (,k (,(%225-cl "*") ,pos ,(%225-ul stride)))
                             (,wr ,(table k "re" (mapcar #'lit tre)))
                             (,wi ,(table k "im" (mapcar #'lit tim)))
                             (,ar ,(re i0)) (,ai ,(im i0)) (,br ,(re i1)) (,bi ,(im i1))
                             (,tr (,(%225-cl "-") (,(%225-cl "*") ,wr ,br) (,(%225-cl "*") ,wi ,bi)))
                             (,ti (,(%225-cl "+") (,(%225-cl "*") ,wr ,bi) (,(%225-cl "*") ,wi ,br))))
                            (,(%225-cl "SET!") ,(re i0) ,(out `(,(%225-cl "+") ,ar ,tr)))
                            (,(%225-cl "SET!") ,(im i0) ,(out `(,(%225-cl "+") ,ai ,ti)))
                            (,(%225-cl "SET!") ,(re i1) ,(out `(,(%225-cl "-") ,ar ,tr)))
                            (,(%225-cl "SET!") ,(im i1) ,(out `(,(%225-cl "-") ,ai ,ti))))))))))
               (swap-pass ()
                 (let ((e (s "E")) (r (s "R")) (xr (s "XR")) (xi (s "XI")) (yr (s "YR")) (yi (s "YI")))
                   (over-threads
                    n e
                    (lambda ()
                      `(,(%225-cl "LET")
                        ((,r (,(%225-cl "SHIFT-RIGHT") (,(%225-cl "OP-BIT-REVERSE") ,e) ,(%225-ul (- 64 log2n)))))
                        (,(%225-cl "WHEN") (,(%225-cl "<") ,e ,r)
                         (,(%225-cl "LET") ((,xr ,(re e)) (,xi ,(im e)) (,yr ,(re r)) (,yi ,(im r)))
                          (,(%225-cl "SET!") ,(re e) ,yr) (,(%225-cl "SET!") ,(im e) ,yi)
                          (,(%225-cl "SET!") ,(re r) ,xr) (,(%225-cl "SET!") ,(im r) ,xi)))))))))
        (let ((sync `(,(%225-cl "SYNC-WORKGROUP"))))
          `(,(%225-cl "LET") ((,lid (,(%225-cl "GET-LOCAL-ID") 0)))
            ,sync
            ,(swap-pass)
            ,sync
            ,@(loop for st below log2n append (list (stage st) sync))))))))

;; src/analysis/ops.lisp
(defun analyze-225-fft (expr env context location)
  "Endeavour 225 (step 3): (fft! tile &key (norm :backward) (batch 1)) and (ifft! tile ...).  Checks
   the tile and the workgroup (each refusal says what to write -- design doc, FFT chapter, \"Limits
   and refusals\"), then analyzes the generated in-place radix-2 transform (%225-fft-expansion).
   Every thread of the workgroup must reach it: the expansion's barriers enforce that through the
   existing barrier rule."
  (let* ((op (first expr))
         (inverse (string-equal (symbol-name op) "IFFT!"))
         (name (if inverse "ifft!" "fft!"))
         (tile (second expr))
         (keys (cddr expr))
         (norm (getf keys :norm :backward))
         (batch (getf keys :batch 1)))
    (flet ((refuse (fmt &rest args)
             (error 'crisp-compiler-error
                    :message (format nil "~a: ~?" name fmt args)
                    :source-location location)))
      (unless (member norm '(:backward :ortho :forward :none))
        (refuse ":norm must be one of :backward :ortho :forward :none; got ~s" norm))
      (unless (eql batch 1)
        (refuse ":batch greater than 1 is not supported yet; batch over the grid instead (one FFT per workgroup), got ~s" batch))
      (let* ((f (compiler-context-current-compiling-function context))
             (info (and (symbolp tile) (gethash (cons f tile) *225-scratch-tiles*))))
        (unless (and info (eq (getf info :address-space) :local))
          (refuse "the tile must be workgroup scratch (make-scratch-vector or make-scratch-soa-vector of (complex T)); ~(~a~) is not"
                  tile))
        (let* ((elem (getf info :elem))
               (struct (%225-scratch-struct-name elem))
               (parts (and struct (ignore-errors (unmangle-template-struct-name struct))))
               (complex-p (and (consp parts) (symbolp (first parts))
                               (string-equal (symbol-name (first parts)) "COMPLEX")))
               (type (and complex-p (second parts)))
               (type (and type (find (symbol-name type) '(float double half bfloat16)
                                     :key #'symbol-name :test #'string-equal)))
               (n (getf info :n))
               (w (%208-declared-local-size context)))
          (unless complex-p
            (refuse "the tile's elements must be (complex T); they are ~(~a~)" elem))
          (unless (and (integerp n) (<= 2 n 4096) (= n (expt 2 (1- (integer-length n)))))
            (refuse "the tile's N must be a power of two from 2 to 4096; ~(~a~) has ~a" tile n))
          (unless (and (integerp w) (plusp w) (= w (expt 2 (1- (integer-length w)))))
            (refuse "needs a literal (local-size :set-to W), W a power of two -- the transform's butterflies are spread over the workgroup's threads at compile time; got ~s" w))
          (unless (member type '(float double))
            (refuse "a (complex ~(~a~)) tile is not supported yet (endeavour 225 step 4: 16-bit storage with fp32 compute)" type))
          (log:debug "225: ~a ~a: N = ~d, ~(~a~) ~(~a~), W = ~d, norm ~(~a~)"
                     name tile n type (getf info :layout) w norm)
          (analyze-expression
           (%225-fft-expansion tile n w type inverse (%225-fft-scale n norm inverse)
                               (%225-cl "REAL~") (%225-cl "IMAG~"))
           env context location))))))

;; src/analysis/ops.lisp  (REPLACES analyze-225-const-table-ref -- the LIVE copy: raw values + a name)
(defun analyze-225-const-table-ref (expr env context location)
  "Endeavour 225: (%225-const-table-ref i v0 v1 ...) -- element I (a ulong) of the table of the
   float or double LITERALS v0 v1 ..., stored as an initialized constant in the target's constant
   address space (PTX .const, SPIR-V UniformConstant).  Internal: fft!'s twiddle tables are the user.
   Also (%225-const-table-ref i :float|:double NAME x0 x1 ...): the x are raw Lisp reals made into
   literals of that type here (a double keeps full precision), and NAME (a string) is the global's
   name, so every reference to one table shares one global."
  (destructuring-bind (op idx &rest vals) expr
    (declare (ignore op))
    (let* ((typed (keywordp (first vals)))
           (ty (and typed (if (eq (first vals) :double) 'double 'float)))
           (name (and typed (second vals)))
           (raw (if typed (cddr vals) vals))
           (inode (analyze-expression idx env context (append location (list 1))))
           (vnodes (if typed
                       (loop for x in raw
                             collect (make-semantic-literal :value-type ty
                                                            :value (if (eq ty 'double)
                                                                       (coerce x 'double-float)
                                                                       (coerce x 'single-float))
                                                            :source-location location))
                       (loop for v in raw for k from 2
                             collect (analyze-expression v env context (append location (list k))))))
           (ty (or ty (and vnodes (get-single-value-type (first vnodes))))))
      (unless vnodes
        (error 'crisp-compiler-error :message "%225-const-table-ref needs at least one value"
                                     :source-location location))
      (unless (eq (get-single-value-type inode) 'ulong)
        (error 'crisp-compiler-error
               :message (format nil "%225-const-table-ref: the index must be a ulong; got ~(~a~)"
                                (get-single-value-type inode))
               :source-location location))
      (unless (and (member ty '(float double))
                   (every (lambda (n) (and (semantic-literal-p n) (eq (get-single-value-type n) ty)))
                          vnodes))
        (error 'crisp-compiler-error
               :message "%225-const-table-ref: the values must be float or double literals, all one type"
               :source-location location))
      (log:debug "225: constant table ~a of ~d ~(~a~)" (or name "(anonymous)") (length vnodes) ty)
      (make-semantic-hw-op :op '%225-const-table-ref :type ty :args (cons inode vnodes)
                           :source-location location))))

;; src/codegen.lisp
(defmethod %hw-lower ((op (eql '%225-const-table-ref)) builder module arg-vals arg-types result-type)
  "Endeavour 225: a load of element ARG-VALS[0] (a ulong) from an internal, constant, initialized global
   [N x T] holding the constants ARG-VALS[1..] -- in address space 4 on PTX (.const) and 2 on SPIR-V
   (UniformConstant), the targets' constant memory.  Read-only, broadcast-friendly, and needs no
   kernel argument: the table travels with the module.
   ONE global per table per module: the table is found by name in MODULE before it is made.  A
   table's name is the one its analyzer was given (fft!'s, e.g. __crisp_fft_re_float_256), or one
   derived from its constants -- LLVM uniques constants, so their addresses identify the content."
  (declare (ignore arg-types result-type))
  (let* ((idx (first arg-vals))
         (consts (rest arg-vals))
         (n (length consts))
         (elem (llvm-type-of (first consts)))
         (arr-ty (crisp.llvm-bindings:llvm-array-type elem n))
         (as (if (eq *target-backend* :ptx) 4 2))
         (name (format nil "__crisp_const_table_~d_~x" n
                       (sxhash (mapcar #'cffi:pointer-address consts))))
         (existing (crisp.llvm-bindings:llvm-get-named-global module name))
         (g (if (and existing (not (cffi:null-pointer-p existing)))
                existing
                (let ((g (crisp.llvm-bindings:llvm-add-global-in-addrspace module arr-ty name as)))
                  (cffi:with-foreign-object (vals :pointer n)
                    (loop for c in consts for k from 0 do (setf (cffi:mem-aref vals :pointer k) c))
                    (crisp.llvm-bindings:llvm-set-initializer
                     g (crisp.llvm-bindings::llvm-const-array2 elem vals n)))
                  (crisp.llvm-bindings::llvm-set-global-constant g 1)
                  (crisp.llvm-bindings:llvm-set-linkage g 8)              ; internal
                  (crisp.llvm-bindings::llvm-set-alignment g 16)
                  (log:debug "225: made constant table ~a: [~d x T] in addrspace ~d" name n as)
                  g))))
    (cffi:with-foreign-object (ix :pointer 2)
      (setf (cffi:mem-aref ix :pointer 0) (llvm-const-int (llvm-int64-type) 0 nil)
            (cffi:mem-aref ix :pointer 1) idx)
      (let ((ptr (crisp.llvm-bindings:llvm-build-in-bounds-gep2 builder arr-ty g ix 2 "ctab_ptr")))
        (crisp.llvm-bindings:llvm-build-load2 builder elem ptr "ctab_val")))))

;; src/analysis/ops.lisp  (REPLACES %185-register-math-op-analyzers -- the LIVE copy: + FFT! / IFFT!)
(defun %185-register-math-op-analyzers ()
  "Registers analyze-185-math-op under every *185-math-op-names* name, in both :crisp-language
   and :crisp.compiler.  Called from register-ops-analyzers.
   Endeavour 211: also analyze-211-shift-op under every *211-shift-op-names* name.
   Endeavour 212: also analyze-212-vote-op under every *212-vote-op-names* name.
   Endeavour 225: also analyze-225-bit-reverse under OP-BIT-REVERSE, and analyze-225-const-table-ref
   under %225-CONST-TABLE-REF, and analyze-225-fft under FFT! / IFFT!."
  (let ((cl-pkg (find-package :crisp-language))
        (cc-pkg (find-package :crisp.compiler)))
    (dolist (name *185-math-op-names*)
      (setf (gethash (intern name cl-pkg) *expression-analyzers*) 'analyze-185-math-op)
      (setf (gethash (intern name cc-pkg) *expression-analyzers*) 'analyze-185-math-op))
    ;; P2: the integer bit operations
    (dolist (name *185-bit-op-names*)
      (setf (gethash (intern name cl-pkg) *expression-analyzers*) 'analyze-185-bit-op)
      (setf (gethash (intern name cc-pkg) *expression-analyzers*) 'analyze-185-bit-op))
    ;; Endeavour 211: shifts and rotates, count modulo the width
    (dolist (name *211-shift-op-names*)
      (setf (gethash (intern name cl-pkg) *expression-analyzers*) 'analyze-211-shift-op)
      (setf (gethash (intern name cc-pkg) *expression-analyzers*) 'analyze-211-shift-op))
    ;; Endeavour 212: the warp votes
    (dolist (entry *212-vote-op-names*)
      (setf (gethash (intern (car entry) cl-pkg) *expression-analyzers*) 'analyze-212-vote-op)
      (setf (gethash (intern (car entry) cc-pkg) *expression-analyzers*) 'analyze-212-vote-op))
    ;; Endeavour 225: op-bit-reverse
    (setf (gethash (intern "OP-BIT-REVERSE" cl-pkg) *expression-analyzers*) 'analyze-225-bit-reverse)
    (setf (gethash (intern "OP-BIT-REVERSE" cc-pkg) *expression-analyzers*) 'analyze-225-bit-reverse)
    ;; Endeavour 225: the internal compile-time constant table (fft!'s twiddles)
    (setf (gethash (intern "%225-CONST-TABLE-REF" cl-pkg) *expression-analyzers*) 'analyze-225-const-table-ref)
    (setf (gethash (intern "%225-CONST-TABLE-REF" cc-pkg) *expression-analyzers*) 'analyze-225-const-table-ref)
    ;; Endeavour 225 step 3: fft! / ifft!
    (dolist (nm '("FFT!" "IFFT!"))
      (setf (gethash (intern nm cl-pkg) *expression-analyzers*) 'analyze-225-fft)
      (setf (gethash (intern nm cc-pkg) *expression-analyzers*) 'analyze-225-fft)))
  (%register-accum-analyzers))


;; src/analysis/ops.lisp  (REPLACES %225-fft-expansion -- the LIVE copy: raw twiddle values)
(defun %225-fft-expansion (tile n w type inverse scale re-acc im-acc)
  "Endeavour 225: the Crisp code of an in-place radix-2 DIT FFT of TILE's N points by a workgroup of W
   threads (W a power of two), element type TYPE (float / double).  RE-ACC / IM-ACC are the accessor
   symbols of the real and imaginary parts, (real~ tile i) / (imag~ tile i).  Natural-order output.
     sync -> swap (e, reverse(e)) for e < reverse(e) -> sync -> per stage s (half = 2^s): each of the
     N/2 butterflies pairs i0 = 2 half (b >> s) + (b mod half) with i1 = i0 + half, w = W_N^(pos N/2half)
     from the twiddle tables -> sync.
   The pairs of one stage are disjoint, so a thread reads and writes its own pair with no barrier in
   between.  SCALE multiplies the last stage's results (omitted when 1).
   The twiddles go to %225-const-table-ref as RAW doubles with the type keyword: the table's analyzer
   makes them literals of TYPE (a Crisp D literal there was a symbol, not a number -- 16 caught it)."
  (let* ((id (incf *225-fft-counter*))
         (log2n (1- (integer-length n)))
         (half-n (floor n 2))
         (lid (%225-cl (format nil "%FFT~D-LID" id)))
         (tname (format nil "~(~a~)_~d~:[~;_inv~]" type n inverse))
         (tkey (if (eq type 'double) :double :float)))
    (multiple-value-bind (tre tim) (%225-twiddle-tables n inverse)
      (labels ((s (name) (%225-cl (format nil "%FFT~D-~A" id name)))
               (re (i) (list re-acc tile i))
               (im (i) (list im-acc tile i))
               (lit (x) (%225-real-literal x type))
               (over-threads (count var body-fn)
                 ;; VAR runs over 0 .. COUNT-1, W at a time, with a guard when W does not divide it.
                 (let ((rounds (ceiling count w)))
                   (if (= rounds 1)
                       `(,(%225-cl "LET") ((,var ,lid))
                         ,(if (< count w)
                              `(,(%225-cl "WHEN") (,(%225-cl "<") ,var ,(%225-ul count)) ,(funcall body-fn))
                              (funcall body-fn)))
                       (let ((j (s "J")))
                         `(,(%225-cl "DOTIMES") (,j ,rounds)
                           (,(%225-cl "LET") ((,var (,(%225-cl "+") ,lid
                                                     (,(%225-cl "*") (,(%225-cl "TO-ULONG") ,j) ,(%225-ul w)))))
                            ,(funcall body-fn)))))))
               (table (k name values)
                 `(,(%225-cl "%225-CONST-TABLE-REF") ,k ,tkey ,(format nil "__crisp_fft_~a_~a" name tname)
                   ,@values))
               (stage (st)
                 (let* ((half (expt 2 st))
                        (stride (floor n (* 2 half)))
                        (last (= st (1- log2n)))
                        (b (s (format nil "B~D" st))))
                   (over-threads
                    half-n b
                    (lambda ()
                      (let ((pos (s "POS")) (i0 (s "I0")) (i1 (s "I1")) (k (s "K"))
                            (wr (s "WR")) (wi (s "WI")) (ar (s "AR")) (ai (s "AI"))
                            (br (s "BR")) (bi (s "BI")) (tr (s "TR")) (ti (s "TI")))
                        (flet ((out (x) (if (and last (/= scale 1d0))
                                            `(,(%225-cl "*") ,(lit scale) ,x)
                                            x)))
                          `(,(%225-cl "LET")
                            ((,pos (,(%225-cl "LOGAND") ,b ,(%225-ul (1- half))))
                             (,i0 (,(%225-cl "+") (,(%225-cl "*") (,(%225-cl "SHIFT-RIGHT") ,b ,(%225-ul st))
                                                    ,(%225-ul (* 2 half)))
                                   ,pos))
                             (,i1 (,(%225-cl "+") ,i0 ,(%225-ul half)))
                             (,k (,(%225-cl "*") ,pos ,(%225-ul stride)))
                             (,wr ,(table k "re" tre))
                             (,wi ,(table k "im" tim))
                             (,ar ,(re i0)) (,ai ,(im i0)) (,br ,(re i1)) (,bi ,(im i1))
                             (,tr (,(%225-cl "-") (,(%225-cl "*") ,wr ,br) (,(%225-cl "*") ,wi ,bi)))
                             (,ti (,(%225-cl "+") (,(%225-cl "*") ,wr ,bi) (,(%225-cl "*") ,wi ,br))))
                            (,(%225-cl "SET!") ,(re i0) ,(out `(,(%225-cl "+") ,ar ,tr)))
                            (,(%225-cl "SET!") ,(im i0) ,(out `(,(%225-cl "+") ,ai ,ti)))
                            (,(%225-cl "SET!") ,(re i1) ,(out `(,(%225-cl "-") ,ar ,tr)))
                            (,(%225-cl "SET!") ,(im i1) ,(out `(,(%225-cl "-") ,ai ,ti))))))))))
               (swap-pass ()
                 (let ((e (s "E")) (r (s "R")) (xr (s "XR")) (xi (s "XI")) (yr (s "YR")) (yi (s "YI")))
                   (over-threads
                    n e
                    (lambda ()
                      `(,(%225-cl "LET")
                        ((,r (,(%225-cl "SHIFT-RIGHT") (,(%225-cl "OP-BIT-REVERSE") ,e) ,(%225-ul (- 64 log2n)))))
                        (,(%225-cl "WHEN") (,(%225-cl "<") ,e ,r)
                         (,(%225-cl "LET") ((,xr ,(re e)) (,xi ,(im e)) (,yr ,(re r)) (,yi ,(im r)))
                          (,(%225-cl "SET!") ,(re e) ,yr) (,(%225-cl "SET!") ,(im e) ,yi)
                          (,(%225-cl "SET!") ,(re r) ,xr) (,(%225-cl "SET!") ,(im r) ,xi)))))))))
        (let ((sync `(,(%225-cl "SYNC-WORKGROUP"))))
          `(,(%225-cl "LET") ((,lid (,(%225-cl "GET-LOCAL-ID") 0)))
            ,sync
            ,(swap-pass)
            ,sync
            ,@(loop for st below log2n append (list (stage st) sync))))))))


;; src/autodiff.lisp  (REPLACES %223-scratch-soa-uses-ok-p: fft! / ifft! are an accepted use, 225)
(defun %223-scratch-soa-uses-ok-p (tile struct binding body)
  "Endeavour 223: T when every occurrence of TILE in BODY, apart from its BINDING (by identity), is
   an INDEXED member access (m~ TILE i ..) -- read or set! place -- with m a member of STRUCT.  A
   member view (m~ TILE), a property, an argument or a bare use makes it NIL.
   Endeavour 225: (fft! TILE ..) and (ifft! TILE ..) are accepted too; the rewrite turns them into
   (%225-fft-planar! TILE__REAL TILE__IMAG ..)."
  (labels ((member-access-p (x)
             (and (consp x) (consp (cdr x)) (eq (second x) tile) (consp (cddr x))
                  (symbolp (car x)) (car x)
                  (let ((aname (symbol-name (car x))))
                    (and (> (length aname) 1)
                         (cl:char= (cl:char aname (1- (length aname))) #\~)
                         (%soa-find-member struct (make-symbol (subseq aname 0 (1- (length aname)))))))))
           (fft-p (x)
             (and (consp x) (consp (cdr x)) (eq (second x) tile) (symbolp (car x)) (car x)
                  (member (symbol-name (car x)) '("FFT!" "IFFT!") :test #'string=)))
           (ok (x)
             (cl:cond
               ((eq x tile) nil)
               ((atom x) t)
               ((eq x binding) t)
               ((member-access-p x) (every #'ok (cddr x)))
               ;; Endeavour 225: (fft! TILE ..) / (ifft! TILE ..) -- rewritten to the planar form
               ((fft-p x) (every #'ok (cddr x)))
               (t (loop for y on x
                        always (and (ok (car y))
                                    (or (listp (cdr y)) (not (eq (cdr y) tile)))))))))
    (ok body)))

;; src/autodiff.lisp  (REPLACES %223-rewrite-scratch-soa: fft! / ifft! become the planar form, 225)
(defun %223-rewrite-scratch-soa (form tiles)
  "Endeavour 223: FORM with each scratch soa-vector in TILES split per member.  TILES is a list of
   (BINDING TILE STRUCT N AS MEMBER-SYMS), MEMBER-SYMS an alist member-name-string -> new symbol.
   The binding becomes one (SYM (make-scratch-vector TYPE N :address-space AS)) per member, in
   place; (m~ TILE i ..) becomes (~ SYM_m i ..).
   Endeavour 225: (fft! TILE ..) / (ifft! TILE ..) becomes the planar transform over the members'
   vectors, (%225-fft-planar! SYM_real SYM_imag :inverse INV ..)."
  (cl:cond
    ((atom form) form)
    ;; Endeavour 225: (fft! TILE . keys) -> (%225-fft-planar! TILE__REAL TILE__IMAG :inverse INV . keys).
    ;; FIRST: the member-access clause below would take (fft! TILE :norm ..) for one.
    ((and (consp (cdr form)) (symbolp (car form)) (car form)
          (member (symbol-name (car form)) '("FFT!" "IFFT!") :test #'string=)
          (find (second form) tiles :key #'second))
     (let* ((entry (find (second form) tiles :key #'second))
            (syms (sixth entry))
            (re (cdr (assoc "REAL" syms :test #'string=)))
            (im (cdr (assoc "IMAG" syms :test #'string=))))
       (log:debug "225: ~s -> planar over ~s ~s" (car form) re im)
       (list* (intern "%225-FFT-PLANAR!" :crisp-language) re im
              :inverse (string= (symbol-name (car form)) "IFFT!")
              (cddr form))))
    ;; (m~ TILE i ..)
    ((and (consp (cdr form)) (consp (cddr form)) (symbolp (car form)) (car form)
          (find (second form) tiles :key #'second))
     (let* ((entry (find (second form) tiles :key #'second))
            (aname (symbol-name (car form)))
            (mname (subseq aname 0 (1- (length aname))))
            (sym (cdr (assoc mname (sixth entry) :test #'string=))))
       (list* '~ sym (mapcar (lambda (f) (%223-rewrite-scratch-soa f tiles)) (cddr form)))))
    ;; a LET whose binding list holds a tile binding
    ((and (symbolp (car form)) (car form) (string= (symbol-name (car form)) "LET")
          (consp (cdr form)) (listp (cadr form))
          (some (lambda (b) (find b tiles :key #'first :test #'eq)) (cadr form)))
     (list* (car form)
            (loop for b in (cadr form)
                  for entry = (find b tiles :key #'first :test #'eq)
                  if entry
                    append (destructuring-bind (binding tile struct n as member-syms) entry
                             (declare (ignore binding tile))
                             (loop for (mname . sym) in member-syms
                                   for m = (%soa-find-member struct (make-symbol mname))
                                   collect (list sym (list (find-symbol "MAKE-SCRATCH-VECTOR" :crisp.compiler)
                                                           (second m) n :address-space as))))
                  else collect (%223-rewrite-scratch-soa b tiles))
            (mapcar (lambda (f) (%223-rewrite-scratch-soa f tiles)) (cddr form))))
    (t
     (let ((head nil) (tail nil))
       (loop for y on form
             do (let ((cell (list (%223-rewrite-scratch-soa (car y) tiles))))
                  (if tail (setf (cdr tail) cell) (setf head cell))
                  (setf tail cell))
             finally (when (and tail (cdr (last form))) (setf (cdr tail) (cdr (last form)))))
       head))))

;; src/analysis/ops.lisp  (REPLACES %225-fft-expansion -- the LIVE copy: accessors may be functions)
(defun %225-fft-expansion (tile n w type inverse scale re-acc im-acc)
  "Endeavour 225: the Crisp code of an in-place radix-2 DIT FFT of TILE's N points by a workgroup of W
   threads (W a power of two), element type TYPE (float / double).  RE-ACC / IM-ACC are the accessor
   symbols of the real and imaginary parts, (real~ tile i) / (imag~ tile i) -- or functions of i
   returning the place (the planar form's (~ re-tile i)).  Natural-order output.
     sync -> swap (e, reverse(e)) for e < reverse(e) -> sync -> per stage s (half = 2^s): each of the
     N/2 butterflies pairs i0 = 2 half (b >> s) + (b mod half) with i1 = i0 + half, w = W_N^(pos N/2half)
     from the twiddle tables -> sync.
   The pairs of one stage are disjoint, so a thread reads and writes its own pair with no barrier in
   between.  SCALE multiplies the last stage's results (omitted when 1).
   The twiddles go to %225-const-table-ref as RAW doubles with the type keyword: the table's analyzer
   makes them literals of TYPE (a Crisp D literal there was a symbol, not a number -- 16 caught it)."
  (let* ((id (incf *225-fft-counter*))
         (log2n (1- (integer-length n)))
         (half-n (floor n 2))
         (lid (%225-cl (format nil "%FFT~D-LID" id)))
         (tname (format nil "~(~a~)_~d~:[~;_inv~]" type n inverse))
         (tkey (if (eq type 'double) :double :float)))
    (multiple-value-bind (tre tim) (%225-twiddle-tables n inverse)
      (labels ((s (name) (%225-cl (format nil "%FFT~D-~A" id name)))
               (re (i) (if (functionp re-acc) (funcall re-acc i) (list re-acc tile i)))
               (im (i) (if (functionp im-acc) (funcall im-acc i) (list im-acc tile i)))
               (lit (x) (%225-real-literal x type))
               (over-threads (count var body-fn)
                 ;; VAR runs over 0 .. COUNT-1, W at a time, with a guard when W does not divide it.
                 (let ((rounds (ceiling count w)))
                   (if (= rounds 1)
                       `(,(%225-cl "LET") ((,var ,lid))
                         ,(if (< count w)
                              `(,(%225-cl "WHEN") (,(%225-cl "<") ,var ,(%225-ul count)) ,(funcall body-fn))
                              (funcall body-fn)))
                       (let ((j (s "J")))
                         `(,(%225-cl "DOTIMES") (,j ,rounds)
                           (,(%225-cl "LET") ((,var (,(%225-cl "+") ,lid
                                                     (,(%225-cl "*") (,(%225-cl "TO-ULONG") ,j) ,(%225-ul w)))))
                            ,(funcall body-fn)))))))
               (table (k name values)
                 `(,(%225-cl "%225-CONST-TABLE-REF") ,k ,tkey ,(format nil "__crisp_fft_~a_~a" name tname)
                   ,@values))
               (stage (st)
                 (let* ((half (expt 2 st))
                        (stride (floor n (* 2 half)))
                        (last (= st (1- log2n)))
                        (b (s (format nil "B~D" st))))
                   (over-threads
                    half-n b
                    (lambda ()
                      (let ((pos (s "POS")) (i0 (s "I0")) (i1 (s "I1")) (k (s "K"))
                            (wr (s "WR")) (wi (s "WI")) (ar (s "AR")) (ai (s "AI"))
                            (br (s "BR")) (bi (s "BI")) (tr (s "TR")) (ti (s "TI")))
                        (flet ((out (x) (if (and last (/= scale 1d0))
                                            `(,(%225-cl "*") ,(lit scale) ,x)
                                            x)))
                          `(,(%225-cl "LET")
                            ((,pos (,(%225-cl "LOGAND") ,b ,(%225-ul (1- half))))
                             (,i0 (,(%225-cl "+") (,(%225-cl "*") (,(%225-cl "SHIFT-RIGHT") ,b ,(%225-ul st))
                                                    ,(%225-ul (* 2 half)))
                                   ,pos))
                             (,i1 (,(%225-cl "+") ,i0 ,(%225-ul half)))
                             (,k (,(%225-cl "*") ,pos ,(%225-ul stride)))
                             (,wr ,(table k "re" tre))
                             (,wi ,(table k "im" tim))
                             (,ar ,(re i0)) (,ai ,(im i0)) (,br ,(re i1)) (,bi ,(im i1))
                             (,tr (,(%225-cl "-") (,(%225-cl "*") ,wr ,br) (,(%225-cl "*") ,wi ,bi)))
                             (,ti (,(%225-cl "+") (,(%225-cl "*") ,wr ,bi) (,(%225-cl "*") ,wi ,br))))
                            (,(%225-cl "SET!") ,(re i0) ,(out `(,(%225-cl "+") ,ar ,tr)))
                            (,(%225-cl "SET!") ,(im i0) ,(out `(,(%225-cl "+") ,ai ,ti)))
                            (,(%225-cl "SET!") ,(re i1) ,(out `(,(%225-cl "-") ,ar ,tr)))
                            (,(%225-cl "SET!") ,(im i1) ,(out `(,(%225-cl "-") ,ai ,ti))))))))))
               (swap-pass ()
                 (let ((e (s "E")) (r (s "R")) (xr (s "XR")) (xi (s "XI")) (yr (s "YR")) (yi (s "YI")))
                   (over-threads
                    n e
                    (lambda ()
                      `(,(%225-cl "LET")
                        ((,r (,(%225-cl "SHIFT-RIGHT") (,(%225-cl "OP-BIT-REVERSE") ,e) ,(%225-ul (- 64 log2n)))))
                        (,(%225-cl "WHEN") (,(%225-cl "<") ,e ,r)
                         (,(%225-cl "LET") ((,xr ,(re e)) (,xi ,(im e)) (,yr ,(re r)) (,yi ,(im r)))
                          (,(%225-cl "SET!") ,(re e) ,yr) (,(%225-cl "SET!") ,(im e) ,yi)
                          (,(%225-cl "SET!") ,(re r) ,xr) (,(%225-cl "SET!") ,(im r) ,xi)))))))))
        (let ((sync `(,(%225-cl "SYNC-WORKGROUP"))))
          `(,(%225-cl "LET") ((,lid (,(%225-cl "GET-LOCAL-ID") 0)))
            ,sync
            ,(swap-pass)
            ,sync
            ,@(loop for st below log2n append (list (stage st) sync))))))))

;; src/analysis/ops.lisp
(defun analyze-225-fft-planar (expr env context location)
  "Endeavour 225 (step 3, A|D): (%225-fft-planar! RE IM &key inverse (norm :backward)) -- the transform of
   the complex tile held as two scratch VECTORS, RE (real parts) and IM (imaginary parts), in place.
   Internal: --differentiate's per-member split of a complex scratch tile (%223-rewrite-scratch-soa)
   writes it in place of (fft! tile), and its VJP (registered below) is itself one of these on the
   adjoint vectors.  Same expansion as fft!, through (~ RE i) / (~ IM i)."
  (destructuring-bind (op re im &key inverse (norm :backward)) expr
    (declare (ignore op))
    (let* ((f (compiler-context-current-compiling-function context))
           (info (gethash (cons f re) *225-scratch-tiles*))
           (info-im (gethash (cons f im) *225-scratch-tiles*))
           (elem (getf info :elem))
           (type (and (symbolp elem)
                      (find (symbol-name elem) '(float double) :key #'symbol-name :test #'string-equal)))
           (n (getf info :n))
           (w (%208-declared-local-size context))
           (tilde (%225-cl "~")))
      (unless (and info info-im type (eql n (getf info-im :n)) (integerp w))
        (error 'crisp-compiler-error
               :message (format nil "%225-fft-planar!: ~(~a~) / ~(~a~) are not two float or double scratch vectors of one length, or the workgroup size is unknown (~s ~s, W ~s)"
                                re im info info-im w)
               :source-location location))
      (log:debug "225: planar ~:[fft~;ifft~] over ~a / ~a: N = ~d, ~(~a~), W = ~d, norm ~(~a~)"
                 inverse re im n type w norm)
      (analyze-expression
       (%225-fft-expansion re n w type inverse (%225-fft-scale n norm inverse)
                           (lambda (i) (list tilde re i))
                           (lambda (i) (list tilde im i)))
       env context location))))

;; src/autodiff.lisp
(defun %225-fft-vjp (form ctx)
  "Endeavour 225 (D3): the VJP of (%225-fft-planar! RE IM :inverse INV :norm NORM) -- the same planar
   transform on the adjoint vectors RE_ADJ / IM_ADJ, with :inverse flipped and the scale kept: a
   transform s F (F the DFT matrix) has the backward s F^H, and F^H is the inverse transform without
   its 1/N.  So :backward <-> :forward swap (fft! :backward, scale 1, goes back by the unnormalized
   inverse, ifft! :forward), and :ortho / :none stay.  Linear: no primal value is needed.  The
   transform's own entry and exit barriers order it against the adjoint scatters around it."
  (declare (ignore ctx))
  (destructuring-bind (op re im &key inverse (norm :backward)) form
    (let ((adj (lambda (s) (intern (format nil "~A_ADJ" (symbol-name s)) (symbol-package s))))
          (bnorm (ecase norm (:backward :forward) (:forward :backward) (:ortho :ortho) (:none :none))))
      (log:debug "225: VJP of ~:[fft~;ifft~] ~(~a~) -> ~:[fft~;ifft~] ~(~a~) on ~a_ADJ / ~a_ADJ"
                 inverse norm (not inverse) bnorm re im)
      (list op (funcall adj re) (funcall adj im) :inverse (not inverse) :norm bnorm))))

(register-vjp "%225-FFT-PLANAR!" '%225-fft-vjp)

;; src/analysis/ops.lisp  (REPLACES %185-register-math-op-analyzers -- the LIVE copy: + %225-FFT-PLANAR!)
(defun %185-register-math-op-analyzers ()
  "Registers analyze-185-math-op under every *185-math-op-names* name, in both :crisp-language
   and :crisp.compiler.  Called from register-ops-analyzers.
   Endeavour 211: also analyze-211-shift-op under every *211-shift-op-names* name.
   Endeavour 212: also analyze-212-vote-op under every *212-vote-op-names* name.
   Endeavour 225: also analyze-225-bit-reverse under OP-BIT-REVERSE, and analyze-225-const-table-ref
   under %225-CONST-TABLE-REF, and analyze-225-fft under FFT! / IFFT!."
  (let ((cl-pkg (find-package :crisp-language))
        (cc-pkg (find-package :crisp.compiler)))
    (dolist (name *185-math-op-names*)
      (setf (gethash (intern name cl-pkg) *expression-analyzers*) 'analyze-185-math-op)
      (setf (gethash (intern name cc-pkg) *expression-analyzers*) 'analyze-185-math-op))
    ;; P2: the integer bit operations
    (dolist (name *185-bit-op-names*)
      (setf (gethash (intern name cl-pkg) *expression-analyzers*) 'analyze-185-bit-op)
      (setf (gethash (intern name cc-pkg) *expression-analyzers*) 'analyze-185-bit-op))
    ;; Endeavour 211: shifts and rotates, count modulo the width
    (dolist (name *211-shift-op-names*)
      (setf (gethash (intern name cl-pkg) *expression-analyzers*) 'analyze-211-shift-op)
      (setf (gethash (intern name cc-pkg) *expression-analyzers*) 'analyze-211-shift-op))
    ;; Endeavour 212: the warp votes
    (dolist (entry *212-vote-op-names*)
      (setf (gethash (intern (car entry) cl-pkg) *expression-analyzers*) 'analyze-212-vote-op)
      (setf (gethash (intern (car entry) cc-pkg) *expression-analyzers*) 'analyze-212-vote-op))
    ;; Endeavour 225: op-bit-reverse
    (setf (gethash (intern "OP-BIT-REVERSE" cl-pkg) *expression-analyzers*) 'analyze-225-bit-reverse)
    (setf (gethash (intern "OP-BIT-REVERSE" cc-pkg) *expression-analyzers*) 'analyze-225-bit-reverse)
    ;; Endeavour 225: the internal compile-time constant table (fft!'s twiddles)
    (setf (gethash (intern "%225-CONST-TABLE-REF" cl-pkg) *expression-analyzers*) 'analyze-225-const-table-ref)
    (setf (gethash (intern "%225-CONST-TABLE-REF" cc-pkg) *expression-analyzers*) 'analyze-225-const-table-ref)
    ;; Endeavour 225 step 3: fft! / ifft!
    (dolist (nm '("FFT!" "IFFT!"))
      (setf (gethash (intern nm cl-pkg) *expression-analyzers*) 'analyze-225-fft)
      (setf (gethash (intern nm cc-pkg) *expression-analyzers*) 'analyze-225-fft))
    (setf (gethash (intern "%225-FFT-PLANAR!" cl-pkg) *expression-analyzers*) 'analyze-225-fft-planar)
    (setf (gethash (intern "%225-FFT-PLANAR!" cc-pkg) *expression-analyzers*) 'analyze-225-fft-planar))
  (%register-accum-analyzers))


;; src/analysis/ops.lisp
(defun %225-declared-local-size (context)
  "Endeavour 225: the kernel's literal (local-size :set-to W) thread count, as %208-declared-local-size
   gives it -- or, while a BACKWARD kernel NAME_GRAD is analyzed, its forward kernel NAME's: the
   backward kernel's dispatch declarations are stored only after its body is analyzed, and it
   launches with the forward's geometry (the metacrisp of both says so).  NIL when unknown."
  (or (%208-declared-local-size context)
      (let* ((f (and context (compiler-context-current-compiling-function context)))
             (nm (and f (symbolp f) (symbol-name f)))
             (fwd (and nm (> (length nm) 5) (string-equal "_GRAD" nm :start2 (- (length nm) 5))
                       (find-symbol (subseq nm 0 (- (length nm) 5)) (symbol-package f))))
             (decl (and fwd (getf (gethash fwd *kernel-dispatch-declarations*) :local-size)))
             (pos (and (consp decl)
                       (position-if (lambda (x) (and (symbolp x) (string-equal (symbol-name x) "SET-TO"))) decl)))
             (dims (and pos (nth (1+ pos) decl))))
        (log:debug "225: ~a -> forward ~a's local-size ~s" f fwd decl)
        (cond ((integerp dims) dims)
              ((and (consp dims) (every #'integerp dims)) (reduce #'* dims))
              (t nil)))))

;; src/analysis/ops.lisp  (REPLACES analyze-225-fft -- the LIVE copy: a backward kernel's W is its forward's)
(defun analyze-225-fft (expr env context location)
  "Endeavour 225 (step 3): (fft! tile &key (norm :backward) (batch 1)) and (ifft! tile ...).  Checks
   the tile and the workgroup (each refusal says what to write -- design doc, FFT chapter, \"Limits
   and refusals\"), then analyzes the generated in-place radix-2 transform (%225-fft-expansion).
   Every thread of the workgroup must reach it: the expansion's barriers enforce that through the
   existing barrier rule."
  (let* ((op (first expr))
         (inverse (string-equal (symbol-name op) "IFFT!"))
         (name (if inverse "ifft!" "fft!"))
         (tile (second expr))
         (keys (cddr expr))
         (norm (getf keys :norm :backward))
         (batch (getf keys :batch 1)))
    (flet ((refuse (fmt &rest args)
             (error 'crisp-compiler-error
                    :message (format nil "~a: ~?" name fmt args)
                    :source-location location)))
      (unless (member norm '(:backward :ortho :forward :none))
        (refuse ":norm must be one of :backward :ortho :forward :none; got ~s" norm))
      (unless (eql batch 1)
        (refuse ":batch greater than 1 is not supported yet; batch over the grid instead (one FFT per workgroup), got ~s" batch))
      (let* ((f (compiler-context-current-compiling-function context))
             (info (and (symbolp tile) (gethash (cons f tile) *225-scratch-tiles*))))
        (unless (and info (eq (getf info :address-space) :local))
          (refuse "the tile must be workgroup scratch (make-scratch-vector or make-scratch-soa-vector of (complex T)); ~(~a~) is not"
                  tile))
        (let* ((elem (getf info :elem))
               (struct (%225-scratch-struct-name elem))
               (parts (and struct (ignore-errors (unmangle-template-struct-name struct))))
               (complex-p (and (consp parts) (symbolp (first parts))
                               (string-equal (symbol-name (first parts)) "COMPLEX")))
               (type (and complex-p (second parts)))
               (type (and type (find (symbol-name type) '(float double half bfloat16)
                                     :key #'symbol-name :test #'string-equal)))
               (n (getf info :n))
               (w (%225-declared-local-size context)))
          (unless complex-p
            (refuse "the tile's elements must be (complex T); they are ~(~a~)" elem))
          (unless (and (integerp n) (<= 2 n 4096) (= n (expt 2 (1- (integer-length n)))))
            (refuse "the tile's N must be a power of two from 2 to 4096; ~(~a~) has ~a" tile n))
          (unless (and (integerp w) (plusp w) (= w (expt 2 (1- (integer-length w)))))
            (refuse "needs a literal (local-size :set-to W), W a power of two -- the transform's butterflies are spread over the workgroup's threads at compile time; got ~s" w))
          (unless (member type '(float double))
            (refuse "a (complex ~(~a~)) tile is not supported yet (endeavour 225 step 4: 16-bit storage with fp32 compute)" type))
          (log:debug "225: ~a ~a: N = ~d, ~(~a~) ~(~a~), W = ~d, norm ~(~a~)"
                     name tile n type (getf info :layout) w norm)
          (analyze-expression
           (%225-fft-expansion tile n w type inverse (%225-fft-scale n norm inverse)
                               (%225-cl "REAL~") (%225-cl "IMAG~"))
           env context location))))))

;; src/analysis/ops.lisp  (REPLACES analyze-225-fft-planar -- the LIVE copy: a backward kernel's W is its forward's)
(defun analyze-225-fft-planar (expr env context location)
  "Endeavour 225 (step 3, A|D): (%225-fft-planar! RE IM &key inverse (norm :backward)) -- the transform of
   the complex tile held as two scratch VECTORS, RE (real parts) and IM (imaginary parts), in place.
   Internal: --differentiate's per-member split of a complex scratch tile (%223-rewrite-scratch-soa)
   writes it in place of (fft! tile), and its VJP (registered below) is itself one of these on the
   adjoint vectors.  Same expansion as fft!, through (~ RE i) / (~ IM i)."
  (destructuring-bind (op re im &key inverse (norm :backward)) expr
    (declare (ignore op))
    (let* ((f (compiler-context-current-compiling-function context))
           (info (gethash (cons f re) *225-scratch-tiles*))
           (info-im (gethash (cons f im) *225-scratch-tiles*))
           (elem (getf info :elem))
           (type (and (symbolp elem)
                      (find (symbol-name elem) '(float double) :key #'symbol-name :test #'string-equal)))
           (n (getf info :n))
           (w (%225-declared-local-size context))
           (tilde (%225-cl "~")))
      (unless (and info info-im type (eql n (getf info-im :n)) (integerp w))
        (error 'crisp-compiler-error
               :message (format nil "%225-fft-planar!: ~(~a~) / ~(~a~) are not two float or double scratch vectors of one length, or the workgroup size is unknown (~s ~s, W ~s)"
                                re im info info-im w)
               :source-location location))
      (log:debug "225: planar ~:[fft~;ifft~] over ~a / ~a: N = ~d, ~(~a~), W = ~d, norm ~(~a~)"
                 inverse re im n type w norm)
      (analyze-expression
       (%225-fft-expansion re n w type inverse (%225-fft-scale n norm inverse)
                           (lambda (i) (list tilde re i))
                           (lambda (i) (list tilde im i)))
       env context location))))


;;;; ----------------------------------------------------------------------
;;;; Endeavour 225 (BUG 209) -- the TOP-LEVEL primal replay of hand-filled scratch tiles.
;;;; A backward kernel replays the forward's bindings, not its statements.  Endeavour 149 refills a
;;;; tile a NESTED scope's binding reads (%ad-check-unresolved-primals in %gfw-process-let), but a
;;;; binding at the kernel's top level was never checked -- the replayed read saw an empty tile and
;;;; a nonlinear use of it got a silently wrong gradient (225/18-20; a plain tile, no FFT, too).
;;;; The top-level reads live in the primal replay LET at the kernel's head, so the refill cannot
;;;; go in the backward body (it would run after them): it is spliced INTO that LET, each statement
;;;; right after the binding that precedes it in the forward -- BUG 100's mechanism.
;;;; ----------------------------------------------------------------------

;; src/autodiff.lisp
(defvar *225-top-level-replay* nil
  "Endeavour 225 (BUG 209): the top-level fill statements the kernel's primal replay must re-run, an
   alist ((PRECEDING-BINDING-SYM ...) . STATEMENT) in forward order -- the binding symbols nearest
   first.  Set by %gbw-assemble-backward (%225-plan-top-level-replay), consumed by
   %ad-assemble-primal-replay.")

;; src/autodiff.lisp
(defun %225-plan-top-level-replay (flat-anf backward)
  "Endeavour 225 (BUG 209): the statements of the TOP-LEVEL sequence FLAT-ANF to re-run in the primal
   replay -- those that fill a scratch tile which a top-level binding reads, whose value BACKWARD uses,
   and which has no recoverable global source (Endeavour 149's test, at the top level).  The slice
   and its safety check are 149's (%ad-replay-slice, %ad-replay-check-safe).  Returns an alist
   ((B1 B2 ...) . STATEMENT): the top-level binding symbols before STATEMENT, nearest first."
  (let* ((binding-p (lambda (f) (and (consp f) (= (length f) 2) (symbolp (car f)) (car f)
                                     (not (member (symbol-name (car f)) '("FFT!" "IFFT!" "SET!")
                                                  :test #'string=)))))
         (tiles (remove-duplicates
                 (loop for f in flat-anf
                       for v = (and (funcall binding-p f) (second f))
                       when (and v (%ad-tile-read-p v)
                                 *ad-scratch-syms* (gethash (second v) *ad-scratch-syms*)
                                 (null (assoc (second v) *ad-tile-src-map*))
                                 (%vjp-form-mentions-any-p backward (list (first f))))
                         collect (second v))))
         (slice (and tiles (%ad-replay-slice flat-anf tiles))))
    (when slice
      (%ad-replay-check-safe slice tiles)
      (log:debug "225 (BUG 209): top-level primal replay of ~d statement(s) to refill ~a" (length slice) tiles)
      (loop for stmt in slice
            for pos = (position stmt flat-anf :test #'eq)
            collect (cons (loop for k from (1- pos) downto 0
                                for f = (nth k flat-anf)
                                when (funcall binding-p f) collect (car f))
                          stmt)))))

;; src/macros.lisp
(defun %225-assemble-primal-replay-core (bindings stmts body)
  "BUG 100's %ad-assemble-primal-replay, with one change (endeavour 225): the statements keyed to ONE
   binding are a GROUP, all emitted right after it -- a tile fill is several statements in a row,
   and the original looked each later one up among the bindings AFTER the split, found nothing and
   dropped it.  One statement per binding gives exactly the original shape:
       (let (b1 .. bK) STMT .. (let (..rest..) BODY))"
  (if (null stmts)
      `(let (,@bindings) ,body)
      (let* ((key (car (first stmts)))
             (group (loop for s in stmts while (eq (car s) key) collect (cdr s)))
             (rest (nthcdr (length group) stmts))
             (pos (position key bindings :key (lambda (b) (and (consp b) (first b))))))
        (if pos
            (progn
              (log:debug "BUG 100 / 225: replaying ~d statement(s) after binding ~a" (length group) key)
              `(let (,@(subseq bindings 0 (1+ pos)))
                 ,@group
                 ,(%225-assemble-primal-replay-core (nthcdr (1+ pos) bindings) rest body)))
            (progn
              (log:warn "BUG 100: version ~a is not in the primal replay; its reduction is not replayed" key)
              (%225-assemble-primal-replay-core bindings rest body))))))

;; src/macros.lisp  (REPLACES %ad-assemble-primal-replay: + the BUG 209 top-level fills, 225)
(defun %ad-assemble-primal-replay (bindings stmts body)
  "BUG 100.  The backward's primal replay around BODY: a LET of BINDINGS, SPLIT after each version
   symbol's binding so the reduction in STMTS (VERSION-SYM . STATEMENT) re-runs exactly there --
       (let (b1 .. (V%V1 V)) (reduce-warp #'+ V%V1 0.0) (let (..rest..) BODY))
   A statement whose version binding was dropped from the replay (an unreplayable dependency) cannot
   run and is skipped -- every later binding reading it was dropped with it.
   Endeavour 225 (BUG 209): the top-level tile fills planned in *225-top-level-replay* are merged in,
   each keyed to the nearest preceding binding that IS in the replay, and every statement is placed
   by its key's position (a stable sort keeps forward order).  A fill none of whose preceding
   bindings is replayed is refused: dropping it would bring the silent wrong gradient back."
  (let* ((plan *225-top-level-replay*)
         (keyed (loop for (syms . stmt) in plan
                      for key = (find-if (lambda (s) (find s bindings :key (lambda (b) (and (consp b) (first b)))))
                                         syms)
                      do (unless key
                           (error 'crisp-compiler-error
                                  :message (format nil "cannot differentiate: the backward must re-run ~s to rebuild a scratch tile it reads, but none of the bindings before it is in the primal replay (BUG 209)" stmt)
                                  :source-location nil))
                      collect (cons key stmt)))
         (all (stable-sort (append stmts keyed) #'<
                           :key (lambda (e) (position (car e) bindings :key (lambda (b) (and (consp b) (first b))))))))
    (setf *225-top-level-replay* nil)
    (when keyed
      (log:debug "225 (BUG 209): splicing ~d top-level fill statement(s) into the primal replay" (length keyed)))
    (%225-assemble-primal-replay-core bindings all body)))

;; src/autodiff.lisp  (REPLACES %ad-replay-fill-targets: a transform fills its tile(s), 225)
(defun %ad-replay-fill-targets (form)
  "Symbols FORM writes through an INDEXED or whole-tile store, at any depth.

   These are the writes that can FILL a tile, so this drives slice selection; it is
   also what decides observability, since an indexed write to something that is not
   scratch is a write to memory somebody else can see.

   Bare `(set! SYM v)` is deliberately NOT collected here -- an ANF scalar temp is
   assigned constantly and none of it is observable.  Scalar writes are checked
   separately, and only against the &out list."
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

;; src/autodiff.lisp  (REPLACES %gbw-assemble-backward: plans the BUG 209 top-level replay, 225)
(defun %gbw-assemble-backward (adjoint-map backward-forms flat-anf inputs input-types
                               any-output-double kernel-pkg)
  "The backward AST: one LET binding every adjoint the walk named (zeroed at its type) and the paired
   <var>_ADJ scratch for each make-scratch-* / make-register-tile binding, around BACKWARD-FORMS (which
   were pushed, so they are reversed here).  Then the Endeavour 146 ring-adjoint fixup, the
   Endeavour 149 top-level primal replay, and dead-scratch pruning.
   Endeavour 225 (BUG 209): also plans the replay of the top-level statements that fill a scratch
   tile a top-level primal binding reads (*225-top-level-replay*, %225-plan-top-level-replay)."
  (let* ((typed-zero-for
          (lambda (orig-sym)
            (let* ((idx (position orig-sym inputs))
                   (in-type (when idx (nth idx input-types))))
              ;; Endeavor 124 (AD issues) C: when ANY output promotes to
              ;; double, the whole backward chain runs in double — INCLUDING
              ;; float-input adjoints — so the adjoint accumulations don't mix
              ;; float and double. The narrower grad cell is reconciled by a
              ;; down-cast at the grad-cell write (%gbw-emit-input-grad-writes).
              (cond
               (in-type
                 (%ad-zero (or (%ad-promotes-to-double-p in-type) any-output-double)))
               (any-output-double (%ad-zero t))
               (t (%ad-zero nil))))))
         (local-bindings (loop for v being the hash-keys of adjoint-map
                               using (hash-value adv)
                               collect `(,adv ,(funcall typed-zero-for v))))
         ;; Phase 1c: auto-allocate <var>_ADJ paired scratch
         ;; tensors for each make-scratch-* binding in flat-anf.
         ;; The forward let-bindings already give us <var>; the
         ;; backward wants both <var> and <var>_ADJ.
         ;; Phase 1c initial: assumes same element-type (no
         ;; ulong→double promotion yet; defer to a sub-step).
         (scratch-adj-bindings
          (loop for form in flat-anf
                  when (and (consp form) (= (length form) 2)
                            (symbolp (car form))
                            (consp (cadr form)) (symbolp (caadr form))
                            (member (symbol-name (caadr form))
                                    '("MAKE-SCRATCH-VECTOR" "MAKE-SCRATCH-MATRIX"
                                                            "MAKE-SCRATCH-TENSOR" "MAKE-SCRATCH-CELL"
                                                            "MAKE-REGISTER-TILE")
                                    :test #'string=))
                collect (let* ((var (car form))
                               (var-adj (intern (format nil "~A_ADJ" (symbol-name var))
                                                (or kernel-pkg (symbol-package var)))))
                          (list var-adj (%mma-ad-adj-init (cadr form))))))
         (result `(let ,(append scratch-adj-bindings local-bindings)
                    ,@(nreverse backward-forms))))
    (log:debug "145: assembled backward AST:~%~s" result)
    ;; Endeavor 146: bind any ring adjoint the walk NAMED but did not BIND.
    ;; FLAT-ANF here is the normalized anf (see the setf at the top of generate-backward-walk), so
    ;; ring constructors are already in their canonical scratch-ring form.
    (let ((final (%ad-ensure-ring-adj-bindings result flat-anf kernel-pkg)))
      (log:debug "146: backward after ring-adjoint fixup:~%~s" final)
      ;; Endeavour 149: close the kernel's TOP-LEVEL statement sequence.  Every
      ;; inner scope had its chance to refill a tile as it closed (see
      ;; %gfw-process-let / %gfw-process-dotimes); this is the outermost one, so
      ;; whatever is still pending here is a primal nothing in the kernel can
      ;; rebuild, and %ad-replay-finish refuses.  Applied to FINAL rather than to
      ;; RESULT so the ring-adjoint fixup has already run: replay is spliced into
      ;; the body of the same outer LET that fixup adds bindings to.
      ;; Endeavour 225 (BUG 209): the TOP-LEVEL primal bindings that read a hand-filled scratch
      ;; tile were never checked, so nothing asked for the fill to be replayed and the replayed
      ;; read saw an empty tile.  Plan that replay now; %ad-assemble-primal-replay splices it into
      ;; the primal replay LET at the point the fill ran in the forward.
      (setf *225-top-level-replay* (%225-plan-top-level-replay flat-anf final))
      (%ad-prune-dead-scratch (%ad-replay-finish final flat-anf)))))


;; src/macros.lisp  (REPLACES %ad-assemble-primal-replay -- the LIVE copy: an unreplayed BUG 100 key sorts last)
(defun %ad-assemble-primal-replay (bindings stmts body)
  "BUG 100.  The backward's primal replay around BODY: a LET of BINDINGS, SPLIT after each version
   symbol's binding so the reduction in STMTS (VERSION-SYM . STATEMENT) re-runs exactly there --
       (let (b1 .. (V%V1 V)) (reduce-warp #'+ V%V1 0.0) (let (..rest..) BODY))
   A statement whose version binding was dropped from the replay (an unreplayable dependency) cannot
   run and is skipped -- every later binding reading it was dropped with it.
   Endeavour 225 (BUG 209): the top-level tile fills planned in *225-top-level-replay* are merged in,
   each keyed to the nearest preceding binding that IS in the replay, and every statement is placed
   by its key's position (a stable sort keeps forward order).  A fill none of whose preceding
   bindings is replayed is refused: dropping it would bring the silent wrong gradient back."
  (let* ((plan *225-top-level-replay*)
         (keyed (loop for (syms . stmt) in plan
                      for key = (find-if (lambda (s) (find s bindings :key (lambda (b) (and (consp b) (first b)))))
                                         syms)
                      do (unless key
                           (error 'crisp-compiler-error
                                  :message (format nil "cannot differentiate: the backward must re-run ~s to rebuild a scratch tile it reads, but none of the bindings before it is in the primal replay (BUG 209)" stmt)
                                  :source-location nil))
                      collect (cons key stmt)))
         (all (stable-sort (append stmts keyed) #'<
                           :key (lambda (e) (or (position (car e) bindings :key (lambda (b) (and (consp b) (first b))))
                                               ;; a BUG 100 version not in the replay: last, where
                                               ;; the core warns and skips it, as before
                                               most-positive-fixnum)))))
    (setf *225-top-level-replay* nil)
    (when keyed
      (log:debug "225 (BUG 209): splicing ~d top-level fill statement(s) into the primal replay" (length keyed)))
    (%225-assemble-primal-replay-core bindings all body)))


;;;; ----------------------------------------------------------------------
;;;; Endeavour 225, step 3 -- radix 4 / 8 by FUSING radix-2 stages in registers.  A fused stage loads
;;;; 2^r elements per thread, runs r radix-2 DIT stages on them in registers, and writes them back:
;;;; one barrier where radix 2 had r.  The arithmetic is exactly radix 2's (same twiddles, same
;;;; order), so it stays as correct, with the same bit-reversed input and natural-order output.
;;;; ----------------------------------------------------------------------

;; src/analysis/ops.lisp
(defparameter *225-fft-max-radix* 8
  "Endeavour 225: the largest radix fft! fuses its stages into -- 8 (three radix-2 stages per barrier),
   4, or 2 (the plain radix-2 lowering, kept reachable for A/B comparison).")

;; src/analysis/ops.lisp
(defun %225-fft-stage-plan (log2n max-r)
  "Endeavour 225: how the LOG2N radix-2 stages are grouped into fused stages, as a list of stage
   counts (each 1 .. MAX-R, MAX-R = log2 of *225-fft-max-radix*).  As many groups of MAX-R as fit; a
   remainder of 1 borrows from the last full group so no fused stage is a lone radix-2 unless N = 2
   or MAX-R is 1: 10 stages at radix 8 are 3 3 2 2, not 3 3 3 1."
  (cond ((<= log2n max-r) (list log2n))
        ((= max-r 1) (make-list log2n :initial-element 1))
        (t (multiple-value-bind (q rem) (floor log2n max-r)
             (cond ((zerop rem) (make-list q :initial-element max-r))
                   ((and (= rem 1) (>= max-r 3))
                    (append (make-list (1- q) :initial-element max-r) (list (1- max-r) 2)))
                   (t (append (make-list q :initial-element max-r) (list rem))))))))

;; src/analysis/ops.lisp  (REPLACES %225-fft-expansion -- the LIVE copy: fused radix-2^r stages)
(defun %225-fft-expansion (tile n w type inverse scale re-acc im-acc)
  "Endeavour 225: the Crisp code of an in-place DIT FFT of TILE's N points by a workgroup of W threads
   (W a power of two), element type TYPE (float / double).  RE-ACC / IM-ACC are the accessor symbols of
   the real and imaginary parts, (real~ tile i) / (imag~ tile i) -- or functions of i returning the
   place (the planar form's (~ re-tile i)).  Natural-order output.
     sync -> swap (e, reverse(e)) for e < reverse(e) -> sync -> per FUSED stage (radix 2^r, starting at
     radix-2 stage s, half = 2^s): each thread takes groups b = 0 .. N/2^r - 1, W at a time; group b is
     the 2^r elements  base + m half  (m = 0 .. 2^r - 1), base = 2^r half (b >> s) + (b mod half),
     loaded into registers; then for t = 0 .. r-1 the radix-2 stage s+t pairs m with m + 2^t (bit t of
     m clear) with twiddle W_N^k, k = (pos + (m mod 2^t) half) * N / 2^(s+t+1); then written back -> sync.
   The groups of one fused stage are disjoint, so a thread reads and writes its own group with no
   barrier in between.  SCALE multiplies the last fused stage's results (omitted when 1).  The
   twiddles go to %225-const-table-ref as RAW doubles with the type keyword (the table's analyzer
   makes them literals of TYPE).  *225-fft-max-radix* picks the fusion (%225-fft-stage-plan)."
  (let* ((id (incf *225-fft-counter*))
         (log2n (1- (integer-length n)))
         (max-r (1- (integer-length (max 2 *225-fft-max-radix*))))
         (plan (%225-fft-stage-plan log2n max-r))
         (lid (%225-cl (format nil "%FFT~D-LID" id)))
         (tname (format nil "~(~a~)_~d~:[~;_inv~]" type n inverse))
         (tkey (if (eq type 'double) :double :float)))
    (log:debug "225: fft expansion N = ~d, W = ~d, ~(~a~), fused stages ~s" n w type plan)
    (multiple-value-bind (tre tim) (%225-twiddle-tables n inverse)
      (labels ((s (name) (%225-cl (format nil "%FFT~D-~A" id name)))
               (op (name) (%225-cl name))
               (re (i) (if (functionp re-acc) (funcall re-acc i) (list re-acc tile i)))
               (im (i) (if (functionp im-acc) (funcall im-acc i) (list im-acc tile i)))
               (lit (x) (%225-real-literal x type))
               (over-threads (count var body-fn)
                 ;; VAR runs over 0 .. COUNT-1, W at a time, with a guard when W does not divide it.
                 (let ((rounds (ceiling count w)))
                   (if (= rounds 1)
                       `(,(op "LET") ((,var ,lid))
                         ,(if (< count w)
                              `(,(op "WHEN") (,(op "<") ,var ,(%225-ul count)) ,(funcall body-fn))
                              (funcall body-fn)))
                       (let ((j (s "J")))
                         `(,(op "DOTIMES") (,j ,rounds)
                           (,(op "LET") ((,var (,(op "+") ,lid
                                                (,(op "*") (,(op "TO-ULONG") ,j) ,(%225-ul w)))))
                            ,(funcall body-fn)))))))
               (table (k name values)
                 `(,(op "%225-CONST-TABLE-REF") ,k ,tkey ,(format nil "__crisp_fft_~a_~a" name tname)
                   ,@values))
               (fused-stage (s0 r last)
                 ;; r radix-2 stages starting at stage s0, fused in registers
                 (let* ((half (expt 2 s0))
                        (m-count (expt 2 r))
                        (b (s (format nil "B~D" s0)))
                        (pos (s (format nil "POS~D" s0)))
                        (base (s (format nil "BASE~D" s0)))
                        (vr (loop for m below m-count collect (s (format nil "S~D-VR~D" s0 m))))
                        (vi (loop for m below m-count collect (s (format nil "S~D-VI~D" s0 m))))
                        (idx (lambda (m) `(,(op "+") ,base ,(%225-ul (* m half))))))
                   (over-threads
                    (floor n m-count) b
                    (lambda ()
                      `(,(op "LET")
                        ((,pos (,(op "LOGAND") ,b ,(%225-ul (1- half))))
                         (,base (,(op "+") (,(op "*") (,(op "SHIFT-RIGHT") ,b ,(%225-ul s0))
                                             ,(%225-ul (* m-count half)))
                                 ,pos))
                         ,@(loop for m below m-count
                                 append (list (list (nth m vr) (re (funcall idx m)))
                                              (list (nth m vi) (im (funcall idx m))))))
                        ;; the r radix-2 stages, in registers
                        ,@(loop for tt below r
                                append
                                (loop for m below m-count
                                      when (not (logbitp tt m))
                                        append
                                        (let* ((m2 (+ m (expt 2 tt)))
                                               (stride (floor n (expt 2 (+ s0 tt 1))))
                                               (k (s (format nil "S~D-T~D-K~D" s0 tt m)))
                                               (wr (s (format nil "S~D-T~D-WR~D" s0 tt m)))
                                               (wi (s (format nil "S~D-T~D-WI~D" s0 tt m)))
                                               (tr (s (format nil "S~D-T~D-TR~D" s0 tt m)))
                                               (ti (s (format nil "S~D-T~D-TI~D" s0 tt m)))
                                               (ar (nth m vr)) (ai (nth m vi))
                                               (br (nth m2 vr)) (bi (nth m2 vi)))
                                          (list
                                           `(,(op "LET")
                                             ((,k (,(op "*") (,(op "+") ,pos ,(%225-ul (* (mod m (expt 2 tt)) half)))
                                                   ,(%225-ul stride)))
                                              (,wr ,(table k "re" tre))
                                              (,wi ,(table k "im" tim))
                                              (,tr (,(op "-") (,(op "*") ,wr ,br) (,(op "*") ,wi ,bi)))
                                              (,ti (,(op "+") (,(op "*") ,wr ,bi) (,(op "*") ,wi ,br))))
                                             ;; the m2 half first: it needs the OLD a
                                             (,(op "SET!") ,br (,(op "-") ,ar ,tr))
                                             (,(op "SET!") ,bi (,(op "-") ,ai ,ti))
                                             (,(op "SET!") ,ar (,(op "+") ,ar ,tr))
                                             (,(op "SET!") ,ai (,(op "+") ,ai ,ti)))))))
                        ;; write back (scaled after the last fused stage)
                        ,@(loop for m below m-count
                                append (flet ((out (x) (if (and last (/= scale 1d0))
                                                           `(,(op "*") ,(lit scale) ,x)
                                                           x)))
                                         (list `(,(op "SET!") ,(re (funcall idx m)) ,(out (nth m vr)))
                                               `(,(op "SET!") ,(im (funcall idx m)) ,(out (nth m vi)))))))))))
               (swap-pass ()
                 (let ((e (s "E")) (r (s "R")) (xr (s "XR")) (xi (s "XI")) (yr (s "YR")) (yi (s "YI")))
                   (over-threads
                    n e
                    (lambda ()
                      `(,(op "LET")
                        ((,r (,(op "SHIFT-RIGHT") (,(op "OP-BIT-REVERSE") ,e) ,(%225-ul (- 64 log2n)))))
                        (,(op "WHEN") (,(op "<") ,e ,r)
                         (,(op "LET") ((,xr ,(re e)) (,xi ,(im e)) (,yr ,(re r)) (,yi ,(im r)))
                          (,(op "SET!") ,(re e) ,yr) (,(op "SET!") ,(im e) ,yi)
                          (,(op "SET!") ,(re r) ,xr) (,(op "SET!") ,(im r) ,xi)))))))))
        (let ((sync `(,(op "SYNC-WORKGROUP"))))
          `(,(op "LET") ((,lid (,(op "GET-LOCAL-ID") 0)))
            ,sync
            ,(swap-pass)
            ,sync
            ,@(loop with s0 = 0
                    for (r . more) on plan
                    append (list (fused-stage s0 r (null more)) sync)
                    do (incf s0 r))))))))


;; src/analysis/ops.lisp  (REPLACES *225-fft-max-radix* -- the LIVE value: 4, BUG 210)
(defparameter *225-fft-max-radix* 4
  "Endeavour 225: the largest radix fft! fuses its stages into -- 8 (three radix-2 stages per barrier),
   4, or 2 (the plain radix-2 lowering, kept reachable for A/B comparison).  4 for now: radix 8 gives
   wrong bins on the BMG for N = 64 with W of 128 or 256 (right with W = 64, at N = 512 / 2048, and at
   radix 4) -- the same expansion, so it points below Crisp (BUG 210); to be compared on CUDA.")


;; src/analysis/ops.lisp  (REPLACES *225-fft-max-radix* -- the LIVE value: 2, BUG 210)
(defparameter *225-fft-max-radix* 2
  "Endeavour 225: the largest radix fft! fuses its stages into -- 8 (three radix-2 stages per barrier),
   4, or 2 (the plain radix-2 lowering).  2 for now: on the BMG, fused radix 4 / 8 give wrong bins for
   some N with a large workgroup (radix 4: N = 32, radix 8: N = 64, at W = 128 / 256; right at W = 64)
   though the arithmetic is radix 2's regrouped -- BUG 210.  The fused lowering is kept, and is compared
   on CUDA; radix 2 is right everywhere.")

;; ======================================================================
;; BUG 210 (narrow fix): the SPIR-V ControlBarrier is declared convergent.
;; Without it SimplifyCFG may thread a branch past the barrier and duplicate it onto
;; divergent paths (lanes then wait at different barriers -- undefined in SPIR-V;
;; the BMG computes wrong results).  NVPTX's llvm.nvvm.barrier0 is convergent already.
;; ======================================================================

;; src/codegen.lisp  (BUG 210)
(defun %mark-function-convergent (fn module)
  "Adds the `convergent` function attribute to FN (a function of MODULE) and returns FN.
   BUG 210: a call to a convergent function may not be made control-dependent on more values
   by the optimizer, so a barrier or other collective can't be duplicated onto divergent
   paths.  Adding it twice is harmless."
  (llvm-add-attribute-at-index
   fn +llvm-attribute-function-index+
   (crisp.llvm-bindings::llvm-create-enum-attribute
    (llvm-get-module-context module)
    (crisp.llvm-bindings::llvm-get-enum-attribute-kind-for-name "convergent" 10)
    0))
  fn)

;; src/codegen.lisp  (BUG 210: the declaration is convergent)
(defun %gen-spirv-warp-barrier (builder module)
  "Emits @__spirv_ControlBarrier(i32 3, i32 3, i32 264).
   Scope=Subgroup(3) MemScope=Subgroup(3) Semantics=AcquireRelease(8)|WorkgroupMemory(256).
   BUG 210: the declaration is convergent (%mark-function-convergent)."
  (let* ((i32-type (llvm-int32-type))
         (fn-name  "__spirv_ControlBarrier")
         (param-types (let ((arr (cffi:foreign-alloc 'llvm-type-ref :count 3)))
                        (setf (cffi:mem-aref arr 'llvm-type-ref 0) i32-type)
                        (setf (cffi:mem-aref arr 'llvm-type-ref 1) i32-type)
                        (setf (cffi:mem-aref arr 'llvm-type-ref 2) i32-type)
                        arr))
         (fn-type  (llvm-function-type (llvm-void-type) param-types 3 nil))
         (fn       (let ((ex (llvm-get-named-function module fn-name)))
                     (if (cffi:null-pointer-p ex)
                         (progn
                           (log:debug "BUG 210: declaring ~a convergent" fn-name)
                           (%mark-function-convergent (llvm-add-function module fn-name fn-type) module))
                         ex)))
         (args     (let ((arr (cffi:foreign-alloc 'llvm-value-ref :count 3)))
                     (setf (cffi:mem-aref arr 'llvm-value-ref 0) (llvm-const-int i32-type 3 nil))
                     (setf (cffi:mem-aref arr 'llvm-value-ref 1) (llvm-const-int i32-type 3 nil))
                     (setf (cffi:mem-aref arr 'llvm-value-ref 2) (llvm-const-int i32-type 264 nil))
                     arr)))
    (llvm-build-call2 builder fn-type fn args 3 "")
    (cffi:foreign-free args)
    (cffi:foreign-free param-types)
    (values nil nil)))

;; src/codegen.lisp  (BUG 210: the declaration is convergent)
(defun %gen-spirv-control-barrier (builder module)
  "Emits @__spirv_ControlBarrier(i32 2, i32 2, i32 264).
   Scope=Workgroup(2) MemScope=Workgroup(2) Semantics=AcquireRelease(8)|WorkgroupMemory(256).
   BUG 210: the declaration is convergent (%mark-function-convergent)."
  (let* ((i32-type (llvm-int32-type))
         (fn-name  "__spirv_ControlBarrier")
         (param-types (let ((arr (cffi:foreign-alloc 'llvm-type-ref :count 3)))
                        (setf (cffi:mem-aref arr 'llvm-type-ref 0) i32-type)
                        (setf (cffi:mem-aref arr 'llvm-type-ref 1) i32-type)
                        (setf (cffi:mem-aref arr 'llvm-type-ref 2) i32-type)
                        arr))
         (fn-type  (llvm-function-type (llvm-void-type) param-types 3 nil))
         (fn       (let ((ex (llvm-get-named-function module fn-name)))
                     (if (cffi:null-pointer-p ex)
                         (progn
                           (log:debug "BUG 210: declaring ~a convergent" fn-name)
                           (%mark-function-convergent (llvm-add-function module fn-name fn-type) module))
                         ex)))
         (args     (let ((arr (cffi:foreign-alloc 'llvm-value-ref :count 3)))
                     (setf (cffi:mem-aref arr 'llvm-value-ref 0) (llvm-const-int i32-type 2 nil))
                     (setf (cffi:mem-aref arr 'llvm-value-ref 1) (llvm-const-int i32-type 2 nil))
                     (setf (cffi:mem-aref arr 'llvm-value-ref 2) (llvm-const-int i32-type 264 nil))
                     arr)))
    (llvm-build-call2 builder fn-type fn args 3 "")
    (values nil nil)))


;; ======================================================================
;; Endeavour 225 step 4 (C9): (complex half) / (complex bfloat16) tiles.  The tile STORES 16 bits; the
;; transform computes in fp32 through a compiler-owned exchange buffer -- a float scratch vector of 2N
;; (re at i, im at N + i) bound as <TILE>-FFT-EXCHANGE around the expansion.  Pass 1 registers the same
;; buffer (scan-operator :before on fft! / ifft! / %225-fft-planar!), so both passes rebuild the same
;; implicit name <TILE>-FFT-EXCHANGE_FROM_<fn>_<n>.  The only rounding to 16 bits is the last stage's
;; store into the tile.
;; ======================================================================

;; src/analysis/ops.lisp  (endeavour 225 step 4)
(defvar *225-scan-soa-tiles* (make-hash-table :test #'equal)
  "Endeavour 225 step 4: Pass 1's record of the scratch SOA tiles, (fn . binding) -> (STRUCT-TYPE N),
   from (%soa-over-scratch STRUCT-TYPE AS N storage).  *scratch-tile-dims* sees only an soa tile's
   ulong words, not its element type.")

;; src/analysis/ops.lisp  (endeavour 225 step 4)
(defun %225-fft-exchange-name (tile)
  "Endeavour 225 step 4: the DETERMINISTIC binding name of TILE's fp32 exchange buffer,
   <TILE>-FFT-EXCHANGE in TILE's package.  Pass 1 and analysis must build the same name: codegen finds
   the implicit parameter by rebuilding <binding>_FROM_<fn>_<n>."
  (intern (format nil "~a-FFT-EXCHANGE" (symbol-name tile))
          (or (symbol-package tile) (find-package :crisp-language))))

;; src/analysis/ops.lisp  (endeavour 225 step 4)
(defun %225-16bit-real-p (type)
  "Endeavour 225 step 4: T if TYPE (a symbol, any package) names half or bfloat16."
  (and (symbolp type) type
       (member (symbol-name type) '("HALF" "BFLOAT16") :test #'string-equal)
       t))

;; src/analysis/ops.lisp  (endeavour 225 step 4)
(defun %225-scan-16bit-element-p (elem)
  "Endeavour 225 step 4 (Pass 1): T if a scratch tile's element type ELEM is 16-bit -- HALF /
   BFLOAT16 itself (a planar part), (COMPLEX HALF) / (COMPLEX BFLOAT16), or the instance struct
   COMPLEX_HALF / COMPLEX_BFLOAT16."
  (cl:cond
    ((consp elem)
     (and (symbolp (first elem)) (string-equal (symbol-name (first elem)) "COMPLEX")
          (%225-16bit-real-p (second elem))))
    ((and (symbolp elem) elem)
     (or (%225-16bit-real-p elem)
         (member (symbol-name elem) '("COMPLEX_HALF" "COMPLEX_BFLOAT16") :test #'string-equal)))
    (t nil)))

;; src/analysis/ops.lisp  (endeavour 225 step 4)
(defun %225-fft-exchange-let (xch n body)
  "Endeavour 225 step 4: (let ((XCH (make-scratch-vector float 2N))) BODY) -- the one form both Pass 1
   (with BODY nil) and analysis use, so they register and find the same scratch."
  `(,(%225-cl "LET") ((,xch (,(%225-cl "MAKE-SCRATCH-VECTOR") ,(%225-cl "FLOAT") ,(* 2 n))))
    ,body))

;; src/analysis/ops.lisp  (endeavour 225 step 4)
(defun %225-fft-with-exchange (tile n w type inverse scale re-acc im-acc)
  "Endeavour 225 step 4: the transform of TILE (%225-fft-expansion).  A 16-bit TYPE (half / bfloat16)
   computes in fp32 through the exchange buffer <TILE>-FFT-EXCHANGE bound around it
   (%225-fft-exchange-let); the tile is read once (converted up) and written once (rounded to TYPE)."
  (if (%225-16bit-real-p type)
      (let ((xch (%225-fft-exchange-name tile)))
        (log:debug "225 step 4: ~a holds ~(~a~); fp32 exchange buffer ~a (~d floats)" tile type xch (* 2 n))
        (%225-fft-exchange-let
         xch n
         (%225-fft-expansion tile n w 'float inverse scale re-acc im-acc :xch xch :store-type type)))
      (%225-fft-expansion tile n w type inverse scale re-acc im-acc)))

;; src/analysis/ops.lisp  (endeavour 225 step 4)
(defun %225-scan-fft-exchange (op args)
  "Endeavour 225 step 4 (Pass 1): when (OP . ARGS) -- fft!, ifft! or %225-fft-planar! -- transforms a
   16-bit tile, scan the exchange buffer's LET (%225-fft-exchange-let) so Pass 1 registers it as an
   implicit scratch parameter, exactly where analysis will bind it."
  (let* ((tile (first args))
         (fn (compiler-context-scanning-function-name *compiler-context*))
         (key (cons fn tile))
         (soa (and (symbolp tile) (gethash key *225-scan-soa-tiles*)))
         (dims (and (symbolp tile) (not soa) (gethash key *scratch-tile-dims*)))
         (elem (if soa (first soa) (getf dims :element-type)))
         (n (if soa (second soa) (first (getf dims :box-dims)))))
    (log:debug "225 step 4 Pass 1: ~a of ~a in ~a: element ~s, N ~s" op tile fn elem n)
    (when (and (integerp n) (%225-scan-16bit-element-p elem))
      (log:debug "225 step 4 Pass 1: registering ~a" (%225-fft-exchange-name tile))
      (scan-form (%225-fft-exchange-let (%225-fft-exchange-name tile) n nil)))))

;; src/analysis/ops.lisp  (endeavour 225 step 4: Pass 1 registers a 16-bit tile's exchange buffer)
(macrolet ((def-225-fft-scanners (&rest names)
             `(progn
                ,@(loop for name in names
                        append (loop for pkg in '(:crisp.compiler :crisp-language)
                                     collect `(defmethod scan-operator :before
                                                  ((op (eql (intern ,name (find-package ,pkg)))) args)
                                                (%225-scan-fft-exchange op args)))))))
  (def-225-fft-scanners "FFT!" "IFFT!" "%225-FFT-PLANAR!"))

;; src/analysis/ops.lisp  (endeavour 225 step 4)
(defmethod scan-operator :before ((op (eql '%soa-over-scratch)) args)
  "Endeavour 225 step 4: Pass 1 records an soa scratch tile's element struct and length
   (*225-scan-soa-tiles*) under the binding being scanned, for a later fft! of it."
  (let ((b (compiler-context-current-binding-name *compiler-context*))
        (fn (compiler-context-scanning-function-name *compiler-context*)))
    (when (and b (integerp (third args)))
      (setf (gethash (cons fn b) *225-scan-soa-tiles*) (list (first args) (third args))))))

;; src/analysis/ops.lisp  (REPLACES %225-fft-expansion -- step 4: the fp32 exchange buffer of a
;; 16-bit tile, C9)
(defun %225-fft-expansion (tile n w type inverse scale re-acc im-acc &key xch store-type)
  "Endeavour 225: the Crisp code of an in-place DIT FFT of TILE's N points by a workgroup of W threads
   (W a power of two), element type TYPE (float / double).  RE-ACC / IM-ACC are the accessor symbols of
   the real and imaginary parts, (real~ tile i) / (imag~ tile i) -- or functions of i returning the
   place (the planar form's (~ re-tile i)).  Natural-order output.
     sync -> swap (e, reverse(e)) for e < reverse(e) -> sync -> per FUSED stage (radix 2^r, starting at
     radix-2 stage s, half = 2^s): each thread takes groups b = 0 .. N/2^r - 1, W at a time; group b is
     the 2^r elements  base + m half  (m = 0 .. 2^r - 1), base = 2^r half (b >> s) + (b mod half),
     loaded into registers; then for t = 0 .. r-1 the radix-2 stage s+t pairs m with m + 2^t (bit t of
     m clear) with twiddle W_N^k, k = (pos + (m mod 2^t) half) * N / 2^(s+t+1); then written back -> sync.
   The groups of one fused stage are disjoint, so a thread reads and writes its own group with no
   barrier in between.  SCALE multiplies the last fused stage's results (omitted when 1).  The
   twiddles go to %225-const-table-ref as RAW doubles with the type keyword (the table's analyzer
   makes them literals of TYPE).  *225-fft-max-radix* picks the fusion (%225-fft-stage-plan).
   Step 4 (C9): with XCH -- a float scratch vector of 2N, re at i and im at N + i -- the tile holds
   STORE-TYPE (half / bfloat16) and TYPE is float.  The bit reversal is then an out-of-place permute
   into XCH (converting up), every stage works in XCH, and the LAST stage writes the tile through
   (to-<store-type> ...): the only rounding to 16 bits is that final store."
  (let* ((id (incf *225-fft-counter*))
         (log2n (1- (integer-length n)))
         (max-r (1- (integer-length (max 2 *225-fft-max-radix*))))
         (plan (%225-fft-stage-plan log2n max-r))
         (lid (%225-cl (format nil "%FFT~D-LID" id)))
         (tname (format nil "~(~a~)_~d~:[~;_inv~]" type n inverse))
         (tkey (if (eq type 'double) :double :float)))
    (log:debug "225: fft expansion N = ~d, W = ~d, ~(~a~), fused stages ~s, exchange ~a (~(~a~) storage)"
               n w type plan xch store-type)
    (multiple-value-bind (tre tim) (%225-twiddle-tables n inverse)
      (labels ((s (name) (%225-cl (format nil "%FFT~D-~A" id name)))
               (op (name) (%225-cl name))
               (re (i) (if (functionp re-acc) (funcall re-acc i) (list re-acc tile i)))
               (im (i) (if (functionp im-acc) (funcall im-acc i) (list im-acc tile i)))
               ;; the working storage of the stages: XCH when given (step 4), else the tile
               (xre (i) (if xch (list (op "~") xch i) (re i)))
               (xim (i) (if xch (list (op "~") xch (list (op "+") i (%225-ul n))) (im i)))
               (lit (x) (%225-real-literal x type))
               (over-threads (count var body-fn)
                 ;; VAR runs over 0 .. COUNT-1, W at a time, with a guard when W does not divide it.
                 (let ((rounds (ceiling count w)))
                   (if (= rounds 1)
                       `(,(op "LET") ((,var ,lid))
                         ,(if (< count w)
                              `(,(op "WHEN") (,(op "<") ,var ,(%225-ul count)) ,(funcall body-fn))
                              (funcall body-fn)))
                       (let ((j (s "J")))
                         `(,(op "DOTIMES") (,j ,rounds)
                           (,(op "LET") ((,var (,(op "+") ,lid
                                                (,(op "*") (,(op "TO-ULONG") ,j) ,(%225-ul w)))))
                            ,(funcall body-fn)))))))
               (table (k name values)
                 `(,(op "%225-CONST-TABLE-REF") ,k ,tkey ,(format nil "__crisp_fft_~a_~a" name tname)
                   ,@values))
               (fused-stage (s0 r last)
                 ;; r radix-2 stages starting at stage s0, fused in registers
                 (let* ((half (expt 2 s0))
                        (m-count (expt 2 r))
                        (b (s (format nil "B~D" s0)))
                        (pos (s (format nil "POS~D" s0)))
                        (base (s (format nil "BASE~D" s0)))
                        (vr (loop for m below m-count collect (s (format nil "S~D-VR~D" s0 m))))
                        (vi (loop for m below m-count collect (s (format nil "S~D-VI~D" s0 m))))
                        (idx (lambda (m) `(,(op "+") ,base ,(%225-ul (* m half))))))
                   (over-threads
                    (floor n m-count) b
                    (lambda ()
                      `(,(op "LET")
                        ((,pos (,(op "LOGAND") ,b ,(%225-ul (1- half))))
                         (,base (,(op "+") (,(op "*") (,(op "SHIFT-RIGHT") ,b ,(%225-ul s0))
                                             ,(%225-ul (* m-count half)))
                                 ,pos))
                         ,@(loop for m below m-count
                                 append (list (list (nth m vr) (xre (funcall idx m)))
                                              (list (nth m vi) (xim (funcall idx m))))))
                        ;; the r radix-2 stages, in registers
                        ,@(loop for tt below r
                                append
                                (loop for m below m-count
                                      when (not (logbitp tt m))
                                        append
                                        (let* ((m2 (+ m (expt 2 tt)))
                                               (stride (floor n (expt 2 (+ s0 tt 1))))
                                               (k (s (format nil "S~D-T~D-K~D" s0 tt m)))
                                               (wr (s (format nil "S~D-T~D-WR~D" s0 tt m)))
                                               (wi (s (format nil "S~D-T~D-WI~D" s0 tt m)))
                                               (tr (s (format nil "S~D-T~D-TR~D" s0 tt m)))
                                               (ti (s (format nil "S~D-T~D-TI~D" s0 tt m)))
                                               (ar (nth m vr)) (ai (nth m vi))
                                               (br (nth m2 vr)) (bi (nth m2 vi)))
                                          (list
                                           `(,(op "LET")
                                             ((,k (,(op "*") (,(op "+") ,pos ,(%225-ul (* (mod m (expt 2 tt)) half)))
                                                   ,(%225-ul stride)))
                                              (,wr ,(table k "re" tre))
                                              (,wi ,(table k "im" tim))
                                              (,tr (,(op "-") (,(op "*") ,wr ,br) (,(op "*") ,wi ,bi)))
                                              (,ti (,(op "+") (,(op "*") ,wr ,bi) (,(op "*") ,wi ,br))))
                                             ;; the m2 half first: it needs the OLD a
                                             (,(op "SET!") ,br (,(op "-") ,ar ,tr))
                                             (,(op "SET!") ,bi (,(op "-") ,ai ,ti))
                                             (,(op "SET!") ,ar (,(op "+") ,ar ,tr))
                                             (,(op "SET!") ,ai (,(op "+") ,ai ,ti)))))))
                        ;; write back (scaled after the last fused stage)
                        ,@(loop for m below m-count
                                append (flet ((out (x) (if (and last (/= scale 1d0))
                                                           `(,(op "*") ,(lit scale) ,x)
                                                           x)))
                                         (if (and last xch)
                                             ;; step 4: the one rounding to STORE-TYPE
                                             (let ((to (op (format nil "TO-~A" store-type))))
                                               (list `(,(op "SET!") ,(re (funcall idx m)) (,to ,(out (nth m vr))))
                                                     `(,(op "SET!") ,(im (funcall idx m)) (,to ,(out (nth m vi))))))
                                             (list `(,(op "SET!") ,(xre (funcall idx m)) ,(out (nth m vr)))
                                                   `(,(op "SET!") ,(xim (funcall idx m)) ,(out (nth m vi))))))))))))
               (permute-pass ()
                 ;; step 4: tile[e] -> XCH[reverse(e)], up-converted; out of place, so no swap
                 (let ((e (s "E")) (r (s "R")))
                   (over-threads
                    n e
                    (lambda ()
                      `(,(op "LET")
                        ((,r (,(op "SHIFT-RIGHT") (,(op "OP-BIT-REVERSE") ,e) ,(%225-ul (- 64 log2n)))))
                        (,(op "SET!") ,(xre r) (,(op "TO-FLOAT") ,(re e)))
                        (,(op "SET!") ,(xim r) (,(op "TO-FLOAT") ,(im e))))))))
               (swap-pass ()
                 (let ((e (s "E")) (r (s "R")) (xr (s "XR")) (xi (s "XI")) (yr (s "YR")) (yi (s "YI")))
                   (over-threads
                    n e
                    (lambda ()
                      `(,(op "LET")
                        ((,r (,(op "SHIFT-RIGHT") (,(op "OP-BIT-REVERSE") ,e) ,(%225-ul (- 64 log2n)))))
                        (,(op "WHEN") (,(op "<") ,e ,r)
                         (,(op "LET") ((,xr ,(re e)) (,xi ,(im e)) (,yr ,(re r)) (,yi ,(im r)))
                          (,(op "SET!") ,(re e) ,yr) (,(op "SET!") ,(im e) ,yi)
                          (,(op "SET!") ,(re r) ,xr) (,(op "SET!") ,(im r) ,xi)))))))))
        (let ((sync `(,(op "SYNC-WORKGROUP"))))
          `(,(op "LET") ((,lid (,(op "GET-LOCAL-ID") 0)))
            ,sync
            ,(if xch (permute-pass) (swap-pass))
            ,sync
            ,@(loop with s0 = 0
                    for (r . more) on plan
                    append (list (fused-stage s0 r (null more)) sync)
                    do (incf s0 r))))))))

;; src/analysis/ops.lisp  (REPLACES analyze-225-fft -- step 4: 16-bit tiles)
(defun analyze-225-fft (expr env context location)
  "Endeavour 225 (step 3): (fft! tile &key (norm :backward) (batch 1)) and (ifft! tile ...).  Checks
   the tile and the workgroup (each refusal says what to write -- design doc, FFT chapter, \"Limits
   and refusals\"), then analyzes the generated in-place radix-2 transform (%225-fft-expansion).
   Every thread of the workgroup must reach it: the expansion's barriers enforce that through the
   existing barrier rule.
   Step 4: a (complex half) / (complex bfloat16) tile computes in fp32 through a compiler-owned
   exchange buffer (%225-fft-with-exchange; Pass 1 registers it, %225-scan-fft)."
  (let* ((op (first expr))
         (inverse (string-equal (symbol-name op) "IFFT!"))
         (name (if inverse "ifft!" "fft!"))
         (tile (second expr))
         (keys (cddr expr))
         (norm (getf keys :norm :backward))
         (batch (getf keys :batch 1)))
    (flet ((refuse (fmt &rest args)
             (error 'crisp-compiler-error
                    :message (format nil "~a: ~?" name fmt args)
                    :source-location location)))
      (unless (member norm '(:backward :ortho :forward :none))
        (refuse ":norm must be one of :backward :ortho :forward :none; got ~s" norm))
      (unless (eql batch 1)
        (refuse ":batch greater than 1 is not supported yet; batch over the grid instead (one FFT per workgroup), got ~s" batch))
      (let* ((f (compiler-context-current-compiling-function context))
             (info (and (symbolp tile) (gethash (cons f tile) *225-scratch-tiles*))))
        (unless (and info (eq (getf info :address-space) :local))
          (refuse "the tile must be workgroup scratch (make-scratch-vector or make-scratch-soa-vector of (complex T)); ~(~a~) is not"
                  tile))
        (let* ((elem (getf info :elem))
               (struct (%225-scratch-struct-name elem))
               (parts (and struct (ignore-errors (unmangle-template-struct-name struct))))
               (complex-p (and (consp parts) (symbolp (first parts))
                               (string-equal (symbol-name (first parts)) "COMPLEX")))
               (type (and complex-p (second parts)))
               (type (and type (find (symbol-name type) '(float double half bfloat16)
                                     :key #'symbol-name :test #'string-equal)))
               (n (getf info :n))
               (w (%225-declared-local-size context)))
          (unless complex-p
            (refuse "the tile's elements must be (complex T); they are ~(~a~)" elem))
          (unless (and (integerp n) (<= 2 n 4096) (= n (expt 2 (1- (integer-length n)))))
            (refuse "the tile's N must be a power of two from 2 to 4096; ~(~a~) has ~a" tile n))
          (unless (and (integerp w) (plusp w) (= w (expt 2 (1- (integer-length w)))))
            (refuse "needs a literal (local-size :set-to W), W a power of two -- the transform's butterflies are spread over the workgroup's threads at compile time; got ~s" w))
          (unless (member type '(float double half bfloat16))
            (refuse "the tile's elements must be (complex float), (complex double), (complex half) or (complex bfloat16); they are (complex ~(~a~))" type))
          (log:debug "225: ~a ~a: N = ~d, ~(~a~) ~(~a~), W = ~d, norm ~(~a~)"
                     name tile n type (getf info :layout) w norm)
          (analyze-expression
           (%225-fft-with-exchange tile n w type inverse (%225-fft-scale n norm inverse)
                                   (%225-cl "REAL~") (%225-cl "IMAG~"))
           env context location))))))

;; src/analysis/ops.lisp  (REPLACES analyze-225-fft-planar -- step 4: 16-bit vectors)
(defun analyze-225-fft-planar (expr env context location)
  "Endeavour 225 (step 3, A|D): (%225-fft-planar! RE IM &key inverse (norm :backward)) -- the transform of
   the complex tile held as two scratch VECTORS, RE (real parts) and IM (imaginary parts), in place.
   Internal: --differentiate's per-member split of a complex scratch tile (%223-rewrite-scratch-soa)
   writes it in place of (fft! tile), and its VJP (registered below) is itself one of these on the
   adjoint vectors.  Same expansion as fft!, through (~ RE i) / (~ IM i).
   Step 4: half / bfloat16 vectors go through the fp32 exchange buffer (%225-fft-with-exchange)."
  (destructuring-bind (op re im &key inverse (norm :backward)) expr
    (declare (ignore op))
    (let* ((f (compiler-context-current-compiling-function context))
           (info (gethash (cons f re) *225-scratch-tiles*))
           (info-im (gethash (cons f im) *225-scratch-tiles*))
           (elem (getf info :elem))
           (type (and (symbolp elem)
                      (find (symbol-name elem) '(float double half bfloat16) :key #'symbol-name :test #'string-equal)))
           (n (getf info :n))
           (w (%225-declared-local-size context))
           (tilde (%225-cl "~")))
      (unless (and info info-im type (eql n (getf info-im :n)) (integerp w))
        (error 'crisp-compiler-error
               :message (format nil "%225-fft-planar!: ~(~a~) / ~(~a~) are not two float, double, half or bfloat16 scratch vectors of one length, or the workgroup size is unknown (~s ~s, W ~s)"
                                re im info info-im w)
               :source-location location))
      (log:debug "225: planar ~:[fft~;ifft~] over ~a / ~a: N = ~d, ~(~a~), W = ~d, norm ~(~a~)"
                 inverse re im n type w norm)
      (analyze-expression
       (%225-fft-with-exchange re n w type inverse (%225-fft-scale n norm inverse)
                               (lambda (i) (list tilde re i))
                               (lambda (i) (list tilde im i)))
       env context location))))

;; src/analysis/ops.lisp  (REPLACES *225-fft-max-radix* -- the LIVE value: 8.  BUG 210 is fixed: the barrier
;; is convergent, and radix 4 / 8 pass every 225 spec on the BMG and on CUDA)
(defparameter *225-fft-max-radix* 8
  "Endeavour 225: the largest radix fft! fuses its radix-2 stages into (8, 4 or 2).  A radix-2^r group
   keeps 2^r elements per thread in registers through r stages with one barrier, where radix 2 takes r
   barriers.  Was 2 while BUG 210 (a non-convergent barrier, duplicated by SimplifyCFG) made fused
   stages miscompute on the BMG.")

;; src/codegen.lisp  (endeavour 225: deterministic constant-table names)
(defvar *225-const-table-names* (make-hash-table :test #'equal)
  "Endeavour 225: (module-address . constant-addresses) -> the table's name, so a table's name is
   computed once per module.  LLVM uniques constants within a context, so the addresses identify the
   content inside one compile; the NAME comes from the printed values (%225-const-table-name).")

;; src/codegen.lisp  (endeavour 225)
(defun %225-fnv1a-64 (string)
  "Endeavour 225: the 64-bit FNV-1a hash of STRING's character codes -- deterministic across processes
   and Lisp images, and over the WHOLE string (sxhash of a list only looks at a prefix)."
  (let ((h #xcbf29ce484222325))
    (loop for ch across string
          do (setf h (ldb (byte 64 0) (* (logxor h (char-code ch)) #x100000001b3))))
    h))

;; src/codegen.lisp  (endeavour 225)
(defun %225-const-table-name (consts)
  "Endeavour 225: the global name of the constant table holding the LLVM constants CONSTS:
   __crisp_const_table_<n>_<FNV-1a of the printed constants>.  Was a hash of the constants' ADDRESSES
   (different in every compile, and sxhash only saw a prefix of the list).  Cached per module."
  (let* ((key (cons (and *compiler-session* (compiler-session-module *compiler-session*)
                         (cffi:pointer-address (compiler-session-module *compiler-session*)))
                    (mapcar #'cffi:pointer-address consts))))
    (or (gethash key *225-const-table-names*)
        (setf (gethash key *225-const-table-names*)
              (let ((text (with-output-to-string (o)
                            (dolist (c consts)
                              (write-string (crisp.llvm-bindings:llvm-print-value-to-string c) o)
                              (write-char #\, o)))))
                (format nil "__crisp_const_table_~d_~16,'0x" (length consts) (%225-fnv1a-64 text)))))))

;; src/codegen.lisp  (REPLACES %hw-lower %225-const-table-ref -- deterministic table names)
(defmethod %hw-lower ((op (eql '%225-const-table-ref)) builder module arg-vals arg-types result-type)
  "Endeavour 225: a load of element ARG-VALS[0] (a ulong) from an internal, constant, initialized global
   [N x T] holding the constants ARG-VALS[1..] -- in address space 4 on PTX (.const) and 2 on SPIR-V
   (UniformConstant), the targets' constant memory.  Read-only, broadcast-friendly, and needs no
   kernel argument: the table travels with the module.
   ONE global per table per module: the table is found by name in MODULE before it is made.  A
   table's name is derived from its constants' VALUES (%225-const-table-name), so it is the same in
   every compile and two different tables never share a global."
  (declare (ignore arg-types result-type))
  (let* ((idx (first arg-vals))
         (consts (rest arg-vals))
         (n (length consts))
         (elem (llvm-type-of (first consts)))
         (arr-ty (crisp.llvm-bindings:llvm-array-type elem n))
         (as (if (eq *target-backend* :ptx) 4 2))
         (name (%225-const-table-name consts))
         (existing (crisp.llvm-bindings:llvm-get-named-global module name))
         (g (if (and existing (not (cffi:null-pointer-p existing)))
                existing
                (let ((g (crisp.llvm-bindings:llvm-add-global-in-addrspace module arr-ty name as)))
                  (cffi:with-foreign-object (vals :pointer n)
                    (loop for c in consts for k from 0 do (setf (cffi:mem-aref vals :pointer k) c))
                    (crisp.llvm-bindings:llvm-set-initializer
                     g (crisp.llvm-bindings::llvm-const-array2 elem vals n)))
                  (crisp.llvm-bindings::llvm-set-global-constant g 1)
                  (crisp.llvm-bindings:llvm-set-linkage g 8)              ; internal
                  (crisp.llvm-bindings::llvm-set-alignment g 16)
                  (log:debug "225: made constant table ~a: [~d x T] in addrspace ~d" name n as)
                  g))))
    (cffi:with-foreign-object (ix :pointer 2)
      (setf (cffi:mem-aref ix :pointer 0) (llvm-const-int (llvm-int64-type) 0 nil)
            (cffi:mem-aref ix :pointer 1) idx)
      (let ((ptr (crisp.llvm-bindings:llvm-build-in-bounds-gep2 builder arr-ty g ix 2 "ctab_ptr")))
        (crisp.llvm-bindings:llvm-build-load2 builder elem ptr "ctab_val")))))

;; src/codegen.lisp  (REPLACES %hw-lower %225-const-table-ref -- PTX tables in GLOBAL memory, not .const)
(defmethod %hw-lower ((op (eql '%225-const-table-ref)) builder module arg-vals arg-types result-type)
  "Endeavour 225: a load of element ARG-VALS[0] (a ulong) from an internal, constant, initialized global
   [N x T] holding the constants ARG-VALS[1..] -- in address space 1 on PTX (global, read through the
   cache: lanes read different entries, which .const would serialize) and 2 on SPIR-V (UniformConstant).  Read-only, broadcast-friendly, and needs no
   kernel argument: the table travels with the module.
   ONE global per table per module: the table is found by name in MODULE before it is made.  A
   table's name is derived from its constants' VALUES (%225-const-table-name), so it is the same in
   every compile and two different tables never share a global."
  (declare (ignore arg-types result-type))
  (let* ((idx (first arg-vals))
         (consts (rest arg-vals))
         (n (length consts))
         (elem (llvm-type-of (first consts)))
         (arr-ty (crisp.llvm-bindings:llvm-array-type elem n))
         ;; PTX: GLOBAL memory (1), not .const (4).  The constant cache serializes when a warp's lanes read
         ;; different addresses -- every butterfly does -- which made fft! 3-19x slower than cuFFT on the
         ;; H100 (225 step 5).  SPIR-V keeps UniformConstant (2): the BMG matched oneMKL with it.
         (as (if (eq *target-backend* :ptx) 1 2))
         (name (%225-const-table-name consts))
         (existing (crisp.llvm-bindings:llvm-get-named-global module name))
         (g (if (and existing (not (cffi:null-pointer-p existing)))
                existing
                (let ((g (crisp.llvm-bindings:llvm-add-global-in-addrspace module arr-ty name as)))
                  (cffi:with-foreign-object (vals :pointer n)
                    (loop for c in consts for k from 0 do (setf (cffi:mem-aref vals :pointer k) c))
                    (crisp.llvm-bindings:llvm-set-initializer
                     g (crisp.llvm-bindings::llvm-const-array2 elem vals n)))
                  (crisp.llvm-bindings::llvm-set-global-constant g 1)
                  (crisp.llvm-bindings:llvm-set-linkage g 8)              ; internal
                  (crisp.llvm-bindings::llvm-set-alignment g 16)
                  (log:debug "225: made constant table ~a: [~d x T] in addrspace ~d" name n as)
                  g))))
    (cffi:with-foreign-object (ix :pointer 2)
      (setf (cffi:mem-aref ix :pointer 0) (llvm-const-int (llvm-int64-type) 0 nil)
            (cffi:mem-aref ix :pointer 1) idx)
      (let ((ptr (crisp.llvm-bindings:llvm-build-in-bounds-gep2 builder arr-ty g ix 2 "ctab_ptr")))
        (crisp.llvm-bindings:llvm-build-load2 builder elem ptr "ctab_val")))))

;;;; ==========================================================================================
;;;; Endeavour 225 / BUG 208: the 224 scalarizer, for a kernel whose complex values are all LOCAL.
;;;;
;;;; Three gaps, each confirmed with a probe (put_temp_files_here/208/probe.lisp):
;;;;   1. the scalarizer ran only when a PARAMETER was a struct instance -- now also when the body
;;;;      builds a struct value (a make-S, or a call to a template function returning one);
;;;;   2. an operator on struct values whose instance is unknown (make-complex of a template) found
;;;;      no S-<word> function: the family came only from the parameters -- now from the body too;
;;;;   3. a multiple-value binding (hi lo (fft-butterfly a b w)) was scalarized as a CALL to HI --
;;;;      now each value is projected: (hi.real (value 0, member real)) ...
;;;; T, for an inlined body that mentions it, is also taken from literal arguments ((twiddle 0.25):
;;;; T = float, as the forward pass instantiates it) and carried on the result's instance.
;;;; ==========================================================================================

;; src/autodiff.lisp
(defun %208-sc-literal-type (e)
  "BUG 208 scalarizer: the Crisp type of literal E -- an unsuffixed float FLOAT, an integer INT, a
   suffixed literal (1.0d, 5ul ..) its suffix's type -- or NIL when E is not a literal."
  (cl:cond
    ((floatp e) 'float)
    ((integerp e) 'int)
    ((and e (symbolp e) (not (keywordp e)) (digit-char-p (cl:char (symbol-name e) 0)))
     (let ((lit (ignore-errors (%try-parse-typed-literal e nil))))
       (and lit (semantic-literal-p lit) (semantic-literal-value-type lit))))
    ((and (consp e) (symbolp (car e)) (string= (symbol-name (car e)) "-") (= (length e) 2))
     (%208-sc-literal-type (second e)))
    (t nil)))

;; src/autodiff.lisp
(defun %208-sc-fn-return-types (td)
  "BUG 208 scalarizer: every return type of def-function template TD, from its
   (declare #'(types.. => r1 r2 ..)); NIL when it declares none."
  (let* ((body (cdddr (template-data-body td)))
         (d (find-if (lambda (f) (and (consp f) (%224-sc-name= (car f) "DECLARE"))) body))
         (spec (and d (second d)))
         (inner (and (consp spec) (member (car spec) '(function cl:function)) (second spec)))
         (arrow (and (listp inner) (position-if (lambda (x) (%224-sc-name= x "=>")) inner))))
    (and arrow (subseq inner (1+ arrow)))))

;; src/autodiff.lisp
(defun %208-sc-bind-tparams (td args env)
  "BUG 208 scalarizer: an alist template parameter -> type for a call of def-function template TD
   on ARGS.  A struct argument of known instance decides the parameters of its declared type
   ((complex T) against COMPLEX_FLOAT: T = float).  A parameter no such argument decides is taken
   from literal arguments when EVERY argument whose declared type mentions it is a literal of one
   type -- (twiddle 0.25): T = float, the instance the forward pass builds.  A non-literal operand
   would decide it in the forward pass (a literal takes the type of the operand it meets), so then
   it stays unbound."
  (let ((tparams (template-data-parameters td))
        (tbind nil))
    (multiple-value-bind (ptypes) (%224-sc-fn-signature td)
      (loop for pt in ptypes
            for a in args
            do (multiple-value-bind (m inst) (%224-sc-kind a env)
                 (when (and m inst (consp pt))
                   (let ((u (ignore-errors (unmangle-template-struct-name inst))))
                     (when (consp u)
                       (loop for p in (rest pt) for v in (rest u)
                             when (and (symbolp p) (member p tparams) (not (assoc p tbind)))
                               do (push (cons p v) tbind)))))))
      (dolist (tp tparams)
        (unless (assoc tp tbind)
          (let* ((uses (loop for pt in ptypes for a in args
                             when (%223-tree-mentions-p tp pt) collect (cons pt a)))
                 (lits (mapcar (lambda (u) (and (eq (car u) tp) (%208-sc-literal-type (cdr u)))) uses)))
            (when (and uses (every #'identity lits) (null (cdr (remove-duplicates lits))))
              (push (cons tp (first lits)) tbind))))))
    (log:debug "208 scalarizer: template parameters of ~a from ~s: ~s" (template-data-name td) args tbind)
    tbind))

;; src/autodiff.lisp
(defun %208-sc-instance (type tbind)
  "BUG 208 scalarizer: the struct instance symbol of declared TYPE ((complex T)) once TBIND binds
   its template parameters (COMPLEX_FLOAT), instantiated on demand; NIL when TYPE is not a struct
   template instance or a parameter is unbound."
  (when (and (consp type) (symbolp (first type)) (%224-struct-template-p (first type))
             ;; every parameter bound: an unbound T must not instantiate COMPLEX_T
             (every (lambda (p) (assoc p tbind)) (rest type)))
    (let* ((concrete (sublis tbind type))
           (inst (ignore-errors (%224-canonicalize-instance-types concrete))))
      (and inst (symbolp inst) (%crisp-struct-type-p inst) inst))))

;; src/autodiff.lisp
(defun %208-sc-make-instance (s e)
  "BUG 208 scalarizer: the instance of (make-S :m v ..) E for a ONE-parameter struct template S when
   every member value is a literal of one type ((make-complex :real 1.0 :imag 2.0): COMPLEX_FLOAT);
   else NIL (a non-literal member decides T in the forward pass)."
  (let* ((tds (gethash s *template-registry*))
         (td (find-if (lambda (td) (let ((b (template-data-body td)))
                                     (and (consp b) (%224-sc-name= (car b) "DEF-STRUCT"))))
                      tds))
         (vals (loop for (k v) on (rest e) by #'cddr when (keywordp k) collect v))
         (types (mapcar #'%208-sc-literal-type vals)))
    (when (and td (= (length (template-data-parameters td)) 1) vals
               (every #'identity types) (null (cdr (remove-duplicates types))))
      (%208-sc-instance (list s (first (template-data-parameters td)))
                        (list (cons (first (template-data-parameters td)) (first types)))))))

;; src/autodiff.lisp
(defun %224-sc-kind (e env)
  "Endeavour 224 scalarizer: when expression E is struct-valued, (values MEMBERS INSTANCE) --
   INSTANCE the struct instance symbol when known (it decides T when inlining); else NIL.
   ENV: alist var -> (:members INSTANCE . ((m . sym)..)) or (:param INSTANCE).
   (BUG 208: a make-S of a template with literal members, and a template call whose T its
   arguments decide, now give their instance -- %208-sc-make-instance, %208-sc-bind-tparams.)"
  (cl:cond
    ((and e (symbolp e))
     (let ((b (cdr (assoc e env))))
       (when b (values (if (eq (first b) :members) (mapcar #'car (cddr b)) (%224-sc-members (second b)))
                       (second b)))))
    ((atom e) nil)
    ((not (symbolp (car e))) nil)
    ;; (~ av i) of an AoS parameter
    ((and (%224-sc-name= (car e) "~") (= (length e) 3) (symbolp (second e)) (assoc (second e) *224-sc-aos*))
     (let ((s (cdr (assoc (second e) *224-sc-aos*)))) (values (%224-sc-members s) s)))
    ;; (make-S :m v ..)
    ((and (> (length (symbol-name (car e))) 5) (string-equal "MAKE-" (subseq (symbol-name (car e)) 0 5)))
     (let* ((sname (subseq (symbol-name (car e)) 5))
            (s (or (find-symbol sname (symbol-package (car e))) (find-symbol sname :crisp-language))))
       (when (and s (or (%224-struct-template-p s) (%crisp-struct-type-p s)))
         (values (%224-sc-members s)
                 (if (%224-struct-template-p s) (%208-sc-make-instance s e) s)))))
    ((%224-sc-name= (car e) "IF")
     (multiple-value-bind (m s) (%224-sc-kind (third e) env)
       (if m (values m s) (%224-sc-kind (fourth e) env))))
    ((%224-sc-name= (car e) "LET")
     (%224-sc-kind (car (last e)) (%224-sc-let-env (second e) env)))
    ((not (eq (%224-sc-fold e) e)) (%224-sc-kind (%224-sc-fold e) env))
    (t
     ;; an operator on a struct, or a template function returning one
     (let* ((args (rest e))
            (kinds (mapcar (lambda (a) (multiple-value-list (%224-sc-kind a env))) args))
            (fams (mapcar (lambda (k) (and (first k) (or (and (second k) (%224-sc-family (second k))) :struct)))
                          kinds))
            (opfn (and (assoc (symbol-name (car e)) *224-struct-operator-words* :test #'string=)
                       (some #'identity fams)
                       (car e)))
            (fn (if opfn (%224-sc-operator-fn-for e kinds) (car e)))
            (td (and fn (%224-sc-template-fn fn))))
       (when td
         (multiple-value-bind (ptypes ret) (%224-sc-fn-signature td)
           (declare (ignore ptypes))
           (multiple-value-bind (fam members) (%224-sc-type-struct ret)
             (declare (ignore fam))
             (when members
               (values members
                       (or (second (find-if #'first kinds))
                           (%208-sc-instance ret (%208-sc-bind-tparams td args env))))))))))))

;; src/autodiff.lisp
(defun %208-sc-value-kinds (e env)
  "BUG 208 scalarizer: for a call E of a template function (or struct operator) returning SEVERAL
   values, one entry per value -- (MEMBERS INSTANCE) for a struct value, NIL for a scalar; NIL when E
   is not such a call."
  (when (and (consp e) (symbolp (car e)))
    (let* ((kinds (mapcar (lambda (a) (multiple-value-list (%224-sc-kind a env))) (rest e)))
           (fn (if (and (assoc (symbol-name (car e)) *224-struct-operator-words* :test #'string=)
                        (some #'first kinds))
                   (%224-sc-operator-fn-for e kinds)
                   (car e)))
           (td (and fn (%224-sc-template-fn fn)))
           (rets (and td (%208-sc-fn-return-types td))))
      (when (cdr rets)
        (let ((tbind (%208-sc-bind-tparams td (rest e) env)))
          (mapcar (lambda (r)
                    (multiple-value-bind (fam members) (%224-sc-type-struct r)
                      (declare (ignore fam))
                      (and members (list members (%208-sc-instance r tbind)))))
                  rets))))))

;; src/autodiff.lisp
(defun %208-sc-multi-binding-p (b)
  "BUG 208 scalarizer: T when LET binding B binds several names to one expression (n1 .. nk e)."
  (and (consp b) (consp (cdr b)) (consp (cddr b))
       (every #'symbolp (butlast b))))

;; src/autodiff.lisp
(defun %224-sc-let-env (bindings env)
  "Endeavour 224 scalarizer: ENV extended by LET BINDINGS -- each struct-valued 2-element binding
   as (:members INSTANCE . ((m . fresh)..)), the rest shadowed out (a scalar name hides a struct).
   (BUG 208: a multiple-value binding (n1 .. nk e) of a call returning struct values gives each
   struct name its own entry, %208-sc-value-kinds; its scalar names shadow.)"
  (dolist (b bindings env)
    (cl:cond
      ((and (consp b) (symbolp (first b)) (consp (cdr b)) (null (cddr b)))
       (multiple-value-bind (members inst) (%224-sc-kind (second b) env)
         (setf env (acons (first b)
                          (and members (list* :members inst
                                              (mapcar (lambda (m) (cons m (%224-sc-fresh (format nil "~a.~a" (first b) m))))
                                                      members)))
                          env))))
      ((%208-sc-multi-binding-p b)
       (let ((vk (%208-sc-value-kinds (car (last b)) env)))
         (loop for name in (butlast b)
               for k from 0
               for kind = (nth k vk)
               do (setf env (acons name
                                   (and kind (list* :members (second kind)
                                                    (mapcar (lambda (m) (cons m (%224-sc-fresh (format nil "~a.~a" name m))))
                                                            (first kind))))
                                   env))))))))

;; src/autodiff.lisp
(defun %208-sc-proj-nth (e k m env)
  "BUG 208 scalarizer: a scalar expression for value K of multiple-value expression E -- member M of
   it when M is non-NIL (a struct value), the value itself when M is NIL.  E is a (return ..), a LET
   or IF around one, or a template function / struct operator call, inlined."
  (cl:cond
    ((and (consp e) (%224-sc-name= (car e) "RETURN"))
     (let ((v (nth (1+ k) e)))
       (unless (cdr e) (%224-sc-give-up "(return) has no value ~d" k))
       (if m (%224-sc-proj v m env) (%224-sc-scal v env))))
    ((and (consp e) (%224-sc-name= (car e) "LET"))
     (let ((env2 (%224-sc-let-env (second e) env)))
       `(,(car e) ,(%224-sc-bindings (second e) env env2)
         ,@(mapcar (lambda (f) (%224-sc-scal f env2)) (butlast (cddr e)))
         ,(%208-sc-proj-nth (car (last e)) k m env2))))
    ((and (consp e) (%224-sc-name= (car e) "IF"))
     `(,(car e) ,(%224-sc-scal (second e) env) ,(%208-sc-proj-nth (third e) k m env)
       ,(%208-sc-proj-nth (fourth e) k m env)))
    ((and (consp e) (symbolp (car e)))
     (let* ((kinds (mapcar (lambda (a) (multiple-value-list (%224-sc-kind a env))) (rest e)))
            (fn (if (and (assoc (symbol-name (car e)) *224-struct-operator-words* :test #'string=)
                         (some #'first kinds))
                    (%224-sc-operator-fn-for e kinds)
                    (car e))))
       (unless (and fn (%224-sc-template-fn fn))
         (%224-sc-give-up "cannot inline (~a ..) for its value ~d" (car e) k))
       (%208-sc-proj-nth (%224-sc-inline fn (rest e) env) k m env)))
    (t (%224-sc-give-up "value ~d of ~s" k e))))

;; src/autodiff.lisp
(defun %224-sc-bindings (bindings env env2)
  "Endeavour 224 scalarizer: LET BINDINGS rewritten -- a struct-valued (v e) becomes one binding per
   member, (v.m (proj e m)), in member order; the rest are scalarized.  ENV is before the LET, ENV2
   after (%224-sc-let-env, whose fresh member names are used).  Crisp's LET is sequential, so each
   binding sees the ones before it: the projection of binding k uses the env up to k.
   (BUG 208: a multiple-value binding (n1 .. nk e) whose E returns a struct value, or takes one,
   becomes one binding per value -- per member for a struct value -- each projecting E
   (%208-sc-proj-nth); E is inlined once per binding.  Before, the whole binding was scalarized as
   if it were a call to n1.)"
  (let ((out nil) (cur env))
    (dolist (b bindings (nreverse out))
      (cl:cond
        ((and (consp b) (symbolp (first b)) (consp (cdr b)) (null (cddr b)))
         (let ((entry (assoc (first b) env2)))
           (if (and entry (eq (second entry) :members))
               (dolist (ms (cdddr entry))
                 (push (list (cdr ms) (%224-sc-proj (second b) (car ms) cur)) out))
               (push (list (first b) (%224-sc-scal (second b) cur)) out))
           (setf cur (cons entry cur))))
        ((%208-sc-multi-binding-p b)
         (let* ((names (butlast b))
                (e (car (last b)))
                (entries (mapcar (lambda (n) (assoc n env2)) names)))
           (if (or (some (lambda (en) (eq (second en) :members)) entries)
                   (and (consp e) (some (lambda (a) (%224-sc-kind a cur)) (rest e))))
               (progn
                 (log:debug "208 scalarizer: multiple-value binding ~s projected per value" names)
                 (loop for n in names
                       for en in entries
                       for k from 0
                       do (if (and en (eq (second en) :members))
                              (dolist (ms (cdddr en))
                                (push (list (cdr ms) (%208-sc-proj-nth e k (car ms) cur)) out))
                              (push (list n (%208-sc-proj-nth e k nil cur)) out))))
               (push (append names (list (%224-sc-scal e cur))) out))
           (dolist (en entries) (setf cur (cons en cur)))))
        (t (push (%224-sc-scal b cur) out))))))

;; src/autodiff.lisp
(defun %224-sc-inline (f args env)
  "Endeavour 224 scalarizer: (f args..) with F a def-function template, as a LET binding fresh
   parameters to ARGS around F's body -- template params T bound to the struct arguments' element
   type (or the kernel's, *224-sc-default-t*).  ARGS are not scalarized here; the LET is.
   (BUG 208: T is decided by %208-sc-bind-tparams, which also reads literal arguments.)"
  (let* ((td (%224-sc-template-fn f))
         (form (template-data-body td))
         (params (third form))
         (body (remove-if (lambda (x) (and (consp x) (%224-sc-name= (car x) "DECLARE"))) (cdddr form)))
         (tparams (template-data-parameters td))
         (tbind nil))
    (unless (= (length params) (length args))
      (%224-sc-give-up "~a takes ~d arguments, called with ~d" f (length params) (length args)))
    (setf tbind (%208-sc-bind-tparams td args env))
    (dolist (tp tparams)
      (unless (assoc tp tbind)
        (let ((d *224-sc-default-t*))
          (if d (push (cons tp d) tbind)
              (when (%223-tree-mentions-p tp body)
                (%224-sc-give-up "cannot tell ~a's ~a" f tp))))))
    (let* ((fresh (mapcar #'%224-sc-fresh params))
           (renamed (sublis (append (mapcar #'cons params fresh) tbind) body)))
      (log:debug "224 scalarizer: inline (~a ..) T=~s" f tbind)
      `(let ,(mapcar #'list fresh args) ,@renamed))))

;; src/autodiff.lisp
(defun %208-sc-body-families (body)
  "BUG 208 scalarizer: the struct families BODY builds values of -- S for each (make-S ..) of a
   struct or struct template, and the family of every struct a called def-function template
   returns.  The scalarizer runs when this is non-empty, and an operand of unknown instance takes
   the family when there is exactly one."
  (let ((fams nil))
    (labels ((walk (x)
               (when (and (consp x) (symbolp (car x)))
                 (let ((n (symbol-name (car x))))
                   (cl:cond
                     ((member n '("QUOTE" "DECLARE" "FUNCTION") :test #'string-equal)
                      (return-from walk nil))
                     ((and (> (length n) 5) (string-equal "MAKE-" (subseq n 0 5)))
                      (let ((s (or (find-symbol (subseq n 5) (symbol-package (car x)))
                                   (find-symbol (subseq n 5) :crisp-language))))
                        (when (and s (or (%224-struct-template-p s) (%crisp-struct-type-p s)))
                          (pushnew s fams))))
                     (t
                      (let ((td (%224-sc-template-fn (car x))))
                        (when td
                          (dolist (r (%208-sc-fn-return-types td))
                            (let ((f (%224-sc-type-struct r)))
                              (when f (pushnew (if (consp r) (first r) f) fams))))))))))
               (when (consp x)
                 (loop for y on x while (consp y) do (walk (car y))))))
      (walk body))
    fams))

;; src/autodiff.lisp
(defun %224-scalarize-struct-values (body params types)
  "Endeavour 224 (D5): the backward pass's BODY with every struct value scalarized (see the section
   comment), or BODY unchanged when nothing in it is a struct value or something cannot be
   scalarized.  PARAMS / TYPES: the kernel's parameters and their (canonicalized) types; a by-value
   struct parameter stays whole (the shadow machinery owns it) and is read with (m~ z).
   (BUG 208: it also runs when no parameter is a struct but the body builds struct values --
   make-complex, (twiddle f) -- and their families join the parameters' for an operand of unknown
   instance, %208-sc-body-families.)"
  (let* ((*224-sc-aos* (loop for p in params for ty in types
                             for parts = (and p (symbolp p) (%224-aos-parts ty))
                             when parts collect (cons p (first parts))))
         (struct-params (loop for p in params for ty in types
                              when (and p (symbolp p) (symbolp ty) (%crisp-struct-type-p ty))
                                collect (cons p (list :param ty))))
         (instances (append (mapcar #'cdr *224-sc-aos*) (mapcar #'third struct-params)))
         (ts (remove-duplicates
              (loop for inst in instances
                    for u = (ignore-errors (unmangle-template-struct-name inst))
                    when (and (consp u) (%224-struct-template-p (first u)) (second u))
                      collect (second u))))
         (*224-sc-default-t* (and (= (length ts) 1) (first ts)))
         (body-families (%208-sc-body-families body))
         (families (remove-duplicates (append (mapcar #'%224-sc-family instances) body-families)))
         (*224-sc-unknown-family* (if (= (length families) 1) (first families) :unknown))
         (*224-sc-counter* 0))
    (when body-families
      (log:debug "208 scalarizer: body builds ~s; families ~s" body-families families))
    (if (and (null instances) (null body-families))
        body
        (let ((result (catch '%224-sc-give-up
                        (list (mapcar (lambda (f) (%224-sc-scal f struct-params)) body)))))
          (if result
              (progn (log:info "224: struct values scalarized for the backward pass") (first result))
              (progn
                (when (null instances)
                  (log:info "208: the body's struct values ~s could not be scalarized (debug log: why)" body-families))
                body))))))

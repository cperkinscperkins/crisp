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

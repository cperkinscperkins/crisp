;;;; HOT-PATCH OVERLAY for CRISP.COMPILER
;;;;
;;;; INSTRUCTIONS:
;;;; 1. APPEND new/fixed function definitions to the end of this file.
;;;; 2. Add a comment naming the original file (e.g. ;; src/compiler.lisp).
;;;; 3. Do not modify the original file in src/ until cleanup time.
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

;;;; ===========================================================================
;;;; Endeavour 223 -- soa-vector A|D.  Gap 1: the kernel boundary (E1: sv_GRAD is the
;;;; same view over the 101 shadow struct S_ADJ).  tests/spec/223-soa-vector-autodiff/
;;;; ===========================================================================

;; src/autodiff.lisp
(defun %223-soa-vector-adjoint-type (type-spec)
  "Endeavour 223 (E1): the adjoint type of a soa-vector -- the SAME view over the 101 shadow
   struct.  (soa-vector S addr align) -> (soa-vector S_ADJ addr align).  S_ADJ promotes int
   members to float (as an integer tensor's gradient is a float tensor), and is minted for every
   def-struct under --differentiate (%inject-shadow-struct-forms).  The view geometry (start,
   length, pitch, stride) is in ELEMENTS, so it carries over unchanged.  Returns NIL when
   TYPE-SPEC is not a soa-vector."
  (let ((parts (%soa-vector-parts type-spec)))
    (when parts
      (destructuring-bind (s addr aln) parts
        (let* ((adj (intern (format nil "~A_ADJ" (symbol-name s)) (symbol-package s)))
               (result (append (list 'soa-vector adj)
                               (when addr (list :address-space addr))
                               (when aln (list :align aln)))))
          (log:debug "223: soa-vector adjoint type ~s -> ~s" type-spec result)
          result)))))

;; src/autodiff.lisp
(defun %promote-to-float-adjoint (type-spec)
  "Generalised float-adjoint type promotion for AD output gradient slots.
   - integer scalar      → float / double scalar
   - enum scalar         → float (an enum is an i32; ADV-007)
   - integer tensor      → float / double tensor (element-type promoted)
   - integer cell        → cell of float / double
   - soa-vector of S     → soa-vector of S_ADJ, same addr / align (endeavour 223, E1)
   - everything else     → unchanged (already float, or non-numeric)
   Used to produce caller-supplied _GRAD seed types and input _GRAD output
   types that mirror the input shape with float adjoint values."
  (cond
   ((%soa-vector-parts type-spec) (%223-soa-vector-adjoint-type type-spec))
   ((%crisp-integer-tensor-type-p type-spec) (%integer-tensor-elem-to-float type-spec))
   ((%crisp-integer-cell-type-p type-spec) (%integer-cell-elem-to-float type-spec))
   ((%crisp-integer-scalar-type-p type-spec) (%integer-scalar-to-float-scalar type-spec))
   ((%ad-enum-type-p type-spec) 'float)
   (t type-spec)))

;; src/macros.lisp
(defun %compute-backward-kernel-params (flat-inputs flat-input-types outputs output-types
                                                    record-subs-ht rec-grad-out-params rec-grad-out-types pkg inputs)
  "Computes the parameter lists and type lists for the backward (gradient) kernel.
085: integer tensor inputs now also receive _GRAD outputs, typed as float tensors
(64-bit integers → double, all others → float). The backward walk still only
processes float inputs — integer tensor inputs contribute zero gradient."
  (let* ((record-exploded-syms
          (loop for orig in inputs
                  append (cl:let ((flds (gethash orig record-subs-ht)))
                           (when flds (mapcar #'cdr flds)))))

         ;; Backward-walk participation: per the 101 endeavor, float AND
         ;; integer scalars, float AND integer tensors, cells (any element
         ;; type).  Integer-scalar inputs used purely as indices end up
         ;; with always-zero adjoints automatically — index operators
         ;; (aref, cell read at index) have no gradient rule for the
         ;; index argument, so the chain rule never reaches them.
         (differentiable-non-rec-p
          (lambda (t-spec)
            (cl:let ((canonical (canonicalize-type-specifier t-spec)))
              (or (%crisp-float-type-p t-spec)
                  ;; Endeavour 223: a soa-vector is differentiable (E1: its gradient is the
                  ;; same view over S_ADJ; int members get float adjoints, never refused).
                  (%soa-vector-parts t-spec)
                  (%crisp-integer-scalar-type-p t-spec)
                  (%crisp-float-tensor-type-p t-spec)
                  (%crisp-integer-tensor-type-p t-spec)
                  (and (consp canonical)
                       (string-equal (symbol-name (first canonical)) "CELL"))))))

         ;; Gets-grad-output: same set as differentiable-non-rec-p.
         ;; Integer-typed inputs receive float-typed _GRAD slots.  Index
         ;; uses produce always-zero gradients (correct semantics, free).
         (has-grad-output-p
          (lambda (t-spec) (funcall differentiable-non-rec-p t-spec)))

         (non-rec-scalar-in-grad-params
          (loop for p in flat-inputs
                for t-spec in flat-input-types
                  unless (or (%crisp-record-type-p t-spec)
                             (member p record-exploded-syms :test #'eq)
                             (not (funcall has-grad-output-p t-spec)))
                collect (intern (format nil "~a_GRAD" (symbol-name p)) pkg)))

         ;; Promote each input's _GRAD type to a writeable float-adjoint slot.
         ;; - integer/float tensor      → element-promoted tensor (read-write)
         ;; - integer/float cell        → element-promoted cell (keyword form)
         ;; - integer/float bare scalar → wrap in (cell <float-elem> :address-space :global)
         ;;   so the gradient can flow back to the caller via pointer indirection
         ;;   (bare scalar &out can't carry a value back).
         (non-rec-scalar-in-grad-types
          (loop for p in flat-inputs
                for t-spec in flat-input-types
                  unless (or (%crisp-record-type-p t-spec)
                             (member p record-exploded-syms :test #'eq)
                             (not (funcall has-grad-output-p t-spec)))
                collect (cond
                         ;; Endeavour 223 (E1): soa-vector of S -> soa-vector of S_ADJ.
                         ((%soa-vector-parts t-spec)
                           (%promote-to-float-adjoint t-spec))
                         ((%crisp-integer-tensor-type-p t-spec)
                           (%integer-tensor-elem-to-float t-spec))
                         ((%crisp-narrow-float-tensor-type-p t-spec)
                           (%narrow-float-tensor-elem-to-float t-spec))
                         ((%crisp-float-tensor-type-p t-spec)
                           (%ensure-tensor-read-write t-spec))
                         ((%crisp-integer-cell-type-p t-spec)
                           (%integer-cell-elem-to-float t-spec))
                         ((let ((c (canonicalize-type-specifier t-spec)))
                            (and (consp c) (symbolp (first c))
                                 (string-equal (symbol-name (first c)) "CELL")))
                           ;; Float-element cell: pass through unchanged.
                           t-spec)
                         ((%crisp-integer-scalar-type-p t-spec)
                           (list 'cell (%integer-scalar-to-float-scalar t-spec)
                                 :address-space :global))
                         ((%crisp-float-type-p t-spec)
                           (list 'cell (if (%crisp-narrow-float-scalar-p t-spec) 'float t-spec)
                                 :address-space :global))
                         (t (%ensure-tensor-read-write t-spec)))))

         (all-grad-out-params (append rec-grad-out-params non-rec-scalar-in-grad-params))
         (all-grad-out-types (append rec-grad-out-types non-rec-scalar-in-grad-types))
         (out-grads
          (loop for p in outputs
                collect (intern (format nil "~a_GRAD" (symbol-name p)) pkg)))
         ;; Output _GRAD seeds (passed in by caller, parallel to outputs).
         ;; Promote element type to float adjoint when the output is integer-typed.
         (out-grad-types
          (mapcar (lambda (t-spec) (%promote-to-float-adjoint t-spec)) output-types))
         (bwd-params (append flat-inputs outputs out-grads
                       (when all-grad-out-params (list '&out))
                       all-grad-out-params))
         (bwd-types (append flat-input-types output-types out-grad-types
                      (when all-grad-out-params (list '&out))
                      all-grad-out-types))

         ;; diff-flat-inputs: only float scalars and tensors — integers excluded.
         (diff-flat-inputs
          (loop for p in flat-inputs
                for t-spec in flat-input-types
                  when (if (member p record-exploded-syms :test #'eq)
                           (%crisp-float-type-p t-spec)
                           (funcall differentiable-non-rec-p t-spec))
                collect p))
         (diff-flat-input-types
          (loop for p in flat-inputs
                for t-spec in flat-input-types
                  when (if (member p record-exploded-syms :test #'eq)
                           (%crisp-float-type-p t-spec)
                           (funcall differentiable-non-rec-p t-spec))
                collect t-spec)))
    (log:debug "223: backward kernel params ~s types ~s; differentiable inputs ~s"
               bwd-params bwd-types diff-flat-inputs)
    (values bwd-params bwd-types diff-flat-inputs diff-flat-input-types)))

;;;; ===========================================================================
;;;; BUG 186 (found in endeavour 223) -- a struct whose name contains #\_ cannot be the element of a
;;;; vector / tensor / soa-vector: unmangle-template-struct-name split the mangled name on EVERY #\_,
;;;; so SOA-VECTOR_MY_PT_GLOBAL_COMPACT came back as (SOA-VECTOR MY PT GLOBAL COMPACT).
;;;; Fix: mangle-template-struct-name RECORDS the name's tokens; the unmangler uses them when present,
;;;; else splits as before.  Reconstruction (arity regrouping, integers, keywords, %unmangled-symbol)
;;;; is unchanged, so every name whose parts have no #\_ unmangles exactly as it did.
;;;; ===========================================================================

;; src/mangling.lisp
(defvar *186-mangled-name-tokens* (make-hash-table :test 'equal)
  "BUG 186.  Mangled template-instance NAME (string) -> its token strings, base first, as
   mangle-template-struct-name built it.  A param that is a registered type (a def-struct such as
   MY_PT or the 101 shadow struct SAMPLE_ADJ) is ONE token even when its name contains #\\_.
   Never cleared: a mangled name's tokens do not depend on the compile that produced it.")

;; src/mangling.lisp
(defun %186-param-tokens (mangled-param)
  "BUG 186.  The token strings one already-mangled template param contributes to its parent's name.
   In order: a recorded mangled name -> its recorded tokens (so POINT_FLOAT still regroups to
   (POINT FLOAT) by arity); a registered type name (def-struct, alias) -> one whole token, even with
   #\\_ in it; anything else -> the old split on #\\_ (today's behaviour)."
  (cl:let* ((str (format nil "~a" mangled-param))
            (recorded (gethash str *186-mangled-name-tokens*)))
    (cl:cond
      (recorded recorded)
      ((not (find #\_ str)) (list str))
      ((and (symbolp mangled-param)
            (or (gethash mangled-param *crisp-types*)
                (gethash mangled-param *crisp-type-aliases*)))
       (log:debug "186: param ~s is a registered type -- one token" mangled-param)
       (list str))
      (t (split-string str #\_)))))

;; src/mangling.lisp
(defun mangle-template-struct-name (name params)
  "Generates the mangled name for a struct template instance. e.g. POINT (FLOAT) -> POINT_FLOAT
   BUG 186: also records the name's tokens in *186-mangled-name-tokens*, so the unmangler need not
   guess where a param with #\\_ in its name (MY_PT, SAMPLE_ADJ) begins and ends."
  (log:debug "mangle-template-struct-name: name=~s (type=~a) params=~s" name (type-of name) params)
  (unless name (return-from mangle-template-struct-name nil))
  (let ((mangled-params (mapcar (lambda (p)
                                     (if (consp p)
                                         (mangle-template-struct-name (first p) (rest p))
                                         p))
                               params)))
    (if mangled-params
        (common-lisp:let* ((pkg (common-lisp:symbol-package name))
                           (pkg-name (common-lisp:package-name pkg))
                           (mangled-str (common-lisp:format nil "~a_~{~a~^_~}" name mangled-params))
                           (tokens (cons (common-lisp:format nil "~a" name)
                                         (common-lisp:loop for mp in mangled-params
                                                           append (%186-param-tokens mp)))))
          ;; Record only when the tokens re-join to exactly the name (they always should).
          (common-lisp:if (common-lisp:string= (common-lisp:format nil "~{~a~^_~}" tokens) mangled-str)
                          (common-lisp:unless (common-lisp:equal (gethash mangled-str *186-mangled-name-tokens*) tokens)
                            (log:debug "186: record ~a -> ~s" mangled-str tokens)
                            (common-lisp:setf (gethash mangled-str *186-mangled-name-tokens*) tokens))
                          (log:warn "186: tokens ~s do not re-join to ~a -- not recorded" tokens mangled-str))
          ;; Avoid interning in locked packages (CL, KEYWORD) by name string
          (common-lisp:if (common-lisp:or (common-lisp:string= pkg-name "COMMON-LISP")
                            (common-lisp:string= pkg-name "KEYWORD"))
                          (common-lisp:intern mangled-str *package*)
                          (common-lisp:intern mangled-str pkg)))
        name)))

;; src/mangling.lisp
(defun unmangle-template-struct-name (symbol)
  "Attempts to reverse mangling for known parameterized types like CELL.
   Returns the list form (e.g. (CELL FLOAT :GLOBAL :READ-WRITE)) or NIL.
   Returns NIL immediately for uninterned symbols (gensyms produced by
   brand instance differentiation) since they cannot be mangled struct names.
   BUG 186: the tokens come from *186-mangled-name-tokens* when mangle-template-struct-name
   recorded the name; otherwise from splitting on every #\\_ (the old way)."
  (when (symbolp symbol)
    ;; Uninterned gensyms (brand instance types like #:TOKEN-T-204) have no
    ;; package and can never be a mangled struct name.  Return NIL early to
    ;; avoid the (intern name NIL) crash that follows.
    (unless (symbol-package symbol)
      (return-from unmangle-template-struct-name nil))
    (let* ((name (symbol-name symbol))
           (recorded (gethash name *186-mangled-name-tokens*)))
      (if (or recorded (find #\_ name))
          (let* ((parts (or recorded (split-string name #\_)))
                    (base (first parts))
                    (reconstructed (reconstruct-template-args (rest parts) (symbol-package symbol))))
            (when (and recorded (not (equal recorded (split-string name #\_))))
              (log:debug "186: unmangle ~a by recorded tokens ~s -> ~s" name recorded reconstructed))
            (if base
                (let ((base-sym (intern base (symbol-package symbol))))
                  `(,base-sym ,@reconstructed))
                nil))
          ;; No underscore: symbol is a bare type name (e.g. SHIRT -> (SHIRT))
          `(,(intern name (symbol-package symbol)))))))

;;;; ===========================================================================
;;;; Endeavour 223 -- Gap 2: the backward of a soa-vector member READ, (m~ sv i) on an input sv:
;;;; (atomic-add! (m~ sv_GRAD i) adj) -- the tensor-input rule with the member accessor for ~.
;;;; ===========================================================================

;; src/autodiff.lisp
(defun %gbw-float-tensor-inputs (inputs input-types)
  "The kernel inputs whose type is a float tensor, as an EQ table INPUT -> TYPE.
   Endeavour 223: a soa-vector input too.  Like a tensor input it has a <sv>_GRAD buffer (E1: the
   same view over S_ADJ), so it must never mint a SCALAR adjoint, and its member reads (m~ sv i)
   route into (m~ sv_GRAD i) -- see %223-soa-member-read-parts."
  (let ((ht (make-hash-table :test 'eq)))
    (loop for sym in inputs
          for typ in input-types
            when (or (%crisp-float-tensor-type-p typ)
                     (%soa-vector-parts typ))
          do (setf (gethash sym ht) typ))
    ht))

;; src/autodiff.lisp
(defun %223-soa-member-read-parts (expr tensor-inputs-ht)
  "Endeavour 223: when EXPR is a member read (m~ sv i ...) of a soa-vector INPUT sv (one in
   TENSOR-INPUTS-HT, see %gbw-float-tensor-inputs) and m is a member of its struct, returns
   (values sv accessor indices).  Otherwise NIL.  A 1-arg (m~ sv) -- the member VIEW -- and the
   properties (length~ sv ...) are not member reads and return NIL."
  (when (and (consp expr) (symbolp (car expr))
             (>= (length expr) 3)
             (symbolp (second expr))
             tensor-inputs-ht)
    (let* ((acc (car expr))
           (aname (symbol-name acc))
           (sv (second expr))
           (parts (%soa-vector-parts (gethash sv tensor-inputs-ht))))
      (when (and parts
                 (> (length aname) 1)
                 (cl:char= (cl:char aname (1- (length aname))) #\~))
        (let ((member (%soa-find-member (first parts)
                                        (intern (subseq aname 0 (1- (length aname)))
                                                (symbol-package acc)))))
          (log:debug "223: ~s on soa-vector input ~s (struct ~s) -> member ~s"
                     acc sv (first parts) member)
          (when member
            (values sv acc (cddr expr))))))))

;; src/autodiff.lisp
(defun %223-handle-soa-member-read-backward (v expr emit-fn local-adj-fn tensor-inputs-ht)
  "Endeavour 223: the backward of v := (m~ sv i) for a soa-vector input sv -- exactly the tensor
   input rule of %handle-tilde-backward with the member accessor in place of ~:
       (atomic-add! (m~ sv_GRAD i) v_adj)
   sv_GRAD is (soa-vector S_ADJ ..) (E1); S_ADJ has the same member accessors.  Atomic for the same
   reason as a tensor input: several threads may read the same element."
  (multiple-value-bind (sv acc indices) (%223-soa-member-read-parts expr tensor-inputs-ht)
    (let ((grad-sym (intern (format nil "~A_GRAD" (symbol-name sv)) (symbol-package sv)))
          (v-adj (funcall local-adj-fn v)))
      (log:debug "223: backward of ~s := ~s -> atomic-add! into (~s ~s ~{~s~^ ~})"
                 v expr acc grad-sym indices)
      (funcall emit-fn `(atomic-add! (,acc ,grad-sym ,@indices) ,v-adj))
      t)))

;; src/autodiff.lisp
(defun %handle-single-value-backward (v expr adjoint-map emit-fn local-adj-fn
                                        &key hof-handler-fn (error-on-unknown t)
                                        tensor-inputs-ht
                                        scratch-tile-syms)
  "Generates backward-pass adjoint updates for a single ANF binding (v := expr)."
  (cond
   ;; BUG 099: a COPY binding, v := s.  The reverse walk has already processed every use of v, so
   ;; v's adjoint is final here and flows to s unchanged.  Without this clause the binding fell
   ;; through to (t nil) and v's adjoint was dropped -- (let ((v0 v)) (* v v0)) differentiated to x,
   ;; not 2x.  (%backward-value-expr has the same rule for let/if VALUE expressions; the top-level
   ;; walk never went there.)
   ;;
   ;; Scoped to SCALAR dataflow: a tensor input, a scratch tile, or a view alias keeps its adjoint
   ;; in a TENSOR named <sym>_ADJ, and minting a scalar of the same name here would shadow it (the
   ;; collision described at the accessor clause below).  And only when v already HAS an adjoint --
   ;; a copy nothing downstream reads contributes nothing, and must not mint a binding for s.
   ((and expr (symbolp expr) (not (keywordp expr)))
     (when (and (not (eq expr v))
                (gethash v adjoint-map)
                (not (and tensor-inputs-ht (gethash expr tensor-inputs-ht)))
                ;; scratch-tile-syms is a HASH TABLE here (a list elsewhere) -- accept either.
                (not (if (hash-table-p scratch-tile-syms)
                         (gethash expr scratch-tile-syms)
                         (member expr scratch-tile-syms)))
                (not (%ad-resolve-view-alias expr))
                (not (%ad-resolve-view-alias v)))
       (log:debug "099: copy binding ~a := ~a -- adjoint flows to ~a" v expr expr)
       (funcall emit-fn `(set! ,(funcall local-adj-fn expr)
                               (+ ,(funcall local-adj-fn expr) ,(funcall local-adj-fn v))))))
   ;; Endeavour 170: the hardware math ops carry their own backward rules.  First, because the
   ;; clauses below key on operator names this one does not share.
   ((%hw-op-form-op expr)
     (%hw-op-backward v expr emit-fn local-adj-fn))
   ;; Endeavour 173: likewise the warp shuffles.  Ahead of the catch-all below, which would
   ;; otherwise report a shuffle as simply not differentiable.
   ((%shuffle-form-op expr)
     (%shuffle-backward v expr emit-fn local-adj-fn))
   ;; Endeavor 146 Gap 2: rem / mod.  Kept as its own clause rather than added to the
   ;; member list below because that list tests with #'eq against symbols read in THIS
   ;; package, and a kernel's reader may intern `rem` elsewhere.  Matching by symbol-name
   ;; sidesteps the question entirely.
   ((%ad-rem-or-mod-form-p expr)
     (%ad-handle-rem-backward v expr emit-fn local-adj-fn))
   ;; Endeavor 146: int -> float is the identity on value, so the adjoint passes through.
   ;; (float -> int truncates and stays inert — see %ad-widening-conversion-form-p.)
   ((%ad-widening-conversion-form-p expr)
     (%ad-handle-widening-conversion-backward v expr emit-fn local-adj-fn))
   ;; Endeavor 146: (ring-get BARRIER-RING i) is a scheduling object, not a value.  Scoped by
   ;; the ring's constructor rather than by the operator name — see %ad-inert-ring-get-p.
   ((%ad-inert-ring-get-p expr) nil)
   ;; Endeavor 146: (V (ring-get TILE-RING i)) is an ALIAS, not a computation — ANF hoisted a
   ;; pure view selector into its own binding.  Nothing to emit here; the use sites see through
   ;; it via *ad-view-alias-map* (see %handle-tilde-backward).  Distinct from the barrier case
   ;; above, which is inert because a barrier carries no value at all.
   ((and (consp expr) (symbolp (car expr))
         (string-equal (symbol-name (car expr)) "RING-GET"))
     nil)
   ;; Endeavour 185: sqrt / rsqrt / abs / clamp / *! (and the zero-gradient integer ops), by name.
   ((and (consp expr) (%185-math-backward v expr emit-fn local-adj-fn)) t)
   ((and (consp expr) (member (car expr)
                              ;; Endeavor 128: transcendentals join the math/trig backward.
                              '(+ - * / sin cos exp log log2 tan asin acos atan pow atan2)
                              :test #'eq))
     (%handle-math-and-trig-backward v expr emit-fn local-adj-fn adjoint-map))
   ((and (consp expr) (eq (car expr) '~))
     (%handle-tilde-backward v expr emit-fn local-adj-fn tensor-inputs-ht scratch-tile-syms))
   ;; Endeavour 223: (m~ sv i), a member read of a soa-vector input -> (atomic-add! (m~ sv_GRAD i) adj).
   ((%223-soa-member-read-parts expr tensor-inputs-ht)
     (%223-handle-soa-member-read-backward v expr emit-fn local-adj-fn tensor-inputs-ht))
   ((and (consp expr)
         (symbolp (car expr))
         (gethash (car expr) *differentiable-functions*))
     (%handle-sub-fn-call-backward v expr emit-fn local-adj-fn hof-handler-fn))
   ;; An accessor that is GRADIENT-INERT must not be claimed here.  `extents~` ends in a
   ;; tilde, so %is-accessor-p takes it and %handle-accessor-backward mints a SCALAR adjoint
   ;; for its source.  On a scratch tile that scalar `<tile>_ADJ` COLLIDES with the tensor
   ;; `<tile>_ADJ` from scratch-adj-bindings, and since Crisp's LET is let*-like the scalar
   ;; (bound second) SHADOWS the tensor — after which every `(~ <tile>_ADJ i j)` indexes a
   ;; float.  That is what "No matching function overload for '~' / 'EXTENTS~' with argument
   ;; types (FLOAT ...)" meant, and it hit any differentiable kernel reading a scratch tile's
   ;; extents, i.e. every tile-stride matmul.
   ;;
   ;; Guarded HERE rather than by hoisting the skip clause to the top of the cond: that was
   ;; tried first and cost 11 specs (101/05, 101/06, 031/05 — record-field adjoints like
   ;; PA_X_ADJ went missing), because the skip predicate also matches mangled sub-function
   ;; names that the clauses below need to see.
   ((and (%is-accessor-p expr)
         (not (and (consp expr) (symbolp (car expr))
                   (%backward-skip-fn-p (car expr)))))
     (%handle-accessor-backward v expr emit-fn local-adj-fn adjoint-map))
   ((and (consp expr) (symbolp (car expr))
         (string-equal (symbol-name (car expr)) "%CONSTRUCT-STRUCT")
         *record-param-field-adjs*
         (gethash v *record-param-field-adjs*))
     (%handle-constructor-backward v expr emit-fn local-adj-fn adjoint-map))
   ;; Endeavour 219 (D-219-4): (not x) is (= x 0), piecewise constant like the comparisons; "!=" is
   ;; Crisp's not-equal (the list only had CL's "/=", so (!= a b) was "Function != is not differentiable").
   ((and (consp expr) (symbolp (car expr))
         (member (symbol-name (car expr)) '("<" ">" "<=" ">=" "=" "/=" "!=" "NOT") :test #'string=))
     nil)
   ;; Endeavor 124 (AD issues) A1: value-producing if / if+ / when[+] / unless[+]
   ;; and value-producing let. These bind a compound expression to V; the seed
   ;; V_adj must flow through the branches / let body (previously dropped, giving
   ;; a silent zero gradient, or erroring for the + variants).
   ((%value-if-p expr)
     (%handle-value-if-backward v expr adjoint-map emit-fn local-adj-fn
                                :hof-handler-fn hof-handler-fn :error-on-unknown error-on-unknown
                                :tensor-inputs-ht tensor-inputs-ht :scratch-tile-syms scratch-tile-syms))
   ((%value-let-p expr)
     (%handle-value-let-backward v expr adjoint-map emit-fn local-adj-fn
                                 :hof-handler-fn hof-handler-fn :error-on-unknown error-on-unknown
                                 :tensor-inputs-ht tensor-inputs-ht :scratch-tile-syms scratch-tile-syms))
   ;; Endeavor 120: gradient-inert calls.
   ;;  - *inert-functions*: user functions with no differentiable params
   ;;    (zero gradient), recorded by %generate-backward-function-ast.
   ;;  - the compile-time uniformity intrinsics, which fold to constants and
   ;;    carry no gradient.
   ((and (consp expr) (symbolp (car expr))
         (%backward-skip-fn-p (car expr)))
     nil)
   ((and (consp expr) (symbolp (car expr))
         (or (gethash (car expr) *inert-functions*)
             (member (symbol-name (car expr))
                     '("PROVABLY-UNIFORM?" "PROVABLY-DIVERGENT?" "UNIFORMITY-STATE"
                       "TO-WARP-UNIFORM" "TO-WORKGROUP-UNIFORM")
                     :test #'string=)))
     nil)
   ;; FRAGMENT-level MMA forms that no VJP claims.
   ;;
   ;; Endeavor 146: this message used to argue that a fragment backward is IMPOSSIBLE — "on a
   ;; single fragment one of the two backward GEMMs always violates the hardware shape
   ;; contract".  That claim was RETRACTED by 145 itself and is now demonstrably false:
   ;; 145/13 gradient-checks a fragment MMA on BMG (expect.A=1.2) and 145/07, which was written
   ;; as a NEGATIVE test asserting the impossibility, is now a positive one.  The retraction
   ;; routed the fragment backward through MEMORY, exactly as the tile VJP already routed dC,
   ;; and the lane-spanning reduction the old argument rested on does not arise.
   ;;
   ;; What is actually true is narrower and is about COVERAGE, not mathematics: the registry
   ;; has a VJP for `store-fragment` applied DIRECTLY to an `mma-accumulate` (the canonical
   ;; hello-mma chain), and not for other fragment shapes — an accumulator loaded by
   ;; `load-fragment-acc` and carried across a loop, for instance.
   ;;
   ;; The distinction matters because an over-broad diagnostic is how "MMA is forward-only"
   ;; became folklore in the first place: users read a claim about the hardware, believed it,
   ;; and wrote `forward-only` into kernels that did not need it.  Say what is missing, not
   ;; what is impossible.
   ((and (consp expr) (symbolp (car expr))
         (member (symbol-name (car expr))
                 '("MMA-ACCUMULATE" "LOAD-FRAGMENT-A" "LOAD-FRAGMENT-B"
                   "LOAD-FRAGMENT-ACC" "STORE-FRAGMENT" "MAKE-REGISTER-FRAGMENT")
                 :test #'string=))
     (when error-on-unknown
       (error "~A: no VJP is registered for this FRAGMENT-level MMA form.  This is a gap in COVERAGE, not a limit of the mathematics -- dA = dC.B^T and dB = A^T.dC hold at every shape, and a fragment-level backward IS supported for the canonical chain, `(store-fragment (mma-accumulate ACC A-frag B-frag) DST coords)`, which is gradient-checked on metal by 145/13.  Options: (1) express the multiply at TILE level with mma-accumulate-via-tile over a register tile -- the best-covered surface, with numeric proof in 142/01 and 145/12; (2) reshape into the covered fragment chain above; (3) if this kernel really is forward-only, use SKIP-WITH[--differentiate] or (declare forward-only).  If you need this form differentiated, the fix is to register a VJP for it, not to work around a limit that does not exist."
              (car expr))))
   ((and (consp expr) (symbolp (car expr)))
     (when error-on-unknown
           (error "Function ~A is not differentiable. Wrap the kernel in 'forward-only' if differentiation is not needed, or ensure all called functions are differentiable." (car expr))))
   (t nil)))

;; src/autodiff.lisp
(defun %gbw-emit-input-grad-writes (inputs input-types any-output-double kernel-pkg emit-fn local-adj-fn)
  "After the reverse walk: write each scalar / cell input's adjoint to its <INPUT>_GRAD.  Tensor (and,
   endeavour 223, soa-vector) inputs are written by the walk itself.  Endeavor 124 (AD issues) C: under ANY-OUTPUT-DOUBLE the adjoint
   runs in double, but a float/small-int input's grad cell is float -- down-cast at the write to match."
  (loop for in in inputs
        for in-type in input-types do
          (let* ((in-grad (intern (format nil "~A_GRAD" (symbol-name in))
                                  (or kernel-pkg (symbol-package in))))
                 (canon-type (canonicalize-type-specifier
                              (if (listp in-type) in-type (list in-type))))
                 (is-cell-input
                  (and (consp canon-type)
                       (string-equal (symbol-name (first canon-type)) "CELL")))
                 (is-tensor-input
                  (or (%crisp-float-tensor-type-p in-type)
                      (%crisp-integer-tensor-type-p in-type)
                      ;; Endeavour 223: a soa-vector's gradient is written by the walk itself
                      ;; ((atomic-add! (m~ sv_GRAD i) ..)), as a tensor's is -- no scalar epilogue.
                      (%soa-vector-parts in-type)))
                 (is-scalar-wrapped
                  (and (not is-cell-input) (not is-tensor-input)
                       (or (%crisp-integer-scalar-type-p in-type)
                           (%crisp-float-type-p in-type)))))
            (let ((write-val
                   (if (and any-output-double
                            (not (%ad-promotes-to-double-p in-type))
                            (or is-cell-input is-scalar-wrapped))
                       `(to-float ,(funcall local-adj-fn in))
                       (funcall local-adj-fn in))))
              (cond
               (is-tensor-input nil)
               (is-cell-input (funcall emit-fn `(set! (~ ,in-grad) ,write-val)))
               (is-scalar-wrapped (funcall emit-fn `(set! (~ ,in-grad) ,write-val)))
               (t (funcall emit-fn `(set! ,in-grad ,write-val))))))))


;; ==== Endeavour 223 gap 2b: member WRITES into a soa-vector &out ====

;; src/autodiff.lisp
(defun %223-soa-member-place-parts (place)
  "Endeavour 223 gap 2b: when PLACE is a member place (m~ sv i ...) and sv is a kernel parameter
   whose type (from *195-ad-param-types*, bound by generate-backward-walk) is a soa-vector and m
   is a member of its struct, returns (values sv accessor indices).  Otherwise NIL.  The 1-arg
   member VIEW (m~ sv) is not a place and returns NIL."
  (when (and (consp place) (symbolp (car place))
             (>= (length place) 3)
             (symbolp (second place)))
    (let* ((acc (car place))
           (aname (symbol-name acc))
           (sv (second place))
           (parts (%soa-vector-parts (cdr (assoc sv *195-ad-param-types*)))))
      (when (and parts
                 (> (length aname) 1)
                 (cl:char= (cl:char aname (1- (length aname))) #\~))
        (let ((member (%soa-find-member (first parts)
                                        (intern (subseq aname 0 (1- (length aname)))
                                                (symbol-package acc)))))
          (log:debug "223: place ~s on soa-vector param ~s (struct ~s) -> member ~s"
                     acc sv (first parts) member)
          (when member
            (values sv acc (cddr place))))))))

;; src/autodiff.lisp
(defun %gfw-process-set! (form emit-fn local-adj-fn inputs outputs scratch-tile-syms intermediate-zero kernel-pkg)
  "Backward of a SET! statement.
     (set! (~ OUT i..) v)      -- OUT an output: v_adj += OUT_GRAD[i..]
     (set! (~ IN i..) v)       -- IN an input: refused (only outputs may be written)
     (set! (~ TILE i..) v)     -- a scratch tile: v_adj += TILE_ADJ[i..], then TILE_ADJ[i..] := 0
     (set! (m~ SV i..) v)      -- ENDEAVOUR 223: SV a soa-vector OUTPUT: v_adj += (m~ SV_GRAD i..);
                                  SV a soa-vector INPUT: refused, as for (~ IN ..).
     (set! V x)                -- ENDEAVOUR 178: a scalar local.  x_adj += V_adj, then V_adj := 0
                                  (V is overwritten, so its adjoint before the write is zero).
   A scalar set! reaches here only where BUG 100's versioning could not turn it into a binding --
   in practice a LOOP-CARRIED variable; see %ad-check-loop-carried-primals for the limit."
  (let ((place (cadr form))
        (val (caddr form)))
    (cond
      ((and (consp place) (eq (car place) '~) (symbolp val))
       (let ((target (cadr place))
             (indices (cddr place)))
         (cond
           ((member target outputs)
            (let ((tgt-grad (intern (format nil "~A_GRAD" (symbol-name target))
                                    (symbol-package target))))
              (funcall emit-fn `(set! ,(funcall local-adj-fn val)
                                      (+ ,(funcall local-adj-fn val) (~ ,tgt-grad ,@indices))))))
           ((member target inputs)
            (error "Cannot differentiate: kernel mutates input parameter ~A via (set! (~~ ~A) ...). Only output parameters may be written."
                   target target))
           ((and scratch-tile-syms (gethash target scratch-tile-syms))
            (let ((tgt-adj (%tlc-bwd-adj-name target inputs outputs local-adj-fn kernel-pkg)))
              (funcall emit-fn `(set! ,(funcall local-adj-fn val)
                                      (+ ,(funcall local-adj-fn val) (~ ,tgt-adj ,@indices))))
              (funcall emit-fn `(set! (~ ,tgt-adj ,@indices) ,intermediate-zero))))
           (t nil))))
      ;; 223 gap 2b: (set! (m~ SV i..) v) -- a member write into a soa-vector parameter.
      ((and (consp place) (symbolp val) (%223-soa-member-place-parts place))
       (multiple-value-bind (target acc indices) (%223-soa-member-place-parts place)
         (cond
           ((member target outputs)
            (let ((tgt-grad (intern (format nil "~A_GRAD" (symbol-name target))
                                    (symbol-package target))))
              (log:debug "223: backward of (set! (~s ~s ~{~s~^ ~}) ~s) -> ~s += (~s ~s ...)"
                         acc target indices val (funcall local-adj-fn val) acc tgt-grad)
              (funcall emit-fn `(set! ,(funcall local-adj-fn val)
                                      (+ ,(funcall local-adj-fn val) (,acc ,tgt-grad ,@indices))))))
           ((member target inputs)
            (error "Cannot differentiate: kernel mutates input parameter ~A via (set! (~(~A~) ~A ...) ...). Only output parameters may be written."
                   target acc target))
           (t
            (log:debug "223: soa member write (~s ~s ...) on ~s: neither input nor output -- no adjoint"
                       acc target target)
            nil))))
      ;; 178: (set! V x) of a scalar local
      ((and place (symbolp place) (not (keywordp place)) (not (%ad-literal-symbol-p place))
            (not (member place inputs)) (not (member place outputs)))
       (unless (eq val place)                       ; (set! v v) is a no-op
         (let ((v-adj (funcall local-adj-fn place)))
           (when (and val (symbolp val) (not (keywordp val)) (not (%ad-literal-symbol-p val)))
             (let ((x-adj (funcall local-adj-fn val)))
               (log:debug "178: scalar set! ~a := ~a -> ~a += ~a ; ~a := 0" place val x-adj v-adj v-adj)
               (funcall emit-fn `(set! ,x-adj (+ ,x-adj ,v-adj)))))
           (funcall emit-fn `(set! ,v-adj ,intermediate-zero)))))
      (t nil))))

;; ==== Endeavour 223: soa member VIEWS (silent zero), and BUG 188 (f64 atomic into a float gradient) ====

;; src/autodiff.lisp
(defun %188-tensor-grad-elem-type (type-spec)
  "BUG 188: the element type of the GRADIENT of a tensor-like input of TYPE-SPEC -- the element of
   its float-promoted adjoint type, canonicalized (as %ad-promotes-to-double-p reads it).  NIL when
   it cannot be told."
  (let* ((promoted (%promote-to-float-adjoint type-spec))
         (canon (or (ignore-errors (canonicalize-type-specifier promoted)) promoted)))
    (and (consp canon) (symbolp (second canon)) (second canon))))

;; src/autodiff.lisp
(defun %188-narrow-to-grad-elem (value elem-type)
  "BUG 188: VALUE (an adjoint expression) as it must be atomic-added into a gradient element of
   ELEM-TYPE.  Under a DOUBLE adjoint chain (*ad-any-output-double*, endeavour 124 C) a FLOAT
   element gets (to-float VALUE): unlike set!, atomic-add! does not narrow, and an f64 atomic into
   a float array writes 8 bytes over a 4-byte element (and is misaligned at odd indices).
   Otherwise VALUE unchanged."
  (cl:cond
    ((and *ad-any-output-double* elem-type (symbolp elem-type)
          (string-equal (symbol-name elem-type) "FLOAT"))
     (log:debug "BUG 188: double adjoint ~s narrowed to float for a float gradient element" value)
     `(to-float ,value))
    (t value)))

;; src/autodiff.lisp
(defun %223-soa-grad-member-type (sv-type acc)
  "Endeavour 223 / BUG 188: the type of member ACC (an accessor m~) in the GRADIENT of a soa-vector
   of SV-TYPE -- i.e. in S_ADJ, where an int member's adjoint is a float.  NIL when not found."
  (let* ((adj-parts (%soa-vector-parts (%223-soa-vector-adjoint-type sv-type)))
         (aname (symbol-name acc))
         (m (and adj-parts (> (length aname) 1)
                 (%soa-find-member (first adj-parts)
                                   (make-symbol (subseq aname 0 (1- (length aname))))))))
    (and m (second m))))

;; src/autodiff.lisp
(defun %223-handle-soa-member-read-backward (v expr emit-fn local-adj-fn tensor-inputs-ht)
  "Endeavour 223: the backward of v := (m~ sv i) for a soa-vector input sv -- exactly the tensor
   input rule of %handle-tilde-backward with the member accessor in place of ~:
       (atomic-add! (m~ sv_GRAD i) v_adj)
   sv_GRAD is (soa-vector S_ADJ ..) (E1); S_ADJ has the same member accessors.  Atomic for the same
   reason as a tensor input: several threads may read the same element.
   BUG 188: v_adj is narrowed to the S_ADJ member's type (a double chain into a float member)."
  (multiple-value-bind (sv acc indices) (%223-soa-member-read-parts expr tensor-inputs-ht)
    (let* ((grad-sym (intern (format nil "~A_GRAD" (symbol-name sv)) (symbol-package sv)))
           (v-adj (funcall local-adj-fn v))
           (value (%188-narrow-to-grad-elem
                   v-adj (%223-soa-grad-member-type (gethash sv tensor-inputs-ht) acc))))
      (log:debug "223: backward of ~s := ~s -> atomic-add! into (~s ~s ~{~s~^ ~}) of ~s"
                 v expr acc grad-sym indices value)
      (funcall emit-fn `(atomic-add! (,acc ,grad-sym ,@indices) ,value))
      t)))

;; src/autodiff.lisp
(defun %223-soa-view-candidates (body soa-params)
  "Endeavour 223: (SYM ACC SV) for every 2-element LET binding (SYM (ACC SV)) in BODY where SV is a
   soa-vector parameter (SOA-PARAMS: alist SV -> struct name) and ACC is m~ for a member m of its
   struct -- i.e. SYM is bound to a member VIEW (222 D2).  Only LET binding lists are looked at, so a
   call (f (m~ sv)) is not mistaken for a binding."
  (let ((found nil))
    (labels ((walk (x)
               (when (consp x)
                 (when (and (symbolp (car x)) (car x)
                            (string= (symbol-name (car x)) "LET")
                            (consp (cdr x)) (listp (cadr x)))
                   (dolist (b (cadr x))
                     (when (and (consp b) (consp (cdr b)) (null (cddr b))
                                (symbolp (first b)) (first b)
                                (consp (second b)) (consp (cdr (second b))) (null (cddr (second b)))
                                (symbolp (first (second b))) (symbolp (second (second b))))
                       (let* ((acc (first (second b)))
                              (sv (second (second b)))
                              (struct (cdr (assoc sv soa-params)))
                              (aname (symbol-name acc)))
                         (when (and struct
                                    (> (length aname) 1)
                                    (cl:char= (cl:char aname (1- (length aname))) #\~)
                                    (%soa-find-member struct (make-symbol (subseq aname 0 (1- (length aname))))))
                           (push (list (first b) acc sv) found))))))
                 (loop for y on x do (walk (car y))))))
      (walk body))
    (nreverse found)))

;; src/autodiff.lisp
(defun %223-count-car (sym form)
  "Endeavour 223: how many conses in FORM have SYM as their CAR -- a binding (SYM ..), a loop
   variable list (SYM), a call (SYM ..).  Used to prove a view symbol is bound exactly once."
  (if (consp form)
      (+ (if (eq (car form) sym) 1 0)
         (loop for y on form sum (%223-count-car sym (car y))))
      0))

;; src/autodiff.lisp
(defun %223-set!-target-p (sym form)
  "Endeavour 223: T when FORM contains (set! SYM ..) -- a view symbol that is reassigned."
  (and (consp form)
       (or (and (symbolp (car form)) (car form)
                (string= (symbol-name (car form)) "SET!")
                (consp (cdr form)) (eq (second form) sym))
           (loop for y on form thereis (%223-set!-target-p sym (car y))))))

;; src/autodiff.lisp
(defun %223-rewrite-view-accesses (form alias-ht)
  "Endeavour 223: FORM with every (~ VIEW i), VIEW a key of ALIAS-HT -> (ACC SV), replaced by
   (ACC SV i).  Reads and set! places alike: (set! (~ ws i) v) becomes (set! (w~ out i) v)."
  (cl:cond
    ((atom form) form)
    ((and (symbolp (car form)) (car form)
          (string= (symbol-name (car form)) "~")
          (consp (cdr form)) (symbolp (second form))
          (consp (cddr form)) (null (cdddr form))
          (gethash (second form) alias-ht))
     (destructuring-bind (acc sv) (gethash (second form) alias-ht)
       (list acc sv (%223-rewrite-view-accesses (third form) alias-ht))))
    (t
     (let ((head nil) (tail nil))
       (loop for y on form
             do (let ((cell (list (%223-rewrite-view-accesses (car y) alias-ht))))
                  (if tail (setf (cdr tail) cell) (setf head cell))
                  (setf tail cell))
             finally (when (and tail (cdr (last form))) (setf (cdr tail) (cdr (last form)))))
       head))))

;; src/autodiff.lisp
(defun %223-canonicalize-soa-member-views (body params types)
  "Endeavour 223: the backward pass's BODY with soa member VIEWS turned back into member accesses.
   222 D3 defines (m~ sv i) as (~ (m~ sv) i); this is the inverse, in the AD path only:
       (let ((ws (w~ sv))) .. (~ ws i) ..)   ->   .. (w~ sv i) ..
   so a view read is a member read (gap 2a: atomic-add! into (w~ sv_GRAD i)) and a view write into
   a soa &out is a member write (gap 2b).  Before this the read reached %handle-tilde-backward as a
   plain symbol, fell to a SCALAR ws_ADJ, and the gradient was silently ZERO (223/04).
   PARAMS / TYPES: every kernel parameter (inputs AND outputs) and its type.
   Conservative: a view symbol is rewritten only if it is the car of exactly ONE cons in BODY (its
   binding -- so never rebound, never a loop variable), is never set!, and its soa-vector is never
   rebound.  Anything else is left alone (and logged).  The ws binding itself stays: the stride
   macros' expansions still use it for the extent."
  (let ((soa-params (loop for p in params
                          for ty in types
                          for parts = (and p (symbolp p) (%soa-vector-parts ty))
                          when parts collect (cons p (first parts)))))
    (if (null soa-params)
        body
        (let ((alias-ht (make-hash-table :test 'eq)))
          (dolist (c (%223-soa-view-candidates body soa-params))
            (destructuring-bind (sym acc sv) c
              (cl:cond
                ((/= 1 (%223-count-car sym body))
                 (log:debug "223: view ~s = (~s ~s) is bound or used as a car more than once -- not rewritten" sym acc sv))
                ((%223-set!-target-p sym body)
                 (log:debug "223: view ~s = (~s ~s) is set! -- not rewritten" sym acc sv))
                ((/= 0 (%223-count-car sv body))
                 (log:debug "223: view ~s = (~s ~s): ~s is rebound -- not rewritten" sym acc sv sv))
                (t
                 (log:debug "223: soa member view ~s = (~s ~s): (~~ ~s i) -> (~s ~s i)" sym acc sv sym acc sv)
                 (setf (gethash sym alias-ht) (list acc sv))))))
          (if (zerop (hash-table-count alias-ht))
              body
              (mapcar (lambda (f) (%223-rewrite-view-accesses f alias-ht)) body))))))

;; src/autodiff.lisp
(defun %handle-tilde-backward (v expr emit-fn local-adj-fn tensor-inputs-ht scratch-tile-syms)
  "Handles the tilde (~) indexing operation.

   Endeavor 146: the source may be an ANF temp aliasing a VIEW (see *ad-view-alias-map*).
   Before this, such a source was not a symbol the branches below recognised and the whole
   `when` simply fell through — dropping the gradient SILENTLY rather than erroring, which is
   the worst of the two.  A view source now scatters into the same view of the adjoint.

   BUG 188: a tensor input's atomic-add! now narrows the adjoint to the gradient's element type
   (%188-narrow-to-grad-elem) -- under a double chain a float A_GRAD got an 8-byte f64 atomic."
  (flet ((local-adj (x) (funcall local-adj-fn x))
         (emit (x) (funcall emit-fn x)))
    (let* ((src (cadr expr))
           (indices (cddr expr))
           (v-adj (local-adj v))
           (view (or (%ad-resolve-view-alias src)
                     (and (consp src) (symbolp (car src))
                          (string-equal (symbol-name (car src)) "RING-GET")
                          src))))
      (when view
        (let ((dst (%ad-view-adjoint view)))
          (emit `(set! (~ ,dst ,@indices) (+ (~ ,dst ,@indices) ,v-adj))))
        (return-from %handle-tilde-backward t))
      (when (symbolp src)
            (cond
             ((and indices tensor-inputs-ht (gethash src tensor-inputs-ht))
               (let ((grad-sym (intern (format nil "~A_GRAD" (symbol-name src))
                                       (symbol-package src))))
                 (emit `(atomic-add! (~ ,grad-sym ,@indices)
                                     ,(%188-narrow-to-grad-elem
                                       v-adj (%188-tensor-grad-elem-type (gethash src tensor-inputs-ht)))))))
             ((and (null indices) tensor-inputs-ht (gethash src tensor-inputs-ht))
               (let ((grad-sym (intern (format nil "~A_GRAD" (symbol-name src))
                                       (symbol-package src))))
                 (emit `(atomic-add! (~ ,grad-sym)
                                     ,(%188-narrow-to-grad-elem
                                       v-adj (%188-tensor-grad-elem-type (gethash src tensor-inputs-ht)))))))
             ((and indices scratch-tile-syms
                   (gethash src scratch-tile-syms))
               (let ((src-adj (intern (format nil "~A_ADJ" (symbol-name src))
                                      (symbol-package src))))
                 (emit `(set! (~ ,src-adj ,@indices)
                              (+ (~ ,src-adj ,@indices) ,v-adj)))))
             (t
               (emit `(set! ,(local-adj src) (+ ,(local-adj src) ,v-adj))))))
      t)))

;; src/macros.lisp
(defun %generate-backward-kernel-ast (name params signature-types raw-body)
  "Generates the def-kernel-exact AST for the backward (gradient) pass.
   Endeavor 103 Phase A: dyn-binds *record-param-field-adjs* so record-at-
   boundary accessor calls route adj into the SROA'd field's adj sym.
   Endeavor 107: pre-expands stride macros (tensor-stride / grid-stride /
   loop-vector-stride) in the kernel body so AD walks the expansion.
   Endeavor 145 P1: the forward primal replay now collects MULTI-VALUE bindings
   too (via %collect-forward-primal-bindings), so `(M N (outer-dimensions A B))`
   is bound in the backward body instead of dangling as \"Unknown variable M\".
   Endeavour 223: soa member views are canonicalized to member reads/writes before ANF."
  (multiple-value-bind (inputs input-types outputs output-types)
      (%split-kernel-inputs-outputs params signature-types)
    (let* ((pkg (symbol-package name))
           (bwd-name (intern (format nil "~a_GRAD" (symbol-name name)) pkg)))
      (multiple-value-bind (flat-inputs flat-input-types record-reassembly-bindings
                                        rec-grad-out-params rec-grad-out-types
                                        record-subs-ht record-type-ht grad-cell-syms
                                        struct-shadow-info)
          (%expand-record-kernel-inputs inputs input-types pkg)
        (let* ((expanded-body
                 ;; Endeavour 223: (~ ws i), ws a soa member VIEW, back to (m~ sv i) -- see
                 ;; %223-canonicalize-soa-member-views.  Needs the OUTPUTS too (views of a soa &out).
                 (%223-canonicalize-soa-member-views
                  (%bkg-prepare-body raw-body record-subs-ht record-type-ht inputs input-types)
                  (append inputs outputs) (append input-types output-types))))
          (multiple-value-bind (bwd-params bwd-types diff-flat-inputs diff-flat-input-types)
              (%compute-backward-kernel-params flat-inputs flat-input-types outputs output-types
                                               record-subs-ht rec-grad-out-params rec-grad-out-types pkg inputs)
            (%bkg-refuse-if-nothing-differentiable name flat-inputs flat-input-types
                                                   diff-flat-inputs struct-shadow-info)
            (multiple-value-bind (exploded-params exploded-types bwd-cell-reassembly-bindings)
                (%explode-kernel-args bwd-params bwd-types)
              (let* ((augmented-diff-flat-inputs
                      (append diff-flat-inputs
                        (mapcar #'first struct-shadow-info)))
                     (augmented-diff-flat-input-types
                      (append diff-flat-input-types
                        (loop for entry in struct-shadow-info
                              for p = (first entry)
                              collect (nth (position p flat-inputs :test #'eq)
                                           flat-input-types)))))
                (if (and (null augmented-diff-flat-inputs)
                         (null struct-shadow-info))
                    (%bkg-kernel-form bwd-name bwd-params bwd-types exploded-params exploded-types
                                      nil)
                    ;; Endeavor 146 Gap 3: lower with-warp-specialization BEFORE anf-transform.
                    ;; anf-transform knows a fixed set of control forms (IF, DOTIMES,
                    ;; WITH-PRECISION ...) whose bodies it must NOT hoist.  with-warp-
                    ;; specialization is not among them, so its role bodies were lifted out
                    ;; into the flat statement sequence and the warp gating VANISHED:
                    ;;     (%ANF-T-6  (SET! (~ C W L) %ANF-T-5))   ; producer body, unconditional
                    ;;     (%ANF-T-7  (:PRODUCER %ANF-T-6))
                    ;;     (WITH-WARP-SPECIALIZATION %ANF-T-3 %ANF-T-7 %ANF-T-11)
                    ;; A backward built from that would run BOTH role bodies in every warp.
                    ;; The reported symptom was only "Function CONSUMER is not differentiable";
                    ;; the damage underneath it was worse and silent.
                    ;;
                    ;; Lowering here — with the ANALYZER's own %lower-warp-specialization —
                    ;; hands anf-transform an ordinary let/if it already treats as control flow,
                    ;; so nothing downstream needs to know the construct exists.  This is the AD
                    ;; path only; the forward still analyses the original form.
                    (let* ((anf-body (mapcar #'anf-transform
                                             (%ad-canonicalize-warp-specialization expanded-body)))
                           (versioned (multiple-value-list
                                       ;; BUG 100: version in-place scalar writes
                                       (%ad-version-in-place-writes (flatten-anf-body anf-body))))
                           (flat-anf (first versioned))
                           (replay-statements (second versioned))
                           ;; 145 P1: was an inline 2-element-only LOOP here.
                           ;; BUG 037: staged-tile primal reads resolve to their global source.
                           (forward-bindings
                            (let ((*ad-tile-src-map* (%mma-ad-tile-source-map flat-anf)))
                              (%ad-rewrite-primal-bindings
                               (%collect-forward-primal-bindings flat-anf anf-body))))
                           (struct-shadow-ht (%bkg-struct-shadow-table struct-shadow-info flat-anf))
                           (kernel-record-param-field-adjs-ht
                            (%bkg-record-param-field-adjs-table record-subs-ht pkg))
                           (raw-backward-walk
                            (let ((*struct-kernel-param-shadows* struct-shadow-ht)
                                  (*record-param-field-adjs* kernel-record-param-field-adjs-ht))
                              (generate-backward-walk flat-anf
                                                      augmented-diff-flat-inputs outputs
                                                      augmented-diff-flat-input-types output-types
                                                      :kernel-pkg pkg)))
                           (backward-walk
                            (%bkg-fix-up-walk raw-backward-walk grad-cell-syms struct-shadow-info))
                           (all-reassembly (append bwd-cell-reassembly-bindings record-reassembly-bindings)))
                      (%bkg-kernel-form bwd-name bwd-params bwd-types exploded-params exploded-types
                                        `((let (,@all-reassembly)
                                            ,(%ad-assemble-primal-replay forward-bindings replay-statements
                                                                         backward-walk))))))))))))))

;; ==== Endeavour 223: get-struct of a soa-vector INPUT (222/11) ====

;; src/autodiff.lisp
(defun %223-get-struct-candidates (body soa-inputs)
  "Endeavour 223: (BINDING S SV IDX LET-FORM) for every 2-element LET binding (S (get-struct SV IDX))
   in BODY with SV a soa-vector INPUT (SOA-INPUTS: alist SV -> struct name) and IDX a symbol or an
   integer literal.  BINDING is the binding cons itself and LET-FORM the enclosing LET, both by
   identity, so the rewrite can drop exactly that binding."
  (let ((found nil))
    (labels ((walk (x)
               (when (consp x)
                 (when (and (symbolp (car x)) (car x)
                            (string= (symbol-name (car x)) "LET")
                            (consp (cdr x)) (listp (cadr x)))
                   (dolist (b (cadr x))
                     (when (and (consp b) (consp (cdr b)) (null (cddr b))
                                (symbolp (first b)) (first b)
                                (consp (second b))
                                (symbolp (first (second b))) (first (second b))
                                (string= (symbol-name (first (second b))) "GET-STRUCT")
                                (= (length (second b)) 3))
                       (let ((sv (second (second b)))
                             (idx (third (second b))))
                         (when (and (symbolp sv) (assoc sv soa-inputs)
                                    (or (integerp idx) (and (symbolp idx) idx)))
                           (push (list b (first b) sv idx x) found))))))
                 (loop for y on x do (walk (car y))))))
      (walk body))
    (nreverse found)))

;; src/autodiff.lisp
(defun %223-member-accessor-of-p (form s struct)
  "Endeavour 223: the accessor m~ when FORM is (m~ S) with m a member of STRUCT, else NIL."
  (and (consp form) (consp (cdr form)) (null (cddr form))
       (eq (second form) s)
       (symbolp (car form)) (car form)
       (let ((aname (symbol-name (car form))))
         (and (> (length aname) 1)
              (cl:char= (cl:char aname (1- (length aname))) #\~)
              (%soa-find-member struct (make-symbol (subseq aname 0 (1- (length aname)))))
              (car form)))))

;; src/autodiff.lisp
(defun %223-only-member-reads-p (s struct binding body)
  "Endeavour 223: T when every occurrence of S in BODY, apart from its BINDING (by identity), is a
   member READ (m~ S) -- never the place of a set!, never an argument to anything else, never
   bare.  Only then is (m~ S) interchangeable with (m~ SV IDX)."
  (labels ((ok (x)
             (cl:cond
               ((eq x s) nil)
               ((atom x) t)
               ((eq x binding) t)
               ((%223-member-accessor-of-p x s struct) t)
               ((and (symbolp (car x)) (car x) (string= (symbol-name (car x)) "SET!")
                     (consp (cdr x)) (%223-member-accessor-of-p (second x) s struct))
                nil)
               (t (loop for y on x
                        always (and (ok (car y))
                                    (or (listp (cdr y)) (not (eq (cdr y) s)))))))))
    (ok body)))

;; src/autodiff.lisp
(defun %223-rewrite-get-struct (form alias-ht drop-bindings)
  "Endeavour 223: FORM with every (m~ S), S a key of ALIAS-HT -> (SV IDX), replaced by (m~ SV IDX),
   and every binding cons in DROP-BINDINGS (by identity) removed from its LET."
  (cl:cond
    ((atom form) form)
    ((and (consp (cdr form)) (null (cddr form)) (symbolp (second form))
          (gethash (second form) alias-ht)
          (symbolp (car form)) (car form))
     (destructuring-bind (sv idx) (gethash (second form) alias-ht)
       (list (car form) sv idx)))
    ((and (symbolp (car form)) (car form) (string= (symbol-name (car form)) "LET")
          (consp (cdr form)) (listp (cadr form))
          (some (lambda (b) (member b drop-bindings :test #'eq)) (cadr form)))
     (list* (car form)
            (loop for b in (cadr form)
                  unless (member b drop-bindings :test #'eq)
                    collect (%223-rewrite-get-struct b alias-ht drop-bindings))
            (mapcar (lambda (f) (%223-rewrite-get-struct f alias-ht drop-bindings)) (cddr form))))
    (t
     (let ((head nil) (tail nil))
       (loop for y on form
             do (let ((cell (list (%223-rewrite-get-struct (car y) alias-ht drop-bindings))))
                  (if tail (setf (cdr tail) cell) (setf head cell))
                  (setf tail cell))
             finally (when (and tail (cdr (last form))) (setf (cdr tail) (cdr (last form)))))
       head))))

;; src/autodiff.lisp
(defun %223-canonicalize-soa-get-struct (body inputs input-types)
  "Endeavour 223: the backward pass's BODY with get-struct copies of a soa-vector INPUT turned
   into member reads:
       (let (.. (s (get-struct sv i)) ..) .. (x~ s) ..)   ->   (let (..) .. (x~ sv i) ..)
   so gap 2a's member-read rule (atomic-add! into (x~ sv_GRAD i)) applies.  Sound because sv is an
   INPUT -- read-only under --differentiate -- so the copy can never go stale.  Conservative, and
   otherwise a no-op that leaves the honest 'GET-STRUCT is not differentiable' refusal in place:
   s is the car of exactly one cons (its binding), never set!, and used ONLY as (m~ s); sv is never
   rebound; IDX is an integer or a symbol that is bound at most once and never set!; dropping the
   binding must not empty its LET."
  (let ((soa-inputs (loop for p in inputs
                          for ty in input-types
                          for parts = (and p (symbolp p) (%soa-vector-parts ty))
                          when parts collect (cons p (first parts)))))
    (if (null soa-inputs)
        body
        (let ((alias-ht (make-hash-table :test 'eq))
              (drop nil))
          (dolist (c (%223-get-struct-candidates body soa-inputs))
            (destructuring-bind (binding s sv idx let-form) c
              (let ((struct (cdr (assoc sv soa-inputs))))
                (cl:cond
                  ((/= 1 (%223-count-car s body))
                   (log:debug "223: get-struct ~s: bound or used as a car more than once -- not rewritten" s))
                  ((%223-set!-target-p s body)
                   (log:debug "223: get-struct ~s: set! -- not rewritten" s))
                  ((/= 0 (%223-count-car sv body))
                   (log:debug "223: get-struct ~s: ~s rebound -- not rewritten" s sv))
                  ((and (symbolp idx) (or (> (%223-count-car idx body) 1) (%223-set!-target-p idx body)))
                   (log:debug "223: get-struct ~s: index ~s rebound or set! -- not rewritten" s idx))
                  ((null (remove binding (cadr let-form) :test #'eq))
                   (log:debug "223: get-struct ~s: its LET would be left with no bindings -- not rewritten" s))
                  ((not (%223-only-member-reads-p s struct binding body))
                   (log:debug "223: get-struct ~s: used other than as (m~~ ~s) -- not rewritten" s s))
                  (t
                   (log:debug "223: get-struct ~s = (get-struct ~s ~s): (m~~ ~s) -> (m~~ ~s ~s)" s sv idx s sv idx)
                   (setf (gethash s alias-ht) (list sv idx))
                   (push binding drop))))))
          (if (zerop (hash-table-count alias-ht))
              body
              (mapcar (lambda (f) (%223-rewrite-get-struct f alias-ht drop)) body))))))

;; src/macros.lisp
(defun %generate-backward-kernel-ast (name params signature-types raw-body)
  "Generates the def-kernel-exact AST for the backward (gradient) pass.
   Endeavor 103 Phase A: dyn-binds *record-param-field-adjs* so record-at-
   boundary accessor calls route adj into the SROA'd field's adj sym.
   Endeavor 107: pre-expands stride macros (tensor-stride / grid-stride /
   loop-vector-stride) in the kernel body so AD walks the expansion.
   Endeavor 145 P1: the forward primal replay now collects MULTI-VALUE bindings
   too (via %collect-forward-primal-bindings), so `(M N (outer-dimensions A B))`
   is bound in the backward body instead of dangling as \"Unknown variable M\".
   Endeavour 223: soa member views are canonicalized to member reads/writes before ANF, and
   get-struct copies of a soa-vector input to member reads."
  (multiple-value-bind (inputs input-types outputs output-types)
      (%split-kernel-inputs-outputs params signature-types)
    (let* ((pkg (symbol-package name))
           (bwd-name (intern (format nil "~a_GRAD" (symbol-name name)) pkg)))
      (multiple-value-bind (flat-inputs flat-input-types record-reassembly-bindings
                                        rec-grad-out-params rec-grad-out-types
                                        record-subs-ht record-type-ht grad-cell-syms
                                        struct-shadow-info)
          (%expand-record-kernel-inputs inputs input-types pkg)
        (let* ((expanded-body
                 ;; Endeavour 223: (~ ws i), ws a soa member VIEW, back to (m~ sv i) -- see
                 ;; %223-canonicalize-soa-member-views.  Needs the OUTPUTS too (views of a soa &out).
                 ;; Endeavour 223: get-struct copies of a soa INPUT -> member reads (inputs only:
                 ;; a copy of an input can never go stale), then member views (inputs and outputs).
                 (%223-canonicalize-soa-member-views
                  (%223-canonicalize-soa-get-struct
                   (%bkg-prepare-body raw-body record-subs-ht record-type-ht inputs input-types)
                   inputs input-types)
                  (append inputs outputs) (append input-types output-types))))
          (multiple-value-bind (bwd-params bwd-types diff-flat-inputs diff-flat-input-types)
              (%compute-backward-kernel-params flat-inputs flat-input-types outputs output-types
                                               record-subs-ht rec-grad-out-params rec-grad-out-types pkg inputs)
            (%bkg-refuse-if-nothing-differentiable name flat-inputs flat-input-types
                                                   diff-flat-inputs struct-shadow-info)
            (multiple-value-bind (exploded-params exploded-types bwd-cell-reassembly-bindings)
                (%explode-kernel-args bwd-params bwd-types)
              (let* ((augmented-diff-flat-inputs
                      (append diff-flat-inputs
                        (mapcar #'first struct-shadow-info)))
                     (augmented-diff-flat-input-types
                      (append diff-flat-input-types
                        (loop for entry in struct-shadow-info
                              for p = (first entry)
                              collect (nth (position p flat-inputs :test #'eq)
                                           flat-input-types)))))
                (if (and (null augmented-diff-flat-inputs)
                         (null struct-shadow-info))
                    (%bkg-kernel-form bwd-name bwd-params bwd-types exploded-params exploded-types
                                      nil)
                    ;; Endeavor 146 Gap 3: lower with-warp-specialization BEFORE anf-transform.
                    ;; anf-transform knows a fixed set of control forms (IF, DOTIMES,
                    ;; WITH-PRECISION ...) whose bodies it must NOT hoist.  with-warp-
                    ;; specialization is not among them, so its role bodies were lifted out
                    ;; into the flat statement sequence and the warp gating VANISHED:
                    ;;     (%ANF-T-6  (SET! (~ C W L) %ANF-T-5))   ; producer body, unconditional
                    ;;     (%ANF-T-7  (:PRODUCER %ANF-T-6))
                    ;;     (WITH-WARP-SPECIALIZATION %ANF-T-3 %ANF-T-7 %ANF-T-11)
                    ;; A backward built from that would run BOTH role bodies in every warp.
                    ;; The reported symptom was only "Function CONSUMER is not differentiable";
                    ;; the damage underneath it was worse and silent.
                    ;;
                    ;; Lowering here — with the ANALYZER's own %lower-warp-specialization —
                    ;; hands anf-transform an ordinary let/if it already treats as control flow,
                    ;; so nothing downstream needs to know the construct exists.  This is the AD
                    ;; path only; the forward still analyses the original form.
                    (let* ((anf-body (mapcar #'anf-transform
                                             (%ad-canonicalize-warp-specialization expanded-body)))
                           (versioned (multiple-value-list
                                       ;; BUG 100: version in-place scalar writes
                                       (%ad-version-in-place-writes (flatten-anf-body anf-body))))
                           (flat-anf (first versioned))
                           (replay-statements (second versioned))
                           ;; 145 P1: was an inline 2-element-only LOOP here.
                           ;; BUG 037: staged-tile primal reads resolve to their global source.
                           (forward-bindings
                            (let ((*ad-tile-src-map* (%mma-ad-tile-source-map flat-anf)))
                              (%ad-rewrite-primal-bindings
                               (%collect-forward-primal-bindings flat-anf anf-body))))
                           (struct-shadow-ht (%bkg-struct-shadow-table struct-shadow-info flat-anf))
                           (kernel-record-param-field-adjs-ht
                            (%bkg-record-param-field-adjs-table record-subs-ht pkg))
                           (raw-backward-walk
                            (let ((*struct-kernel-param-shadows* struct-shadow-ht)
                                  (*record-param-field-adjs* kernel-record-param-field-adjs-ht))
                              (generate-backward-walk flat-anf
                                                      augmented-diff-flat-inputs outputs
                                                      augmented-diff-flat-input-types output-types
                                                      :kernel-pkg pkg)))
                           (backward-walk
                            (%bkg-fix-up-walk raw-backward-walk grad-cell-syms struct-shadow-info))
                           (all-reassembly (append bwd-cell-reassembly-bindings record-reassembly-bindings)))
                      (%bkg-kernel-form bwd-name bwd-params bwd-types exploded-params exploded-types
                                        `((let (,@all-reassembly)
                                            ,(%ad-assemble-primal-replay forward-bindings replay-statements
                                                                         backward-walk))))))))))))))

;; ==== Endeavour 223: soa-vector parameters of a def-function (222/14) ====

;; src/autodiff.lisp
(defun %crisp-handle-param-type-p (pd-type)
  "Returns T for any sub-fn param type that flows grad via &out grad-handle:
   tensors AND cells.  Both go through the same convention — paired with
   an &out grad-handle of matching shape, body atomic-adds into it.
   Endeavour 223: soa-vectors too.  222 registers a soa-vector as a def-RECORD (its 7 ABI slots),
   so without this a soa param of a def-function was SROA'd into six scalar adjoints and its member
   reads had no rule; as a handle it pairs with an &out (soa-vector S_ADJ ..) like a tensor."
  (or (%crisp-tensor-param-type-p pd-type)
      (%crisp-cell-param-type-p pd-type)
      (and (%soa-vector-parts pd-type) t)))

;; src/autodiff.lisp
(defun %collect-tensor-param-info (env pkg)
  "Handle params (tensors + cells + -- endeavour 223 -- soa-vectors) + their grad-out info, in
   declaration order.  A soa-vector's grad-out is (soa-vector S_ADJ ..)."
  (loop for pd in env
        for ptype = (parameter-def-type pd)
          when (and (not (string-equal (symbol-name (parameter-def-name pd)) "&OUT"))
                    (%crisp-handle-param-type-p ptype))
        collect
          (let* ((psym (parameter-def-name pd))
                 (grad-sym (intern (format nil "~A_GRAD" (symbol-name psym)) pkg))
                 (grad-type (cond
                             ;; Endeavour 223: a soa-vector's gradient is (soa-vector S_ADJ ..).
                             ((%soa-vector-parts ptype)
                               (%223-soa-vector-adjoint-type ptype))
                             ((%crisp-integer-tensor-type-p ptype)
                               (%integer-tensor-elem-to-float ptype))
                             ((%crisp-tensor-param-type-p ptype)
                               (%ensure-tensor-read-write ptype))
                             (t ptype))))
            (list psym ptype grad-sym grad-type))))

;; ==== Endeavour 223: a soa member read's index is structural (A2 activity) ====

;; src/autodiff.lisp
(defun %active-scalar-vars (expr env)
  "Set (list) of scalar symbols that DIFFERENTIABLY affect EXPR's value. ENV is an
   alist mapping a let-bound symbol to its own active-scalar-var set.
   Endeavour 223: an indexed accessor (m~ obj i ..) propagates nothing, as ~ does."
  (cond
   ((symbolp expr) (let ((e (assoc expr env))) (if e (cdr e) (list expr))))
   ((not (consp expr)) nil)                         ; numbers / other atoms
   (t
     (let ((name (and (symbolp (car expr)) (symbol-name (car expr)))))
       (cond
        ((null name) nil)
        ;; Endeavour 170: every operand of a hardware math op propagates.
        ((%hw-op-form-op expr) (%asv-union (cdr expr) env))
        ;; Endeavour 173: a shuffle propagates activeness from its VALUE operand only -- the
        ;; target lane / delta / mask is a lane coordinate and carries no gradient.
        ((%shuffle-form-op expr) (%asv-union (list (second expr)) env))
        ;; differentiable arithmetic — every operand propagates.
        ;; Endeavor 146 Gap 2: REM and MOD belong here, not in a skip list.  d(rem)/da = 1
        ;; and d(rem)/db = -trunc(a/b), so BOTH positions genuinely carry activeness.  An
        ;; integer index expression like (rem li 8) still contributes nothing, because `li`
        ;; is inactive — which is exactly the "structural ints fall out as inactive for
        ;; free" property this table is built on.
        ((member name '("+" "-" "*" "/" "REM" "MOD") :test #'string-equal)
          (%asv-union (cdr expr) env))
        ;; Endeavor 128: unary transcendentals propagate through their single arg.
        ((member name '("SIN" "COS" "SQRT" "EXP" "LOG" "LOG2" "TAN"
                        "ASIN" "ACOS" "ATAN" "TANH" "ABS") :test #'string-equal)
          (%active-scalar-vars (cadr expr) env))
        ;; Endeavor 128: binary transcendentals — both operands propagate.
        ((member name '("POW" "ATAN2") :test #'string-equal)
          (%asv-union (cdr expr) env))
        ;; numeric conversions propagate (conservative).
        ((and (>= (length name) 3) (string-equal (subseq name 0 3) "TO-"))
          (%asv-union (cdr expr) env))
        ;; tensor/cell read: no SCALAR activity (the index does not propagate; the
        ;; tensor/cell itself flows grad via its own &out grad-handle).
        ((string-equal name "~") nil)
        ;; Endeavour 223: an accessor with an object AND an index -- (x~ sv i), a soa member read --
        ;; is an element read like ~: the index is a coordinate, not a value, and the container
        ;; flows grad via its own &out handle.  Without this the fallback below marked i ACTIVE,
        ;; which gave the companion a double gradient slot for a ulong index (BUG 189's mismatch).
        ;; Only INTEGER params are gated by this analysis, so nothing differentiable is lost.
        ((and (> (length name) 1)
              (cl:char= (cl:char name (1- (length name))) #\~)
              (consp (cdr expr)) (consp (cddr expr)))
          nil)
        ;; Endeavour 193: die, the asserts and the log forms produce no value -- nothing propagates.
        ((member name '("DIE" "R-T-ASSERT" "R-T-ASSERT-0" "R-T-OUTPUT" "R-T-OUTPUT-0" "%193-LOG-MESSAGE")
                 :test #'string=)
          nil)
        ;; comparisons: 0 gradient — nothing propagates.  Endeavour 219: NOT and Crisp's "!=" too.
        ((member name '("<" ">" "<=" ">=" "=" "/=" "!=" "NOT") :test #'string-equal) nil)
        ;; conditionals: the branches propagate, the CONDITION does not.
        ((member name '("IF" "IF+") :test #'string-equal)
          (union (%active-scalar-vars (caddr expr) env)
                 (%active-scalar-vars (cadddr expr) env) :test #'eq))
        ((member name '("WHEN" "WHEN+" "UNLESS" "UNLESS+") :test #'string-equal)
          (%active-scalar-vars (caddr expr) env))
        ;; let: bind each var to its init's active set, then evaluate the body.
        ((string-equal name "LET")
          (let ((new-env env))
            (dolist (b (cadr expr))
              (when (and (consp b) (= (length b) 2) (symbolp (car b)))
                    (push (cons (car b) (%active-scalar-vars (cadr b) new-env)) new-env)))
            (%active-scalar-vars (car (last (cddr expr))) new-env)))
        ((string-equal name "RETURN") (%asv-union (cdr expr) env))
        ((string-equal name "PROGN") (%active-scalar-vars (car (last (cdr expr))) env))
        ;; sub-fn / other call: over-approximate — all args propagate. Safe (a
        ;; spuriously-active int just gets a 0-gradient slot); never runs on the
        ;; generated structural-int machinery (this pass is source-only).
        (t (%asv-union (cdr expr) env)))))))

;; ==== Endeavour 223: a SCRATCH soa-vector (222/13) ====

;; src/autodiff.lisp
(defun %223-scratch-soa-ctor-parts (form)
  "Endeavour 223: (values STRUCT N ADDRESS-SPACE) when FORM constructs a scratch soa-vector --
   (make-scratch-soa-vector S N [:address-space AS]) as written, or its expansion
   (%soa-over-scratch S AS N (make-scratch-vector ..)) -- with N an integer.  Otherwise NIL."
  (when (and (consp form) (symbolp (car form)) (car form))
    (let ((head (symbol-name (car form))))
      (cl:cond
        ((and (string= head "MAKE-SCRATCH-SOA-VECTOR")
              (consp (cdr form)) (consp (cddr form))
              (symbolp (second form)) (integerp (third form)))
         (let ((as (or (getf (cdddr form) :address-space) :local)))
           (values (second form) (third form) as)))
        ((and (string= head "%SOA-OVER-SCRATCH")
              (= (length form) 5)
              (symbolp (second form)) (keywordp (third form)) (integerp (fourth form)))
         (values (second form) (fourth form) (third form)))
        (t nil)))))

;; src/autodiff.lisp
(defun %223-scratch-soa-uses-ok-p (tile struct binding body)
  "Endeavour 223: T when every occurrence of TILE in BODY, apart from its BINDING (by identity), is
   an INDEXED member access (m~ TILE i ..) -- read or set! place -- with m a member of STRUCT.  A
   member view (m~ TILE), a property, an argument or a bare use makes it NIL."
  (labels ((member-access-p (x)
             (and (consp x) (consp (cdr x)) (eq (second x) tile) (consp (cddr x))
                  (symbolp (car x)) (car x)
                  (let ((aname (symbol-name (car x))))
                    (and (> (length aname) 1)
                         (cl:char= (cl:char aname (1- (length aname))) #\~)
                         (%soa-find-member struct (make-symbol (subseq aname 0 (1- (length aname)))))))))
           (ok (x)
             (cl:cond
               ((eq x tile) nil)
               ((atom x) t)
               ((eq x binding) t)
               ((member-access-p x) (every #'ok (cddr x)))
               (t (loop for y on x
                        always (and (ok (car y))
                                    (or (listp (cdr y)) (not (eq (cdr y) tile)))))))))
    (ok body)))

;; src/autodiff.lisp
(defun %223-rewrite-scratch-soa (form tiles)
  "Endeavour 223: FORM with each scratch soa-vector in TILES split per member.  TILES is a list of
   (BINDING TILE STRUCT N AS MEMBER-SYMS), MEMBER-SYMS an alist member-name-string -> new symbol.
   The binding becomes one (SYM (make-scratch-vector TYPE N :address-space AS)) per member, in
   place; (m~ TILE i ..) becomes (~ SYM_m i ..)."
  (cl:cond
    ((atom form) form)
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

;; src/autodiff.lisp
(defun %223-canonicalize-scratch-soa-vectors (body)
  "Endeavour 223: the backward pass's BODY with every scratch soa-vector split into one scratch
   VECTOR per member -- the shortcut of reusing an existing derivative:
       (let ((tile (make-scratch-soa-vector S 4)) ..) .. (set! (x~ tile i) a) .. (w~ tile j) ..)
    -> (let ((tile__X (make-scratch-vector float 4)) (tile__W (make-scratch-vector float 4)) ..)
         .. (set! (~ tile__X i) a) .. (~ tile__W j) ..)
   Scratch is private to the kernel, so the backward kernel may lay it out as it likes; the
   scratch-vector A|D (BUG 032's consume/reset, BUG 041's adjoint zeroing, the barriers) then
   applies unchanged, cross-thread reads included (223/08 is that baseline, on metal).
   Conservative, otherwise a no-op: TILE is the car of exactly one cons (its LET binding), never
   set!, used ONLY as (m~ TILE i ..); no new name already occurs in BODY."
  (let ((tiles nil))
    (labels ((walk (x)
               (when (consp x)
                 (when (and (symbolp (car x)) (car x) (string= (symbol-name (car x)) "LET")
                            (consp (cdr x)) (listp (cadr x)))
                   (dolist (b (cadr x))
                     (when (and (consp b) (consp (cdr b)) (null (cddr b)) (symbolp (first b)) (first b))
                       (multiple-value-bind (struct n as) (%223-scratch-soa-ctor-parts (second b))
                         (when struct
                           (push (list b (first b) struct n as) tiles))))))
                 (loop for y on x do (walk (car y))))))
      (walk body))
    (let ((accepted nil))
      (dolist (c (nreverse tiles))
        (destructuring-bind (binding tile struct n as) c
          (let* ((def (find-struct-definition-by-name struct))
                 (members (and def (%soa-runtime-members def)))
                 (pkg (symbol-package tile))
                 (member-syms (loop for m in members
                                    collect (cons (symbol-name (first m))
                                                  (intern (format nil "~A__~A" (symbol-name tile)
                                                                  (symbol-name (first m)))
                                                          pkg)))))
            (cl:cond
              ((null members)
               (log:debug "223: scratch soa ~s: struct ~s has no members found -- not rewritten" tile struct))
              ((/= 1 (%223-count-car tile body))
               (log:debug "223: scratch soa ~s: bound or used as a car more than once -- not rewritten" tile))
              ((%223-set!-target-p tile body)
               (log:debug "223: scratch soa ~s: set! -- not rewritten" tile))
              ((some (lambda (ms) (%223-tree-mentions-p (cdr ms) body)) member-syms)
               (log:debug "223: scratch soa ~s: a per-member name already occurs -- not rewritten" tile))
              ((not (%223-scratch-soa-uses-ok-p tile struct binding body))
               (log:debug "223: scratch soa ~s: used other than as (m~~ ~s i) -- not rewritten" tile tile))
              (t
               (log:debug "223: scratch soa ~s (~s x ~d, ~s) -> per-member scratch vectors ~s"
                          tile struct n as (mapcar #'cdr member-syms))
               (push (list binding tile struct n as member-syms) accepted))))))
      (if accepted
          (mapcar (lambda (f) (%223-rewrite-scratch-soa f accepted)) body)
          body))))

;; src/autodiff.lisp
(defun %223-tree-mentions-p (sym form)
  "Endeavour 223: T when SYM occurs anywhere in FORM."
  (cl:cond
    ((eq form sym) t)
    ((consp form) (loop for y on form
                        thereis (or (%223-tree-mentions-p sym (car y))
                                    (and (atom (cdr y)) (eq (cdr y) sym)))))
    (t nil)))

;; src/macros.lisp
(defun %generate-backward-kernel-ast (name params signature-types raw-body)
  "Generates the def-kernel-exact AST for the backward (gradient) pass.
   Endeavor 103 Phase A: dyn-binds *record-param-field-adjs* so record-at-
   boundary accessor calls route adj into the SROA'd field's adj sym.
   Endeavor 107: pre-expands stride macros (tensor-stride / grid-stride /
   loop-vector-stride) in the kernel body so AD walks the expansion.
   Endeavor 145 P1: the forward primal replay now collects MULTI-VALUE bindings
   too (via %collect-forward-primal-bindings), so `(M N (outer-dimensions A B))`
   is bound in the backward body instead of dangling as \"Unknown variable M\".
   Endeavour 223: soa member views are canonicalized to member reads/writes before ANF, and
   get-struct copies of a soa-vector input to member reads, and a scratch soa-vector to one
   scratch vector per member."
  (multiple-value-bind (inputs input-types outputs output-types)
      (%split-kernel-inputs-outputs params signature-types)
    (let* ((pkg (symbol-package name))
           (bwd-name (intern (format nil "~a_GRAD" (symbol-name name)) pkg)))
      (multiple-value-bind (flat-inputs flat-input-types record-reassembly-bindings
                                        rec-grad-out-params rec-grad-out-types
                                        record-subs-ht record-type-ht grad-cell-syms
                                        struct-shadow-info)
          (%expand-record-kernel-inputs inputs input-types pkg)
        (let* ((expanded-body
                 ;; Endeavour 223: (~ ws i), ws a soa member VIEW, back to (m~ sv i) -- see
                 ;; %223-canonicalize-soa-member-views.  Needs the OUTPUTS too (views of a soa &out).
                 ;; Endeavour 223: get-struct copies of a soa INPUT -> member reads (inputs only:
                 ;; a copy of an input can never go stale), then member views (inputs and outputs).
                 (%223-canonicalize-soa-member-views
                  (%223-canonicalize-soa-get-struct
                   (%223-canonicalize-scratch-soa-vectors
                    (%bkg-prepare-body raw-body record-subs-ht record-type-ht inputs input-types))
                   inputs input-types)
                  (append inputs outputs) (append input-types output-types))))
          (multiple-value-bind (bwd-params bwd-types diff-flat-inputs diff-flat-input-types)
              (%compute-backward-kernel-params flat-inputs flat-input-types outputs output-types
                                               record-subs-ht rec-grad-out-params rec-grad-out-types pkg inputs)
            (%bkg-refuse-if-nothing-differentiable name flat-inputs flat-input-types
                                                   diff-flat-inputs struct-shadow-info)
            (multiple-value-bind (exploded-params exploded-types bwd-cell-reassembly-bindings)
                (%explode-kernel-args bwd-params bwd-types)
              (let* ((augmented-diff-flat-inputs
                      (append diff-flat-inputs
                        (mapcar #'first struct-shadow-info)))
                     (augmented-diff-flat-input-types
                      (append diff-flat-input-types
                        (loop for entry in struct-shadow-info
                              for p = (first entry)
                              collect (nth (position p flat-inputs :test #'eq)
                                           flat-input-types)))))
                (if (and (null augmented-diff-flat-inputs)
                         (null struct-shadow-info))
                    (%bkg-kernel-form bwd-name bwd-params bwd-types exploded-params exploded-types
                                      nil)
                    ;; Endeavor 146 Gap 3: lower with-warp-specialization BEFORE anf-transform.
                    ;; anf-transform knows a fixed set of control forms (IF, DOTIMES,
                    ;; WITH-PRECISION ...) whose bodies it must NOT hoist.  with-warp-
                    ;; specialization is not among them, so its role bodies were lifted out
                    ;; into the flat statement sequence and the warp gating VANISHED:
                    ;;     (%ANF-T-6  (SET! (~ C W L) %ANF-T-5))   ; producer body, unconditional
                    ;;     (%ANF-T-7  (:PRODUCER %ANF-T-6))
                    ;;     (WITH-WARP-SPECIALIZATION %ANF-T-3 %ANF-T-7 %ANF-T-11)
                    ;; A backward built from that would run BOTH role bodies in every warp.
                    ;; The reported symptom was only "Function CONSUMER is not differentiable";
                    ;; the damage underneath it was worse and silent.
                    ;;
                    ;; Lowering here — with the ANALYZER's own %lower-warp-specialization —
                    ;; hands anf-transform an ordinary let/if it already treats as control flow,
                    ;; so nothing downstream needs to know the construct exists.  This is the AD
                    ;; path only; the forward still analyses the original form.
                    (let* ((anf-body (mapcar #'anf-transform
                                             (%ad-canonicalize-warp-specialization expanded-body)))
                           (versioned (multiple-value-list
                                       ;; BUG 100: version in-place scalar writes
                                       (%ad-version-in-place-writes (flatten-anf-body anf-body))))
                           (flat-anf (first versioned))
                           (replay-statements (second versioned))
                           ;; 145 P1: was an inline 2-element-only LOOP here.
                           ;; BUG 037: staged-tile primal reads resolve to their global source.
                           (forward-bindings
                            (let ((*ad-tile-src-map* (%mma-ad-tile-source-map flat-anf)))
                              (%ad-rewrite-primal-bindings
                               (%collect-forward-primal-bindings flat-anf anf-body))))
                           (struct-shadow-ht (%bkg-struct-shadow-table struct-shadow-info flat-anf))
                           (kernel-record-param-field-adjs-ht
                            (%bkg-record-param-field-adjs-table record-subs-ht pkg))
                           (raw-backward-walk
                            (let ((*struct-kernel-param-shadows* struct-shadow-ht)
                                  (*record-param-field-adjs* kernel-record-param-field-adjs-ht))
                              (generate-backward-walk flat-anf
                                                      augmented-diff-flat-inputs outputs
                                                      augmented-diff-flat-input-types output-types
                                                      :kernel-pkg pkg)))
                           (backward-walk
                            (%bkg-fix-up-walk raw-backward-walk grad-cell-syms struct-shadow-info))
                           (all-reassembly (append bwd-cell-reassembly-bindings record-reassembly-bindings)))
                      (%bkg-kernel-form bwd-name bwd-params bwd-types exploded-params exploded-types
                                        `((let (,@all-reassembly)
                                            ,(%ad-assemble-primal-replay forward-bindings replay-statements
                                                                         backward-walk))))))))))))))

;;; ===================================================================
;;; BUG 189 (found in endeavour 223): a sub-function whose _GRAD companion types
;;; a seed or a returned delta differently from the caller's adjoint chain.
;;; An integer RETURN (ulong -> DOUBLE T_GRAD) or an active integer PARAM
;;; (ulong -> DOUBLE delta) met a FLOAT-chain caller: overload mismatch on the
;;; seed, "Expected FLOAT but inferred DOUBLE" on the delta accumulation; and a
;;; FLOAT T_GRAD met a DOUBLE-chain caller: overload mismatch.
;;; Fix: %emit-sub-fn-backward converts at the call boundary, reading the types
;;; from the companion's OWN signatures in *function-table* -- each seed to the
;;; T_GRAD<i> type, and a DOUBLE delta to FLOAT where the caller's adjoint is
;;; FLOAT.  (A FLOAT delta into a DOUBLE adjoint already widens implicitly.)
;;; The registry (*differentiable-functions*) is keyed by NAME, so it cannot say
;;; which overload is called (001/03: int and long ADD-TWO); a position whose
;;; type differs across the companion's overloads converts nothing, as before.
;;; ===================================================================

;; src/autodiff.lisp
(defun %189-scalar-adj-kind (type-spec)
  "BUG 189: :DOUBLE or :FLOAT when TYPE-SPEC is the scalar adjoint type double / float (any
   package -- crisp.compiler shadows both names), else NIL (a struct, tensor, or unknown type,
   which the boundary conversion leaves alone)."
  (when (and type-spec (symbolp type-spec))
    (cl:cond
      ((string-equal (symbol-name type-spec) "DOUBLE") :double)
      ((string-equal (symbol-name type-spec) "FLOAT") :float)
      (t nil))))

;; src/autodiff.lisp
(defun %189-agreed-kind (kinds)
  "BUG 189: the one scalar adjoint kind shared by every element of KINDS (one per companion
   overload), or NIL when KINDS is empty, has a NIL, or disagrees."
  (and kinds
       (car kinds)
       (every (lambda (k) (eq k (car kinds))) (cdr kinds))
       (car kinds)))

;; src/autodiff.lisp
(defun %189-companion-boundary-kinds (bkwd-fn n-seeds n-deltas)
  "BUG 189: the companion BKWD-FN's boundary types, read from its compiled signatures in
   *function-table*.  Returns (values SEED-KINDS DELTA-KINDS): for seed i the kind
   (%189-scalar-adj-kind) of its T_GRAD<i> parameter, for delta j that of its j-th return type
   -- each :DOUBLE / :FLOAT when every overload of BKWD-FN agrees, else NIL (convert nothing).
   An unregistered companion gives all NILs."
  (let ((sigs (and bkwd-fn (gethash bkwd-fn *function-table*))))
    (flet ((seed-kind (sig i)
             (let* ((want (format nil "T_GRAD~A" i))
                    (pd (find-if (lambda (p)
                                   (let ((nm (parameter-def-name p)))
                                     (and (symbolp nm) (string-equal (symbol-name nm) want))))
                                 (function-signature-parameters sig))))
               (and pd (%189-scalar-adj-kind (parameter-def-type pd)))))
           (delta-kind (sig j)
             (%189-scalar-adj-kind (nth j (function-signature-return-types sig)))))
      (values
       (loop for i from 0 below n-seeds
             collect (and sigs (%189-agreed-kind (mapcar (lambda (s) (seed-kind s i)) sigs))))
       (loop for j from 0 below n-deltas
             collect (and sigs (%189-agreed-kind (mapcar (lambda (s) (delta-kind s j)) sigs))))))))

;; src/autodiff.lisp
(defun %189-caller-adj-double-p (arg)
  "BUG 189: T when the CALLER's adjoint of ARG is DOUBLE.  The kernel walk zeroes a kernel INPUT's
   adjoint at (or (%ad-promotes-to-double-p in-type) any-output-double) and every other adjoint at
   the chain type (%gbw-assemble-backward), and the sub-function walk zeroes all of them at its
   chain type.  So: the chain type (*ad-any-output-double*), or a kernel input param (from
   *195-ad-param-types*, bound by generate-backward-walk) whose own adjoint promotes to double."
  (let ((param (and (symbolp arg) (assoc arg *195-ad-param-types*))))
    (and (or *ad-any-output-double*
             (and param (%ad-promotes-to-double-p (cdr param))))
         t)))

;; src/autodiff.lisp
(defun %189-seed-at-companion-kind (form kind)
  "BUG 189: the caller's seed FORM (an adjoint at the caller's chain type) as the companion's
   T_GRAD of KIND: (to-double FORM) for :DOUBLE under a FLOAT chain (an integer / double return),
   (to-float FORM) for :FLOAT under a DOUBLE chain, else FORM (incl. KIND NIL: unknown)."
  (cl:cond
    ((and (eq kind :double) (not *ad-any-output-double*))
     (log:debug "BUG 189: seed ~s widened to the companion's DOUBLE T_GRAD" form)
     `(to-double ,form))
    ((and (eq kind :float) *ad-any-output-double*)
     (log:debug "BUG 189: seed ~s narrowed to the companion's FLOAT T_GRAD" form)
     `(to-float ,form))
    (t form)))

;; src/autodiff.lisp
(defun %189-delta-at-caller-type (delta kind arg)
  "BUG 189: the returned DELTA (of KIND per the companion's signatures) as it is accumulated into
   ARG's caller-side adjoint: (to-float DELTA) when KIND is :DOUBLE and that adjoint is FLOAT
   (set! does not narrow a (+ float double)), else DELTA."
  (cl:cond
    ((and (eq kind :double) (not (%189-caller-adj-double-p arg)))
     (log:debug "BUG 189: DOUBLE delta ~s for ~s narrowed to the caller's FLOAT adjoint" delta arg)
     `(to-float ,delta))
    (t delta)))

;; src/autodiff.lisp
(defun %emit-sub-fn-backward (fn args bkwd-fn t-adj-forms n-fp pkg emit-fn local-adj-fn &optional (sym-prefix "BW"))
  "Emits the call to BKWD-FN and routes returned deltas / passed-through
   &out grad-tensors per the AD convention.

   - Scalar arg: one delta from multi-value return → accumulated into
     (local-adj arg).
   - Record/struct arg (looked up via *record-param-field-adjs*): N deltas
     in declaration order → accumulated into each per-field synth adj.
   - Tensor arg (identified via fn's :tensor-param-indices registry slot):
     pairs with an &out arg in the call.  The kernel's corresponding
     `<arg>_GRAD` is passed; the chain rule's atomic-add happens inside
     the sub-fn body.  No scalar delta to accumulate.

   BUG 189: the call boundary converts between the caller's adjoint chain and
   the companion's types, read from BKWD-FN's signatures
   (%189-companion-boundary-kinds): each seed is passed at its T_GRAD type
   (%189-seed-at-companion-kind) and a DOUBLE delta is narrowed into a FLOAT
   caller adjoint (%189-delta-at-caller-type).  A position the companion's
   overloads disagree on converts nothing, as before.

   The call is emitted whenever there's any accumulation OR any tensor
   arg (the tensor case writes via &out, not via accumulation, but the
   call itself still needs to happen)."
  (multiple-value-bind (seed-kinds delta-kinds)
      (%189-companion-boundary-kinds bkwd-fn (length t-adj-forms) n-fp)
   (let* ((info (and fn (gethash fn *differentiable-functions*)))
          (tensor-indices (and info (getf info :tensor-param-indices)))
          (has-tensor-args (consp tensor-indices))
          (t-adj-forms (loop for form in t-adj-forms
                             for kind in seed-kinds
                             collect (%189-seed-at-companion-kind form kind)))
          (deltas (loop for i from 0 below n-fp
                        collect (intern (format nil "%~A_D~a" sym-prefix i) pkg)))
          (accum-forms nil)
          (delta-idx 0))
     (log:debug "BUG 189: ~a backward call ~a: seed-kinds=~s delta-kinds=~s chain-double=~a"
                fn bkwd-fn seed-kinds delta-kinds *ad-any-output-double*)
     (dolist (arg args)
       (cond
        ;; Record arg with per-field adjs: distribute the next N deltas
        ;; across the arg's fields in declaration order (alist iteration).
        ((and (symbolp arg)
              *record-param-field-adjs*
              (gethash arg *record-param-field-adjs*))
          (let ((field-alist (gethash arg *record-param-field-adjs*)))
            (loop for (field-name-str . field-adj-sym) in field-alist
                    when (< delta-idx n-fp)
                  do (push `(set! ,field-adj-sym
                                  (+ ,field-adj-sym ,(nth delta-idx deltas)))
                           accum-forms)
                    (incf delta-idx))))
        ;; Scalar symbol arg: single delta accumulation, converted to the
        ;; caller's adjoint type at the boundary (BUG 189).
        ((symbolp arg)
          (when (< delta-idx n-fp)
                (push `(set! ,(funcall local-adj-fn arg)
                             (+ ,(funcall local-adj-fn arg)
                                ,(%189-delta-at-caller-type (nth delta-idx deltas)
                                                            (nth delta-idx delta-kinds)
                                                            arg)))
                      accum-forms)
                (incf delta-idx)))
        (t nil)))
     (setf accum-forms (nreverse accum-forms))
     (cond
      ;; Tensor-arg case: emit the call with grad-tensors appended.
      ;; The grad-tensor for each tensor arg is the kernel-side `<arg>_GRAD`
      ;; symbol (convention used at the kernel level for grad-out cells).
      ;; `&out` appears in the signature, not the call form.
      (has-tensor-args
        (let* ((grad-args
                (loop for i in tensor-indices
                      for arg = (nth i args)
                        when (symbolp arg)
                      collect (intern (format nil "~A_GRAD" (symbol-name arg))
                                      (symbol-package arg))))
               (call-form `(,bkwd-fn ,@args ,@t-adj-forms ,@grad-args)))
          (cond
           ;; Has scalar deltas too: multi-value bind, then accumulate, plus call.
           ((or accum-forms (> n-fp 0))
             (funcall emit-fn
               `(let (,@(mapcar (lambda (d) `(,d ,(%ad-zero *ad-any-output-double*))) deltas))
                  (let (,(append deltas (list call-form)))
                    ,@accum-forms))))
           ;; Tensor-only: just emit the call as a statement.
           (t (funcall emit-fn call-form)))))
      ;; No tensors, has scalar accumulations: existing multi-value-bind path.
      (accum-forms
        (funcall emit-fn
          `(let (,@(mapcar (lambda (d) `(,d ,(%ad-zero *ad-any-output-double*))) deltas))
             (let (,(append deltas (list `(,bkwd-fn ,@args ,@t-adj-forms))))
               ,@accum-forms))))
      (t nil)))))

;;; ===================================================================
;;; BUG 187 (found in endeavour 223): a kernel parameter named <P>_GRAD, P another
;;; parameter, IS the generated gradient name of P in the backward kernel (Crisp
;;; symbols are case-insensitive): the later binding wins, so the primal read and
;;; P's gradient silently share a buffer.  Refused under --differentiate, naming both;
;;; renaming the generated names instead would change the backward ABI every hoist /
;;; VERIFY-AUTODIFF caller relies on.  Error spec: 223/errors/01.
;;; ===================================================================

;; src/autodiff.lisp
(defun %187-refuse-grad-name-collisions (kernel-name param-names)
  "BUG 187: signals an error when one of PARAM-NAMES (a kernel's inputs and outputs) is spelled
   <P>_GRAD, case-insensitively, for another of them P -- the name the backward kernel gives P's
   gradient.  Otherwise returns NIL."
  (let ((names (remove-if-not (lambda (p) (and p (symbolp p) (not (keywordp p))
                                               (not (string-equal (symbol-name p) "&OUT"))))
                              param-names)))
    (dolist (p names)
      (let* ((grad-name (format nil "~A_GRAD" (symbol-name p)))
             (clash (find grad-name names :key #'symbol-name :test #'string-equal)))
        (when clash
          (log:debug "BUG 187: ~a param ~a collides with the gradient name of ~a" kernel-name clash p)
          (error "Cannot differentiate kernel ~(~A~): its parameter ~(~A~) has the name the backward kernel gives the gradient of parameter ~(~A~) (Crisp names are case-insensitive, so they would be one variable and the gradient would be silently wrong).  Rename ~(~A~)."
                 kernel-name clash p clash))))
    nil))


;;; ===================================================================
;;; Endeavour 223: (loop-soa-stride sv (i) ...) under --differentiate.
;;; The forward analyzer (analyze-loop-soa-stride-expression, src/analysis/control.lisp)
;;; rewrites it to (loop-vector-stride (m1~ sv) (i) ...), m1 the struct's first runtime
;;; member.  The backward walk is syntactic and never saw that rewrite: SET! inside the
;;; body was "not differentiable".  The backward body gets the SAME rewrite (substitution,
;;; not a second lowering), before %bkg-prepare-body, which macroexpands loop-vector-stride.  Twin: 223/12.
;;; ===================================================================

;; src/autodiff.lisp
(defun %223-loop-soa-stride-form-p (form)
  "Endeavour 223: T when FORM is (loop-soa-stride SV (VAR) BODY...) with a symbol SV."
  (and (consp form) (symbolp (car form))
       (string-equal (symbol-name (car form)) "LOOP-SOA-STRIDE")
       (consp (cdr form)) (symbolp (second form))
       (consp (cddr form)) (listp (third form))))

;; src/autodiff.lisp
(defun %223-canonicalize-loop-soa-stride (body params types)
  "Endeavour 223: BODY with every (loop-soa-stride SV (VAR) BODY...) whose SV is one of PARAMS of
   a soa-vector type in TYPES rewritten to (loop-vector-stride (M1~ SV) (VAR) BODY...), M1 the
   first runtime member of SV's struct -- the rewrite analyze-loop-soa-stride-expression does for
   the forward.  Any other loop-soa-stride is left alone (and fails as before)."
  (labels ((first-member-accessor (sv)
             (let* ((pos   (position sv params))
                    (parts (and pos (%soa-vector-parts (nth pos types))))
                    (sdef  (and parts (find-struct-definition-by-name (first parts))))
                    (m1    (and sdef (first (%soa-runtime-members sdef)))))
               (and m1 (%soa-accessor-symbol (first m1)))))
           (walk (form)
             (cl:cond
               ((atom form) form)
               ((%223-loop-soa-stride-form-p form)
                (let ((acc (first-member-accessor (second form))))
                  (cl:cond
                    (acc
                     (log:debug "223: backward loop-soa-stride over ~s => loop-vector-stride over (~s ~s)"
                                (second form) acc (second form))
                     `(,(intern "LOOP-VECTOR-STRIDE" (symbol-package (car form)))
                       (,acc ,(second form))
                       ,(third form)
                       ,@(mapcar #'walk (cdddr form))))
                    (t
                     (log:debug "223: loop-soa-stride over ~s left alone (not a soa-vector param)" (second form))
                     (cons (car form) (mapcar #'walk (cdr form)))))))
               ;; a proper list: walk every element; a dotted one is left as is
               ((null (cdr (last form))) (mapcar #'walk form))
               (t form))))
    (walk body)))

;; src/macros.lisp
;; (223 loop-soa-stride: whole-function copy of the live overlay version; the ONLY change is the
;;  %223-canonicalize-loop-soa-stride stage on RAW-BODY, before %bkg-prepare-body macroexpands it,
;;  and the BUG 187 check %187-refuse-grad-name-collisions.)
(defun %generate-backward-kernel-ast (name params signature-types raw-body)
  "Generates the def-kernel-exact AST for the backward (gradient) pass.
   Endeavor 103 Phase A: dyn-binds *record-param-field-adjs* so record-at-
   boundary accessor calls route adj into the SROA'd field's adj sym.
   Endeavor 107: pre-expands stride macros (tensor-stride / grid-stride /
   loop-vector-stride) in the kernel body so AD walks the expansion.
   Endeavor 145 P1: the forward primal replay now collects MULTI-VALUE bindings
   too (via %collect-forward-primal-bindings), so `(M N (outer-dimensions A B))`
   is bound in the backward body instead of dangling as \"Unknown variable M\".
   Endeavour 223: soa member views are canonicalized to member reads/writes before ANF, and
   get-struct copies of a soa-vector input to member reads, and a scratch soa-vector to one
   scratch vector per member."
  (multiple-value-bind (inputs input-types outputs output-types)
      (%split-kernel-inputs-outputs params signature-types)
    ;; BUG 187: a <P>_GRAD parameter would BE the generated gradient name of P.
    (%187-refuse-grad-name-collisions name (append inputs outputs))
    (let* ((pkg (symbol-package name))
           (bwd-name (intern (format nil "~a_GRAD" (symbol-name name)) pkg)))
      (multiple-value-bind (flat-inputs flat-input-types record-reassembly-bindings
                                        rec-grad-out-params rec-grad-out-types
                                        record-subs-ht record-type-ht grad-cell-syms
                                        struct-shadow-info)
          (%expand-record-kernel-inputs inputs input-types pkg)
        (let* ((expanded-body
                 ;; Endeavour 223: (~ ws i), ws a soa member VIEW, back to (m~ sv i) -- see
                 ;; %223-canonicalize-soa-member-views.  Needs the OUTPUTS too (views of a soa &out).
                 ;; Endeavour 223: get-struct copies of a soa INPUT -> member reads (inputs only:
                 ;; a copy of an input can never go stale), then member views (inputs and outputs).
                 (%223-canonicalize-soa-member-views
                  (%223-canonicalize-soa-get-struct
                   (%223-canonicalize-scratch-soa-vectors
                    (%bkg-prepare-body (%223-canonicalize-loop-soa-stride
                                       raw-body (append inputs outputs) (append input-types output-types))
                                      record-subs-ht record-type-ht inputs input-types))
                   inputs input-types)
                  (append inputs outputs) (append input-types output-types))))
          (multiple-value-bind (bwd-params bwd-types diff-flat-inputs diff-flat-input-types)
              (%compute-backward-kernel-params flat-inputs flat-input-types outputs output-types
                                               record-subs-ht rec-grad-out-params rec-grad-out-types pkg inputs)
            (%bkg-refuse-if-nothing-differentiable name flat-inputs flat-input-types
                                                   diff-flat-inputs struct-shadow-info)
            (multiple-value-bind (exploded-params exploded-types bwd-cell-reassembly-bindings)
                (%explode-kernel-args bwd-params bwd-types)
              (let* ((augmented-diff-flat-inputs
                      (append diff-flat-inputs
                        (mapcar #'first struct-shadow-info)))
                     (augmented-diff-flat-input-types
                      (append diff-flat-input-types
                        (loop for entry in struct-shadow-info
                              for p = (first entry)
                              collect (nth (position p flat-inputs :test #'eq)
                                           flat-input-types)))))
                (if (and (null augmented-diff-flat-inputs)
                         (null struct-shadow-info))
                    (%bkg-kernel-form bwd-name bwd-params bwd-types exploded-params exploded-types
                                      nil)
                    ;; Endeavor 146 Gap 3: lower with-warp-specialization BEFORE anf-transform.
                    ;; anf-transform knows a fixed set of control forms (IF, DOTIMES,
                    ;; WITH-PRECISION ...) whose bodies it must NOT hoist.  with-warp-
                    ;; specialization is not among them, so its role bodies were lifted out
                    ;; into the flat statement sequence and the warp gating VANISHED:
                    ;;     (%ANF-T-6  (SET! (~ C W L) %ANF-T-5))   ; producer body, unconditional
                    ;;     (%ANF-T-7  (:PRODUCER %ANF-T-6))
                    ;;     (WITH-WARP-SPECIALIZATION %ANF-T-3 %ANF-T-7 %ANF-T-11)
                    ;; A backward built from that would run BOTH role bodies in every warp.
                    ;; The reported symptom was only "Function CONSUMER is not differentiable";
                    ;; the damage underneath it was worse and silent.
                    ;;
                    ;; Lowering here — with the ANALYZER's own %lower-warp-specialization —
                    ;; hands anf-transform an ordinary let/if it already treats as control flow,
                    ;; so nothing downstream needs to know the construct exists.  This is the AD
                    ;; path only; the forward still analyses the original form.
                    (let* ((anf-body (mapcar #'anf-transform
                                             (%ad-canonicalize-warp-specialization expanded-body)))
                           (versioned (multiple-value-list
                                       ;; BUG 100: version in-place scalar writes
                                       (%ad-version-in-place-writes (flatten-anf-body anf-body))))
                           (flat-anf (first versioned))
                           (replay-statements (second versioned))
                           ;; 145 P1: was an inline 2-element-only LOOP here.
                           ;; BUG 037: staged-tile primal reads resolve to their global source.
                           (forward-bindings
                            (let ((*ad-tile-src-map* (%mma-ad-tile-source-map flat-anf)))
                              (%ad-rewrite-primal-bindings
                               (%collect-forward-primal-bindings flat-anf anf-body))))
                           (struct-shadow-ht (%bkg-struct-shadow-table struct-shadow-info flat-anf))
                           (kernel-record-param-field-adjs-ht
                            (%bkg-record-param-field-adjs-table record-subs-ht pkg))
                           (raw-backward-walk
                            (let ((*struct-kernel-param-shadows* struct-shadow-ht)
                                  (*record-param-field-adjs* kernel-record-param-field-adjs-ht))
                              (generate-backward-walk flat-anf
                                                      augmented-diff-flat-inputs outputs
                                                      augmented-diff-flat-input-types output-types
                                                      :kernel-pkg pkg)))
                           (backward-walk
                            (%bkg-fix-up-walk raw-backward-walk grad-cell-syms struct-shadow-info))
                           (all-reassembly (append bwd-cell-reassembly-bindings record-reassembly-bindings)))
                      (%bkg-kernel-form bwd-name bwd-params bwd-types exploded-params exploded-types
                                        `((let (,@all-reassembly)
                                            ,(%ad-assemble-primal-replay forward-bindings replay-statements
                                                                         backward-walk))))))))))))))

;;; ===================================================================
;;; Endeavour 223: atomic-add! / atomic-sub! on a soa-vector MEMBER place.
;;; (atomic-add! (v~ OUT i..) x) with OUT a soa &out: %175-atomic-place-parts only knows
;;; (~ T i..), so the VJP DECLINED and nothing else handled the statement -- the gradient
;;; was silently ZERO (223/13 on L0: analytical 0.0, FD 2.0).  The linear rule is the
;;; same as for (~ OUT i..), read through the member accessor of the gradient soa-vector:
;;;     x_adj +/-= (v~ OUT_GRAD i..)
;;; An INPUT soa place is refused, as (set! (m~ IN ..) ..) is (gap 2b).  Twin: 223/13.
;;; ===================================================================

;; src/autodiff.lisp
(defun %175-vjp-atomic-linear (form ctx sign op-name)
  "Backward rule for an atomic that is LINEAR in its value argument.
   SIGN is +1 for add!, -1 for sub!.
   Endeavour 223: a soa-vector member place (m~ SV i..) (%223-soa-member-place-parts) is handled
   too: SV an output gives x_adj +/-= (m~ SV_GRAD i..); SV an input is refused."
  (let ((place (second form))
        (val   (third form)))
    (multiple-value-bind (sv-target acc sv-indices)
        (and (symbolp val) (%223-soa-member-place-parts place))
      (when sv-target
        (let ((inputs    (getf ctx :inputs))
              (outputs   (getf ctx :outputs))
              (local-adj (getf ctx :local-adj)))
          (when (member sv-target inputs)
            (error "Cannot differentiate: kernel mutates input parameter ~A via (~A (~(~A~) ~A ...) ...). Only output parameters may be written."
                   sv-target op-name acc sv-target))
          (return-from %175-vjp-atomic-linear
            (cl:cond
              ((member sv-target outputs)
               (let* ((tgt-grad (intern (format nil "~A_GRAD" (symbol-name sv-target))
                                        (symbol-package sv-target)))
                      (vadj (funcall local-adj val))
                      (contrib `(,acc ,tgt-grad ,@sv-indices)))
                 (log:debug "223 VJP ~a on soa member: ~a ~a= ~a" op-name vadj (if (plusp sign) "+" "-") contrib)
                 `(set! ,vadj ,(if (plusp sign)
                                   `(+ ,vadj ,contrib)
                                   `(- ,vadj ,contrib)))))
              (t
               (log:debug "223 VJP ~a: soa member place on ~s, neither input nor output -- declined"
                          op-name sv-target)
               nil))))))
    (multiple-value-bind (target indices) (%175-atomic-place-parts place)
      (cond
        ;; Not a place we understand, or a non-symbol value: decline rather than guess, and let
        ;; the walk's own clauses report it.
        ((or (null target) (not (symbolp val))) nil)
        (t
         (let* ((inputs    (getf ctx :inputs))
                (outputs   (getf ctx :outputs))
                (local-adj (getf ctx :local-adj))
                (pkg       (getf ctx :kernel-pkg)))
           (when (member target inputs)
             (error "Cannot differentiate: kernel mutates input parameter ~A via (~A (~~ ~A) ...). Only output parameters may be written."
                    target op-name target))
           (let* ((tgt-adj (if (member target outputs)
                               (intern (format nil "~A_GRAD" (symbol-name target))
                                       (symbol-package target))
                               (%tlc-bwd-adj-name target inputs outputs local-adj pkg)))
                  (vadj (funcall local-adj val))
                  (contrib `(~ ,tgt-adj ,@indices)))
             (log:debug "175 VJP ~a: ~a ~a= ~a" op-name vadj (if (plusp sign) "+" "-") contrib)
             ;; NO zeroing of the destination adjoint -- see the section header.
             `(set! ,vadj ,(if (plusp sign)
                               `(+ ,vadj ,contrib)
                               `(- ,vadj ,contrib))))))))))


;;; ===================================================================
;;; Endeavour 223 -- BUG 191: a 16-bit float struct member gets a FLOAT shadow member.
;;;
;;; The shadow struct S_ADJ (101) kept a half / bfloat16 member's type, so:
;;;   - a soa-vector of S: the gradient view's member array is 2-byte strided, but the backward
;;;     scatters an f32 atomic into it (4 bytes written per 2-byte slot -- memory corruption, and
;;;     BMG cannot load a half atomicrmw fadd anyway);
;;;   - a plain struct param of S: the backward refused to compile ("Expected HALF but inferred
;;;     FLOAT") because the adjoint is float and the shadow member is half.
;;; Endeavour 163's policy -- 16-bit weights, 32-bit gradients -- now applies to struct members too,
;;; exactly as it does to tensor elements and scratch elements (%crisp-narrow-float-scalar-p).
;;; ===================================================================

;; src/autodiff.lisp
(defun %adj-type-for-field (forward-type &optional struct-name-set)
  "Returns the adjoint type for a forward struct field's TYPE, per
   the 101 promotion rules.

   - half / bfloat16      -> float (endeavour 163: 16-bit values, 32-bit gradients; BUG 191)
   - other float scalar   -> same
   - integer scalar       -> float (or double for long/ulong)
   - branded primitive    -> base type, then promote (same rules)
   - nested struct        -> <INNER>_ADJ

   STRUCT-NAME-SET (optional hash table, symbol->T) covers struct types
   that will be defined by upcoming def-struct forms in the same
   compilation unit but haven't been registered in *crisp-types* yet.
   At shadow-injection time (before any macro expansion), this is the
   only way to know which symbols are struct types."
  (let ((result
         (cond
          ((%crisp-narrow-float-scalar-p forward-type) 'float)
          ((%crisp-float-type-p forward-type) forward-type)
          ((%crisp-integer-scalar-type-p forward-type)
            (%integer-scalar-to-float-scalar forward-type))
          ((and (symbolp forward-type)
                (is-brand-type-p forward-type))
            (let* ((brand (is-brand-type-p forward-type))
                   (base (brand-definition-base-type brand)))
              (cond
               ((%crisp-narrow-float-scalar-p base) 'float)
               ((%crisp-float-type-p base) base)
               ((%crisp-integer-scalar-type-p base)
                 (%integer-scalar-to-float-scalar base))
               (t forward-type))))
          ((and (symbolp forward-type)
                (or (let ((info (gethash forward-type *crisp-types*)))
                      (and info (eq (crisp-type-category info) :struct)))
                    (and struct-name-set
                         (gethash forward-type struct-name-set))))
            (intern (format nil "~A_ADJ" (symbol-name forward-type))
                    (symbol-package forward-type)))
          (t forward-type))))
    (log:debug "223/BUG 191: shadow member type ~s -> ~s" forward-type result)
    result))

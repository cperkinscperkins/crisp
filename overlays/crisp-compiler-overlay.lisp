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

;;;; ==========================================================================================
;;;; Endeavour 224 -- a template struct instance (complex float) resolves to its mangled
;;;; instance symbol (COMPLEX_FLOAT) at the struct lookups.  Gaps G1 / G2.
;;;; See tests/spec/224-complex/complex.md.
;;;; ==========================================================================================

;; src/structs.lisp
(defun %224-instance-mangled-string (head params)
  "Endeavour 224: the name mangle-template-struct-name gives the instance HEAD PARAMS, as a
   string -- POINT (FLOAT) -> \"POINT_FLOAT\", nested instances mangled the same way.  Pure: it
   records no BUG 186 tokens and interns nothing."
  (if params
      (format nil "~a_~{~a~^_~}" head
              (mapcar (lambda (p)
                        (if (consp p) (%224-instance-mangled-string (first p) (rest p)) p))
                      params))
      (format nil "~a" head)))

;; src/structs.lisp
(defun %224-struct-instance-symbol (type)
  "Endeavour 224: the registered struct symbol TYPE denotes.  A symbol is returned unchanged.  A
   template instance list (NAME P1 ...), e.g. (complex float), returns its mangled instance
   symbol (COMPLEX_FLOAT) when that instance is registered in *crisp-structs* (by gen- or by
   use), else NIL.  Anything else is NIL.  Pure: unlike mangle-template-struct-name it records
   no BUG 186 tokens and interns nothing, so a lookup cannot change state."
  (cond
    ((and type (symbolp type)) type)
    ((and (consp type) (first type) (symbolp (first type)) (rest type)
          (every (lambda (p) (or (symbolp p) (consp p) (integerp p))) (rest type)))
     (let* ((head (first type))
            (home (symbol-package head))
            (pkg (if (or (null home)
                         (member (package-name home) '("COMMON-LISP" "KEYWORD") :test #'string=))
                     *package*
                     home))
            (str (%224-instance-mangled-string head (rest type)))
            (sym (find-symbol str pkg))
            (hit (cond
                   ((and sym (gethash sym *crisp-structs*)) sym)
                   ;; mangle-template-struct-name interns a CL / KEYWORD head's name in the
                   ;; *package* of THAT moment, so fall back to a by-name scan of the registry.
                   (t (block scan
                        (maphash (lambda (k v)
                                   (declare (ignore v))
                                   (when (and (symbolp k) (string-equal (symbol-name k) str))
                                     (return-from scan k)))
                                 *crisp-structs*)
                        nil)))))
       (log:debug "224: struct instance ~s -> ~a -> ~s" type str hit)
       hit))
    (t nil)))

;; src/structs.lisp
(defun find-struct-definition-by-name (name-or-symbol)
  "Robustly finds a struct definition by symbol or name string, ignoring package.
   Endeavour 224: a template instance list, e.g. (complex float), finds its instance
   (COMPLEX_FLOAT) through %224-struct-instance-symbol; before, any list returned NIL."
  (when (consp name-or-symbol)
    (let ((inst (%224-struct-instance-symbol name-or-symbol)))
      (log:debug "224: find-struct-definition-by-name ~s -> instance ~s" name-or-symbol inst)
      (return-from find-struct-definition-by-name
        (and inst (find-struct-definition-by-name inst)))))
  (let ((def (gethash name-or-symbol *crisp-structs*)))
    (if def
        def
        ;; Fallback: Scan for name match
        (if (or (symbolp name-or-symbol) (stringp name-or-symbol))
            (let ((target-name (string (if (symbolp name-or-symbol) (symbol-name name-or-symbol) name-or-symbol))))
              (maphash (lambda (k v)
                         (when (string-equal (symbol-name k) target-name)
                           (return-from find-struct-definition-by-name v)))
                       *crisp-structs*)
              nil)
            nil))))

;; src/autodiff.lisp
(defun %crisp-struct-type-p (type-spec)
  "Returns T if TYPE-SPEC names a registered def-struct (category :struct).
   Distinct from %crisp-record-type-p (which checks category :record).
   Endeavour 224: a template instance list, e.g. (complex float), is checked as its instance
   (COMPLEX_FLOAT); before, the head COMPLEX -- the template, not a type -- was looked up."
  (let* ((inst (and (consp type-spec) (%224-struct-instance-symbol type-spec)))
         (base (cond (inst inst)
                     ((consp type-spec) (first type-spec))
                     (t type-spec)))
         (info (and (symbolp base) (gethash base *crisp-types*))))
    (when inst (log:debug "224: %crisp-struct-type-p ~s -> instance ~s" type-spec inst))
    (and info (eq (crisp-type-category info) :struct))))

;; src/autodiff.lisp
(defun %223-soa-vector-adjoint-type (type-spec)
  "Endeavour 223 (E1): the adjoint type of a soa-vector -- the SAME view over the 101 shadow
   struct.  (soa-vector S addr align) -> (soa-vector S_ADJ addr align).  S_ADJ promotes int
   members to float (as an integer tensor's gradient is a float tensor), and is minted for every
   def-struct under --differentiate (%inject-shadow-struct-forms).  The view geometry (start,
   length, pitch, stride) is in ELEMENTS, so it carries over unchanged.  Returns NIL when
   TYPE-SPEC is not a soa-vector.
   Endeavour 224: S may be a template instance list, (complex float); its shadow is named from
   the instance symbol, COMPLEX_FLOAT -> COMPLEX_FLOAT_ADJ (%224-struct-instance-symbol)."
  (let ((parts (%soa-vector-parts type-spec)))
    (when parts
      (destructuring-bind (s0 addr aln) parts
        (let* ((s (if (consp s0) (or (%224-struct-instance-symbol s0) s0) s0))
               (adj (progn
                      (unless (symbolp s)
                        (error 'crisp.compiler:crisp-compiler-error
                               :message (format nil "The soa-vector element ~s is not a registered struct instance -- instantiate it first, e.g. (gen-~(~a~) ...)."
                                                s0 (if (consp s0) (first s0) s0))))
                      (intern (format nil "~A_ADJ" (symbol-name s)) (symbol-package s))))
               (result (append (list 'soa-vector adj)
                               (when addr (list :address-space addr))
                               (when aln (list :align aln)))))
          (when (consp s0) (log:debug "224: soa-vector element ~s -> instance ~s" s0 s))
          (log:debug "223: soa-vector adjoint type ~s -> ~s" type-spec result)
          result)))))


;;; ---- Endeavour 224: BUG 193 -- soa-vector member writes for any member name ----

;; src/analysis/structs.lisp
(defun %224-soa-member-set-target (op arg-nodes target-form env context location)
  "Endeavour 224 (BUG 193): when TARGET-FORM is (m~ sv i) -- ARG-NODES its two analyzed
   arguments -- and SV is a soa-vector whose element struct has a member M, analyzes the target in
   :write mode through %222-soa-member-access and returns that node (an aref of the member's
   field view).  Returns NIL for anything else, so set! carries on as before."
  (when (and (symbolp op)
             (= (length arg-nodes) 2)
             (let ((n (symbol-name op)))
               (and (> (length n) 1) (alexandria:ends-with #\~ n))))
    (let ((member-name (intern (string-right-trim "~" (symbol-name op)) (symbol-package op)))
          (obj-type    (semantic-node-type (first arg-nodes))))
      (log:debug "224: set! target ~s, object type ~s" target-form obj-type)
      (let ((*analysis-access-mode* :write))
        (%222-soa-member-access op member-name target-form obj-type
                                env context (append location '(1)))))))

;; src/analysis/structs.lisp
(defun %analyze-set!-call-accessor (target-form value-node env context location)
  "Helper to analyze set! when target is a function call or struct accessor.
   Endeavour 224 (BUG 193): sub-case 2b' -- a soa-vector member write (m~ sv i) for any member
   name, not only those that happen to be vector-component accessors (x~ y~ z~ w~ ...)."
  (let* ((op           (first target-form))
         (op-args      (rest target-form))
         (arg-nodes    (loop for arg in op-args
                             for i from 1
                             collect (analyze-expression arg env context
                                                         (append location (list 1 i)))))
         (all-arg-nodes  (append arg-nodes (list value-node)))
         (all-arg-types  (mapcar #'semantic-node-type all-arg-nodes))
         (full-setter-name (intern (format nil "~a_SET!" op) (symbol-package op)))
         (signatures   (append (gethash op *function-table*)
                               (gethash full-setter-name *function-table*)))
         (match        (find-if (lambda (sig)
                                  (types-list-compatible-p
                                   all-arg-types
                                   (mapcar #'parameter-def-type
                                           (function-signature-parameters sig))))
                                signatures)))

    ;; Try template instantiation if no direct match.
    (unless match
      (let ((template-op (if (gethash full-setter-name *template-registry*)
                             full-setter-name op)))
        (when (and (gethash template-op *template-registry*)
                   (not (and (eq template-op op)
                             (gethash op *expression-analyzers*))))
          (ensure-template-instantiation
           template-op all-arg-types
           (lambda (f l) (declare (ignore l)) (eval f)))
          (setf signatures (append (gethash op *function-table*)
                                   (gethash full-setter-name *function-table*)))
          (setf match (find-if
                       (lambda (sig)
                         (types-list-compatible-p
                          all-arg-types
                          (mapcar #'parameter-def-type
                                  (function-signature-parameters sig))))
                       signatures)))))

    (let ((soa-target-node nil))
    (cond
      ;; Sub-case 2a: Found an overloaded setter function -> call it.
      (match
       (make-semantic-call
        :name (function-signature-name match)
        :type (function-signature-return-types match)
        :args all-arg-nodes
        :signature match
        :source-location location))

      ;; Sub-case 2b: Expression analyzer — only if result is an assignable lvalue.
      ((gethash op *expression-analyzers*)
       (let ((target-node
              (let ((*analysis-access-mode* :write))
                (analyze-expression target-form env context (append location '(1))))))
         (if (or (semantic-extract-value-p target-node)
                 (semantic-aref-p target-node))
             (progn
               ;; Array boundary immutability check
               (when (semantic-aref-p target-node)
                 (%check-aref-boundary-mutation target-node location)
                 (%check-element-store-type target-node value-node location))
               (make-semantic-set!
                :target-node target-node
                :value-node value-node
                :source-location location))
             ;; Not an assignable lvalue — fall through to Sub-case 2c (struct accessor).
             (%analyze-set!-struct-accessor op arg-nodes value-node env context location target-form))))

      ;; Sub-case 2b': Endeavour 224 (BUG 193): (set! (m~ sv i) v) where SV is a soa-vector and
      ;; M a member of its element struct -- the target goes through the soa member path in
      ;; :write mode (the path reads take), giving an assignable aref of the member's field view.
      ((setf soa-target-node
             (%224-soa-member-set-target op arg-nodes target-form env context location))
       (log:debug "224: set! of soa-vector member ~a -> ~a" op (type-of soa-target-node))
       (unless (or (semantic-extract-value-p soa-target-node)
                   (semantic-aref-p soa-target-node))
         (error 'crisp-compiler-error
                :message (format nil "set!: (~(~a~) sv i) on a soa-vector is not assignable here" op)
                :source-location location))
       (when (semantic-aref-p soa-target-node)
         (%check-aref-boundary-mutation soa-target-node location)
         (%check-element-store-type soa-target-node value-node location))
       (make-semantic-set!
        :target-node soa-target-node
        :value-node value-node
        :source-location location))

      ;; Sub-case 2c: Struct member update (legacy accessor logic).
      (t
       (%analyze-set!-struct-accessor op arg-nodes value-node env context location target-form))))))

;;; ---- Endeavour 224: O1 + O2 -- template struct instances at the A|D entry ----
;;; The backward kernel is built while def-kernel macroexpands, before analysis meets the
;;; kernel's types (BUG 190's class), so a template instance such as (complex float) may not be
;;; registered yet (O1), and the A|D struct paths take a type's HEAD, COMPLEX, where the
;;; instance is COMPLEX_FLOAT (O2).  %generate-backward-kernel-ast now canonicalizes its
;;; signature types first: each def-struct template instance is instantiated on demand, given
;;; its shadow struct, and replaced by its instance symbol, so A|D sees an ordinary struct.

;; src/autodiff.lisp
(defun %224-struct-template-p (head)
  "Endeavour 224: T when HEAD names a with-template-type DEF-STRUCT template (not a record, not a
   function template).  Looked up by symbol, then by name, as %instantiate-template-if-needed does."
  (when (and head (symbolp head))
    (let ((templates (or (gethash head *template-registry*)
                         (block scan
                           (maphash (lambda (k v)
                                      (when (and (symbolp k)
                                                 (string-equal (symbol-name k) (symbol-name head)))
                                        (return-from scan v)))
                                    *template-registry*)
                           nil))))
      (some (lambda (td)
              (let ((body (template-data-body td)))
                (and (consp body) (symbolp (car body))
                     (string-equal (symbol-name (car body)) "DEF-STRUCT"))))
            templates))))

;; src/autodiff.lisp
(defun %224-ensure-struct-instance (type)
  "Endeavour 224 (O1): when TYPE is an instance (NAME P ...) of a def-struct template, returns its
   registered instance symbol (e.g. COMPLEX_FLOAT), instantiating the template first when no use
   or gen- has done so yet.  NIL when TYPE is anything else."
  (when (and (consp type) (%224-struct-template-p (first type)))
    (or (%224-struct-instance-symbol type)
        (progn
          (log:info "224: instantiating ~s on demand for the backward kernel" type)
          (valid-parameterized-type-p type)
          (or (%224-struct-instance-symbol type)
              (error 'crisp-compiler-error
                     :message (format nil "The template struct instance ~(~s~) could not be instantiated for differentiation -- instantiate it at top level first, e.g. (gen-~(~a~) ~{~(~a~)~^ ~})"
                                      type (first type) (rest type))))))))

;; src/autodiff.lisp
(defun %224-ensure-shadow-struct (struct-sym)
  "Endeavour 224 (O1): makes sure STRUCT-SYM's shadow struct STRUCT-SYM_ADJ exists.  Top-level
   def-structs get theirs from %inject-shadow-struct-forms; a template instance never passes
   through there, so its (def-struct S_ADJ ...) is generated from the registered members and
   compiled (into the module when there is one, as template instantiation does).  Returns the
   shadow symbol."
  (let ((shadow (%shadow-type-name-for struct-sym)))
    (unless (gethash shadow *crisp-structs*)
      (let* ((def (gethash struct-sym *crisp-structs*))
             (form `(def-struct ,struct-sym
                      ,@(mapcar #'copy-list (crisp-struct-definition-members def))))
             (shadow-form (%generate-shadow-def-struct-form form)))
        (log:info "224: shadow struct for instance ~s: ~s" struct-sym shadow-form)
        (if (and *compiler-session* (compiler-session-module *compiler-session*))
            (compile-toplevel-form shadow-form nil
                                   *current-module*
                                   *current-builder*
                                   *current-di-builder*
                                   *current-di-compile-unit*
                                   *current-location-map*)
            (eval shadow-form))))
    shadow))

;; src/autodiff.lisp
(defun %224-canonicalize-instance-types (type)
  "Endeavour 224 (O1, O2): TYPE with every def-struct template instance replaced by its instance
   symbol -- (complex float) -> COMPLEX_FLOAT, (soa-vector (complex float) :global :compact) ->
   (soa-vector COMPLEX_FLOAT :global :compact) -- each instantiated and given its shadow on
   demand.  Records (tensor, cell, soa-vector, ...) stay lists; only their arguments are walked.
   The mangled names are the same either way, so the types are the same types."
  (if (atom type)
      type
      (let ((sym (%224-ensure-struct-instance type)))
        (if sym
            (progn (%224-ensure-shadow-struct sym) sym)
            (mapcar #'%224-canonicalize-instance-types type)))))

;; src/macros.lisp -- a wrapper.  To fold: at the top of %generate-backward-kernel-ast, rebind
;; (signature-types (mapcar #'%224-canonicalize-instance-types signature-types)).
(defvar *224-orig-generate-backward-kernel-ast* (fdefinition '%generate-backward-kernel-ast)
  "Endeavour 224: %generate-backward-kernel-ast as src defines it (wrapped below).")

;; src/macros.lisp
(defun %generate-backward-kernel-ast (name params signature-types raw-body)
  "Endeavour 224 wrapper: canonicalizes SIGNATURE-TYPES (%224-canonicalize-instance-types) -- each
   def-struct template instance instantiated on demand, given its shadow, and named by its
   instance symbol -- then builds the backward kernel as before."
  (let ((canon (mapcar #'%224-canonicalize-instance-types signature-types)))
    (unless (equal canon signature-types)
      (log:info "224: backward kernel ~a: signature types ~s -> ~s" name signature-types canon))
    (funcall *224-orig-generate-backward-kernel-ast* name params canon raw-body)))

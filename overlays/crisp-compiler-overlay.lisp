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

;;; ---- Endeavour 224: member access on a vector / tensor of structs (AoS) ----
;;; (m~ v i) on a rank-1 vector / tensor of a struct S is member m of element i, as it is on a
;;; soa-vector (222), and (m~ v) is the member's field view: a :strided (vector F) over the same
;;; storage.  Member m of every element of an AoS array is evenly spaced -- offset off(m), stride
;;; sizeof(S) -- and natural alignment makes both whole multiples of size(F).  So (m~ v i) is an
;;; ordinary aref: readable, assignable, and an atomic place, which is what A|D needs to scatter a
;;; struct element's gradient member by member.

;; src/structs.lisp
(defun %224-aos-struct-layout (struct)
  "Endeavour 224: (values ROWS SIZE) for STRUCT under natural (C) layout -- ROWS one
   (member-name type size offset) per member, SIZE the struct's size rounded up to its largest
   alignment -- when every member is a scalar (float or integer).  NIL otherwise."
  (let ((def (find-struct-definition-by-name struct))
        (off 0) (max-align 1) (rows nil))
    (when def
      (dolist (m (crisp-struct-definition-members def))
        (let ((ty (second m)))
          (unless (and (consp m) (symbolp ty) ty
                       (or (%crisp-float-type-p ty) (%crisp-integer-scalar-type-p ty)))
            (log:debug "224: AoS layout of ~s: member ~s is not a scalar" struct m)
            (return-from %224-aos-struct-layout nil))
          (multiple-value-bind (size align) (%soa-member-size-align ty)
            (setf off (* align (ceiling off align))
                  max-align (max max-align align))
            (push (list (first m) ty size off) rows)
            (incf off size))))
      (values (nreverse rows) (* max-align (ceiling off max-align))))))

;; src/structs.lisp
(defun %224-aos-parts (type)
  "Endeavour 224: when TYPE is a vector / tensor (list form or mangled TENSOR_... name) whose
   element is a registered struct S (a symbol or a template instance list) with scalar members only,
   returns (list S ADDR RANK) -- S the struct symbol, ADDR a keyword, RANK an integer.  Else NIL."
  (let* ((form (cond
                 ((consp type) type)
                 ((and type (symbolp type) (not (keywordp type))
                       (let ((n (symbol-name type)))
                         (and (> (length n) 7) (string-equal (subseq n 0 7) "TENSOR_"))))
                  (ignore-errors (unmangle-template-struct-name type)))
                 (t nil)))
         (canon (and (consp form) (ignore-errors (canonicalize-type-specifier form)))))
    (when (and (consp canon) (symbolp (first canon)) (first canon)
               (string-equal (symbol-name (first canon)) "TENSOR"))
      (let* ((elem (second canon))
             (s (cond ((consp elem) (%224-struct-instance-symbol elem))
                      ((and elem (symbolp elem) (not (keywordp elem))) elem)
                      (t nil)))
             (rank-raw (third canon))
             (rank (cond ((integerp rank-raw) rank-raw)
                         ((symbolp rank-raw) (ignore-errors (parse-integer (symbol-name rank-raw))))
                         (t nil)))
             (addr (fourth canon)))
        (when (and s rank (%crisp-struct-type-p s) (%224-aos-struct-layout s))
          (list s (and addr (symbolp addr) (intern (string-upcase (symbol-name addr)) :keyword))
                rank))))))

;; src/structs.lisp
(defun %224-aos-member-row (struct member-name)
  "Endeavour 224: the (member-name type size offset) layout row of MEMBER-NAME in STRUCT, by name."
  (find (symbol-name member-name) (%224-aos-struct-layout struct)
        :key (lambda (r) (symbol-name (first r))) :test #'string-equal))

;; src/structs.lisp
(defun %224-aos-member-view-form (v-form struct addr member-name)
  "Endeavour 224: a Crisp form building member MEMBER-NAME's field view of the rank-1 AoS vector
   V-FORM (element STRUCT, address space ADDR): a (tensor F 1 ADDR :strided :last) over the same
   storage, offset (offset*sizeof(S) + off(m)) / size(F) and stride stride*sizeof(S)/size(F), in
   elements of F; extent and length are V's.  V-FORM is evaluated more than once: it must be free
   of side effects (a variable, usually)."
  (multiple-value-bind (rows ssize) (%224-aos-struct-layout struct)
    (declare (ignore rows))
    (destructuring-bind (name mtype msize moff) (%224-aos-member-row struct member-name)
      (declare (ignore name))
      (let ((form `(%marshall-tensor (tensor ,mtype 1 ,addr :strided :last)
                                     (byte-size~ (parent~ ,v-form))
                                     (address~ (parent~ ,v-form))
                                     (/ (+ (* (~ (offset~ ,v-form) 0) ,(%soa-ulong-literal ssize))
                                           ,(%soa-ulong-literal moff))
                                        ,(%soa-ulong-literal msize))
                                     (* (~ (strides~ ,v-form) 0) ,(%soa-ulong-literal (/ ssize msize)))
                                     (~ (extents~ ,v-form) 0)
                                     (length~ ,v-form))))
        (log:debug "224: AoS view of ~s member ~s (size ~d, offset ~d, struct ~d) => ~s"
                   struct member-name msize moff ssize form)
        form))))

;; src/analysis/structs.lisp
(defun %222-soa-member-access (op member-name expr obj-type env context location)
  "Endeavour 222 (D2, D3): when (OP obj [index]) names a member of a soa-vector OBJ's element
   struct, analyzes it: (m~ sv) is the member's field-array view (%soa-member-view-form) and
   (m~ sv i) is (~ (m~ sv) i).  Returns NIL -- the call is someone else's -- when OBJ-TYPE is not
   a soa-vector or MEMBER-NAME is not a member (soa-vector properties are record accessors).
   The view's tensor type is instantiated through the compiler first, so its accessors are
   compiled into the module even when the type appears nowhere else.
   Endeavour 224: a rank-1 vector / tensor of structs (AoS) too -- (m~ v) is the member's :strided
   field view (%224-aos-member-view-form) and (m~ v i) is (~ (m~ v) i)."
  (let* ((ty    (if (and (consp obj-type) (= (length obj-type) 1) (consp (first obj-type)))
                    (first obj-type) obj-type))
         (parts (ignore-errors (%soa-vector-parts ty)))
         (aos   (and (not parts) (ignore-errors (%224-aos-parts ty)))))
    (cond
      ((and parts
            (not (member (symbol-name member-name) *soa-vector-property-names* :test #'string=))
            (%soa-find-member (first parts) member-name))
       (destructuring-bind (struct addr align) parts
         (let ((nargs (length (rest expr))))
           (log:info "222: (~a ...) on a soa-vector of ~s, ~d arg(s)" op struct nargs)
           (case nargs
             (1 (let* ((mtype (second (%soa-find-member struct member-name)))
                       (vtype `(tensor ,mtype 1 ,addr ,(if (eq align :strided) :strided :compact-offset) :last)))
                  (unless (valid-parameterized-type-p vtype)
                    (error 'crisp-compiler-error
                           :message (format nil "soa-vector: cannot instantiate the field view type ~(~s~) of member ~(~a~)"
                                            vtype member-name)
                           :source-location location))
                  (log:debug "222: view type ~s instantiated" vtype)
                  (analyze-expression (%soa-member-view-form (second expr) struct addr align member-name)
                                      env context location)))
             (2 (analyze-expression `(~ (,op ,(second expr)) ,(third expr)) env context location))
             (t (error 'crisp-compiler-error
                       :message (format nil "(~(~a~) sv [index]) on a soa-vector takes 1 or 2 arguments, got ~d"
                                        op nargs)
                       :source-location location))))))
      ((and aos (%224-aos-member-row (first aos) member-name))
       (destructuring-bind (struct addr rank) aos
         (let ((nargs (length (rest expr))))
           (log:info "224: (~a ...) on a vector of ~s (rank ~d), ~d arg(s)" op struct rank nargs)
           (unless (= rank 1)
             (error 'crisp-compiler-error
                    :message (format nil "(~(~a~) v ...) on a rank-~d tensor of ~(~a~): member access by index is for vectors (rank 1) -- read the element, (~(~a~) (~~ v i j ...)), instead"
                                     op rank struct op)
                    :source-location location))
           (case nargs
             (1 (let* ((mtype (second (%224-aos-member-row struct member-name)))
                       (vtype `(tensor ,mtype 1 ,addr :strided :last)))
                  (unless (valid-parameterized-type-p vtype)
                    (error 'crisp-compiler-error
                           :message (format nil "cannot instantiate the field view type ~(~s~) of member ~(~a~)"
                                            vtype member-name)
                           :source-location location))
                  (analyze-expression (%224-aos-member-view-form (second expr) struct addr member-name)
                                      env context location)))
             (2 (analyze-expression `(~ (,op ,(second expr)) ,(third expr)) env context location))
             (t (error 'crisp-compiler-error
                       :message (format nil "(~(~a~) v [index]) on a vector of structs takes 1 or 2 arguments, got ~d"
                                        op nargs)
                       :source-location location))))))
      (t nil))))

;;; ---- Endeavour 224: A|D of a vector / tensor of structs (AoS) -- G3 ----
;;; Mirrors 223's soa-vector A|D: a member read (m~ av i) of an AoS input scatters its adjoint with
;;; (atomic-add! (m~ av_GRAD i) adj); av_GRAD is a vector of S_ADJ.  Element copies
;;; (let ((z (~ av i))) .. (m~ z) ..) and (m~ (~ av i)) become (m~ av i) first; any whole-element
;;; access left over is refused -- before this a struct element's adjoint was ONE scalar, the
;;; members' adjoints summed into it and stored into the first member (a cell of a struct did that
;;; silently, probe p8).  Copies of src functions below are whole-function overlays; each changes
;;; only the soa-vector test to (or soa-vector aos).

;; src/autodiff.lisp
(defun %224-aos-adjoint-type (type-spec)
  "Endeavour 224: the gradient type of a vector / tensor of structs TYPE-SPEC: the same shape with
   the element S replaced by its shadow S_ADJ (made on demand for a template instance).  A vector
   of a shadow already is its own adjoint type."
  (let* ((s (first (%224-aos-parts type-spec)))
         (form (if (consp type-spec) type-spec (unmangle-template-struct-name type-spec)))
         (canon (canonicalize-type-specifier form))
         (name (symbol-name s)))
    (if (and (> (length name) 4) (string-equal "_ADJ" (subseq name (- (length name) 4))))
        type-spec
        (let ((result (list* (first canon) (%224-ensure-shadow-struct s) (cddr canon))))
          (log:debug "224: AoS adjoint type ~s -> ~s" type-spec result)
          result))))

;; src/autodiff.lisp
(defun %224-cell-of-struct-p (type-spec)
  "Endeavour 224: T when TYPE-SPEC is a cell whose element is a struct (a symbol or an instance)."
  (let ((canon (ignore-errors (canonicalize-type-specifier type-spec))))
    (and (consp canon) (symbolp (first canon)) (first canon)
         (string-equal (symbol-name (first canon)) "CELL")
         (let ((e (second canon)))
           (and e (%crisp-struct-type-p (if (consp e) (or (%224-struct-instance-symbol e) e) e)))))))

;; src/autodiff.lisp
(defun %224-aos-member-accessor-p (acc struct)
  "Endeavour 224: T when ACC is m~ for a member m of STRUCT."
  (and acc (symbolp acc)
       (let ((aname (symbol-name acc)))
         (and (> (length aname) 1)
              (cl:char= (cl:char aname (1- (length aname))) #\~)
              (%soa-find-member struct (make-symbol (subseq aname 0 (1- (length aname)))))
              t))))

;; src/autodiff.lisp
(defun %224-inline-aos-member-reads (form aos-params)
  "Endeavour 224: FORM with every (m~ (~ AV i)) -- AV a key of AOS-PARAMS (alist AV -> struct), m a
   member, one index -- rewritten to the member access (m~ AV i).  The same value (222 D3, 224); in
   the backward pass it is a member read or place, never a whole struct element."
  (cl:cond
    ((atom form) form)
    ((and (symbolp (car form)) (car form)
          (consp (cdr form)) (null (cddr form))
          (consp (second form))
          (let ((inner (second form)))
            (and (symbolp (car inner)) (car inner) (string= (symbol-name (car inner)) "~")
                 (consp (cdr inner)) (symbolp (second inner)) (assoc (second inner) aos-params)
                 (consp (cddr inner)) (null (cdddr inner))
                 (%224-aos-member-accessor-p (car form) (cdr (assoc (second inner) aos-params))))))
     (let ((inner (second form)))
       (log:debug "224: (~s (~~ ~s ~s)) -> (~s ~s ~s)" (car form) (second inner) (third inner)
                  (car form) (second inner) (third inner))
       (list (car form) (second inner) (%224-inline-aos-member-reads (third inner) aos-params))))
    ((null (cdr (last form)))
     (mapcar (lambda (f) (%224-inline-aos-member-reads f aos-params)) form))
    (t form)))

;; src/autodiff.lisp
(defun %224-refuse-whole-struct-element-access (body params types)
  "Endeavour 224: refuses BODY (the backward pass's, after the member canonicalizations) when it
   still accesses a WHOLE struct element of a vector / tensor or a cell of structs, (~ p ...).  A
   struct element has one adjoint per member, and the walk would give it one scalar -- the members'
   adjoints summed and stored into the first member, a wrong gradient with no diagnostic (a cell
   of a struct did exactly that).  Returns BODY."
  (let ((aos (loop for p in params for ty in types
                   when (and p (symbolp p) (%224-aos-parts ty)) collect p))
        (cells (loop for p in params for ty in types
                     when (and p (symbolp p) (%224-cell-of-struct-p ty)) collect p)))
    (when (or aos cells)
      (labels ((walk (x)
                 (when (consp x)
                   (when (and (symbolp (car x)) (car x) (string= (symbol-name (car x)) "~")
                              (consp (cdr x)) (symbolp (second x)))
                     (cl:cond
                       ((member (second x) aos)
                        (error 'crisp-compiler-error
                               :message (format nil "Cannot differentiate ~(~s~): it reads or writes a whole struct element of ~(~a~).  Under --differentiate an element of a vector of structs is used member by member: (m~~ ~(~a~) i) reads a member and is a set! place, and an element copy (let ((z (~~ ~(~a~) i))) ..) may be used only as (m~~ z)."
                                                x (second x) (second x) (second x))))
                       ((member (second x) cells)
                        (error 'crisp-compiler-error
                               :message (format nil "Cannot differentiate ~(~s~): ~(~a~) is a cell of a struct, and A|D does not differentiate a cell of a struct yet -- pass the struct by value, or use a vector of structs with (m~~ v i)."
                                                x (second x))))))
                   (loop for y on x while (consp y) do (walk (car y))))))
        (walk body))
      (log:debug "224: no whole struct element access left over (AoS ~s, cells ~s)" aos cells))
    body))

;; src/autodiff.lisp
(defun %223-canonicalize-soa-member-views (body params types)
  "Endeavour 223: the backward pass's BODY with soa member VIEWS turned back into member accesses
   (%224-canonicalize-member-views-core, the src function renamed).
   Endeavour 224: AoS member views too, and then %224-refuse-whole-struct-element-access -- this is
   the last canonicalization before ANF, so whatever whole struct element access is left is real."
  (%224-refuse-whole-struct-element-access
   (%224-canonicalize-member-views-core body params types)
   params types))

;; src/autodiff.lisp
(defun %223-soa-grad-member-type (sv-type acc)
  "Endeavour 223 / BUG 188: the type of member ACC (an accessor m~) in the GRADIENT of a soa-vector
   of SV-TYPE -- i.e. in S_ADJ, where an int member's adjoint is a float.  NIL when not found.
   Endeavour 224: a vector of structs (AoS) too -- the member's type in S_ADJ."
  (let ((aos (%224-aos-parts sv-type)))
    (if aos
        (let* ((aname (symbol-name acc))
               (row (and (> (length aname) 1)
                         (%224-aos-member-row (%shadow-type-name-for (first aos))
                                              (make-symbol (subseq aname 0 (1- (length aname))))))))
          (and row (second row)))
        (let* ((adj-parts (%soa-vector-parts (%223-soa-vector-adjoint-type sv-type)))
               (aname (symbol-name acc))
               (m (and adj-parts (> (length aname) 1)
                       (%soa-find-member (first adj-parts)
                                         (make-symbol (subseq aname 0 (1- (length aname))))))))
          (and m (second m))))))

;; src/macros.lisp -- supersedes the endeavour 224 wrapper above (O1/O2).  To fold: at the top of
;; %generate-backward-kernel-ast, rebind signature-types to the canonicalized types and raw-body to
;; the inlined body, as below.
(defun %generate-backward-kernel-ast (name params signature-types raw-body)
  "Endeavour 224 wrapper: canonicalizes SIGNATURE-TYPES (%224-canonicalize-instance-types) -- each
   def-struct template instance instantiated on demand, given its shadow, and named by its
   instance symbol -- and rewrites (m~ (~ av i)) on a vector of structs AV to (m~ av i)
   (%224-inline-aos-member-reads), then builds the backward kernel as before."
  (let* ((canon (mapcar #'%224-canonicalize-instance-types signature-types))
         (aos (loop for p in params
                    for ty in canon
                    for parts = (and p (symbolp p) (%224-aos-parts ty))
                    when parts collect (cons p (first parts))))
         (body (if aos
                   (mapcar (lambda (f) (%224-inline-aos-member-reads f aos)) raw-body)
                   raw-body)))
    (unless (equal canon signature-types)
      (log:info "224: backward kernel ~a: signature types ~s -> ~s" name signature-types canon))
    (when aos
      (log:info "224: backward kernel ~a: vector-of-struct parameters ~s" name aos))
    (funcall *224-orig-generate-backward-kernel-ast* name params canon body)))

;; src/autodiff.lisp
(defun %223-soa-member-read-parts (expr tensor-inputs-ht)
  "Endeavour 223: when EXPR is a member read (m~ sv i ...) of a soa-vector INPUT sv (one in
   TENSOR-INPUTS-HT, see %gbw-float-tensor-inputs) and m is a member of its struct, returns
   (values sv accessor indices).  Otherwise NIL.  A 1-arg (m~ sv) -- the member VIEW -- and the
   properties (length~ sv ...) are not member reads and return NIL.
   Endeavour 224: a vector of structs (AoS, %224-aos-parts) input too."
  (when (and (consp expr) (symbolp (car expr))
             (>= (length expr) 3)
             (symbolp (second expr))
             tensor-inputs-ht)
    (let* ((acc (car expr))
           (aname (symbol-name acc))
           (sv (second expr))
           (parts (or (%soa-vector-parts (gethash sv tensor-inputs-ht))
                      (%224-aos-parts (gethash sv tensor-inputs-ht)))))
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
(defun %223-soa-member-place-parts (place)
  "Endeavour 223 gap 2b: when PLACE is a member place (m~ sv i ...) and sv is a kernel parameter
   whose type (from *195-ad-param-types*, bound by generate-backward-walk) is a soa-vector and m
   is a member of its struct, returns (values sv accessor indices).  Otherwise NIL.  The 1-arg
   member VIEW (m~ sv) is not a place and returns NIL.
   Endeavour 224: a vector of structs (AoS, %224-aos-parts) parameter too."
  (when (and (consp place) (symbolp (car place))
             (>= (length place) 3)
             (symbolp (second place)))
    (let* ((acc (car place))
           (aname (symbol-name acc))
           (sv (second place))
           (parts (or (%soa-vector-parts (cdr (assoc sv *195-ad-param-types*)))
                      (%224-aos-parts (cdr (assoc sv *195-ad-param-types*))))))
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
(defun %223-get-struct-candidates (body soa-inputs)
  "Endeavour 223: (BINDING S SV IDX LET-FORM) for every 2-element LET binding (S (get-struct SV IDX))
   in BODY with SV a soa-vector INPUT (SOA-INPUTS: alist SV -> struct name) and IDX a symbol or an
   integer literal.  BINDING is the binding cons itself and LET-FORM the enclosing LET, both by
   identity, so the rewrite can drop exactly that binding.
   Endeavour 224: (S (~ AV IDX)), an element copy of a vector of structs (AoS) input, too."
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
                                (member (symbol-name (first (second b))) '("GET-STRUCT" "~") :test #'string=)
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
(defun %223-canonicalize-soa-get-struct (body inputs input-types)
  "Endeavour 223: the backward pass's BODY with get-struct copies of a soa-vector INPUT turned
   into member reads:
       (let (.. (s (get-struct sv i)) ..) .. (x~ s) ..)   ->   (let (..) .. (x~ sv i) ..)
   so gap 2a's member-read rule (atomic-add! into (x~ sv_GRAD i)) applies.  Sound because sv is an
   INPUT -- read-only under --differentiate -- so the copy can never go stale.  Conservative, and
   otherwise a no-op that leaves the honest 'GET-STRUCT is not differentiable' refusal in place:
   s is the car of exactly one cons (its binding), never set!, and used ONLY as (m~ s); sv is never
   rebound; IDX is an integer or a symbol that is bound at most once and never set!; dropping the
   binding must not empty its LET.
   Endeavour 224: an element copy (s (~ av i)) of a vector of structs (AoS) input too -> (m~ av i)."
  (let ((soa-inputs (loop for p in inputs
                          for ty in input-types
                          for parts = (and p (symbolp p) (or (%soa-vector-parts ty) (%224-aos-parts ty)))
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

;; src/autodiff.lisp
(defun %224-canonicalize-member-views-core (body params types)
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
   macros' expansions still use it for the extent.
   Endeavour 224: the src %223-canonicalize-soa-member-views, renamed (wrapped below), with the
   member views of a vector of structs (AoS) parameter rewritten too."
  (let ((soa-params (loop for p in params
                          for ty in types
                          for parts = (and p (symbolp p) (or (%soa-vector-parts ty) (%224-aos-parts ty)))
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
(defun %gbw-float-tensor-inputs (inputs input-types)
  "The kernel inputs whose type is a float tensor, as an EQ table INPUT -> TYPE.
   Endeavour 223: a soa-vector input too.  Like a tensor input it has a <sv>_GRAD buffer (E1: the
   same view over S_ADJ), so it must never mint a SCALAR adjoint, and its member reads (m~ sv i)
   route into (m~ sv_GRAD i) -- see %223-soa-member-read-parts.
   Endeavour 224: a vector of structs (AoS) input too: <av>_GRAD is a vector of S_ADJ."
  (let ((ht (make-hash-table :test 'eq)))
    (loop for sym in inputs
          for typ in input-types
            when (or (%crisp-float-tensor-type-p typ)
                     (%soa-vector-parts typ)
                     (%224-aos-parts typ))
          do (setf (gethash sym ht) typ))
    ht))

;; src/autodiff.lisp
(defun %promote-to-float-adjoint (type-spec)
  "Generalised float-adjoint type promotion for AD output gradient slots.
   - integer scalar      → float / double scalar
   - enum scalar         → float (an enum is an i32; ADV-007)
   - integer tensor      → float / double tensor (element-type promoted)
   - integer cell        → cell of float / double
   - soa-vector of S     → soa-vector of S_ADJ, same addr / align (endeavour 223, E1)
   - vector of S (AoS)   → vector of S_ADJ, same shape (endeavour 224)
   - everything else     → unchanged (already float, or non-numeric)
   Used to produce caller-supplied _GRAD seed types and input _GRAD output
   types that mirror the input shape with float adjoint values."
  (cond
   ((%soa-vector-parts type-spec) (%223-soa-vector-adjoint-type type-spec))
   ((%224-aos-parts type-spec) (%224-aos-adjoint-type type-spec))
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
processes float inputs — integer tensor inputs contribute zero gradient.
Endeavour 224: a vector of structs (AoS) input is differentiable; its _GRAD is a vector of S_ADJ."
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
                  ;; Endeavour 224: a vector of structs (AoS): its gradient is a vector of S_ADJ.
                  (%224-aos-parts t-spec)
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
                         ((or (%soa-vector-parts t-spec) (%224-aos-parts t-spec))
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
                      (%soa-vector-parts in-type)
                      ;; Endeavour 224: so is a vector of structs' ((atomic-add! (m~ av_GRAD i) ..)).
                      (%224-aos-parts in-type)))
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

;;; ---- Endeavour 224: the metacrisp :aos-layout of a vector of structs parameter ----

;; src/metadata.lisp
(defun %224-aos-layout-metadata (struct)
  "Endeavour 224: the element layout of a vector of STRUCT for a .metacrisp declared entry: one
   plist per member, (:name \"real\" :type float :size 4 :align 4 :start 0 :step 8 :pad-p nil) --
   :start its byte offset in the struct, :step the struct's size -- type symbols stripped of their
   package so the runners can read them."
  (multiple-value-bind (rows size) (%224-aos-struct-layout struct)
    (mapcar (lambda (r)
              (destructuring-bind (name type msize off) r
                (list :name (string-downcase (symbol-name name))
                      :type (strip-package-qualifiers type)
                      :size msize
                      :align msize
                      :start off
                      :step size
                      :pad-p nil)))
            rows)))

;; src/metadata.lisp
(defun generate-declared-signature-base (sig &optional declared-params)
  "Generates the declared-signature plist for a kernel's metadata.
   Omits :access — storage handles are always treated as read-write by hoist code.

   Endeavour 208: generate-declared-signature (below) wraps this; it adds :microfloat to a block
   operand and its scales vector."
  (let ((declared-args nil)
        (current-phys-index 0)
        (out-mode nil)
        (params-to-use (or declared-params (function-signature-parameters sig))))

    ;; Count implicit params
    (dolist (p (function-signature-implicit-parameters sig))
      (incf current-phys-index (get-physical-width (parameter-def-type p))))

    (dolist (param-def params-to-use)
      (let* ((name (if (consp param-def) (car param-def) (parameter-def-name param-def)))
             (type (if (consp param-def) (cdr param-def) (parameter-def-type param-def))))

        (if (and (symbolp name) (string-equal (symbol-name name) "&OUT"))
            (setf out-mode t)
            (let* ((width (get-physical-width type))
                   (start current-phys-index)
                   (end (+ start (max 0 (1- width))))
                   (entry (list :name (string-downcase (symbol-name name)))))

              (setf entry (append entry (list :type (strip-package-qualifiers (%host-visible-type type)))))
              (setf entry (append entry (list :direction (if out-mode :out :in))))

              (when (%storage-handle-type-p type)
                (let* ((canonical (canonicalize-type-specifier type))
                       (base (if (consp canonical) (first canonical) canonical))
                       (is-cell   (and (symbolp base) (string-equal (symbol-name base) "CELL")))
                       (is-tensor (and (symbolp base) (string-equal (symbol-name base) "TENSOR")))
                       ;; CELL 3-tuple:   (cell elem ADDR)         — addr at index 2
                       ;; TENSOR 6-tuple: (tensor elem N ADDR aln ct) — addr at index 3
                       (as (if (and (consp canonical) is-cell (>= (length canonical) 3))
                               (nth 2 canonical)
                               (if (consp canonical)
                                   (let ((found (member :address-space canonical)))
                                     (if found (second found) :global))
                                   :global))))
                  (setf entry (append entry (list :address-space as)))
                  (when is-tensor
                    (let* ((n (if (integerp (third canonical))
                                  (third canonical)
                                  (parse-integer (symbol-name (third canonical)))))
                           ;; TENSOR 6-tuple: (tensor T N addr ALN ct) — aln at index 4
                           (alg (or (nth 4 canonical) :compact)))
                      (setf entry (append entry (list :rank n :align alg)))))))

              ;; Endeavour 222: a soa-vector carries its address space and align, like a tensor.
              (let ((soa (%soa-vector-parts type)))
                (when soa
                  (setf entry (append entry (list :address-space (or (second soa) :global)
                                                  :align (or (third soa) :compact)
                                                  ;; Endeavour 222 step 5: the layout plan, for the hoisters.
                                                  :soa-layout (%soa-layout-metadata (first soa)))))))
              ;; Endeavour 224: a vector of structs carries its element layout -- per member its
              ;; byte :start in the struct and its :step (the struct's size) -- for the runner.
              (let ((aos (ignore-errors (%224-aos-parts type))))
                (when (and aos (not (%soa-vector-parts type)))
                  (setf entry (append entry (list :aos-layout (%224-aos-layout-metadata (first aos)))))))
              (setf entry (append entry (list :range (list start end))))
              ;; 179: a reduction output the host must set to the identity before every launch.
              (let ((launch-init (%reduction-launch-init-for (function-signature-name sig) name)))
                (when launch-init
                  (setf entry (append entry (list :launch-init launch-init)))))
              (push entry declared-args)
              (incf current-phys-index width)))))
    (nreverse declared-args)))

;;; ---- Endeavour 224: the AoS gradient type is instantiated INTO THE MODULE where it is made ----
;;; %ensure-storage-struct-instantiated (the %marshall-tensor of the backward's pass-1 scan) EVALs a
;;; tensor instance -- registered, no IR -- and every later request finds it "already
;;; instantiated", so a handle type first met in a backward marshall had its accessors declared and
;;; never defined (L0: ZE_RESULT_ERROR_INVALID_MODULE_UNLINKED).  A vector of S_ADJ is such a type.

;; src/autodiff.lisp -- supersedes the copy above (adds the instantiation).
(defun %224-aos-adjoint-type (type-spec)
  "Endeavour 224: the gradient type of a vector / tensor of structs TYPE-SPEC: the same shape with
   the element S replaced by its shadow S_ADJ (made on demand for a template instance), instantiated
   through valid-parameterized-type-p -- into the module -- before any marshall can register it
   without IR.  A vector of a shadow already is its own adjoint type."
  (let* ((s (first (%224-aos-parts type-spec)))
         (form (if (consp type-spec) type-spec (unmangle-template-struct-name type-spec)))
         (canon (canonicalize-type-specifier form))
         (name (symbol-name s)))
    (if (and (> (length name) 4) (string-equal "_ADJ" (subseq name (- (length name) 4))))
        type-spec
        (let ((result (list* (first canon) (%224-ensure-shadow-struct s) (cddr canon))))
          (unless (valid-parameterized-type-p result)
            (error 'crisp-compiler-error
                   :message (format nil "cannot instantiate the gradient type ~(~s~) of ~(~s~)" result type-spec)))
          (log:debug "224: AoS adjoint type ~s -> ~s (instantiated)" type-spec result)
          result))))

;;; ---- Endeavour 224: the refusals end without a full stop (the printer adds one) ----
;; src/autodiff.lisp
(defun %224-refuse-whole-struct-element-access (body params types)
  "Endeavour 224: refuses BODY (the backward pass's, after the member canonicalizations) when it
   still accesses a WHOLE struct element of a vector / tensor or a cell of structs, (~ p ...).  A
   struct element has one adjoint per member, and the walk would give it one scalar -- the members'
   adjoints summed and stored into the first member, a wrong gradient with no diagnostic (a cell
   of a struct did exactly that).  Returns BODY.
   (Supersedes the copy above: the messages end without a full stop -- the printer adds one.)"
  (let ((aos (loop for p in params for ty in types
                   when (and p (symbolp p) (%224-aos-parts ty)) collect p))
        (cells (loop for p in params for ty in types
                     when (and p (symbolp p) (%224-cell-of-struct-p ty)) collect p)))
    (when (or aos cells)
      (labels ((walk (x)
                 (when (consp x)
                   (when (and (symbolp (car x)) (car x) (string= (symbol-name (car x)) "~")
                              (consp (cdr x)) (symbolp (second x)))
                     (cl:cond
                       ((member (second x) aos)
                        (error 'crisp-compiler-error
                               :message (format nil "Cannot differentiate ~(~s~): it reads or writes a whole struct element of ~(~a~).  Under --differentiate an element of a vector of structs is used member by member: (m~~ ~(~a~) i) reads a member and is a set! place, and an element copy (let ((z (~~ ~(~a~) i))) ..) may be used only as (m~~ z)"
                                                x (second x) (second x) (second x))))
                       ((member (second x) cells)
                        (error 'crisp-compiler-error
                               :message (format nil "Cannot differentiate ~(~s~): ~(~a~) is a cell of a struct, and A|D does not differentiate a cell of a struct yet -- pass the struct by value, or use a vector of structs with (m~~ v i)"
                                                x (second x))))))
                   (loop for y on x while (consp y) do (walk (car y))))))
        (walk body))
      (log:debug "224: no whole struct element access left over (AoS ~s, cells ~s)" aos cells))
    body))


;;; ---- Endeavour 224 step 2: complex is built in ----
;;; src/prelude/complex.crisp is read when this file LOADS (so the saved exe carries the forms, and
;;; an edit to the .crisp is seen by the next build without a stale fasl hiding it) and its forms --
;;; templates only -- are evaluated at every initialize-compiler, after the reset clears them.

;; src/compiler.lisp
(defun %224-read-prelude (relative)
  "Endeavour 224: the top-level forms of the Crisp source file RELATIVE (to the crisp system), read
   as a user file is -- standard readtable, *package* crisp-language."
  (let ((path (asdf:system-relative-pathname :crisp relative))
        (*package* (find-package :crisp-language)))
    (with-open-file (s path :direction :input :external-format :utf-8)
      (loop for form = (read s nil :eof)
            until (eq form :eof)
            collect form))))

;; src/compiler.lisp
(defparameter *224-complex-prelude-forms* (%224-read-prelude "src/prelude/complex.crisp")
  "Endeavour 224: the forms of src/prelude/complex.crisp, read at load time.")

;; src/compiler.lisp
(defun %224-register-builtin-complex ()
  "Endeavour 224: registers the built-in complex numbers -- the (complex T) struct template and its
   function templates -- by evaluating *224-complex-prelude-forms*.  Templates compile nothing until
   instantiated, so a kernel that does not use complex is unchanged.  The redefinition warnings for
   the GEN- / -TYPE helper macros (each initialize-compiler redefines them) are muffled.  Then the
   struct operator dispatch (%224-install-struct-operator-dispatch), which the reset un-did."
  (let ((*package* (find-package :crisp-language)))
    (handler-bind ((warning #'muffle-warning))
      (dolist (form *224-complex-prelude-forms*)
        (eval form))))
  ;; Steps 3 / 4: an operator or math function with a struct operand calls S-<word>.
  (%224-install-struct-operator-dispatch)
  (log:debug "224: built-in complex registered (~d prelude forms)" (length *224-complex-prelude-forms*)))

;; src/compiler.lisp
(defun initialize-compiler (&key (log-level :off) (runtime-checks nil) (differentiate nil)
                                 (math-precision :ieee) (force-math-precision nil)
                                 (denormal-handling :preserve)
                                 (hardware-profile nil)
                                 (logging-output nil) (logging-size nil))
  "Initializes the compiler state.
   Extended to clear *grid-functions* for def-grid-function support.
   Endeavour 193: LOGGING-OUTPUT (--logging-output) implies RUNTIME-CHECKS; under DIFFERENTIATE the
   log is off (the gradient kernels are compiled without it) but RUNTIME-CHECKS is honoured.
   LOGGING-SIZE is the log's size in bytes (--logging-size, default 4M).
   Endeavour 194: also forgets the function summaries (%194-clear-summaries).
   Endeavour 220: registers the built-in in-/out- storage-handle aliases, which the reset cleared.
   Endeavour 224: registers the built-in complex templates (%224-register-builtin-complex)."
  (%194-clear-summaries)
  (let ((logging (and logging-output (not differentiate))))
    (setf *logging-output-enabled* logging
          *logging-size-bytes* (or logging-size (* 4 1024 1024))
          *runtime-checks-enabled* (or runtime-checks logging)))
  (setf *differentiate-p* differentiate)
  ;; Endeavor 130: record the requested hardware profile (a name string) and clear
  ;; the profile registry (the current file's def-hardware-profile forms re-register).
  (setf *requested-hardware-profile* hardware-profile)
  (clrhash *hardware-profiles*)
  ;; Endeavor 126: force is the hard lock; the effective starting precision is
  ;; force (if given) else the --math-precision flag. declaim/with-precision may
  ;; later mutate *math-precision* only when *force-math-precision* is NIL.
  (setf *force-math-precision* force-math-precision)
  (setf *math-precision* (or force-math-precision math-precision))
  (setf *denormal-handling* denormal-handling)
  (cffi:use-foreign-library crisp.llvm-bindings::libllvm)

  (if (eq log-level :off)
      (log:config :off)
      (progn
        (log:config :sane :stream *error-output* log-level)
        (%drop-terminal-io-log-appender)))
  ;; Reproducible output: every compilation numbers its gensyms from the same base.
  (%reset-gensym-counter)

  (initialize-crisp-types)
  (initialize-crisp-types)
  (initialize-type-hierarchy)
  (clrhash *function-table*)
  (clrhash *crisp-structs*)
  (clrhash *crisp-type-aliases*)
  (clrhash *accum-registry*)
  (clrhash *accum-base-registry*)
  (clrhash *crisp-template-aliases*)
  (clrhash *generic-functions*)
  (clrhash *kernel-declared-signatures*)
  (when (boundp '*record-definitions*) (clrhash *record-definitions*))

  (setf *compiled-kernels* nil)

  (clrhash *differentiable-functions*)
  (clrhash *differentiable-hof-store*)
  (clrhash *foreign-functions*)

  (initialize-expression-analyzers)
  (clrhash *implicit-arg-map*)
  (initialize-advisements)

  (setf (gethash 'die *function-table*)
        (list (make-function-signature :name 'die :parameters nil :return-types '(nil))))
  ;; Endeavour 193: r-t-output's message node, and the per-compile die / log tables.
  (setf (gethash '%193-log-message *function-table*)
        (list (make-function-signature :name '%193-log-message :parameters nil :return-types '(nil))))
  (clrhash *may-die-functions*)
  (clrhash *die-messages*)
  (clrhash *193-location-sites*)
  (clrhash *193-log-messages*)
  (setf *die-sites* nil
        *log-sites* nil)

  (setf (symbol-function 'truncate) #'cl:truncate)
  (setf (symbol-function 'floor) #'cl:floor)
  (setf (symbol-function 'ceil) #'cl:ceiling)
  (setf (symbol-function 'round) #'cl:round)

  (if (fboundp 'initialize-templates)
      (funcall 'initialize-templates)
      (log:warn "Template system not loaded/initialized."))

  (when (boundp '*brand-definitions*) (clrhash *brand-definitions*))
  (when (boundp '*brand-instance-cache*) (clrhash *brand-instance-cache*))
  (when (boundp '*brand-instance-types*) (clrhash *brand-instance-types*))
  ;; 101 endeavor: clear parameterized-brand-names too — left-over state from a
  ;; prior test (e.g. value-t marked parameterized after cell+fake-cell both
  ;; defined value-t) was bleeding into later tests in 037-cell-branded, masking
  ;; the brand-instance mismatch that errors/02 and errors/04 expect to detect.
  (when (boundp '*parameterized-brand-names*) (clrhash *parameterized-brand-names*))

  (when (boundp '*partial-template-instantiations*)
        (loop for template-name being the hash-keys of *partial-template-instantiations*
              do (let ((dispatch-sym (intern (format nil "MAKE-~a%DISPATCH" template-name)
                                             (symbol-package template-name))))
                   (when (macro-function dispatch-sym)
                         (fmakunbound dispatch-sym))))
        (clrhash *partial-template-instantiations*))

  (when (boundp '*struct-mutating-functions*)
        (clrhash *struct-mutating-functions*))

  ;; clear scratch tensor size-expr side table
  (clrhash *implicit-scratch-size-expr-map*)
  ;; 179: clear the reduction launch-init side table (same lifetime)
  (clrhash *reduction-launch-init*)

  ;; Endeavor 137: clear the CUtensorMap descriptor metadata side table.  This is a PERSISTENT
  ;; global (not rebound per-module) so it survives to metadata-emission time, which runs after
  ;; compile-module returns — same lifetime as *implicit-scratch-size-expr-map*.
  (when (boundp '*tma-descriptor-info*)
    (clrhash *tma-descriptor-info*))
  (when (boundp '*tma-resolved*)
    (clrhash *tma-resolved*))

  ;; clear dispatch declarations side table
  (clrhash *kernel-dispatch-declarations*)

  ;; clear grid-function registry
  (clrhash *grid-functions*)

  (register-builtins)
  (register-mma-types)              ; Endeavor 132 — MMA fundamentals (src/mma.lisp)
  ;; Endeavour 220: the built-in in-/out- storage-handle aliases (the alias tables were cleared above).
  (%220-register-builtin-handle-aliases)
  ;; Endeavour 224: the built-in complex numbers (src/prelude/complex.crisp), as templates.
  (%224-register-builtin-complex)

  (log:info "Compiler initialized. differentiate=~a" differentiate))

;;; ---- Endeavour 224: a struct passed to a sub-function gets its gradient ----

;; src/autodiff.lisp
(defun %224-shadow-leaf-adjs (entry)
  "Endeavour 224: the leaf field-adjoint symbols of a *struct-kernel-param-shadows* ENTRY -- (SHADOW
   . FIELD-ALIST) or a bare FIELD-ALIST, each field (NAME . ADJ-SYM) or (NAME . NESTED-ALIST) --
   flattened in declaration order, as a companion returns a struct argument's deltas."
  (let ((alist (if (and (consp entry) (symbolp (car entry))) (cdr entry) entry))
        (out nil))
    (labels ((walk (al)
               (dolist (field al)
                 (let ((info (cdr field)))
                   (cl:cond
                     ((and info (symbolp info)) (push info out))
                     ((%nested-field-info-p info) (walk info))
                     (t nil))))))
      (walk alist))
    (nreverse out)))

;; src/autodiff.lisp
(defun %emit-sub-fn-backward (fn args bkwd-fn t-adj-forms n-fp pkg emit-fn local-adj-fn &optional (sym-prefix "BW"))
  "Emits the call to BKWD-FN and routes returned deltas / passed-through
   &out grad-tensors per the AD convention.

   - Scalar arg: one delta from multi-value return → accumulated into
     (local-adj arg).
   - Record/struct arg (looked up via *record-param-field-adjs*): N deltas
     in declaration order → accumulated into each per-field synth adj.
   - Endeavour 224: a struct arg with a shadow (*struct-kernel-param-shadows*): one delta per
     float leaf, in declaration order → each field's adjoint.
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
        ;; Endeavour 224: a struct arg with a shadow (*struct-kernel-param-shadows*: a struct
        ;; kernel parameter, or an element copy of a vector of structs): the companion returns one
        ;; delta per float leaf, in declaration order -- distribute them over the shadow's field
        ;; adjoints.  Before, ONE delta went into a scalar <arg>_adj nothing read, and the others
        ;; were dropped: a struct passed to a sub-function got a zero gradient.
        ((and (symbolp arg)
              *struct-kernel-param-shadows*
              (gethash arg *struct-kernel-param-shadows*))
          (let ((leaves (%224-shadow-leaf-adjs (gethash arg *struct-kernel-param-shadows*))))
            (log:debug "224: struct arg ~s of ~s: deltas ~d.. over field adjoints ~s" arg fn delta-idx leaves)
            (dolist (leaf leaves)
              (when (< delta-idx n-fp)
                (push `(set! ,leaf (+ ,leaf ,(nth delta-idx deltas))) accum-forms)
                (incf delta-idx)))))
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

;;; ---- Endeavour 224 step 3/4 (D2, option B): operators and math functions on a struct ----
;;; An arithmetic operator or a unary math function with a STRUCT operand calls a function named
;;; after the struct and the operation -- (* z w) on (complex float) calls complex-mul, (* 2.0 z)
;;; complex-scalar-mul, (sqrt z) complex-sqrt.  Primitive operands still lower directly (endeavour
;;; 202's refusal of def-function + stands).  Wrapping the analyzers, not *function-table*, because
;;; the operators never consult the function table.  (Unary - is analyzed as (* z -1); its failure
;;; reaches the - wrapper, which calls S-neg.)

;; src/analysis/ops.lisp
(defparameter *224-struct-operator-words*
  '(("+" . "ADD") ("-" . "SUB") ("*" . "MUL") ("/" . "DIV")
    ("EXP" . "EXP") ("LOG" . "LOG") ("SQRT" . "SQRT") ("SIN" . "SIN") ("COS" . "COS") ("ABS" . "ABS"))
  "Endeavour 224: operator / math function name -> the word in S-<WORD>, the function an operation
   on a struct S calls.  Unary - is S-NEG.")

;; src/analysis/ops.lisp
(defun %224-struct-family (type)
  "Endeavour 224: the family name of a STRUCT value of TYPE -- the template head of an instance
   ((complex float), COMPLEX_FLOAT -> COMPLEX) or the struct's own name (cpl) -- or NIL when TYPE is
   not a struct (a scalar, a record, a storage handle)."
  (let* ((ty (if (and (consp type) (= (length type) 1)) (first type) type))
         (inst (cond ((consp ty) (%224-struct-instance-symbol ty))
                     ((and ty (symbolp ty) (not (keywordp ty))) ty)
                     (t nil))))
    (when (and inst (%crisp-struct-type-p inst))
      (cl:cond
        ((consp ty) (first ty))
        (t (let ((u (ignore-errors (unmangle-template-struct-name inst))))
             (if (and (consp u) (symbolp (first u)) (%224-struct-template-p (first u)))
                 (first u)
                 inst)))))))

;; src/analysis/ops.lisp
(defun %224-struct-operator-function (family word kinds)
  "Endeavour 224: the symbol of the function an operation WORD on FAMILY calls, given the operand
   KINDS (:struct / :scalar per operand): S-WORD, S-WORD-SCALAR (struct, scalar), S-SCALAR-WORD
   (scalar, struct).  Found in crisp-language, where the prelude and user code are read; NIL if no
   such symbol has been read."
  (let* ((fam (symbol-name family))
         (name (cl:cond
                 ((equal kinds '(:struct :scalar)) (format nil "~a-~a-SCALAR" fam word))
                 ((equal kinds '(:scalar :struct)) (format nil "~a-SCALAR-~a" fam word))
                 (t (format nil "~a-~a" fam word)))))
    (values (find-symbol name :crisp-language) name)))

;; src/analysis/ops.lisp
(defun %224-try-struct-operator (op expr env context location)
  "Endeavour 224: when an operand of EXPR = (OP args..) is a struct, the semantic node of the call
   the operation stands for (see *224-struct-operator-words*); NIL otherwise, so OP's own analyzer
   runs.  A longer (+ a b c) folds left into (+ (+ a b) c)."
  (let* ((opname (symbol-name op))
         (word (cdr (assoc opname *224-struct-operator-words* :test #'string=)))
         (args (rest expr)))
    (when (and word args)
      (let* ((types (loop for a in args
                          for i from 1
                          collect (ignore-errors
                                   (semantic-node-type
                                    (analyze-expression a env context (append location (list i)))))))
             (families (mapcar #'%224-struct-family types)))
        (when (some #'identity families)
          (let ((family (find-if #'identity families)))
            (unless (every (lambda (f) (or (null f) (string= (symbol-name f) (symbol-name family)))) families)
              (error 'crisp-compiler-error
                     :message (format nil "(~(~a~) ..) mixes structs of different kinds (~{~(~a~)~^, ~})" op
                                      (remove nil families))
                     :source-location location))
            (cl:cond
              ;; fold (+ a b c ..) into (+ (+ a b) c ..)
              ((> (length args) 2)
               (log:debug "224: (~a ..) on ~a: folding ~d operands" op family (length args))
               (analyze-expression `(,op (,op ,(first args) ,(second args)) ,@(cddr args)) env context location))
              (t
               (let* ((kinds (mapcar (lambda (f) (if f :struct :scalar)) families))
                      (word (if (and (= (length args) 1) (string= opname "-")) "NEG" word)))
                 (multiple-value-bind (fn name) (%224-struct-operator-function family word kinds)
                   (unless (and fn (or (gethash fn *function-table*) (gethash fn *template-registry*)))
                     (error 'crisp-compiler-error
                            :message (format nil "(~(~a~)~{ ~(~a~)~}): an operand is a ~(~a~), so this calls the function ~(~a~), and there is none.  An operation on a struct S calls S-add, S-sub, S-mul, S-div, S-neg (unary -), S-exp, S-log, S-sqrt, S-sin, S-cos, S-abs -- with -scalar / scalar- for a real operand on the right / left (S-mul-scalar, S-scalar-mul)"
                                             op args family name name)
                            :source-location location))
                   (log:debug "224: (~a ..) on ~a ~s -> (~a ..)" op family kinds fn)
                   (analyze-expression `(,fn ,@args) env context location)))))))))))

;; src/analysis/ops.lisp
(defvar *224-operator-wrappers* (make-hash-table :test 'eq)
  "Endeavour 224: analyzer key -> the struct-dispatching wrapper installed for it, so a repeated
   initialize-compiler never wraps a wrapper.")

;; src/analysis/ops.lisp
(defun %224-install-struct-operator-dispatch ()
  "Endeavour 224: wraps the *expression-analyzers* entry of every operator and math function in
   *224-struct-operator-words* (each key, any package) so a struct operand dispatches to its
   S-<word> function (%224-try-struct-operator).  The operator's own analyzer runs FIRST and the
   dispatch only when it signals -- analyzing the operands up front would double the work at every
   nesting level of an arithmetic expression."
  (let ((keys nil))
    (maphash (lambda (k v)
               (declare (ignore v))
               (when (and (symbolp k) (assoc (symbol-name k) *224-struct-operator-words* :test #'string=))
                 (push k keys)))
             *expression-analyzers*)
    (dolist (k keys)
      (let ((current (gethash k *expression-analyzers*)))
        (unless (eq current (gethash k *224-operator-wrappers*))
          (let* ((orig current)
                 (wrapper (lambda (expr env context location)
                            ;; The operator's own analyzer first: a primitive operation pays
                            ;; nothing.  Only when it refuses (every one does, for a struct
                            ;; operand) are the operands looked at; with no struct among them the
                            ;; original error stands.
                            (handler-case (funcall orig expr env context location)
                              (error (e)
                                (or (%224-try-struct-operator k expr env context location)
                                    (error e)))))))
            (setf (gethash k *224-operator-wrappers*) wrapper
                  (gethash k *expression-analyzers*) wrapper)))))
    (log:debug "224: struct operator dispatch on ~s" keys)))

;;; ---- Endeavour 224: no whole-struct refusal in a kernel with no inputs ----

;; src/autodiff.lisp
(defvar *224-backward-inputs* :unknown
  "Endeavour 224: the inputs of the kernel whose backward is being built (bound by the
   %generate-backward-kernel-ast wrapper), or :UNKNOWN outside one.")

;; src/autodiff.lisp
(defun %224-refuse-whole-struct-element-access (body params types)
  "Endeavour 224: refuses BODY (the backward pass's, after the member canonicalizations) when it
   still accesses a WHOLE struct element of a vector / tensor or a cell of structs, (~ p ...).  A
   struct element has one adjoint per member, and the walk would give it one scalar -- the members'
   adjoints summed and stored into the first member, a wrong gradient with no diagnostic (a cell
   of a struct did exactly that).  Returns BODY.
   Nothing is refused when the kernel has no inputs (*224-backward-inputs* NIL): then no gradient
   can come out wrong.  (Supersedes the copies above.)"
  (let* ((any-inputs (or (not (listp *224-backward-inputs*)) *224-backward-inputs*))
         (aos (loop for p in params for ty in types
                    when (and any-inputs p (symbolp p) (%224-aos-parts ty)) collect p))
         (cells (loop for p in params for ty in types
                      when (and any-inputs p (symbolp p) (%224-cell-of-struct-p ty)) collect p)))
    (when (or aos cells)
      (labels ((walk (x)
                 (when (consp x)
                   (when (and (symbolp (car x)) (car x) (string= (symbol-name (car x)) "~")
                              (consp (cdr x)) (symbolp (second x)))
                     (cl:cond
                       ((member (second x) aos)
                        (error 'crisp-compiler-error
                               :message (format nil "Cannot differentiate ~(~s~): it reads or writes a whole struct element of ~(~a~).  Under --differentiate an element of a vector of structs is used member by member: (m~~ ~(~a~) i) reads a member and is a set! place, and an element copy (let ((z (~~ ~(~a~) i))) ..) may be used only as (m~~ z)"
                                                x (second x) (second x) (second x))))
                       ((member (second x) cells)
                        (error 'crisp-compiler-error
                               :message (format nil "Cannot differentiate ~(~s~): ~(~a~) is a cell of a struct, and A|D does not differentiate a cell of a struct yet -- pass the struct by value, or use a vector of structs with (m~~ v i)"
                                                x (second x))))))
                   (loop for y on x while (consp y) do (walk (car y))))))
        (walk body))
      (log:debug "224: no whole struct element access left over (AoS ~s, cells ~s)" aos cells))
    body))


;; src/macros.lisp -- supersedes the endeavour 224 wrappers above.  To fold: at the top of
;; %generate-backward-kernel-ast, rebind signature-types to the canonicalized types and raw-body to
;; the inlined body, as below.
(defun %generate-backward-kernel-ast (name params signature-types raw-body)
  "Endeavour 224 wrapper: canonicalizes SIGNATURE-TYPES (%224-canonicalize-instance-types) -- each
   def-struct template instance instantiated on demand, given its shadow, and named by its
   instance symbol -- and rewrites (m~ (~ av i)) on a vector of structs AV to (m~ av i)
   (%224-inline-aos-member-reads), then builds the backward kernel as before."
  (let* ((canon (mapcar #'%224-canonicalize-instance-types signature-types))
         (aos (loop for p in params
                    for ty in canon
                    for parts = (and p (symbolp p) (%224-aos-parts ty))
                    when parts collect (cons p (first parts))))
         (body (if aos
                   (mapcar (lambda (f) (%224-inline-aos-member-reads f aos)) raw-body)
                   raw-body)))
    (unless (equal canon signature-types)
      (log:info "224: backward kernel ~a: signature types ~s -> ~s" name signature-types canon))
    (when aos
      (log:info "224: backward kernel ~a: vector-of-struct parameters ~s" name aos))
    (let ((*224-backward-inputs* (nth-value 0 (%split-kernel-inputs-outputs params canon))))
      (funcall *224-orig-generate-backward-kernel-ast* name params canon body))))

;;; ---- Endeavour 224 (D5): A|D of struct values -- scalarize them before the walk ----
;;; The backward walk differentiates scalars, member reads (m~ sv i) of soa / AoS vectors, and the
;;; members of a struct passed by value.  A struct VALUE flowing through the kernel -- (* z w), a
;;; (conjugate z) result, an element (~ zs i) handed to (magnitude ..) -- has no rule: a struct-
;;; returning function is "not differentiable", and a whole element is refused.  So, in the
;;; backward pass only, every struct-valued local is split into one scalar per member, and every
;;; template function or struct operator that takes or returns a struct is INLINED (Crisp has no
;;; recursion, so inlining ends).  What is left is scalar arithmetic and member accesses the walk
;;; already differentiates.  Anything this cannot scalarize -- a struct passed to a plain
;;; def-function, a cell of a struct -- leaves the body unchanged (and the existing refusals speak).

;; src/autodiff.lisp
(defvar *224-sc-aos* nil
  "Endeavour 224 scalarizer: alist AoS parameter -> its struct instance symbol.")
;; src/autodiff.lisp
(defvar *224-sc-default-t* nil
  "Endeavour 224 scalarizer: the element type T shared by the kernel's template-instance struct
   parameters, when there is exactly one -- for inlining a body whose T no argument decides (a
   make-complex of locals).  NIL otherwise.")
;; src/autodiff.lisp
(defvar *224-sc-counter* 0 "Endeavour 224 scalarizer: fresh-name counter.")
;; src/autodiff.lisp
(defvar *224-sc-unknown-family* :unknown
  "Endeavour 224 scalarizer: the family of a struct operand whose instance is not known.  The
   kernel's struct family is used when its parameters have exactly one (see %224-scalarize-struct-values).")


;; src/autodiff.lisp
(defun %224-sc-name= (sym name)
  "Endeavour 224 scalarizer: T when SYM is a symbol named NAME (package-blind, as Crisp is)."
  (and sym (symbolp sym) (string-equal (symbol-name sym) name)))

;; src/autodiff.lisp
(defun %224-sc-fresh (base)
  "Endeavour 224 scalarizer: a fresh symbol for BASE (a renamed parameter or a member scalar), named
   BASE%224%N -- a name no source can spell, so it cannot capture or be captured.  Interned in
   crisp-language, because the walk interns <name>_ADJ in a symbol's own package."
  (intern (format nil "~a%224%~d" (if (symbolp base) (symbol-name base) base) (incf *224-sc-counter*))
          :crisp-language))

;; src/autodiff.lisp
(defun %224-sc-members (instance-or-head)
  "Endeavour 224 scalarizer: the member name symbols of a struct -- an instance symbol
   (COMPLEX_FLOAT), a plain struct, or a struct TEMPLATE head (COMPLEX: from its def-struct)."
  (let ((def (and (symbolp instance-or-head) (find-struct-definition-by-name instance-or-head))))
    (cl:cond
      (def (mapcar #'first (crisp-struct-definition-members def)))
      ((%224-struct-template-p instance-or-head)
       (let ((td (find-if (lambda (td) (let ((b (template-data-body td)))
                                          (and (consp b) (%224-sc-name= (car b) "DEF-STRUCT"))))
                          (gethash instance-or-head *template-registry*))))
         (and td (loop for m in (cddr (template-data-body td))
                       when (and (consp m) (symbolp (first m))) collect (first m)))))
      (t nil))))

;; src/autodiff.lisp
(defun %224-sc-family (instance)
  "Endeavour 224 scalarizer: the family (template head, or the plain struct) of a struct INSTANCE."
  (let ((u (and instance (ignore-errors (unmangle-template-struct-name instance)))))
    (if (and (consp u) (symbolp (first u)) (%224-struct-template-p (first u))) (first u) instance)))

;; src/autodiff.lisp
(defun %224-sc-accessor (member)
  "Endeavour 224 scalarizer: the accessor m~ of MEMBER (in MEMBER's package, where it is defined)."
  (%soa-accessor-symbol member))

;; src/autodiff.lisp
(defun %224-sc-template-fn (f)
  "Endeavour 224 scalarizer: the template-data of F when F names a def-function TEMPLATE.  The first
   one: a user's with-template-type is registered again by the second compile pass, and the copies
   are the same definition."
  (when (and f (symbolp f))
    (find-if (lambda (td) (let ((b (template-data-body td)))
                            (and (consp b) (%224-sc-name= (car b) "DEF-FUNCTION"))))
             (gethash f *template-registry*))))

;; src/autodiff.lisp
(defun %224-sc-fn-signature (td)
  "Endeavour 224 scalarizer: (values PARAM-TYPES RETURN-TYPE) of a def-function template TD, from
   its (declare #'(types.. => ret))."
  (let* ((body (cdddr (template-data-body td)))
         (d (find-if (lambda (f) (and (consp f) (%224-sc-name= (car f) "DECLARE"))) body))
         (spec (and d (second d)))
         (inner (and (consp spec) (member (car spec) '(function cl:function)) (second spec)))
         (arrow (and (listp inner) (position-if (lambda (x) (%224-sc-name= x "=>")) inner))))
    (if arrow
        (values (subseq inner 0 arrow) (nth (1+ arrow) inner))
        (values nil nil))))

;; src/autodiff.lisp
(defun %224-sc-type-struct (type)
  "Endeavour 224 scalarizer: when TYPE (a declared param / return type, possibly with template
   params) is a struct, (values FAMILY-OR-INSTANCE MEMBERS); else NIL."
  (cl:cond
    ((and (consp type) (symbolp (first type)) (%224-struct-template-p (first type)))
     (values (first type) (%224-sc-members (first type))))
    ((and type (symbolp type) (%crisp-struct-type-p type))
     (values type (%224-sc-members type)))
    (t nil)))

;; src/autodiff.lisp
(defun %224-sc-operator-fn (op nargs struct-flags)
  "Endeavour 224 scalarizer: for an operator / math function OP with NARGS operands whose struct-
   ness is STRUCT-FLAGS (a family or NIL per operand), the S-<word> function symbol, as the forward
   dispatch (%224-try-struct-operator) picks it; NIL when OP is not one or no operand is a struct."
  (let ((word (cdr (assoc (symbol-name op) *224-struct-operator-words* :test #'string=)))
        (family (find-if #'identity struct-flags)))
    (when (and word family (<= nargs 2))
      (let ((kinds (mapcar (lambda (f) (if f :struct :scalar)) struct-flags))
            (word (if (and (= nargs 1) (string= (symbol-name op) "-")) "NEG" word)))
        (nth-value 0 (%224-struct-operator-function family word kinds))))))

;; src/autodiff.lisp
(defun %224-sc-kind (e env)
  "Endeavour 224 scalarizer: when expression E is struct-valued, (values MEMBERS INSTANCE) --
   INSTANCE the struct instance symbol when known (it decides T when inlining); else NIL.
   ENV: alist var -> (:members INSTANCE . ((m . sym)..)) or (:param INSTANCE)."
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
         (values (%224-sc-members s) (and (not (%224-struct-template-p s)) s)))))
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
               (values members (second (find-if #'first kinds)))))))))))

;; src/autodiff.lisp
(defun %224-sc-operator-fn-for (e kinds)
  "Endeavour 224 scalarizer: the S-<word> function of operator form E whose operand KINDS are
   (MEMBERS INSTANCE) lists (NIL for a scalar operand)."
  (let ((fams (mapcar (lambda (k) (and (first k)
                                       (or (and (second k) (%224-sc-family (second k)))
                                           *224-sc-unknown-family*)))
                      kinds)))
    (and (notany (lambda (f) (eq f :unknown)) fams)
         (%224-sc-operator-fn (car e) (length (rest e)) fams))))

;; src/autodiff.lisp
(defun %224-sc-let-env (bindings env)
  "Endeavour 224 scalarizer: ENV extended by LET BINDINGS -- each struct-valued 2-element binding
   as (:members INSTANCE . ((m . fresh)..)), the rest shadowed out (a scalar name hides a struct)."
  (dolist (b bindings env)
    (when (and (consp b) (symbolp (first b)) (consp (cdr b)) (null (cddr b)))
      (multiple-value-bind (members inst) (%224-sc-kind (second b) env)
        (setf env (acons (first b)
                         (and members (list* :members inst
                                             (mapcar (lambda (m) (cons m (%224-sc-fresh (format nil "~a.~a" (first b) m))))
                                                     members)))
                         env))))))

;; src/autodiff.lisp
(defun %224-sc-fold (e)
  "Endeavour 224 scalarizer: an arithmetic operator form with more than two operands folded left,
   (+ a b c) -> (+ (+ a b) c), as the forward dispatch folds it; any other form unchanged."
  (if (and (consp e) (symbolp (car e))
           (member (symbol-name (car e)) '("+" "-" "*" "/") :test #'string=)
           (> (length (rest e)) 2))
      (%224-sc-fold `(,(car e) (,(car e) ,(second e) ,(third e)) ,@(cdddr e)))
      e))

;; src/autodiff.lisp
(defun %224-sc-give-up (why &rest args)
  "Endeavour 224 scalarizer: abandon scalarization (the body is left unchanged)."
  (log:debug "224 scalarizer gives up: ~?" why args)
  (throw '%224-sc-give-up nil))

;; src/autodiff.lisp
(defun %224-sc-inline (f args env)
  "Endeavour 224 scalarizer: (f args..) with F a def-function template, as a LET binding fresh
   parameters to ARGS around F's body -- template params T bound to the struct arguments' element
   type (or the kernel's, *224-sc-default-t*).  ARGS are not scalarized here; the LET is."
  (let* ((td (%224-sc-template-fn f))
         (form (template-data-body td))
         (params (third form))
         (body (remove-if (lambda (x) (and (consp x) (%224-sc-name= (car x) "DECLARE"))) (cdddr form)))
         (tparams (template-data-parameters td))
         (tbind nil))
    (unless (= (length params) (length args))
      (%224-sc-give-up "~a takes ~d arguments, called with ~d" f (length params) (length args)))
    ;; T from the arguments' instances: (complex T) against (COMPLEX FLOAT)
    (multiple-value-bind (ptypes) (%224-sc-fn-signature td)
      (loop for pt in ptypes
            for a in args
            do (multiple-value-bind (m inst) (%224-sc-kind a env)
                 (when (and m inst (consp pt))
                   (let ((u (ignore-errors (unmangle-template-struct-name inst))))
                     (when (consp u)
                       (loop for p in (rest pt) for v in (rest u)
                             when (and (symbolp p) (member p tparams) (not (assoc p tbind)))
                               do (push (cons p v) tbind))))))))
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
(defun %224-sc-proj (e m env)
  "Endeavour 224 scalarizer: a scalar expression for member M of the struct-valued expression E."
  (cl:cond
    ((symbolp e)
     (let ((b (cdr (assoc e env))))
       (cl:cond
         ((eq (first b) :members)
          (or (cdr (assoc (symbol-name m) (cddr b) :key #'symbol-name :test #'string-equal))
              (%224-sc-give-up "no member ~a in ~a" m e)))
         ((eq (first b) :param) (list (%224-sc-accessor m) e))
         (t (%224-sc-give-up "~a is not a struct here" e)))))
    ((%224-sc-name= (car e) "~")
     (list (%224-sc-accessor m) (second e) (%224-sc-scal (third e) env)))
    ((%224-sc-name= (car e) "IF")
     `(,(car e) ,(%224-sc-scal (second e) env) ,(%224-sc-proj (third e) m env) ,(%224-sc-proj (fourth e) m env)))
    ((%224-sc-name= (car e) "LET")
     (let* ((env2 (%224-sc-let-env (second e) env)))
       `(,(car e) ,(%224-sc-bindings (second e) env env2)
         ,@(mapcar (lambda (f) (%224-sc-scal f env2)) (butlast (cddr e)))
         ,(%224-sc-proj (car (last e)) m env2))))
    ((and (> (length (symbol-name (car e))) 5) (string-equal "MAKE-" (subseq (symbol-name (car e)) 0 5)))
     (let ((v (loop for (k v) on (rest e) by #'cddr
                    when (and (keywordp k) (string-equal (symbol-name k) (symbol-name m))) return (list v))))
       (unless v (%224-sc-give-up "(~a ..) gives no :~a" (car e) m))
       (%224-sc-scal (first v) env)))
    ((not (eq (%224-sc-fold e) e)) (%224-sc-proj (%224-sc-fold e) m env))
    (t
     (let* ((kinds (mapcar (lambda (a) (multiple-value-list (%224-sc-kind a env))) (rest e)))
            (fn (if (assoc (symbol-name (car e)) *224-struct-operator-words* :test #'string=)
                    (%224-sc-operator-fn-for e kinds)
                    (car e))))
       (unless (and fn (%224-sc-template-fn fn))
         (%224-sc-give-up "cannot inline (~a ..)" (car e)))
       (%224-sc-proj (%224-sc-inline fn (rest e) env) m env)))))

;; src/autodiff.lisp
(defun %224-sc-bindings (bindings env env2)
  "Endeavour 224 scalarizer: LET BINDINGS rewritten -- a struct-valued (v e) becomes one binding per
   member, (v.m (proj e m)), in member order; the rest are scalarized.  ENV is before the LET, ENV2
   after (%224-sc-let-env, whose fresh member names are used).  Crisp's LET is sequential, so each
   binding sees the ones before it: the projection of binding k uses the env up to k."
  (let ((out nil) (cur env))
    (dolist (b bindings (nreverse out))
      (if (and (consp b) (symbolp (first b)) (consp (cdr b)) (null (cddr b)))
          (let ((entry (assoc (first b) env2)))
            (if (and entry (eq (second entry) :members))
                (dolist (ms (cdddr entry))
                  (push (list (cdr ms) (%224-sc-proj (second b) (car ms) cur)) out))
                (push (list (first b) (%224-sc-scal (second b) cur)) out))
            (setf cur (cons entry cur)))
          (push (%224-sc-scal b cur) out)))))

;; src/autodiff.lisp
(defun %224-sc-scal (form env)
  "Endeavour 224 scalarizer: FORM with its struct values scalarized (see the section comment)."
  (cl:cond
    ((atom form)
     (when (and form (symbolp form) (eq (second (assoc form env)) :members))
       (%224-sc-give-up "struct ~a used whole" form))
     form)
    ((not (symbolp (car form))) (mapcar (lambda (f) (%224-sc-scal f env)) form))
    ((member (symbol-name (car form)) '("QUOTE" "DECLARE" "FUNCTION") :test #'string-equal) form)
    ;; (m~ x) on a struct value -> its member
    ((and (= (length form) 2)
          (let ((n (symbol-name (car form)))) (and (> (length n) 1) (cl:char= (cl:char n (1- (length n))) #\~)))
          (%224-sc-kind (second form) env))
     (%224-sc-proj (second form) (make-symbol (string-right-trim "~" (symbol-name (car form)))) env))
    ((%224-sc-name= (car form) "LET")
     (let ((env2 (%224-sc-let-env (second form) env)))
       `(,(car form) ,(%224-sc-bindings (second form) env env2)
         ,@(mapcar (lambda (f) (%224-sc-scal f env2)) (cddr form)))))
    ;; (set! (~ av i) struct) -> one set! per member
    ((and (%224-sc-name= (car form) "SET!") (consp (second form))
          (%224-sc-name= (car (second form)) "~") (symbolp (second (second form)))
          (assoc (second (second form)) *224-sc-aos*))
     (let* ((place (second form))
            (members (%224-sc-members (cdr (assoc (second place) *224-sc-aos*)))))
       `(progn ,@(mapcar (lambda (m) `(set! (,(%224-sc-accessor m) ,(second place) ,(%224-sc-scal (third place) env))
                                            ,(%224-sc-proj (third form) m env)))
                         members))))
    ;; a call on a struct value that returns a scalar: inline it
    ((and (some (lambda (a) (%224-sc-kind a env)) (rest form))
          (not (eq (%224-sc-fold form) form)))
     (%224-sc-scal (%224-sc-fold form) env))
    ((and (some (lambda (a) (%224-sc-kind a env)) (rest form))
          (not (%224-sc-name= (car form) "SET!")))
     (let* ((kinds (mapcar (lambda (a) (multiple-value-list (%224-sc-kind a env))) (rest form)))
            (fn (if (assoc (symbol-name (car form)) *224-struct-operator-words* :test #'string=)
                    (%224-sc-operator-fn-for form kinds)
                    (car form))))
       (unless (and fn (%224-sc-template-fn fn))
         (%224-sc-give-up "a struct is passed to (~a ..), which cannot be inlined" (car form)))
       (%224-sc-scal (%224-sc-inline fn (rest form) env) env)))
    (t (cons (car form) (mapcar (lambda (f) (%224-sc-scal f env)) (rest form))))))

;; src/autodiff.lisp
(defun %224-scalarize-struct-values (body params types)
  "Endeavour 224 (D5): the backward pass's BODY with every struct value scalarized (see the section
   comment), or BODY unchanged when nothing in it is a struct value or something cannot be
   scalarized.  PARAMS / TYPES: the kernel's parameters and their (canonicalized) types; a by-value
   struct parameter stays whole (the shadow machinery owns it) and is read with (m~ z)."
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
         (families (remove-duplicates (mapcar #'%224-sc-family instances)))
         (*224-sc-unknown-family* (if (= (length families) 1) (first families) :unknown))
         (*224-sc-counter* 0))
    (if (null instances)
        body
        (let ((result (catch '%224-sc-give-up
                        (list (mapcar (lambda (f) (%224-sc-scal f struct-params)) body)))))
          (if result
              (progn (log:info "224: struct values scalarized for the backward pass") (first result))
              body)))))

;; src/macros.lisp -- supersedes the endeavour 224 wrappers above.  To fold: at the top of
;; %generate-backward-kernel-ast, rebind signature-types to the canonicalized types and raw-body to
;; the scalarized body, and bind *224-backward-inputs*, as below.
(defun %generate-backward-kernel-ast (name params signature-types raw-body)
  "Endeavour 224 wrapper: canonicalizes SIGNATURE-TYPES (%224-canonicalize-instance-types) -- each
   def-struct template instance instantiated on demand, given its shadow, and named by its
   instance symbol -- rewrites (m~ (~ av i)) on a vector of structs AV to (m~ av i)
   (%224-inline-aos-member-reads), scalarizes struct values (%224-scalarize-struct-values), and
   builds the backward kernel as before, with *224-backward-inputs* bound to its inputs."
  (let* ((canon (mapcar #'%224-canonicalize-instance-types signature-types))
         (aos (loop for p in params
                    for ty in canon
                    for parts = (and p (symbolp p) (%224-aos-parts ty))
                    when parts collect (cons p (first parts))))
         (body (if aos
                   (mapcar (lambda (f) (%224-inline-aos-member-reads f aos)) raw-body)
                   raw-body))
         (body (%224-scalarize-struct-values body params canon)))
    (unless (equal canon signature-types)
      (log:info "224: backward kernel ~a: signature types ~s -> ~s" name signature-types canon))
    (when aos
      (log:info "224: backward kernel ~a: vector-of-struct parameters ~s" name aos))
    (let ((*224-backward-inputs* (nth-value 0 (%split-kernel-inputs-outputs params canon))))
      (funcall *224-orig-generate-backward-kernel-ast* name params canon body))))

;;; ---- Endeavour 224 (BUG 196): a template struct instance named in a signature is instantiated ----
;;; (vector (complex float) ..) as a parameter, with no gen-complex and no other use, left
;;; COMPLEX_FLOAT unregistered: (imag~ zs i) was "Unsupported form", a template function over it
;;; failed.  The declared types are where an instance is first named, so instantiate it there.

;; src/environment.lisp
(defun %224-signature-type-forms (form)
  "Endeavour 224: the declared parameter and return types of a def-function / def-kernel FORM, from
   its (declare #'(types.. => ret)) or (declare (function (..))); NIL when it declares none."
  (let* ((body (cdddr form))
         (decls (loop for f in body while (and (consp f) (symbolp (car f)) (string-equal (symbol-name (car f)) "DECLARE"))
                      append (rest f))))
    (loop for d in decls
          when (and (consp d) (member (car d) '(function cl:function)) (listp (second d)))
            append (remove-if (lambda (x) (and (symbolp x) (or (string= (symbol-name x) "=>")
                                                                 (cl:char= (cl:char (symbol-name x) 0) #\&))))
                              (second d)))))

;; src/environment.lisp
(defun %224-instantiate-signature-structs (form)
  "Endeavour 224 (BUG 196): instantiates every def-struct template instance (complex float) that
   appears anywhere in FORM's declared types -- a parameter itself, or the element of a vector,
   tensor, cell or soa-vector -- so its accessors exist when the body uses them.  An instance whose
   parameters are not all known types (a template's own T) is left alone."
  (labels ((walk (ty)
             (when (consp ty)
               (when (and (symbolp (first ty)) (%224-struct-template-p (first ty)) (rest ty)
                          (every (lambda (p) (or (integerp p) (consp p)
                                                 (and (symbolp p) (not (keywordp p))
                                                      (or (gethash p *crisp-types*) (ignore-errors (valid-basic-type-p p))))))
                                 (rest ty)))
                 (handler-case (%224-ensure-struct-instance ty)
                   (error (e) (log:debug "224 (BUG 196): ~s not instantiated: ~a" ty e))))
               (dolist (x (rest ty)) (walk x)))))
    (dolist (ty (%224-signature-type-forms form))
      (walk ty))))

;; src/environment.lisp
(defvar *224-orig-register-function-signature* (fdefinition 'register-function-signature)
  "Endeavour 224: register-function-signature as src defines it (wrapped below).")

;; src/environment.lisp -- a wrapper.  To fold: call (%224-instantiate-signature-structs form) at the
;; top of register-function-signature, after %refuse-operator-definition.
(defun register-function-signature (form location)
  "Endeavour 224 wrapper (BUG 196): instantiates the template struct instances FORM's declared types
   name (%224-instantiate-signature-structs), then registers the signature as before."
  (when (and (consp form) (symbolp (car form))
             (member (symbol-name (car form)) '("DEF-FUNCTION" "DEF-KERNEL" "DEF-KERNEL-EXACT") :test #'string-equal))
    (%224-instantiate-signature-structs form))
  (funcall *224-orig-register-function-signature* form location))

;; src/macros.lisp
(defvar *224-orig-validate-kernel-parameters* (fdefinition '%validate-kernel-parameters)
  "Endeavour 224: %validate-kernel-parameters as src defines it (wrapped below).")

;; src/macros.lisp -- a wrapper.  To fold: instantiate at the top of %validate-kernel-parameters.
(defun %validate-kernel-parameters (params type-map name)
  "Endeavour 224 wrapper (BUG 196): a def-kernel reaches register-function-signature already exploded
   into pointers and integers, so its declared types are walked here, where the def-kernel macro
   still has them (TYPE-MAP: param -> type): every template struct instance in them is instantiated
   (%224-instantiate-signature-structs), then the parameters are validated as before."
  (%224-instantiate-signature-structs
   `(def-function ,name () (declare #'(,@(loop for p in params
                                               for ty = (and (symbolp p) (gethash p type-map))
                                               when ty collect ty)
                                        => nil))))
  (funcall *224-orig-validate-kernel-parameters* params type-map name))

;;; ---- Endeavour 224: pow / atan2 codegen looks the operand type up by name ----
;;; (atan2 (imag~ z) (real~ z)): the left operand is an accessor CALL, whose type is the return-type
;;; list (FLOAT); (gethash '(FLOAT) *crisp-types*) was NIL and codegen died with "NIL is not of type
;;; CRISP-TYPE".  (phase z) is that call.  Any pow / atan2 whose left operand is a call did this.

;; src/codegen.lisp
(defun %224-crisp-type-by-name (name)
  "Endeavour 224: the *crisp-types* entry of type NAME -- by symbol, else by name (package-blind),
   else through its alias.  A one-element list, a call's return-type list such as (FLOAT) from an
   accessor call, is its element.  NIL when there is none."
  (when (and (consp name) (null (rest name))) (setf name (first name)))
  (or (gethash name *crisp-types*)
      (and (symbolp name)
           (block scan
             (maphash (lambda (k v)
                        (when (and (symbolp k) (string= (symbol-name k) (symbol-name name)))
                          (return-from scan v)))
                      *crisp-types*)
             nil))
      (let ((r (ignore-errors (resolve-type-alias name))))
        (and r (not (eq r name)) (symbolp r) (gethash r *crisp-types*)))))

;; src/codegen.lisp -- a new macro (the src def-binary-math-codegen with the lookup above); to fold,
;; change def-binary-math-codegen itself and drop this one.
(defmacro %224-def-binary-math-codegen (node-type intrinsic-name &optional native-name libdevice-base libdevice-fast-base)
  "Endeavor 128: codegen for a binary FP math intrinsic (pow, atan2).
   Endeavour 224: the operand type is looked up by NAME (%224-crisp-type-by-name) -- in a template
   instance a member's FLOAT can be another package's symbol, and the EQ lookup gave NIL. Precise
   `llvm.*` under ieee; SPV fast f32 -> NATIVE-NAME (native_powr, base>=0); PTX ->
   libdevice LIBDEVICE-BASE; PTX fast f32 -> LIBDEVICE-FAST-BASE. See %math-call-name."
  `(defmethod generate-node-ir ((node ,node-type) builder module var-env di-builder di-scope location-map)
     ,(format nil "Generates IR for ~a (~a; SPV-fast ~a; PTX ~a; PTX-fast ~a)." node-type intrinsic-name (or native-name "n/a") (or libdevice-base "n/a") (or libdevice-fast-base "n/a"))
     (multiple-value-bind (lhs-val lhs-loc) (generate-node-ir (slot-value node 'left-arg) builder module var-env di-builder di-scope location-map)
       (declare (ignore lhs-loc))
       (multiple-value-bind (rhs-val rhs-loc) (generate-node-ir (slot-value node 'right-arg) builder module var-env di-builder di-scope location-map)
         (declare (ignore rhs-loc))
         (let* ((arg-type-name (semantic-node-type (slot-value node 'left-arg)))
                (arg-crisp-type (%224-crisp-type-by-name arg-type-name))
                (arg-llvm-type (crisp-type-to-llvm-type arg-type-name module))
                (call-name (%math-call-name ,intrinsic-name ,native-name ,libdevice-base ,libdevice-fast-base
                                            2 (crisp-type-size arg-crisp-type))))
           (flet ((mk-param-array ()
                    (let ((arr (cffi:foreign-alloc 'llvm-type-ref :count 2)))
                      (setf (cffi:mem-aref arr 'llvm-type-ref 0) arg-llvm-type)
                      (setf (cffi:mem-aref arr 'llvm-type-ref 1) arg-llvm-type)
                      arr)))
             (let ((f (llvm-get-named-function module call-name)))
               (when (cffi:null-pointer-p f)
                     (setf f (llvm-add-function module call-name
                                                (llvm-function-type arg-llvm-type (mk-param-array) 2 nil))))
               (let* ((args-array (cffi:foreign-alloc 'llvm-value-ref :count 2))
                      (_  (setf (cffi:mem-aref args-array 'llvm-value-ref 0) lhs-val))
                      (__ (setf (cffi:mem-aref args-array 'llvm-value-ref 1) rhs-val))
                      (inst (%apply-precision-fmf
                             (llvm-build-call2 builder
                                               (llvm-function-type arg-llvm-type (mk-param-array) 2 nil)
                                               f args-array 2 "math_tmp")))
                      (di-location (%attach-debug-loc inst node module di-builder di-scope location-map)))
                 (declare (ignore _ __))
                 (values inst di-location)))))))))

;; src/codegen.lisp
(%224-def-binary-math-codegen semantic-pow   "llvm.pow"   "native_powr" "__nv_pow"   "__nv_fast_pow")
;; src/codegen.lisp
(%224-def-binary-math-codegen semantic-atan2 "llvm.atan2" nil           "__nv_atan2")

;;; ---- Endeavour 224 (BUG 197): unary minus differentiated with the wrong sign ----

;; src/autodiff.lisp
(defun %handle-math-and-trig-backward (v expr emit-fn local-adj-fn adjoint-map)
  "Handles mathematical operations (+, -, *, /) and trigonometric functions (sin, cos).
   BUG 197 (endeavour 224): unary (- a) has its own rule, d/da = -1."
  (flet ((local-adj (x) (funcall local-adj-fn x))
         (emit (x) (funcall emit-fn x)))
    (cond
     ((eq (car expr) '+)
       (let ((a (cadr expr)) (b (caddr expr)))
         (when (symbolp a) (emit `(set! ,(local-adj a) (+ ,(local-adj a) ,(local-adj v)))))
         ;; BUG 197: a unary (+ a) has no b -- and NIL is a SYMBOL, so it minted nil_adj.
         (when (and b (symbolp b)) (emit `(set! ,(local-adj b) (+ ,(local-adj b) ,(local-adj v)))))
         t))
     ;; BUG 197: unary minus, (- a): d/da = -1.  It used to take the binary branch with b = NIL
     ;; (a symbol): a got +v_adj -- the WRONG SIGN -- and a phantom nil_adj got -v_adj.
     ((and (eq (car expr) '-) (null (cddr expr)))
       (let ((a (cadr expr)) (v-adj (local-adj v)))
         (when (symbolp a) (emit `(set! ,(local-adj a) (+ ,(local-adj a) (* -1.0 ,v-adj)))))
         t))
     ((eq (car expr) '-)
       (let* ((a (cadr expr)) (b (caddr expr)) (v-adj (local-adj v)))
         (when (symbolp a) (emit `(set! ,(local-adj a) (+ ,(local-adj a) ,v-adj))))
         (when (and b (symbolp b)) (emit `(set! ,(local-adj b) (+ ,(local-adj b) (* -1.0 ,v-adj)))))
         t))
     ((eq (car expr) '*)
       (let* ((a (cadr expr)) (b (caddr expr)) (v-adj (local-adj v)))
         (when (symbolp a) (emit `(set! ,(local-adj a) (+ ,(local-adj a) (* ,b ,v-adj)))))
         (when (symbolp b) (emit `(set! ,(local-adj b) (+ ,(local-adj b) (* ,a ,v-adj)))))
         t))
     ((eq (car expr) '/)
       (let* ((a (cadr expr)) (b (caddr expr)) (v-adj (local-adj v)))
         (when (symbolp a) (emit `(set! ,(local-adj a) (+ ,(local-adj a) (* (/ 1.0 ,b) ,v-adj)))))
         (when (symbolp b) (emit `(set! ,(local-adj b) (+ ,(local-adj b) (* (* -1.0 (/ ,a (* ,b ,b))) ,v-adj)))))
         t))
     ((eq (car expr) 'sin)
       (let* ((a (cadr expr)) (v-adj (local-adj v)))
         (when (symbolp a)
               (let* ((a-adj (local-adj a))
                      (cos-a (intern (format nil "~a_COS" (symbol-name a)) (symbol-package a))))
                 (setf (gethash cos-a adjoint-map) cos-a)
                 (emit `(set! ,cos-a (cos ,a)))
                 (emit `(set! ,a-adj (+ ,a-adj (* ,cos-a ,v-adj)))))
               t)))
     ((eq (car expr) 'cos)
       (let* ((a (cadr expr)) (v-adj (local-adj v)))
         (when (symbolp a)
               (let* ((a-adj (local-adj a))
                      (sin-a (intern (format nil "~a_SIN" (symbol-name a)) (symbol-package a))))
                 (setf (gethash sin-a adjoint-map) sin-a)
                 (emit `(set! ,sin-a (sin ,a)))
                 (emit `(set! ,a-adj (+ ,a-adj (* (* ,sin-a -1.0) ,v-adj)))))
               t)))
     ;; Endeavor 128: transcendental derivatives. The derivative sub-expressions are
     ;; plain forward ops in the backward kernel (recomputed from the primal input),
     ;; not re-differentiated. asin/acos use pow(1-a^2, -0.5) rather than a sqrt op,
     ;; which isn't wired.
     ((eq (car expr) 'exp)   ; d/da exp(a) = exp(a)
       (let* ((a (cadr expr)) (v-adj (local-adj v)))
         (when (symbolp a)
               (emit `(set! ,(local-adj a) (+ ,(local-adj a) (* (exp ,a) ,v-adj)))))
         t))
     ((eq (car expr) 'log)   ; d/da log(a) = 1/a
       (let* ((a (cadr expr)) (v-adj (local-adj v)))
         (when (symbolp a)
               (emit `(set! ,(local-adj a) (+ ,(local-adj a) (* (/ 1.0 ,a) ,v-adj)))))
         t))
     ((eq (car expr) 'log2)  ; d/da log2(a) = 1/(a*ln2) = log2(e)/a
       (let* ((a (cadr expr)) (v-adj (local-adj v)))
         (when (symbolp a)
               (emit `(set! ,(local-adj a) (+ ,(local-adj a) (* (/ 1.4426950408889634 ,a) ,v-adj)))))
         t))
     ((eq (car expr) 'tan)   ; d/da tan(a) = 1 + tan^2(a)
       (let* ((a (cadr expr)) (v-adj (local-adj v)))
         (when (symbolp a)
               (emit `(set! ,(local-adj a) (+ ,(local-adj a) (* (+ 1.0 (* (tan ,a) (tan ,a))) ,v-adj)))))
         t))
     ((eq (car expr) 'asin)  ; d/da asin(a) = 1/sqrt(1-a^2) = (1-a^2)^-0.5
       (let* ((a (cadr expr)) (v-adj (local-adj v)))
         (when (symbolp a)
               (emit `(set! ,(local-adj a) (+ ,(local-adj a) (* (pow (- 1.0 (* ,a ,a)) -0.5) ,v-adj)))))
         t))
     ((eq (car expr) 'acos)  ; d/da acos(a) = -1/sqrt(1-a^2)
       (let* ((a (cadr expr)) (v-adj (local-adj v)))
         (when (symbolp a)
               (emit `(set! ,(local-adj a) (+ ,(local-adj a) (* (* -1.0 (pow (- 1.0 (* ,a ,a)) -0.5)) ,v-adj)))))
         t))
     ((eq (car expr) 'atan)  ; d/da atan(a) = 1/(1+a^2)
       (let* ((a (cadr expr)) (v-adj (local-adj v)))
         (when (symbolp a)
               (emit `(set! ,(local-adj a) (+ ,(local-adj a) (* (/ 1.0 (+ 1.0 (* ,a ,a))) ,v-adj)))))
         t))
     ((eq (car expr) 'pow)   ; v = a^b: d/da = b*a^(b-1); d/db = a^b*log(a)
       (let* ((a (cadr expr)) (b (caddr expr)) (v-adj (local-adj v)))
         (when (symbolp a)
               (emit `(set! ,(local-adj a) (+ ,(local-adj a) (* (* ,b (pow ,a (- ,b 1.0))) ,v-adj)))))
         (when (symbolp b)
               (emit `(set! ,(local-adj b) (+ ,(local-adj b) (* (* (pow ,a ,b) (log ,a)) ,v-adj)))))
         t))
     ((eq (car expr) 'atan2) ; v = atan2(y,x): d/dy = x/(x^2+y^2); d/dx = -y/(x^2+y^2)
       (let* ((y (cadr expr)) (x (caddr expr)) (v-adj (local-adj v)))
         (when (symbolp y)
               (emit `(set! ,(local-adj y) (+ ,(local-adj y) (* (/ ,x (+ (* ,x ,x) (* ,y ,y))) ,v-adj)))))
         (when (symbolp x)
               (emit `(set! ,(local-adj x) (+ ,(local-adj x) (* (/ (* -1.0 ,y) (+ (* ,x ,x) (* ,y ,y))) ,v-adj)))))
         t))
     (t nil))))

;;; ---- Endeavour 224: unary math codegen (sin cos exp log log2 tan asin acos atan) looks the
;;; operand type up by name, as pow / atan2 now do: (exp (real~ z)) has an accessor CALL as its
;;; operand, typed (FLOAT), and the EQ lookup gave NIL -- "NIL is not of type CRISP-TYPE". ----

;; src/codegen.lisp -- a new macro (the src def-unary-math-codegen with %224-crisp-type-by-name); to
;; fold, change def-unary-math-codegen itself and drop this one.
(defmacro %224-def-unary-math-codegen (node-type intrinsic-name &optional native-name libdevice-base libdevice-fast-base)
  "Codegen for a unary FP math intrinsic. INTRINSIC-NAME is the precise `llvm.*`
   used under ieee (and for f64 / generic). NATIVE-NAME (SPV fast f32), LIBDEVICE-BASE
   (PTX) and LIBDEVICE-FAST-BASE (PTX fast f32) select alternate callees; see
   %math-call-name."
  `(defmethod generate-node-ir ((node ,node-type) builder module var-env di-builder di-scope location-map)
     ,(format nil "Generates IR for ~a (~a; SPV-fast ~a; PTX ~a; PTX-fast ~a)." node-type intrinsic-name (or native-name "n/a") (or libdevice-base "n/a") (or libdevice-fast-base "n/a"))
     (multiple-value-bind (arg-val arg-loc) (generate-node-ir (slot-value node 'arg) builder module var-env di-builder di-scope location-map)
       (declare (ignore arg-loc))
       (let* ((arg-type-name (semantic-node-type (slot-value node 'arg)))
              (arg-crisp-type (%224-crisp-type-by-name arg-type-name))
              (arg-llvm-type (crisp-type-to-llvm-type arg-type-name module))
              (call-name (%math-call-name ,intrinsic-name ,native-name ,libdevice-base ,libdevice-fast-base
                                          1 (crisp-type-size arg-crisp-type))))
         (flet ((mk1 () (let ((arr (cffi:foreign-alloc 'llvm-type-ref :count 1)))
                          (setf (cffi:mem-aref arr 'llvm-type-ref 0) arg-llvm-type)
                          arr)))
           (let ((f (llvm-get-named-function module call-name)))
             (when (cffi:null-pointer-p f)
                   (setf f (llvm-add-function module call-name
                                              (llvm-function-type arg-llvm-type (mk1) 1 nil))))
             (let* ((args-array (cffi:foreign-alloc 'llvm-value-ref :count 1))
                    (_ (setf (cffi:mem-aref args-array 'llvm-value-ref 0) arg-val))
                    ;; FMF under fast: no-op for native (already fast), but lets the
                    ;; precise-fallback ones (asin/acos/atan) hint approximation.
                    (inst (%apply-precision-fmf
                           (llvm-build-call2 builder
                                             (llvm-function-type arg-llvm-type (mk1) 1 nil)
                                             f args-array 1 "math_tmp")))
                    (di-location (%attach-debug-loc inst node module di-builder di-scope location-map)))
               (declare (ignore _))
               (values inst di-location))))))))

;;                        node          llvm.*      SPV-fast(native_*)  PTX(__nv_*)  PTX-fast(__nv_fast_*)

;; src/codegen.lisp
(%224-def-unary-math-codegen semantic-sin  "llvm.sin"  "native_sin"  "__nv_sin"  "__nv_fast_sin")
;; src/codegen.lisp
(%224-def-unary-math-codegen semantic-cos  "llvm.cos"  "native_cos"  "__nv_cos"  "__nv_fast_cos")
;; src/codegen.lisp
(%224-def-unary-math-codegen semantic-exp  "llvm.exp"  "native_exp"  "__nv_exp"  "__nv_fast_exp")
;; src/codegen.lisp
(%224-def-unary-math-codegen semantic-log  "llvm.log"  "native_log"  "__nv_log"  "__nv_fast_log")
;; src/codegen.lisp
(%224-def-unary-math-codegen semantic-log2 "llvm.log2" "native_log2" "__nv_log2" "__nv_fast_log2")
;; src/codegen.lisp
(%224-def-unary-math-codegen semantic-tan  "llvm.tan"  "native_tan"  "__nv_tan"  "__nv_fast_tan")
;; src/codegen.lisp
(%224-def-unary-math-codegen semantic-asin "llvm.asin" nil "__nv_asin")
;; src/codegen.lisp
(%224-def-unary-math-codegen semantic-acos "llvm.acos" nil "__nv_acos")
;; src/codegen.lisp
(%224-def-unary-math-codegen semantic-atan "llvm.atan" nil "__nv_atan")

;;; ---- Endeavour 224: a template struct's constructor wrapper is compiled when it can be ----
;;; (make-complex :real .. :imag ..) inside a function resolves to MAKE-COMPLEX_FLOAT_WRAPPER, and
;;; both template instantiation paths evaluated every _WRAPPER and never compiled it -- right for a
;;; wrapper with compile-time fields (a type-spec maps to void, illegal as a parameter), wrong for
;;; one without: the module DECLARED make_complex_float_wrapper and never defined it (L0:
;;; ZE_RESULT_ERROR_INVALID_MODULE_UNLINKED).  Never seen before, because no template struct was
;;; ever constructed inside a function on metal (compiled IR with a declaration still "compiles").

;; src/templates.lisp
(defun %224-wrapper-has-ct-params-p (form)
  "Endeavour 224: T when the constructor wrapper def-function FORM has a compile-time (:c-t)
   parameter -- one that cannot be an LLVM parameter, so the wrapper must not be compiled."
  (some (lambda (p) (and (consp p) (eq (third p) :c-t))) (third form)))

;; src/types/validation.lisp
(defun %instantiate-template-if-needed (base-type template-args mangled-name)
  "Helper: Attempts to instantiate a template if not already instantiated.
   Returns T if template exists/instantiated successfully, NIL otherwise.
   FIX3: Use (and *compiler-session* (compiler-session-module *compiler-session*))
   instead of (boundp '*current-module*) — the latter always returns NIL because
   *current-module* is a define-symbol-macro, not a defvar special variable.
   Endeavour 224: a constructor _WRAPPER with no compile-time fields is compiled like any function."
  (declare (ignore mangled-name))
  (let ((templates (or (gethash base-type *template-registry*)
                          (let ((found nil))
                            (maphash (lambda (k v)
                                       (when (and (symbolp k)
                                                     (string-equal (symbol-name k)
                                                                   (symbol-name base-type)))
                                         (setf found v)))
                                     *template-registry*)
                            found))))
    (cond
      ;; No templates found for this base type
      ((null templates) nil)

      ;; Template instantiator not available
      ((not (and (boundp '*template-instantiator-fn*)
                 *template-instantiator-fn*))
       (log:warn "Template instantiator not bound/found")
       nil)

      ;; Instantiate the template
      (t
       (funcall *template-instantiator-fn* base-type template-args
         (lambda (form loc)
           (declare (ignore loc))
           ;; Skip the constructor _WRAPPER function when compiling to IR.
           ;; The wrapper has compile-time fields (e.g. type-spec) whose LLVM
           ;; mapping is void — valid as return type but INVALID as a parameter.
           ;; The wrapper is never called at GPU runtime, so it needs no IR body.
           ;; We still eval it so the overload gets registered in *function-table*.
           (let ((is-wrapper
                  (and (consp form)
                       (symbolp (car form))
                       (string-equal (symbol-name (car form)) "DEF-FUNCTION")
                       (symbolp (second form))
                       (search "_WRAPPER" (symbol-name (second form))
                               :test #'char-equal)
                       ;; Endeavour 224: only a wrapper WITH compile-time fields is skipped.
                       (%224-wrapper-has-ct-params-p form))))
             (if (and (not is-wrapper)
                      *compiler-session*
                      (compiler-session-module *compiler-session*))
                 (compile-toplevel-form form nil
                                        *current-module*
                                        *current-builder*
                                        *current-di-builder*
                                        *current-di-compile-unit*
                                        *current-location-map*)
                 (eval form)))))
       ;; Return T if template was found and instantiated
       t))))

;; src/templates.lisp
(defun ensure-template-instantiation (name explicit-arg-types compiler-callback)
  "Called by the compiler to auto-instantiate templates.
   compiler-callback is (lambda (form location) ...).
   Fixed: is-compiling now uses *compiler-session* instead of boundp on symbol-macro.
   ADV-005: a keyword literal's singleton type (keyword :k) stands for the enumeration that
   holds :k (see %keyword-literal-type->enum)."
  ;; ADV-005: map keyword-literal argument types to their enumeration first.  Only the
  ;; instantiation path does this; direct overload resolution still sees (keyword :k).
  (let ((mapped (mapcar #'%keyword-literal-type->enum explicit-arg-types)))
    (unless (equal mapped explicit-arg-types)
      (log:debug "ensure-template-instantiation ~a: keyword args ~s -> ~s" name explicit-arg-types mapped))
    (setf explicit-arg-types mapped))
  ;; If the explicit args contain nil (e.g. an incomplete storage-handle type
  ;; spec like (tensor int 1 nil :last)), skip instantiation.  Such args
  ;; represent unresolved polymorphic slots; instantiation here would call
  ;; validate-template-arg with nil for a typed slot and crash.  The kernel-
  ;; rooted call chain will eventually arrive with concrete types.
  (when (some #'null explicit-arg-types)
    (log:debug "ensure-template-instantiation: skipping ~a — nil in args ~a"
               name explicit-arg-types)
    (return-from ensure-template-instantiation nil))
  (let* ((templates (gethash name *template-registry*))
         (struct-name (%resolve-template-name name))
         (templates (or templates (when struct-name (gethash struct-name *template-registry*))))
         (match-sets nil))

    (setf match-sets (try-infer-template-types (or struct-name name) explicit-arg-types))

    (unless match-sets
      (loop for tmpl in templates
            for params = (template-data-parameters tmpl)
            do (when (= (length explicit-arg-types) (length params))
                     (push (list tmpl explicit-arg-types) match-sets))))

    (let ((did-work nil))
      (loop for (tmpl inferred-types) in match-sets do
              (let* ((key          (cons (template-data-name tmpl) inferred-types))
                     (status       (gethash key *instantiated-templates*))
                     ;; FIX: *current-module* is a symbol-macro, not defvar.
                     ;; (boundp '*current-module*) always NIL.  Check the session directly.
                     (is-compiling (and *compiler-session*
                                        (compiler-session-module *compiler-session*))))

                (when (%should-instantiate-template key status is-compiling)
                      (log:info "Auto-specializing template ~a for types ~a (Status: ~a, Is-Compiling: ~a)"
                                name inferred-types status is-compiling)

                      (let ((instantiated-code (instantiate-template tmpl inferred-types)))
                        (flet ((run-instantiated-forms ()
                                 (loop for form in (rest instantiated-code)
                                       do (let ((is-wrapper
                                                 ;; _WRAPPER functions have c-t fields typed as type-spec/address-space/etc
                                                 ;; which map to void in LLVM — illegal as parameter types.
                                                 ;; Eval them to register overloads; never compile to IR.
                                                 (and (consp form)
                                                      (symbolp (car form))
                                                      (string-equal (symbol-name (car form)) "DEF-FUNCTION")
                                                      (symbolp (second form))
                                                      (search "_WRAPPER" (symbol-name (second form))
                                                              :test #'char-equal)
                                                      ;; Endeavour 224: only one WITH c-t fields.
                                                      (%224-wrapper-has-ct-params-p form))))
                                            (if (and is-compiling (not is-wrapper))
                                                (funcall compiler-callback form nil)
                                                (eval form))))))
                          ;; BUG 022: an :analyzed template is instantiated a SECOND time once
                          ;; compilation starts, so its functions reach IR.  That re-runs the same
                          ;; def-struct in the same compilation and redefines its MAKE-* macros with
                          ;; identical definitions -- one SBCL warning each.  Muffle exactly those;
                          ;; a first instantiation still warns, so a real collision stays visible.
                          (if (eq status :analyzed)
                              (progn
                                (log:debug "ensure-template-instantiation ~a: compile pass re-run, muffling redefinition warnings"
                                           name)
                                (handler-bind ((sb-kernel:redefinition-warning #'muffle-warning))
                                  (run-instantiated-forms)))
                              (run-instantiated-forms)))

                        (setf (gethash key *instantiated-templates*) (if is-compiling :compiled :analyzed))
                        (setf did-work t)))))
      did-work)))

;;; ---- Endeavour 224: the scalarizer names an accessed member in its accessor's package ----
;; src/autodiff.lisp
(defun %224-sc-scal (form env)
  "Endeavour 224 scalarizer: FORM with its struct values scalarized (see the section comment).
   (Supersedes the copy above: the member of (m~ x) is named in m~'s own package -- an uninterned
   one made (m~ z) on a by-value struct parameter intern its accessor in package NIL.)"
  (cl:cond
    ((atom form)
     (when (and form (symbolp form) (eq (second (assoc form env)) :members))
       (%224-sc-give-up "struct ~a used whole" form))
     form)
    ((not (symbolp (car form))) (mapcar (lambda (f) (%224-sc-scal f env)) form))
    ((member (symbol-name (car form)) '("QUOTE" "DECLARE" "FUNCTION") :test #'string-equal) form)
    ;; (m~ x) on a struct value -> its member
    ((and (= (length form) 2)
          (let ((n (symbol-name (car form)))) (and (> (length n) 1) (cl:char= (cl:char n (1- (length n))) #\~)))
          (%224-sc-kind (second form) env))
     (%224-sc-proj (second form)
                   (intern (string-right-trim "~" (symbol-name (car form))) (symbol-package (car form)))
                   env))
    ((%224-sc-name= (car form) "LET")
     (let ((env2 (%224-sc-let-env (second form) env)))
       `(,(car form) ,(%224-sc-bindings (second form) env env2)
         ,@(mapcar (lambda (f) (%224-sc-scal f env2)) (cddr form)))))
    ;; (set! (~ av i) struct) -> one set! per member
    ((and (%224-sc-name= (car form) "SET!") (consp (second form))
          (%224-sc-name= (car (second form)) "~") (symbolp (second (second form)))
          (assoc (second (second form)) *224-sc-aos*))
     (let* ((place (second form))
            (members (%224-sc-members (cdr (assoc (second place) *224-sc-aos*)))))
       `(progn ,@(mapcar (lambda (m) `(set! (,(%224-sc-accessor m) ,(second place) ,(%224-sc-scal (third place) env))
                                            ,(%224-sc-proj (third form) m env)))
                         members))))
    ;; a call on a struct value that returns a scalar: inline it
    ((and (some (lambda (a) (%224-sc-kind a env)) (rest form))
          (not (eq (%224-sc-fold form) form)))
     (%224-sc-scal (%224-sc-fold form) env))
    ((and (some (lambda (a) (%224-sc-kind a env)) (rest form))
          (not (%224-sc-name= (car form) "SET!")))
     (let* ((kinds (mapcar (lambda (a) (multiple-value-list (%224-sc-kind a env))) (rest form)))
            (fn (if (assoc (symbol-name (car form)) *224-struct-operator-words* :test #'string=)
                    (%224-sc-operator-fn-for form kinds)
                    (car form))))
       (unless (and fn (%224-sc-template-fn fn))
         (%224-sc-give-up "a struct is passed to (~a ..), which cannot be inlined" (car form)))
       (%224-sc-scal (%224-sc-inline fn (rest form) env) env)))
    (t (cons (car form) (mapcar (lambda (f) (%224-sc-scal f env)) (rest form))))))


;;; ---- Endeavour 224 (BUG 201): on PTX a struct-returning function is generated ----
;;; generate-function-prototype returned early on PTX for a :struct / :record return type, so every
;;; call to one linked against nothing (complex-mul, conjugate, make-S wrappers, pt-swap ..).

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

         (fn-name (substitute #\_ #\~ (substitute #\_ #\- (string-downcase mangled-name))))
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

;;; ---- Endeavour 224: (m~ v i) on a :compact vector of structs costs no index arithmetic ----
;;; The member view read V's offset and stride from its runtime handle and scaled them by sizeof(S),
;;; so (real~ zs i) on a :compact (vector (complex float)) paid 3 extra 64-bit multiplies and 6 extra
;;; handle loads (46 PTX instructions vs 29 for (~ zs i)).  A :compact handle's offset and stride
;;; are IGNORED by ~ (ideal_001, "alignment"): offset 0, stride 1.  So for :compact the view's offset
;;; is off(m)/size(F) and its stride sizeof(S)/size(F), both literals; :compact-offset keeps the
;;; runtime offset with the literal stride; :strided is unchanged.

;; src/structs.lisp
(defun %224-aos-align (type)
  "Endeavour 224: the :align keyword (:compact, :compact-offset or :strided) of the vector / tensor
   TYPE (list form or mangled TENSOR_... name), or NIL when it cannot be read.  Parsed as
   %224-aos-parts parses TYPE."
  (let* ((form (cond
                 ((consp type) type)
                 ((and type (symbolp type) (not (keywordp type))
                       (let ((n (symbol-name type)))
                         (and (> (length n) 7) (string-equal (subseq n 0 7) "TENSOR_"))))
                  (ignore-errors (unmangle-template-struct-name type)))
                 (t nil)))
         (canon (and (consp form) (ignore-errors (canonicalize-type-specifier form))))
         (a (and (consp canon) (fifth canon))))
    (log:debug "224: AoS align of ~s => ~s" type a)
    (and a (symbolp a) (intern (string-upcase (symbol-name a)) :keyword))))

;; src/structs.lisp
(defun %224-aos-member-view-form (v-form struct addr member-name &optional align)
  "Endeavour 224: a Crisp form building member MEMBER-NAME's field view of the rank-1 AoS vector
   V-FORM (element STRUCT, address space ADDR): a (tensor F 1 ADDR :strided :last) over the same
   storage, offset (offset*sizeof(S) + off(m)) / size(F) and stride stride*sizeof(S)/size(F), in
   elements of F; extent and length are V's.  V-FORM is evaluated more than once: it must be free
   of side effects (a variable, usually).
   ALIGN is V's :align.  A :compact V's offset and stride are ignored by ~ (0 and 1), so its view's
   offset and stride are LITERALS -- no index arithmetic survives -O3; :compact-offset reads V's
   offset with a literal stride; :strided (or NIL) reads both."
  (multiple-value-bind (rows ssize) (%224-aos-struct-layout struct)
    (declare (ignore rows))
    (destructuring-bind (name mtype msize moff) (%224-aos-member-row struct member-name)
      (declare (ignore name))
      (let* ((offset-form (if (eq align :compact)
                              (%soa-ulong-literal (/ moff msize))
                              `(/ (+ (* (~ (offset~ ,v-form) 0) ,(%soa-ulong-literal ssize))
                                     ,(%soa-ulong-literal moff))
                                  ,(%soa-ulong-literal msize))))
             (stride-form (if (member align '(:compact :compact-offset))
                              (%soa-ulong-literal (/ ssize msize))
                              `(* (~ (strides~ ,v-form) 0) ,(%soa-ulong-literal (/ ssize msize)))))
             (form `(%marshall-tensor (tensor ,mtype 1 ,addr :strided :last)
                                      (byte-size~ (parent~ ,v-form))
                                      (address~ (parent~ ,v-form))
                                      ,offset-form
                                      ,stride-form
                                      (~ (extents~ ,v-form) 0)
                                      (length~ ,v-form))))
        (log:debug "224: AoS view of ~s member ~s (size ~d, offset ~d, struct ~d, align ~s) => ~s"
                   struct member-name msize moff ssize align form)
        form))))

;; src/analysis/structs.lisp
(defun %222-soa-member-access (op member-name expr obj-type env context location)
  "Endeavour 222 (D2, D3): when (OP obj [index]) names a member of a soa-vector OBJ's element
   struct, analyzes it: (m~ sv) is the member's field-array view (%soa-member-view-form) and
   (m~ sv i) is (~ (m~ sv) i).  Returns NIL -- the call is someone else's -- when OBJ-TYPE is not
   a soa-vector or MEMBER-NAME is not a member (soa-vector properties are record accessors).
   The view's tensor type is instantiated through the compiler first, so its accessors are
   compiled into the module even when the type appears nowhere else.
   Endeavour 224: a rank-1 vector / tensor of structs (AoS) too -- (m~ v) is the member's :strided
   field view (%224-aos-member-view-form) and (m~ v i) is (~ (m~ v) i).  The view is told V's
   layout (%224-aos-align), so a :compact V's view has literal offset and stride."
  (let* ((ty    (if (and (consp obj-type) (= (length obj-type) 1) (consp (first obj-type)))
                    (first obj-type) obj-type))
         (parts (ignore-errors (%soa-vector-parts ty)))
         (aos   (and (not parts) (ignore-errors (%224-aos-parts ty)))))
    (cond
      ((and parts
            (not (member (symbol-name member-name) *soa-vector-property-names* :test #'string=))
            (%soa-find-member (first parts) member-name))
       (destructuring-bind (struct addr align) parts
         (let ((nargs (length (rest expr))))
           (log:info "222: (~a ...) on a soa-vector of ~s, ~d arg(s)" op struct nargs)
           (case nargs
             (1 (let* ((mtype (second (%soa-find-member struct member-name)))
                       (vtype `(tensor ,mtype 1 ,addr ,(if (eq align :strided) :strided :compact-offset) :last)))
                  (unless (valid-parameterized-type-p vtype)
                    (error 'crisp-compiler-error
                           :message (format nil "soa-vector: cannot instantiate the field view type ~(~s~) of member ~(~a~)"
                                            vtype member-name)
                           :source-location location))
                  (log:debug "222: view type ~s instantiated" vtype)
                  (analyze-expression (%soa-member-view-form (second expr) struct addr align member-name)
                                      env context location)))
             (2 (analyze-expression `(~ (,op ,(second expr)) ,(third expr)) env context location))
             (t (error 'crisp-compiler-error
                       :message (format nil "(~(~a~) sv [index]) on a soa-vector takes 1 or 2 arguments, got ~d"
                                        op nargs)
                       :source-location location))))))
      ((and aos (%224-aos-member-row (first aos) member-name))
       (destructuring-bind (struct addr rank) aos
         (let ((nargs (length (rest expr))))
           (log:info "224: (~a ...) on a vector of ~s (rank ~d), ~d arg(s)" op struct rank nargs)
           (unless (= rank 1)
             (error 'crisp-compiler-error
                    :message (format nil "(~(~a~) v ...) on a rank-~d tensor of ~(~a~): member access by index is for vectors (rank 1) -- read the element, (~(~a~) (~~ v i j ...)), instead"
                                     op rank struct op)
                    :source-location location))
           (case nargs
             (1 (let* ((mtype (second (%224-aos-member-row struct member-name)))
                       (vtype `(tensor ,mtype 1 ,addr :strided :last)))
                  (unless (valid-parameterized-type-p vtype)
                    (error 'crisp-compiler-error
                           :message (format nil "cannot instantiate the field view type ~(~s~) of member ~(~a~)"
                                            vtype member-name)
                           :source-location location))
                  (analyze-expression (%224-aos-member-view-form (second expr) struct addr member-name
                                                                 (%224-aos-align ty))
                                      env context location)))
             (2 (analyze-expression `(~ (,op ,(second expr)) ,(third expr)) env context location))
             (t (error 'crisp-compiler-error
                       :message (format nil "(~(~a~) v [index]) on a vector of structs takes 1 or 2 arguments, got ~d"
                                        op nargs)
                       :source-location location))))))
      (t nil))))

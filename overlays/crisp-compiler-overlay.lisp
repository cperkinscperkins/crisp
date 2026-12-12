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
;;;; ENDEAVOUR 222 -- soa-vector, step 1: the TYPE.
;;;;   (soa-vector S &key address-space align) -> canonical (soa-vector S addr align); the builtin
;;;;   soa-vector def-record; the element / member rules (D6); the field layout (D1, D5).
;;;;   Also patched directly: src/package.lisp (soa-vector exported from crisp.compiler and
;;;;   imported + exported by crisp-language, beside tensor).
;;;; ==========================================================================================

;; src/types/validation.lisp  (new)
(defun %soa-type-entry (type)
  "Endeavour 222: the *crisp-types* entry for the symbol TYPE (either package), or NIL."
  (when (and type (symbolp type))
    (or (gethash type *crisp-types*)
        (let ((alt (find-symbol (symbol-name type) (find-package :crisp.compiler))))
          (and alt (gethash alt *crisp-types*)))
        (let ((alt (find-symbol (symbol-name type) (find-package :crisp-language))))
          (and alt (gethash alt *crisp-types*))))))

;; src/types/validation.lisp  (new)
(defun %soa-classify-member (type)
  "Endeavour 222 (D6): classifies the type of a soa-vector member.
   :ok    -- a scalar number type (or a type derived from one) or a small vector (float4 etc.)
   :brand -- a brand declared in the struct (deferred until after 1.0)
   :bool  -- bool (containers of bool are deferred, 219)
   :bad   -- anything else: a struct, record, array, storage handle, enum, pointer ..."
  (cond
    ((and (symbolp type) (is-brand-type-p type)) :brand)
    ((%bool-type-p type) :bool)
    ((consp type) :bad)
    (t
     (let* ((resolved (or (ignore-errors (resolve-type-alias type)) type))
            (base     (if (symbolp resolved)
                          (or (ignore-errors (get-type-base resolved)) resolved)
                          resolved))
            (entry    (and (symbolp base) (%soa-type-entry base)))
            (category (and entry (crisp-type-category entry))))
       (log:debug "222: member type ~s -> resolved ~s base ~s category ~s" type resolved base category)
       (cond
         ((consp resolved) :bad)
         ((%bool-type-p base) :bool)
         ((member category '(:float :signed-int :unsigned-int :device-vector)) :ok)
         (t :bad))))))

;; src/types/validation.lisp  (new)
(defun %soa-runtime-members (struct-def)
  "Endeavour 222: the runtime members (name type ...) of STRUCT-DEF, in declaration order;
   compile-time (:c-t) members take no storage and are skipped."
  (remove-if (lambda (m) (or (not (consp m)) (eq (third m) :c-t)))
             (crisp-struct-definition-members struct-def)))

;; src/types/validation.lisp  (new)
(defun %check-soa-vector-members (struct-name spec)
  "Endeavour 222 (D6): signals crisp-compiler-error unless every runtime member of STRUCT-NAME
   is a scalar or a small vector.  SPEC is the soa-vector type spec, for the message."
  (let ((def (find-struct-definition-by-name struct-name)))
    (unless def
      (log:debug "222: no struct definition for ~s yet (~s); member check skipped" struct-name spec)
      (return-from %check-soa-vector-members nil))
    (dolist (m (%soa-runtime-members def))
      (let* ((mname (first m))
             (mtype (second m))
             (kind  (%soa-classify-member mtype)))
        (log:debug "222: soa-vector of ~s: member ~s type ~s -> ~s" struct-name mname mtype kind)
        (case kind
          (:ok nil)
          (:brand
           (error 'crisp-compiler-error
                  :message (format nil "soa-vector of ~(~a~): member ~(~a~) is branded (~(~a~)). Branded members are not supported in a soa-vector yet."
                                   struct-name mname mtype)))
          (:bool
           (error 'crisp-compiler-error
                  :message (format nil "soa-vector of ~(~a~): member ~(~a~) has type ~(~a~). soa-vector members must be scalars or small vectors (float4 etc.). A bool member is not supported; use an int holding 0 / 1."
                                   struct-name mname mtype)))
          (t
           (error 'crisp-compiler-error
                  :message (format nil "soa-vector of ~(~a~): member ~(~a~) has type ~(~a~). soa-vector members must be scalars or small vectors (float4 etc.)."
                                   struct-name mname mtype))))))))

;; src/types/validation.lisp  (new)
(defun %check-soa-vector-element (element-type spec)
  "Endeavour 222 (D6): signals crisp-compiler-error unless ELEMENT-TYPE is a def-struct whose
   members are all scalars or small vectors.  An element we cannot resolve yet (a template
   parameter, a templated struct, a struct registered later) is let through: it is checked
   again when the type is used."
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
              :message (format nil "soa-vector element type must be a def-struct: ~(~a~) is ~a (in ~(~a~))."
                               element-type
                               (case category
                                 (:record "a def-record")
                                 (:device-vector "a small vector")
                                 ((:float :signed-int :unsigned-int) "a scalar")
                                 (t "not a struct"))
                               spec))))))

;; src/types/validation.lisp  (new)
(defun %expand-soa-vector-type-specifier (element-type rest-args spec)
  "Endeavour 222: expands (soa-vector S &key address-space align) to the canonical positional
   (soa-vector S addr align) -- the template order of the builtin soa-vector def-record.
   Like vector, :address-space and :align have no default (NIL = incomplete).  The canonical
   form re-expands to itself: bare address-space and align values are accepted, as for cell.
   :direction (220's in-/out- aliases) is accepted and dropped.  No :length, no :cache."
  (let ((addr nil)
        (aln  nil)
        (remaining rest-args))
    (when (and remaining (first remaining) (not (keywordp (first remaining)))
               (not (symbolp (first remaining))))
      (error "Invalid type option ~s in soa-vector spec ~s. soa-vector takes no positional arguments; use :address-space and :align."
             (first remaining) spec))
    (loop while remaining do
      (let ((item (pop remaining)))
        (cond
          ((null item) nil)                      ; NIL slot of an incomplete canonical form
          ((not (symbolp item))
           (error "Invalid type option ~s in soa-vector spec ~s." item spec))
          ((member (string item) '("GLOBAL" "LOCAL" "PRIVATE" "CONSTANT" "GENERIC") :test #'string-equal)
           (setf addr (intern (string-upcase (string item)) :keyword)))
          ((member (string item) '("COMPACT" "COMPACT-OFFSET" "STRIDED") :test #'string-equal)
           (setf aln (intern (string-upcase (string item)) :keyword)))
          ((string-equal (string item) "ADDRESS-SPACE")
           (unless remaining (error "Missing value for :ADDRESS-SPACE in ~s" spec))
           (setf addr (intern (string-upcase (string (pop remaining))) :keyword)))
          ((string-equal (string item) "ALIGN")
           (unless remaining (error "Missing value for :ALIGN in ~s" spec))
           (let ((v (intern (string-upcase (string (pop remaining))) :keyword)))
             (unless (member v '(:compact :compact-offset :strided))
               (error "Invalid :align value ~s in ~s. Expected :compact, :compact-offset, or :strided." v spec))
             (setf aln v)))
          ((string-equal (string item) "DIRECTION")
           (when remaining (pop remaining)))
          (t (%bare-storage-handle-value-error item spec)))))
    (%check-soa-vector-element element-type spec)
    (let ((canon (list (find-symbol "SOA-VECTOR" :crisp.compiler) element-type addr aln)))
      (log:debug "222: EXPAND soa-vector ~s -> ~s" spec canon)
      canon)))

;; src/structs.lisp  (new)
(defun %soa-member-size-align (type)
  "Endeavour 222: (values size align) in bytes of a soa-vector member TYPE.
   A small vector takes its LLVM alloc size -- the store size rounded up to a power of two
   (float3 = 16, half3 = 8) -- and is aligned to it; this is the stride view indexing uses.
   A scalar takes its native size and alignment."
  (let* ((resolved (or (ignore-errors (resolve-type-alias type)) type))
         (entry    (and (symbolp resolved) (%soa-type-entry resolved))))
    (if (and entry (eq (crisp-type-category entry) :device-vector))
        (let* ((store (ceiling (crisp-type-size entry) 8))
               (alloc (ash 1 (integer-length (1- store)))))
          (values alloc alloc))
        (values (get-native-size type) (get-native-base-alignment type)))))

;; src/structs.lisp  (new)
(defun %soa-field-layout (struct-name pitch)
  "Endeavour 222 (D1, D5): the SoA layout of STRUCT-NAME for field arrays of PITCH elements.
   Returns (values FIELD-STARTS FOOTPRINT), in bytes from the (16-byte aligned) block base:
   the arrays in declaration order, each aligned up to its member's natural alignment, and the
   footprint = the end of the last array.  Used by footprint~, the (x~ sv) field view and the
   hoisting code: one formula, one place."
  (let ((def (find-struct-definition-by-name struct-name)))
    (unless def
      (error 'crisp-compiler-error
             :message (format nil "soa-vector layout: no struct named ~(~a~)." struct-name)))
    (let ((offset 0)
          (starts '()))
      (dolist (m (%soa-runtime-members def))
        (multiple-value-bind (size align) (%soa-member-size-align (second m))
          (incf offset (calculate-native-padding offset align))
          (push offset starts)
          (incf offset (* pitch size))))
      (log:debug "222: layout ~s pitch ~d -> starts ~s footprint ~d" struct-name pitch (reverse starts) offset)
      (values (nreverse starts) offset))))

;; src/compiler.lisp  (new) -- called from register-builtins, after TENSOR and its bytes~
(defun %222-register-soa-vector-record ()
  "Endeavour 222 (D1): registers the builtin soa-vector record template.
   offset is in BYTES (the soa block's start in parent); start, length, pitch and stride are in
   ELEMENTS.  :compact = offset 0, start 0, pitch = length, stride 1."
  (log:info "222: registering the soa-vector record")
  (eval '(with-template-type ((To T) (Addr address-space :global) (Aln align :compact))
           (def-record soa-vector
             (parent  (storage Addr))
             (offset  ulong)
             (start   ulong)
             (length  ulong)
             (pitch   ulong)
             (stride  ulong)
             (element-type  type-spec     :c-t To)
             (address-space address-space :c-t Addr)
             (align         align         :c-t Aln)))))

;; src/compiler.lisp -- MERGE: the body of register-builtins calls (%222-register-soa-vector-record)
;; after the TENSOR def-record and its bytes~.  This wrapper exists only while it lives in the overlay.
(defvar *222-orig-register-builtins* (fdefinition 'register-builtins))
(defun register-builtins ()
  "Registers built-in storage handle templates (storage, cell, tensor, soa-vector) and
   their system-generated accessor functions.  Called by initialize-compiler."
  (funcall *222-orig-register-builtins*)
  (%222-register-soa-vector-record))

;; src/types/validation.lisp  (replaced) -- SOA-VECTOR joins the handle heads; dispatches to
;; %expand-soa-vector-type-specifier.
(defun expand-storage-handle-type-specifier (spec)
  "Expands storage handle type specs into canonical positional forms.
   Cell   → (cell  elem addr)              [3-tuple].
   Vector → (tensor elem 1 addr align ct)  [6-tuple, sugar for tensor N=1].
   Matrix → (tensor elem 2 addr align ct)  [6-tuple, sugar for tensor N=2].
   Tensor → (tensor elem N addr align ct)  [6-tuple].
   Soa-vector → (soa-vector S addr align)  [4-tuple, endeavour 222].
   ct defaults to :last; :row-major/:col-major are matrix-only aliases for :last/:first."
  (log:info "EXPAND-STORAGE-HANDLE: ~s" spec)
  (cond
    ((null spec) nil)
    ((symbolp spec) spec)
    ((consp spec)
     (let ((base (first spec)))
       (if (and (symbolp base)
                (member (symbol-name base)
                        '("CELL" "VECTOR" "MATRIX" "TENSOR" "SOA-VECTOR") :test #'string-equal))
           (progn
             (when (null (rest spec))
               (error 'crisp-incomplete-type-error :type-spec spec))

             (let* ((args         (rest spec))
                    (element-type (first args))
                    (rest-args    (rest args)))

               ;; Endeavour 219: containers of bool are deferred -- their element size is an open
               ;; question (torch.bool is 1 byte, a scalar bool 4), so refuse rather than size by accident.
               (when (%bool-type-p element-type)
                 (log:debug "219: refusing a ~a of bool: ~s" base spec)
                 (error 'crisp-compiler-error
                        :message (format nil "~(~a~)s of bool: containers of bool are not supported yet (~s).  Use an int (or uchar) element holding 0 / 1, and (to-bool x) where a bool is needed."
                                         base spec)))

               (cond
                 ;; Endeavour 222: (soa-vector S addr align) [4-tuple].
                 ((string-equal (symbol-name base) "SOA-VECTOR")
                  (%expand-soa-vector-type-specifier element-type rest-args spec))
                 ((string-equal (symbol-name base) "VECTOR")
                  (%expand-vector-type-specifier element-type rest-args spec))
                 ((string-equal (symbol-name base) "MATRIX")
                  (%expand-matrix-type-specifier element-type rest-args spec))
                 ((string-equal (symbol-name base) "TENSOR")
                  (%expand-tensor-type-specifier base element-type rest-args spec))
                 (t
                  (%expand-cell-type-specifier base element-type rest-args spec)))))
           spec)))))


;; src/types/validation.lisp  (new) -- 222 messages: no trailing period (the error printer adds one),
;; and the spec printed on one line.  Supersedes the copy above.
(defun %check-soa-vector-members (struct-name spec)
  "Endeavour 222 (D6): signals crisp-compiler-error unless every runtime member of STRUCT-NAME
   is a scalar or a small vector.  SPEC is the soa-vector type spec, for the log."
  (let ((def (find-struct-definition-by-name struct-name)))
    (unless def
      (log:debug "222: no struct definition for ~s yet (~s); member check skipped" struct-name spec)
      (return-from %check-soa-vector-members nil))
    (dolist (m (%soa-runtime-members def))
      (let* ((mname (first m))
             (mtype (second m))
             (kind  (%soa-classify-member mtype))
             (shown (string-downcase (write-to-string mtype :pretty nil :escape nil))))
        (log:debug "222: soa-vector of ~s: member ~s type ~s -> ~s" struct-name mname mtype kind)
        (case kind
          (:ok nil)
          (:brand
           (error 'crisp-compiler-error
                  :message (format nil "soa-vector of ~(~a~): member ~(~a~) is branded (~a). Branded members are not supported in a soa-vector yet"
                                   struct-name mname shown)))
          (:bool
           (error 'crisp-compiler-error
                  :message (format nil "soa-vector of ~(~a~): member ~(~a~) has type ~a. soa-vector members must be scalars or small vectors (float4 etc.). A bool member is not supported; use an int holding 0 / 1"
                                   struct-name mname shown)))
          (t
           (error 'crisp-compiler-error
                  :message (format nil "soa-vector of ~(~a~): member ~(~a~) has type ~a. soa-vector members must be scalars or small vectors (float4 etc.)"
                                   struct-name mname shown))))))))

;; src/types/validation.lisp  (new) -- 222 messages, as above.  Supersedes the copy above.
(defun %check-soa-vector-element (element-type spec)
  "Endeavour 222 (D6): signals crisp-compiler-error unless ELEMENT-TYPE is a def-struct whose
   members are all scalars or small vectors.  An element we cannot resolve yet (a template
   parameter, a templated struct, a struct registered later) is let through: it is checked
   again when the type is used."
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
                               (string-downcase (write-to-string spec :pretty nil :escape nil))))))))


;;;; ==========================================================================================
;;;; ENDEAVOUR 222 -- soa-vector, step 2: a soa-vector KERNEL PARAMETER (metadata).
;;;;   Codegen already passes it right (it is a record; its storage parent explodes like a
;;;;   tensor's): PTR, BYTE_SIZE, OFFSET, START, LENGTH, PITCH, STRIDE -- 7 slots.  The metadata
;;;;   did not: the declared signature saw the list form (width 1) and the physical signature
;;;;   flattened the mangled record without exploding its storage (6 slots).  The metadata now
;;;;   treats a soa-vector as a handle, like a tensor, in all three places.
;;;; ==========================================================================================

;; src/metadata.lisp  (new)
(defparameter *soa-vector-physical-width* 7
  "Endeavour 222: ABI slots of a soa-vector parameter: PTR, BYTE_SIZE, OFFSET, START, LENGTH,
   PITCH, STRIDE (the storage parent exploded, then the five ulong fields of the record).")

;; src/metadata.lisp  (new)
(defun %soa-vector-parts (type)
  "Endeavour 222: if TYPE is a soa-vector -- a list form, the canonical (soa-vector S addr align),
   or the mangled record name SOA-VECTOR_S_ADDR_ALIGN -- returns (list S ADDR ALIGN) with ADDR
   and ALIGN as keywords (NIL when unspecified).  Otherwise NIL."
  (flet ((kw (x) (and x (symbolp x) (intern (string-upcase (symbol-name x)) :keyword)))
         (soa-head-p (x) (and (consp x) (symbolp (first x)) (first x)
                              (string-equal (symbol-name (first x)) "SOA-VECTOR"))))
    (let ((form (cond
                  ((soa-head-p type)
                   (ignore-errors (expand-storage-handle-type-specifier type)))
                  ((and type (symbolp type) (not (keywordp type))
                        (let ((n (symbol-name type)))
                          (and (> (length n) 11) (string-equal (subseq n 0 11) "SOA-VECTOR_"))))
                   (ignore-errors (unmangle-template-struct-name type)))
                  (t nil))))
      (when (soa-head-p form)
        (list (second form) (kw (third form)) (kw (fourth form)))))))

;; src/types/validation.lisp  (new) -- 222 messages: the spec printed readably on one line (keyword
;; colons kept).  Supersedes the two copies above.
(defun %check-soa-vector-element (element-type spec)
  "Endeavour 222 (D6): signals crisp-compiler-error unless ELEMENT-TYPE is a def-struct whose
   members are all scalars or small vectors.  An element we cannot resolve yet (a template
   parameter, a templated struct, a struct registered later) is let through: it is checked
   again when the type is used."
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

;; src/metadata-val.lisp  (new)
(defun validate-222-soa-param-metadata (metadata-path)
  "Endeavour 222 spec validator.  METADATA-PATH is a .metacrisp path, or a list of them.
   For every kernel parameter whose :type is a soa-vector:
     - its :range spans 7 slots (PTR, BYTE_SIZE, OFFSET, START, LENGTH, PITCH, STRIDE);
     - the physical signature has (c-pointer :address-space AS) at the range start, AS being the
       parameter's :address-space, then 6 ulongs;
     - its :align is the :align of its :type.
   For every kernel: the declared ranges are contiguous and end at the last physical slot.
   Fails if no soa-vector parameter was checked."
  (let ((paths (if (listp metadata-path) metadata-path (list metadata-path)))
        (ok t)
        (checked 0))
    (flet ((nm (x) (if (symbolp x) (symbol-name x) (princ-to-string x)))
           (bad (fmt &rest args)
             (log:error "222 validator: ~?" fmt args)
             (setf ok nil)))
      (dolist (p paths)
        (let* ((forms   (let ((*package* (find-package :crisp-language))) (uiop:read-file-forms p)))
               (kernels (rest (find :kernels forms :key #'car))))
          (dolist (k kernels)
            (let* ((phys  (getf k :physical-signature))
                   (decls (getf k :declared-signature))
                   (prev-end nil))
              (dolist (decl decls)
                (let* ((range (getf decl :range))
                       (s (first range))
                       (e (second range))
                       (type (getf decl :type)))
                  ;; contiguity
                  (when (and prev-end (/= s (1+ prev-end)))
                    (bad "~a ~a: range ~s does not follow the previous end ~d" (getf k :name) (getf decl :name) range prev-end))
                  (setf prev-end e)
                  (when (and (consp type) (string-equal (nm (first type)) "SOA-VECTOR"))
                    (incf checked)
                    (let* ((as   (getf decl :address-space))
                           (alg  (getf decl :align))
                           (talg (getf (cddr type) :align))
                           (ptr  (second (assoc s phys))))
                      (log:info "222 validator: ~a ~a ~s range ~s as ~s align ~s ptr ~s"
                                (getf k :name) (getf decl :name) type range as alg ptr)
                      (unless (= (- e s) (1- *soa-vector-physical-width*))
                        (bad "~a ~a: range ~s is not ~d slots" (getf k :name) (getf decl :name) range *soa-vector-physical-width*))
                      (unless (and (consp ptr) (string-equal (nm (first ptr)) "C-POINTER")
                                   (string-equal (nm (car (last ptr))) (nm as)))
                        (bad "~a ~a: slot ~d is ~s, not a ~a c-pointer" (getf k :name) (getf decl :name) s ptr as))
                      (loop for i from (1+ s) to e
                            for ty = (second (assoc i phys))
                            unless (and (symbolp ty) (string-equal (nm ty) "ULONG"))
                              do (bad "~a ~a: slot ~d is ~s, not ulong" (getf k :name) (getf decl :name) i ty))
                      (unless (and alg talg (string-equal (nm alg) (nm talg)))
                        (bad "~a ~a: :align ~s does not match the type's ~s" (getf k :name) (getf decl :name) alg talg))))))
              (when (and prev-end (/= prev-end (1- (length phys))))
                (bad "~a: the last range ends at ~d but there are ~d physical slots" (getf k :name) prev-end (length phys))))))))
    (when (zerop checked)
      (log:error "222 validator: no soa-vector parameter found")
      (setf ok nil))
    ok))

;; src/metadata.lisp  (replaced) -- 222: soa-vector branch first.
(defun get-physical-width (type)
  "Returns the number of physical ABI slots for TYPE.
   Cell -> 3, Storage -> 2, user-defined records -> recursively counted, others -> 1.
   BUG 133 (endeavour 190): an (ARRAY ELEM N) parameter is N x ELEM's width -- codegen passes each
   element as its own kernel parameter."
  (cond
   ;; Endeavour 222: a soa-vector -- PTR, BYTE_SIZE, OFFSET, START, LENGTH, PITCH, STRIDE.
   ((%soa-vector-parts type) *soa-vector-physical-width*)
   ((%storage-handle-type-p type)
     (let* ((canonical (canonicalize-type-specifier type))
            (base (if (consp canonical) (first canonical) canonical)))
       (cond
        ((and (symbolp base) (string-equal (symbol-name base) "CELL"))
          3)
        ((and (symbolp base) (string-equal (symbol-name base) "TENSOR"))
          ;; 2 (ptr + byte-size) + 3N (offsets, strides, extents) + 1 (length) = 3N+3
          (let ((n (if (integerp (third canonical))
                       (third canonical)
                       (parse-integer (symbol-name (third canonical))))))
            (+ 3 (* 3 n))))
        (t 1))))
   ((or (and (symbolp type) (string-equal (symbol-name type) "STORAGE"))
        (and (consp type) (string-equal (symbol-name (car type)) "STORAGE")))
     2)
   ((%user-record-type-p type)
     (length (%enumerate-physical-types type)))
   ((nth-value 1 (%physical-array-split type))
     (length (%enumerate-physical-types type)))
   (t 1)))

;; src/metadata.lisp  (replaced) -- 222: soa-vector branch before the record branch.
(defun generate-physical-signature (sig-or-params)
  "Generates the physical ABI signature from kernel parameters.
   Records are flattened to primitive scalar entries.
   Fixed: tensor address-space is at (fourth canonical) in the positional 6-tuple.
   BUG 133 (endeavour 190): an (ARRAY ELEM N) parameter is flattened like a record's array member --
   one entry per element, as codegen passes them."
  (let ((params (if (typep sig-or-params 'function-signature)
                    (append (function-signature-implicit-parameters sig-or-params)
                      (function-signature-parameters sig-or-params))
                    sig-or-params))
        (physical-args nil)
        (current-index 0))
    (dolist (param params)
      (let ((type (if (typep param 'parameter-def)
                      (parameter-def-type param)
                      param)))
        (unless (and (symbolp type) (string-equal (symbol-name type) "&OUT"))
          (cond
           ;; Endeavour 222: a soa-vector, before the record branch (its mangled name is a record).
           ;; ABI: PTR, BYTE_SIZE, OFFSET, START, LENGTH, PITCH, STRIDE.
           ((%soa-vector-parts type)
             (let* ((as (or (second (%soa-vector-parts type)) :global))
                    (ptr-type (strip-package-qualifiers `(c-pointer :address-space ,as))))
               (push (list current-index ptr-type) physical-args) (incf current-index)
               (dotimes (_ (1- *soa-vector-physical-width*))
                 (push (list current-index (strip-package-qualifiers 'ulong)) physical-args) (incf current-index))))
           ((or (and (symbolp type) (string-equal (symbol-name type) "STORAGE"))
                (and (consp type) (string-equal (symbol-name (car type)) "STORAGE")))
             (push (list current-index (strip-package-qualifiers '(c-pointer address-space global))) physical-args)
             (incf current-index)
             (push (list current-index (strip-package-qualifiers 'ulong)) physical-args)
             (incf current-index))
           ((%storage-handle-type-p type)
             (let* ((canonical (canonicalize-type-specifier type))
                    (base (if (consp canonical) (first canonical) canonical)))
               (cond
                ((and (symbolp base) (string-equal (symbol-name base) "CELL"))
                  (push (list current-index (strip-package-qualifiers 'ulong)) physical-args)
                  (incf current-index)
                  (push (list current-index (strip-package-qualifiers 'voidp)) physical-args)
                  (incf current-index)
                  (push (list current-index (strip-package-qualifiers 'ulong)) physical-args)
                  (incf current-index))
                ((and (symbolp base) (string-equal (symbol-name base) "TENSOR"))
                  ;; ABI: PTR, BYTE_SIZE, OFF_0..N-1, STR_0..N-1, EXT_0..N-1, LENGTH
                  (let* ((n (if (integerp (third canonical))
                                (third canonical)
                                (parse-integer (symbol-name (third canonical)))))
                         ;; 6-tuple: (tensor elem N ADDR aln ct) — addr positionally at index 3
                         (as (or (fourth canonical) :global))
                         (ptr-type (strip-package-qualifiers `(c-pointer :address-space ,as))))
                    (push (list current-index ptr-type) physical-args) (incf current-index)
                    (push (list current-index (strip-package-qualifiers 'ulong)) physical-args) (incf current-index)
                    (dotimes (_ n)
                      (push (list current-index (strip-package-qualifiers 'ulong)) physical-args) (incf current-index))
                    (dotimes (_ n)
                      (push (list current-index (strip-package-qualifiers 'ulong)) physical-args) (incf current-index))
                    (dotimes (_ n)
                      (push (list current-index (strip-package-qualifiers 'ulong)) physical-args) (incf current-index))
                    (push (list current-index (strip-package-qualifiers 'ulong)) physical-args) (incf current-index)))
                (t
                  (push (list current-index (strip-package-qualifiers type)) physical-args)
                  (incf current-index)))))
           ((or (%user-record-type-p type)
                (nth-value 1 (%physical-array-split type)))
             (dolist (prim-type (%enumerate-physical-types type))
               (push (list current-index (strip-package-qualifiers prim-type)) physical-args)
               (incf current-index)))
           (t
             (push (list current-index (strip-package-qualifiers type)) physical-args)
             (incf current-index))))))
    (nreverse physical-args)))

;; src/metadata.lisp  (replaced) -- 222: a soa-vector entry carries :address-space and :align.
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
                                                  :align (or (third soa) :compact))))))
              (setf entry (append entry (list :range (list start end))))
              ;; 179: a reduction output the host must set to the identity before every launch.
              (let ((launch-init (%reduction-launch-init-for (function-signature-name sig) name)))
                (when launch-init
                  (setf entry (append entry (list :launch-init launch-init)))))
              (push entry declared-args)
              (incf current-phys-index width)))))
    (nreverse declared-args)))


;;;; ===========================================================================================
;;;; ENDEAVOUR 222 (soa-vector) -- step 3: the properties.  tests/spec/222-soa-vector/soa-vector.md
;;;;   bytes~      soa-vector: sizeof(S) (D5, the tensor meaning: one element)
;;;;   footprint~  soa-vector: the compact layout at pitch = length; tensor: length * sizeof(To)
;;;;   length~     its analyzer gains a soa-vector branch (the runtime record accessor)
;;;;   (%soa-layout S pitch [member])  internal: the layout arithmetic as a Crisp form, from the
;;;;               same plan as %soa-field-layout.  footprint~ now; the (x~ sv) view in step 4.
;;;; start~ pitch~ stride~ footprint~ are exported from crisp.compiler (src/package.lisp, patched):
;;;; def-record interns accessors in the record name's package, so without the export the kernel's
;;;; crisp-language::START~ is a different symbol ("Unsupported form 'START~'").
;;;; ===========================================================================================

;; src/structs.lisp  (new)
(defun %soa-layout-plan (struct-name)
  "Endeavour 222 (D1): the SoA layout plan of STRUCT-NAME, one plist per runtime member in
   declaration order: (:name N :size BYTES :align BYTES :pad-p BOOL).  :pad-p is NIL when the
   member's array start is already aligned for ANY pitch -- every earlier member's size is a
   multiple of this member's alignment -- so the aligning-up arithmetic can be left out.
   The one source for %soa-field-layout (numbers) and %soa-layout-form (a Crisp form)."
  (let ((def (find-struct-definition-by-name struct-name)))
    (unless def
      (error 'crisp-compiler-error
             :message (format nil "soa-vector layout: no struct named ~(~a~)" struct-name)))
    ;; KNOWN: the largest power of two the running offset is a multiple of for any pitch
    ;; (NIL = offset is still 0: aligned for anything).
    (let ((known nil)
          (plan '()))
      (dolist (m (%soa-runtime-members def))
        (multiple-value-bind (size align) (%soa-member-size-align (second m))
          (let ((pad-p (and known (> align known))))
            (push (list :name (first m) :size size :align align :pad-p pad-p) plan)
            (let ((after-pad (if known (max known align) nil))
                  (size-bit  (logand size (- size))))
              (setf known (if after-pad (min after-pad size-bit) size-bit))))))
      (setf plan (nreverse plan))
      (log:debug "222: layout plan of ~s: ~s" struct-name plan)
      plan)))

;; src/structs.lisp  (replaced) -- now from %soa-layout-plan
(defun %soa-field-layout (struct-name pitch)
  "Endeavour 222 (D1, D5): the SoA layout of STRUCT-NAME for field arrays of PITCH elements.
   Returns (values FIELD-STARTS FOOTPRINT), in bytes from the (16-byte aligned) block base:
   the arrays in declaration order, each aligned up to its member's natural alignment, and the
   footprint = the end of the last array.  Numeric twin of %soa-layout-form; both read
   %soa-layout-plan, so footprint~, the (x~ sv) field view and the hoisting code agree."
  (let ((offset 0)
        (starts '()))
    (dolist (p (%soa-layout-plan struct-name))
      (incf offset (calculate-native-padding offset (getf p :align)))
      (push offset starts)
      (incf offset (* pitch (getf p :size))))
    (log:debug "222: layout ~s pitch ~d -> starts ~s footprint ~d" struct-name pitch (reverse starts) offset)
    (values (nreverse starts) offset)))

;; src/structs.lisp  (new)
(defun %soa-ulong-literal (n)
  "Endeavour 222: the Crisp ulong literal symbol for the non-negative integer N (e.g. 4UL).
   Typed literals are parsed by symbol name, so the package does not matter; crisp.compiler is
   used so that nothing is minted in crisp-language."
  (intern (format nil "~dUL" n) :crisp.compiler))

;; src/structs.lisp  (new)
(defun %soa-layout-form (struct-name pitch-form &optional member)
  "Endeavour 222 (D1): a Crisp form computing, in bytes from the soa block base, the start of
   MEMBER's array (a member name, compared by name) -- or, with no MEMBER, the footprint (the end
   of the last array) -- for field arrays of PITCH-FORM elements (a ulong Crisp expression).
   Each start is the previous end aligned up, (* (/ (+ end a-1) a) a), only where
   %soa-layout-plan says it is needed.  Signals crisp-compiler-error for an unknown MEMBER."
  (let ((start (%soa-ulong-literal 0))
        (end nil))
    (dolist (p (%soa-layout-plan struct-name))
      (let ((a (getf p :align)))
        (when end
          (setf start (if (getf p :pad-p)
                          `(* (/ (+ ,end ,(%soa-ulong-literal (1- a))) ,(%soa-ulong-literal a))
                              ,(%soa-ulong-literal a))
                          end)))
        (when (and member (string-equal (symbol-name (getf p :name)) (symbol-name member)))
          (log:debug "222: %soa-layout-form ~s ~s -> ~s" struct-name member start)
          (return-from %soa-layout-form start))
        (let ((bytes `(* ,pitch-form ,(%soa-ulong-literal (getf p :size)))))
          (setf end (if (and (symbolp start) (string= (symbol-name start) "0UL"))
                        bytes
                        `(+ ,start ,bytes))))))
    (when member
      (error 'crisp-compiler-error
             :message (format nil "soa-vector layout: struct ~(~a~) has no member ~(~a~)"
                              struct-name member)))
    (let ((footprint (or end (%soa-ulong-literal 0))))
      (log:debug "222: %soa-layout-form ~s footprint -> ~s" struct-name footprint)
      footprint)))

;; src/analysis/structs.lisp  (new)
(defun analyze-%soa-layout-expression (expr env context location)
  "Endeavour 222: analyzes the internal (%soa-layout S pitch [member]) -- the byte start of
   MEMBER's array in a soa block of struct S with field arrays of PITCH elements, or with no
   member the block's footprint.  Expands to plain ulong arithmetic (%soa-layout-form) and
   analyzes that.  Written by the system templates (footprint~), not by users."
  (unless (<= 3 (length expr) 4)
    (error 'crisp-compiler-error
           :message "%soa-layout expects (%soa-layout struct pitch [member])"
           :source-location location))
  (destructuring-bind (struct pitch-form &optional member) (rest expr)
    (let ((form (%soa-layout-form (resolve-type-alias struct) pitch-form member)))
      (log:debug "222: (%soa-layout ~s ~s ~s) => ~s" struct pitch-form member form)
      (analyze-expression form env context location))))

;; src/analysis/structs.lisp -- MERGE: register %soa-layout inside register-struct-analyzers and
;; drop this wrapper and *222-orig-register-struct-analyzers*.
(defvar *222-orig-register-struct-analyzers* (fdefinition 'register-struct-analyzers))
(defun register-struct-analyzers ()
  "Registers the struct analyzers.  Endeavour 222 adds the internal %soa-layout form."
  (funcall *222-orig-register-struct-analyzers*)
  (setf (gethash '%soa-layout *expression-analyzers*) 'analyze-%soa-layout-expression))

;; src/compiler.lisp  (replaced) -- called from register-builtins, after TENSOR and its bytes~
(defun %222-register-soa-vector-record ()
  "Endeavour 222 (D1, D5): registers the builtin soa-vector record template and its
   system-generated bytes~ / footprint~, and footprint~ for tensor.
   offset is in BYTES (the soa block's start in parent); start, length, pitch and stride are in
   ELEMENTS.  :compact = offset 0, start 0, pitch = length, stride 1."
  (log:info "222: registering the soa-vector record, bytes~~ and footprint~~")
  (eval '(with-template-type ((To T) (Addr address-space :global) (Aln align :compact))
           (def-record soa-vector
             (parent  (storage Addr))
             (offset  ulong)
             (start   ulong)
             (length  ulong)
             (pitch   ulong)
             (stride  ulong)
             (element-type  type-spec     :c-t To)
             (address-space address-space :c-t Addr)
             (align         align         :c-t Aln))))
  ;; bytes~: one element, sizeof(S) -- the tensor meaning (D5).
  (register-template 'bytes~ '(To (Addr address-space :global) (Aln align :compact)) nil
    '(def-function bytes~ (sv)
       (declare (function ((soa-vector To Addr Aln) => ulong)))
       (declare (crisp-system-generated))
       (return (sizeof To)))
    '((soa-vector To Addr Aln) => ulong))
  ;; footprint~: the bytes a compact copy of the view needs (D5) -- the layout at pitch = length.
  (register-template 'footprint~ '(To (Addr address-space :global) (Aln align :compact)) nil
    '(def-function footprint~ (sv)
       (declare (function ((soa-vector To Addr Aln) => ulong)))
       (declare (crisp-system-generated))
       (return (%soa-layout To (length~ sv))))
    '((soa-vector To Addr Aln) => ulong))
  ;; footprint~ for tensor (D5): length * sizeof(To).  FOLD: beside TENSOR's bytes~.
  (register-template 'footprint~
    '(To (N integer 1) (Addr address-space :global)
      (Aln align :compact) (Ct contiguity :last)) nil
    '(def-function footprint~ (t1)
       (declare (function ((tensor To N Addr Aln Ct) => ulong)))
       (declare (crisp-system-generated))
       (return (* (length~ t1) (sizeof To))))
    '((tensor To N Addr Aln Ct) => ulong)))

;; src/analysis/control.lisp  (replaced) -- 222: a soa-vector branch.
(defun analyze-length-tilde-expression (expr env context location)
  "Analyzes (length~ arr).
   For (array T N): returns compile-time constant N as ulong literal.
   For tensor/vector/matrix types: dispatches to the runtime length~ accessor.
   Endeavour 222: so does a soa-vector (its record's length field, in elements).
   Signals crisp-compiler-error if argument is none of the above."
  (unless (= (length expr) 2)
    (error 'crisp-compiler-error
      :message "length~ expects exactly 1 argument: (length~ arr)"
      :source-location location))
  (let* ((arg-node (analyze-expression (second expr) env context location))
         (raw-type (semantic-node-type arg-node))
         (arg-type (resolve-type-alias
                    (if (and (listp raw-type) (= (length raw-type) 1) (listp (first raw-type)))
                        (first raw-type)
                        raw-type)))
         ;; Expand vector/matrix sugar so we can inspect the canonical form
         (expanded (expand-storage-handle-type-specifier (resolve-type-alias arg-type)))
         ;; A type is tensor-like if it's a mangled tensor symbol, a canonical (tensor ...) list,
         ;; or if expanding it yields a (tensor ...) list (i.e. vector/matrix sugar).
         (is-tensor (let ((resolved (resolve-type-alias arg-type)))
                      (or (and (symbolp resolved)
                               (let* ((parts (unmangle-template-struct-name resolved))
                                      (base (first parts)))
                                 (and base (string-equal (symbol-name base) "TENSOR"))))
                          (and (listp resolved)
                               (symbolp (first resolved))
                               (string-equal (symbol-name (first resolved)) "TENSOR"))
                          ;; VECTOR / MATRIX expand to (tensor ...) via expand-storage-handle-type-specifier
                          (and (listp expanded)
                               (symbolp (first expanded))
                               (string-equal (symbol-name (first expanded)) "TENSOR"))))))
    (cond
     ;; Endeavour 222: soa-vector -- the record's runtime length~ accessor
     ((%soa-vector-parts (resolve-type-alias arg-type))
       (log:info "length~~: soa-vector type ~a -> delegating to runtime accessor" arg-type)
       (analyze-function-call 'length~ expr env context location))
     ;; Tensor / vector / matrix: delegate to the runtime length~ accessor
     (is-tensor
       (log:info "length~~: tensor/vector/matrix type ~a -> delegating to runtime accessor" arg-type)
       (analyze-function-call 'length~ expr env context location))
     ;; Fixed-size array: compile-time constant
     ((%array-type-p arg-type)
       (let* ((n-raw (third arg-type))
              (n (etypecase n-raw
                   (integer n-raw)
                   (symbol (parse-integer (symbol-name n-raw))))))
         (log:info "length~~: array type ~a -> N=~a" arg-type n)
         (make-semantic-literal :value-type 'ulong
                                :value (coerce n '(unsigned-byte 64))
                                :source-location location)))
     ;; Neither: error
     (t
       (error 'crisp-compiler-error
         :message (format nil "length~~ requires an (array T N), tensor, vector, matrix or soa-vector type, got ~a"
                    arg-type)
         :source-location location)))))


;;;; ===========================================================================================
;;;; Endeavour 180 -- loop unrolling.  tests/spec/180-loop-unroll/loop-unroll.md
;;;;
;;;;   (dotimes (k n) (declare (unroll 4)) ...)      unroll by 4, LLVM adds the remainder loop
;;;;   (dotimes (k 8) (declare (unroll t)) ...)      unroll fully (constant trip count only)
;;;;   (loop-vector-stride v (i) (declare (unroll nil)) ...)   never unroll
;;;;   (reduce-vec #'+ v 0.0 out :unroll 2)          passed to its loop-vector-stride
;;;;
;;;; Unrolling is CODEGEN ONLY: the declaration becomes !llvm.loop metadata on the loop's latch
;;;; branch and LLVM does the work.  The analyzer strips the declaration off the body and records it
;;;; on the node (semantic-dotimes-unroll); ANF and AD see the declaration as an inert form.
;;;; loop-vector-stride with no declaration gets the STREAM DEFAULT: a byte budget in flight per
;;;; thread, from the hardware profile's :stream-bytes-in-flight (endeavour 182; 180 kept it in a
;;;; per-target constant).
;;;; ===========================================================================================


;;;; ===========================================================================================
;;;; ENDEAVOUR 222 (soa-vector) -- step 4: member access.  tests/spec/222-soa-vector/soa-vector.md
;;;;   (m~ sv)    the field array of member m, a 1-D tensor view over sv's parent storage (D2):
;;;;              :compact / :compact-offset sv => :compact-offset view; :strided sv => :strided view.
;;;;              view offset (elements) = (offset + fieldstart_m(pitch)) / size_m + start
;;;;   (m~ sv i)  => (~ (m~ sv) i)   (D3: reuse the vector lowering -- get, set!, atomics)
;;;; Routed through analyze-incomplete-type-accessor, which already analyzes the object of every
;;;; NAME~ call before any analyzer / function lookup: no extra analysis.
;;;; D7: a member named like a soa-vector property (length, offset ...) is rejected.
;;;; ===========================================================================================

;; src/types/validation.lisp  (new)
(defparameter *soa-vector-property-names*
  '("PARENT" "OFFSET" "START" "LENGTH" "PITCH" "STRIDE" "ALIGN" "ADDRESS-SPACE"
    "ELEMENT-TYPE" "BYTES" "FOOTPRINT")
  "Endeavour 222 (D7): the soa-vector property names (each read as NAME~).  A struct member with
   one of these names would make (NAME~ sv) ambiguous, so such a struct is not a soa-vector element.")

;; src/types/validation.lisp  (replaced) -- adds D7.  Supersedes the copies above.
(defun %check-soa-vector-members (struct-name spec)
  "Endeavour 222 (D6, D7): signals crisp-compiler-error unless every runtime member of STRUCT-NAME
   is a scalar or a small vector (D6) and none is named like a soa-vector property (D7).
   SPEC is the soa-vector type spec, for the log."
  (let ((def (find-struct-definition-by-name struct-name)))
    (unless def
      (log:debug "222: no struct definition for ~s yet (~s); member check skipped" struct-name spec)
      (return-from %check-soa-vector-members nil))
    (dolist (m (%soa-runtime-members def))
      (let* ((mname (first m))
             (mtype (second m))
             (kind  (%soa-classify-member mtype))
             (shown (string-downcase (write-to-string mtype :pretty nil :escape nil))))
        (log:debug "222: soa-vector of ~s: member ~s type ~s -> ~s" struct-name mname mtype kind)
        (when (member (symbol-name mname) *soa-vector-property-names* :test #'string=)
          (error 'crisp-compiler-error
                 :message (format nil "soa-vector of ~(~a~): member ~(~a~) has the name of a soa-vector property, so (~(~a~)~~ sv) would be ambiguous. Rename the member"
                                  struct-name mname mname)))
        (case kind
          (:ok nil)
          (:brand
           (error 'crisp-compiler-error
                  :message (format nil "soa-vector of ~(~a~): member ~(~a~) is branded (~a). Branded members are not supported in a soa-vector yet"
                                   struct-name mname shown)))
          (:bool
           (error 'crisp-compiler-error
                  :message (format nil "soa-vector of ~(~a~): member ~(~a~) has type ~a. soa-vector members must be scalars or small vectors (float4 etc.). A bool member is not supported; use an int holding 0 / 1"
                                   struct-name mname shown)))
          (t
           (error 'crisp-compiler-error
                  :message (format nil "soa-vector of ~(~a~): member ~(~a~) has type ~a. soa-vector members must be scalars or small vectors (float4 etc.)"
                                   struct-name mname shown))))))))

;; src/structs.lisp  (new)
(defun %soa-find-member (struct-name member-name)
  "Endeavour 222: the runtime member spec (name type ...) of STRUCT-NAME whose name is
   MEMBER-NAME (compared by name), or NIL."
  (let ((def (find-struct-definition-by-name struct-name)))
    (and def
         (find (symbol-name member-name) (%soa-runtime-members def)
               :key (lambda (m) (symbol-name (first m))) :test #'string=))))

;; src/structs.lisp  (new)
(defun %soa-member-view-form (sv-form struct-name addr align member-name)
  "Endeavour 222 (D2): a Crisp form building the field array of MEMBER-NAME of the soa-vector
   SV-FORM (element STRUCT-NAME, address space ADDR, align ALIGN) as a 1-D tensor view over the
   soa-vector's parent storage.  :strided stays :strided (stride = stride~); :compact and
   :compact-offset give :compact-offset.  The view's offset, in elements of the member type, is
   (offset~ + field start at pitch~) / member size + start~; extent and length are length~.
   SV-FORM is evaluated more than once: it must be free of side effects (a variable, usually)."
  (let* ((m      (%soa-find-member struct-name member-name))
         (mtype  (second m))
         (size   (nth-value 0 (%soa-member-size-align mtype)))
         (strided (eq align :strided))
         (vtype  `(tensor ,mtype 1 ,addr ,(if strided :strided :compact-offset) :last))
         (fstart (%soa-layout-form struct-name `(pitch~ ,sv-form) member-name))
         (elem-offset `(+ (/ (+ (offset~ ,sv-form) ,fstart) ,(%soa-ulong-literal size))
                          (start~ ,sv-form)))
         (form `(%marshall-tensor ,vtype
                                  (byte-size~ (parent~ ,sv-form))
                                  (address~ (parent~ ,sv-form))
                                  ,elem-offset
                                  ,(if strided `(stride~ ,sv-form) (%soa-ulong-literal 1))
                                  (length~ ,sv-form)
                                  (length~ ,sv-form))))
    (log:debug "222: view of ~s member ~s (~s, ~s) => ~s" struct-name member-name addr align form)
    form))

;; src/analysis/structs.lisp  (new)
(defun %222-soa-member-access (op member-name expr obj-type env context location)
  "Endeavour 222 (D2, D3): when (OP obj [index]) names a member of a soa-vector OBJ's element
   struct, analyzes it: (m~ sv) is the member's field-array view (%soa-member-view-form) and
   (m~ sv i) is (~ (m~ sv) i).  Returns NIL -- the call is someone else's -- when OBJ-TYPE is not
   a soa-vector or MEMBER-NAME is not a member (soa-vector properties are record accessors)."
  (let* ((ty    (if (and (consp obj-type) (= (length obj-type) 1) (consp (first obj-type)))
                    (first obj-type) obj-type))
         (parts (ignore-errors (%soa-vector-parts ty))))
    (when (and parts
               (not (member (symbol-name member-name) *soa-vector-property-names* :test #'string=))
               (%soa-find-member (first parts) member-name))
      (destructuring-bind (struct addr align) parts
        (let ((nargs (length (rest expr))))
          (log:info "222: (~a ...) on a soa-vector of ~s, ~d arg(s)" op struct nargs)
          (case nargs
            (1 (analyze-expression (%soa-member-view-form (second expr) struct addr align member-name)
                                   env context location))
            (2 (analyze-expression `(~ (,op ,(second expr)) ,(third expr)) env context location))
            (t (error 'crisp-compiler-error
                      :message (format nil "(~(~a~) sv [index]) on a soa-vector takes 1 or 2 arguments, got ~d"
                                       op nargs)
                      :source-location location))))))))

;; src/analysis/structs.lisp  (replaced) -- 222: soa-vector member access first.
(defun analyze-incomplete-type-accessor (op expr env context location)
  "Attempts to resolve a call like (color~ obj) where obj is (shirt :color :blue).
   Returns a semantic-node (literal) if resolved, or NIL if not applicable.

   Fix: float values now return value-type 'float instead of 'quote.
   Endeavour 222: (m~ sv [i]) on a soa-vector is a member access (%222-soa-member-access)."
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


;;;; ===========================================================================================
;;;; ENDEAVOUR 222 (soa-vector) -- step 5: hoisting.  The declared entry of a soa-vector parameter
;;;; carries :soa-layout, the layout plan, so the hoisters size and fill the buffer from the same
;;;; plan as footprint~ (src/hoist/common.lisp soa-layout-from-plan; pinned by a unit test).
;;;; ===========================================================================================

;; src/metadata.lisp  (new)
(defun %soa-layout-metadata (struct-name)
  "Endeavour 222: the layout plan of STRUCT-NAME (%soa-layout-plan) for a .metacrisp declared
   entry: one plist per runtime member, (:name \"x\" :type float :size 4 :align 4 :pad-p nil),
   type symbols stripped of their package so the hoisters can read them."
  (mapcar (lambda (p)
            (let ((m (%soa-find-member struct-name (getf p :name))))
              (list :name (string-downcase (symbol-name (getf p :name)))
                    :type (strip-package-qualifiers (second m))
                    :size (getf p :size)
                    :align (getf p :align)
                    :pad-p (and (getf p :pad-p) t))))
          (%soa-layout-plan struct-name)))

;; src/metadata.lisp  (replaced) -- 222 step 5: :soa-layout on a soa-vector entry.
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
              (setf entry (append entry (list :range (list start end))))
              ;; 179: a reduction output the host must set to the identity before every launch.
              (let ((launch-init (%reduction-launch-init-for (function-signature-name sig) name)))
                (when launch-init
                  (setf entry (append entry (list :launch-init launch-init)))))
              (push entry declared-args)
              (incf current-phys-index width)))))
    (nreverse declared-args)))


;;;; ===========================================================================================
;;;; ENDEAVOUR 222 (soa-vector) -- step 3: the properties.  tests/spec/222-soa-vector/soa-vector.md
;;;;   bytes~      soa-vector: sizeof(S) (D5, the tensor meaning: one element)
;;;;   footprint~  soa-vector: the compact layout at pitch = length; tensor: length * sizeof(To)
;;;;   length~     its analyzer gains a soa-vector branch (the runtime record accessor)
;;;;   (%soa-layout S pitch [member])  internal: the layout arithmetic as a Crisp form, from the
;;;;               same plan as %soa-field-layout.  footprint~ now; the (x~ sv) view in step 4.
;;;; start~ pitch~ stride~ footprint~ are exported from crisp.compiler (src/package.lisp, patched):
;;;; def-record interns accessors in the record name's package, so without the export the kernel's
;;;; crisp-language::START~ is a different symbol ("Unsupported form 'START~'").
;;;; ===========================================================================================

;; src/structs.lisp  (new)


;; src/metadata.lisp  (replaced) -- 222 step 5: the soa-vector record is not a user record.
(defun collect-kernel-dependencies (kernel-names)
  "Returns (values used-aliases used-structs) for KERNEL-NAMES: the def-type aliases and structs their
   declared parameter types reach, for the .metacrisp.

   Endeavour 220: after the original walk, every specialization of a templated alias in a declared
   parameter type, e.g. (in-vec float :compact), is NAMED (%220-name-template-alias-applications) and the
   name marked used, so :aliases carries it.  The name's target is fully expanded, so nothing further is
   needed for it; specializations inside other aliases' targets are expanded by serialize-aliases.
   Endeavour 222: a soa-vector's own record is not collected (like storage and cell)."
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
                    (push param-type work-list))))))))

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


;; src/analysis/structs.lisp  (replaced) -- 222 step 4 fix: instantiate the view type through the
;; compiler (valid-parameterized-type-p -> *template-instantiator-fn*) BEFORE %marshall-tensor
;; expands.  %marshall-tensor's own %ensure-storage-struct-instantiated EVALs the template, which
;; registers the record's accessors without compiling them: a view type seen only in a kernel body
;; left length~ of it a bare `declare` and the SPIR-V module unlinked (07-member-view-metal,
;; zeKernelCreate 0x78000018 ZE_RESULT_ERROR_INVALID_MODULE_UNLINKED).
(defun %222-soa-member-access (op member-name expr obj-type env context location)
  "Endeavour 222 (D2, D3): when (OP obj [index]) names a member of a soa-vector OBJ's element
   struct, analyzes it: (m~ sv) is the member's field-array view (%soa-member-view-form) and
   (m~ sv i) is (~ (m~ sv) i).  Returns NIL -- the call is someone else's -- when OBJ-TYPE is not
   a soa-vector or MEMBER-NAME is not a member (soa-vector properties are record accessors).
   The view's tensor type is instantiated through the compiler first, so its accessors are
   compiled into the module even when the type appears nowhere else."
  (let* ((ty    (if (and (consp obj-type) (= (length obj-type) 1) (consp (first obj-type)))
                    (first obj-type) obj-type))
         (parts (ignore-errors (%soa-vector-parts ty))))
    (when (and parts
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
                      :source-location location))))))))


;;;; ===========================================================================================
;;;; ENDEAVOUR 222 (soa-vector) -- step 6: get-struct, loop-soa-stride.
;;;;   (get-struct sv i)               => (%construct-struct S (m1~ sv i) (m2~ sv i) ...)
;;;;   (loop-soa-stride sv (i) body..) => (loop-vector-stride (m1~ sv) (i) body..)
;;;; Both analyze SV once to learn it is a soa-vector, then analyze the rewrite.
;;;; ===========================================================================================

;; src/analysis/structs.lisp  (new)
(defun %soa-operand-parts (form env context location who)
  "Endeavour 222: analyzes FORM and returns its soa-vector parts (S addr align), or signals a
   crisp-compiler-error naming WHO when FORM is not a soa-vector."
  (let* ((node (analyze-expression form env context (append location '(1))))
         (ty   (semantic-node-type node))
         (ty   (if (and (consp ty) (= (length ty) 1) (consp (first ty))) (first ty) ty))
         (parts (ignore-errors (%soa-vector-parts ty))))
    (unless parts
      (error 'crisp-compiler-error
             :message (format nil "~(~a~) expects a soa-vector, got ~(~a~) of type ~(~s~)" who form ty)
             :source-location location))
    parts))

;; src/analysis/structs.lisp  (new)
(defun %soa-accessor-symbol (member-name)
  "Endeavour 222: the NAME~ accessor symbol for MEMBER-NAME, in MEMBER-NAME's package (where
   the struct's own accessors live)."
  (intern (format nil "~a~~" (symbol-name member-name)) (symbol-package member-name)))

;; src/analysis/structs.lisp  (new)
(defun analyze-get-struct-expression (expr env context location)
  "Endeavour 222: (get-struct sv i) -- element I of the soa-vector SV as a new struct value,
   gathered member by member: (%construct-struct S (m1~ sv i) ...).  SV must be free of side
   effects (it is evaluated once per member)."
  (unless (= (length expr) 3)
    (error 'crisp-compiler-error
           :message "get-struct expects (get-struct soa-vector index)"
           :source-location location))
  (destructuring-bind (sv-form index-form) (rest expr)
    (let* ((parts   (%soa-operand-parts sv-form env context location "get-struct"))
           (struct  (first parts))
           (members (%soa-runtime-members (find-struct-definition-by-name struct)))
           (form    `(%construct-struct ,struct
                       ,@(mapcar (lambda (m) `(,(%soa-accessor-symbol (first m)) ,sv-form ,index-form))
                                 members))))
      (log:debug "222: ~s => ~s" expr form)
      (analyze-expression form env context location))))

;; src/analysis/control.lisp  (new)
(defun analyze-loop-soa-stride-expression (expr env context location)
  "Endeavour 222: (loop-soa-stride sv (i) body...) -- each thread gets its indices into the
   soa-vector SV, exactly as loop-vector-stride over one of its field arrays (they all have
   length~ sv): it IS (loop-vector-stride (m1~ sv) (i) body...), m1 the struct's first member.
   Declarations (unroll ...) pass through; the stream default is sized by m1's type."
  (unless (and (>= (length expr) 3) (listp (third expr)) (= (length (third expr)) 1)
               (symbolp (first (third expr))))
    (error 'crisp-compiler-error
           :message "Malformed loop-soa-stride: expected (loop-soa-stride SOA-VECTOR (VAR) BODY...)"
           :source-location location))
  (let* ((sv-form (second expr))
         (parts   (%soa-operand-parts sv-form env context location "loop-soa-stride"))
         (first-m (first (%soa-runtime-members (find-struct-definition-by-name (first parts)))))
         (lvs     (intern "LOOP-VECTOR-STRIDE" :crisp-language))
         (form    `(,lvs (,(%soa-accessor-symbol (first first-m)) ,sv-form) ,@(cddr expr))))
    (log:debug "222: loop-soa-stride over ~s => loop-vector-stride over ~s" sv-form (second form))
    (analyze-expression form env context location)))

;; src/analysis/structs.lisp -- MERGE: register these inside register-struct-analyzers / register-
;; control-analyzers and drop the wrappers (this is the second copy of the 222 wrapper; it keeps
;; the first wrapper's %soa-layout registration).
(defun register-struct-analyzers ()
  "Registers the struct analyzers.  Endeavour 222 adds the internal %soa-layout form and
   get-struct / loop-soa-stride."
  (funcall *222-orig-register-struct-analyzers*)
  (setf (gethash '%soa-layout *expression-analyzers*) 'analyze-%soa-layout-expression)
  (dolist (entry '(("GET-STRUCT" . analyze-get-struct-expression)
                   ("LOOP-SOA-STRIDE" . analyze-loop-soa-stride-expression)))
    (let ((sym-cl (find-symbol (car entry) :crisp-language))
          (sym-cc (find-symbol (car entry) :crisp.compiler)))
      (when sym-cl (setf (gethash sym-cl *expression-analyzers*) (cdr entry)))
      (when (and sym-cc (not (eq sym-cc sym-cl)))
        (setf (gethash sym-cc *expression-analyzers*) (cdr entry))))))


;;;; ===========================================================================================
;;;; ENDEAVOUR 222 (soa-vector) -- step 7: make-scratch-soa-vector.
;;;;   (make-scratch-soa-vector S n &key (address-space :local))
;;;;   => (%soa-over-scratch S :local n (make-scratch-vector ulong ceil(footprint(n)/8) :address-space :local))
;;;; A macro, so pass 1 (scan-form macroexpands) registers the implicit scratch buffer exactly as
;;;; for make-scratch-vector, under the let binding's name.  The buffer is ulong so its base is
;;;; 8-aligned (every scalar member's alignment); small-vector members (BUG 183) will need 16.
;;;; N must fold to an integer at compile time (no :match-workgroup-size yet).
;;;; ===========================================================================================

;; src/macros.lisp  (new macro)
(defmacro make-scratch-soa-vector (struct-type n &key (address-space :local))
  "Endeavour 222: a scratch soa-vector of N elements of the def-struct STRUCT-TYPE, workgroup
   :local by default (:global allowed, as for make-scratch-vector).  It is :compact: offset 0,
   start 0, pitch = length = N, stride 1.  Its storage is an implicit scratch buffer of
   footprint(N) bytes, 8-byte aligned.  N must be a compile-time integer."
  (let ((nn (%fold-scratch-size-expr n)))
    (unless (and (integerp nn) (plusp nn))
      (error 'crisp-compiler-error
             :message (format nil "make-scratch-soa-vector: the length must be a positive compile-time integer, got ~s" n)))
    (unless (member address-space '(:local :global))
      (error 'crisp-compiler-error
             :message (format nil "make-scratch-soa-vector: :address-space must be :local or :global, got ~s" address-space)))
    (%check-soa-vector-element struct-type (list 'soa-vector struct-type))
    (let* ((footprint (nth-value 1 (%soa-field-layout struct-type nn)))
           (words     (max 1 (ceiling footprint 8)))
           (mvs       (find-symbol "MAKE-SCRATCH-VECTOR" :crisp.compiler))
           (ulong-sym (find-symbol "ULONG" :crisp.compiler)))
      (log:debug "222: make-scratch-soa-vector ~s ~d ~s -> footprint ~d bytes, ~d ulong words"
                 struct-type nn address-space footprint words)
      `(%soa-over-scratch ,struct-type ,address-space ,nn
                          (,mvs ,ulong-sym ,words :address-space ,address-space)))))

;; src/analysis/structs.lisp  (new)
(defun analyze-%soa-over-scratch-expression (expr env context location)
  "Endeavour 222: (%soa-over-scratch S addr n scratch-form) -- the compact soa-vector of N
   elements of S over SCRATCH-FORM's storage.  Written by make-scratch-soa-vector only.
   The soa-vector type is instantiated through the compiler first (step 4's lesson: an eval'd
   template leaves its accessors uncompiled)."
  (destructuring-bind (struct addr n scratch-form) (rest expr)
    (let* ((spec    (%expand-soa-vector-type-specifier
                     (list (find-symbol "SOA-VECTOR" :crisp.compiler) struct
                           :address-space addr :align :compact)))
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
      (log:debug "222: %soa-over-scratch => ~s" form)
      (analyze-expression form env context location))))

;; src/analysis/structs.lisp -- MERGE: as above (third copy of the 222 wrapper).
(defun register-struct-analyzers ()
  "Registers the struct analyzers.  Endeavour 222 adds the internal %soa-layout and
   %soa-over-scratch forms, and get-struct / loop-soa-stride."
  (funcall *222-orig-register-struct-analyzers*)
  (setf (gethash '%soa-layout *expression-analyzers*) 'analyze-%soa-layout-expression)
  (setf (gethash '%soa-over-scratch *expression-analyzers*) 'analyze-%soa-over-scratch-expression)
  (dolist (entry '(("GET-STRUCT" . analyze-get-struct-expression)
                   ("LOOP-SOA-STRIDE" . analyze-loop-soa-stride-expression)))
    (let ((sym-cl (find-symbol (car entry) :crisp-language))
          (sym-cc (find-symbol (car entry) :crisp.compiler)))
      (when sym-cl (setf (gethash sym-cl *expression-analyzers*) (cdr entry)))
      (when (and sym-cc (not (eq sym-cc sym-cl)))
        (setf (gethash sym-cc *expression-analyzers*) (cdr entry))))))


;; src/analysis/structs.lisp  (replaced) -- fix: %expand-soa-vector-type-specifier takes
;; (element-type rest-args spec).
(defun analyze-%soa-over-scratch-expression (expr env context location)
  "Endeavour 222: (%soa-over-scratch S addr n scratch-form) -- the compact soa-vector of N
   elements of S over SCRATCH-FORM's storage.  Written by make-scratch-soa-vector only.
   The soa-vector type is instantiated through the compiler first (step 4's lesson: an eval'd
   template leaves its accessors uncompiled)."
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
      (analyze-expression form env context location))))


;;;; ===========================================================================================
;;;; ENDEAVOUR 222 (soa-vector) -- step 8: templating over (soa-vector S ...).
;;;; Template inference matches a mangled argument type (SOA-VECTOR_SAMPLE_GLOBAL_COMPACT) by
;;;; unmangling it to (SOA-VECTOR SAMPLE GLOBAL COMPACT) and matching it positionally.  A keyword
;;;; signature (soa-vector S :address-space :global :align :compact) never matched; its canonical
;;;; positional form (soa-vector S :global :compact) does, and infers S.
;;;; ===========================================================================================

;; src/templates.lisp -- MERGE: canonicalize the soa-vector signature at the top of
;; match-template-arg (or in normalize-template-sig-type) and drop this wrapper.
(defvar *222-orig-match-template-arg* (fdefinition 'match-template-arg))
(defun match-template-arg (raw-sig-type arg-type inference-map template-params)
  "Recursively matches sig-type against arg-type, updating inference-map.
   Endeavour 222: a soa-vector signature is matched in its canonical positional form
   (soa-vector S addr align), the shape an unmangled soa-vector argument type has."
  (let ((sig raw-sig-type))
    (when (and (consp sig) (symbolp (first sig))
               (string-equal (symbol-name (first sig)) "SOA-VECTOR")
               (some #'keywordp (cddr sig)))
      (let ((canon (ignore-errors (%expand-soa-vector-type-specifier (second sig) (cddr sig) sig))))
        (when canon
          (log:debug "222: template signature ~s matched as ~s" sig canon)
          (setf sig canon))))
    (funcall *222-orig-match-template-arg* sig arg-type inference-map template-params)))


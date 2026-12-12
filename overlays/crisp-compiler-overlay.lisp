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

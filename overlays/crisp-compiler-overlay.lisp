;;;; HOT-PATCH OVERLAY for CRISP.COMPILER
;;;;
;;;; INSTRUCTIONS:
;;;; 1. APPEND new/fixed function definitions to the end of this file.
;;;; 2. Add a comment naming the original file (e.g. ;; src/compiler.lisp).
;;;; 3. Do not modify the original file in src/ until cleanup time.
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


;;;; ======================================================================================================
;;;; Endeavour 220 -- in-XXXX / out-XXXX, and NAMED specializations of templated aliases in the .metacrisp
;;;; See tests/spec/220-in-out-xxxx/in-out-xxxx.md.
;;;;
;;;; (in-vec float :compact) is a specialization of a templated def-type.  The compiler always expanded it
;;;; correctly, but the .metacrisp wrote the unexpanded form as the parameter's :type and left the template
;;;; out of :aliases -- and every metacrisp reader (L0 / CUDA hoist, Python API) resolves alias NAMES only,
;;;; so the generated launcher silently set up no kernel arguments.  Decision (b): a specialization used at
;;;; the kernel boundary gets an implicit NAME (IN-VEC_FLOAT_COMPACT, like a templated struct's POINT_INT),
;;;; registered as a plain alias and written to :aliases.  No metacrisp reader changes.
;;;; ======================================================================================================

;; src/environment.lisp  (NEW.  At the fold, parse-type-specifier's "0.1 Template Aliases" branch should
;;                        call this instead of keeping its own inline copy of the same expansion.)
(defun %220-expand-template-alias-application (spec)
  "Endeavour 220.  The expansion of SPEC, an application of a (templated) def-type such as
   (in-vec float :compact): the alias body with its template parameters replaced by the leading
   arguments, and any further arguments (extra keys, e.g. :cache :streaming) appended.  The same
   expansion parse-type-specifier performs, kept unparsed so it can be written to the .metacrisp."
  (let* ((alias-def     (gethash (first spec) *crisp-template-aliases*))
         (params        (car alias-def))
         (body-spec     (cdr alias-def))
         (args          (rest spec))
         (required-args (subseq args 0 (min (length args) (length params))))
         (rest-args     (subseq args (length required-args)))
         (expanded      (sublis (pairlis params required-args) body-spec)))
    (cond ((and rest-args (consp expanded)) (append expanded rest-args))
          (rest-args (cons expanded rest-args))
          (t expanded))))

;; src/metadata.lisp
(defun %220-template-alias-application-p (spec)
  "Endeavour 220.  T if SPEC is an application of a def-type alias, e.g. (in-vec float :compact) or
   (my-cell :address-space :local): a list headed by a non-keyword symbol registered in
   *crisp-template-aliases*.  Storage-handle constructors (vector, cell ..) and struct types are not
   aliases, so they never match."
  (and (consp spec)
       (symbolp (first spec))
       (first spec)
       (not (keywordp (first spec)))
       (nth-value 1 (gethash (first spec) *crisp-template-aliases*))
       t))

;; src/metadata.lisp
(defun %220-specialization-name (spec)
  "Endeavour 220.  The implicit name of the specialization SPEC: the alias name and every argument
   (flattened) joined by underscores, in the alias's package -- (in-vec float :compact) =>
   IN-VEC_FLOAT_COMPACT, (in-vec float :compact :cache (:streaming :prefetch 256)) =>
   IN-VEC_FLOAT_COMPACT_CACHE_STREAMING_PREFETCH_256.  Mirrors the POINT_INT naming of templated structs."
  (let ((parts nil))
    (labels ((walk (x)
               (cond ((consp x) (mapc #'walk x))
                     ((null x) (push "NIL" parts))
                     ((symbolp x) (push (symbol-name x) parts))
                     ((stringp x) (push x parts))
                     (t (push (princ-to-string x) parts)))))
      (walk (rest spec)))
    (intern (format nil "~a~{_~a~}" (symbol-name (first spec)) (nreverse parts))
            (or (symbol-package (first spec)) (find-package :crisp-language)))))

;; src/metadata.lisp
(defun %220-name-template-alias-applications (spec)
  "Endeavour 220.  SPEC with every specialization of a def-type alias replaced by a NAMED plain alias.
   Each specialization is expanded (%220-expand-template-alias-application), its expansion named in
   turn (an alias body may itself use a specialization, e.g. (out-vec T :compact)), and the result
   registered in *crisp-type-aliases* / *crisp-template-aliases* exactly as a plain def-type would be.
   Idempotent: a name already registered with the same expansion is reused; a clash with a DIFFERENT
   expansion (a user alias that happens to carry the generated name) gets a numeric suffix."
  (cond
    ((%220-template-alias-application-p spec)
     (let* ((expanded (%220-name-template-alias-applications
                       (%220-expand-template-alias-application spec)))
            (base     (%220-specialization-name spec))
            (name     base))
       (loop for n from 2
             for existing = (gethash name *crisp-type-aliases*)
             while (and existing (not (equal existing expanded)))
             do (log:warn "220: alias name ~a is taken by a different type ~s; trying a suffix" name existing)
                (setf name (intern (format nil "~a_~d" (symbol-name base) n) (symbol-package base))))
       (unless (gethash name *crisp-type-aliases*)
         (log:debug "220: naming specialization ~s as ~a = ~s" spec name expanded)
         (setf (gethash name *crisp-type-aliases*) expanded)
         (setf (gethash name *crisp-template-aliases*) (cons nil expanded)))
       name))
    ((consp spec) (mapcar #'%220-name-template-alias-applications spec))
    (t spec)))

;; src/metadata.lisp  (at the fold: put the naming call at the top of %host-visible-type itself)
(defvar *220-orig-host-visible-type* (fdefinition '%host-visible-type)
  "Endeavour 220.  The original %host-visible-type, wrapped below.")

(defun %host-visible-type (type-spec)
  "TYPE-SPEC with every derived NUMERIC type replaced by its primitive.  A hoist reads metadata alone
   and has no type registry, so `(vector q-c ..)` reached the generated C++ as an undeclared `q_c`
   (endeavour 202).  The primitive is the true host ABI.  Derived STRUCT types are left alone: their
   name is what the host's struct lookup wants.

   Endeavour 220: first, every specialization of a templated alias, e.g. (in-vec float :compact), is
   replaced by its implicit NAME (%220-name-template-alias-applications): a metacrisp reader resolves
   alias names only."
  (funcall *220-orig-host-visible-type* (%220-name-template-alias-applications type-spec)))

;; src/metadata.lisp  (at the fold: merge the second walk into collect-kernel-dependencies itself)
(defvar *220-orig-collect-kernel-dependencies* (fdefinition 'collect-kernel-dependencies)
  "Endeavour 220.  The original collect-kernel-dependencies, wrapped below.")

(defun collect-kernel-dependencies (kernel-names)
  "Returns (values used-aliases used-structs) for KERNEL-NAMES: the def-type aliases and structs their
   declared parameter types reach, for the .metacrisp.

   Endeavour 220: after the original walk, a second walk over the declared types and the targets of
   every alias found names each specialization of a templated alias (%220-name-template-alias-applications)
   and marks those names -- and the aliases their expansions reach -- as used, so :aliases carries the
   whole chain from the parameter's :type down to a vector / matrix / cell / tensor."
  (multiple-value-bind (used-aliases used-structs)
      (funcall *220-orig-collect-kernel-dependencies* kernel-names)
    (let ((seen (make-hash-table :test 'equal))
          (seeds (alexandria:hash-table-keys used-aliases)))
      (labels ((visit (spec)
                 (unless (gethash spec seen)
                   (setf (gethash spec seen) t)
                   (cond
                     ((%220-template-alias-application-p spec)
                      (let ((name (%220-name-template-alias-applications spec)))
                        (log:debug "220: ~a uses specialization ~s -> ~a" kernel-names spec name)
                        (setf (gethash name used-aliases) t)
                        (visit (gethash name *crisp-type-aliases*))))
                     ((consp spec) (mapc #'visit spec))
                     ((and spec (symbolp spec) (not (keywordp spec))
                           (gethash spec *crisp-type-aliases*))
                      (setf (gethash spec used-aliases) t)
                      (visit (gethash spec *crisp-type-aliases*)))))))
        (dolist (k-name kernel-names)
          (let ((declared-types (gethash k-name *kernel-declared-signatures*)))
            (if declared-types
                (dolist (param-pair declared-types)
                  (visit (if (consp param-pair) (cdr param-pair) param-pair)))
                (dolist (sig (gethash k-name *function-table*))
                  (dolist (param-def (function-signature-parameters sig))
                    (visit (parameter-def-type param-def)))))))
        (dolist (alias seeds)
          (visit (gethash alias *crisp-type-aliases*)))))
    (values used-aliases used-structs)))

;; src/compiler.lisp  (NEW.  At the fold, initialize-compiler calls it right after initialize-templates.)
(defparameter *220-builtin-handle-aliases-source*
  "(with-template-type (T A)
     (def-type in-vec  (vector T :align A :address-space :global))
     (def-type out-vec (vector T :align A :address-space :global))
     (def-type in-mat  (matrix T :align A :address-space :global))
     (def-type out-mat (matrix T :align A :address-space :global)))
   (with-template-type (T)
     (def-type in-cell  (cell T :address-space :global))
     (def-type out-cell (cell T :address-space :global)))"
  "Endeavour 220.  The built-in in-XXXX / out-XXXX storage-handle aliases, as Crisp source.  Read in the
   :crisp-language package and evaluated, they register exactly what the same forms in a user's file
   would -- so a user's own (def-type in-vec ...) simply replaces one for that compile.")

(defun %220-register-builtin-handle-aliases ()
  "Endeavour 220.  Register the built-in in-vec / out-vec / in-mat / out-mat / in-cell / out-cell
   templated aliases (*220-builtin-handle-aliases-source*).  initialize-compiler clears both alias
   tables, so this runs after every clear."
  (let ((*package* (find-package :crisp-language)))
    (with-input-from-string (s *220-builtin-handle-aliases-source*)
      (loop for form = (read s nil :eof)
            until (eq form :eof)
            do (eval form))))
  (log:debug "220: registered the built-in in-/out- storage-handle aliases"))

;; src/compiler.lisp  (at the fold: call %220-register-builtin-handle-aliases inside initialize-compiler)
(defvar *220-orig-initialize-compiler* (fdefinition 'initialize-compiler)
  "Endeavour 220.  The original initialize-compiler, wrapped below.")

(defun initialize-compiler (&rest args)
  "Initializes (resets) the compiler's state for a new compilation; ARGS are the original keyword
   arguments (:log-level, :differentiate, :runtime-checks, precision and denormal modes, ...).

   Endeavour 220: then registers the built-in in-/out- storage-handle aliases, which the reset cleared."
  (multiple-value-prog1 (apply *220-orig-initialize-compiler* args)
    (%220-register-builtin-handle-aliases)))

;; src/metadata-val.lisp
(defun validate-220-handle-types-resolvable (metadata-path)
  "Endeavour 220 spec validator.  METADATA-PATH is a .metacrisp path, or a list of them (one per kernel).
   Every storage-handle parameter (one carrying :address-space) of every kernel must have a :type that a
   metacrisp reader can resolve: following alias NAMES through the :aliases block must end in a list
   headed by VECTOR, MATRIX, CELL or TENSOR.  An unexpanded specialization such as (in-vec float :compact)
   fails -- that is the pre-220 bug.  Also fails if no storage-handle parameter was checked at all."
  (let ((paths (if (listp metadata-path) metadata-path (list metadata-path)))
        (ok t)
        (checked 0))
    (dolist (p paths)
      (let* ((forms   (let ((*package* (find-package :crisp-language))) (uiop:read-file-forms p)))
             (aliases (loop for d in (rest (find :aliases forms :key #'car))
                            when (and (consp d) (string-equal (symbol-name (first d)) "DEF-TYPE"))
                              collect (cons (symbol-name (second d)) (third d))))
             (kernels (rest (find :kernels forms :key #'car))))
        (flet ((resolve (type)
                 (loop repeat 32
                       while (and (symbolp type) type (not (keywordp type))
                                  (assoc (symbol-name type) aliases :test #'string-equal))
                       do (setf type (cdr (assoc (symbol-name type) aliases :test #'string-equal))))
                 type))
          (dolist (k kernels)
            (dolist (decl (getf k :declared-signature))
              (when (getf decl :address-space)
                (incf checked)
                (let* ((type (getf decl :type))
                       (r    (resolve type)))
                  (if (and (consp r) (symbolp (first r))
                           (member (symbol-name (first r)) '("VECTOR" "MATRIX" "CELL" "TENSOR")
                                   :test #'string-equal))
                      (log:info "220 validator: ~a ~a: ~s resolves to ~s" (getf k :name) (getf decl :name) type r)
                      (progn
                        (log:error "220 validator: ~a ~a: :type ~s does not resolve through :aliases (got ~s)"
                                   (getf k :name) (getf decl :name) type r)
                        (setf ok nil))))))))))
    (when (zerop checked)
      (log:error "220 validator: no storage-handle parameter found in ~a" metadata-path)
      (setf ok nil))
    ok))


;;;; ------------------------------------------------------------------------------------------------------
;;;; Endeavour 220, second cut (2026-12-09).  Supersedes %220-name-template-alias-applications and the
;;;; collect-kernel-dependencies wrapper above; adds serialize-aliases and the visit-toplevel-form hook.
;;;;
;;;; (1) Names belong in a parameter's :type ONLY.  An alias TARGET written as a name, e.g.
;;;;     (def-type fvec in-vec_float_compact), is emitted by the L0 hoist as a C++ typedef (that path is for
;;;;     scalar aliases like (def-type iii int)) and broke 07's launcher.  So alias targets are written fully
;;;;     EXPANDED: (def-type fvec (vector float ..)).
;;;; (2) A storage-handle type that reaches a kernel only INLINE or through a template application never had
;;;;     its record accessors (length__tensor_.. etc.) instantiated: they are instantiated as a side effect of
;;;;     valid-type-p at TOP-LEVEL time, which only a def-type form triggered.  The module then IMPORTED
;;;;     length__.., and zeKernelCreate failed (ZE_RESULT_ERROR_INVALID_KERNEL_NAME).  Pre-existing for inline
;;;;     types; 220 made it the common case.  Fix: before a def-function is visited, run valid-type-p on every
;;;;     storage-handle type its declarations name -- the same call, at the same point, as def-type.
;;;; ------------------------------------------------------------------------------------------------------

;; src/metadata.lisp
(defun %220-expand-specializations (spec)
  "Endeavour 220.  SPEC with every specialization of a def-type alias replaced, recursively, by its full
   expansion (%220-expand-template-alias-application) -- no names.  (out-vec float :compact) =>
   (vector float :align :compact :address-space :global).  Used for alias TARGETS in the .metacrisp."
  (cond ((%220-template-alias-application-p spec)
         (%220-expand-specializations (%220-expand-template-alias-application spec)))
        ((consp spec) (mapcar #'%220-expand-specializations spec))
        (t spec)))

;; src/metadata.lisp
(defun %220-name-template-alias-applications (spec)
  "Endeavour 220.  SPEC with every specialization of a def-type alias replaced by a NAMED plain alias,
   e.g. (in-vec float :compact) => IN-VEC_FLOAT_COMPACT, registered in *crisp-type-aliases* /
   *crisp-template-aliases* exactly as a plain def-type would be, with its FULL expansion as the target
   (%220-expand-specializations).  Used for a parameter's :type in the .metacrisp.
   Idempotent: a name already registered with the same expansion is reused; a clash with a DIFFERENT
   expansion (a user alias that happens to carry the generated name) gets a numeric suffix."
  (cond
    ((%220-template-alias-application-p spec)
     (let* ((expanded (%220-expand-specializations spec))
            (base     (%220-specialization-name spec))
            (name     base))
       (loop for n from 2
             for existing = (gethash name *crisp-type-aliases*)
             while (and existing (not (equal existing expanded)))
             do (log:warn "220: alias name ~a is taken by a different type ~s; trying a suffix" name existing)
                (setf name (intern (format nil "~a_~d" (symbol-name base) n) (symbol-package base))))
       (unless (gethash name *crisp-type-aliases*)
         (log:debug "220: naming specialization ~s as ~a = ~s" spec name expanded)
         (setf (gethash name *crisp-type-aliases*) expanded)
         (setf (gethash name *crisp-template-aliases*) (cons nil expanded)))
       name))
    ((consp spec) (mapcar #'%220-name-template-alias-applications spec))
    (t spec)))

;; src/metadata.lisp  (at the fold: merge the second walk into collect-kernel-dependencies itself)
(defun collect-kernel-dependencies (kernel-names)
  "Returns (values used-aliases used-structs) for KERNEL-NAMES: the def-type aliases and structs their
   declared parameter types reach, for the .metacrisp.

   Endeavour 220: after the original walk, every specialization of a templated alias in a declared
   parameter type, e.g. (in-vec float :compact), is NAMED (%220-name-template-alias-applications) and the
   name marked used, so :aliases carries it.  The name's target is fully expanded, so nothing further is
   needed for it; specializations inside other aliases' targets are expanded by serialize-aliases."
  (multiple-value-bind (used-aliases used-structs)
      (funcall *220-orig-collect-kernel-dependencies* kernel-names)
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

;; src/metadata.lisp
(defun serialize-aliases (stream aliases-hash)
  "Writes the .metacrisp (:aliases ..) section: one (def-type NAME TARGET) per alias in ALIASES-HASH,
   sorted by name, TARGET in its host-visible form (%host-visible-type).

   Endeavour 220: TARGET is written with every specialization of a templated alias fully expanded
   (%220-expand-specializations), never as a name -- the L0 hoist emits a C++ typedef for an alias whose
   target is a symbol, which is right for (def-type iii int) and wrong for a storage handle."
  (format stream "(:aliases~%")
  (let ((aliases (alexandria:hash-table-keys aliases-hash)))
    (setf aliases (sort aliases #'string< :key #'symbol-name))
    (dolist (alias aliases)
      (let ((target (gethash alias *crisp-type-aliases*)))
        (format stream "  (def-type ~a " (strip-package-qualifiers alias))
        (print-without-packages (%host-visible-type (%220-expand-specializations target)) stream)
        (format stream ")~%"))))
  (format stream "  )~%~%"))

;; src/analysis/core.lisp
(defun %220-storage-handle-spec-p (spec)
  "Endeavour 220.  T if SPEC is a storage-handle type written out -- a list headed by CELL, VECTOR,
   MATRIX or TENSOR -- or an application of a def-type alias, e.g. (in-vec float :compact)."
  (and (consp spec)
       (symbolp (first spec))
       (first spec)
       (or (member (symbol-name (first spec)) '("CELL" "VECTOR" "MATRIX" "TENSOR") :test #'string-equal)
           (%220-template-alias-application-p spec))
       t))

;; src/analysis/core.lisp
(defun %220-instantiate-declared-handle-types (form)
  "Endeavour 220.  Before the def-function FORM is visited, run valid-type-p on every storage-handle type
   its declarations name (%220-storage-handle-spec-p), so the handle's record -- with its accessor
   functions, e.g. length__tensor_float_1_global_compact_last -- is instantiated now, at top-level time,
   exactly as a def-type form instantiates it.  Without this, a type that reached a kernel only inline or
   through a template application left those accessors declared but never defined.
   Best effort: a type that fails here is left for the analyzer, which reports it properly."
  (let ((seen nil))
    (labels ((walk (x)
               (when (consp x)
                 (if (%220-storage-handle-spec-p x)
                     (unless (member x seen :test #'equal)
                       (push x seen)
                       (handler-case
                           (log:debug "220: pre-instantiating ~s for ~a -> ~a" x (second form) (valid-type-p x))
                         (error (e)
                           (log:debug "220: pre-instantiation of ~s for ~a declined: ~a" x (second form) e))))
                     (mapc #'walk x)))))
      (dolist (sub (cdddr form))
        (when (and (consp sub) (symbolp (first sub)) (string-equal (symbol-name (first sub)) "DECLARE"))
          (mapc #'walk (rest sub)))))))

;; src/analysis/core.lisp
(defun visit-toplevel-form (form location visitor-fn)
  "Endeavour 208 wrapper: a def-function form passes through %208-rewrite-block-kernel (scale-layout
   declarations; block scratch tiles) before both passes see it; then the original walker.

   Endeavour 220: a def-function form's declared storage-handle types are instantiated first
   (%220-instantiate-declared-handle-types), as a def-type form would instantiate them."
  (let ((form (if (and (consp form) (eq (car form) 'def-function)) (%208-rewrite-block-kernel form) form)))
    (when (and (consp form) (eq (car form) 'def-function))
      (%220-instantiate-declared-handle-types form))
    (visit-toplevel-form-base form location visitor-fn)))


;; src/analysis/core.lisp  (Endeavour 220, third cut: supersedes the visit-toplevel-form above.  def-kernel
;;                          EXPLODES each storage handle into raw scalars for the def-function it expands to,
;;                          and rebuilds the handles in a let; so the handle types are visible only on the
;;                          def-kernel form itself, which the walker sees before expanding it.)
(defun visit-toplevel-form (form location visitor-fn)
  "Endeavour 208 wrapper: a def-function form passes through %208-rewrite-block-kernel (scale-layout
   declarations; block scratch tiles) before both passes see it; then the original walker.

   Endeavour 220: the storage-handle types declared by a def-kernel form (before it expands and explodes
   its handles into scalars) or a def-function form are instantiated first
   (%220-instantiate-declared-handle-types), as a def-type form would instantiate them."
  (let ((form (if (and (consp form) (eq (car form) 'def-function)) (%208-rewrite-block-kernel form) form)))
    (when (and (consp form) (symbolp (car form))
               (member (symbol-name (car form)) '("DEF-FUNCTION" "DEF-KERNEL") :test #'string=))
      (%220-instantiate-declared-handle-types form))
    (visit-toplevel-form-base form location visitor-fn)))


;; src/analysis/core.lisp  (Endeavour 220, fourth cut: supersedes the copy above, which called valid-type-p
;;                          INSIDE log:debug's arguments -- log4cl evaluates those only when debug logging is
;;                          on, so the instantiation silently happened only under --log-level=debug.)
(defun %220-instantiate-declared-handle-types (form)
  "Endeavour 220.  Before the def-kernel / def-function FORM is visited, run valid-type-p on every
   storage-handle type its declarations name (%220-storage-handle-spec-p), so the handle's record -- with
   its accessor functions, e.g. length__tensor_float_1_global_compact_last -- is instantiated now, at
   top-level time, exactly as a def-type form instantiates it.  Without this, a type that reached a kernel
   only inline or through a template application left those accessors declared but never defined.
   Best effort: a type that fails here is left for the analyzer, which reports it properly."
  (let ((seen nil))
    (labels ((walk (x)
               (when (consp x)
                 (if (%220-storage-handle-spec-p x)
                     (unless (member x seen :test #'equal)
                       (push x seen)
                       (handler-case
                           (let ((valid (valid-type-p x)))
                             (log:debug "220: pre-instantiated ~s for ~a -> ~a" x (second form) valid))
                         (error (e)
                           (log:debug "220: pre-instantiation of ~s for ~a declined: ~a" x (second form) e))))
                     (mapc #'walk x)))))
      (dolist (sub (cdddr form))
        (when (and (consp sub) (symbolp (first sub)) (string-equal (symbol-name (first sub)) "DECLARE"))
          (mapc #'walk (rest sub)))))))


;; src/compiler.lisp  (Endeavour 220: supersedes the defparameter above.  The template parameters are named
;;                     ELEMENT-TYPE and ALIGN, not T and A, because the arity error below names them.)
(defparameter *220-builtin-handle-aliases-source*
  "(with-template-type (element-type align)
     (def-type in-vec  (vector element-type :align align :address-space :global))
     (def-type out-vec (vector element-type :align align :address-space :global))
     (def-type in-mat  (matrix element-type :align align :address-space :global))
     (def-type out-mat (matrix element-type :align align :address-space :global)))
   (with-template-type (element-type)
     (def-type in-cell  (cell element-type :address-space :global))
     (def-type out-cell (cell element-type :address-space :global)))"
  "Endeavour 220.  The built-in in-XXXX / out-XXXX storage-handle aliases, as Crisp source.  Read in the
   :crisp-language package and evaluated, they register exactly what the same forms in a user's file
   would -- so a user's own (def-type in-vec ...) simply replaces one for that compile.")

;; src/analysis/core.lisp
(defun %220-check-template-alias-arity (spec form)
  "Endeavour 220.  Refuse SPEC, an application of a templated def-type alias inside FORM (a def-kernel or
   def-function), when it gives fewer arguments than the alias has template parameters -- e.g.
   (in-vec float) for (in-vec ELEMENT-TYPE ALIGN).  Without this the expansion died inside PAIRLIS with
   'The lists of keys and data are of unequal length'.  Parameter lists carrying lambda keywords
   (&optional ..) are left alone."
  (let* ((params (car (gethash (first spec) *crisp-template-aliases*)))
         (given  (length (rest spec))))
    (when (and params
               (notany (lambda (p) (and (symbolp p) (char= #\& (char (symbol-name p) 0)))) params)
               (< given (length params)))
      (error 'crisp-compiler-error
             :message (format nil "In ~(~a~): the type ~(~s~) is missing template arguments.  ~(~a~) takes ~d (~{~(~a~)~^ ~}), but ~d ~:*~[were~;was~:;were~] given -- e.g. (~(~a~) float :compact) for a vector or matrix, (~(~a~) float) for a cell."
                              (second form) spec (first spec) (length params) params given
                              (first spec) (first spec))))))

;; src/analysis/core.lisp  (Endeavour 220, fifth cut: supersedes the copy above; adds the arity check.)
(defun %220-instantiate-declared-handle-types (form)
  "Endeavour 220.  Before the def-kernel / def-function FORM is visited, run valid-type-p on every
   storage-handle type its declarations name (%220-storage-handle-spec-p), so the handle's record -- with
   its accessor functions, e.g. length__tensor_float_1_global_compact_last -- is instantiated now, at
   top-level time, exactly as a def-type form instantiates it.  Without this, a type that reached a kernel
   only inline or through a template application left those accessors declared but never defined.
   An application of a templated alias with too few arguments is refused first
   (%220-check-template-alias-arity).  Otherwise best effort: a type that fails here is left for the
   analyzer, which reports it properly."
  (let ((seen nil))
    (labels ((walk (x)
               (when (consp x)
                 (if (%220-storage-handle-spec-p x)
                     (unless (member x seen :test #'equal)
                       (push x seen)
                       (when (%220-template-alias-application-p x)
                         (%220-check-template-alias-arity x form))
                       (handler-case
                           (let ((valid (valid-type-p x)))
                             (log:debug "220: pre-instantiated ~s for ~a -> ~a" x (second form) valid))
                         (error (e)
                           (log:debug "220: pre-instantiation of ~s for ~a declined: ~a" x (second form) e))))
                     (mapc #'walk x)))))
      (dolist (sub (cdddr form))
        (when (and (consp sub) (symbolp (first sub)) (string-equal (symbol-name (first sub)) "DECLARE"))
          (mapc #'walk (rest sub)))))))


;; src/analysis/core.lisp  (Endeavour 220: supersedes the copy above -- :crisp.compiler shadows CHAR, so it
;;                          must be cl:char.)
(defun %220-check-template-alias-arity (spec form)
  "Endeavour 220.  Refuse SPEC, an application of a templated def-type alias inside FORM (a def-kernel or
   def-function), when it gives fewer arguments than the alias has template parameters -- e.g.
   (in-vec float) for (in-vec ELEMENT-TYPE ALIGN).  Without this the expansion died inside PAIRLIS with
   'The lists of keys and data are of unequal length'.  Parameter lists carrying lambda keywords
   (&optional ..) are left alone."
  (let* ((params (car (gethash (first spec) *crisp-template-aliases*)))
         (given  (length (rest spec))))
    (when (and params
               (notany (lambda (p) (and (symbolp p) (cl:char= #\& (cl:char (symbol-name p) 0)))) params)
               (< given (length params)))
      (error 'crisp-compiler-error
             :message (format nil "In ~(~a~): the type ~(~s~) is missing template arguments.  ~(~a~) takes ~d (~{~(~a~)~^ ~}), but ~d ~:*~[were~;was~:;were~] given -- e.g. (~(~a~) float :compact) for a vector or matrix, (~(~a~) float) for a cell."
                              (second form) spec (first spec) (length params) params given
                              (first spec) (first spec))))))


;; src/analysis/core.lisp  (Endeavour 220: supersedes the copy above -- clearer message; the error reporter
;;                          adds the final period itself.)
(defun %220-check-template-alias-arity (spec form)
  "Endeavour 220.  Refuse SPEC, an application of a templated def-type alias inside FORM (a def-kernel or
   def-function), when it gives fewer arguments than the alias has template parameters -- e.g.
   (in-vec float) for (in-vec ELEMENT-TYPE ALIGN).  Without this the expansion died inside PAIRLIS with
   'The lists of keys and data are of unequal length'.  The message shows the full shape, and the legal
   aligns when a parameter is named ALIGN (the built-ins).  Parameter lists carrying lambda keywords
   (&optional ..) are left alone."
  (let* ((params  (car (gethash (first spec) *crisp-template-aliases*)))
         (given   (length (rest spec)))
         (align-p (find "ALIGN" params :key (lambda (p) (and (symbolp p) (symbol-name p))) :test #'equal)))
    (when (and params
               (notany (lambda (p) (and (symbolp p) (cl:char= #\& (cl:char (symbol-name p) 0)))) params)
               (< given (length params)))
      (error 'crisp-compiler-error
             :message (format nil "In ~(~a~): the type ~(~s~) is missing template arguments: ~(~a~) takes ~d, (~(~a~)~{ ~(~a~)~}), but ~d ~:*~[were~;was~:;were~] given~@[.  The align is one of :compact, :strided or :compact-offset~]"
                              (second form) spec (first spec) (length params) (first spec) params given
                              align-p)))))


;; src/analysis/core.lisp  (Endeavour 220: supersedes the copy above -- prints the type without a package
;;                          prefix in every caller's *package*: the in-process spec runner showed
;;                          crisp-language::in-vec.)
(defun %220-check-template-alias-arity (spec form)
  "Endeavour 220.  Refuse SPEC, an application of a templated def-type alias inside FORM (a def-kernel or
   def-function), when it gives fewer arguments than the alias has template parameters -- e.g.
   (in-vec float) for (in-vec ELEMENT-TYPE ALIGN).  Without this the expansion died inside PAIRLIS with
   'The lists of keys and data are of unequal length'.  The message shows the full shape, and the legal
   aligns when a parameter is named ALIGN (the built-ins).  Parameter lists carrying lambda keywords
   (&optional ..) are left alone."
  (let* ((params  (car (gethash (first spec) *crisp-template-aliases*)))
         (given   (length (rest spec)))
         (align-p (find "ALIGN" params :key (lambda (p) (and (symbolp p) (symbol-name p))) :test #'equal)))
    (when (and params
               (notany (lambda (p) (and (symbolp p) (cl:char= #\& (cl:char (symbol-name p) 0)))) params)
               (< given (length params)))
      (error 'crisp-compiler-error
             :message (let ((*package* (find-package :crisp-language)))
                        (format nil "In ~(~a~): the type ~(~s~) is missing template arguments: ~(~a~) takes ~d, (~(~a~)~{ ~(~a~)~}), but ~d ~:*~[were~;was~:;were~] given~@[.  The align is one of :compact, :strided or :compact-offset~]"
                                (second form) spec (first spec) (length params) (first spec) params given
                                align-p))))))


;; src/analysis/core.lisp  (Endeavour 220: supersedes the copy above.  The pre-instantiation hook must not
;;                          touch applications of PLAIN aliases: in 026/errors/05-06 a declaration
;;                          #'(bar => bar) with (def-type bar bar) looked like an application of BAR, and
;;                          valid-type-p on it exhausted the stack before the analyzer could report
;;                          "Recursive type alias detected".  Plain aliases are left to the analyzer, as
;;                          before 220.)
(defun %220-templated-alias-application-p (spec)
  "Endeavour 220.  T if SPEC is an application of a TEMPLATED def-type alias -- one registered with
   template parameters, e.g. (in-vec float :compact).  A list headed by a plain alias, such as the
   function type (bar => bar), is not."
  (and (%220-template-alias-application-p spec)
       (car (gethash (first spec) *crisp-template-aliases*))
       t))

(defun %220-storage-handle-spec-p (spec)
  "Endeavour 220.  T if SPEC is a storage-handle type written out -- a list headed by CELL, VECTOR,
   MATRIX or TENSOR -- or an application of a TEMPLATED def-type alias, e.g. (in-vec float :compact)
   (%220-templated-alias-application-p).  Plain aliases are left to the analyzer."
  (and (consp spec)
       (symbolp (first spec))
       (first spec)
       (or (member (symbol-name (first spec)) '("CELL" "VECTOR" "MATRIX" "TENSOR") :test #'string-equal)
           (%220-templated-alias-application-p spec))
       t))

;;;; HOT-PATCH OVERLAY for CRISP.COMPILER
;;;;
;;;; INSTRUCTIONS:
;;;; 1. APPEND new/fixed function definitions to the end of this file.
;;;; 2. Add a comment naming the original file (e.g. ;; src/compiler.lisp).
;;;; 3. Do not modify the original file in src/ until cleanup time.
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


;;; =============================================================================================
;;; Endeavour 219 (bool-and-not), 2026-12-08.  Each definition is preceded by the src file it folds
;;; into.  ALSO: src/package.lisp was patched directly (bool / to-bool exported from crisp.compiler and
;;; imported + exported by crisp-language) -- a defpackage cannot be overlaid.  true / false are NOT
;;; exported (parachute exports both: name conflict in crisp.tests); they are matched by symbol name.
;;; =============================================================================================

;; src/types/registry.lisp
(defun initialize-crisp-types ()
  "Populates *crisp-types* with built-in scalar types and device vector types."
  (clrhash *crisp-types*)
  ;; --- Scalar types (unchanged from original) ---
  (let ((types
            `(;; Signed Integers
              (char ,#'llvm-int8-type 8 :signed-int)
              (short ,#'llvm-int16-type 16 :signed-int)
              (int ,(lambda () (llvm-int32-type)) 32 :signed-int)
              (long ,#'llvm-int64-type 64 :signed-int)
              ;; Unsigned Integers
              (uchar ,#'llvm-int8-type 8 :unsigned-int)
              (ushort ,#'llvm-int16-type 16 :unsigned-int)
              (uint ,(lambda () (llvm-int32-type)) 32 :unsigned-int)
              (ulong ,#'llvm-int64-type 64 :unsigned-int)
              ;; Endeavour 219 (D-219-1): bool is i32 0/1 in codegen -- what comparisons already
              ;; produce.  :unsigned-int so every integer path (conditions, zext widening, stores)
              ;; takes it unchanged; its TYPE identity (bool -> int widening only, never back) lives in
              ;; the derivation graph, see initialize-type-hierarchy.
              (bool ,(lambda () (llvm-int32-type)) 32 :unsigned-int)
              ;; Floating Point
              (half ,#'llvm-half-type 16 :float)
              (bfloat16 ,#'llvm-bfloat-type 16 :float)
              (float ,#'llvm-float-type 32 :float)
              (double ,#'llvm-double-type 64 :float)
              ;; Void
              (void ,#'llvm-void-type 0 :void)
              (voidp ,(lambda () (llvm-pointer-type (llvm-int8-type) 0)) 64 :pointer)
              ;; Meta Types
              (type-spec ,#'llvm-void-type 0 :meta)
              ;; Pointer
              (c-pointer ,(lambda () (llvm-pointer-type (llvm-int8-type) 0)) 8 :pointer))))
    (loop for (name llvm-fn size category) in types
          do (setf (gethash name *crisp-types*)
               (make-crisp-type :name name
                                :llvm-type-fn llvm-fn
                                :size size
                                :category category))))
  ;; --- Device vector types ---
  ;; Each base type paired with its element-llvm-fn, element size (bits), and category.
  ;; Symbols are interned in :crisp-language so Crisp source lookups succeed.
  (let ((cl-pkg (find-package :crisp-language))
        (base-specs
         (list (list 'char   #'llvm-int8-type   8  :signed-int)
               (list 'uchar  #'llvm-int8-type   8  :unsigned-int)
               (list 'short  #'llvm-int16-type  16 :signed-int)
               (list 'ushort #'llvm-int16-type  16 :unsigned-int)
               (list 'int    (lambda () (llvm-int32-type)) 32 :signed-int)
               (list 'uint   (lambda () (llvm-int32-type)) 32 :unsigned-int)
               (list 'long   #'llvm-int64-type  64 :signed-int)
               (list 'ulong  #'llvm-int64-type  64 :unsigned-int)
               (list 'half   #'llvm-half-type   16 :float)
               (list 'float  #'llvm-float-type  32 :float)
               (list 'double #'llvm-double-type 64 :float))))
    (dolist (spec base-specs)
      (destructuring-bind (base-sym elem-fn elem-bits _cat) spec
        (declare (ignore _cat))
        (dolist (width '(2 3 4))
          (let* ((vec-name-cl   (intern (format nil "~a~a" (symbol-name base-sym) width) cl-pkg))
                 ;; Also intern in :crisp.compiler so cell/template machinery can resolve.
                 ;; Use explicit package (not *package*) since this fn may be called with any *package*.
                 (vec-name-comp (intern (format nil "~a~a" (symbol-name base-sym) width)
                                       (find-package :crisp.compiler)))
                 ;; Capture loop variables for the lambda
                 (fn   elem-fn)
                 (w    width)
                 (entry (make-crisp-type
                         :name        vec-name-cl
                         :llvm-type-fn (lambda () (llvm-vector-type (funcall fn) w))
                         :size        (* elem-bits width)
                         :category    :device-vector)))
            (setf (gethash vec-name-cl   *crisp-types*) entry)
            (setf (gethash vec-name-comp *crisp-types*) entry)))))))


;; src/type-checker.lisp
(defun get-promoted-type (type-a-name type-b-name)
  "Determines result type of binary operation with alias resolution.
   Now uses type derivation hierarchy (DAG) for promotion rules.
   Cross-package same-name fix: device vector types like USHORT2 may be interned in
   :crisp-language or :crisp.compiler depending on the code path; treat same symbol-name
   as the same type after alias resolution."
  (let ((type-a-name (resolve-type-alias type-a-name))
           (type-b-name (resolve-type-alias type-b-name)))
    (cond
      ;; Endeavour 219: C's integer promotion -- arithmetic (or a comparison) on two bools happens
      ;; in int.  (Two bool if-branches never get here: ensure-branch-compatibility returns early on
      ;; equal types, so (if c p q) stays bool.)
      ((and (%bool-type-p type-a-name) (%bool-type-p type-b-name))
       (log:debug "get-promoted-type: bool and bool promote to int")
       'int)
      ;; Fast path: identical symbols
      ((eq type-a-name type-b-name)
       type-a-name)
      ;; Cross-package same-name: CRISP.COMPILER::USHORT2 vs CRISP-LANGUAGE::USHORT2
      ((and (symbolp type-a-name) (symbolp type-b-name)
            (string= (symbol-name type-a-name) (symbol-name type-b-name)))
       (log:debug "get-promoted-type: cross-package same-name match ~a == ~a" type-a-name type-b-name)
       type-a-name)
      ;; Try DAG-based dominance resolution
      (t
       (let ((dominant-type (resolve-dominance type-a-name type-b-name)))
         (log:debug "get-promoted-type: ~a + ~a => dominant=~a" type-a-name type-b-name dominant-type)
         (if dominant-type
             dominant-type
                 (cond
                  ;; Keywords and symbols implicitly promote to the integer/enum type they are compared against
                  ((and (listp type-b-name) (member (first type-b-name) '(keyword symbol))
                        (symbolp type-a-name)
                        (or (gethash type-a-name *crisp-enums*)
                            (let ((ct (gethash type-a-name *crisp-types*)))
                              (and ct (member (crisp-type-category ct) '(:signed-int :unsigned-int))))))
                   type-a-name)
                  ((and (listp type-a-name) (member (first type-a-name) '(keyword symbol))
                        (symbolp type-b-name)
                        (or (gethash type-b-name *crisp-enums*)
                            (let ((ct (gethash type-b-name *crisp-types*)))
                              (and ct (member (crisp-type-category ct) '(:signed-int :unsigned-int))))))
                   type-b-name)
                  (t
                 ;; Fall back to category + size promotion for types not in hierarchy
             (let ((type-a (gethash type-a-name *crisp-types*))
                   (type-b (gethash type-b-name *crisp-types*)))
               (cond
                ((or (null type-a) (null type-b)) nil)
                ((and (eq (crisp-type-category type-a) (crisp-type-category type-b))
                      (> (crisp-type-size type-b) (crisp-type-size type-a)))
                 type-b-name)
                ((and (eq (crisp-type-category type-a) (crisp-type-category type-b))
                      (> (crisp-type-size type-a) (crisp-type-size type-b)))
                 type-a-name)
                ((and (member (crisp-type-category type-a) '(:signed-int :unsigned-int))
                      (eq (crisp-type-category type-b) :float))
                 type-b-name)
                ((and (member (crisp-type-category type-b) '(:signed-int :unsigned-int))
                      (eq (crisp-type-category type-a) :float))
                 type-a-name)
                (t nil)))))))))))


;; src/analysis/ops.lisp
(defmacro def-comparison-analyzer (name node-constructor op-string)
  `(defun ,name (expr env context location)
     ,(format nil "Analyzes a `(~a ...)` expression -- two operands; more CHAIN, (and (~a a b) (~a b c)) (BUG 127)."
              op-string op-string op-string)
     (let ((n (length (rest expr))))
       (cond
         ((and (> n 2) (string= ,op-string "!="))
          (error 'crisp-compiler-error
                 :message "!= takes exactly two operands.  (Common Lisp's n-ary /= means ALL pairwise different -- n^2 comparisons, and easy to misread -- so Crisp does not offer it; spell out the pairs.)"
                 :source-location location))
         ((> n 2)
          (return-from ,name (analyze-expression (%nary-chain-comparison expr) env context location)))
         ((< n 2)
          (error 'crisp-compiler-error
                 :message (format nil "~a needs two operands; got ~d." ,op-string n)
                 :source-location location))))
     (let* ((left-node (analyze-expression (second expr) env context (append location '(1))))
            (right-node (analyze-expression (third expr) env context (append location '(2))))
            (left-type (get-single-value-type left-node))
            (right-type (get-single-value-type right-node))
            (promoted-type (get-promoted-type left-type right-type)))
       (unless promoted-type
         (error 'crisp-type-error
           :message (format nil "Type mismatch for comparison '~a'. Cannot compare ~a and ~a." ,op-string left-type right-type)
           :source-location location))
       (let ((promoted-left (if (equal left-type promoted-type) left-node (create-implicit-cast left-node promoted-type location)))
             (promoted-right (if (equal right-type promoted-type) right-node (create-implicit-cast right-node promoted-type location))))
         ;; Endeavour 219: a comparison is a bool (still i32 0/1 in codegen; bool widens to int).
         (,node-constructor :type 'bool :left-arg promoted-left :right-arg promoted-right :source-location location)))))


;; src/analysis/ops.lisp
(defun try-constant-fold (node)
  "Attempts to reduce a semantic node to a semantic-literal if possible."
  (typecase node
    (semantic-lt
     (let ((l (try-constant-fold (semantic-lt-left-arg node)))
           (r (try-constant-fold (semantic-lt-right-arg node))))
       (if (and (typep l 'semantic-literal) (typep r 'semantic-literal))
           (make-semantic-literal :value-type 'bool
                                  :value (if (< (semantic-literal-value l) (semantic-literal-value r)) 1 0)
                                  :source-location (semantic-lt-source-location node))
           node)))
    (semantic-gt
     (let ((l (try-constant-fold (semantic-gt-left-arg node)))
           (r (try-constant-fold (semantic-gt-right-arg node))))
       (if (and (typep l 'semantic-literal) (typep r 'semantic-literal))
           (make-semantic-literal :value-type 'bool
                                  :value (if (> (semantic-literal-value l) (semantic-literal-value r)) 1 0)
                                  :source-location (semantic-gt-source-location node))
           node)))
    (semantic-le
     (let ((l (try-constant-fold (semantic-le-left-arg node)))
           (r (try-constant-fold (semantic-le-right-arg node))))
       (if (and (typep l 'semantic-literal) (typep r 'semantic-literal))
           (make-semantic-literal :value-type 'bool
                                  :value (if (<= (semantic-literal-value l) (semantic-literal-value r)) 1 0)
                                  :source-location (semantic-le-source-location node))
           node)))
    (semantic-ge
     (let ((l (try-constant-fold (semantic-ge-left-arg node)))
           (r (try-constant-fold (semantic-ge-right-arg node))))
       (if (and (typep l 'semantic-literal) (typep r 'semantic-literal))
           (make-semantic-literal :value-type 'bool
                                  :value (if (>= (semantic-literal-value l) (semantic-literal-value r)) 1 0)
                                  :source-location (semantic-ge-source-location node))
           node)))
    (semantic-eq
     (let ((l (try-constant-fold (semantic-eq-left-arg node)))
           (r (try-constant-fold (semantic-eq-right-arg node))))
       (if (and (typep l 'semantic-literal) (typep r 'semantic-literal))
           (make-semantic-literal :value-type 'bool
                                  :value (if (= (semantic-literal-value l) (semantic-literal-value r)) 1 0)
                                  :source-location (semantic-eq-source-location node))
           node)))
    (semantic-neq
     (let ((l (try-constant-fold (semantic-neq-left-arg node)))
           (r (try-constant-fold (semantic-neq-right-arg node))))
       (if (and (typep l 'semantic-literal) (typep r 'semantic-literal))
           (make-semantic-literal :value-type 'bool
                                  :value (if (/= (semantic-literal-value l) (semantic-literal-value r)) 1 0)
                                  :source-location (semantic-neq-source-location node))
           node)))
    (t node)))

(def-comparison-analyzer analyze-lt-expression make-semantic-lt "<")
(def-comparison-analyzer analyze-gt-expression make-semantic-gt ">")
(def-comparison-analyzer analyze-le-expression make-semantic-le "<=")
(def-comparison-analyzer analyze-ge-expression make-semantic-ge ">=")
(def-comparison-analyzer analyze-eq-expression make-semantic-eq "=")
(def-comparison-analyzer analyze-neq-expression make-semantic-neq "!=")


;; src/analysis/control.lisp
(defun analyze-if-expression-impl (expr env context location &key enforce-constant)
  "Analyzes (if c then [else]).  Endeavour 219: a literal NIL condition is FALSE (BUG 165 -- macros
   produce it); a float condition is refused (D-219-2 / BUG 164); a missing/NIL else of a bool THEN is
   a bool false, so CL's (and p q) = (if p q nil) over bools stays bool."
  (let* ((raw-cond-node (analyze-expression (if (null (second expr)) 'false (second expr))
                                            env context (append location '(1))))
         (cond-node (try-constant-fold raw-cond-node)))
    (%219-refuse-float-condition raw-cond-node "if" location)

    ;; DCE Optimization: If condition is a constant int/bool literal, analyze ONLY the live branch.
    ;; No runtime divergence — analyze the live branch without setting the divergent flag.
    (when (typep cond-node 'semantic-literal)
          (let ((val (semantic-literal-value cond-node)))
            ;; Treat 0 and NIL as false, everything else as true.
            (if (or (null val) (and (integerp val) (= val 0)))
                ;; Constant False -> Analyze Else only, skip Then.
                (if (fourth expr)
                    (return-from analyze-if-expression-impl (analyze-expression (fourth expr) env context (append location '(3))))
                    (return-from analyze-if-expression-impl (make-semantic-literal :value-type 'int :value 0 :source-location location))) ; Empty else -> Constant False
                ;; Constant True -> Analyze Then only, skip Else.
                (return-from analyze-if-expression-impl (analyze-expression (third expr) env context (append location '(2)))))))

    ;; If we are here, the condition is NOT a constant.
    (when enforce-constant
          (error "IF+ condition failed to evaluate at compile time: ~a" expr))

    ;; Calculate uniformity state of the condition
    (let ((cond-uniformity (calculate-uniformity-state cond-node env)))

      ;; Phase 1d: both branches will be analyzed → runtime divergence.  Bind
      ;; *in-divergent-conditional* to T for the branch analyses so that any
      ;; load-tile-at / store-tile-at inside either branch is rejected.
      ;;
      ;; Endeavor 138: ...but ONLY when the condition can actually diverge.  A
      ;; workgroup-UNIFORM condition takes every thread down the same branch, so an internal
      ;; sync-workgroup cannot deadlock and the tile op is safe.  We already compute
      ;; COND-UNIFORMITY and already trust it for *divergent-scope-depth* (right below); using
      ;; it here too is what makes this check's own advice ("use a non-divergent condition")
      ;; actually achievable — previously a uniform guard was rejected identically, which made
      ;; the guarded prefetch of a pipelined ring loop (`(when (< next-k n-k-steps) ...)`,
      ;; uniform in the K-loop counter) impossible to express.
      ;;
      ;; Endeavour 194: two levels.  A WARP-uniform condition takes whole warps down one branch:
      ;; barriers are refused inside (*in-divergent-conditional*), warp collectives are not
      ;; (*in-lane-divergent* stays clear).  Only a lane-divergent condition bumps the set! taint depth;
      ;; a warp-level scope taints through %194-current-level.
      (let* ((%194-lv (%194-level cond-uniformity))
             (*194-divergence-reason* (cl:cond ((eq %194-lv :uniform) *194-divergence-reason*)
                                               (*in-divergent-conditional* *194-divergence-reason*)
                                               ((eq %194-lv :warp-uniform) :warp-conditional)
                                               (t :conditional)))
             (*in-divergent-conditional* (or *in-divergent-conditional* (not (eq %194-lv :uniform))))
             (*in-lane-divergent* (or *in-lane-divergent* (eq %194-lv :divergent)))
             (*divergent-scope-depth* (if (eq %194-lv :divergent)
                                          (1+ *divergent-scope-depth*)
                                          *divergent-scope-depth*))
             (*194-loop-level* (%194-meet *194-loop-level* %194-lv))
             (then-node (analyze-expression (third expr) env context (append location '(2))))
             (else-node
               (cond
                 ((fourth expr)
                  (analyze-expression (fourth expr) env context (append location '(3))))
                 ;; BUG 092: a MISSING (or NIL) else is a false VALUE when THEN produces a scalar
                 ;; one -- CL semantics, where (if x y) means (if x y nil).  CL's AND expands to
                 ;; exactly (IF X Y), and the false path used to be left unstored.
                 ((%if-missing-else-is-false-p expr then-node)
                  (let ((false-type (if (%bool-type-p (get-single-value-type then-node)) 'bool 'int)))
                    (log:debug "BUG 092: missing/NIL else of a value IF analyzed as false (~a 0): ~s" false-type expr)
                    (make-semantic-literal :value-type false-type :value 0
                                           :source-location (append location '(3)))))
                 (t nil))))

      (multiple-value-bind (unified-type final-then final-else)
          (ensure-branch-compatibility then-node else-node location)

        (make-semantic-if :type unified-type
                          :condition-node cond-node
                          :then-node final-then
                          :else-node final-else
                          :source-location location))))))


;; src/analysis/control.lisp
(defun analyze-let-expression (expr env context location)
  "Endeavour 217 wrapper around the let analyzer: a binding whose init is a swizzled tile (or a ring-get
   of a swizzled ring) is swizzled too, for the body; rebinding a swizzled name to anything else hides it.
   Sequential, like the let."
  ;; Endeavour 219 (BUG 165): a binding initialized to a literal NIL is FALSE -- (let ((on nil)) ..) is
  ;; what a macro writes when a compile-time switch computed to NIL.  Only an init that is literally NIL;
  ;; a NIL elsewhere (e.g. the void branch of (if c nil x), CL's UNLESS) keeps its old meaning.
  (when (and (consp (cdr expr)) (listp (second expr))
             (some (lambda (b) (and (consp b) (= (length b) 2) (symbolp (first b)) (null (second b))))
                   (second expr)))
    (log:debug "219: let binding(s) initialized to NIL read as FALSE: ~s" (second expr))
    (setf expr (list* (first expr)
                      (mapcar (lambda (b)
                                (if (and (consp b) (= (length b) 2) (symbolp (first b)) (null (second b)))
                                    (list (first b) 'false)
                                    b))
                              (second expr))
                      (cddr expr))))
  (if (null *217-swizzled-names*)
      (analyze-let-expression-base expr env context location)
      (let ((names *217-swizzled-names*))
        (dolist (b (and (consp (cdr expr)) (listp (second expr)) (second expr)))
          (let ((name (if (consp b) (first b) b))
                (init (and (consp b) (second b))))
            (when (and name (symbolp name)
                       ;; a scratch binding's own decision was made by analyze-let-with-tile-explosion
                       (not (and (consp init)
                                 (or (%head-name-eq (first init) "MAKE-SCRATCH-MATRIX")
                                     (%head-name-eq (first init) "MAKE-SCRATCH-MATRIX-RING")))))
              (let ((src (%217-tile-ref-name init names)))
                (setf names (remove name names :key #'car))
                (when src
                  (log:debug "217 alias ~a -> ~a" name src)
                  (push (cons name (cdr (assoc src names))) names))))))
        (let ((*217-swizzled-names* names))
          (analyze-let-expression-base expr env context location)))))


;; src/analysis/core.lisp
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
                        (val (ignore-errors
                               (let ((v (with-input-from-string (in num-str)
                                          (read in nil nil))))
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







;;; ---------------------------------------------------------------------------------------------
;;; Endeavour 219: bool, true / false, not, to-bool.  New functions.
;;; ---------------------------------------------------------------------------------------------

;; src/types/registry.lisp
(defun %bool-type-p (type)
  "Endeavour 219: T when TYPE (after alias resolution) is the scalar type BOOL."
  (and type (symbolp type)
       (let ((r (resolve-type-alias type)))
         (and (symbolp r) (eq r 'bool)))))

;; src/types/hierarchy.lisp
(defun initialize-type-hierarchy ()
  "Initializes the type derivation graph.
   User-defined derived types will be added via def-derived-type.
   Built-in numeric types use the existing size-based promotion system -- except BOOL (endeavour 219,
   D-219-3): a bool widens to int / uint / long / ulong (C's rule) and nothing widens to bool, so an
   int passed to a bool parameter is a type error while a comparison passed to an int one is fine."
  (log:info "Initializing type derivation hierarchy")
  (clrhash *type-derivation-graph*)
  (setf (gethash 'bool *type-derivation-graph*)
        (make-type-node :type-name 'bool :original-type nil :base-type 'bool :subst-mode nil
                        :ancestors (list 'int 'uint 'long 'ulong) :descendants nil))
  (log:info "Type derivation graph initialized (bool -> int/uint/long/ulong; the rest by def-derived-type)"))

;; src/analysis/ops.lisp
(defun %219-refuse-float-condition (node what location)
  "Endeavour 219 (D-219-2, BUG 164): a float is not a condition.  Errors when NODE's type is a float
   category; WHAT names the form for the message (\"if\", \"not\", ...)."
  (let* ((ty (get-single-value-type node))
         (ct (and (symbolp ty) (gethash (resolve-type-alias ty) *crisp-types*))))
    (when (and ct (eq (crisp-type-category ct) :float))
      (log:debug "219: refusing float ~a as the condition of ~a" ty what)
      (error 'crisp-compiler-error
             :message (format nil "A ~(~a~) is not a condition (in ~a).  Crisp reads only a bool or an integer as true/false; write the comparison you mean, e.g. (> x 0.0) or (!= x 0.0)."
                              ty what)
             :source-location location))))

;; src/analysis/ops.lisp
(defun %219-truth-operand (expr env context location what)
  "Endeavour 219: analyzes the single operand of (WHAT x) -- not / to-bool -- as a truth value: a bool
   or an integer.  A literal NIL is false.  Returns (values node type)."
  (%require-arity expr 1 what location)
  (let* ((form (if (null (second expr)) 'false (second expr)))
         (node (analyze-expression form env context (append location '(1))))
         (ty (get-single-value-type node)))
    (%219-refuse-float-condition node what location)
    (let ((ct (and (symbolp ty) (gethash (resolve-type-alias ty) *crisp-types*))))
      (unless (and ct (member (crisp-type-category ct) '(:signed-int :unsigned-int)))
        (error 'crisp-type-error
               :message (format nil "~a takes a bool or an integer; got ~a." what ty)
               :source-location location)))
    (values node ty)))

;; src/analysis/ops.lisp
(defun analyze-not-expression (expr env context location)
  "Endeavour 219: (not x) -- x is a bool or an integer read as nonzero-is-true; the result is a bool.
   It IS (= x 0) (D-219-4), reusing the comparison's node, codegen and zero gradient."
  (multiple-value-bind (node ty) (%219-truth-operand expr env context location "not")
    (log:debug "219: (not ~s) of type ~a analyzed as (= x 0)" (second expr) ty)
    (make-semantic-eq :type 'bool :left-arg node
                      :right-arg (make-semantic-literal :value-type ty :value 0 :source-location location)
                      :source-location location)))

;; src/analysis/ops.lisp
(defun analyze-to-bool-expression (expr env context location)
  "Endeavour 219 (D-219-3): (to-bool x) -- the explicit int -> bool conversion, (!= x 0) typed bool.
   A float is refused like a float condition: write the comparison."
  (multiple-value-bind (node ty) (%219-truth-operand expr env context location "to-bool")
    (if (%bool-type-p ty)
        node
        (progn
          (log:debug "219: (to-bool ~s) of type ~a analyzed as (!= x 0)" (second expr) ty)
          (make-semantic-neq :type 'bool :left-arg node
                             :right-arg (make-semantic-literal :value-type ty :value 0 :source-location location)
                             :source-location location)))))

;; src/analysis/ops.lisp
(defun register-bool-analyzers ()
  "Endeavour 219: registers NOT (CL:NOT -- :crisp-language imports it from CL) and TO-BOOL.
   Called at the end of register-ops-analyzers."
  (setf (gethash 'not *expression-analyzers*) 'analyze-not-expression)
  (setf (gethash 'to-bool *expression-analyzers*) 'analyze-to-bool-expression)
  (log:debug "219: registered not / to-bool analyzers"))

;; src/analysis/ops.lisp -- FOLD: add (register-bool-analyzers) as the last form of register-ops-analyzers
;; instead of this wrapper.
(defvar *219-orig-register-ops-analyzers* (fdefinition 'register-ops-analyzers))
(defun register-ops-analyzers ()
  "Overlay wrapper (endeavour 219): the original registrations, then register-bool-analyzers."
  (funcall *219-orig-register-ops-analyzers*)
  (register-bool-analyzers))

;; src/analysis/core.lisp
;; Endeavour 219: the six comparisons report their node TYPE slot (now bool) instead of a hard-coded int.
(defun semantic-node-type (node)
  "Returns the Crisp type of a semantic node.
   Extended for 092-dotimes and 114 Phase B (semantic-nvvm-cp-async-*).
   Endeavour 197: semantic-store-pair, semantic-pair-ok-p.  Endeavour 199: semantic-wgmma-tma-store.
   Endeavour 200 (BUG 145): semantic-while (void).
   Endeavour 208: semantic-tcgen05-op."
  (etypecase node
    ;; Endeavour 200 (BUG 145): a while as the last form of a let body is asked for its type.
    (semantic-while (semantic-while-type node))
    ;; Endeavours 197 / 199: the packed-store and TMA-store nodes.
    (semantic-store-pair (semantic-store-pair-type node))
    (semantic-pair-ok-p (semantic-pair-ok-p-type node))
    (semantic-wgmma-tma-store (semantic-wgmma-tma-store-type node))
    (semantic-tcgen05-op (semantic-tcgen05-op-type node))
    (semantic-to-workgroup-uniform (semantic-to-workgroup-uniform-type node))
    (semantic-to-warp-uniform (semantic-to-warp-uniform-type node))
    (semantic-dotimes (semantic-dotimes-type node))
    (semantic-literal (semantic-literal-value-type node))
    (semantic-device-vec-literal (semantic-device-vec-literal-vec-type node))
    (semantic-var-read (semantic-var-read-type node))
    (semantic-add (semantic-add-type node))
    (semantic-sub (semantic-sub-type node))
    (semantic-mul (semantic-mul-type node))
    (semantic-div (semantic-div-type node))
    (semantic-sin (semantic-sin-type node))
    (semantic-cos (semantic-cos-type node))
    ;; Endeavor 128: transcendentals
    (semantic-exp   (semantic-exp-type node))
    (semantic-log   (semantic-log-type node))
    (semantic-log2  (semantic-log2-type node))
    (semantic-tan   (semantic-tan-type node))
    (semantic-asin  (semantic-asin-type node))
    (semantic-acos  (semantic-acos-type node))
    (semantic-atan  (semantic-atan-type node))
    (semantic-pow   (semantic-pow-type node))
    (semantic-atan2 (semantic-atan2-type node))
    ;; Endeavour 170: hardware math ops.  TYPE is the result type the analyzer computed
    ;; (a list of two for op-sincos-approx, which returns two values).
    (semantic-hw-op (semantic-hw-op-type node))
    (semantic-lt (semantic-lt-type node))
    (semantic-gt (semantic-gt-type node))
    (semantic-le (semantic-le-type node))
    (semantic-ge (semantic-ge-type node))
    (semantic-eq (semantic-eq-type node))
    (semantic-neq (semantic-neq-type node))
    (semantic-if (semantic-if-type node))
    (semantic-set! 'void)
    (semantic-aref (semantic-aref-type node))
    (semantic-value-cast (semantic-value-cast-type node))
    (semantic-let (semantic-let-type node))
    (semantic-bitcast (semantic-bitcast-type node))
    (semantic-fp-truncate-cast (semantic-fp-truncate-cast-type node))
    (semantic-truncate (semantic-truncate-type node))
    (semantic-values (semantic-values-type node))
    (semantic-coop-op (semantic-coop-op-type node))
    (semantic-explicit-return (semantic-explicit-return-type node))
    (semantic-call (semantic-call-type node))
    (semantic-funcall (semantic-funcall-type node))
    ;; Endeavor 122 (FFI) Pass 4: handle forms.
    (semantic-make-c-handle (semantic-make-c-handle-type node))
    (semantic-get-pointer (semantic-get-pointer-type node))
    (semantic-extract-value (semantic-extract-value-type node))
    (semantic-insert-value (semantic-insert-value-type node))
    (semantic-struct-construction (semantic-struct-construction-type node))
    (semantic-ct-array (semantic-ct-array-type node))
    (semantic-progn (semantic-progn-type node))
    (semantic-with-precision (semantic-with-precision-type node))
    (semantic-struct-member-update (semantic-struct-member-update-type node))
    (semantic-sizeof (semantic-sizeof-type node))
    (semantic-make-view (semantic-make-view-type node))
    (semantic-atomic-rmw (semantic-atomic-rmw-type node))
    (semantic-stride-view (semantic-stride-view-type node))
    (semantic-gpu-builtin (semantic-gpu-builtin-type node))
    (semantic-nvvm-cp-async-tile-copy (semantic-nvvm-cp-async-tile-copy-type node))
    (semantic-nvvm-tma-tile-copy      (semantic-nvvm-tma-tile-copy-type node))
    (semantic-nvvm-tma-wait           (semantic-nvvm-tma-wait-type node))
    (semantic-make-async-barrier      (semantic-make-async-barrier-type node))
    (semantic-signal                  (semantic-signal-type node))
    (semantic-nvvm-cp-async-wait      (semantic-nvvm-cp-async-wait-type node))
    (semantic-cp-async-copy-elem      (semantic-cp-async-copy-elem-type node))
    (semantic-cp-async-commit         (semantic-cp-async-commit-type node))
    (semantic-spirv-async-copy        (semantic-spirv-async-copy-type node))
    (semantic-spirv-group-wait        (semantic-spirv-group-wait-type node))
    (semantic-shuffle                 (semantic-shuffle-type node))
    (semantic-mma-accumulate          (semantic-mma-accumulate-type node))
    ;; Endeavour 175: atomic compare-and-swap.
    (semantic-atomic-cas              (semantic-atomic-cas-type node))
    ;; Endeavour 184: (return-from-loop).
    (semantic-return-from-loop        (semantic-return-from-loop-type node))))


;; src/types/validation.lisp
(defun expand-storage-handle-type-specifier (spec)
  "Expands storage handle type specs into canonical positional forms.
   Cell   → (cell  elem addr)              [3-tuple].
   Vector → (tensor elem 1 addr align ct)  [6-tuple, sugar for tensor N=1].
   Matrix → (tensor elem 2 addr align ct)  [6-tuple, sugar for tensor N=2].
   Tensor → (tensor elem N addr align ct)  [6-tuple].
   ct defaults to :last; :row-major/:col-major are matrix-only aliases for :last/:first."
  (log:info "EXPAND-STORAGE-HANDLE: ~s" spec)
  (cond
    ((null spec) nil)
    ((symbolp spec) spec)
    ((consp spec)
     (let ((base (first spec)))
       (if (and (symbolp base)
                (member (symbol-name base)
                        '("CELL" "VECTOR" "MATRIX" "TENSOR") :test #'string-equal))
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
                 ((string-equal (symbol-name base) "VECTOR")
                  (%expand-vector-type-specifier element-type rest-args spec))
                 ((string-equal (symbol-name base) "MATRIX")
                  (%expand-matrix-type-specifier element-type rest-args spec))
                 ((string-equal (symbol-name base) "TENSOR")
                  (%expand-tensor-type-specifier base element-type rest-args spec))
                 (t
                  (%expand-cell-type-specifier base element-type rest-args spec)))))
           spec)))))


;; src/analysis/control.lisp
(defun analyze-to-warp-uniform (expr env context location)
  "Analyzes (to-warp-uniform X), legal only as a let initializer.
   Endeavour 194 (F7): it BROADCASTS lane 0's X to its warp with a shuffle, so it is a warp collective:
   refused where lanes of a warp may have split, and recorded like one."
  (unless *to-uniform-allowed*
    (error 'crisp-compiler-error
      :message "to-warp-uniform may only be used as the initializer of a let binding, e.g. (let ((u (to-warp-uniform ...))) ...)."
      :source-location location))
  (unless (= (length expr) 2)
    (error 'crisp-compiler-error :message "to-warp-uniform expects 1 argument" :source-location location))
  (%shuffle-check-not-divergent "to-warp-uniform (it broadcasts with a shuffle)" location)
  (let* ((val-node (let ((*to-uniform-allowed* nil))
                     (analyze-expression (second expr) env context (append location '(1)))))
         (type (get-single-value-type val-node)))
    ;; Endeavour 219: a bool (a comparison, usually) is i32 0/1 -- broadcast it as the int it was before
    ;; 219, then cast the uniform result back to bool so the binding keeps its type.
    (when (%bool-type-p type)
      (log:debug "219: to-warp-uniform of a bool broadcasts it as int, result cast back to bool")
      (return-from analyze-to-warp-uniform
        (create-implicit-cast
         (make-semantic-to-warp-uniform :type 'int
                                        :value-node (create-implicit-cast val-node 'int location)
                                        :source-location location)
         'bool location)))
    (unless (member (resolve-type-alias type) *shuffle-value-types*)
      (error 'crisp-compiler-error
        :message (format nil "to-warp-uniform broadcasts with a shuffle, which moves ~{~(~a~)~^, ~} -- ~(~a~) is not one of them.  Convert the value to one of those types first."
                         *shuffle-value-types* type)
        :source-location location))
    (make-semantic-to-warp-uniform :type type :value-node val-node :source-location location)))


;; src/type-checker.lisp
(defun resolve-best-signature (op explicit-arg-types context)
  "Finds the best matching function signature for the given operator and argument types.
   Attempts template instantiation if no immediate match is found."
  (let ((signatures (gethash op *function-table*))
        (signature nil))

    (unless signatures
      (log:debug "DUMP KEYS: ~s" (loop for k being the hash-keys of *function-table*
                                         when (string-equal (symbol-name k) (symbol-name op))
                                       collect (format nil "~s (~a)" k (package-name (symbol-package k))))))

    ;; Prefer exact match over substitutable match
    ;; First, try to find exact match (all types equivalent)
    (setf signature (find-if (lambda (sig)
                               (let ((param-types (mapcar #'parameter-def-type (function-signature-parameters sig))))
                                 (and (= (length explicit-arg-types) (length param-types))
                                      (every #'types-equivalent-p explicit-arg-types param-types))))
                        signatures))

    ;; If no exact match, find compatible match (including substitutability)
    (unless signature
      (setf signature (find-if (lambda (sig)
                                 (types-list-compatible-p explicit-arg-types
                                                          (mapcar #'parameter-def-type (function-signature-parameters sig))))
                          signatures)))

    (unless signature
      (log:debug "NO SIGNATURE FOUND IMMEDIATELY. TRYING INSTANTIATION.")

      ;; 1. Try Lazy Instantiation for &optional / &key
      (let ((generic-def (gethash op *generic-functions*)))
        (when generic-def
          (log:info "Found generic function ~a, attempting lazy instantiation..." op)
          (let ((new-sig (instantiate-generic-function generic-def explicit-arg-types context nil ; location unavailable here
                                                          )))
            (when new-sig
              (setf signature new-sig)))))

      ;; 2. Try Template Instantiator (C++ Style)
      (when (and (not signature) *template-instantiator-fn*)
        (loop repeat 3 until signature do
                (if (funcall *template-instantiator-fn* op explicit-arg-types
                      (lambda (form location)
                        (compile-toplevel-form form location *current-module* *current-builder* *current-di-builder* *current-di-compile-unit* *current-location-map*)))
                    (progn
                     (setf signatures (gethash op *function-table*))
                     (setf signature (find-if (lambda (sig)
                                                (types-list-compatible-p explicit-arg-types (mapcar #'parameter-def-type (function-signature-parameters sig))))
                                         signatures)))
                    (cl:return)))))

    (unless signature
      (error "No matching function overload found for '~a' with argument types ~a.~@[  ~a~]"
             op explicit-arg-types (%219-bool-param-hint op explicit-arg-types)))

    signature))

;; src/type-checker.lisp
(defun %219-bool-param-hint (op arg-types)
  "Endeavour 219 (D-219-3): when an overload of OP fails ONLY because an integer argument meets a bool
   parameter, the sentence explaining it (int -> bool is never implicit).  NIL otherwise."
  (dolist (sig (gethash op *function-table*))
    (let ((param-types (mapcar #'parameter-def-type (function-signature-parameters sig))))
      (when (= (length param-types) (length arg-types))
        (let ((bad (loop for a in arg-types for p in param-types for i from 1
                         unless (types-compatible-p a p)
                           collect (list i a p))))
          (when (and bad
                     (every (lambda (b)
                              (destructuring-bind (i a p) b
                                (declare (ignore i))
                                (and (%bool-type-p p)
                                     (let ((ct (and (symbolp a) (gethash (resolve-type-alias a) *crisp-types*))))
                                       (and ct (member (crisp-type-category ct) '(:signed-int :unsigned-int)))))))
                            bad))
            (log:debug "219: overload miss for ~a is int -> bool only: ~s" op bad)
            (cl:return
              (format nil "~{~a~^ ~}"
                      (mapcar (lambda (b)
                                (destructuring-bind (i a p) b
                                  (declare (ignore p))
                                  (format nil "Argument ~d of ~(~a~) expects a bool; a value of type ~(~a~) does not convert implicitly -- pass (to-bool x) or a comparison."
                                          i op a)))
                              bad)))))))))

;; src/codegen.lisp
(defun initialize-function-parameters (builder func param-nodes module var-env
                                       &optional is-entry-point)
  "Allocates stack space and stores function parameters.
   When IS-ENTRY-POINT is non-NIL and *TARGET-BACKEND* is :PTX, restores
   any param components that the kernel-entry demoter swapped from
   shared/local pointer to i64 (see header comment in this overlay)."
    (let ((llvm-param-index 0))
      (loop for param-node in param-nodes
            for param-name = (semantic-param-name param-node)
            for type-spec = (semantic-param-type param-node)
            do
            (let* ((expanded-types (get-expanded-types type-spec module))
                   (num-expanded (length expanded-types))
                   (raw-components
                    (loop for i from 0 below num-expanded
                          for p = (llvm-get-param func (+ llvm-param-index i))
                          do (log:debug "llvm-get-param ~a -> ~a" (+ llvm-param-index i) p)
                          collect p))
                   (components
                    (%ptx-entry-restore-shared-ptrs-for-implode
                     builder raw-components type-spec module is-entry-point))
                   (imploded-val (implode-value builder components type-spec module))
                   (alloca (llvm-build-alloca builder (crisp-type-to-llvm-type type-spec module) (string-downcase param-name))))
              (log:info "imploded-val: ~a, alloca: ~a" imploded-val alloca)
              (unless imploded-val (error "imploded-val is NIL for type ~a" type-spec))
              (unless alloca (error "alloca is NIL for type ~a" type-spec))
              ;; Endeavour 219 (D-219-5): a bool KERNEL argument arrives as a 4-byte int the caller may
              ;; have set to any nonzero value (the launchers pass 42).  Normalize it to 0/1 here, once,
              ;; so inside Crisp a bool is always exactly 0 or 1.  Device functions need no such step:
              ;; their bool arguments come from Crisp code, which only makes 0/1.
              (when (and is-entry-point (%bool-type-p type-spec))
                (log:info "219: kernel bool parameter ~a normalized to 0/1 at entry" param-name)
                (setf imploded-val
                      (llvm-build-zext builder
                                       (llvm-build-icmp builder +llvm-int-ne+ imploded-val
                                                        (llvm-const-int (llvm-type-of imploded-val) 0 nil)
                                                        "bool_arg_nz")
                                       (llvm-type-of imploded-val) "bool_arg")))
              (llvm-build-store builder imploded-val alloca)
              (setf (gethash param-name var-env) alloca)
              (incf llvm-param-index num-expanded)))))


;; src/analysis/core.lisp
(defun %pre-register-differentiable-fns (forms &optional record-info)
  "When *differentiate-p* is T, walk FORMS for def-function forms and
pre-register them in *differentiable-functions* (and *differentiable-hof-store*
for HOF functions). Handles top-level def-function, progn, and with-template-type.
Guards parse-function-declarations against unknown-type errors from brand types
that are not yet registered at pre-registration time.

101 widening: records / structs / derived-from-record-or-struct contribute
their runtime-field count to the differentiable-param count, and a function
with any tensor or cell parameter is differentiable (handle-grad pathway).

RECORD-INFO is an alist of (NAME-STR . FIELD-COUNT) built by
%scan-forms-for-record-info at top-level call.  Recursive calls reuse it."
  (let ((record-info (or record-info (%scan-forms-for-record-info forms))))
    (when *differentiate-p*
      (dolist (form forms)
        (cond
          ;; Top-level def-function: existing HOF-aware logic, widened gate.
          ((and (consp form) (eq (car form) 'def-function))
           (let* ((name (second form))
                  (params (third form))
                  (body-and-loc (cdddr form)))
             (multiple-value-bind (declare-forms declarations fn-body)
                 (%extract-fn-body-and-declarations body-and-loc)
               (declare (ignore declare-forms))
               (let ((is-system (member '(crisp-system-generated) declarations :test #'equal)))
                 ;; BUG 097 (stopgap): an &optional / &key function is NOT differentiable yet -- its variants
                 ;; are instantiated lazily and no _GRAD companion is generated for them, so registering it
                 ;; made the backward pass call <name>_GRAD, which does not exist.  Unregistered, a call in an
                 ;; inactive context is a constant, and one that needs a gradient fails loudly as "not
                 ;; differentiable".  The real fix -- a lazily instantiated _GRAD per variant -- is BUG 097.
                 (when (%lambda-list-generic-p params)
                   (log:info "BUG 097: ~a has &optional/&key parameters -- not registered as differentiable" name))
                 (unless (or is-system (%fn-name-is-grad-p name) (%lambda-list-generic-p params))
                   (handler-case
                       (multiple-value-bind (env return-types)
                           (parse-function-declarations params declarations)
                         (let* ((float-param-entries
                                 (loop for pd in env
                                       when (and (not (string-equal (symbol-name (parameter-def-name pd)) "&OUT"))
                                                 (%crisp-float-type-p (parameter-def-type pd)))
                                       collect pd))
                                ;; A2: active int scalar params (reach the return
                                ;; differentiably). Structural ints stay inactive.
                                (active-set (%active-scalar-param-set
                                             (mapcar #'parameter-def-name env) fn-body))
                                ;; 101: widened — counts record/struct field
                                ;; contributions and float scalars; handle types
                                ;; (tensors, cells) contribute 0 here and flow
                                ;; grad via the &out grad-handle pathway instead.
                                ;; A2: plus ACTIVE integer scalar params.
                                (n-diff-params
                                 (loop for pd in env
                                       when (not (string-equal (symbol-name (parameter-def-name pd)) "&OUT"))
                                       sum (%count-active-contributions
                                            (parameter-def-type pd) (parameter-def-name pd)
                                            active-set record-info)))
                                (n-return (length (remove nil return-types)))
                                (fn-param-entries
                                 (loop for pd in env
                                       for i from 0
                                       when (and (not (string-equal (symbol-name (parameter-def-name pd)) "&OUT"))
                                                 (%crisp-function-type-p (parameter-def-type pd)))
                                       collect (cons i pd)))
                                (is-hof (consp fn-param-entries)))
                           ;; Gate: register if any scalar-delta contribution
                           ;; OR any handle (tensor/cell) param.
                           ;; Endeavour 219: a function with NO differentiable params (all-inactive
                           ;; ints / bools, e.g. (def-function pick (b) #'(bool => int) (if b 10 20)))
                           ;; is pre-registered INERT -- the decision %generate-backward-function-ast
                           ;; makes for it in the compile pass, made here because a kernel's backward
                           ;; walk (macroexpanded in the signatures pass) meets the call first and used
                           ;; to error "Function PICK is not differentiable".
                           ;; ONLY when every parameter is an integer scalar (bool included): a function
                           ;; taking a tensor / tile / struct may still be differentiated by INLINING its
                           ;; body (BUG 038, 137/04's `stage`), which an inert mark would pre-empt.
                           (unless (or (> n-diff-params 0)
                                       (%has-tensor-diff-param-p env)
                                       is-hof
                                       (notevery (lambda (pd)
                                                   (or (string-equal (symbol-name (parameter-def-name pd)) "&OUT")
                                                       (%crisp-integer-scalar-type-p (parameter-def-type pd))))
                                                 env))
                             (log:info "AUTODIFF: Pre-registering ~a as gradient-inert (no differentiable params)" name)
                             (setf (gethash name *inert-functions*) t))
                           (when (or (> n-diff-params 0)
                                     (%has-tensor-diff-param-p env))
                             (if is-hof
                                 ;; HOF path unchanged — open Q4 deferred.
                                 (let* ((fn-param-idx (car (car fn-param-entries)))
                                        (fn-param-sym (parameter-def-name (cdr (car fn-param-entries))))
                                        (float-param-syms (mapcar #'parameter-def-name float-param-entries))
                                        (clean-body  (loop for f in fn-body
                                                           unless (and (atom f) (not (symbolp f)))
                                                           collect f))
                                        (param-syms (loop for pd in env collect (parameter-def-name pd))))
                                   (%register-hof-entry name "definition" param-syms fn-param-idx fn-param-sym float-param-syms clean-body (length float-param-entries) n-return))
                                 (%register-standard-differentiable-entry name "definition" n-diff-params n-return)))))
                     (error (e)
                       (log:debug "AUTODIFF: Skipping pre-registration of ~a -- type parse error: ~a" name e))))))))

          ;; progn: recurse, passing record-info through
          ((and (consp form) (eq (car form) 'progn))
           (%pre-register-differentiable-fns (rest form) record-info))

          ;; with-template-type: walk body for def-functions using funcall scanning.
          ;; Cannot use parse-function-declarations here -- types contain T placeholder.
          ;; HOF branch: funcall detected -> register in *differentiable-hof-store*.
          ;; Non-HOF branch: register optimistically; concrete instantiation will update
          ;;   the entry with accurate counts before the backward walk runs.
          ((and (consp form) (eq (car form) 'with-template-type))
           (dolist (bform (cddr form))
             (when (and (consp bform) (eq (car bform) 'def-function))
               (let* ((name   (second bform))
                      (params (third bform))
                      (body-and-loc (cdddr bform)))
                 (multiple-value-bind (declare-forms declarations fn-body)
                     (%extract-fn-body-and-declarations body-and-loc)
                   (declare (ignore declare-forms declarations))
                   (multiple-value-bind (fn-param-idx fn-param-sym float-param-syms)
                       (%detect-hof-param-via-funcall params fn-body)
                     (cond
                       ((and fn-param-idx (not (gethash name *differentiable-functions*)))
                        (%register-hof-entry name "template via with-template-type" params fn-param-idx fn-param-sym float-param-syms fn-body (1- (length params)) 1))
                       ((not (gethash name *differentiable-functions*))
                        (let ((n-params (count-if (lambda (p) (not (string-equal (symbol-name p) "&OUT"))) params)))
                          (%register-standard-differentiable-entry name "template via with-template-type" n-params 1 :optimistic-p t)))))))))))))))


;; src/autodiff.lisp -- FOLD: add "NOT" and "!=" to the comparison list in %handle-single-value-backward
;; ('("<" ">" "<=" ">=" "=" "/=") -> zero gradient) instead of this wrapper.  "!=" is Crisp's not-equal;
;; the list only had CL's "/=", so (!= a b) under --differentiate was "Function != is not differentiable".
(defvar *219-orig-handle-single-value-backward* (fdefinition '%handle-single-value-backward))
(defun %handle-single-value-backward (v expr &rest args)
  "Overlay wrapper (endeavour 219, D-219-4): (not x) is (= x 0) -- piecewise constant, so like the
   comparisons it contributes NO gradient to x.  Everything else goes to the original walk."
  (if (and (consp expr) (symbolp (car expr)) (member (symbol-name (car expr)) '("NOT" "!=") :test #'string=))
      (progn (log:debug "219: (~a ..) bound to ~a is gradient-inert" (car expr) v) nil)
      (apply *219-orig-handle-single-value-backward* v expr args)))

;; src/autodiff.lisp -- FOLD: add "NOT" and "!=" to the comparison list in %active-scalar-vars
;; ('("<" ">" "<=" ">=" "=" "/=") -> nil) instead of this wrapper.
(defvar *219-orig-active-scalar-vars* (fdefinition '%active-scalar-vars))
(defun %active-scalar-vars (expr env)
  "Overlay wrapper (endeavour 219, D-219-4): (not x) propagates no activity, like a comparison.
   Everything else goes to the original analysis."
  (if (and (consp expr) (symbolp (car expr)) (member (symbol-name (car expr)) '("NOT" "!=") :test #'string=))
      nil
      (funcall *219-orig-active-scalar-vars* expr env)))

;; src/anf-transform.lisp
;; Endeavour 219: also strip (declare (type x T)) from let bodies.  The forward let analyzer ignores a
;; let-level type declare (the binding takes its init's type), so dropping it before ANF changes nothing;
;; kept, ANF hoisted it into the binding list and the backward kernel died on "Unsupported form DECLARE".
(defun %strip-ctx-declares (expr)
  "Recursively strip (declare (grid-level)), (declare (workgroup-level)) and (endeavour 219) (declare (type ..))
from let/progn bodies before ANF transform."
  (if (not (consp expr))
      expr
      (let ((op (car expr)))
        (cond
         ((and (symbolp op) (string-equal (symbol-name op) "LET"))
          (let* ((bindings (cadr expr))
                 (body (cddr expr))
                 (stripped (remove-if
                              (lambda (f)
                                (and (consp f)
                                     (symbolp (car f))
                                     (string-equal (symbol-name (car f)) "DECLARE")
                                     (consp (cdr f))
                                     (consp (cadr f))
                                     (symbolp (caadr f))
                                     (member (symbol-name (caadr f))
                                             '("GRID-LEVEL" "WORKGROUP-LEVEL" "TYPE")
                                             :test #'string=)))
                              body)))
            `(let ,bindings ,@(mapcar #'%strip-ctx-declares stripped))))
         ((and (symbolp op) (string-equal (symbol-name op) "PROGN"))
          `(progn ,@(mapcar #'%strip-ctx-declares (cdr expr))))
         (t expr)))))

;; src/analysis/structs.lisp
(defun analyze-struct-construction (expr env context location)
  "Analyzes a (%construct-struct type-name arg1 arg2 ...) form.
   Supports implicit promotion of base-type values to branded member types
   in struct constructors (the birthplace of branded values).
   Uses get-single-value-type to normalize function-call return type lists
   (e.g. ((STORAGE GLOBAL)) -> (STORAGE GLOBAL)) before type comparison."
  (let* ((type-name (second expr))
         (raw-args (cddr expr))
         ;; ADV-018: a trailing :%ct-props :k v ... is not runtime arguments; it makes the
         ;; constructed value's type the complete (NAME :k v ...).
         (ct-tail (nth-value 1 (%split-ct-props-args raw-args)))
         (args (values (%split-ct-props-args raw-args)))
         (result-type (if ct-tail (cons type-name ct-tail) type-name))
         (struct-def (lookup-struct-definition type-name)))
    (log:debug "analyze-struct-construction ~a: ct-tail ~s -> result type ~s" type-name ct-tail result-type)
    (unless struct-def
      (error 'crisp-unknown-type-error :type-name type-name :source-location location))

    ;; Validate argument count against original members (excluding compile-time properties)
    (let* ((all-members (crisp-struct-definition-members struct-def))
           (members (remove-if (lambda (m) (and (consp m) (eq (third m) :c-t))) all-members)))
      (unless (= (length args) (length members))
        (error "Struct constructor for ~a expects ~a arguments, got ~a."
          type-name (length members) (length args)))

      ;; Analyze arguments
      (let ((arg-nodes
             (loop for arg in args
                   for member in members
                   for i from 0
                   collect (let ((node (analyze-expression arg env context (append location (list (+ 2 i)))))
                                 (expected-type (second member)))
                             ;; get-single-value-type unwraps ((STORAGE GLOBAL)) -> (STORAGE GLOBAL)
                             ;; for function-call nodes whose semantic-call-type is a return-types list
                             (let ((arg-type (get-single-value-type node)))
                               (log:debug "STRUCT-CTOR ~a member ~a: arg-type=~a expected=~a"
                                          type-name (first member) arg-type expected-type)
                               ;; Endeavour 219: a bool (e.g. a comparison, which was an int before 219)
                               ;; widens into an int / uint / long / ulong member -- cast it, as the
                               ;; derivation graph allows.  Every other mismatch stays exactly as strict.
                               (when (and (not (type-equal-p arg-type expected-type))
                                          (%bool-type-p arg-type)
                                          (symbolp expected-type)
                                          (types-assignable-p arg-type expected-type))
                                 (log:debug "219: STRUCT-CTOR ~a member ~a: bool widened to ~a"
                                            type-name (first member) expected-type)
                                 (setf node (make-semantic-value-cast
                                             :type expected-type :arg node
                                             :source-location (append location (list (+ 2 i))))
                                       arg-type expected-type))
                               ;; Type check with branded type promotion
                               (unless (type-equal-p arg-type expected-type)
                                 (let ((brand-def (is-brand-type-p expected-type)))
                                   (if brand-def
                                       ;; Branded member: check numeric compatibility with base type
                                       (let* ((base-type (brand-definition-base-type brand-def))
                                                 (arg-cat (numeric-type-category arg-type))
                                                 (base-cat (numeric-type-category base-type)))
                                         (if (and arg-cat base-cat)
                                             ;; Compatible numeric types - wrap in a value cast to the base type
                                             (progn
                                              (log:debug "Constructor promotion: ~a -> ~a (base ~a) for member ~a"
                                                         arg-type expected-type base-type (first member))
                                              (setf node (make-semantic-value-cast
                                                          :type base-type
                                                          :arg node
                                                          :source-location (append location (list (+ 2 i))))))
                                             ;; Not numeric-compatible
                                             (error 'crisp-type-error
                                               :expected expected-type
                                               :inferred arg-type
                                               :source-location location)))
                                       ;; Not a branded member -> real type error
                                       (error 'crisp-type-error
                                         :expected expected-type
                                         :inferred arg-type
                                         :source-location location))))
                               node)))))

        (make-semantic-struct-construction
         :type result-type
         :args arg-nodes
         :source-location location)))))


;; src/analysis/core.lisp -- FOLD: in analyze-expression's symbol branch, just before it signals
;; crisp-unknown-variable, signal this T message instead when (string= (symbol-name expr) "T").
(defvar *219-orig-analyze-expression* (fdefinition 'analyze-expression))
(defun analyze-expression (expr env context location)
  "Overlay wrapper (endeavour 219, BUG 165 plan): a bare T that names no variable is refused with a
   message pointing to `true` -- in Crisp T is the template type name.  A variable named T (194/07 binds
   one) is an ordinary variable.  Everything else goes to the original analyzer."
  (if (and (symbolp expr) expr (string= (symbol-name expr) "T")
           (not (find-variable-in-env expr env)))
      (error 'crisp-compiler-error
             :message "T is the template type name, not a value.  Write `true` for the bool literal (and `else` for a cond catch-all)."
             :source-location location)
      (funcall *219-orig-analyze-expression* expr env context location)))

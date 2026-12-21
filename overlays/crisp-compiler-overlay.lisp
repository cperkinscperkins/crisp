;;;; HOT-PATCH OVERLAY for CRISP.COMPILER
;;;;
;;;; INSTRUCTIONS:
;;;; 1. APPEND new/fixed function definitions to the end of this file.
;;;; 2. Add a comment naming the original file (e.g. ;; src/compiler.lisp).
;;;; 3. Do not modify the original file in src/ until cleanup time.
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

;;;; ----------------------------------------------------------------------
;;;; BUG 212 (endeavour 226): a scalar set! in a loop / conditional / nested scope, read after it.
;;;; ----------------------------------------------------------------------

;; src/autodiff.lisp
(defvar *bug212-replay-vars* nil
  "BUG 212.  The version symbols %bug212-version-scalar-writes minted for a variable that a COMPOUND
   statement (a loop or a conditional) set!s and a later statement reads.  Each was bound to the
   variable's value just before that statement, so the backward must RE-RUN the statement (sliced to
   its scalar computation) right after the binding for the version to hold its post-statement value
   -- see %bug212-scope-statement-replay (nested scopes) and %bug212-plan-top-level-statement-replay (the
   kernel's top-level sequence).  Reset by %bug212-version-scalar-writes for each backward kernel.")

;; src/autodiff.lisp
(defvar *bug212-version-counter* 0
  "BUG 212.  Counter for the NAME%Rn version symbols %bug212-version-scalar-writes mints; reset per
   backward kernel so the generated names are deterministic.")

;; src/autodiff.lisp
(defun %bug212-name= (sym name)
  "BUG 212.  T when SYM is a symbol whose name is NAME (the AD walk sees :crisp-language symbols)."
  (and sym (symbolp sym) (string-equal (symbol-name sym) name)))

;; src/autodiff.lisp
(defun %bug212-car-safe (x)
  "BUG 212.  (car X) when X is a cons, else NIL."
  (and (consp x) (car x)))

;; src/autodiff.lisp
(defun %bug212-head (form)
  "BUG 212.  The upper-case operator name of FORM, or NIL when FORM is not a call on a symbol."
  (and (consp form) (car form) (symbolp (car form)) (string-upcase (symbol-name (car form)))))

;; src/autodiff.lisp
(defun %bug212-conditional-head-p (form)
  "BUG 212.  T when FORM is a conditional statement: if / when / unless / cond, with or without +."
  (member (%bug212-head form) '("IF" "IF+" "WHEN" "WHEN+" "UNLESS" "UNLESS+" "COND" "COND+")
          :test #'string=))

;; src/autodiff.lisp
(defun %bug212-compound-p (form)
  "BUG 212.  T when FORM is a statement that holds other statements: a counted loop, a
   conditional, a progn or a let."
  (or (and (consp form) (%dotimes-family-head-p (car form)))
      (%bug212-conditional-head-p form)
      (member (%bug212-head form) '("PROGN" "LET") :test #'string=)))

;; src/autodiff.lisp
(defun %bug212-mentions-p (form sym)
  "BUG 212.  T when SYM occurs anywhere in FORM (a cheap over-approximation of 'reads SYM')."
  (cond ((eq form sym) t)
        ((consp form) (or (%bug212-mentions-p (car form) sym) (%bug212-mentions-p (cdr form) sym)))
        (t nil)))

;; src/autodiff.lisp
(defun %bug212-bound-within (form)
  "BUG 212.  The symbols FORM binds anywhere inside it: let binding names and counted-loop
   variables.  A set! of one of these is local to FORM."
  (let ((acc nil))
    (labels ((walk (f)
               (when (consp f)
                 (cond
                   ((string= (or (%bug212-head f) "") "LET")
                    (dolist (b (second f))
                      (cond ((and (consp b) (symbolp (car b))) (pushnew (car b) acc))
                            ((and b (symbolp b)) (pushnew b acc))))
                    (mapc #'walk (cddr f)))
                   ((%dotimes-family-head-p (car f))
                    (when (and (consp (second f)) (symbolp (car (second f))))
                      (pushnew (car (second f)) acc))
                    (mapc #'walk (cddr f)))
                   (t (loop for sub = f then (cdr sub) while (consp sub) do (walk (car sub))))))))
      (walk form))
    acc))

;; src/autodiff.lisp
(defun %bug212-set-targets (form)
  "BUG 212.  The symbols FORM assigns with a bare (set! SYM v), at any depth."
  (let ((acc nil))
    (labels ((walk (f)
               (when (consp f)
                 (when (and (%bug212-name= (car f) "SET!") (symbolp (second f)) (second f)
                            (not (keywordp (second f))))
                   (pushnew (second f) acc))
                 (loop for sub = f then (cdr sub) while (consp sub) do (walk (car sub))))))
      (walk form))
    acc))

;; src/autodiff.lisp
(defun %bug212-subst (form alist)
  "BUG 212.  FORM with each variable in ALIST ((OLD . NEW) ...) replaced, respecting scope: a let
   binding (sequential -- Crisp's let is) or a counted-loop variable that rebinds OLD hides it from
   the rest of the bindings and the body.  Operator heads are never replaced."
  (cond
    ((null alist) form)
    ((symbolp form) (let ((e (assoc form alist))) (if e (cdr e) form)))
    ((atom form) form)
    ((string= (or (%bug212-head form) "") "LET")
     (let ((al alist) (new-bindings nil))
       (dolist (b (second form))
         (cond ((and (consp b) (symbolp (car b)))
                (push (cons (car b) (mapcar (lambda (x) (%bug212-subst x al)) (cdr b))) new-bindings)
                (setf al (remove (car b) al :key #'car)))
               (t (push b new-bindings))))
       (list* (car form) (nreverse new-bindings)
              (mapcar (lambda (x) (%bug212-subst x al)) (cddr form)))))
    ((and (%dotimes-family-head-p (car form)) (consp (second form)))
     (let* ((binding (second form))
            (var (car binding))
            (al (remove var alist :key #'car)))
       (list* (car form)
              (cons var (mapcar (lambda (x) (%bug212-subst x alist)) (cdr binding)))
              (mapcar (lambda (x) (%bug212-subst x al)) (cddr form)))))
    ((and (symbolp (car form)) (car form))
     (cons (car form) (mapcar (lambda (x) (%bug212-subst x alist)) (cdr form))))
    (t (mapcar (lambda (x) (%bug212-subst x alist)) form))))

;; src/autodiff.lisp
(defun %bug212-fresh-version (var)
  "BUG 212.  A fresh version symbol VAR%Rn, interned beside VAR."
  (intern (format nil "~a%R~d" (symbol-name var) (incf *bug212-version-counter*))
          (or (symbol-package var) (find-package :crisp-language))))

;; src/autodiff.lisp
(defun %bug212-versionable-p (var env)
  "BUG 212.  T when VAR is a scalar local this pass may version: let-bound (in ENV, an alist
   VAR -> INIT), and not a tile, scratch object or other MAKE-... allocation, nor a loop variable."
  (let ((e (assoc var env)))
    (and e
         (not (eq (cdr e) :loop))
         (let ((h (%bug212-head (cdr e))))
           (not (and h (>= (length h) 5) (string= (subseq h 0 5) "MAKE-")))))))

;; src/autodiff.lisp
(defun %bug212-interior (form top env)
  "BUG 212.  FORM with every statement sequence INSIDE it versioned (%bug212-seq).  TOP is true while
   FORM is still in the kernel's top-level sequence (which flatten-anf-body flattens and BUG 100
   versions): a let's body stays top-level, a loop's or conditional's body does not."
  (let ((h (or (%bug212-head form) "")))
    (cond
      ((string= h "LET")
       (let ((env2 env) (owned nil))
         (dolist (b (second form))
           (when (and (consp b) (symbolp (car b)))
             (push (car b) owned)
             (push (cons (car b) (second b)) env2)))
         (list* (car form) (second form) (%bug212-seq (cddr form) top owned env2))))
      ((and (%dotimes-family-head-p (car form)) (consp (second form)))
       (let ((var (car (second form))))
         (list* (car form) (second form)
                (%bug212-seq (cddr form) nil (list var) (acons var :loop env)))))
      ((member h '("WHEN" "WHEN+" "UNLESS" "UNLESS+") :test #'string=)
       (list* (car form) (second form) (%bug212-seq (cddr form) nil nil env)))
      ((member h '("IF" "IF+") :test #'string=)
       (flet ((branch (b)
                (if (null b)
                    b
                    (let ((s (%bug212-seq (list b) nil nil env)))
                      (if (cdr s) (cons (intern "PROGN" (symbol-package (car form))) s) (car s))))))
         (list* (car form) (second form) (branch (third form))
                (when (cdddr form) (list (branch (fourth form)))))))
      ((member h '("COND" "COND+") :test #'string=)
       (cons (car form)
             (mapcar (lambda (clause)
                       (if (consp clause)
                           (cons (car clause) (%bug212-seq (cdr clause) nil nil env))
                           clause))
                     (cdr form))))
      ((string= h "PROGN")
       (cons (car form) (%bug212-seq (cdr form) top nil env)))
      (t form))))

;; src/autodiff.lisp
(defun %bug212-seq (stmts top owned env)
  "BUG 212.  Versions the scalar writes of the statement sequence STMTS that BUG 100 cannot reach.
   A statement that set!s a let-bound scalar V which a LATER statement of STMTS reads becomes
       (set! V e) ; rest           ->  (let ((V%Rn e))  rest[V -> V%Rn]  [(set! V V%Rn)])
       S ; rest   (S compound)     ->  (let ((V%Rn V))  S[V -> V%Rn]  rest[V -> V%Rn]  [(set! V V%Rn)])
   The first is straight-line versioning -- BUG 100's rule, which BUG 100 applies only to the
   kernel's top level (TOP true here: left to it).  The second gives the backward a binding to
   re-run S after: V%Rn is pushed on *bug212-replay-vars*, and the replay hooks re-run S, sliced to
   its scalar computation, right after the binding -- so a reader after S sees S's result, and a
   reader before S still sees V.  The write-back (set! V V%Rn) is emitted when V is not bound by
   the scope that owns STMTS (OWNED): the value must still reach the enclosing scope, or the next
   iteration of an enclosing loop.  ENV is an alist VAR -> INIT of the let-bound variables in scope."
  (let ((out nil))
    (loop for (stmt . rest) on stmts
          do (let* ((s (%bug212-interior stmt top env))
                    (straight (and (not top) (%bug212-name= (%bug212-car-safe s) "SET!")
                                   (symbolp (second s)) (second s)
                                   (%bug212-versionable-p (second s) env)
                                   (%bug212-mentions-p rest (second s))))
                    (compound (and (not straight)
                                   (%bug212-compound-p s)
                                   (not (and top (string= (%bug212-head s) "LET")))
                                   (let ((local (%bug212-bound-within s)))
                                     (loop for v in (%bug212-set-targets s)
                                           when (and (not (member v local))
                                                     (%bug212-versionable-p v env)
                                                     (%bug212-mentions-p rest v))
                                             collect v)))))
               (cond
                 (straight
                  (let* ((v (second s))
                         (nv (%bug212-fresh-version v))
                         (rest2 (%bug212-seq (%bug212-subst rest (list (cons v nv))) top
                                          (if (eq owned :all) :all (cons nv owned))
                                          (acons nv (third s) env))))
                    (log:debug "212: versioning the straight-line write of ~a as ~a" v nv)
                    (push `(,(intern "LET" (symbol-package (car s))) ((,nv ,(third s)))
                            ,@rest2
                            ,@(unless (or (eq owned :all) (member v owned))
                                `((,(car s) ,v ,nv))))
                          out)
                    (cl:return)))
                 (compound
                  (let* ((pairs (mapcar (lambda (v) (cons v (%bug212-fresh-version v))) compound))
                         (s2 (%bug212-subst s pairs))
                         (env2 (append (mapcar (lambda (p) (cons (cdr p) (car p))) pairs) env))
                         (rest2 (%bug212-seq (%bug212-subst rest pairs) top
                                          (if (eq owned :all) :all (append (mapcar #'cdr pairs) owned))
                                          env2))
                         (set-sym (find-symbol "SET!" (or (symbol-package (car s)) :crisp-language)))
                         (backs (loop for (v . nv) in pairs
                                      unless (or (eq owned :all) (member v owned))
                                        collect `(,(or set-sym (intern "SET!" :crisp-language)) ,v ,nv))))
                    (dolist (p pairs) (push (cdr p) *bug212-replay-vars*))
                    (log:debug "212: ~a set!s ~a, read after it: versioned as ~a, replayed after the binding"
                               (%bug212-head s) compound (mapcar #'cdr pairs))
                    (push `(,(intern "LET" (or (symbol-package (car s)) :crisp-language))
                            ,(mapcar (lambda (p) (list (cdr p) (car p))) pairs)
                            ,s2 ,@rest2 ,@backs)
                          out)
                    (cl:return)))
                 (t (push s out)))))
    (nreverse out)))

;; src/autodiff.lisp
(defun %bug212-version-scalar-writes (body)
  "BUG 212.  The AD path's pre-ANF pass: versions every scalar set! that BUG 100's top-level
   versioning cannot reach -- inside a loop, a conditional or a nested scope -- whose variable is
   read after it (see %bug212-seq).  Before it, the backward replayed such a variable at its BINDING:
       (let ((s 0.1)) (dotimes (i 4) (set! s (+ s (* (~ w i) (~ v i))))) (set! (~ u j) (* s s)))
   gave d/dv = 2 * 0.1 * w (226/06).  Resets *bug212-replay-vars* and the version counter."
  (setf *bug212-replay-vars* nil
        *bug212-version-counter* 0)
  (let ((new (%bug212-seq body t :all nil)))
    (when *bug212-replay-vars*
      (log:debug "212: statements to replay after ~a" *bug212-replay-vars*))
    new))

;; src/autodiff.lisp
(defun %bug212-replay-pure-p (value)
  "BUG 212.  T when the binding VALUE has no side effect: no store, atomic, transform or barrier."
  (and (null (%ad-replay-fill-targets value))
       (null (%bug212-set-targets value))
       (labels ((no-barrier (f) (or (atom f)
                                    (and (not (%ad-replay-barrier-p f))
                                         (every #'no-barrier (remove-if-not #'consp f))))))
         (no-barrier value))))

;; src/autodiff.lisp
(defun %bug212-slice (form)
  "BUG 212.  FORM (a forward ANF statement) reduced to what recomputes its SCALAR results: let
   bindings (each must be pure, or the replay refuses), counted loops (with the backward's plain
   head), conditionals (plain heads), progn and bare (set! SYM v).  Everything else -- stores,
   atomics, transforms, barriers, calls made as statements -- is dropped: it cannot change a local
   scalar.  NIL when nothing is left."
  (let ((h (or (%bug212-head form) "")))
    (cond
      ((string= h "LET")
       (dolist (b (second form))
         (when (and (consp b) (cdr b) (not (%bug212-replay-pure-p (car (last b)))))
           (error 'crisp-compiler-error
                  :message (format nil "cannot differentiate: the backward must re-run a statement to recover a value it set!s (BUG 212), but the statement binds ~(~a~) to ~(~s~), which has a side effect, so it cannot be re-run.  Compute that value outside the loop or conditional, or mark the kernel forward-only." (car b) (car (last b)))
                  :source-location nil)))
       (list* (car form) (second form) (remove nil (mapcar #'%bug212-slice (cddr form)))))
      ((%dotimes-family-head-p (%bug212-car-safe form))
       (let ((body (remove nil (mapcar #'%bug212-slice (cddr form)))))
         (when body (list* (%dotimes-backward-head (car form)) (second form) body))))
      ((member h '("IF" "IF+") :test #'string=)
       (let ((a (and (third form) (%bug212-slice (third form))))
             (b (and (cdddr form) (fourth form) (%bug212-slice (fourth form)))))
         (when (or a b)
           (list (intern "IF" (symbol-package (car form))) (second form) a b))))
      ((member h '("WHEN" "WHEN+" "UNLESS" "UNLESS+") :test #'string=)
       (let ((body (remove nil (mapcar #'%bug212-slice (cddr form)))))
         (when body
           (list* (intern (string-right-trim "+" h) (symbol-package (car form))) (second form) body))))
      ((string= h "PROGN")
       (let ((body (remove nil (mapcar #'%bug212-slice (cdr form)))))
         (when body (cons (car form) body))))
      ((and (string= h "SET!") (symbolp (second form)) (second form))
       form)
      (t nil))))

;; src/autodiff.lisp
(defun %bug212-replay-check (slice vars)
  "BUG 212.  Refuses a replay SLICE (recomputing VARS) that cannot be re-run in the backward: one
   that reads an &out parameter (the backward is a separate launch) or a hand-filled scratch tile
   (empty in the backward; not replayed for this case yet).  A tile staged by load-tile-at is read
   from its global source instead (%ad-rewrite-primal-tile-read).  Returns the slice to splice."
  (let* ((reads (%ad-replay-read-syms slice))
         (outs (intersection reads *ad-output-syms*))
         (scratch (remove-if-not (lambda (s) (and *ad-scratch-syms* (gethash s *ad-scratch-syms*)
                                                   (null (assoc s *ad-tile-src-map*))))
                                 reads)))
    (when outs
      (error 'crisp-compiler-error
             :message (format nil "cannot differentiate: the backward must re-run the statement that set!s ~{~(~a~)~^, ~} to recover ~:[its~;their~] value (BUG 212), but it reads ~{~(~a~)~^, ~}, an &out parameter, which no longer holds the forward's values in the backward launch.  Read from an input instead, or mark the kernel forward-only."
                              vars (cdr vars) outs)
             :source-location nil))
    (when scratch
      (error 'crisp-compiler-error
             :message (format nil "cannot differentiate yet: the backward must re-run the statement that set!s ~{~(~a~)~^, ~} to recover ~:[its~;their~] value (BUG 212), and it reads the scratch tile ~{~(~a~)~^, ~}, which is not rebuilt for such a replay yet.  Read the values into the variable outside the tile, or mark the kernel forward-only."
                              vars (cdr vars) scratch)
             :source-location nil))
    (labels ((rw (f)
               (cond ((atom f) f)
                     ((string= (or (%bug212-head f) "") "LET")
                      (list* (car f) (%ad-rewrite-primal-bindings (second f)) (mapcar #'rw (cddr f))))
                     (t (mapcar #'rw f)))))
      (rw slice))))

;; src/autodiff.lisp
(defun %bug212-replay-for (vars forms)
  "BUG 212.  The first statement of FORMS that set!s one of VARS, sliced and checked for replay
   (%bug212-slice, %bug212-replay-check), or NIL when no statement of FORMS does."
  (let ((stmt (find-if (lambda (f) (and (consp f) (intersection vars (%bug212-set-targets f)))) forms)))
    (when stmt
      (let ((slice (%bug212-slice stmt)))
        (when slice
          (%bug212-replay-check slice (intersection vars (%bug212-set-targets stmt))))))))

;; src/autodiff.lisp
(defun %bug212-scope-statement-replay (bindings body)
  "BUG 212.  For a NESTED let whose BINDINGS include versions in *bug212-replay-vars*: the statement of
   its forward BODY that set!s them, sliced, to re-run ahead of the scope's backward body (so every
   reader, all of which follow that statement, sees its result).  A list of forms, or NIL."
  (let ((vars (loop for b in bindings
                    when (and (consp b) (member (car b) *bug212-replay-vars*)) collect (car b))))
    (when vars
      (let ((r (%bug212-replay-for vars body)))
        (when r
          (log:debug "212: nested scope re-runs the statement that set!s ~a" vars)
          (list r))))))

;; src/autodiff.lisp
(defun %bug212-plan-top-level-statement-replay (flat-anf)
  "BUG 212.  For the kernel's TOP-LEVEL sequence FLAT-ANF: each version in *bug212-replay-vars* bound
   there gets the first later statement that set!s it, sliced, planned for the primal replay LET in
   *225-top-level-replay*'s format ((B1 B2 ...) . STATEMENT) -- the top-level binding symbols before
   the statement, nearest first -- so %ad-assemble-primal-replay splices it just after them."
  (let ((binding-p (lambda (f) (and (consp f) (= (length f) 2) (symbolp (car f)) (car f)
                                    (not (member (symbol-name (car f)) '("FFT!" "IFFT!" "SET!")
                                                 :test #'string=)))))
        (plan nil))
    (loop for f in flat-anf
          for pos from 0
          when (and (consp f) (= (length f) 2) (member (car f) *bug212-replay-vars*))
            do (let* ((v (car f))
                      (later (nthcdr (1+ pos) flat-anf))
                      (stmt (find-if (lambda (g) (and (consp g) (not (funcall binding-p g))
                                                      (member v (%bug212-set-targets g))))
                                     later)))
                 (when stmt
                   (let* ((spos (position stmt flat-anf :test #'eq))
                          (slice (%bug212-slice stmt))
                          (checked (and slice (%bug212-replay-check slice (list v)))))
                     (when checked
                       (log:debug "212: top-level replay of the statement that set!s ~a" v)
                       (push (cons (loop for k from (1- spos) downto 0
                                         for g = (nth k flat-anf)
                                         when (funcall binding-p g) collect (car g))
                                   checked)
                             plan))))))
    ;; one statement can set! several versions: plan it once
    (nreverse (remove-duplicates plan :key #'cdr :test #'equal))))

;; src/autodiff.lisp
(defun %bug212-check-conditional-replay (then-form else-form backward-forms)
  "BUG 212.  A conditional that set!s a replayed version (*bug212-replay-vars*) is re-run before its own
   backward, so inside that backward the version already holds its value AFTER the conditional.  That
   is exact when the branch's derivatives never read the version's primal (s := s + x); when they do
   (s := s * x) the gradient would be silently wrong, so refuse -- BUG 105's rule for loops, applied
   to a conditional."
  (let* ((forms (remove nil (list then-form else-form)))
         (sets (reduce #'union (mapcar #'%bug212-set-targets forms) :initial-value nil))
         (replayed (intersection sets *bug212-replay-vars*)))
    (when replayed
      (let* ((tainted (%ad-loop-carried-tainted forms (set-difference sets replayed)))
             (stale (%ad-stale-primal-reads backward-forms tainted)))
        (log:debug "212: conditional set!s replayed ~a; tainted ~a; backward reads ~a" replayed tainted stale)
        (when stale
          (error 'crisp-compiler-error
                 :message (format nil "Cannot differentiate this conditional: it updates ~{~(~a~)~^, ~} with set!, a later statement reads the result, and the gradient of the update itself depends on the value before it (as in s := s * x).  The backward pass has only the value after the conditional, so the gradient would be wrong.  An update like s := s + x is supported; to use this one, bind the new value to a fresh variable instead of set!-ing it."
                                  (mapcar (lambda (s) (let ((n (symbol-name s))) (subseq n 0 (or (search "%R" n) (length n))))) stale))
                 :source-location nil))))))

;; src/macros.lisp
(defun %generate-backward-kernel-ast-base (name params signature-types raw-body)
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
   scratch vector per member.

   BUG 212: the body is versioned by %bug212-version-scalar-writes before ANF (a scalar set! inside a
   loop, a conditional or a nested scope, read after it).

   Endeavour 224: the body before 224; %generate-backward-kernel-ast (below) canonicalizes the
   signature types, inlines AoS member reads and scalarizes struct values, then calls this."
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
                                             (%bug212-version-scalar-writes
                                              (%ad-canonicalize-warp-specialization expanded-body))))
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

;; src/autodiff.lisp
(defun %gfw-process-let (form emit-fn process-form-fn bindings augmented-bindings body)
  "BUG 037: the replayed primal bindings now read staged tiles from their ORIGINAL GLOBAL source
   instead of from the (empty) tile, and an unrecoverable primal that the backward actually uses
   is a hard error rather than a silent zero.

   BUG 041 (endeavor 147): every SLM scratch object this LET allocates is
   zeroed before the backward body runs.  See the header note above
   %ad-backward-slm-zero-forms -- shared memory is not guaranteed zero on any
   backend, and under CUDA it demonstrably is not.

   ENDEAVOUR 149: if a primal this LET could not resolve is filled by statements in
   THIS scope's forward body, re-run them here, ahead of the backward body.  The
   replay is spliced in directly and never handed to PROCESS-FORM-FN -- it is primal
   recomputation, not something to differentiate a second time.

   BUG 212: when this let binds a version %bug212-version-scalar-writes minted for a statement that
   set!s a scalar, that statement is re-run (sliced) here too, after the tile replay, so the
   backward body sees the scalar's value after it (%bug212-scope-statement-replay)."
  (declare (ignore form))
  (let ((local-forms nil)
        (inherited-replay-requests (copy-list *ad-replay-pending*)))
    (flet ((local-emit (f) (push f local-forms)))
      (dolist (b (reverse body))
        (funcall process-form-fn b #'local-emit))
      (dolist (b (reverse bindings))
        (when (and (consp b) (= (length b) 2) (symbolp (car b)))
              (funcall process-form-fn b #'local-emit))))
    (let* ((backward-body (nreverse local-forms))
           (emitted-bindings (%ad-rewrite-primal-bindings augmented-bindings))
           (zero-forms (%ad-backward-slm-zero-forms emitted-bindings)))
      (%ad-check-unresolved-primals augmented-bindings backward-body)
      (let ((replay (%ad-replay-forms-for-scope body inherited-replay-requests))
            ;; BUG 212: re-run the statement that set!s a version this let binds
            (stmt-replay (%bug212-scope-statement-replay bindings body)))
        (funcall emit-fn `(let ,emitted-bindings
                            ,@zero-forms
                            ,@replay
                            ,@stmt-replay
                            ,@backward-body))))))

;; src/autodiff.lisp
(defun %gfw-process-if (form emit-fn process-form-fn cond-form then-form else-form)
  "Backward of (if COND THEN ELSE): each branch walked on its own, emitted under the same condition.
   BUG 212: refuses a conditional that set!s a replayed version when a branch's derivative reads the
   value before the update (%bug212-check-conditional-replay)."
  (declare (ignore form))
  (let ((then-local nil)
        (else-local nil))
    (when then-form
          (funcall process-form-fn then-form (lambda (f) (push f then-local))))
    (when (and else-form (not (null else-form)))
          (funcall process-form-fn else-form (lambda (f) (push f else-local))))
    (%bug212-check-conditional-replay then-form else-form (append then-local else-local))
    (let ((then-body (cond
                      ((null then-local) nil)
                      ((= (length then-local) 1) (first then-local))
                      (t `(progn ,@(nreverse then-local)))))
          (else-body (cond
                      ((null else-local) nil)
                      ((= (length else-local) 1) (first else-local))
                      (t `(progn ,@(nreverse else-local))))))
      (funcall emit-fn
        (if else-body
            `(if ,cond-form ,(or then-body 'nil) ,else-body)
            `(if ,cond-form ,(or then-body 'nil)))))))

;; src/autodiff.lisp
(defun %225-plan-top-level-replay (flat-anf backward)
  "Endeavour 225 (BUG 209): the statements of the TOP-LEVEL sequence FLAT-ANF to re-run in the primal
   replay -- those that fill a scratch tile which a top-level binding reads, whose value BACKWARD uses,
   and which has no recoverable global source (Endeavour 149's test, at the top level).  The slice
   and its safety check are 149's (%ad-replay-slice, %ad-replay-check-safe).  Returns an alist
   ((B1 B2 ...) . STATEMENT): the top-level binding symbols before STATEMENT, nearest first.
   BUG 212: also plans the top-level statements that set!s a scalar a later statement reads
   (%bug212-plan-top-level-statement-replay), in the same format."
  (append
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
                          stmt))))
   (%bug212-plan-top-level-statement-replay flat-anf)))

;; src/autodiff.lisp
(defun %bug212-user-name (sym)
  "BUG 212.  The name the user wrote for SYM: a version symbol V%Rn minted by
   %bug212-version-scalar-writes (or a chain of them) prints as V."
  (let* ((n (symbol-name sym))
         (k (search "%R" n)))
    (if k (subseq n 0 k) n)))

;; src/autodiff.lisp
(defun %ad-check-loop-carried-primals (binding body local-vars backward-forms)
  "Endeavour 178.  Refuse a loop whose backward body reads a loop-carried primal.  The backward
   replays a loop in FORWARD order and does not re-run the loop's SET!s, so such a primal is STALE:
   the gradient would be silently wrong.  A linear fold (p := p + x) reads none and passes.
   BUG 212: the message names the user's variable, not the version symbol (p%R1) BUG 212's pass made."
  (let ((tainted (%ad-loop-carried-tainted body local-vars)))
    (when tainted
      (let ((stale (%ad-stale-primal-reads backward-forms tainted)))
        (log:debug "178: loop ~a carries ~a; backward reads ~a" binding tainted stale)
        (when stale
          (error 'crisp-compiler-error
                 :message (format nil "Cannot differentiate this loop: ~{~(~a~)~^, ~} ~:[is~;are~] updated by set! across iterations (loop ~(~a~)), and the gradient of the loop body depends on ~:[its~;their~] value at each iteration.  The backward pass replays a loop without those per-iteration values, so the gradient would be wrong.  A running sum (set! p (+ p x)) is supported; a running product, min or max is not yet."
                                  (mapcar #'%bug212-user-name stale) (cdr stale) (write-to-string binding :pretty nil) (cdr stale))
                 :source-location nil))))))

;; src/autodiff.lisp
(defun %bug212-interior (form top env)
  "BUG 212.  FORM with every statement sequence INSIDE it versioned (%bug212-seq).  TOP is true while
   FORM is still in the kernel's top-level sequence (which flatten-anf-body flattens and BUG 100
   versions): a let's body stays top-level, a loop's or conditional's body does not.  An atom (a
   section marker such as :epilogue) is returned as it is."
  (let ((h (or (%bug212-head form) "")))
    (cond
      ((atom form) form)               ; a section marker (:epilogue ...) or a bare symbol
      ((string= h "LET")
       (let ((env2 env) (owned nil))
         (dolist (b (second form))
           (when (and (consp b) (symbolp (car b)))
             (push (car b) owned)
             (push (cons (car b) (second b)) env2)))
         (list* (car form) (second form) (%bug212-seq (cddr form) top owned env2))))
      ((and (%dotimes-family-head-p (car form)) (consp (second form)))
       (let ((var (car (second form))))
         (list* (car form) (second form)
                (%bug212-seq (cddr form) nil (list var) (acons var :loop env)))))
      ((member h '("WHEN" "WHEN+" "UNLESS" "UNLESS+") :test #'string=)
       (list* (car form) (second form) (%bug212-seq (cddr form) nil nil env)))
      ((member h '("IF" "IF+") :test #'string=)
       (flet ((branch (b)
                (if (null b)
                    b
                    (let ((s (%bug212-seq (list b) nil nil env)))
                      (if (cdr s) (cons (intern "PROGN" (symbol-package (car form))) s) (car s))))))
         (list* (car form) (second form) (branch (third form))
                (when (cdddr form) (list (branch (fourth form)))))))
      ((member h '("COND" "COND+") :test #'string=)
       (cons (car form)
             (mapcar (lambda (clause)
                       (if (consp clause)
                           (cons (car clause) (%bug212-seq (cdr clause) nil nil env))
                           clause))
                     (cdr form))))
      ((string= h "PROGN")
       (cons (car form) (%bug212-seq (cdr form) top nil env)))
      (t form))))

;; src/autodiff.lisp
(defun %bug212-seq (stmts top owned env)
  "BUG 212.  Versions the scalar writes of the statement sequence STMTS that BUG 100 cannot reach.
   A statement that set!s a let-bound scalar V which a LATER statement of STMTS reads becomes
       (set! V e) ; rest           ->  (let ((V%Rn e))  rest[V -> V%Rn]  [(set! V V%Rn)])
       S ; rest   (S compound)     ->  (let ((V%Rn V))  S[V -> V%Rn]  rest[V -> V%Rn]  [(set! V V%Rn)])
   The first is straight-line versioning -- BUG 100's rule, which BUG 100 applies only to the
   kernel's top level (TOP true here: left to it).  The second gives the backward a binding to
   re-run S after: V%Rn is pushed on *bug212-replay-vars*, and the replay hooks re-run S, sliced to
   its scalar computation, right after the binding -- so a reader after S sees S's result, and a
   reader before S still sees V.  The write-back (set! V V%Rn) is emitted when V is not bound by
   the scope that owns STMTS (OWNED): the value must still reach the enclosing scope, or the next
   iteration of an enclosing loop.  ENV is an alist VAR -> INIT of the let-bound variables in scope.
   Nothing is versioned across a section marker (a keyword statement such as :epilogue): wrapping
   the rest of the sequence would move the marker into a different let."
  (let ((out nil))
    (loop for (stmt . rest) on stmts
          do (let* ((s (%bug212-interior stmt top env))
                    ;; a section marker (:epilogue ..) later in the sequence: wrapping the rest in a
                    ;; new let would move it to another scope, so this sequence is left as it is
                    (marker (some #'keywordp rest))
                    (straight (and (not top) (not marker) (%bug212-name= (%bug212-car-safe s) "SET!")
                                   (symbolp (second s)) (second s)
                                   (%bug212-versionable-p (second s) env)
                                   (%bug212-mentions-p rest (second s))))
                    (compound (and (not straight) (not marker)
                                   (%bug212-compound-p s)
                                   (not (and top (string= (%bug212-head s) "LET")))
                                   (let ((local (%bug212-bound-within s)))
                                     (loop for v in (%bug212-set-targets s)
                                           when (and (not (member v local))
                                                     (%bug212-versionable-p v env)
                                                     (%bug212-mentions-p rest v))
                                             collect v)))))
               (when (and marker (%bug212-compound-p s) (%bug212-set-targets s))
                 (log:debug "212: not versioning across a section marker after ~a" (%bug212-head s)))
               (cond
                 (straight
                  (let* ((v (second s))
                         (nv (%bug212-fresh-version v))
                         (rest2 (%bug212-seq (%bug212-subst rest (list (cons v nv))) top
                                          (if (eq owned :all) :all (cons nv owned))
                                          (acons nv (third s) env))))
                    (log:debug "212: versioning the straight-line write of ~a as ~a" v nv)
                    (push `(,(intern "LET" (symbol-package (car s))) ((,nv ,(third s)))
                            ,@rest2
                            ,@(unless (or (eq owned :all) (member v owned))
                                `((,(car s) ,v ,nv))))
                          out)
                    (cl:return)))
                 (compound
                  (let* ((pairs (mapcar (lambda (v) (cons v (%bug212-fresh-version v))) compound))
                         (s2 (%bug212-subst s pairs))
                         (env2 (append (mapcar (lambda (p) (cons (cdr p) (car p))) pairs) env))
                         (rest2 (%bug212-seq (%bug212-subst rest pairs) top
                                          (if (eq owned :all) :all (append (mapcar #'cdr pairs) owned))
                                          env2))
                         (set-sym (find-symbol "SET!" (or (symbol-package (car s)) :crisp-language)))
                         (backs (loop for (v . nv) in pairs
                                      unless (or (eq owned :all) (member v owned))
                                        collect `(,(or set-sym (intern "SET!" :crisp-language)) ,v ,nv))))
                    (dolist (p pairs) (push (cdr p) *bug212-replay-vars*))
                    (log:debug "212: ~a set!s ~a, read after it: versioned as ~a, replayed after the binding"
                               (%bug212-head s) compound (mapcar #'cdr pairs))
                    (push `(,(intern "LET" (or (symbol-package (car s)) :crisp-language))
                            ,(mapcar (lambda (p) (list (cdr p) (car p))) pairs)
                            ,s2 ,@rest2 ,@backs)
                          out)
                    (cl:return)))
                 (t (push s out)))))
    (nreverse out)))

;; src/autodiff.lisp
(defun %bug213-used-binding-names (bindings backward)
  "BUG 213.  The names among BINDINGS (two-element (NAME VALUE) forms, in forward order; other forms
   are skipped) whose PRIMAL VALUE the backward needs: those BACKWARD mentions, closed over the later
   bindings that read them.  A tile read (%anf-t-49 (~ tile__real j)) used only through a later
   binding of the same sequence, (sa (+ ... %anf-t-49)), is needed when sa is: the primal replay
   re-evaluates sa from %anf-t-49, so the tile must be refilled.  The old test asked only whether
   BACKWARD mentions %anf-t-49 itself, and it never does -- the replay read an empty tile, silently."
  (let ((needed nil))
    (dolist (b (reverse bindings) needed)
      (when (and (consp b) (= (length b) 2) (symbolp (car b)) (car b))
        (when (or (%vjp-form-mentions-any-p backward (list (car b)))
                  (some (lambda (nb) (%vjp-form-mentions-any-p (second nb) (list (car b)))) needed))
          (push b needed))))
    (let ((names (mapcar #'car needed)))
      (log:debug "213: ~d of ~d binding(s) needed by the backward (closed over later bindings)"
                 (length names) (length bindings))
      names)))

;; src/autodiff.lisp
(defun %ad-check-unresolved-primals (bindings body)
  "Records a REPLAY REQUEST for each primal bound to an unresolvable scratch-tile read
   that the backward BODY actually uses as a value.

   Endeavour 149 changed this from an immediate ERROR to a request.  The error was
   correct as far as it went -- silence here is what bug 037 was, an unavailable primal
   read as zero -- but this scope cannot know whether an ENCLOSING one is able to refill
   the tile.  So it registers the need and lets the walk answer it; the refusal now
   happens at the top-level sequence, where the answer is finally known.

   A tile whose primal is never consumed (a pure accumulator like C-tile, whose old
   value matters only for its adjoint) is fine and must NOT be requested -- hence the
   usage test rather than a blanket check.

   BUG 213: 'uses' is closed over the later BINDINGS that read the tile-read binding
   (%bug213-used-binding-names): a read consumed only through a later binding of the
   same let is still needed, because the replay re-evaluates that binding."
  (let ((used (%bug213-used-binding-names bindings body)))
    (dolist (b bindings)
      (when (and (consp b) (= (length b) 2)
                 (%ad-tile-read-p (second b))
                 *ad-scratch-syms*
                 (gethash (second (second b)) *ad-scratch-syms*)
                 (null (assoc (second (second b)) *ad-tile-src-map*))
                 (member (first b) used))
        (unless (%vjp-form-mentions-any-p body (list (first b)))
          (log:debug "213: ~a is used only through a later binding; requesting replay of ~a"
                     (first b) (second (second b))))
        (log:debug "149: primal of ~a is unresolved; requesting replay" (second (second b)))
        (pushnew (second (second b)) *ad-replay-pending*)))))

;; src/autodiff.lisp
(defun %225-plan-top-level-replay (flat-anf backward)
  "Endeavour 225 (BUG 209): the statements of the TOP-LEVEL sequence FLAT-ANF to re-run in the primal
   replay -- those that fill a scratch tile which a top-level binding reads, whose value BACKWARD uses,
   and which has no recoverable global source (Endeavour 149's test, at the top level).  The slice
   and its safety check are 149's (%ad-replay-slice, %ad-replay-check-safe).  Returns an alist
   ((B1 B2 ...) . STATEMENT): the top-level binding symbols before STATEMENT, nearest first.
   BUG 212: also plans the top-level statements that set!s a scalar a later statement reads
   (%bug212-plan-top-level-statement-replay), in the same format.
   BUG 213: 'uses' is closed over later top-level bindings (%bug213-used-binding-names)."
  (append
  (let* ((binding-p (lambda (f) (and (consp f) (= (length f) 2) (symbolp (car f)) (car f)
                                     (not (member (symbol-name (car f)) '("FFT!" "IFFT!" "SET!")
                                                  :test #'string=)))))
         (used (%bug213-used-binding-names (remove-if-not binding-p flat-anf) backward))
         (tiles (remove-duplicates
                 (loop for f in flat-anf
                       for v = (and (funcall binding-p f) (second f))
                       when (and v (%ad-tile-read-p v)
                                 *ad-scratch-syms* (gethash (second v) *ad-scratch-syms*)
                                 (null (assoc (second v) *ad-tile-src-map*))
                                 (member (first f) used))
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
                          stmt))))
   (%bug212-plan-top-level-statement-replay flat-anf)))

;; ---- Endeavour 226 step 4: fft! swizzled working layout (PTX) ----
;; src/analysis/ops.lisp
(defparameter *226-fft-swizzle* :ptx
  "Endeavour 226 step 4: where fft! / ifft! work in a swizzled shared-memory layout (%226-fft-swizzle-p,
   %225-fft-expansion): :ptx (the default) when *target-backend* is :ptx, T on every target, NIL nowhere.
   Measured at N = 64 .. 4096: on the H100 it removes the bank conflicts that were most of fft!'s time; on
   the BMG fft! was already at the memory floor and the swizzle's extra passes cost 5-60%.")

;; src/analysis/ops.lisp
(defparameter *226-fft-swizzle-max-held* 16
  "Endeavour 226 step 4: the most elements per thread (N/W) the swizzled layout's register-held permutes
   may keep; above it fft! keeps 225's in-place swap pass and natural layout.")

;; src/analysis/ops.lisp
(defun %226-fft-swizzle-p (n w)
  "Endeavour 226 step 4: T if the fft! of N points by W threads uses the swizzled working layout: the switch
   is on for this target (*226-fft-swizzle*), N >= 32 (below it there is no bit above 4 to XOR in), and each thread holds at most
   *226-fft-swizzle-max-held* elements in the register-held permutes."
  (let ((on (and (if (eq *226-fft-swizzle* :ptx) (eq *target-backend* :ptx) *226-fft-swizzle*)
                 (>= n 32) (<= (ceiling n w) *226-fft-swizzle-max-held*))))
    (log:debug "226: swizzle for N = ~d, W = ~d on ~(~a~) (switch ~s): ~:[no~;yes~]"
               n w *target-backend* *226-fft-swizzle* on)
    (and on t)))

;; src/analysis/ops.lisp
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
   (to-<store-type> ...): the only rounding to 16 bits is that final store.
   Endeavour 226 step 4: the working layout is SWIZZLED (%226-fft-swizzle-p): element i lives at
   i XOR ((i >> 4) & m), m = min(15, N/16 - 1), which takes the fused stages' shared-memory accesses from up
   to 16-way bank conflicts to the 2 wavefronts a 64-bit access needs (measured on the H100: 122.6 -> ~55 us
   at N = 1024).  The in-place bit-reversal swap becomes a register-held permute: each thread loads its N/W
   elements (natural order, conflict-free), a barrier, then writes each to swz(reverse(e)).  Without XCH a
   register-held un-swizzle closes the transform (load swz(e), barrier, write e), so the tile the user sees
   is in natural order as before.  With XCH the last stage already writes the tile in natural order."
  (let* ((id (incf *225-fft-counter*))
         (log2n (1- (integer-length n)))
         (max-r (1- (integer-length (max 2 *225-fft-max-radix*))))
         (plan (%225-fft-stage-plan log2n max-r))
         (lid (%225-cl (format nil "%FFT~D-LID" id)))
         (tname (format nil "~(~a~)_~d~:[~;_inv~]" type n inverse))
         (tkey (if (eq type 'double) :double :float))
         (swizzle-p (%226-fft-swizzle-p n w))
         (swz-mask (min 15 (1- (floor n 16)))))
    (log:debug "225: fft expansion N = ~d, W = ~d, ~(~a~), fused stages ~s, exchange ~a (~(~a~) storage)"
               n w type plan xch store-type)
    (log:debug "226: fft expansion N = ~d, W = ~d: swizzled working layout ~:[off~;on (mask ~d)~]" n w swizzle-p swz-mask)
    (multiple-value-bind (tre tim) (%225-twiddle-tables n inverse)
      (labels ((s (name) (%225-cl (format nil "%FFT~D-~A" id name)))
               (op (name) (%225-cl name))
               (re (i) (if (functionp re-acc) (funcall re-acc i) (list re-acc tile i)))
               (im (i) (if (functionp im-acc) (funcall im-acc i) (list im-acc tile i)))
               ;; the working storage of the stages: XCH when given (step 4), else the tile
               (swz (i)
                 ;; 226: the working index of element I (identity unless swizzle-p)
                 (if swizzle-p
                     (list (op "LOGXOR") i
                           (list (op "LOGAND") (list (op "SHIFT-RIGHT") i (%225-ul 4)) (%225-ul swz-mask)))
                     i))
               (xre (i) (if xch (list (op "~") xch (swz i)) (re (swz i))))
               (xim (i) (if xch (list (op "~") xch (list (op "+") (swz i) (%225-ul n))) (im (swz i))))
               (rev (e)
                 `(,(op "SHIFT-RIGHT") (,(op "OP-BIT-REVERSE") ,e) ,(%225-ul (- 64 log2n))))
               (held-move (tag src-re src-im dst-re dst-im dst-index)
                 ;; 226: every thread loads its N/W elements e = lid + jW into registers (SRC-RE / SRC-IM of
                 ;; e), a barrier, then writes each to (DST-INDEX e) through DST-RE / DST-IM.  Out of place in
                 ;; effect, in one buffer: the barrier separates every read from every write.
                 (let* ((rounds (ceiling n w))
                        (guard (< n w))
                        (es (loop for j below rounds collect (s (format nil "~a-E~D" tag j))))
                        (vrs (loop for j below rounds collect (s (format nil "~a-VR~D" tag j))))
                        (vis (loop for j below rounds collect (s (format nil "~a-VI~D" tag j)))))
                   `(,(op "LET")
                     (,@(loop for j below rounds
                              for e in es for vr in vrs for vi in vis
                              append (list (list e (if guard
                                                       `(,(op "LOGAND") ,lid ,(%225-ul (1- n)))
                                                       `(,(op "+") ,lid ,(%225-ul (* j w)))))
                                           (list vr (funcall src-re e))
                                           (list vi (funcall src-im e)))))
                     (,(op "SYNC-WORKGROUP"))
                     ,@(loop for e in es for vr in vrs for vi in vis
                             append (let ((writes `((,(op "SET!") ,(funcall dst-re (funcall dst-index e)) ,vr)
                                                     (,(op "SET!") ,(funcall dst-im (funcall dst-index e)) ,vi))))
                                       (if guard
                                           (list `(,(op "WHEN") (,(op "<") ,lid ,(%225-ul n)) ,@writes))
                                           writes))))))
               (entry-pass ()
                 ;; 226: natural tile -> swizzled, bit-reversed working layout
                 (held-move "IN" #'re #'im #'xre #'xim #'rev))
               (exit-pass ()
                 ;; 226: swizzled working layout -> the natural tile
                 (held-move "OUT" #'xre #'xim #'re #'im #'identity))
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
            ,(cond (xch (permute-pass)) (swizzle-p (entry-pass)) (t (swap-pass)))
            ,sync
            ,@(loop with s0 = 0
                    for (r . more) on plan
                    append (list (fused-stage s0 r (null more)) sync)
                    do (incf s0 r))
            ,@(when (and swizzle-p (not xch)) (list (exit-pass) sync))))))))

;; ---- Endeavour 226 step 4b: fft! reads one twiddle per layer from an interleaved table (PTX) ----
;; src/analysis/ops.lisp
(defparameter *226-fft-twiddle-base* :ptx
  "Endeavour 226 step 4b: where fft! / ifft! read one twiddle per radix-2 layer from an interleaved (cos, sin)
   table and make the layer's others with exact constants (%226-fft-twiddle-base-p, %225-fft-expansion): :ptx
   (the default) when *target-backend* is :ptx, T on every target, NIL nowhere.")

;; src/analysis/ops.lisp
(defun %226-fft-twiddle-base-p ()
  "Endeavour 226 step 4b: T if this fft! expansion reads its twiddles one per layer from the interleaved table
   (*226-fft-twiddle-base* is on for this target)."
  (let ((on (if (eq *226-fft-twiddle-base* :ptx) (eq *target-backend* :ptx) *226-fft-twiddle-base*)))
    (log:debug "226: one twiddle read per layer on ~(~a~) (switch ~s): ~:[no~;yes~]"
               *target-backend* *226-fft-twiddle-base* on)
    (and on t)))

;; src/analysis/ops.lisp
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
   (to-<store-type> ...): the only rounding to 16 bits is that final store.
   Endeavour 226 step 4: the working layout is SWIZZLED (%226-fft-swizzle-p): element i lives at
   i XOR ((i >> 4) & m), m = min(15, N/16 - 1), which takes the fused stages' shared-memory accesses from up
   to 16-way bank conflicts to the 2 wavefronts a 64-bit access needs (measured on the H100: 122.6 -> ~55 us
   at N = 1024).  The in-place bit-reversal swap becomes a register-held permute: each thread loads its N/W
   elements (natural order, conflict-free), a barrier, then writes each to swz(reverse(e)).  Without XCH a
   register-held un-swizzle closes the transform (load swz(e), barrier, write e), so the tile the user sees
   is in natural order as before.  With XCH the last stage already writes the tile in natural order.
   Endeavour 226 step 4b: with %226-fft-twiddle-base-p the twiddles come from ONE interleaved table (cos k,
   sin k at 2k, 2k + 1: a single 64-bit read) and each radix-2 layer t of a fused stage reads only W_N^(pos
   stride); its other butterflies multiply that by the exact constant W_(2^(t+1))^j (j = m mod 2^t, a swap
   at the quarter turns).  A radix-8 stage reads 3 twiddles instead of 7 (measured on the H100: the twiddle
   reads were ~11 of fft!'s 57 us at N = 1024)."
  (let* ((id (incf *225-fft-counter*))
         (log2n (1- (integer-length n)))
         (max-r (1- (integer-length (max 2 *225-fft-max-radix*))))
         (plan (%225-fft-stage-plan log2n max-r))
         (lid (%225-cl (format nil "%FFT~D-LID" id)))
         (tname (format nil "~(~a~)_~d~:[~;_inv~]" type n inverse))
         (tkey (if (eq type 'double) :double :float))
         (swizzle-p (%226-fft-swizzle-p n w))
         (tw-base-p (%226-fft-twiddle-base-p))
         (swz-mask (min 15 (1- (floor n 16)))))
    (log:debug "225: fft expansion N = ~d, W = ~d, ~(~a~), fused stages ~s, exchange ~a (~(~a~) storage)"
               n w type plan xch store-type)
    (log:debug "226: fft expansion N = ~d, W = ~d: swizzled working layout ~:[off~;on (mask ~d)~]" n w swizzle-p swz-mask)
    (log:debug "226: fft expansion N = ~d: twiddles ~:[two tables, one read per butterfly~;one interleaved table, one read per layer~]" n tw-base-p)
    (multiple-value-bind (tre tim) (%225-twiddle-tables n inverse)
      (labels ((s (name) (%225-cl (format nil "%FFT~D-~A" id name)))
               (op (name) (%225-cl name))
               (re (i) (if (functionp re-acc) (funcall re-acc i) (list re-acc tile i)))
               (im (i) (if (functionp im-acc) (funcall im-acc i) (list im-acc tile i)))
               ;; the working storage of the stages: XCH when given (step 4), else the tile
               (swz (i)
                 ;; 226: the working index of element I (identity unless swizzle-p)
                 (if swizzle-p
                     (list (op "LOGXOR") i
                           (list (op "LOGAND") (list (op "SHIFT-RIGHT") i (%225-ul 4)) (%225-ul swz-mask)))
                     i))
               (xre (i) (if xch (list (op "~") xch (swz i)) (re (swz i))))
               (xim (i) (if xch (list (op "~") xch (list (op "+") (swz i) (%225-ul n))) (im (swz i))))
               (rev (e)
                 `(,(op "SHIFT-RIGHT") (,(op "OP-BIT-REVERSE") ,e) ,(%225-ul (- 64 log2n))))
               (held-move (tag src-re src-im dst-re dst-im dst-index)
                 ;; 226: every thread loads its N/W elements e = lid + jW into registers (SRC-RE / SRC-IM of
                 ;; e), a barrier, then writes each to (DST-INDEX e) through DST-RE / DST-IM.  Out of place in
                 ;; effect, in one buffer: the barrier separates every read from every write.
                 (let* ((rounds (ceiling n w))
                        (guard (< n w))
                        (es (loop for j below rounds collect (s (format nil "~a-E~D" tag j))))
                        (vrs (loop for j below rounds collect (s (format nil "~a-VR~D" tag j))))
                        (vis (loop for j below rounds collect (s (format nil "~a-VI~D" tag j)))))
                   `(,(op "LET")
                     (,@(loop for j below rounds
                              for e in es for vr in vrs for vi in vis
                              append (list (list e (if guard
                                                       `(,(op "LOGAND") ,lid ,(%225-ul (1- n)))
                                                       `(,(op "+") ,lid ,(%225-ul (* j w)))))
                                           (list vr (funcall src-re e))
                                           (list vi (funcall src-im e)))))
                     (,(op "SYNC-WORKGROUP"))
                     ,@(loop for e in es for vr in vrs for vi in vis
                             append (let ((writes `((,(op "SET!") ,(funcall dst-re (funcall dst-index e)) ,vr)
                                                     (,(op "SET!") ,(funcall dst-im (funcall dst-index e)) ,vi))))
                                       (if guard
                                           (list `(,(op "WHEN") (,(op "<") ,lid ,(%225-ul n)) ,@writes))
                                           writes))))))
               (entry-pass ()
                 ;; 226: natural tile -> swizzled, bit-reversed working layout
                 (held-move "IN" #'re #'im #'xre #'xim #'rev))
               (exit-pass ()
                 ;; 226: swizzled working layout -> the natural tile
                 (held-move "OUT" #'xre #'xim #'re #'im #'identity))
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
               (table-cs (k part)
                 ;; 226: the interleaved table (cos k, sin k) at 2k, 2k + 1 -- one 64-bit read
                 `(,(op "%225-CONST-TABLE-REF")
                   ,(if (zerop part)
                        `(,(op "*") ,k ,(%225-ul 2))
                        `(,(op "+") (,(op "*") ,k ,(%225-ul 2)) ,(%225-ul 1)))
                   ,tkey ,(format nil "__crisp_fft_cs_~a" tname)
                   ,@(loop for a in tre for b in tim append (list a b))))
               (const-times (cr ci xr xi)
                 ;; 226: (cr + i ci)(xr + i xi) for an exact constant; the quarter turns are a swap
                 (cond ((and (= cr 0) (= ci -1)) (values xi `(,(op "*") ,(lit -1d0) ,xr)))
                       ((and (= cr 0) (= ci 1)) (values `(,(op "*") ,(lit -1d0) ,xi) xr))
                       (t (values `(,(op "-") (,(op "*") ,(lit cr) ,xr) (,(op "*") ,(lit ci) ,xi))
                                  `(,(op "+") (,(op "*") ,(lit ci) ,xr) (,(op "*") ,(lit cr) ,xi))))))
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
                                             ,(if tw-base-p
                                                  ;; 226: W_N^(pos stride) from the table -- the same read for
                                                  ;; every butterfly of the layer, so it is CSE'd -- times the
                                                  ;; exact W_N^(j half stride) = W_(2^(tt+1))^j, j = m mod 2^tt
                                                  (let* ((j (mod m (expt 2 tt)))
                                                         (cidx (* j (floor n (expt 2 (+ tt 1)))))
                                                         (w0r (s (format nil "S~D-T~D-W0R~D" s0 tt m)))
                                                         (w0i (s (format nil "S~D-T~D-W0I~D" s0 tt m))))
                                                    (multiple-value-bind (er ei)
                                                        (if (zerop j)
                                                            (values w0r w0i)
                                                            (const-times (nth cidx tre) (nth cidx tim) w0r w0i))
                                                      `((,k (,(op "*") ,pos ,(%225-ul stride)))
                                                        (,w0r ,(table-cs k 0))
                                                        (,w0i ,(table-cs k 1))
                                                        (,wr ,er)
                                                        (,wi ,ei)
                                                        (,tr (,(op "-") (,(op "*") ,wr ,br) (,(op "*") ,wi ,bi)))
                                                        (,ti (,(op "+") (,(op "*") ,wr ,bi) (,(op "*") ,wi ,br))))))
                                                  `((,k (,(op "*") (,(op "+") ,pos ,(%225-ul (* (mod m (expt 2 tt)) half)))
                                                         ,(%225-ul stride)))
                                                    (,wr ,(table k "re" tre))
                                                    (,wi ,(table k "im" tim))
                                                    (,tr (,(op "-") (,(op "*") ,wr ,br) (,(op "*") ,wi ,bi)))
                                                    (,ti (,(op "+") (,(op "*") ,wr ,bi) (,(op "*") ,wi ,br)))))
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
            ,(cond (xch (permute-pass)) (swizzle-p (entry-pass)) (t (swap-pass)))
            ,sync
            ,@(loop with s0 = 0
                    for (r . more) on plan
                    append (list (fused-stage s0 r (null more)) sync)
                    do (incf s0 r))
            ,@(when (and swizzle-p (not xch)) (list (exit-pass) sync))))))))

;; ---- Endeavour 226 step 4b: a PTX shared scratch TENSOR's offset is a multiple of 16 ----
;; src/codegen.lisp
(defparameter *226-shared-tensor-align* 16
  "Endeavour 226 step 4b: the byte alignment every launcher gives a LOCAL scratch tensor's offset in the
   dynamic shared window (hoist-cuda %cuda-shared-layout / %cuda-emit-local-scratch-tensor-arg, the C API's
   crisp_launch shared offsets), and which the PTX kernel entry therefore ASSUMES (%226-assume-offset-aligned).
   Known alignment lets LLVM merge a (complex float)'s two 32-bit halves into one 64-bit shared access:
   fft! 56.6 -> 44.6 us at N = 1024 on the H100.  NIL: assume nothing (the pre-226 code).")

;; src/codegen.lisp
(defun %226-assume-offset-aligned (builder module offset align)
  "Endeavour 226 step 4b: emit  llvm.assume((OFFSET & (ALIGN-1)) == 0)  for the i64 OFFSET.  The known low
   bits flow through the window base (declared 128-aligned) into every address made from it, so LLVM's
   alignment inference and load/store vectorizer can use them.  A launcher that broke the rule would get a
   misaligned-address fault from the vector access, never a silent re-addressing."
  (let* ((i64 (llvm-int64-type))
         (fn-ty (cffi:with-foreign-object (params :pointer 1)
                  (setf (cffi:mem-aref params :pointer 0) (crisp.llvm-bindings::llvm-int1-type))
                  (crisp.llvm-bindings::llvm-function-type (crisp.llvm-bindings::llvm-void-type) params 1 nil)))
         (existing (crisp.llvm-bindings::llvm-get-named-function module "llvm.assume"))
         (fn (if (and existing (not (cffi:null-pointer-p existing)))
                 existing
                 (crisp.llvm-bindings::llvm-add-function module "llvm.assume" fn-ty)))
         (low (crisp.llvm-bindings::llvm-build-and builder offset (llvm-const-int i64 (1- align) nil) "smem_off_low"))
         (ok (crisp.llvm-bindings::llvm-build-icmp builder crisp.llvm-bindings::+llvm-int-eq+ low
                                                    (llvm-const-int i64 0 nil) "smem_off_aligned")))
    (cffi:with-foreign-object (args :pointer 1)
      (setf (cffi:mem-aref args :pointer 0) ok)
      (crisp.llvm-bindings::llvm-build-call2 builder fn-ty fn args 1 ""))
    (log:debug "226: shared scratch tensor offset assumed ~d-aligned" align)
    offset))

;; src/codegen.lisp
(defun %ptx-entry-restore-shared-ptrs-for-implode
    (builder components type-spec module is-entry-point)
  "Counterpart to the demoter: at the receive site, the kernel's LLVM param at a demoted slot
   is now an i64.  IMPLODE-VALUE expects a pointer in the original addrspace there, so
   inttoptr each demoted component back before packing.

   Endeavor 152 fix B: for addrspace 3 (SHARED) the incoming i64 is a byte OFFSET chosen by
   the hoister, not an address.  The executing CTA's dynamic shared-memory window base is
   added to it first, so the result is CTA-relative.  addrspace 5 (thread-local) is left
   exactly as it was -- it has no window base to speak of.
   Endeavour 226 step 4b: a scratch TENSOR's (vector / matrix / tensor) offset is ASSUMED to be a multiple of
   *226-shared-tensor-align* (every launcher lays them out so); a cell's is not."
  (if (and (eq *target-backend* :ptx) is-entry-point)
      (let ((expected-types (get-expanded-types type-spec module))
            (smem-base nil)
            (tensor-p (and (consp type-spec) (symbolp (first type-spec))
                           (member (symbol-name (first type-spec)) '("TENSOR" "VECTOR" "MATRIX")
                                   :test #'string-equal))))
        (loop for comp in components
              for exp-ty in expected-types
              collect (if (and (llvm-type-kind-is-pointer? exp-ty)
                               (%ptx-entry-illegal-addrspace-p
                                (llvm-get-pointer-address-space exp-ty)))
                          (let ((as (llvm-get-pointer-address-space exp-ty)))
                            (log:info "PTX kernel-entry receive: inttoptr i64 -> addrspace(~A) ptr" as)
                            (if (= as 3)
                                (let* ((base (or smem-base
                                                 (setf smem-base
                                                       (%ptx-dynamic-smem-base builder module))))
                                       (off  (if (and tensor-p *226-shared-tensor-align*)
                                                 (%226-assume-offset-aligned builder module comp
                                                                             *226-shared-tensor-align*)
                                                 comp))
                                       (abs  (llvm-build-add builder base off "smem_abs")))
                                  (log:debug "shared param is a hoister OFFSET; rebased on the CTA's window (type ~s, tensor ~a)"
                                             type-spec (and tensor-p t))
                                  (llvm-build-int-to-ptr builder abs exp-ty "demoted_param_to_ptr"))
                                (llvm-build-int-to-ptr builder comp exp-ty "demoted_param_to_ptr")))
                          comp)))
      components))

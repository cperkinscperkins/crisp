;;;; HOT-PATCH OVERLAY for CRISP.COMPILER
;;;;
;;;; INSTRUCTIONS:
;;;; 1. APPEND new/fixed function definitions to the end of this file.
;;;; 2. Add a comment naming the original file (e.g. ;; src/compiler.lisp).
;;;; 3. Do not modify the original file in src/ until cleanup time.
;;;;
;;;; EMPTY as of 2026-12-24 -- endeavour 227 (the when-thread-is family's one spelling, when-group-is,
;;;; when-is-last-workgroup, BUG 174's quoted :set-to) folded into src/ by script (put_temp_files_here/227-fold/fold.py:
;;;; LIVE copies by offset; 19 forms, 16 live, one capture wrapper MERGED):
;;;;   * new      -> src/macros.lisp: the %227-* id helpers (%227-fail, %227-election-ids, ...), under the 227 header;
;;;;                 src/analysis/ops.lisp: %last-workgroup-ticket-form; src/analysis/core.lisp: %227-unquote-set-to
;;;;   * replaced -> %fused-grid-reduce-last-man-form, %fused-grid-reduce-dependent-form,
;;;;                 %grid-reduce-last-man-expand (src/analysis/ops.lisp: the ticket is now the shared helper)
;;;;   * merged   -> the internal-def-function wrapper became its first body form (setf declarations ...)
;;;;   * dropped  -> 3 dead copies, *227-original-internal-def-function*
;;;;   Patched directly during the endeavour: src/macros.lisp (the macros), src/package.lisp (exports),
;;;;   src/hoist-l0/main.lisp + src/hoist-cuda/main.lisp (BUG 173).
;;;;
;;;; EMPTY as of 2026-12-20 -- endeavour 226 (working FNO: BUG 212 scalar set! versioning for the primal replay,
;;;; BUG 213 unresolved-primal check, the fft! bit-reversal swizzle, twiddle-per-layer reads, the PTX shared-tensor
;;;; alignment assume) folded into src/ by script (put_temp_files_here/226-fold/fold.py: LIVE copies by offset;
;;;; 45 forms, 41 live, no capture wrappers):
;;;;   * replaced -> 8 defuns in place: %generate-backward-kernel-ast-base (macros); %gfw-process-let,
;;;;                 %gfw-process-if, %ad-check-loop-carried-primals, %ad-check-unresolved-primals,
;;;;                 %225-plan-top-level-replay (autodiff); %225-fft-expansion (analysis/ops);
;;;;                 %ptx-entry-restore-shared-ptrs-for-implode (codegen)
;;;;   * new      -> 32 forms appended per file: autodiff 25 (*bug212-* specials, %bug212-*, %bug213-used-binding-names),
;;;;                 analysis/ops 5 (*226-fft-swizzle*, *226-fft-swizzle-max-held*, *226-fft-twiddle-base* + predicates),
;;;;                 codegen 2 (*226-shared-tensor-align*, %226-assume-offset-aligned)
;;;;   * dropped  -> 4 dead copies
;;;;   Patched directly during the endeavour: src/hoist-cuda/main.lisp, c-api/src/crisp.c (16-byte tensor offsets).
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

;;;; ===========================================================================================
;;;; Endeavour 228 -- scan-warp and scan-workgroup (step 2).  tests/spec/228-scan/scan.md.
;;;;   (scan-warp      FN VAR IDENTITY [:inclusive | :exclusive] &key total)
;;;;   (scan-workgroup FN VAR IDENTITY [:inclusive | :exclusive] &key total local-scratch-vec)
;;;; Value-shaped, like reduce-warp / reduce-workgroup (D1): any binop, a per-thread VAR rewritten in
;;;; place to its prefix, an IDENTITY.  The mode is a bare word after the identity (D2), and :total
;;;; names a variable that receives the scan's total in every thread (D3).  The forms are ANALYZED
;;;; (not macros) so the autodiff walk sees them and their VJPs apply.
;;;; ===========================================================================================

;; src/analysis/ops.lisp
(defun %228-fail (control &rest args)
  "Endeavour 228.  Signals a crisp-compiler-error whose message is CONTROL formatted with ARGS, printing
   the user's forms as written (in :crisp-language, lower case), like %227-fail."
  (let ((*package* (or (find-package :crisp-language) *package*))
        (*print-case* :downcase))
    (error 'crisp-compiler-error :message (apply #'format nil control args) :source-location nil)))

;; src/analysis/ops.lisp
(defun %228-scan-keys (op)
  "Endeavour 228.  The keys scan form OP accepts after its identity (and the mode word)."
  (if (string-equal (symbol-name op) "SCAN-WORKGROUP")
      '(:mode :total :local-scratch-vec)
      '(:mode :total)))

;; src/analysis/ops.lisp
(defun %228-normalize-scan-form (expr)
  "Endeavour 228.  Scan form EXPR in its canonical shape, (OP FN VAR IDENTITY :mode M . KEYS): the optional
   bare mode word after the identity (:inclusive or :exclusive, D2) becomes a :mode key, inclusive when
   absent.  Idempotent.  Owns the scan's argument refusals: VAR and :total must name variables, the mode
   must be one of the two words, and the keys come in pairs from the form's own set.  Used by the
   analyzers, the Pass-1 scanner and the VJPs, so every pass sees the same form."
  (let* ((op (car expr))
         (name (string-downcase (symbol-name op)))
         (keys (%228-scan-keys op)))
    (when (< (length expr) 4)
      (%228-fail "~a takes a function, a variable and an identity: (~a #'+ v 0.0).  Got ~s."
                 name name expr))
    (destructuring-bind (fn var identity &rest tail) (cdr expr)
      (unless (and var (symbolp var) (not (keywordp var)))
        (%228-fail "~a: ~s is not a variable.  A scan rewrites its variable in place -- each thread's value becomes its prefix -- so it must name one: (let ((v ...)) (~a #'+ v 0.0) ...)."
                   name var name))
      (let ((mode nil))
        (when (and tail (keywordp (first tail)) (not (member (first tail) keys)))
          (if (member (first tail) '(:inclusive :exclusive))
              (setf mode (pop tail))
              (%228-fail "~a: ~s is not a scan mode.  After the identity the mode is :inclusive or :exclusive (inclusive when left out), then the keys ~{~s~^, ~}."
                         name (first tail) keys)))
        (unless (evenp (length tail))
          (%228-fail "~a: the keys after the identity come in pairs (~{~s~^, ~}), got ~s." name keys tail))
        (loop for (k v) on tail by #'cddr
              do (unless (member k keys)
                   (%228-fail "~a: ~s is not one of its keys (~{~s~^, ~})." name k keys))
                 (when (and (eq k :total) (not (and v (symbolp v) (not (keywordp v)))))
                   (%228-fail "~a: :total names a variable that receives the scan's total, in every thread -- (let ((tot 0.0)) (~a #'+ v 0.0 :total tot) ...) -- not ~s."
                              name name v)))
        (let ((m (or mode (getf tail :mode) :inclusive)))
          (unless (member m '(:inclusive :exclusive))
            (%228-fail "~a: the mode is :inclusive or :exclusive, not ~s." name m))
          `(,op ,fn ,var ,identity :mode ,m
                ,@(loop for (k v) on tail by #'cddr unless (eq k :mode) append (list k v))))))))

;; src/analysis/ops.lisp
(defun %228-scan-warp-expand (expr)
  "Endeavour 228.  The forward lowering of a canonical (scan-warp FN VAR IDENTITY :mode M [:total T]).
   An inclusive Kogge-Stone scan in registers: log2(warp) rounds of shuffle-up, a lane at or above the
   distance combining the lower lane's value on the LEFT (so a non-commutative FN is scanned in lane
   order).  The total is the last lane's inclusive value, broadcast.  :exclusive then shifts the
   inclusive values up one lane, lane 0 taking IDENTITY.  A plain function, not a macro: the VJP
   registry must see the unexpanded construct (BUG 081)."
  (destructuring-bind (op fn var identity &key mode total &allow-other-keys) expr
    (declare (ignore op))
    (let ((d (gensym "SW-D"))
          (lane (gensym "SW-LANE"))
          (up (gensym "SW-UP"))
          (prev (gensym "SW-PREV")))
      `(progn
         (%warp-collective-check :scan-warp)
         (let ((,lane (warp-lane)))
           (do-times-by-doubling+ (,d 1u (warp-size))
             (let ((,up (shuffle-up ,var ,d)))
               (set! ,var (if (>= ,lane ,d) ,(%175-apply-binop fn up var) ,var))))
           ,@(when total
               `((set! ,total (shuffle ,var (- (warp-size) 1u)))))
           ,@(when (eq mode :exclusive)
               `((let ((,prev (shuffle-up ,var 1u)))
                   (set! ,var (if (= ,lane 0u) ,identity ,prev))))))
         (compiler-no-op)))))

;; src/analysis/ops.lisp
(defun %228-scan-workgroup-expand (expr)
  "Endeavour 228.  The forward lowering of a canonical (scan-workgroup FN VAR IDENTITY :mode M [:total T]
   :local-scratch-vec S).  Each warp scans itself (scan-warp, same mode) and lane 0 stores the warp's
   total in S[warp]; after a barrier every thread folds the totals of the EARLIER warps, left to right,
   and combines that prefix on the left of its own value -- order kept for a non-commutative FN.  :total
   folds all of S.  The fold is serial over at most (local size / warp) words, read as broadcasts: no
   second-level shuffle scan, so any local size and any FN (a follow-up may scan the totals in a warp).
   A trailing barrier lets the next scan through S (a loop) write it safely."
  (destructuring-bind (op fn var identity &key mode total local-scratch-vec) expr
    (unless local-scratch-vec
      (%228-fail "scan-workgroup: :local-scratch-vec is missing and Crisp could not supply it.  Pass (make-scratch-vector T :match-num-warps-per-workgroup) yourself."))
    (let* ((pkg (or (symbol-package op) (find-package :crisp-language)))
           (sw (intern "SCAN-WARP" pkg))
           (s local-scratch-vec)
           (wt (gensym "SG-WT"))
           (wp (gensym "SG-WP"))
           (acc (gensym "SG-ACC"))
           (j (gensym "SG-J"))
           (k (gensym "SG-K"))
           (wid (gensym "SG-WID"))
           (nw (gensym "SG-NW")))
      `(let ((,wt ,identity)
             (,wp ,identity)
             (,wid (to-ulong (warp-id)))
             (,nw (/ (get-local-linear-size) (to-ulong (warp-size)))))
         (,sw ,fn ,var ,identity :mode ,mode :total ,wt)
         (when-thread-in-warp-is 0
           (set! (~ ,s ,wid) ,wt))
         (sync-workgroup)
         (dotimes (,j ,wid)
           (set! ,wp ,(%175-apply-binop fn wp `(~ ,s ,j))))
         (set! ,var ,(%175-apply-binop fn wp var))
         ,@(when total
             `((let ((,acc ,identity))
                 (dotimes (,k ,nw)
                   (set! ,acc ,(%175-apply-binop fn acc `(~ ,s ,k))))
                 (set! ,total ,acc))))
         (sync-workgroup)
         (compiler-no-op)))))

;; src/analysis/ops.lisp
(defun %228-mark-total-uniformity (norm env level)
  "Endeavour 228.  After a scan, its :total variable holds the same value in every thread of the warp
   (LEVEL :warp-uniform) or the workgroup (:uniform): record that, as reduce-warp does for its variable
   (194), so a collective may be gated on it.  The scanned variable needs nothing: its set! of a
   lane-varying value already marks it divergent."
  (let ((total (getf (nthcdr 4 norm) :total)))
    (when total
      (let ((pd (find-variable-in-env total env)))
        (when pd
          (log:debug "228: :total ~a is ~s after ~a" total level (car norm))
          (setf (parameter-def-uniformity pd) level))))))

;; src/analysis/ops.lisp
(defun %228-analyze-scan-warp (expr env context location)
  "Endeavour 228.  Analyzer for scan-warp: normalizes the form, analyzes its lowering, marks :total
   warp-uniform."
  (let* ((norm (%228-normalize-scan-form expr))
         (node (analyze-expression (%228-scan-warp-expand norm) env context location)))
    (%228-mark-total-uniformity norm env :warp-uniform)
    node))

;; src/analysis/ops.lisp
(defun %228-analyze-scan-workgroup (expr env context location)
  "Endeavour 228.  Analyzer for scan-workgroup: normalizes the form, supplies its shared scratch when the
   caller left it out (the reduce-workgroup machinery, 176: typed from the identity), analyzes the
   lowering, marks :total uniform."
  (let* ((norm (%228-normalize-scan-form expr))
         (node (%analyze-reduction-maybe-implicit norm env context location #'%228-scan-workgroup-expand)))
    (%228-mark-total-uniformity norm env :uniform)
    node))

;; src/analysis/ops.lisp
(defun register-228-scan-analyzers ()
  "Endeavour 228.  Registers scan-warp and scan-workgroup under both packages, by name (as the 175
   reductions are).  Called at the end of register-ops-analyzers."
  (dolist (pkg (list (find-package :crisp.compiler) (find-package :crisp-language)))
    (when pkg
      (setf (gethash (intern "SCAN-WARP" pkg) *expression-analyzers*) '%228-analyze-scan-warp
            (gethash (intern "SCAN-WORKGROUP" pkg) *expression-analyzers*) '%228-analyze-scan-workgroup))))

;; src/analysis/ops.lisp -- FOLD: add (register-228-scan-analyzers) at the end of register-ops-analyzers
;; (after (register-bool-analyzers)) instead of this wrapper.
(defvar *228-original-register-ops-analyzers* (fdefinition 'register-ops-analyzers))
(defun register-ops-analyzers ()
  "Endeavour 228 wrapper (overlay only): the src register-ops-analyzers, then the scans."
  (funcall *228-original-register-ops-analyzers*)
  (register-228-scan-analyzers))

;; src/analysis/ops.lisp -- the 176 table, plus SCAN-WORKGROUP (its :local-scratch-vec, after 4 positionals)
(defparameter *176-implicit-scratch-specs*
  '(("REDUCE-WORKGROUP"          4 (:local-scratch-vec))
    ("GRID-REDUCE-ATOMIC!"       5 (:local-scratch-vec))
    ("GRID-REDUCE-CAS!"          5 (:local-scratch-vec))
    ("GRID-REDUCE-LAST-MAN!"     5 (:local-scratch-vec :global-scratch-vec :atomic-counter :election-flag-cell))
    ("GRID-REDUCE-SECOND-STAGE!" 6 (:local-scratch-vec))
    ;; Endeavour 228: a scan-workgroup's per-warp totals (the form normalized first, so no bare mode word).
    ("SCAN-WORKGROUP"            4 (:local-scratch-vec)))
  "Endeavour 176.  For each reduction Crisp can supply scratch for: the operator's name, how many
   leading elements of the form (operator included) are positional, and the scratch keys Crisp
   allocates when the caller leaves them out, in the order they are bound.  228: scan-workgroup.")

;; src/analysis/ops.lisp -- Pass 1: a scan-workgroup is scanned with its implicit scratch, like reduce-workgroup.
(macrolet ((def-228-scan-scanners ()
             `(progn
                ,@(loop for pkg in '(:crisp.compiler :crisp-language)
                        collect `(defmethod scan-operator ((op (eql (intern "SCAN-WORKGROUP" (find-package ,pkg)))) args)
                                   (let ((norm (ignore-errors (%228-normalize-scan-form (cons op args)))))
                                     (if norm
                                         (%scan-reduction-maybe-implicit (car norm) (cdr norm)
                                                                         (lambda () (call-next-method)))
                                         (call-next-method))))))))
  (def-228-scan-scanners))

;; src/codegen.lisp -- the 212 list, plus the two scans
(defparameter *warp-collective-operator-names*
  '("SHUFFLE" "SHUFFLE-UP" "SHUFFLE-DOWN" "SHUFFLE-XOR"
    "REDUCE-WARP" "REDUCE-WORKGROUP"
    "WARP-BALLOT" "WARP-ANY?" "WARP-ALL?"
    "SCAN-WARP" "SCAN-WORKGROUP")
  "Operators whose correctness depends on the warp width the kernel actually runs at.
   reduce-warp and reduce-workgroup are listed as well as the raw shuffles: they are the forms a
   user writes, and listing them means the scan works whether or not they have been expanded.
   Endeavour 212: the votes -- a ballot's bits are lane positions, and any? / all? count the lanes.
   Endeavour 228: scan-warp / scan-workgroup.")

;; src/autodiff.lisp
(defun %228-vjp-scan (form ctx)
  "Endeavour 228.  VJP of scan-warp / scan-workgroup, + only.  For y = inclusive-scan(x),
   x_adj[j] = sum over i >= j of y_adj[i] = T - excl[j], T the total of y_adj and excl its EXCLUSIVE scan;
   for y = exclusive-scan(x), x_adj[j] = sum over i > j of y_adj[i] = T - incl[j].  So the backward is the
   OPPOSITE-mode scan of the adjoint, in place, subtracted from its total.  A :total tot = sum(x) adds
   the sum of tot's adjoints (over the warp / workgroup) to every x_adj, and zeroes tot's adjoint (the
   scan overwrote tot).  The workgroup forms reuse the forward's scratch: the scan ends with a barrier,
   so the reduction after it may write it."
  (let* ((norm (%228-normalize-scan-form form))
         (op (car norm))
         (workgroup-p (string-equal (symbol-name op) "SCAN-WORKGROUP")))
    (destructuring-bind (fn var identity &key mode total local-scratch-vec) (cdr norm)
      (declare (ignore identity))
      (unless (and (consp fn) (symbolp (car fn)) (string-equal (symbol-name (car fn)) "FUNCTION")
                   (symbolp (second fn)) (string= (symbol-name (second fn)) "+"))
        (%228-fail "~(~a~): autodiff is supported only for the + scan.  The adjoint of a sum scan is a sum scan in the opposite direction, exact and needing nothing from the forward pass; a min / max scan would route each adjoint to the lane that supplied the running extreme, which the forward pass does not record, and another binop needs its partial derivatives at every step.  Use #'+, or skip --differentiate for this kernel."
                   op))
      (unless (and var (symbolp var))
        (return-from %228-vjp-scan nil))
      (let* ((local-adj (getf ctx :local-adj))
             (vadj (funcall local-adj var))
             (tadj (and total (funcall local-adj total)))
             (pkg (or (symbol-package op) (find-package :crisp-language)))
             (red (intern (if workgroup-p "REDUCE-WORKGROUP" "REDUCE-WARP") pkg))
             (opposite (if (eq mode :exclusive) :inclusive :exclusive))
             (skeys (when workgroup-p (list :local-scratch-vec local-scratch-vec)))
             (ty (gensym "SCAN-TY"))
             (tb (gensym "SCAN-TB")))
        (log:debug "228 VJP ~a (~s): ~a <- ~s scan of ~a~@[, plus the total's adjoint ~a~]"
                   op mode vadj opposite vadj tadj)
        `(let ((,ty 0.0))
           (,op ,fn ,vadj 0.0 ,opposite :total ,ty ,@skeys)
           (set! ,vadj (- ,ty ,vadj))
           ,@(when total
               `((let ((,tb ,tadj))
                   (,red ,fn ,tb 0.0 ,@skeys)
                   (set! ,vadj (+ ,vadj ,tb))
                   (set! ,tadj 0.0)))))))))

;; src/autodiff.lisp
(eval-when (:load-toplevel :execute)
  (register-vjp "SCAN-WARP" (function %228-vjp-scan))
  (register-vjp "SCAN-WORKGROUP" (function %228-vjp-scan)))

;; src/analysis/ops.lisp -- 228: supersedes the copy above (own %warp-collective-check first)
(defun %228-scan-workgroup-expand (expr)
  "Endeavour 228.  The forward lowering of a canonical (scan-workgroup FN VAR IDENTITY :mode M [:total T]
   :local-scratch-vec S).  Each warp scans itself (scan-warp, same mode) and lane 0 stores the warp's
   total in S[warp]; after a barrier every thread folds the totals of the EARLIER warps, left to right,
   and combines that prefix on the left of its own value -- order kept for a non-commutative FN.  :total
   folds all of S.  The fold is serial over at most (local size / warp) words, read as broadcasts: no
   second-level shuffle scan, so any local size and any FN (a follow-up may scan the totals in a warp).
   A trailing barrier lets the next scan through S (a loop) write it safely.  Its own collective check
   comes first, so a divergent call is refused naming scan-workgroup, not the scan-warp inside."
  (destructuring-bind (op fn var identity &key mode total local-scratch-vec) expr
    (unless local-scratch-vec
      (%228-fail "scan-workgroup: :local-scratch-vec is missing and Crisp could not supply it.  Pass (make-scratch-vector T :match-num-warps-per-workgroup) yourself."))
    (let* ((pkg (or (symbol-package op) (find-package :crisp-language)))
           (sw (intern "SCAN-WARP" pkg))
           (s local-scratch-vec)
           (wt (gensym "SG-WT"))
           (wp (gensym "SG-WP"))
           (acc (gensym "SG-ACC"))
           (j (gensym "SG-J"))
           (k (gensym "SG-K"))
           (wid (gensym "SG-WID"))
           (nw (gensym "SG-NW")))
      `(progn
        (%warp-collective-check :scan-workgroup)
        (let ((,wt ,identity)
             (,wp ,identity)
             (,wid (to-ulong (warp-id)))
             (,nw (/ (get-local-linear-size) (to-ulong (warp-size)))))
         (,sw ,fn ,var ,identity :mode ,mode :total ,wt)
         (when-thread-in-warp-is 0
           (set! (~ ,s ,wid) ,wt))
         (sync-workgroup)
         (dotimes (,j ,wid)
           (set! ,wp ,(%175-apply-binop fn wp `(~ ,s ,j))))
         (set! ,var ,(%175-apply-binop fn wp var))
         ,@(when total
             `((let ((,acc ,identity))
                 (dotimes (,k ,nw)
                   (set! ,acc ,(%175-apply-binop fn acc `(~ ,s ,k))))
                 (set! ,total ,acc))))
         (sync-workgroup)
         (compiler-no-op))))))


;; src/macros.lisp -- BUG 100's list, plus the scans (endeavour 228): a scan rewrites its variable in place,
;; so the backward's primal replay must re-run it (spec 34: a nonlinear use got the PRE-scan value, 40.3
;; against 873.58).  The replayed statement keeps its :total, so the replay rewrites the total too.
(defparameter *ad-versioned-reductions* '("REDUCE-WARP" "REDUCE-WORKGROUP" "SCAN-WARP" "SCAN-WORKGROUP")
  "BUG 100.  The in-place reductions whose result the backward's primal replay re-runs: the
   all-reduces, which touch nothing but the variable and their scratch.  Endeavour 228: and the scans
   (their variable, and any :total, which the replayed statement rewrites).")

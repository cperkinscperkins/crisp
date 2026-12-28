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

;;;; ===========================================================================================
;;;; Endeavour 228, step 3 -- scan-vec: a whole-vector scan over a per-workgroup look-back.
;;;;   (scan-vec FN VEC IDENTITY OUT [:inclusive | :exclusive] &key reverse)
;;;; reduce-vec's argument order (D4); OUT may be VEC (in place).  Any associative FN (D6): every level
;;;; combines earlier elements on the LEFT.  Design: tests/spec/228-scan/scan.md, "Step 3".
;;;; ANALYZED, not a macro, so the autodiff walk sees the form and its VJP applies; Pass 1 scans the
;;;; same expansion (scan-operator below), so the look-back's scratch reaches the kernel signature.
;;;; ===========================================================================================

;; src/analysis/ops.lisp
(defun %228-scan-vec-bool (v key)
  "Endeavour 228.  The compile-time boolean V given for scan-vec's KEY: T for t / true, NIL for nil /
   false.  Anything else is refused -- the key picks the lowering, so it cannot be a run-time value."
  (cond ((null v) nil)
        ((and (symbolp v) (member (symbol-name v) '("T" "TRUE") :test #'string=)) t)
        ((and (symbolp v) (member (symbol-name v) '("NIL" "FALSE") :test #'string=)) nil)
        (t (%228-fail "scan-vec: ~s ~s must be t or nil, written in the source.  It decides the lowering, so a value computed at run time cannot choose it."
                      key v))))

;; src/analysis/ops.lisp
(defun %228-normalize-scan-vec-form (expr)
  "Endeavour 228, step 3.  scan-vec form EXPR in its canonical shape,
     (SCAN-VEC FN VEC IDENTITY OUT :mode M :reverse R :%accumulate A),
   M :inclusive or :exclusive, R and A T or NIL.  The optional bare mode word after OUT becomes :mode
   (D2).  :%accumulate is internal -- scan-vec's VJP emits it, OUT[i] += the scan, by atomic-add! -- and
   is refused in user source only by not being documented.  Idempotent.  Owns the argument refusals:
   VEC and OUT name vectors, the mode is one of the two words, the keys come in pairs from the set."
  (let ((keys '(:mode :reverse :%accumulate)))
    (when (< (length expr) 5)
      (%228-fail "scan-vec takes a function, a vector, an identity and an output vector: (scan-vec #'+ a 0.0 out), or (scan-vec #'+ a 0.0 a) in place.  Got ~s."
                 expr))
    (destructuring-bind (fn vec identity out &rest tail) (cdr expr)
      (dolist (v (list vec out))
        (unless (and v (symbolp v) (not (keywordp v)))
          (%228-fail "scan-vec: ~s is not a vector.  scan-vec reads a vector and writes the scan into an output vector, each named: (scan-vec #'+ a 0.0 out)."
                     v)))
      (let ((mode nil))
        (when (and tail (keywordp (first tail)) (not (member (first tail) keys)))
          (if (member (first tail) '(:inclusive :exclusive))
              (setf mode (pop tail))
              (%228-fail "scan-vec: ~s is not a scan mode.  After the output vector the mode is :inclusive or :exclusive (inclusive when left out), then the key :reverse."
                         (first tail))))
        (unless (evenp (length tail))
          (%228-fail "scan-vec: the keys after the output vector come in pairs (:reverse t), got ~s." tail))
        (loop for (k nil) on tail by #'cddr
              do (unless (member k keys)
                   (%228-fail "scan-vec: ~s is not one of its keys.  The mode (:inclusive or :exclusive) follows the output vector, then :reverse t for a scan from the end."
                              k)))
        (let ((m (or mode (getf tail :mode) :inclusive)))
          (unless (member m '(:inclusive :exclusive))
            (%228-fail "scan-vec: the mode is :inclusive or :exclusive, not ~s." m))
          `(,(car expr) ,fn ,vec ,identity ,out :mode ,m
            :reverse ,(%228-scan-vec-bool (getf tail :reverse) :reverse)
            :%accumulate ,(%228-scan-vec-bool (getf tail :%accumulate) :%accumulate)))))))

;; src/analysis/ops.lisp
(defun %228-look-back-workgroup-form (fn total identity tile lid)
  "Endeavour 228, step 3.  The per-WORKGROUP decoupled look-back, any binop: a form whose value, in
   every thread, is FN folded over the TOTALs of the workgroups whose ticket is below TILE (IDENTITY for
   tile 0), earlier tiles on the LEFT.  TOTAL is workgroup-uniform; TILE is the workgroup's
   ordered-workgroup-id (so every tile waited on has started); LID the local linear id.
   Endeavour 201's status word and epoch, one word per WORKGROUP (:match-num-workgroups) rather than
   per thread: word = (tag << 32) | bits(value), tag = epoch*4+1 for a tile's AGGREGATE, epoch*4+2 for
   its INCLUSIVE prefix.  Thread 0 publishes, walks back, publishes its inclusive prefix and broadcasts
   the exclusive one through a local cell; the barrier after makes the call site refuse divergence.
   Relaunch: the LAST tile's thread 0 bumps the epoch after publishing.  By then every tile has read it:
   each tile reads the epoch before it publishes anything, and the last tile's walk ended on an
   inclusive word whose own walk ended on an earlier one, down to tile 0 -- every tile in between
   published an aggregate.  32-bit values (uint, int, float), through 201's %lbs-to-bits / -from-bits."
  `(let ((scan-vec-status    (make-scratch-vector ulong :match-num-workgroups :address-space :global))
         (scan-vec-epoch     (make-scratch-cell uint :address-space :global))
         (scan-vec-broadcast (make-scratch-cell uint))
         (%sv-lb-nt (* (get-num-groups 0) (get-num-groups 1) (get-num-groups 2)))
         (%sv-lb-ex ,identity))
     (when (= ,lid 0ul)
       (let ((%sv-lb-epoch (atomic-load (~ scan-vec-epoch)))
             (%sv-lb-tag-a (to-ulong (+ (* %sv-lb-epoch 4u) 1u)))
             (%sv-lb-tag-i (to-ulong (+ (* %sv-lb-epoch 4u) 2u)))
             (%sv-lb-acc   ,identity))
         (if (= ,tile 0ul)
             (atomic-store! (~ scan-vec-status ,tile)
                            (logior (ash %sv-lb-tag-i 32) (to-ulong (%lbs-to-bits ,total))))
             (let ((%sv-lb-pt   (- ,tile 1ul))
                   (%sv-lb-done 0u))
               (atomic-store! (~ scan-vec-status ,tile)
                              (logior (ash %sv-lb-tag-a 32) (to-ulong (%lbs-to-bits ,total))))
               (%while (= %sv-lb-done 0u)
                 (let ((%sv-lb-w   (atomic-load (~ scan-vec-status %sv-lb-pt)))
                       (%sv-lb-tag (ash %sv-lb-w -32))
                       (%sv-lb-c   (%lbs-from-bits ,total (to-uint (logand %sv-lb-w 4294967295ul)))))
                   (when (= %sv-lb-tag %sv-lb-tag-i)
                     (set! %sv-lb-acc ,(%175-apply-binop fn '%sv-lb-c '%sv-lb-acc))
                     (set! %sv-lb-done 1u))
                   (when (= %sv-lb-tag %sv-lb-tag-a)
                     (set! %sv-lb-acc ,(%175-apply-binop fn '%sv-lb-c '%sv-lb-acc))
                     (set! %sv-lb-pt (- %sv-lb-pt 1ul)))))
               (atomic-store! (~ scan-vec-status ,tile)
                              (logior (ash %sv-lb-tag-i 32)
                                      (to-ulong (%lbs-to-bits ,(%175-apply-binop fn '%sv-lb-acc total)))))))
         (set! (~ scan-vec-broadcast) (%lbs-to-bits %sv-lb-acc))
         (when (= ,tile (- %sv-lb-nt 1ul))
           (atomic-add! (~ scan-vec-epoch) 1u))))
     (sync-workgroup)
     (set! %sv-lb-ex (%lbs-from-bits ,total (~ scan-vec-broadcast)))
     %sv-lb-ex))

;; src/analysis/ops.lisp
(defun %228-scan-vec-expand (norm)
  "Endeavour 228, step 3.  The lowering of normalized scan-vec form NORM (S1-S2 of scan.md).  N
   elements, NT workgroups of L threads.  The workgroup holding ticket TK (ordered-workgroup-id) owns
   the chunk [TK*C, min((TK+1)*C, N)), C = ceil(N/NT); its thread LID owns the run of R = ceil(C/L)
   elements starting at TK*C + LID*R, clipped to the chunk.  Then:
     1. fold the run in order -> the thread's aggregate;
     2. scan-workgroup the aggregates, :exclusive with :total -> the thread's prefix in the workgroup;
     3. look back over earlier workgroups' totals -> the workgroup's prefix P;
     4. walk the run again from fn(P, the thread's prefix), writing OUT.
   Positions are in SCAN order; :reverse maps position j to element N-1-j (flip-scan-flip).  Each
   element is read and written by one thread, so OUT may be VEC.  :%accumulate (the VJP's) adds the
   scan into OUT with atomic-add! instead of storing it.  Deterministic names -- never gensyms -- so
   Pass 1 and Pass 2 see the same scratch bindings."
  (destructuring-bind (op fn vec identity out &key mode reverse %accumulate) norm
    (declare (ignore op))
    (flet ((elem (j) (if reverse `(- (- %sv-n 1ul) ,j) j))
           (apply-fn (a b) (%175-apply-binop fn a b)))
      (let* ((store (lambda (j v)
                      (if %accumulate
                          `(atomic-add! (~ ,out ,(elem j)) ,v)
                          `(set! (~ ,out ,(elem j)) ,v))))
             (step-body
               (if (eq mode :exclusive)
                   `(,(funcall store '%sv-j '%sv-run)
                     (set! %sv-run ,(apply-fn '%sv-run '%sv-x)))
                   `((set! %sv-run ,(apply-fn '%sv-run '%sv-x))
                     ,(funcall store '%sv-j '%sv-run)))))
        `(progn
           (%warp-collective-check :scan-vec)
           (let ((%sv-tk  (ordered-workgroup-id))
                 (%sv-n   (length~ ,vec))
                 (%sv-nt  (* (get-num-groups 0) (get-num-groups 1) (get-num-groups 2)))
                 (%sv-l   (get-local-linear-size))
                 (%sv-lid (get-local-linear-id))
                 (%sv-c   (/ (+ %sv-n (- %sv-nt 1ul)) %sv-nt))
                 (%sv-r   (/ (+ %sv-c (- %sv-l 1ul)) %sv-l))
                 (%sv-cs  (* %sv-tk %sv-c))
                 (%sv-ce  (if (< (+ %sv-cs %sv-c) %sv-n) (+ %sv-cs %sv-c) %sv-n))
                 (%sv-s   (+ %sv-cs (* %sv-lid %sv-r)))
                 (%sv-e   (if (< (+ %sv-s %sv-r) %sv-ce) (+ %sv-s %sv-r) %sv-ce))
                 (%sv-agg ,identity)
                 (%sv-wt  ,identity))
             ;; 1. the run's aggregate, in order
             (dotimes (%sv-k %sv-r)
               (let ((%sv-j (+ %sv-s (to-ulong %sv-k))))
                 (when (< %sv-j %sv-e)
                   (set! %sv-agg ,(apply-fn '%sv-agg `(~ ,vec ,(elem '%sv-j)))))))
             ;; 2. the thread's prefix within the workgroup, and the workgroup's total
             (scan-workgroup ,fn %sv-agg ,identity :exclusive :total %sv-wt)
             ;; 3. the workgroup's prefix over the earlier workgroups; 4. the run, written
             (let ((%sv-p ,(%228-look-back-workgroup-form fn '%sv-wt identity '%sv-tk '%sv-lid)))
               (let ((%sv-run ,(apply-fn '%sv-p '%sv-agg)))
                 (dotimes (%sv-k %sv-r)
                   (let ((%sv-j (+ %sv-s (to-ulong %sv-k))))
                     (when (< %sv-j %sv-e)
                       (let ((%sv-x (~ ,vec ,(elem '%sv-j))))
                         ,@step-body)))))))
           (compiler-no-op))))))

;; src/analysis/ops.lisp
(defun %228-scan-vec-check-types (norm env context location)
  "Endeavour 228, step 3.  Refuses a scan-vec whose VEC or OUT is not a vector, whose element types
   differ from the identity's, or whose type is not 32 bits (the look-back carries one value with a
   32-bit tag in a 64-bit status word, D4)."
  (destructuring-bind (op fn vec identity out &rest keys) norm
    (declare (ignore op fn keys))
    (let ((ity (resolve-type-alias
                (get-single-value-type (analyze-expression identity env context location)))))
      (unless (and (symbolp ity) (member (symbol-name ity) '("UINT" "INT" "FLOAT") :test #'string=))
        (%228-fail "scan-vec: the identity ~s is ~a.  scan-vec scans 32-bit uint, int or float elements -- the look-back carries each workgroup's total with a 32-bit tag in one 64-bit status word.  64-bit elements are a follow-up."
                   identity ity))
      (dolist (v (remove-duplicates (list vec out)))
        (let* ((vt (semantic-node-type (analyze-expression v env context location)))
               (rank (%get-tensor-arity vt)))
          (unless (eql rank 1)
            (%228-fail "scan-vec: ~s must be a vector (a rank-1 tensor), but its type ~s ~a."
                       v vt (if rank (format nil "has rank ~d" rank) "is not a tensor")))
          (let ((et (resolve-type-alias (semantic-node-type
                                         (analyze-expression `(~ ,v 0) env context location)))))
            (log:debug "228 scan-vec: ~s is ~s, elements ~s; identity ~s" v vt et ity)
            (unless (and (symbolp et) (string-equal (symbol-name et) (symbol-name ity)))
              (%228-fail "scan-vec: the elements of ~s are ~a but the identity ~s is ~a.  The identity must have the element type -- write it as a ~a."
                         v et identity ity et))))))))

;; src/analysis/ops.lisp
(defun %228-analyze-scan-vec (expr env context location)
  "Endeavour 228, step 3.  Analyzer for scan-vec: normalizes the form, checks its types, analyzes its
   lowering (%228-scan-vec-expand)."
  (let ((norm (%228-normalize-scan-vec-form expr)))
    (log:debug "228 scan-vec: ~s -> ~s" expr norm)
    (%228-scan-vec-check-types norm env context location)
    (analyze-expression (%228-scan-vec-expand norm) env context location)))

;; src/analysis/ops.lisp -- supersedes the step-2 copy above (adds SCAN-VEC)
(defun register-228-scan-analyzers ()
  "Endeavour 228.  Registers scan-warp, scan-workgroup and scan-vec under both packages, by name (as the
   175 reductions are).  Called at the end of register-ops-analyzers."
  (dolist (pkg (list (find-package :crisp.compiler) (find-package :crisp-language)))
    (when pkg
      (setf (gethash (intern "SCAN-WARP" pkg) *expression-analyzers*) '%228-analyze-scan-warp
            (gethash (intern "SCAN-WORKGROUP" pkg) *expression-analyzers*) '%228-analyze-scan-workgroup
            (gethash (intern "SCAN-VEC" pkg) *expression-analyzers*) '%228-analyze-scan-vec))))

;; src/analysis/ops.lisp -- Pass 1: a scan-vec is scanned as its lowering, so the look-back's and the
;; ticket's scratch (and the inner scan-workgroup's implicit scratch) become implicit kernel arguments.
(macrolet ((def-228-scan-vec-scanners ()
             `(progn
                ,@(loop for pkg in '(:crisp.compiler :crisp-language)
                        collect `(defmethod scan-operator ((op (eql (intern "SCAN-VEC" (find-package ,pkg)))) args)
                                   (let ((norm (ignore-errors (%228-normalize-scan-vec-form (cons op args)))))
                                     (if norm
                                         (scan-form (%228-scan-vec-expand norm))
                                         (call-next-method))))))))
  (def-228-scan-vec-scanners))

;; src/codegen.lisp -- supersedes the step-2 copy above (adds SCAN-VEC)
(defparameter *warp-collective-operator-names*
  '("SHUFFLE" "SHUFFLE-UP" "SHUFFLE-DOWN" "SHUFFLE-XOR"
    "REDUCE-WARP" "REDUCE-WORKGROUP"
    "WARP-BALLOT" "WARP-ANY?" "WARP-ALL?"
    "SCAN-WARP" "SCAN-WORKGROUP" "SCAN-VEC")
  "Operators whose correctness depends on the warp width the kernel actually runs at.
   reduce-warp and reduce-workgroup are listed as well as the raw shuffles: they are the forms a
   user writes, and listing them means the scan works whether or not they have been expanded.
   Endeavour 212: the votes -- a ballot's bits are lane positions, and any? / all? count the lanes.
   Endeavour 228: scan-warp / scan-workgroup / scan-vec.")

;; src/autodiff.lisp
(defun %228-vjp-scan-vec (form ctx)
  "Endeavour 228, step 3 (S4).  VJP of (scan-vec #'+ VEC IDENTITY OUT mode :reverse R), + only.  An
   inclusive scan's out[i] sums x[j] for j <= i (in scan order), so x_adj[j] sums out_adj[i] for i >= j:
   the same-mode scan of OUT_GRAD in the OTHER direction (exclusive likewise, i > j).  Emitted as
     (scan-vec #'+ OUT_GRAD 0.0 VEC_GRAD mode :reverse (not R) :%accumulate t)
   -- added into VEC_GRAD by atomic-add!, as every other read of an input adds its adjoint.  Linear:
   nothing of the forward is needed, so the backward kernel never waits on a forward look-back.
   Refused in place (VEC = OUT: the input's values are gone, and an input may not be written) and for a
   VEC that is not a kernel input or an OUT that is not an output."
  (let ((norm (%228-normalize-scan-vec-form form)))
    (destructuring-bind (op fn vec identity out &key mode reverse %accumulate) norm
      (declare (ignore identity %accumulate))
      (unless (and (consp fn) (symbolp (car fn)) (string-equal (symbol-name (car fn)) "FUNCTION")
                   (symbolp (second fn)) (string= (symbol-name (second fn)) "+"))
        (%228-fail "scan-vec: autodiff is supported only for the + scan.  The adjoint of a sum scan is a sum scan in the opposite direction, exact and needing nothing from the forward pass; a min / max scan would route each adjoint to the element that supplied the running extreme, which the forward pass does not record, and another binop needs its partial derivatives at every step.  Use #'+, or skip --differentiate for this kernel."))
      (let ((inputs (getf ctx :inputs))
            (outputs (getf ctx :outputs)))
        (log:debug "228 VJP scan-vec ~s -> ~s: inputs ~s outputs ~s" vec out inputs outputs)
        (when (eq vec out)
          (%228-fail "scan-vec: an in-place scan (~s into itself) is not differentiable.  Its input values are overwritten, and a kernel's inputs may not be written.  Scan into a separate output vector: (scan-vec #'+ ~s 0.0 out)."
                     vec vec))
        (unless (member out outputs)
          (%228-fail "scan-vec: ~s is not an output of the kernel, so its gradient is unknown.  Under --differentiate scan-vec reads a kernel input and writes a kernel output." out))
        (unless (member vec inputs)
          (log:debug "228 VJP scan-vec: ~s is not a differentiable input -- inert" vec)
          (return-from %228-vjp-scan-vec :inert))
        (let* ((pkg (or (symbol-package vec) (find-package :crisp-language)))
               (grad (lambda (s) (intern (format nil "~A_GRAD" (symbol-name s)) (or (symbol-package s) pkg))))
               (bwd `(,op ,fn ,(funcall grad out) 0.0 ,(funcall grad vec) ,mode
                          :reverse ,(not reverse) :%accumulate t)))
          (log:debug "228 VJP scan-vec: ~s" bwd)
          bwd)))))

;; src/autodiff.lisp
(eval-when (:load-toplevel :execute)
  (register-vjp "SCAN-VEC" (function %228-vjp-scan-vec)))

;;;; Endeavour 228, step 3 -- fixes after the first spec run.

;; src/analysis/ops.lisp -- supersedes the copy above: the scanned variable is scan-vec-agg, not %sv-agg -- the
;; inner scan-workgroup's implicit scratch is named after it, and the hoists print that name as a C++ identifier.
(defun %228-scan-vec-expand (norm)
  "Endeavour 228, step 3.  The lowering of normalized scan-vec form NORM (S1-S2 of scan.md).  N
   elements, NT workgroups of L threads.  The workgroup holding ticket TK (ordered-workgroup-id) owns
   the chunk [TK*C, min((TK+1)*C, N)), C = ceil(N/NT); its thread LID owns the run of R = ceil(C/L)
   elements starting at TK*C + LID*R, clipped to the chunk.  Then:
     1. fold the run in order -> the thread's aggregate;
     2. scan-workgroup the aggregates, :exclusive with :total -> the thread's prefix in the workgroup;
     3. look back over earlier workgroups' totals -> the workgroup's prefix P;
     4. walk the run again from fn(P, the thread's prefix), writing OUT.
   Positions are in SCAN order; :reverse maps position j to element N-1-j (flip-scan-flip).  Each
   element is read and written by one thread, so OUT may be VEC.  :%accumulate (the VJP's) adds the
   scan into OUT with atomic-add! instead of storing it.  Deterministic names -- never gensyms -- so
   Pass 1 and Pass 2 see the same scratch bindings."
  (destructuring-bind (op fn vec identity out &key mode reverse %accumulate) norm
    (declare (ignore op))
    (flet ((elem (j) (if reverse `(- (- %sv-n 1ul) ,j) j))
           (apply-fn (a b) (%175-apply-binop fn a b)))
      (let* ((store (lambda (j v)
                      (if %accumulate
                          `(atomic-add! (~ ,out ,(elem j)) ,v)
                          `(set! (~ ,out ,(elem j)) ,v))))
             (step-body
               (if (eq mode :exclusive)
                   `(,(funcall store '%sv-j '%sv-run)
                     (set! %sv-run ,(apply-fn '%sv-run '%sv-x)))
                   `((set! %sv-run ,(apply-fn '%sv-run '%sv-x))
                     ,(funcall store '%sv-j '%sv-run)))))
        `(progn
           (%warp-collective-check :scan-vec)
           (let ((%sv-tk  (ordered-workgroup-id))
                 (%sv-n   (length~ ,vec))
                 (%sv-nt  (* (get-num-groups 0) (get-num-groups 1) (get-num-groups 2)))
                 (%sv-l   (get-local-linear-size))
                 (%sv-lid (get-local-linear-id))
                 (%sv-c   (/ (+ %sv-n (- %sv-nt 1ul)) %sv-nt))
                 (%sv-r   (/ (+ %sv-c (- %sv-l 1ul)) %sv-l))
                 (%sv-cs  (* %sv-tk %sv-c))
                 (%sv-ce  (if (< (+ %sv-cs %sv-c) %sv-n) (+ %sv-cs %sv-c) %sv-n))
                 (%sv-s   (+ %sv-cs (* %sv-lid %sv-r)))
                 (%sv-e   (if (< (+ %sv-s %sv-r) %sv-ce) (+ %sv-s %sv-r) %sv-ce))
                 (scan-vec-agg ,identity)
                 (%sv-wt  ,identity))
             ;; 1. the run's aggregate, in order
             (dotimes (%sv-k %sv-r)
               (let ((%sv-j (+ %sv-s (to-ulong %sv-k))))
                 (when (< %sv-j %sv-e)
                   (set! scan-vec-agg ,(apply-fn 'scan-vec-agg `(~ ,vec ,(elem '%sv-j)))))))
             ;; 2. the thread's prefix within the workgroup, and the workgroup's total
             (scan-workgroup ,fn scan-vec-agg ,identity :exclusive :total %sv-wt)
             ;; 3. the workgroup's prefix over the earlier workgroups; 4. the run, written
             (let ((%sv-p ,(%228-look-back-workgroup-form fn '%sv-wt identity '%sv-tk '%sv-lid)))
               (let ((%sv-run ,(apply-fn '%sv-p 'scan-vec-agg)))
                 (dotimes (%sv-k %sv-r)
                   (let ((%sv-j (+ %sv-s (to-ulong %sv-k))))
                     (when (< %sv-j %sv-e)
                       (let ((%sv-x (~ ,vec ,(elem '%sv-j))))
                         ,@step-body)))))))
           (compiler-no-op))))))

;; src/analysis/ops.lisp -- supersedes the copy above: the element type is checked FIRST, so a double vector is
;; refused for being 64-bit rather than for its identity (0.0 reads as a float).
(defun %228-scan-vec-check-types (norm env context location)
  "Endeavour 228, step 3.  Refuses a scan-vec whose VEC or OUT is not a vector, whose elements are not
   32 bits (the look-back carries one value with a 32-bit tag in a 64-bit status word, D4), or whose
   element types differ from the identity's."
  (destructuring-bind (op fn vec identity out &rest keys) norm
    (declare (ignore op fn keys))
    (let ((ity (resolve-type-alias
                (get-single-value-type (analyze-expression identity env context location)))))
      (dolist (v (remove-duplicates (list vec out)))
        (let* ((vt (semantic-node-type (analyze-expression v env context location)))
               (rank (%get-tensor-arity vt)))
          (unless (eql rank 1)
            (%228-fail "scan-vec: ~s must be a vector (a rank-1 tensor), but its type ~s ~a."
                       v vt (if rank (format nil "has rank ~d" rank) "is not a tensor")))
          (let ((et (resolve-type-alias (semantic-node-type
                                         (analyze-expression `(~ ,v 0) env context location)))))
            (log:debug "228 scan-vec: ~s is ~s, elements ~s; identity ~s" v vt et ity)
            (unless (and (symbolp et) (member (symbol-name et) '("UINT" "INT" "FLOAT") :test #'string=))
              (%228-fail "scan-vec: the elements of ~s are ~a.  scan-vec scans 32-bit uint, int or float elements -- the look-back carries each workgroup's total with a 32-bit tag in one 64-bit status word.  64-bit elements are a follow-up."
                         v et))
            (unless (and (symbolp ity) (string-equal (symbol-name et) (symbol-name ity)))
              (%228-fail "scan-vec: the elements of ~s are ~a but the identity ~s is ~a.  The identity must have the element type -- write it as a ~a."
                         v et identity ity et))))))))

;;;; ===========================================================================================
;;;; Endeavour 228, step 4 -- reduce-segments: one reduction per CSR segment.
;;;;   (reduce-segments FN VALS OFFSETS IDENTITY OUT &key strategy)
;;;; out[s] = FN folded LEFT TO RIGHT over vals[offsets[s] .. offsets[s+1]), IDENTITY when empty, for
;;;; s < (length~ offsets) - 1.  Any associative FN (D6): the in-segment combine is a scan's :total, never
;;;; reduce-warp's butterfly.  Strategies :thread / :warp / :workgroup (one segment per worker, the
;;;; workers striding over the segments) and :auto (picked at run time by N/S).  Design: scan.md, "Step 4".
;;;; ANALYZED, not a macro: the autodiff walk sees the form and its VJP applies; Pass 1 scans the same
;;;; expansion (scan-operator below), so the :workgroup path's implicit scratch reaches the signature.
;;;; ===========================================================================================

;; src/analysis/ops.lisp
(defparameter *228-segment-items-per-lane* 4
  "Endeavour 228, step 4.  K: the consecutive elements one lane folds per round in reduce-segments'
   :warp and :workgroup strategies.  A round covers warp-size * K consecutive elements, so it stays a
   coalesced span while each lane's K stay in order.  Provisional; tuned in step 6.")

;; src/analysis/ops.lisp
(defparameter *228-segment-auto-thresholds* '(4 1024)
  "Endeavour 228, step 4 (R3).  reduce-segments :auto, by the AVERAGE segment length N/S at run time:
   :thread up to the first, :warp up to the second, :workgroup above.  Provisional; tuned in step 6.")

;; src/analysis/ops.lisp
(defun %228-normalize-reduce-segments-form (expr)
  "Endeavour 228, step 4.  reduce-segments form EXPR in its canonical shape,
     (REDUCE-SEGMENTS FN VALS OFFSETS IDENTITY OUT :strategy S :%broadcast B),
   S one of :auto :thread :warp :workgroup (default :auto), B T or NIL.  :%broadcast is internal --
   the VJP emits it: OUT[j] += VALS[s] for every j of segment s, by atomic-add! (VALS then holds one
   value per SEGMENT, OUT one per element).  Idempotent.  Owns the argument refusals: VALS, OFFSETS and
   OUT name vectors, the keys come in pairs from the set, the strategy is a literal one of the four, OUT
   is neither VALS nor OFFSETS."
  (let ((keys '(:strategy :%broadcast)))
    (when (< (length expr) 6)
      (%228-fail "reduce-segments takes a function, a values vector, an offsets vector, an identity and an output vector: (reduce-segments #'+ vals offsets 0.0 out).  Got ~s."
                 expr))
    (destructuring-bind (fn vals offsets identity out &rest tail) (cdr expr)
      (dolist (v (list vals offsets out))
        (unless (and v (symbolp v) (not (keywordp v)))
          (%228-fail "reduce-segments: ~s is not a vector.  reduce-segments reads a values vector and an offsets vector and writes one result per segment into an output vector, each named: (reduce-segments #'+ vals offsets 0.0 out)."
                     v)))
      (unless (evenp (length tail))
        (%228-fail "reduce-segments: the keys after the output vector come in pairs (:strategy :warp), got ~s." tail))
      (loop for (k nil) on tail by #'cddr
            do (unless (member k keys)
                 (%228-fail "reduce-segments: ~s is not one of its keys.  Its one key is :strategy -- :auto (the default), :thread, :warp or :workgroup."
                            k)))
      (let ((s (or (getf tail :strategy) :auto))
            (b (%228-scan-vec-bool (getf tail :%broadcast) :%broadcast)))
        (unless (member s '(:auto :thread :warp :workgroup))
          (%228-fail "reduce-segments: the strategy is :auto, :thread, :warp or :workgroup, written in the source (it picks the lowering), not ~s."
                     s))
        (unless b
          (when (eq out vals)
            (%228-fail "reduce-segments: the output ~s is also the values vector.  Another worker may still be reading the element a result is written over -- write the results into a separate vector of one element per segment."
                       out)))
        (when (eq out offsets)
          (%228-fail "reduce-segments: the output ~s is also the offsets vector.  Write the results into a separate vector of one element per segment."
                     out))
        `(,(car expr) ,fn ,vals ,offsets ,identity ,out :strategy ,s :%broadcast ,b)))))

;; src/analysis/ops.lisp
(defun %228-int-literal (n suffix)
  "Endeavour 228, step 4.  The Crisp integer literal N with SUFFIX (\"u\", \"ul\") as the symbol the reader
   makes of it -- 4ul is a symbol, not a string -- interned in crisp.compiler like the literals written
   in the overlay's own backquotes."
  (intern (string-upcase (format nil "~d~a" n suffix)) (find-package :crisp.compiler)))

;; src/analysis/ops.lisp
(defun %228-ceil-div-form (a b)
  "Endeavour 228, step 4.  The ulong form ceil(A / B), B > 0."
  `(/ (+ ,a (- ,b 1ul)) ,b))

;; src/analysis/ops.lisp
(defun %228-segment-bounds-bindings (offsets s warp-broadcast-p)
  "Endeavour 228, step 4.  Let bindings of %rs-b and %rs-e, segment S's [begin, end) from OFFSETS as
   ulong, the end clamped to at least the begin (a decreasing pair is an empty segment rather than a
   ~2^64-trip loop).  WARP-BROADCAST-P wraps the two reads in to-warp-uniform: a read at a warp-uniform
   index is only :unknown to the uniformity analysis (semantic-aref), so the :warp path's round loop
   would otherwise be refused around its scan-warp.  One ulong shuffle pair per segment."
  (let ((rb `(to-ulong (~ ,offsets ,s)))
        (re `(to-ulong (~ ,offsets (+ ,s 1ul)))))
    `((%rs-b  ,(if warp-broadcast-p `(to-warp-uniform ,rb) rb))
      (%rs-e0 ,(if warp-broadcast-p `(to-warp-uniform ,re) re))
      (%rs-e  (if (> %rs-e0 %rs-b) %rs-e0 %rs-b)))))

;; src/analysis/ops.lisp
(defun %228-segment-round-form (fn vals identity base-form end acc)
  "Endeavour 228, step 4.  One round of a warp folding a run: lane l folds its K consecutive elements
   from BASE-FORM (its own start, below END only), then scan-warp's :total combines the lanes IN LANE
   ORDER and the round's total is folded into ACC on the right.  Every lane runs the scan-warp (the
   element guard is around the loads only)."
  `(let ((%rs-base ,base-form)
         (%rs-x ,identity)
         (%rs-t ,identity))
     (dotimes (%rs-q ,*228-segment-items-per-lane*)
       (let ((%rs-j (+ %rs-base (to-ulong %rs-q))))
         (when (< %rs-j ,end)
           (set! %rs-x ,(%175-apply-binop fn '%rs-x `(~ ,vals %rs-j))))))
     (scan-warp ,fn %rs-x ,identity :inclusive :total %rs-t)
     (set! ,acc ,(%175-apply-binop fn acc '%rs-t))))

;; src/analysis/ops.lisp
(defun %228-segments-thread-form (fn vals offsets identity out)
  "Endeavour 228, step 4.  reduce-segments :thread: global thread T reduces segments T, T + NT*L, ...
   serially, left to right.  No collectives.  Uses the %rs- bindings of %228-reduce-segments-expand."
  `(let ((%rs-nthr (* %rs-nt %rs-l))
         (%rs-me   (+ (* %rs-wg %rs-l) %rs-lid)))
     (dotimes (%rs-k ,(%228-ceil-div-form '%rs-ns '%rs-nthr))
       (let ((%rs-s (+ %rs-me (* (to-ulong %rs-k) %rs-nthr))))
         (when (< %rs-s %rs-ns)
           (let (,@(%228-segment-bounds-bindings offsets '%rs-s nil)
                 (%rs-acc ,identity))
             (dotimes (%rs-i (- %rs-e %rs-b))
               (set! %rs-acc ,(%175-apply-binop fn '%rs-acc `(~ ,vals (+ %rs-b (to-ulong %rs-i))))))
             (set! (~ ,out %rs-s) %rs-acc)))))))

;; src/analysis/ops.lisp
(defun %228-segments-warp-form (fn vals offsets identity out)
  "Endeavour 228, step 4.  reduce-segments :warp: global warp G (workgroup-linear-id * warps + warp-id)
   reduces segments G, G + total warps, ...  Each segment in rounds of warp-size*K consecutive
   elements (%228-segment-round-form); lane 0 writes the result.  The bounds are broadcast with
   to-warp-uniform so the round loop is warp-uniform."
  (let ((k *228-segment-items-per-lane*))
    `(let ((%rs-nwt  (* %rs-nt %rs-nw))
           (%rs-gw   (+ (* %rs-wg %rs-nw) (to-ulong (warp-id))))
           (%rs-lane (to-ulong (warp-lane)))
           (%rs-span (* %rs-w ,(%228-int-literal k "ul"))))
       (dotimes (%rs-k ,(%228-ceil-div-form '%rs-ns '%rs-nwt))
         (let ((%rs-s (+ %rs-gw (* (to-ulong %rs-k) %rs-nwt))))
           (when (< %rs-s %rs-ns)
             (let (,@(%228-segment-bounds-bindings offsets '%rs-s t)
                   (%rs-acc ,identity))
               (dotimes (%rs-r ,(%228-ceil-div-form '(- %rs-e %rs-b) '%rs-span))
                 ,(%228-segment-round-form
                   fn vals identity
                   `(+ %rs-b (* (to-ulong %rs-r) %rs-span) (* %rs-lane ,(%228-int-literal k "ul")))
                   '%rs-e '%rs-acc))
               (when (= %rs-lane 0ul)
                 (set! (~ ,out %rs-s) %rs-acc)))))))))

;; src/analysis/ops.lisp
(defun %228-segments-workgroup-form (fn vals offsets identity out)
  "Endeavour 228, step 4.  reduce-segments :workgroup: workgroup W reduces segments W, W + NT, ...
   Warp w takes the contiguous slice [b + w*PW, b + (w+1)*PW) of the segment (PW = ceil(len / warps)),
   in rounds as :warp does; then ONE scan-workgroup :total over the warp aggregates (lane 0 holds its
   warp's, the other lanes the identity) combines the warps in order, and local thread 0 writes it.
   The scanned variable is reduce-segments-agg: scan-workgroup's implicit scratch is named after it and
   the hoists print that name as a C++ identifier."
  (let ((k *228-segment-items-per-lane*))
    `(let ((%rs-wid  (to-ulong (warp-id)))
           (%rs-lane (to-ulong (warp-lane)))
           (%rs-span (* %rs-w ,(%228-int-literal k "ul"))))
       (dotimes (%rs-k ,(%228-ceil-div-form '%rs-ns '%rs-nt))
         (let ((%rs-s (+ %rs-wg (* (to-ulong %rs-k) %rs-nt))))
           (when (< %rs-s %rs-ns)
             (let (,@(%228-segment-bounds-bindings offsets '%rs-s nil)
                   (%rs-pw  ,(%228-ceil-div-form '(- %rs-e %rs-b) '%rs-nw))
                   (%rs-wb  (+ %rs-b (* %rs-wid %rs-pw)))
                   (%rs-we0 (+ %rs-wb %rs-pw))
                   (%rs-we  (if (< %rs-we0 %rs-e) %rs-we0 %rs-e))
                   (%rs-acc ,identity)
                   (reduce-segments-agg ,identity)
                   (%rs-tot ,identity))
               (dotimes (%rs-r ,(%228-ceil-div-form '%rs-pw '%rs-span))
                 ,(%228-segment-round-form
                   fn vals identity
                   `(+ %rs-wb (* (to-ulong %rs-r) %rs-span) (* %rs-lane ,(%228-int-literal k "ul")))
                   '%rs-we '%rs-acc))
               (set! reduce-segments-agg (if (= %rs-lane 0ul) %rs-acc ,identity))
               (scan-workgroup ,fn reduce-segments-agg ,identity :inclusive :total %rs-tot)
               (when (= %rs-lid 0ul)
                 (set! (~ ,out %rs-s) %rs-tot)))))))))

;; src/analysis/ops.lisp
(defun %228-segments-broadcast-form (src offsets dst)
  "Endeavour 228, step 4 (R5).  The VJP's body: dst[j] += src[s] for every j of segment s, by
   atomic-add!.  The worker (thread, warp or workgroup) is picked by %rs-st, the run-time strategy code
   (0 / 1 / 2), so the backward partitions as the forward did; its WIDTH threads stride over the
   segment.  No collectives (order does not matter: each element receives one value)."
  `(let ((%rs-nwk  (if (= %rs-st 0u) (* %rs-nt %rs-l) (if (= %rs-st 1u) (* %rs-nt %rs-nw) %rs-nt)))
         (%rs-me   (if (= %rs-st 0u) (+ (* %rs-wg %rs-l) %rs-lid)
                       (if (= %rs-st 1u) (+ (* %rs-wg %rs-nw) (to-ulong (warp-id))) %rs-wg)))
         (%rs-wd   (if (= %rs-st 0u) 1ul (if (= %rs-st 1u) %rs-w %rs-l)))
         (%rs-ln   (if (= %rs-st 0u) 0ul (if (= %rs-st 1u) (to-ulong (warp-lane)) %rs-lid))))
     (dotimes (%rs-k ,(%228-ceil-div-form '%rs-ns '%rs-nwk))
       (let ((%rs-s (+ %rs-me (* (to-ulong %rs-k) %rs-nwk))))
         (when (< %rs-s %rs-ns)
           (let (,@(%228-segment-bounds-bindings offsets '%rs-s nil)
                 (%rs-g (~ ,src %rs-s)))
             (dotimes (%rs-i ,(%228-ceil-div-form '(- %rs-e %rs-b) '%rs-wd))
               (let ((%rs-j (+ %rs-b (* (to-ulong %rs-i) %rs-wd) %rs-ln)))
                 (when (< %rs-j %rs-e)
                   (atomic-add! (~ ,dst %rs-j) %rs-g))))))))))

;; src/analysis/ops.lisp
(defun %228-reduce-segments-expand (norm)
  "Endeavour 228, step 4.  The lowering of normalized reduce-segments form NORM (R2-R3, R5 of scan.md).
   Shared bindings (%rs-ns segments, %rs-nt workgroups of %rs-l threads, %rs-wg the workgroup's
   linear id, %rs-nw warps of %rs-w lanes), then the strategy's body.  :auto computes the strategy code
   %rs-st at run time from N = (length~ vals) -- of OUT when broadcasting, whose OUT is per element --
   against *228-segment-auto-thresholds* and runs one of the three bodies under a uniform condition.
   Deterministic names -- never gensyms -- so Pass 1 and Pass 2 see the same scratch bindings."
  (destructuring-bind (op fn vals offsets identity out &key strategy %broadcast) norm
    (declare (ignore op))
    (destructuring-bind (t1 t2) *228-segment-auto-thresholds*
      (let ((code (ecase strategy (:thread 0) (:warp 1) (:workgroup 2) (:auto nil))))
        `(progn
           (%warp-collective-check :reduce-segments)
           (let ((%rs-no  (length~ ,offsets))
                 (%rs-ns  (if (> %rs-no 0ul) (- %rs-no 1ul) 0ul))
                 (%rs-n   (length~ ,(if %broadcast out vals)))
                 (%rs-nt  (* (get-num-groups 0) (get-num-groups 1) (get-num-groups 2)))
                 (%rs-wg  (+ (get-workgroup-id 0)
                             (* (get-num-groups 0) (+ (get-workgroup-id 1)
                                                      (* (get-num-groups 1) (get-workgroup-id 2))))))
                 (%rs-l   (get-local-linear-size))
                 (%rs-lid (get-local-linear-id))
                 (%rs-w   (to-ulong (warp-size)))
                 (%rs-nw  (/ %rs-l %rs-w))
                 (%rs-st  ,(if code
                               (%228-int-literal code "u")
                               `(if (<= %rs-n (* %rs-ns ,(%228-int-literal t1 "ul"))) 0u
                                    (if (<= %rs-n (* %rs-ns ,(%228-int-literal t2 "ul"))) 1u 2u)))))
             ,@(cond
                 (%broadcast
                  (list (%228-segments-broadcast-form vals offsets out)))
                 (code
                  (list (ecase strategy
                          (:thread    (%228-segments-thread-form fn vals offsets identity out))
                          (:warp      (%228-segments-warp-form fn vals offsets identity out))
                          (:workgroup (%228-segments-workgroup-form fn vals offsets identity out)))))
                 (t
                  `((when (= %rs-st 0u) ,(%228-segments-thread-form fn vals offsets identity out))
                    (when (= %rs-st 1u) ,(%228-segments-warp-form fn vals offsets identity out))
                    (when (= %rs-st 2u) ,(%228-segments-workgroup-form fn vals offsets identity out))))))
           (compiler-no-op))))))

;; src/analysis/ops.lisp
(defun %228-reduce-segments-check-types (norm env context location)
  "Endeavour 228, step 4.  Refuses a reduce-segments whose VALS, OFFSETS or OUT is not a vector, whose
   offsets are not integers, whose VALS / OUT elements differ from the identity's type, or -- for a
   strategy that combines lanes (:warp, :workgroup, :auto) -- whose elements a shuffle cannot move."
  (destructuring-bind (op fn vals offsets identity out &key strategy %broadcast) norm
    (declare (ignore op fn %broadcast))
    (let ((ity (resolve-type-alias
                (get-single-value-type (analyze-expression identity env context location)))))
      (flet ((rank-1 (v what)
               (let* ((vt (semantic-node-type (analyze-expression v env context location)))
                      (rank (%get-tensor-arity vt)))
                 (unless (eql rank 1)
                   (%228-fail "reduce-segments: the ~a ~s must be a vector (a rank-1 tensor), but its type ~s ~a."
                              what v vt (if rank (format nil "has rank ~d" rank) "is not a tensor")))
                 (resolve-type-alias (semantic-node-type
                                      (analyze-expression `(~ ,v 0) env context location))))))
        (let ((ot (rank-1 offsets "offsets")))
          (log:debug "228 reduce-segments: offsets ~s elements ~s" offsets ot)
          (unless (and (symbolp ot) (member (symbol-name ot) '("UINT" "INT" "ULONG" "LONG") :test #'string=))
            (%228-fail "reduce-segments: the offsets ~s are ~a.  Offsets are segment start positions (CSR row pointers): uint, int, ulong or long."
                       offsets ot)))
        (dolist (v (remove-duplicates (list vals out)))
          (let ((et (rank-1 v (if (eq v out) "output" "values"))))
            (log:debug "228 reduce-segments: ~s elements ~s; identity ~s; strategy ~s" v et ity strategy)
            (unless (and (symbolp ity) (symbolp et) (string-equal (symbol-name et) (symbol-name ity)))
              (%228-fail "reduce-segments: the elements of ~s are ~a but the identity ~s is ~a.  The identity must have the element type -- write it as a ~a."
                         v et identity ity et))
            (unless (or (eq strategy :thread)
                        (member (symbol-name et) (mapcar #'symbol-name *shuffle-value-types*) :test #'string=))
              (%228-fail "reduce-segments: the elements of ~s are ~a.  The ~(~s~) strategy combines lanes with shuffles, which move ~{~(~a~)~^, ~} -- use :strategy :thread for other element types."
                         v et strategy *shuffle-value-types*))))))))

;; src/analysis/ops.lisp
(defun %228-analyze-reduce-segments (expr env context location)
  "Endeavour 228, step 4.  Analyzer for reduce-segments: normalizes the form, checks its types,
   analyzes its lowering (%228-reduce-segments-expand)."
  (let ((norm (%228-normalize-reduce-segments-form expr)))
    (log:debug "228 reduce-segments: ~s -> ~s" expr norm)
    (%228-reduce-segments-check-types norm env context location)
    (analyze-expression (%228-reduce-segments-expand norm) env context location)))

;; src/analysis/ops.lisp -- supersedes the copies above (adds REDUCE-SEGMENTS)
(defun register-228-scan-analyzers ()
  "Endeavour 228.  Registers scan-warp, scan-workgroup, scan-vec and reduce-segments under both
   packages, by name (as the 175 reductions are).  Called at the end of register-ops-analyzers."
  (dolist (pkg (list (find-package :crisp.compiler) (find-package :crisp-language)))
    (when pkg
      (setf (gethash (intern "SCAN-WARP" pkg) *expression-analyzers*) '%228-analyze-scan-warp
            (gethash (intern "SCAN-WORKGROUP" pkg) *expression-analyzers*) '%228-analyze-scan-workgroup
            (gethash (intern "SCAN-VEC" pkg) *expression-analyzers*) '%228-analyze-scan-vec
            (gethash (intern "REDUCE-SEGMENTS" pkg) *expression-analyzers*) '%228-analyze-reduce-segments))))

;; src/analysis/ops.lisp -- Pass 1: a reduce-segments is scanned as its lowering, so the :workgroup
;; path's scan-workgroup implicit scratch becomes an implicit kernel argument.
(macrolet ((def-228-reduce-segments-scanners ()
             `(progn
                ,@(loop for pkg in '(:crisp.compiler :crisp-language)
                        collect `(defmethod scan-operator ((op (eql (intern "REDUCE-SEGMENTS" (find-package ,pkg)))) args)
                                   (let ((norm (ignore-errors (%228-normalize-reduce-segments-form (cons op args)))))
                                     (if norm
                                         (scan-form (%228-reduce-segments-expand norm))
                                         (call-next-method))))))))
  (def-228-reduce-segments-scanners))

;; src/codegen.lisp -- supersedes the copies above (adds REDUCE-SEGMENTS)
(defparameter *warp-collective-operator-names*
  '("SHUFFLE" "SHUFFLE-UP" "SHUFFLE-DOWN" "SHUFFLE-XOR"
    "REDUCE-WARP" "REDUCE-WORKGROUP"
    "WARP-BALLOT" "WARP-ANY?" "WARP-ALL?"
    "SCAN-WARP" "SCAN-WORKGROUP" "SCAN-VEC" "REDUCE-SEGMENTS")
  "Operators whose correctness depends on the warp width the kernel actually runs at.
   reduce-warp and reduce-workgroup are listed as well as the raw shuffles: they are the forms a
   user writes, and listing them means the scan works whether or not they have been expanded.
   Endeavour 212: the votes -- a ballot's bits are lane positions, and any? / all? count the lanes.
   Endeavour 228: scan-warp / scan-workgroup / scan-vec / reduce-segments.")

;; src/autodiff.lisp
(defun %228-vjp-reduce-segments (form ctx)
  "Endeavour 228, step 4 (R5).  VJP of (reduce-segments #'+ VALS OFFSETS IDENTITY OUT :strategy S), +
   only.  out[s] sums vals[j] over segment s, so vals_adj[j] += out_adj[s]: a BROADCAST of OUT_GRAD
   over the same segments, emitted as
     (reduce-segments #'+ OUT_GRAD OFFSETS IDENTITY VALS_GRAD :strategy S :%broadcast t)
   -- atomic-add! into VALS_GRAD, as every other read of an input adds its adjoint.  Linear: nothing of
   the forward is needed.  Refused for another FN and for an OUT that is not a kernel output; :inert
   when VALS is not a differentiable input (OFFSETS, integers, never is)."
  (let ((norm (%228-normalize-reduce-segments-form form)))
    (destructuring-bind (op fn vals offsets identity out &key strategy %broadcast) norm
      (declare (ignore %broadcast))
      (unless (and (consp fn) (symbolp (car fn)) (string-equal (symbol-name (car fn)) "FUNCTION")
                   (symbolp (second fn)) (string= (symbol-name (second fn)) "+"))
        (%228-fail "reduce-segments: autodiff is supported only for the + reduction.  The adjoint of a segment sum hands each element its segment's adjoint, exact and needing nothing from the forward pass; a min / max would route the adjoint to the element that supplied the extreme, which the forward pass does not record, and another binop needs its partial derivatives at every step.  Use #'+, or skip --differentiate for this kernel."))
      (let ((inputs (getf ctx :inputs))
            (outputs (getf ctx :outputs)))
        (log:debug "228 VJP reduce-segments ~s -> ~s: inputs ~s outputs ~s" vals out inputs outputs)
        (unless (member out outputs)
          (%228-fail "reduce-segments: ~s is not an output of the kernel, so its gradient is unknown.  Under --differentiate reduce-segments reads a kernel input and writes a kernel output." out))
        (unless (member vals inputs)
          (log:debug "228 VJP reduce-segments: ~s is not a differentiable input -- inert" vals)
          (return-from %228-vjp-reduce-segments :inert))
        (let* ((pkg (or (symbol-package vals) (find-package :crisp-language)))
               (grad (lambda (s) (intern (format nil "~A_GRAD" (symbol-name s)) (or (symbol-package s) pkg))))
               (bwd `(,op ,fn ,(funcall grad out) ,offsets ,identity ,(funcall grad vals)
                          :strategy ,strategy :%broadcast t)))
          (log:debug "228 VJP reduce-segments: ~s" bwd)
          bwd)))))

;; src/autodiff.lisp
(eval-when (:load-toplevel :execute)
  (register-vjp "REDUCE-SEGMENTS" (function %228-vjp-reduce-segments)))

;;;; Endeavour 228, step 4 -- fixes after the first --differentiate run.

;; src/autodiff.lisp -- supersedes the copy above: offsets that are not a kernel input are refused
;; (the backward kernel re-reads them but never replays the forward writes that computed them).
(defun %228-vjp-reduce-segments (form ctx)
  "Endeavour 228, step 4 (R5).  VJP of (reduce-segments #'+ VALS OFFSETS IDENTITY OUT :strategy S), +
   only.  out[s] sums vals[j] over segment s, so vals_adj[j] += out_adj[s]: a BROADCAST of OUT_GRAD
   over the same segments, emitted as
     (reduce-segments #'+ OUT_GRAD OFFSETS IDENTITY VALS_GRAD :strategy S :%broadcast t)
   -- atomic-add! into VALS_GRAD, as every other read of an input adds its adjoint.  Linear: nothing of
   the forward is needed.  Refused for another FN, for an OUT that is not a kernel output, and for
   OFFSETS that are not a kernel input (computed in the kernel: the backward re-reads them but the
   forward's writes are not replayed -- measured, spec 72's first cut got 0 for 1); :inert when VALS
   is not a differentiable input."
  (let ((norm (%228-normalize-reduce-segments-form form)))
    (destructuring-bind (op fn vals offsets identity out &key strategy %broadcast) norm
      (declare (ignore %broadcast))
      (unless (and (consp fn) (symbolp (car fn)) (string-equal (symbol-name (car fn)) "FUNCTION")
                   (symbolp (second fn)) (string= (symbol-name (second fn)) "+"))
        (%228-fail "reduce-segments: autodiff is supported only for the + reduction.  The adjoint of a segment sum hands each element its segment's adjoint, exact and needing nothing from the forward pass; a min / max would route the adjoint to the element that supplied the extreme, which the forward pass does not record, and another binop needs its partial derivatives at every step.  Use #'+, or skip --differentiate for this kernel."))
      (let ((inputs (getf ctx :inputs))
            (outputs (getf ctx :outputs)))
        (log:debug "228 VJP reduce-segments ~s -> ~s: inputs ~s outputs ~s" vals out inputs outputs)
        (unless (member out outputs)
          (%228-fail "reduce-segments: ~s is not an output of the kernel, so its gradient is unknown.  Under --differentiate reduce-segments reads a kernel input and writes a kernel output." out))
        (unless (member vals inputs)
          (log:debug "228 VJP reduce-segments: ~s is not a differentiable input -- inert" vals)
          (return-from %228-vjp-reduce-segments :inert))
        (unless (member offsets inputs)
          (%228-fail "reduce-segments: the offsets ~s are not a kernel input, so --differentiate cannot use them.  The backward kernel reads the offsets again, but it does not replay the writes that computed them in the forward pass (workgroup scratch starts empty in every launch), so the gradient would be silently wrong.  Pass the offsets to the kernel as an argument."
                     offsets))
        (let* ((pkg (or (symbol-package vals) (find-package :crisp-language)))
               (grad (lambda (s) (intern (format nil "~A_GRAD" (symbol-name s)) (or (symbol-package s) pkg))))
               (bwd `(,op ,fn ,(funcall grad out) ,offsets ,identity ,(funcall grad vals)
                          :strategy ,strategy :%broadcast t)))
          (log:debug "228 VJP reduce-segments: ~s" bwd)
          bwd)))))

;; src/autodiff.lisp -- re-register: register-vjp captured the FUNCTION OBJECT of the copy above
(eval-when (:load-toplevel :execute)
  (register-vjp "REDUCE-SEGMENTS" (function %228-vjp-reduce-segments)))


;;;; Endeavour 228, step 5 -- the flags form (F1 offsets-from-flags + :segments, F2 reduce-segments-by-flags).
;;;; Design: tests/spec/228-scan/scan.md, "Step 5".

;; src/analysis/ops.lisp -- supersedes the copy above: adds :segments (step 5, F1)
(defun %228-normalize-reduce-segments-form (expr)
  "Endeavour 228, step 4.  reduce-segments form EXPR in its canonical shape,
     (REDUCE-SEGMENTS FN VALS OFFSETS IDENTITY OUT :strategy S :segments K :%broadcast B),
   S one of :auto :thread :warp :workgroup (default :auto), K the segment count or NIL (step 5:
   NIL means (length~ offsets) - 1), B T or NIL.  :%broadcast is internal --
   the VJP emits it: OUT[j] += VALS[s] for every j of segment s, by atomic-add! (VALS then holds one
   value per SEGMENT, OUT one per element).  Idempotent.  Owns the argument refusals: VALS, OFFSETS and
   OUT name vectors, the keys come in pairs from the set, the strategy is a literal one of the four, OUT
   is neither VALS nor OFFSETS."
  (let ((keys '(:strategy :segments :%broadcast)))
    (when (< (length expr) 6)
      (%228-fail "reduce-segments takes a function, a values vector, an offsets vector, an identity and an output vector: (reduce-segments #'+ vals offsets 0.0 out).  Got ~s."
                 expr))
    (destructuring-bind (fn vals offsets identity out &rest tail) (cdr expr)
      (dolist (v (list vals offsets out))
        (unless (and v (symbolp v) (not (keywordp v)))
          (%228-fail "reduce-segments: ~s is not a vector.  reduce-segments reads a values vector and an offsets vector and writes one result per segment into an output vector, each named: (reduce-segments #'+ vals offsets 0.0 out)."
                     v)))
      (unless (evenp (length tail))
        (%228-fail "reduce-segments: the keys after the output vector come in pairs (:strategy :warp), got ~s." tail))
      (loop for (k nil) on tail by #'cddr
            do (unless (member k keys)
                 (%228-fail "reduce-segments: ~s is not one of its keys.  Its keys are :strategy -- :auto (the default), :thread, :warp or :workgroup -- and :segments, the number of segments when OFFSETS is longer than it needs to be (as offsets-from-flags leaves it)."
                            k)))
      (let ((s (or (getf tail :strategy) :auto))
            (b (%228-scan-vec-bool (getf tail :%broadcast) :%broadcast)))
        (unless (member s '(:auto :thread :warp :workgroup))
          (%228-fail "reduce-segments: the strategy is :auto, :thread, :warp or :workgroup, written in the source (it picks the lowering), not ~s."
                     s))
        (unless b
          (when (eq out vals)
            (%228-fail "reduce-segments: the output ~s is also the values vector.  Another worker may still be reading the element a result is written over -- write the results into a separate vector of one element per segment."
                       out)))
        (when (eq out offsets)
          (%228-fail "reduce-segments: the output ~s is also the offsets vector.  Write the results into a separate vector of one element per segment."
                     out))
        `(,(car expr) ,fn ,vals ,offsets ,identity ,out :strategy ,s :segments ,(getf tail :segments) :%broadcast ,b)))))

;; src/analysis/ops.lisp -- supersedes the copy above: %rs-ns from :segments when given (step 5, F1)
(defun %228-reduce-segments-expand (norm)
  "Endeavour 228, step 4.  The lowering of normalized reduce-segments form NORM (R2-R3, R5 of scan.md).
   Shared bindings (%rs-ns segments -- the :segments value when given
   (step 5), else (length~ offsets) - 1; %rs-nt workgroups of %rs-l threads, %rs-wg the workgroup's
   linear id, %rs-nw warps of %rs-w lanes), then the strategy's body.  :auto computes the strategy code
   %rs-st at run time from N = (length~ vals) -- of OUT when broadcasting, whose OUT is per element --
   against *228-segment-auto-thresholds* and runs one of the three bodies under a uniform condition.
   Deterministic names -- never gensyms -- so Pass 1 and Pass 2 see the same scratch bindings."
  (destructuring-bind (op fn vals offsets identity out &key strategy segments %broadcast) norm
    (declare (ignore op))
    (destructuring-bind (t1 t2) *228-segment-auto-thresholds*
      (let ((code (ecase strategy (:thread 0) (:warp 1) (:workgroup 2) (:auto nil))))
        `(progn
           (%warp-collective-check :reduce-segments)
           (let ((%rs-no  (length~ ,offsets))
                 (%rs-ns  ,(if segments
                             `(to-ulong ,segments)
                             '(if (> %rs-no 0ul) (- %rs-no 1ul) 0ul)))
                 (%rs-n   (length~ ,(if %broadcast out vals)))
                 (%rs-nt  (* (get-num-groups 0) (get-num-groups 1) (get-num-groups 2)))
                 (%rs-wg  (+ (get-workgroup-id 0)
                             (* (get-num-groups 0) (+ (get-workgroup-id 1)
                                                      (* (get-num-groups 1) (get-workgroup-id 2))))))
                 (%rs-l   (get-local-linear-size))
                 (%rs-lid (get-local-linear-id))
                 (%rs-w   (to-ulong (warp-size)))
                 (%rs-nw  (/ %rs-l %rs-w))
                 (%rs-st  ,(if code
                               (%228-int-literal code "u")
                               `(if (<= %rs-n (* %rs-ns ,(%228-int-literal t1 "ul"))) 0u
                                    (if (<= %rs-n (* %rs-ns ,(%228-int-literal t2 "ul"))) 1u 2u)))))
             ,@(cond
                 (%broadcast
                  (list (%228-segments-broadcast-form vals offsets out)))
                 (code
                  (list (ecase strategy
                          (:thread    (%228-segments-thread-form fn vals offsets identity out))
                          (:warp      (%228-segments-warp-form fn vals offsets identity out))
                          (:workgroup (%228-segments-workgroup-form fn vals offsets identity out)))))
                 (t
                  `((when (= %rs-st 0u) ,(%228-segments-thread-form fn vals offsets identity out))
                    (when (= %rs-st 1u) ,(%228-segments-warp-form fn vals offsets identity out))
                    (when (= %rs-st 2u) ,(%228-segments-workgroup-form fn vals offsets identity out))))))
           (compiler-no-op))))))

;; src/autodiff.lisp -- supersedes the copy above: passes :segments through (step 5, F1)
(defun %228-vjp-reduce-segments (form ctx)
  "Endeavour 228, step 4 (R5).  VJP of (reduce-segments #'+ VALS OFFSETS IDENTITY OUT :strategy S), +
   only.  out[s] sums vals[j] over segment s, so vals_adj[j] += out_adj[s]: a BROADCAST of OUT_GRAD
   over the same segments, emitted as
     (reduce-segments #'+ OUT_GRAD OFFSETS IDENTITY VALS_GRAD :strategy S :segments K :%broadcast t)
   -- atomic-add! into VALS_GRAD, as every other read of an input adds its adjoint.  Linear: nothing of
   the forward is needed.  Refused for another FN, for an OUT that is not a kernel output, and for
   OFFSETS that are not a kernel input (computed in the kernel: the backward re-reads them but the
   forward's writes are not replayed -- measured, spec 72's first cut got 0 for 1); :inert when VALS
   is not a differentiable input."
  (let ((norm (%228-normalize-reduce-segments-form form)))
    (destructuring-bind (op fn vals offsets identity out &key strategy segments %broadcast) norm
      (declare (ignore %broadcast))
      (unless (and (consp fn) (symbolp (car fn)) (string-equal (symbol-name (car fn)) "FUNCTION")
                   (symbolp (second fn)) (string= (symbol-name (second fn)) "+"))
        (%228-fail "reduce-segments: autodiff is supported only for the + reduction.  The adjoint of a segment sum hands each element its segment's adjoint, exact and needing nothing from the forward pass; a min / max would route the adjoint to the element that supplied the extreme, which the forward pass does not record, and another binop needs its partial derivatives at every step.  Use #'+, or skip --differentiate for this kernel."))
      (let ((inputs (getf ctx :inputs))
            (outputs (getf ctx :outputs)))
        (log:debug "228 VJP reduce-segments ~s -> ~s: inputs ~s outputs ~s" vals out inputs outputs)
        (unless (member out outputs)
          (%228-fail "reduce-segments: ~s is not an output of the kernel, so its gradient is unknown.  Under --differentiate reduce-segments reads a kernel input and writes a kernel output." out))
        (unless (member vals inputs)
          (log:debug "228 VJP reduce-segments: ~s is not a differentiable input -- inert" vals)
          (return-from %228-vjp-reduce-segments :inert))
        (unless (member offsets inputs)
          (%228-fail "reduce-segments: the offsets ~s are not a kernel input, so --differentiate cannot use them.  The backward kernel reads the offsets again, but it does not replay the writes that computed them in the forward pass (workgroup scratch starts empty in every launch), so the gradient would be silently wrong.  Pass the offsets to the kernel as an argument."
                     offsets))
        (let* ((pkg (or (symbol-package vals) (find-package :crisp-language)))
               (grad (lambda (s) (intern (format nil "~A_GRAD" (symbol-name s)) (or (symbol-package s) pkg))))
               (bwd `(,op ,fn ,(funcall grad out) ,offsets ,identity ,(funcall grad vals)
                          :strategy ,strategy :segments ,segments :%broadcast t)))
          (log:debug "228 VJP reduce-segments: ~s" bwd)
          bwd)))))

;; src/autodiff.lisp
(eval-when (:load-toplevel :execute)
  (register-vjp "REDUCE-SEGMENTS" (function %228-vjp-reduce-segments)))

;; src/analysis/ops.lisp -- supersedes the copy above: checks :segments (step 5, F1)
(defun %228-analyze-reduce-segments (expr env context location)
  "Endeavour 228, steps 4-5.  Analyzer for reduce-segments: normalizes the form, checks its types,
   analyzes its lowering (%228-reduce-segments-expand).  Step 5: a :segments value must be an integer,
   and -- for a strategy that runs warp or workgroup collectives in a loop over the segments (:warp,
   :workgroup, :auto) -- the same in every thread of the workgroup, since it bounds that loop."
  (let ((norm (%228-normalize-reduce-segments-form expr)))
    (log:debug "228 reduce-segments: ~s -> ~s" expr norm)
    (%228-reduce-segments-check-types norm env context location)
    (let ((segments (getf (nthcdr 6 norm) :segments))
          (strategy (getf (nthcdr 6 norm) :strategy)))
      (when segments
        (let* ((node (analyze-expression segments env context location))
               (ty (resolve-type-alias (get-single-value-type node)))
               (u (calculate-uniformity-state node env)))
          (log:debug "228 reduce-segments :segments ~s: type ~s, uniformity ~s" segments ty u)
          (unless (and (symbolp ty)
                       (member (symbol-name ty) '("UINT" "INT" "ULONG" "LONG") :test #'string=))
            (%228-fail "reduce-segments: :segments ~s is ~a.  It is the number of segments: a uint, int, ulong or long."
                       segments ty))
          (unless (or (eq strategy :thread) (eq u :uniform))
            (%228-fail "reduce-segments: :segments ~s is not known to be the same in every thread of the workgroup (its uniformity is ~(~a~)).  The ~(~s~) strategy loops over the segments with warp and workgroup collectives inside, so every thread must see the same count: pass a kernel argument, a cell read such as (~~ count), or a value computed from them.  :strategy :thread has no collectives and takes any count."
                       segments u strategy)))))
    (analyze-expression (%228-reduce-segments-expand norm) env context location)))

;;;; ===========================================================================================
;;;; Endeavour 228, step 5 -- the flags form.
;;;;   (offsets-from-flags FLAGS OFFSETS COUNT)                         F1, kernel 1 of 2
;;;;   (reduce-segments-by-flags FN VALS FLAGS IDENTITY OUT &key count) F2, one pass
;;;; A head flag (nonzero) marks the first element of a segment; element 0 always starts one.
;;;; Both are one pass over a SEGMENTED scan of the pair (c, v): c the number of heads, v the fold of
;;;; the elements since the last head, combined (c1,v1) . (c2,v2) = (c1+c2, c2>0 ? v2 : fn(v1,v2)) --
;;;; associative, not commutative, for any associative FN (D6).  scan-vec's shape: the workgroup with
;;;; ticket TK owns a contiguous chunk of ELEMENTS (so the work is balanced whatever the segment
;;;; lengths), each thread a run in it; a warp then workgroup scan of the runs' pairs, then a look-back
;;;; over the workgroups' pairs, then each thread walks its run again writing the segments that END in
;;;; it.  F1 needs only c (its walk writes offsets), F2 both, F2's VJP only c.
;;;; ===========================================================================================

;; src/analysis/ops.lisp
(defun %228-seg-combine (fn lc lv rc rv)
  "Endeavour 228, step 5.  The value form of the segmented combine (LC,LV) . (RC,RV): RV when the right
   part holds a head (RC > 0), else FN(LV, RV).  The count is (+ LC RC); callers form it themselves,
   AFTER the value, which reads the right part's old count."
  (declare (ignore lc))
  `(if (= ,rc 0u) ,(%175-apply-binop fn lv rv) ,rv))

;; src/analysis/ops.lisp
(defun %228-flags-head-form (flags j)
  "Endeavour 228, step 5.  The uint form, 1u when element J starts a segment and 0u otherwise: element 0
   always does, any other when its flag is nonzero (read through to-ulong, so any integer flag type)."
  `(if (= ,j 0ul) 1u (if (= (to-ulong (~ ,flags ,j)) 0ul) 0u 1u)))

;; src/analysis/ops.lisp
(defun %228-flags-warp-and-workgroup-scan (fn identity valuep)
  "Endeavour 228, step 5.  Forms, inside %228-flags-expand's bindings, for the EXCLUSIVE segmented scan
   of the runs' pairs (%sf-hc, %sf-v) over the workgroup, into (%sf-ec, %sf-ev), and the workgroup's
   total into (%sf-wc, %sf-wv).  A Kogge-Stone scan in registers per warp (two shuffle-ups a round,
   the lower lane on the LEFT), shifted up one lane for exclusive; lane 0 stores the warp's total in
   local scratch; after a barrier each thread folds the earlier warps' totals, left to right (serial,
   as scan-workgroup does: at most local-size / warp words, read as broadcasts).  VALUEP NIL: the count
   alone (F1, the VJP).  Values cross memory as 32 bits (%lbs-to-bits)."
  (let ((comb (lambda (lc lv rc rv) (%228-seg-combine fn lc lv rc rv))))
    `((do-times-by-doubling+ (%sf-d 1u (warp-size))
        (let ((%sf-uc (shuffle-up %sf-xc %sf-d))
              ,@(when valuep `((%sf-uv (shuffle-up %sf-xv %sf-d)))))
          ,@(when valuep
              `((set! %sf-xv (if (>= %sf-lane %sf-d) ,(funcall comb '%sf-uc '%sf-uv '%sf-xc '%sf-xv) %sf-xv))))
          (set! %sf-xc (if (>= %sf-lane %sf-d) (+ %sf-uc %sf-xc) %sf-xc))))
      (let ((%sf-tc (shuffle %sf-xc (- (warp-size) 1u)))
            ,@(when valuep `((%sf-tv (shuffle %sf-xv (- (warp-size) 1u)))))
            (%sf-pc (shuffle-up %sf-xc 1u))
            ,@(when valuep `((%sf-pv (shuffle-up %sf-xv 1u)))))
        (set! %sf-ec (if (= %sf-lane 0u) 0u %sf-pc))
        ,@(when valuep `((set! %sf-ev (if (= %sf-lane 0u) ,identity %sf-pv))))
        (when-thread-in-warp-is 0
          (set! (~ seg-flags-warp-c %sf-wid) %sf-tc)
          ,@(when valuep `((set! (~ seg-flags-warp-v %sf-wid) (%lbs-to-bits %sf-tv))))))
      (sync-workgroup)
      (let ((%sf-qc 0u)
            ,@(when valuep `((%sf-qv ,identity))))
        (dotimes (%sf-j %sf-nw)
          (let ((%sf-jc (~ seg-flags-warp-c %sf-j))
                ,@(when valuep `((%sf-jv (%lbs-from-bits ,identity (~ seg-flags-warp-v %sf-j))))))
            (when (= (to-ulong %sf-j) %sf-wid)
              ;; the warps before this one are folded: this thread's exclusive pair in the workgroup
              ,@(when valuep `((set! %sf-ev ,(funcall comb '%sf-qc '%sf-qv '%sf-ec '%sf-ev))))
              (set! %sf-ec (+ %sf-qc %sf-ec)))
            ,@(when valuep `((set! %sf-qv ,(funcall comb '%sf-qc '%sf-qv '%sf-jc '%sf-jv))))
            (set! %sf-qc (+ %sf-qc %sf-jc))))
        (set! %sf-wc %sf-qc)
        ,@(when valuep `((set! %sf-wv %sf-qv))))
      (sync-workgroup))))

;; src/analysis/ops.lisp
(defun %228-flags-look-back (fn identity valuep)
  "Endeavour 228, step 5.  Forms, inside %228-flags-expand's bindings, for the decoupled look-back over
   the workgroups' pairs: (%sf-gc, %sf-gv) becomes the segmented fold of the pairs of every workgroup
   whose ticket is below %sf-tk.  scan-vec's protocol (%228-look-back-workgroup-form: thread 0
   publishes an AGGREGATE, walks back folding aggregates until an INCLUSIVE word, publishes its own
   inclusive pair, broadcasts the exclusive one; the last ticket bumps the epoch), but the pair needs
   TWO status words per workgroup, seg-flags-status-c and -v, each (tag << 32) | 32 bits, written in
   that order.  A reader accepts a workgroup only when BOTH words carry the same tag of this epoch --
   one tag per kind per epoch, so matching tags are one publication -- and otherwise reads both again;
   no ordering between the two stores is needed.  VALUEP NIL: the count word alone."
  (let ((comb (lambda (lc lv rc rv) (%228-seg-combine fn lc lv rc rv))))
    (flet ((publish (tag c v)
             `((atomic-store! (~ seg-flags-status-c %sf-tk) (logior (ash ,tag 32) (to-ulong ,c)))
               ,@(when valuep
                   `((atomic-store! (~ seg-flags-status-v %sf-tk)
                                    (logior (ash ,tag 32) (to-ulong (%lbs-to-bits ,v))))))))
           (matched (tag body)
             (if valuep
                 `(when (= %sf-t1 ,tag) (when (= %sf-t2 ,tag) ,@body))
                 `(when (= %sf-t1 ,tag) ,@body)))
           (fold-in ()
             ;; (%sf-ac, %sf-av) := (pc, pv) . (ac, av) -- the earlier workgroup on the LEFT
             `(,@(when valuep `((set! %sf-av ,(funcall comb '%sf-pc '%sf-pv '%sf-ac '%sf-av))))
               (set! %sf-ac (+ %sf-pc %sf-ac)))))
      `((when (= %sf-lid 0ul)
          (let ((%sf-ep (atomic-load (~ seg-flags-epoch)))
                (%sf-ta (to-ulong (+ (* %sf-ep 4u) 1u)))
                (%sf-ti (to-ulong (+ (* %sf-ep 4u) 2u)))
                (%sf-ac 0u)
                ,@(when valuep `((%sf-av ,identity))))
            (when (= %sf-tk 0ul)
              ,@(publish '%sf-ti '%sf-wc '%sf-wv))
            (when (> %sf-tk 0ul)
              (let ((%sf-pt (- %sf-tk 1ul))
                    (%sf-done 0u))
                ,@(publish '%sf-ta '%sf-wc '%sf-wv)
                (%while (= %sf-done 0u)
                  (let ((%sf-w1 (atomic-load (~ seg-flags-status-c %sf-pt)))
                        ,@(when valuep `((%sf-w2 (atomic-load (~ seg-flags-status-v %sf-pt)))))
                        (%sf-t1 (ash %sf-w1 -32))
                        ,@(when valuep `((%sf-t2 (ash %sf-w2 -32))))
                        (%sf-pc (to-uint (logand %sf-w1 4294967295ul)))
                        ,@(when valuep
                            `((%sf-pv (%lbs-from-bits ,identity (to-uint (logand %sf-w2 4294967295ul)))))))
                    ,(matched '%sf-ti `(,@(fold-in) (set! %sf-done 1u)))
                    ,(matched '%sf-ta `(,@(fold-in) (set! %sf-pt (- %sf-pt 1ul))))))
                (let ((%sf-ic (+ %sf-ac %sf-wc))
                      ,@(when valuep `((%sf-iv ,(funcall comb '%sf-ac '%sf-av '%sf-wc '%sf-wv)))))
                  ,@(publish '%sf-ti '%sf-ic '%sf-iv))))
            (set! (~ seg-flags-bcast-c) %sf-ac)
            ,@(when valuep `((set! (~ seg-flags-bcast-v) (%lbs-to-bits %sf-av))))
            (when (= %sf-tk (- %sf-nt 1ul))
              (atomic-add! (~ seg-flags-epoch) 1u))))
        (sync-workgroup)
        (set! %sf-gc (~ seg-flags-bcast-c))
        ,@(when valuep `((set! %sf-gv (%lbs-from-bits ,identity (~ seg-flags-bcast-v)))))))))

;; src/analysis/ops.lisp
(defun %228-flags-expand (kind fn vals flags identity out count)
  "Endeavour 228, step 5.  The one-pass lowering behind the flags forms, KIND one of
     :offsets   -- offsets-from-flags: OUT (the offsets) gets each head's position, OUT[S] = N, and
                   the cell COUNT gets S, the number of segments (F1);
     :reduce    -- reduce-segments-by-flags: OUT[k] = FN folded over segment k of VALS, and COUNT (if
                   given) gets S (F2);
     :broadcast -- F2's VJP: OUT (per element) += VALS[k], k the element's segment (VALS per segment),
                   by atomic-add!.
   N is the length of FLAGS (:offsets), VALS (:reduce) or OUT (:broadcast).  The workgroup holding
   ticket TK owns the chunk [TK*C, min((TK+1)*C, N)), C = ceil(N/NT), its thread LID the run of
   R = ceil(C/L) elements at TK*C + LID*R (scan-vec's split).  Then:
     1. walk the run -> (hc, v): its heads, and the fold since its last head (all of it if none);
     2. segmented exclusive scan over the workgroup -> the thread's pair; and the workgroup's total;
     3. look back over earlier workgroups -> the workgroup's pair; joined, the thread's global pair
        (cnt = heads before the run, run = the fold from the last of them to the run's start);
     4. walk the run again: a head at j > 0 ENDS segment cnt-1 at j-1 -- this thread writes it, and
        only this one -- then starts segment cnt; the thread holding element N-1 writes the last
        segment, OUT[S] = N (:offsets) and COUNT.
   A write past the end of OUT (fewer than S + 1 offsets, or S results) is dropped, not made.  N = 0:
   ticket 0's thread 0 writes COUNT = 0 (and OUT[0] = 0 for :offsets).  Deterministic names -- never
   gensyms -- so Pass 1 and Pass 2 see the same scratch bindings."
  (let* ((valuep (eq kind :reduce))
         (nvec (ecase kind (:offsets flags) (:reduce vals) (:broadcast out)))
         (write-out (lambda (k v)
                      `(when (< ,k (length~ ,out))
                         (set! (~ ,out ,k) ,v))))
         (step-body
           (ecase kind
             (:offsets
              `((when (= %sf-h 1u)
                  ,(funcall write-out '(to-ulong %sf-cnt) '(to-uint %sf-j))
                  (set! %sf-cnt (+ %sf-cnt 1u)))))
             (:reduce
              `((let ((%sf-x (~ ,vals %sf-j)))
                  (when (= %sf-h 1u)
                    (when (> %sf-j 0ul)
                      ,(funcall write-out '(to-ulong (- %sf-cnt 1u)) '%sf-run))
                    (set! %sf-cnt (+ %sf-cnt 1u))
                    (set! %sf-run %sf-x))
                  (when (= %sf-h 0u)
                    (set! %sf-run ,(%175-apply-binop fn '%sf-run '%sf-x))))))
             (:broadcast
              `((when (= %sf-h 1u)
                  (set! %sf-cnt (+ %sf-cnt 1u)))
                (atomic-add! (~ ,out %sf-j) (~ ,vals (to-ulong (- %sf-cnt 1u))))))))
         (tail
           (ecase kind
             (:offsets `(,(funcall write-out '(to-ulong %sf-cnt) '(to-uint %sf-n))
                         (set! (~ ,count) %sf-cnt)))
             (:reduce `(,(funcall write-out '(to-ulong (- %sf-cnt 1u)) '%sf-run)
                        ,@(when count `((set! (~ ,count) %sf-cnt)))))
             (:broadcast nil)))
         (empty
           (ecase kind
             (:offsets `(,(funcall write-out '0ul '0u) (set! (~ ,count) 0u)))
             (:reduce (when count `((set! (~ ,count) 0u))))
             (:broadcast nil))))
    `(progn
       (%warp-collective-check ,(if (eq kind :offsets) :offsets-from-flags :reduce-segments-by-flags))
       (let ((%sf-tk   (ordered-workgroup-id))
             (%sf-n    (length~ ,nvec))
             (%sf-nt   (* (get-num-groups 0) (get-num-groups 1) (get-num-groups 2)))
             (%sf-l    (get-local-linear-size))
             (%sf-lid  (get-local-linear-id))
             (%sf-c    (/ (+ %sf-n (- %sf-nt 1ul)) %sf-nt))
             (%sf-r    (/ (+ %sf-c (- %sf-l 1ul)) %sf-l))
             (%sf-cs   (* %sf-tk %sf-c))
             (%sf-ce   (if (< (+ %sf-cs %sf-c) %sf-n) (+ %sf-cs %sf-c) %sf-n))
             (%sf-s    (+ %sf-cs (* %sf-lid %sf-r)))
             (%sf-e    (if (< (+ %sf-s %sf-r) %sf-ce) (+ %sf-s %sf-r) %sf-ce))
             (%sf-lane (warp-lane))
             (%sf-wid  (to-ulong (warp-id)))
             (%sf-nw   (/ %sf-l (to-ulong (warp-size))))
             (seg-flags-warp-c   (make-scratch-vector uint :match-num-warps-per-workgroup))
             ,@(when valuep `((seg-flags-warp-v (make-scratch-vector uint :match-num-warps-per-workgroup))))
             (seg-flags-status-c (make-scratch-vector ulong :match-num-workgroups :address-space :global))
             ,@(when valuep `((seg-flags-status-v (make-scratch-vector ulong :match-num-workgroups :address-space :global))))
             (seg-flags-epoch    (make-scratch-cell uint :address-space :global))
             (seg-flags-bcast-c  (make-scratch-cell uint))
             ,@(when valuep `((seg-flags-bcast-v (make-scratch-cell uint))))
             (%sf-hc 0u)
             ,@(when valuep `((%sf-v ,identity)))
             (%sf-xc 0u)
             ,@(when valuep `((%sf-xv ,identity)))
             (%sf-ec 0u)
             ,@(when valuep `((%sf-ev ,identity)))
             (%sf-wc 0u)
             ,@(when valuep `((%sf-wv ,identity)))
             (%sf-gc 0u)
             ,@(when valuep `((%sf-gv ,identity))))
         ;; 1. the run's pair
         (dotimes (%sf-k %sf-r)
           (let ((%sf-j (+ %sf-s (to-ulong %sf-k))))
             (when (< %sf-j %sf-e)
               (let ((%sf-h ,(%228-flags-head-form flags '%sf-j)))
                 (set! %sf-hc (+ %sf-hc %sf-h))
                 ,@(when valuep
                     `((set! %sf-v (if (= %sf-h 1u) (~ ,vals %sf-j)
                                       ,(%175-apply-binop fn '%sf-v `(~ ,vals %sf-j))))))))))
         ;; 2. the thread's exclusive pair in the workgroup; the workgroup's total
         (set! %sf-xc %sf-hc)
         ,@(when valuep `((set! %sf-xv %sf-v)))
         ,@(%228-flags-warp-and-workgroup-scan fn identity valuep)
         ;; 3. the workgroup's pair over the earlier workgroups
         ,@(%228-flags-look-back fn identity valuep)
         ;; 4. the run again, from the thread's global pair
         (let ((%sf-cnt (+ %sf-gc %sf-ec))
               ,@(when valuep `((%sf-run ,(%228-seg-combine fn '%sf-gc '%sf-gv '%sf-ec '%sf-ev)))))
           (dotimes (%sf-k %sf-r)
             (let ((%sf-j (+ %sf-s (to-ulong %sf-k))))
               (when (< %sf-j %sf-e)
                 (let ((%sf-h ,(%228-flags-head-form flags '%sf-j)))
                   ,@step-body))))
           ,@(when tail
               `((when (= %sf-e %sf-n)
                   (when (> %sf-e %sf-s)
                     ,@tail))))
           ,@(when empty
               `((when (= %sf-n 0ul)
                   (when (= %sf-tk 0ul)
                     (when (= %sf-lid 0ul)
                       ,@empty)))))))
       (compiler-no-op))))

;; src/analysis/ops.lisp
(defun %228-normalize-offsets-from-flags-form (expr)
  "Endeavour 228, step 5 (F1).  offsets-from-flags form EXPR checked and returned as is,
     (OFFSETS-FROM-FLAGS FLAGS OFFSETS COUNT).
   Owns the argument refusals: three names, the offsets not the flags."
  (unless (= (length expr) 4)
    (%228-fail "offsets-from-flags takes a flags vector, an offsets vector and a count cell: (offsets-from-flags flags offsets count).  Got ~s."
               expr))
  (destructuring-bind (flags offsets count) (cdr expr)
    (dolist (v (list flags offsets count))
      (unless (and v (symbolp v) (not (keywordp v)))
        (%228-fail "offsets-from-flags: ~s is not a name.  It reads a flags vector and writes an offsets vector and a count cell, each named: (offsets-from-flags flags offsets count)."
                   v)))
    (when (eq offsets flags)
      (%228-fail "offsets-from-flags: the offsets ~s are also the flags.  Another thread may still be reading the flag an offset is written over -- write the offsets into a separate vector (of N + 1 elements)."
                 offsets))
    expr))

;; src/analysis/ops.lisp
(defun %228-normalize-reduce-segments-by-flags-form (expr)
  "Endeavour 228, step 5 (F2).  reduce-segments-by-flags form EXPR in its canonical shape,
     (REDUCE-SEGMENTS-BY-FLAGS FN VALS FLAGS IDENTITY OUT :count C :%broadcast B),
   C a cell name or NIL, B T or NIL.  :%broadcast is internal -- the VJP emits it: OUT[j] += VALS[k]
   for every element j of segment k, by atomic-add! (VALS then holds one value per SEGMENT, OUT one
   per element).  Idempotent.  Owns the argument refusals."
  (let ((keys '(:count :%broadcast)))
    (when (< (length expr) 6)
      (%228-fail "reduce-segments-by-flags takes a function, a values vector, a flags vector, an identity and an output vector: (reduce-segments-by-flags #'+ vals flags 0.0 out).  Got ~s."
                 expr))
    (destructuring-bind (fn vals flags identity out &rest tail) (cdr expr)
      (dolist (v (list vals flags out))
        (unless (and v (symbolp v) (not (keywordp v)))
          (%228-fail "reduce-segments-by-flags: ~s is not a vector.  It reads a values vector and a flags vector and writes one result per segment into an output vector, each named: (reduce-segments-by-flags #'+ vals flags 0.0 out)."
                     v)))
      (unless (evenp (length tail))
        (%228-fail "reduce-segments-by-flags: the keys after the output vector come in pairs (:count n), got ~s." tail))
      (loop for (k nil) on tail by #'cddr
            do (unless (member k keys)
                 (%228-fail "reduce-segments-by-flags: ~s is not one of its keys.  Its one key is :count, a uint cell that receives the number of segments."
                            k)))
      (let ((c (getf tail :count))
            (b (%228-scan-vec-bool (getf tail :%broadcast) :%broadcast)))
        (when c
          (unless (and (symbolp c) (not (keywordp c)))
            (%228-fail "reduce-segments-by-flags: :count ~s is not a name.  It names a uint cell that receives the number of segments." c)))
        (unless b
          (when (eq out vals)
            (%228-fail "reduce-segments-by-flags: the output ~s is also the values vector.  Another thread may still be reading the element a result is written over -- write the results into a separate vector of one element per segment."
                       out)))
        (when (eq out flags)
          (%228-fail "reduce-segments-by-flags: the output ~s is also the flags vector.  Write the results into a separate vector of one element per segment."
                     out))
        `(,(car expr) ,fn ,vals ,flags ,identity ,out :count ,c :%broadcast ,b)))))

;; src/analysis/ops.lisp
(defun %228-flags-check-vector (who v what env context location)
  "Endeavour 228, step 5.  Refuses V unless it is a vector; returns its element type."
  (let* ((vt (semantic-node-type (analyze-expression v env context location)))
         (rank (%get-tensor-arity vt)))
    (unless (eql rank 1)
      (%228-fail "~a: the ~a ~s must be a vector (a rank-1 tensor), but its type ~s ~a."
                 who what v vt (if rank (format nil "has rank ~d" rank) "is not a tensor")))
    (resolve-type-alias (semantic-node-type (analyze-expression `(~ ,v 0) env context location)))))

;; src/analysis/ops.lisp
(defun %228-flags-check-flags-and-count (who flags count env context location)
  "Endeavour 228, step 5.  Refuses FLAGS unless an integer vector, and COUNT (when given) unless a uint
   cell."
  (let ((ft (%228-flags-check-vector who flags "flags" env context location)))
    (log:debug "228 ~a: flags ~s elements ~s" who flags ft)
    (unless (and (symbolp ft)
                 (member (symbol-name ft) '("UINT" "INT" "ULONG" "LONG" "USHORT" "SHORT" "UCHAR" "CHAR")
                         :test #'string=))
      (%228-fail "~a: the flags ~s are ~a.  A flag is an integer, nonzero where a segment starts: uint, int, ulong, long, ushort, short, uchar or char."
                 who flags ft)))
  (when count
    (let* ((ct (semantic-node-type (analyze-expression count env context location)))
           (cellp (%crisp-cell-param-type-p ct))
           (et (and cellp (resolve-type-alias
                           (semantic-node-type (analyze-expression `(~ ,count) env context location))))))
      (log:debug "228 ~a: count ~s type ~s cell ~s elements ~s" who count ct cellp et)
      (unless (and cellp (symbolp et) (string= (symbol-name et) "UINT"))
        (%228-fail "~a: the count ~s must be a uint cell -- it receives the number of segments -- but its type is ~s."
                   who count ct)))))

;; src/analysis/ops.lisp
(defun %228-offsets-from-flags-check-types (norm env context location)
  "Endeavour 228, step 5 (F1).  Refuses offsets-from-flags unless FLAGS is an integer vector, OFFSETS a
   uint vector and COUNT a uint cell.  The offsets are uint: the counts the scan carries are 32 bits."
  (destructuring-bind (op flags offsets count) norm
    (declare (ignore op))
    (%228-flags-check-flags-and-count "offsets-from-flags" flags count env context location)
    (let ((ot (%228-flags-check-vector "offsets-from-flags" offsets "offsets" env context location)))
      (unless (and (symbolp ot) (string= (symbol-name ot) "UINT"))
        (%228-fail "offsets-from-flags: the offsets ~s are ~a.  offsets-from-flags writes uint offsets (the segment counts it scans are 32 bits); declare the offsets vector of uint."
                   offsets ot)))))

;; src/analysis/ops.lisp
(defun %228-reduce-segments-by-flags-check-types (norm env context location)
  "Endeavour 228, step 5 (F2).  Refuses reduce-segments-by-flags unless FLAGS is an integer vector,
   COUNT a uint cell, and VALS / OUT vectors of the identity's type, 32-bit (uint, int or float: the
   look-back carries each workgroup's fold in a 32-bit half of a status word, as scan-vec's does)."
  (destructuring-bind (op fn vals flags identity out &key count %broadcast) norm
    (declare (ignore op fn %broadcast))
    (%228-flags-check-flags-and-count "reduce-segments-by-flags" flags count env context location)
    (let ((ity (resolve-type-alias
                (get-single-value-type (analyze-expression identity env context location)))))
      (dolist (v (remove-duplicates (list vals out)))
        (let ((et (%228-flags-check-vector "reduce-segments-by-flags" v
                                           (if (eq v out) "output" "values") env context location)))
          (log:debug "228 reduce-segments-by-flags: ~s elements ~s; identity ~s" v et ity)
          (unless (and (symbolp et) (member (symbol-name et) '("UINT" "INT" "FLOAT") :test #'string=))
            (%228-fail "reduce-segments-by-flags: the elements of ~s are ~a.  It reduces 32-bit uint, int or float elements -- the look-back carries each workgroup's fold in 32 bits of a status word, as scan-vec's does.  64-bit elements are a follow-up."
                       v et))
          (unless (and (symbolp ity) (string-equal (symbol-name et) (symbol-name ity)))
            (%228-fail "reduce-segments-by-flags: the elements of ~s are ~a but the identity ~s is ~a.  The identity must have the element type -- write it as a ~a."
                       v et identity ity et)))))))

;; src/analysis/ops.lisp
(defun %228-analyze-offsets-from-flags (expr env context location)
  "Endeavour 228, step 5 (F1).  Analyzer for offsets-from-flags: checks the form and its types,
   analyzes its lowering (%228-flags-expand :offsets)."
  (let ((norm (%228-normalize-offsets-from-flags-form expr)))
    (log:debug "228 offsets-from-flags: ~s" norm)
    (%228-offsets-from-flags-check-types norm env context location)
    (destructuring-bind (op flags offsets count) norm
      (declare (ignore op))
      (analyze-expression (%228-flags-expand :offsets nil nil flags nil offsets count)
                          env context location))))

;; src/analysis/ops.lisp
(defun %228-reduce-segments-by-flags-expand (norm)
  "Endeavour 228, step 5 (F2).  The lowering of normalized reduce-segments-by-flags form NORM:
   %228-flags-expand, :reduce or (:%broadcast, the VJP's) :broadcast."
  (destructuring-bind (op fn vals flags identity out &key count %broadcast) norm
    (declare (ignore op))
    (%228-flags-expand (if %broadcast :broadcast :reduce) fn vals flags identity out count)))

;; src/analysis/ops.lisp
(defun %228-analyze-reduce-segments-by-flags (expr env context location)
  "Endeavour 228, step 5 (F2).  Analyzer for reduce-segments-by-flags: normalizes the form, checks its
   types, analyzes its lowering."
  (let ((norm (%228-normalize-reduce-segments-by-flags-form expr)))
    (log:debug "228 reduce-segments-by-flags: ~s -> ~s" expr norm)
    (%228-reduce-segments-by-flags-check-types norm env context location)
    (analyze-expression (%228-reduce-segments-by-flags-expand norm) env context location)))

;; src/analysis/ops.lisp -- supersedes the copies above (adds OFFSETS-FROM-FLAGS, REDUCE-SEGMENTS-BY-FLAGS)
(defun register-228-scan-analyzers ()
  "Endeavour 228.  Registers scan-warp, scan-workgroup, scan-vec, reduce-segments, offsets-from-flags
   and reduce-segments-by-flags under both packages, by name (as the 175 reductions are).  Called at
   the end of register-ops-analyzers."
  (dolist (pkg (list (find-package :crisp.compiler) (find-package :crisp-language)))
    (when pkg
      (setf (gethash (intern "SCAN-WARP" pkg) *expression-analyzers*) '%228-analyze-scan-warp
            (gethash (intern "SCAN-WORKGROUP" pkg) *expression-analyzers*) '%228-analyze-scan-workgroup
            (gethash (intern "SCAN-VEC" pkg) *expression-analyzers*) '%228-analyze-scan-vec
            (gethash (intern "REDUCE-SEGMENTS" pkg) *expression-analyzers*) '%228-analyze-reduce-segments
            (gethash (intern "OFFSETS-FROM-FLAGS" pkg) *expression-analyzers*) '%228-analyze-offsets-from-flags
            (gethash (intern "REDUCE-SEGMENTS-BY-FLAGS" pkg) *expression-analyzers*) '%228-analyze-reduce-segments-by-flags))))

;; src/analysis/ops.lisp -- Pass 1: the flags forms are scanned as their lowerings, so the ticket, the
;; look-back's status words and epoch, and the warp-totals scratch become implicit kernel arguments.
(macrolet ((def-228-flags-scanners ()
             `(progn
                ,@(loop for pkg in '(:crisp.compiler :crisp-language)
                        collect `(defmethod scan-operator ((op (eql (intern "OFFSETS-FROM-FLAGS" (find-package ,pkg)))) args)
                                   (let ((norm (ignore-errors (%228-normalize-offsets-from-flags-form (cons op args)))))
                                     (if norm
                                         (destructuring-bind (o flags offsets count) norm
                                           (declare (ignore o))
                                           (scan-form (%228-flags-expand :offsets nil nil flags nil offsets count)))
                                         (call-next-method))))
                        collect `(defmethod scan-operator ((op (eql (intern "REDUCE-SEGMENTS-BY-FLAGS" (find-package ,pkg)))) args)
                                   (let ((norm (ignore-errors (%228-normalize-reduce-segments-by-flags-form (cons op args)))))
                                     (if norm
                                         (scan-form (%228-reduce-segments-by-flags-expand norm))
                                         (call-next-method))))))))
  (def-228-flags-scanners))

;; src/codegen.lisp -- supersedes the copies above (adds the flags forms)
(defparameter *warp-collective-operator-names*
  '("SHUFFLE" "SHUFFLE-UP" "SHUFFLE-DOWN" "SHUFFLE-XOR"
    "REDUCE-WARP" "REDUCE-WORKGROUP"
    "WARP-BALLOT" "WARP-ANY?" "WARP-ALL?"
    "SCAN-WARP" "SCAN-WORKGROUP" "SCAN-VEC" "REDUCE-SEGMENTS"
    "OFFSETS-FROM-FLAGS" "REDUCE-SEGMENTS-BY-FLAGS")
  "Operators whose correctness depends on the warp width the kernel actually runs at.
   reduce-warp and reduce-workgroup are listed as well as the raw shuffles: they are the forms a
   user writes, and listing them means the scan works whether or not they have been expanded.
   Endeavour 212: the votes -- a ballot's bits are lane positions, and any? / all? count the lanes.
   Endeavour 228: scan-warp / scan-workgroup / scan-vec / reduce-segments / the flags forms.")

;; src/autodiff.lisp
(defun %228-vjp-offsets-from-flags (form ctx)
  "Endeavour 228, step 5 (F1).  offsets-from-flags reads integer flags and writes integer offsets and a
   count: nothing in it carries a gradient, so it is :inert."
  (declare (ignore ctx))
  (log:debug "228 VJP offsets-from-flags ~s: integer only -- inert" form)
  :inert)

;; src/autodiff.lisp
(defun %228-vjp-reduce-segments-by-flags (form ctx)
  "Endeavour 228, step 5 (F2).  VJP of (reduce-segments-by-flags #'+ VALS FLAGS IDENTITY OUT), + only.
   out[k] sums vals[j] over segment k, so vals_adj[j] += out_adj[k]: a BROADCAST of OUT_GRAD over the
   same segments, emitted as
     (reduce-segments-by-flags #'+ OUT_GRAD FLAGS IDENTITY VALS_GRAD :%broadcast t)
   -- the same one pass, counts only, atomic-add! into VALS_GRAD.  Linear: nothing of the forward is
   needed.  Refused for another FN, for an OUT that is not a kernel output, and for FLAGS that are not
   a kernel input (BUG 216: computed in the kernel, the backward re-reads them but the forward's
   writes are not replayed); :inert when VALS is not a differentiable input.  The :count cell is an
   integer and carries no gradient."
  (let ((norm (%228-normalize-reduce-segments-by-flags-form form)))
    (destructuring-bind (op fn vals flags identity out &key count %broadcast) norm
      (declare (ignore count %broadcast))
      (unless (and (consp fn) (symbolp (car fn)) (string-equal (symbol-name (car fn)) "FUNCTION")
                   (symbolp (second fn)) (string= (symbol-name (second fn)) "+"))
        (%228-fail "reduce-segments-by-flags: autodiff is supported only for the + reduction.  The adjoint of a segment sum hands each element its segment's adjoint, exact and needing nothing from the forward pass; a min / max would route the adjoint to the element that supplied the extreme, which the forward pass does not record, and another binop needs its partial derivatives at every step.  Use #'+, or skip --differentiate for this kernel."))
      (let ((inputs (getf ctx :inputs))
            (outputs (getf ctx :outputs)))
        (log:debug "228 VJP reduce-segments-by-flags ~s -> ~s: inputs ~s outputs ~s" vals out inputs outputs)
        (unless (member out outputs)
          (%228-fail "reduce-segments-by-flags: ~s is not an output of the kernel, so its gradient is unknown.  Under --differentiate it reads a kernel input and writes a kernel output." out))
        (unless (member vals inputs)
          (log:debug "228 VJP reduce-segments-by-flags: ~s is not a differentiable input -- inert" vals)
          (return-from %228-vjp-reduce-segments-by-flags :inert))
        (unless (member flags inputs)
          (%228-fail "reduce-segments-by-flags: the flags ~s are not a kernel input, so --differentiate cannot use them.  The backward kernel reads the flags again, but it does not replay the writes that computed them in the forward pass (BUG 216: workgroup scratch starts empty in every launch), so the gradient would be silently wrong.  Pass the flags to the kernel as an argument."
                     flags))
        (let* ((pkg (or (symbol-package vals) (find-package :crisp-language)))
               (grad (lambda (s) (intern (format nil "~A_GRAD" (symbol-name s)) (or (symbol-package s) pkg))))
               (bwd `(,op ,fn ,(funcall grad out) ,flags ,identity ,(funcall grad vals) :%broadcast t)))
          (log:debug "228 VJP reduce-segments-by-flags: ~s" bwd)
          bwd)))))

;; src/autodiff.lisp
(eval-when (:load-toplevel :execute)
  (register-vjp "OFFSETS-FROM-FLAGS" (function %228-vjp-offsets-from-flags))
  (register-vjp "REDUCE-SEGMENTS-BY-FLAGS" (function %228-vjp-reduce-segments-by-flags)))


;;;; Endeavour 228, step 5 -- fix after the first compile.

;; src/analysis/ops.lisp -- supersedes the copy above: the canonical form now carries :segments (step 5)
(defun %228-reduce-segments-check-types (norm env context location)
  "Endeavour 228, step 4.  Refuses a reduce-segments whose VALS, OFFSETS or OUT is not a vector, whose
   offsets are not integers, whose VALS / OUT elements differ from the identity's type, or -- for a
   strategy that combines lanes (:warp, :workgroup, :auto) -- whose elements a shuffle cannot move."
  (destructuring-bind (op fn vals offsets identity out &key strategy segments %broadcast) norm
    (declare (ignore op fn segments %broadcast))
    (let ((ity (resolve-type-alias
                (get-single-value-type (analyze-expression identity env context location)))))
      (flet ((rank-1 (v what)
               (let* ((vt (semantic-node-type (analyze-expression v env context location)))
                      (rank (%get-tensor-arity vt)))
                 (unless (eql rank 1)
                   (%228-fail "reduce-segments: the ~a ~s must be a vector (a rank-1 tensor), but its type ~s ~a."
                              what v vt (if rank (format nil "has rank ~d" rank) "is not a tensor")))
                 (resolve-type-alias (semantic-node-type
                                      (analyze-expression `(~ ,v 0) env context location))))))
        (let ((ot (rank-1 offsets "offsets")))
          (log:debug "228 reduce-segments: offsets ~s elements ~s" offsets ot)
          (unless (and (symbolp ot) (member (symbol-name ot) '("UINT" "INT" "ULONG" "LONG") :test #'string=))
            (%228-fail "reduce-segments: the offsets ~s are ~a.  Offsets are segment start positions (CSR row pointers): uint, int, ulong or long."
                       offsets ot)))
        (dolist (v (remove-duplicates (list vals out)))
          (let ((et (rank-1 v (if (eq v out) "output" "values"))))
            (log:debug "228 reduce-segments: ~s elements ~s; identity ~s; strategy ~s" v et ity strategy)
            (unless (and (symbolp ity) (symbolp et) (string-equal (symbol-name et) (symbol-name ity)))
              (%228-fail "reduce-segments: the elements of ~s are ~a but the identity ~s is ~a.  The identity must have the element type -- write it as a ~a."
                         v et identity ity et))
            (unless (or (eq strategy :thread)
                        (member (symbol-name et) (mapcar #'symbol-name *shuffle-value-types*) :test #'string=))
              (%228-fail "reduce-segments: the elements of ~s are ~a.  The ~(~s~) strategy combines lanes with shuffles, which move ~{~(~a~)~^, ~} -- use :strategy :thread for other element types."
                         v et strategy *shuffle-value-types*))))))))


;;;; Endeavour 228, step 5 -- the VJP's broadcast reads no segment past the end.

;; src/analysis/ops.lisp -- supersedes the copy above: :broadcast skips segments past (length~ vals)
(defun %228-flags-expand (kind fn vals flags identity out count)
  "Endeavour 228, step 5.  The one-pass lowering behind the flags forms, KIND one of
     :offsets   -- offsets-from-flags: OUT (the offsets) gets each head's position, OUT[S] = N, and
                   the cell COUNT gets S, the number of segments (F1);
     :reduce    -- reduce-segments-by-flags: OUT[k] = FN folded over segment k of VALS, and COUNT (if
                   given) gets S (F2);
     :broadcast -- F2's VJP: OUT (per element) += VALS[k], k the element's segment (VALS per segment),
                   by atomic-add!.
   N is the length of FLAGS (:offsets), VALS (:reduce) or OUT (:broadcast).  The workgroup holding
   ticket TK owns the chunk [TK*C, min((TK+1)*C, N)), C = ceil(N/NT), its thread LID the run of
   R = ceil(C/L) elements at TK*C + LID*R (scan-vec's split).  Then:
     1. walk the run -> (hc, v): its heads, and the fold since its last head (all of it if none);
     2. segmented exclusive scan over the workgroup -> the thread's pair; and the workgroup's total;
     3. look back over earlier workgroups -> the workgroup's pair; joined, the thread's global pair
        (cnt = heads before the run, run = the fold from the last of them to the run's start);
     4. walk the run again: a head at j > 0 ENDS segment cnt-1 at j-1 -- this thread writes it, and
        only this one -- then starts segment cnt; the thread holding element N-1 writes the last
        segment, OUT[S] = N (:offsets) and COUNT.
   A write past the end of OUT (fewer than S + 1 offsets, or S results) is dropped, not made; so
   :broadcast skips a segment past the end of VALS (its forward result was dropped: no gradient).  N = 0:
   ticket 0's thread 0 writes COUNT = 0 (and OUT[0] = 0 for :offsets).  Deterministic names -- never
   gensyms -- so Pass 1 and Pass 2 see the same scratch bindings."
  (let* ((valuep (eq kind :reduce))
         (nvec (ecase kind (:offsets flags) (:reduce vals) (:broadcast out)))
         (write-out (lambda (k v)
                      `(when (< ,k (length~ ,out))
                         (set! (~ ,out ,k) ,v))))
         (step-body
           (ecase kind
             (:offsets
              `((when (= %sf-h 1u)
                  ,(funcall write-out '(to-ulong %sf-cnt) '(to-uint %sf-j))
                  (set! %sf-cnt (+ %sf-cnt 1u)))))
             (:reduce
              `((let ((%sf-x (~ ,vals %sf-j)))
                  (when (= %sf-h 1u)
                    (when (> %sf-j 0ul)
                      ,(funcall write-out '(to-ulong (- %sf-cnt 1u)) '%sf-run))
                    (set! %sf-cnt (+ %sf-cnt 1u))
                    (set! %sf-run %sf-x))
                  (when (= %sf-h 0u)
                    (set! %sf-run ,(%175-apply-binop fn '%sf-run '%sf-x))))))
             (:broadcast
              `((when (= %sf-h 1u)
                  (set! %sf-cnt (+ %sf-cnt 1u)))
                (when (< (to-ulong (- %sf-cnt 1u)) (length~ ,vals))
                  (atomic-add! (~ ,out %sf-j) (~ ,vals (to-ulong (- %sf-cnt 1u)))))))))
         (tail
           (ecase kind
             (:offsets `(,(funcall write-out '(to-ulong %sf-cnt) '(to-uint %sf-n))
                         (set! (~ ,count) %sf-cnt)))
             (:reduce `(,(funcall write-out '(to-ulong (- %sf-cnt 1u)) '%sf-run)
                        ,@(when count `((set! (~ ,count) %sf-cnt)))))
             (:broadcast nil)))
         (empty
           (ecase kind
             (:offsets `(,(funcall write-out '0ul '0u) (set! (~ ,count) 0u)))
             (:reduce (when count `((set! (~ ,count) 0u))))
             (:broadcast nil))))
    `(progn
       (%warp-collective-check ,(if (eq kind :offsets) :offsets-from-flags :reduce-segments-by-flags))
       (let ((%sf-tk   (ordered-workgroup-id))
             (%sf-n    (length~ ,nvec))
             (%sf-nt   (* (get-num-groups 0) (get-num-groups 1) (get-num-groups 2)))
             (%sf-l    (get-local-linear-size))
             (%sf-lid  (get-local-linear-id))
             (%sf-c    (/ (+ %sf-n (- %sf-nt 1ul)) %sf-nt))
             (%sf-r    (/ (+ %sf-c (- %sf-l 1ul)) %sf-l))
             (%sf-cs   (* %sf-tk %sf-c))
             (%sf-ce   (if (< (+ %sf-cs %sf-c) %sf-n) (+ %sf-cs %sf-c) %sf-n))
             (%sf-s    (+ %sf-cs (* %sf-lid %sf-r)))
             (%sf-e    (if (< (+ %sf-s %sf-r) %sf-ce) (+ %sf-s %sf-r) %sf-ce))
             (%sf-lane (warp-lane))
             (%sf-wid  (to-ulong (warp-id)))
             (%sf-nw   (/ %sf-l (to-ulong (warp-size))))
             (seg-flags-warp-c   (make-scratch-vector uint :match-num-warps-per-workgroup))
             ,@(when valuep `((seg-flags-warp-v (make-scratch-vector uint :match-num-warps-per-workgroup))))
             (seg-flags-status-c (make-scratch-vector ulong :match-num-workgroups :address-space :global))
             ,@(when valuep `((seg-flags-status-v (make-scratch-vector ulong :match-num-workgroups :address-space :global))))
             (seg-flags-epoch    (make-scratch-cell uint :address-space :global))
             (seg-flags-bcast-c  (make-scratch-cell uint))
             ,@(when valuep `((seg-flags-bcast-v (make-scratch-cell uint))))
             (%sf-hc 0u)
             ,@(when valuep `((%sf-v ,identity)))
             (%sf-xc 0u)
             ,@(when valuep `((%sf-xv ,identity)))
             (%sf-ec 0u)
             ,@(when valuep `((%sf-ev ,identity)))
             (%sf-wc 0u)
             ,@(when valuep `((%sf-wv ,identity)))
             (%sf-gc 0u)
             ,@(when valuep `((%sf-gv ,identity))))
         ;; 1. the run's pair
         (dotimes (%sf-k %sf-r)
           (let ((%sf-j (+ %sf-s (to-ulong %sf-k))))
             (when (< %sf-j %sf-e)
               (let ((%sf-h ,(%228-flags-head-form flags '%sf-j)))
                 (set! %sf-hc (+ %sf-hc %sf-h))
                 ,@(when valuep
                     `((set! %sf-v (if (= %sf-h 1u) (~ ,vals %sf-j)
                                       ,(%175-apply-binop fn '%sf-v `(~ ,vals %sf-j))))))))))
         ;; 2. the thread's exclusive pair in the workgroup; the workgroup's total
         (set! %sf-xc %sf-hc)
         ,@(when valuep `((set! %sf-xv %sf-v)))
         ,@(%228-flags-warp-and-workgroup-scan fn identity valuep)
         ;; 3. the workgroup's pair over the earlier workgroups
         ,@(%228-flags-look-back fn identity valuep)
         ;; 4. the run again, from the thread's global pair
         (let ((%sf-cnt (+ %sf-gc %sf-ec))
               ,@(when valuep `((%sf-run ,(%228-seg-combine fn '%sf-gc '%sf-gv '%sf-ec '%sf-ev)))))
           (dotimes (%sf-k %sf-r)
             (let ((%sf-j (+ %sf-s (to-ulong %sf-k))))
               (when (< %sf-j %sf-e)
                 (let ((%sf-h ,(%228-flags-head-form flags '%sf-j)))
                   ,@step-body))))
           ,@(when tail
               `((when (= %sf-e %sf-n)
                   (when (> %sf-e %sf-s)
                     ,@tail))))
           ,@(when empty
               `((when (= %sf-n 0ul)
                   (when (= %sf-tk 0ul)
                     (when (= %sf-lid 0ul)
                       ,@empty)))))))
       (compiler-no-op))))

;;;; Endeavour 228, step 6a -- scan-vec reads coalesced: warp-contiguous rounds instead of a per-thread run.
;;;; The step-3 split gave each THREAD a run of R = ceil(C/L) elements (63 at 2^24 on 1056 groups), so a
;;;; warp's 32 loads were 63 elements apart: 0.46 TB/s on the H100 against CUB's 1.9.  No SLM transpose
;;;; (ruled out on Intel): each WARP owns a contiguous sub-chunk and walks it in rounds of warp-size * 4,
;;;; lane l holding the 4 consecutive elements at 4l, so a round is one 512-byte span per warp.

(defparameter *228-scan-vec-per-lane* 4
  "Endeavour 228, step 6a.  Elements each lane holds in one round of scan-vec's warp walk: a round is
   warp-size * this many consecutive elements.  The loads of a round are independent, so this is also
   the loads in flight per lane.")

;; src/analysis/ops.lisp -- supersedes the copy above: warp-contiguous rounds (coalesced loads).
(defun %228-scan-vec-expand (norm)
  "Endeavour 228, step 3; step 6a's coalesced split.  The lowering of normalized scan-vec form NORM.  N
   elements, NT workgroups of NW warps of W lanes, V = *228-scan-vec-per-lane*.  Global warp
   G = TK*NW + warp-id (TK the ordered-workgroup-id, so warp order is scan order) owns the sub-chunk
   [G*SC, min((G+1)*SC, N)), SC = ceil(N / (NT*NW)) -- not rounded to a round, so a short vector still
   spreads over the workgroups and the look-back is exercised (specs 40-48); it walks it in
   rounds of W*V consecutive positions, lane l holding the V at round + l*V.  Then:
     1. per round: the lane folds its V in order; scan-warp gives the round's total; the warp's
        aggregate is the totals folded in round order;
     2. scan-workgroup over the warps' aggregates (each warp's LAST lane carries it, the others
        IDENTITY, so an exclusive scan gives every lane of warp w the fold of warps 0..w-1) :exclusive
        with :total -> the warp's prefix in the workgroup, and the workgroup's total;
     3. look back over earlier workgroups' totals -> the workgroup's prefix P;
     4. the rounds again from fn(P, the warp's prefix): per round the lane loads its V, folds them,
        scan-warp :exclusive gives its start within the round; it walks its V writing OUT; the carry
        takes the round's total.
   Each round's loads come before any use, so V loads per lane are in flight.  Positions are in SCAN
   order; :reverse maps position j to element N-1-j.  Each element is read and written by one thread,
   so OUT may be VEC.  :%accumulate (the VJP's) adds into OUT with atomic-add!.  Every scan-warp is
   reached by whole warps: the round count is uniform in a warp, the guards are inside.  Deterministic
   names -- never gensyms -- so Pass 1 and Pass 2 see the same scratch bindings; the variable the inner
   scan-workgroup scans stays scan-vec-agg (its scratch is named after it)."
  (destructuring-bind (op fn vec identity out &key mode reverse %accumulate) norm
    (declare (ignore op))
    (let* ((v *228-scan-vec-per-lane*)
           (idx (loop for i below v collect i))
           (pkg (symbol-package '%sv-b))
           (ul  (lambda (i) (intern (format nil "~dUL" i) pkg)))
           (pos (mapcar (lambda (i) (intern (format nil "%SV-P~d" i) pkg)) idx))
           (xs  (mapcar (lambda (i) (intern (format nil "%SV-X~d" i) pkg)) idx)))
      (flet ((elem (j) (if reverse `(- (- %sv-n 1ul) ,j) j))
             (apply-fn (a b) (%175-apply-binop fn a b)))
        (let* ((store (lambda (j val)
                        (if %accumulate
                            `(atomic-add! (~ ,out ,(elem j)) ,val)
                            `(set! (~ ,out ,(elem j)) ,val))))
               ;; the round's V positions, lane-major: p_i = b + q*W*V + lane*V + i
               (pos-bindings
                 (cons `(,(first pos) (+ %sv-b (+ (* (to-ulong %sv-q) %sv-rw) (* %sv-lane ,(funcall ul v)))))
                       (mapcar (lambda (p i) `(,p (+ ,(first pos) ,(funcall ul i))))
                               (rest pos) (rest idx))))
               (x-bindings (mapcar (lambda (x) `(,x ,identity)) xs))
               (loads (mapcar (lambda (p x)
                                `(when (< ,p %sv-e)
                                   (set! ,x (~ ,vec ,(elem p)))))
                              pos xs))
               ;; the lane's V folded in order (an out-of-range one is IDENTITY)
               (lane-fold (reduce (lambda (acc x) (apply-fn acc x)) (rest xs) :initial-value (first xs)))
               (walk (mapcan (lambda (p x)
                               (if (eq mode :exclusive)
                                   `((when (< ,p %sv-e) ,(funcall store p '%sv-y))
                                     (set! %sv-y ,(apply-fn '%sv-y x)))
                                   `((set! %sv-y ,(apply-fn '%sv-y x))
                                     (when (< ,p %sv-e) ,(funcall store p '%sv-y)))))
                             pos xs)))
          (log:debug "228 scan-vec expand (warp rounds, ~d per lane): ~s -> ~s ~s~@[ reverse~]~@[ accumulate~]"
                     v vec out mode reverse %accumulate)
          `(progn
             (%warp-collective-check :scan-vec)
             (let ((%sv-tk   (ordered-workgroup-id))
                   (%sv-n    (length~ ,vec))
                   (%sv-nt   (* (get-num-groups 0) (get-num-groups 1) (get-num-groups 2)))
                   (%sv-lid  (get-local-linear-id))
                   (%sv-lane (to-ulong (warp-lane)))
                   (%sv-w    (to-ulong (warp-size)))
                   (%sv-wid  (to-ulong (warp-id)))
                   (%sv-nw   (/ (get-local-linear-size) (to-ulong (warp-size))))
                   (%sv-rw   (* %sv-w ,(funcall ul v)))
                   (%sv-g    (+ (* %sv-tk %sv-nw) %sv-wid))
                   (%sv-tw   (* %sv-nt %sv-nw))
                   (%sv-sc   (/ (+ %sv-n (- %sv-tw 1ul)) %sv-tw))
                   (%sv-b    (* %sv-g %sv-sc))
                   (%sv-e    (if (< (+ %sv-b %sv-sc) %sv-n) (+ %sv-b %sv-sc) %sv-n))
                   (%sv-nr   (if (< %sv-b %sv-e) (/ (+ (- %sv-e %sv-b) (- %sv-rw 1ul)) %sv-rw) 0ul))
                   (%sv-wa   ,identity)
                   (scan-vec-agg ,identity)
                   (%sv-wt   ,identity))
               ;; 1. the warp's aggregate, round by round
               (dotimes (%sv-q %sv-nr)
                 (let (,@pos-bindings ,@x-bindings (%sv-a ,identity) (%sv-rt ,identity))
                   ,@loads
                   (set! %sv-a ,lane-fold)
                   (scan-warp ,fn %sv-a ,identity :inclusive :total %sv-rt)
                   (set! %sv-wa ,(apply-fn '%sv-wa '%sv-rt))))
               ;; 2. the warp's prefix within the workgroup (its last lane carries the aggregate), and the
               ;;    workgroup's total
               (set! scan-vec-agg (if (= %sv-lane (- %sv-w 1ul)) %sv-wa ,identity))
               (scan-workgroup ,fn scan-vec-agg ,identity :exclusive :total %sv-wt)
               ;; 3. the workgroup's prefix over the earlier workgroups; 4. the rounds, written
               (let ((%sv-p ,(%228-look-back-workgroup-form fn '%sv-wt identity '%sv-tk '%sv-lid)))
                 (let ((%sv-run ,(apply-fn '%sv-p 'scan-vec-agg)))
                   (dotimes (%sv-q %sv-nr)
                     (let (,@pos-bindings ,@x-bindings (%sv-a ,identity) (%sv-rt ,identity))
                       ,@loads
                       (set! %sv-a ,lane-fold)
                       (scan-warp ,fn %sv-a ,identity :exclusive :total %sv-rt)
                       (let ((%sv-y ,(apply-fn '%sv-run '%sv-a)))
                         ,@walk)
                       (set! %sv-run ,(apply-fn '%sv-run '%sv-rt)))))))
             (compiler-no-op)))))))

;;;; Endeavour 228, step 6a -- the flags forms read coalesced: scan-vec's warp-contiguous rounds.

(defparameter *228-flags-per-lane* 8
  "Endeavour 228, step 6a.  Elements each lane holds in one round of the flags forms' warp walk: a
   round is warp-size * this many consecutive elements, its loads all issued before any is used.  8:
   the segmented warp scan per round is the flags forms' cost, so more per lane pays (BMG 2^24, flags
   giant: 4 -> 843 us, 8 -> 647, 16 -> 576, but uniform1 16 -> 854 against 8 -> 735).")

;; src/analysis/ops.lisp
(defun %228-flags-round-scan (fn identity valuep exclusivep)
  "Endeavour 228, step 6a.  Forms, inside one round of %228-flags-expand's walk, for the segmented scan
   of the lanes' pairs (%sf-rc, %sf-rv) across the WARP: a Kogge-Stone scan in registers (two
   shuffle-ups a round, the lower lane on the LEFT); the round's total, the last lane's inclusive pair,
   broadcast into (%sf-rtc, %sf-rtv); with EXCLUSIVEP the lane's exclusive pair into (%sf-rec, %sf-rev),
   lane 0 taking (0, IDENTITY).  VALUEP NIL: the count alone.  Whole warps only: the round count is
   warp-uniform."
  (let ((comb (lambda (lc lv rc rv) (%228-seg-combine fn lc lv rc rv))))
    `((do-times-by-doubling+ (%sf-rd 1u (warp-size))
        (let ((%sf-ruc (shuffle-up %sf-rc %sf-rd))
              ,@(when valuep `((%sf-ruv (shuffle-up %sf-rv %sf-rd)))))
          ,@(when valuep
              `((set! %sf-rv (if (>= %sf-lane %sf-rd) ,(funcall comb '%sf-ruc '%sf-ruv '%sf-rc '%sf-rv) %sf-rv))))
          (set! %sf-rc (if (>= %sf-lane %sf-rd) (+ %sf-ruc %sf-rc) %sf-rc))))
      (set! %sf-rtc (shuffle %sf-rc (- (warp-size) 1u)))
      ,@(when valuep `((set! %sf-rtv (shuffle %sf-rv (- (warp-size) 1u)))))
      ,@(when exclusivep
          `((let ((%sf-rpc (shuffle-up %sf-rc 1u))
                  ,@(when valuep `((%sf-rpv (shuffle-up %sf-rv 1u)))))
              (set! %sf-rec (if (= %sf-lane 0u) 0u %sf-rpc))
              ,@(when valuep `((set! %sf-rev (if (= %sf-lane 0u) ,identity %sf-rpv))))))))))

;; src/analysis/ops.lisp -- supersedes the copy above: warp-contiguous rounds (coalesced loads).
(defun %228-flags-expand (kind fn vals flags identity out count)
  "Endeavour 228, step 5; step 6a's coalesced split.  The one-pass lowering behind the flags forms, KIND
   one of
     :offsets   -- offsets-from-flags: OUT (the offsets) gets each head's position, OUT[S] = N, and
                   the cell COUNT gets S, the number of segments (F1);
     :reduce    -- reduce-segments-by-flags: OUT[k] = FN folded over segment k of VALS, and COUNT (if
                   given) gets S (F2);
     :broadcast -- F2's VJP: OUT (per element) += VALS[k], k the element's segment (VALS per segment),
                   by atomic-add!.
   N is the length of FLAGS (:offsets), VALS (:reduce) or OUT (:broadcast).  scan-vec's split
   (%228-scan-vec-expand): global warp G = TK*NW + warp-id owns [G*SC, min((G+1)*SC, N)),
   SC = ceil(N / (NT*NW)), walked in rounds of W*V consecutive elements (V = *228-flags-per-lane*), lane
   l holding the V at round + l*V.  The pair is (heads, the fold since the last head).  Then:
     1. per round: the lane's pair over its V; the warp's segmented scan gives the round's total; the
        warp's aggregate folds the totals in round order;
     2. the workgroup's exclusive segmented scan (%228-flags-warp-and-workgroup-scan) of the warps'
        aggregates, each carried by its warp's LAST lane (the others (0, IDENTITY)) -> every lane of
        warp w gets the fold of warps 0..w-1; and the workgroup's total;
     3. look back over earlier workgroups -> the workgroup's pair; joined, the warp's start pair;
     4. the rounds again: per round the lane's exclusive pair in the warp joined to the carry gives its
        state (cnt = heads before it, run = the fold from the last of them); it walks its V: a head at
        j > 0 ENDS segment cnt-1 at j-1 -- this thread writes it, and only this one -- then starts
        segment cnt; the lane holding element N-1 writes the last segment, OUT[S] = N (:offsets) and
        COUNT; the carry takes the round's total.
   A write past the end of OUT (fewer than S + 1 offsets, or S results) is dropped, not made; so
   :broadcast skips a segment past the end of VALS (its forward result was dropped: no gradient).  N = 0:
   ticket 0's thread 0 writes COUNT = 0 (and OUT[0] = 0 for :offsets).  Deterministic names -- never
   gensyms -- so Pass 1 and Pass 2 see the same scratch bindings."
  (let* ((valuep (eq kind :reduce))
         (v *228-flags-per-lane*)
         (pkg (symbol-package '%sf-b))
         (ul (lambda (i) (intern (format nil "~dUL" i) pkg)))
         (idx (loop for i below v collect i))
         (ps (mapcar (lambda (i) (intern (format nil "%SF-P~d" i) pkg)) idx))
         (hs (mapcar (lambda (i) (intern (format nil "%SF-H~d" i) pkg)) idx))
         (xs (mapcar (lambda (i) (intern (format nil "%SF-X~d" i) pkg)) idx))
         (nvec (ecase kind (:offsets flags) (:reduce vals) (:broadcast out)))
         (comb (lambda (lc lv rc rv) (%228-seg-combine fn lc lv rc rv)))
         (write-out (lambda (k val)
                      `(when (< ,k (length~ ,out))
                         (set! (~ ,out ,k) ,val))))
         ;; one element of the second walk: head H at position J, value X (:reduce)
         (step-body
           (lambda (h j x)
             (ecase kind
               (:offsets
                `((when (= ,h 1u)
                    ,(funcall write-out '(to-ulong %sf-cnt) `(to-uint ,j))
                    (set! %sf-cnt (+ %sf-cnt 1u)))))
               (:reduce
                `((when (= ,h 1u)
                    (when (> ,j 0ul)
                      ,(funcall write-out '(to-ulong (- %sf-cnt 1u)) '%sf-run))
                    (set! %sf-cnt (+ %sf-cnt 1u))
                    (set! %sf-run ,x))
                  (when (= ,h 0u)
                    (set! %sf-run ,(%175-apply-binop fn '%sf-run x)))))
               (:broadcast
                `((when (= ,h 1u)
                    (set! %sf-cnt (+ %sf-cnt 1u)))
                  (when (< (to-ulong (- %sf-cnt 1u)) (length~ ,vals))
                    (atomic-add! (~ ,out ,j) (~ ,vals (to-ulong (- %sf-cnt 1u))))))))))
         (tail
           (ecase kind
             (:offsets `(,(funcall write-out '(to-ulong %sf-cnt) '(to-uint %sf-n))
                         (set! (~ ,count) %sf-cnt)))
             (:reduce `(,(funcall write-out '(to-ulong (- %sf-cnt 1u)) '%sf-run)
                        ,@(when count `((set! (~ ,count) %sf-cnt)))))
             (:broadcast nil)))
         (empty
           (ecase kind
             (:offsets `(,(funcall write-out '0ul '0u) (set! (~ ,count) 0u)))
             (:reduce (when count `((set! (~ ,count) 0u))))
             (:broadcast nil)))
         ;; a round's bindings, loads and the lane's pair over its V
         (round-bindings
           `((,(first ps) (+ %sf-b (+ (* (to-ulong %sf-q) %sf-rw) (* (to-ulong %sf-lane) ,(funcall ul v)))))
             ,@(mapcar (lambda (p i) `(,p (+ ,(first ps) ,(funcall ul i)))) (rest ps) (rest idx))
             ,@(mapcar (lambda (h) `(,h 0u)) hs)
             ,@(when valuep (mapcar (lambda (x) `(,x ,identity)) xs))
             (%sf-rc 0u) ,@(when valuep `((%sf-rv ,identity)))
             (%sf-rtc 0u) ,@(when valuep `((%sf-rtv ,identity)))
             (%sf-rec 0u) ,@(when valuep `((%sf-rev ,identity)))))
         (round-loads
           (mapcar (lambda (p h x)
                     `(when (< ,p %sf-e)
                        (set! ,h ,(%228-flags-head-form flags p))
                        ,@(when valuep `((set! ,x (~ ,vals ,p))))))
                   ps hs xs))
         (lane-pair
           (loop for h in hs for x in xs
                 append `(,@(when valuep
                              `((set! %sf-rv (if (= ,h 1u) ,x ,(%175-apply-binop fn '%sf-rv x)))))
                          (set! %sf-rc (+ %sf-rc ,h))))))
    (log:debug "228 flags expand ~s (warp rounds, ~d per lane): vals ~s flags ~s out ~s count ~s"
               kind v vals flags out count)
    `(progn
       (%warp-collective-check ,(if (eq kind :offsets) :offsets-from-flags :reduce-segments-by-flags))
       (let ((%sf-tk   (ordered-workgroup-id))
             (%sf-n    (length~ ,nvec))
             (%sf-nt   (* (get-num-groups 0) (get-num-groups 1) (get-num-groups 2)))
             (%sf-l    (get-local-linear-size))
             (%sf-lid  (get-local-linear-id))
             (%sf-lane (warp-lane))
             (%sf-wid  (to-ulong (warp-id)))
             (%sf-nw   (/ %sf-l (to-ulong (warp-size))))
             (%sf-rw   (* (to-ulong (warp-size)) ,(funcall ul v)))
             (%sf-tw   (* %sf-nt %sf-nw))
             (%sf-sc   (/ (+ %sf-n (- %sf-tw 1ul)) %sf-tw))
             (%sf-b    (* (+ (* %sf-tk %sf-nw) %sf-wid) %sf-sc))
             (%sf-e    (if (< (+ %sf-b %sf-sc) %sf-n) (+ %sf-b %sf-sc) %sf-n))
             (%sf-nr   (if (< %sf-b %sf-e) (/ (+ (- %sf-e %sf-b) (- %sf-rw 1ul)) %sf-rw) 0ul))
             (seg-flags-warp-c   (make-scratch-vector uint :match-num-warps-per-workgroup))
             ,@(when valuep `((seg-flags-warp-v (make-scratch-vector uint :match-num-warps-per-workgroup))))
             (seg-flags-status-c (make-scratch-vector ulong :match-num-workgroups :address-space :global))
             ,@(when valuep `((seg-flags-status-v (make-scratch-vector ulong :match-num-workgroups :address-space :global))))
             (seg-flags-epoch    (make-scratch-cell uint :address-space :global))
             (seg-flags-bcast-c  (make-scratch-cell uint))
             ,@(when valuep `((seg-flags-bcast-v (make-scratch-cell uint))))
             (%sf-wac 0u)
             ,@(when valuep `((%sf-wav ,identity)))
             (%sf-xc 0u)
             ,@(when valuep `((%sf-xv ,identity)))
             (%sf-ec 0u)
             ,@(when valuep `((%sf-ev ,identity)))
             (%sf-wc 0u)
             ,@(when valuep `((%sf-wv ,identity)))
             (%sf-gc 0u)
             ,@(when valuep `((%sf-gv ,identity))))
         ;; 1. the warp's aggregate pair, round by round
         (dotimes (%sf-q %sf-nr)
           (let (,@round-bindings)
             ,@round-loads
             ,@lane-pair
             ,@(%228-flags-round-scan fn identity valuep nil)
             ,@(when valuep `((set! %sf-wav ,(funcall comb '%sf-wac '%sf-wav '%sf-rtc '%sf-rtv))))
             (set! %sf-wac (+ %sf-wac %sf-rtc))))
         ;; 2. the warp's exclusive pair in the workgroup (its last lane carries the aggregate); the
         ;;    workgroup's total
         (set! %sf-xc (if (= %sf-lane (- (warp-size) 1u)) %sf-wac 0u))
         ,@(when valuep `((set! %sf-xv (if (= %sf-lane (- (warp-size) 1u)) %sf-wav ,identity))))
         ,@(%228-flags-warp-and-workgroup-scan fn identity valuep)
         ;; 3. the workgroup's pair over the earlier workgroups
         ,@(%228-flags-look-back fn identity valuep)
         ;; 4. the rounds again, from the warp's global pair
         (let ((%sf-cc (+ %sf-gc %sf-ec))
               ,@(when valuep `((%sf-cv ,(funcall comb '%sf-gc '%sf-gv '%sf-ec '%sf-ev)))))
           (dotimes (%sf-q %sf-nr)
             (let (,@round-bindings)
               ,@round-loads
               ,@lane-pair
               ,@(%228-flags-round-scan fn identity valuep t)
               (let ((%sf-cnt (+ %sf-cc %sf-rec))
                     ,@(when valuep `((%sf-run ,(funcall comb '%sf-cc '%sf-cv '%sf-rec '%sf-rev)))))
                 ,@(loop for p in ps for h in hs for x in xs
                         collect `(when (< ,p %sf-e)
                                    ,@(funcall step-body h p x)))
                 ,@(when tail
                     ;; this lane holds element N-1: it is in the last warp's range and in this lane's V
                     `((when (= %sf-e %sf-n)
                         (when (< ,(first ps) %sf-e)
                           (when (>= (+ ,(first ps) ,(funcall ul v)) %sf-n)
                             ,@tail))))))
               ,@(when valuep `((set! %sf-cv ,(funcall comb '%sf-cc '%sf-cv '%sf-rtc '%sf-rtv))))
               (set! %sf-cc (+ %sf-cc %sf-rtc))))
           ,@(when empty
               `((when (= %sf-n 0ul)
                   (when (= %sf-tk 0ul)
                     (when (= %sf-lid 0ul)
                       ,@empty)))))))
       (compiler-no-op))))

;;;; ===========================================================================================
;;;; Endeavour 228, step 6b -- reduce-segments :strategy :flat: a merge-path walk over the flags
;;;; machinery.  The work is split over the MERGE of the elements with the segment ENDS -- (oS - o0) + S
;;;; items -- so it is balanced whatever the segment lengths (one giant segment, empty ones).  Each item
;;;; is an element (folded) or the end of a segment (written, the fold reset); the segmented pair scan
;;;; and look-back of the flags forms carry a segment across lanes, warps and workgroups.
;;;; ===========================================================================================

(defvar *228-flat-probe* nil
  "TEMPORARY (228 step 6b ablation; delete at the fold): :nosearch skips the per-round lane search,
   :nowalk folds the candidates without the select walk.  Results are WRONG under a probe.")

(defparameter *228-flat-per-lane* 8
  "Endeavour 228, step 6b.  Merge items each lane holds in one round of reduce-segments :flat: a round
   is warp-size * this many consecutive items of the merge of elements and segment ends.  8: best on
   the H100 (2^24 giant 162 us, against 195 at 16 and 304 at 2; uniform1 278 against 404), within 10%
   of the BMG's best (giant 1275 against 1146 at 16).")

;; src/analysis/ops.lisp
(defun %228-flat-search-form (offsets lo hi d result)
  "Endeavour 228, step 6b.  Forms setting RESULT to the number of segments s in [LO, HI) whose END item
   lies before merge diagonal D -- the end of segment s is merge item (offsets[s+1] - %fl-o0) + s, an
   increasing function of s -- by binary search; LO, HI and D ulong forms (HI <= the segment count).
   %while, so lanes may take different trip counts: no collective inside."
  `((let ((%fl-lo ,lo)
          (%fl-hi ,hi))
      (%while (< %fl-lo %fl-hi)
        (let ((%fl-mid (/ (+ %fl-lo %fl-hi) 2ul)))
          (if (< (+ (- (to-ulong (~ ,offsets (+ %fl-mid 1ul))) %fl-o0) %fl-mid) ,d)
              (set! %fl-lo (+ %fl-mid 1ul))
              (set! %fl-hi %fl-mid))))
      (set! ,result %fl-lo))))

;; src/analysis/ops.lisp
(defun %228-segments-flat-form (fn vals offsets identity out)
  "Endeavour 228, step 6b.  reduce-segments :strategy :flat, inside %228-reduce-segments-expand's
   bindings (%rs-ns the segment count S, %rs-n = (length~ vals)).  The MERGE of the elements
   [o0, oS) (o0 = offsets[0], oS = offsets[S]) with the S segment ends has M = (oS - o0) + S items, the
   end of segment s at item (offsets[s+1] - o0) + s, after its last element.  scan-vec's split over
   the items: global warp G = TK*NW + warp-id (TK the ordered-workgroup-id) owns [G*SC, min((G+1)*SC, M)),
   SC = ceil(M / (NT*NW)), in rounds of W*V items (V = *228-flat-per-lane*), lane l the V at
   round + l*V.  A lane finds its position (s = the ends before it, j = o0 + d - s) by binary search:
   once per warp over all segments, then per round in the window [s_round, s_round + l*V] (each item
   is at most one end).  It loads its V candidate elements vals[j..j+V) and V candidate ends
   offsets[s+1..s+V] before walking: item i is the end of segment s when j = offsets[s+1], else element
   j.  The pair (ends, the fold since the last end) is the flags forms' segmented pair, so:
     1. per round the lane's pair, the warp's segmented scan (%228-flags-round-scan), the warp's
        aggregate; 2. the workgroup's exclusive scan of the aggregates (each warp's last lane carries
        it); 3. the look-back over workgroups (%228-flags-look-back); 4. the rounds again, ONE walk each:
        an element folds into the lane's run, an end of s writes OUT[s] (dropped past the end of OUT)
        and resets the run to IDENTITY -- except the lane's FIRST end, whose segment began before the
        lane: its run waits in %fl-first until the round scan gives the fold before the lane, then
        OUT[s] = fn(that, first).
   Each segment's end is one item, so each OUT[s] is written once, by one lane; an empty segment's run
   is IDENTITY.  Elements outside [o0, oS) are in no segment and never read.  Values cross memory as
   32 bits (the look-back's words): 32-bit elements only, checked in the type check.  Deterministic
   names -- never gensyms -- so Pass 1 and Pass 2 see the same scratch bindings."
  (let* ((v *228-flat-per-lane*)
         (pkg (symbol-package '%fl-o0))
         (ul (lambda (i) (intern (format nil "~dUL" i) pkg)))
         (u (lambda (i) (intern (format nil "~dU" i) pkg)))
         (idx (loop for i below v collect i))
         (xs (mapcar (lambda (i) (intern (format nil "%FL-X~d" i) pkg)) idx))
         (ys (mapcar (lambda (i) (intern (format nil "%FL-Y~d" i) pkg)) idx))
         (comb (lambda (lc lv rc rv) (%228-seg-combine fn lc lv rc rv)))
         ;; (sel k regs default): the register k names, k a uint form 0..V-1
         (sel (lambda (k regs default)
                (let ((form default))
                  (loop for i from (1- v) downto 0
                        do (setf form `(if (= ,k ,(funcall u i)) ,(nth i regs) ,form)))
                  form)))
         ;; a round's bindings: the lane's diagonal, its position, its candidates, its pair
         (round-bindings
           `((%fl-d (+ %fl-b (+ (* (to-ulong %sf-q) %fl-rw) (* (to-ulong %sf-lane) ,(funcall ul v)))))
             (%fl-s 0ul)
             (%fl-j 0ul)
             (%fl-k 0u)
             (%fl-m 0u)
             (%fl-run ,identity)
             (%fl-first ,identity)
             ,@(mapcar (lambda (x) `(,x ,identity)) xs)
             ,@(mapcar (lambda (y) `(,y (+ %fl-os 1ul))) ys)
             (%sf-rc 0u) (%sf-rv ,identity)
             (%sf-rtc 0u) (%sf-rtv ,identity)
             (%sf-rec 0u) (%sf-rev ,identity)))
         ;; find the lane's position, load its candidates (guards: inside the warp's items, the
         ;; segments' elements, the vector)
         (round-prologue
           `((when (< %fl-d %fl-e)
               ,@(%228-flat-search-form
                  offsets '%fl-sr
                  `(if (< (+ %fl-sr (* (to-ulong %sf-lane) ,(funcall ul v))) %rs-ns)
                       (+ (+ %fl-sr (* (to-ulong %sf-lane) ,(funcall ul v))) 1ul)
                       %rs-ns)
                  '%fl-d '%fl-s)
               (set! %fl-j (- (+ %fl-o0 %fl-d) %fl-s))
               ,@(loop for x in xs for i in idx
                       collect `(when (< (+ %fl-j ,(funcall ul i)) %fl-os)
                                  (when (< (+ %fl-j ,(funcall ul i)) %rs-n)
                                    (set! ,x (~ ,vals (+ %fl-j ,(funcall ul i)))))))
               ,@(loop for y in ys for i in idx
                       collect `(when (< (+ %fl-s ,(funcall ul i)) %rs-ns)
                                  (set! ,y (to-ulong (~ ,offsets (+ (+ %fl-s ,(funcall ul i)) 1ul)))))))))
         ;; walk the lane's V items.  WRITEP: an end writes OUT[s] -- but the lane's FIRST end keeps its
         ;; run in %fl-first instead, since that segment began before the lane (the round scan's exclusive
         ;; pair supplies the rest of it)
         (walk
           (lambda (writep)
             (loop for i in idx
                   collect `(when (< (+ %fl-d ,(funcall ul i)) %fl-e)
                              (if (= (+ %fl-j (to-ulong %fl-m)) ,(funcall sel '%fl-k ys '(+ %fl-os 1ul)))
                                  (progn
                                    ,@(when writep
                                        `((if (= %fl-k 0u)
                                              (set! %fl-first %fl-run)
                                              (when (< (+ %fl-s (to-ulong %fl-k)) (length~ ,out))
                                                (set! (~ ,out (+ %fl-s (to-ulong %fl-k))) %fl-run)))))
                                    (set! %fl-run ,identity)
                                    (set! %fl-k (+ %fl-k 1u)))
                                  (progn
                                    (set! %fl-run ,(%175-apply-binop fn '%fl-run (funcall sel '%fl-m xs identity)))
                                    (set! %fl-m (+ %fl-m 1u))))))))
         ;; the next round's first position: the last lane's, after its walk
         (advance
           `((set! %fl-sr (shuffle (+ %fl-s (to-ulong %fl-k)) (- (warp-size) 1u))))))
    `(when (> %rs-ns 0ul)
       (let ((%sf-tk   (ordered-workgroup-id))
             (%sf-nt   %rs-nt)
             (%sf-lid  %rs-lid)
             (%sf-lane (warp-lane))
             (%sf-wid  (to-ulong (warp-id)))
             (%sf-nw   %rs-nw)
             (%fl-o0   (to-ulong (~ ,offsets 0ul)))
             (%fl-os   (to-ulong (~ ,offsets %rs-ns)))
             (%fl-mm   (+ (- %fl-os %fl-o0) %rs-ns))
             (%fl-rw   (* %rs-w ,(funcall ul v)))
             (%fl-tw   (* %rs-nt %rs-nw))
             (%fl-sc   (/ (+ %fl-mm (- %fl-tw 1ul)) %fl-tw))
             (%fl-b    (* (+ (* %sf-tk %rs-nw) %sf-wid) %fl-sc))
             (%fl-e    (if (< (+ %fl-b %fl-sc) %fl-mm) (+ %fl-b %fl-sc) %fl-mm))
             (%fl-nr   (if (< %fl-b %fl-e) (/ (+ (- %fl-e %fl-b) (- %fl-rw 1ul)) %fl-rw) 0ul))
             (%fl-sb   0ul)
             (%fl-sr   0ul)
             (seg-flags-warp-c   (make-scratch-vector uint :match-num-warps-per-workgroup))
             (seg-flags-warp-v   (make-scratch-vector uint :match-num-warps-per-workgroup))
             (seg-flags-status-c (make-scratch-vector ulong :match-num-workgroups :address-space :global))
             (seg-flags-status-v (make-scratch-vector ulong :match-num-workgroups :address-space :global))
             (seg-flags-epoch    (make-scratch-cell uint :address-space :global))
             (seg-flags-bcast-c  (make-scratch-cell uint))
             (seg-flags-bcast-v  (make-scratch-cell uint))
             (%sf-wac 0u) (%sf-wav ,identity)
             (%sf-xc 0u)  (%sf-xv ,identity)
             (%sf-ec 0u)  (%sf-ev ,identity)
             (%sf-wc 0u)  (%sf-wv ,identity)
             (%sf-gc 0u)  (%sf-gv ,identity))
         ;; the warp's first position, by a search over every segment (all lanes alike)
         (when (< %fl-b %fl-e)
           ,@(%228-flat-search-form offsets '0ul '%rs-ns '%fl-b '%fl-sb))
         ;; 1. the warp's aggregate pair, round by round
         (set! %fl-sr %fl-sb)
         (dotimes (%sf-q %fl-nr)
           (let (,@round-bindings)
             ,@round-prologue
             ,@(funcall walk nil)
             (set! %sf-rc %fl-k)
             (set! %sf-rv %fl-run)
             ,@(%228-flags-round-scan fn identity t nil)
             (set! %sf-wav ,(funcall comb '%sf-wac '%sf-wav '%sf-rtc '%sf-rtv))
             (set! %sf-wac (+ %sf-wac %sf-rtc))
             ,@advance))
         ;; 2. the warp's exclusive pair in the workgroup; the workgroup's total
         (set! %sf-xc (if (= %sf-lane (- (warp-size) 1u)) %sf-wac 0u))
         (set! %sf-xv (if (= %sf-lane (- (warp-size) 1u)) %sf-wav ,identity))
         ,@(%228-flags-warp-and-workgroup-scan fn identity t)
         ;; 3. the workgroup's pair over the earlier workgroups
         ,@(%228-flags-look-back fn identity t)
         ;; 4. the rounds again, each lane's run from the fold since the last end before it
         (let ((%fl-cc (+ %sf-gc %sf-ec))
               (%fl-cv ,(funcall comb '%sf-gc '%sf-gv '%sf-ec '%sf-ev)))
           (set! %fl-sr %fl-sb)
           (dotimes (%sf-q %fl-nr)
             (let (,@round-bindings)
               ,@round-prologue
               ,@(funcall walk t)
               (set! %sf-rc %fl-k)
               (set! %sf-rv %fl-run)
               ,@(%228-flags-round-scan fn identity t t)
               ;; the lane's first end: its segment's fold before the lane, on the LEFT of the lane's part
               (when (> %fl-k 0u)
                 (when (< %fl-s (length~ ,out))
                   (set! (~ ,out %fl-s)
                         ,(%175-apply-binop fn (funcall comb '%fl-cc '%fl-cv '%sf-rec '%sf-rev) '%fl-first))))
               (set! %fl-cv ,(funcall comb '%fl-cc '%fl-cv '%sf-rtc '%sf-rtv))
               (set! %fl-cc (+ %fl-cc %sf-rtc))
               ,@advance)))))))

;; src/analysis/ops.lisp -- supersedes the copy above: :strategy :flat (step 6b)
(defun %228-normalize-reduce-segments-form (expr)
  "Endeavour 228, step 4.  reduce-segments form EXPR in its canonical shape,
     (REDUCE-SEGMENTS FN VALS OFFSETS IDENTITY OUT :strategy S :segments K :%broadcast B),
   S one of :auto :thread :warp :workgroup :flat (default :auto), K the segment count or NIL (step 5:
   NIL means (length~ offsets) - 1), B T or NIL.  :%broadcast is internal --
   the VJP emits it: OUT[j] += VALS[s] for every j of segment s, by atomic-add! (VALS then holds one
   value per SEGMENT, OUT one per element).  Idempotent.  Owns the argument refusals: VALS, OFFSETS and
   OUT name vectors, the keys come in pairs from the set, the strategy is a literal one of the four, OUT
   is neither VALS nor OFFSETS."
  (let ((keys '(:strategy :segments :%broadcast)))
    (when (< (length expr) 6)
      (%228-fail "reduce-segments takes a function, a values vector, an offsets vector, an identity and an output vector: (reduce-segments #'+ vals offsets 0.0 out).  Got ~s."
                 expr))
    (destructuring-bind (fn vals offsets identity out &rest tail) (cdr expr)
      (dolist (v (list vals offsets out))
        (unless (and v (symbolp v) (not (keywordp v)))
          (%228-fail "reduce-segments: ~s is not a vector.  reduce-segments reads a values vector and an offsets vector and writes one result per segment into an output vector, each named: (reduce-segments #'+ vals offsets 0.0 out)."
                     v)))
      (unless (evenp (length tail))
        (%228-fail "reduce-segments: the keys after the output vector come in pairs (:strategy :warp), got ~s." tail))
      (loop for (k nil) on tail by #'cddr
            do (unless (member k keys)
                 (%228-fail "reduce-segments: ~s is not one of its keys.  Its keys are :strategy -- :auto (the default), :thread, :warp, :workgroup or :flat -- and :segments, the number of segments when OFFSETS is longer than it needs to be (as offsets-from-flags leaves it)."
                            k)))
      (let ((s (or (getf tail :strategy) :auto))
            (b (%228-scan-vec-bool (getf tail :%broadcast) :%broadcast)))
        (unless (member s '(:auto :thread :warp :workgroup :flat))
          (%228-fail "reduce-segments: the strategy is :auto, :thread, :warp, :workgroup or :flat, written in the source (it picks the lowering), not ~s."
                     s))
        (unless b
          (when (eq out vals)
            (%228-fail "reduce-segments: the output ~s is also the values vector.  Another worker may still be reading the element a result is written over -- write the results into a separate vector of one element per segment."
                       out)))
        (when (eq out offsets)
          (%228-fail "reduce-segments: the output ~s is also the offsets vector.  Write the results into a separate vector of one element per segment."
                     out))
        `(,(car expr) ,fn ,vals ,offsets ,identity ,out :strategy ,s :segments ,(getf tail :segments) :%broadcast ,b)))))

;; src/analysis/ops.lisp -- supersedes the copy above: :strategy :flat (step 6b)
(defun %228-reduce-segments-expand (norm)
  "Endeavour 228, step 4.  The lowering of normalized reduce-segments form NORM (R2-R3, R5 of scan.md).
   Shared bindings (%rs-ns segments -- the :segments value when given
   (step 5), else (length~ offsets) - 1; %rs-nt workgroups of %rs-l threads, %rs-wg the workgroup's
   linear id, %rs-nw warps of %rs-w lanes), then the strategy's body.  :auto computes the strategy code
   %rs-st at run time from N = (length~ vals) -- of OUT when broadcasting, whose OUT is per element --
   against *228-segment-auto-thresholds* and runs one of the three bodies under a uniform condition.
   Step 6b: :flat (%228-segments-flat-form), a merge-path walk balanced over elements AND segment
   ends; :auto does not pick it yet.  Deterministic names -- never gensyms -- so Pass 1 and Pass 2 see the same scratch bindings."
  (destructuring-bind (op fn vals offsets identity out &key strategy segments %broadcast) norm
    (declare (ignore op))
    (destructuring-bind (t1 t2) *228-segment-auto-thresholds*
      (let ((code (ecase strategy (:thread 0) (:warp 1) (:workgroup 2) (:flat 3) (:auto nil))))
        `(progn
           (%warp-collective-check :reduce-segments)
           (let ((%rs-no  (length~ ,offsets))
                 (%rs-ns  ,(if segments
                             `(to-ulong ,segments)
                             '(if (> %rs-no 0ul) (- %rs-no 1ul) 0ul)))
                 (%rs-n   (length~ ,(if %broadcast out vals)))
                 (%rs-nt  (* (get-num-groups 0) (get-num-groups 1) (get-num-groups 2)))
                 (%rs-wg  (+ (get-workgroup-id 0)
                             (* (get-num-groups 0) (+ (get-workgroup-id 1)
                                                      (* (get-num-groups 1) (get-workgroup-id 2))))))
                 (%rs-l   (get-local-linear-size))
                 (%rs-lid (get-local-linear-id))
                 (%rs-w   (to-ulong (warp-size)))
                 (%rs-nw  (/ %rs-l %rs-w))
                 (%rs-st  ,(if code
                               (%228-int-literal code "u")
                               `(if (<= %rs-n (* %rs-ns ,(%228-int-literal t1 "ul"))) 0u
                                    (if (<= %rs-n (* %rs-ns ,(%228-int-literal t2 "ul"))) 1u 2u)))))
             ,@(cond
                 (%broadcast
                  (list (%228-segments-broadcast-form vals offsets out)))
                 (code
                  (list (ecase strategy
                          (:thread    (%228-segments-thread-form fn vals offsets identity out))
                          (:warp      (%228-segments-warp-form fn vals offsets identity out))
                          (:workgroup (%228-segments-workgroup-form fn vals offsets identity out))
                          (:flat      (%228-segments-flat-form fn vals offsets identity out)))))
                 (t
                  `((when (= %rs-st 0u) ,(%228-segments-thread-form fn vals offsets identity out))
                    (when (= %rs-st 1u) ,(%228-segments-warp-form fn vals offsets identity out))
                    (when (= %rs-st 2u) ,(%228-segments-workgroup-form fn vals offsets identity out))))))
           (compiler-no-op))))))

;; src/analysis/ops.lisp -- supersedes the copy above: :strategy :flat (step 6b)
(defun %228-reduce-segments-check-types (norm env context location)
  "Endeavour 228, step 4.  Refuses a reduce-segments whose VALS, OFFSETS or OUT is not a vector, whose
   offsets are not integers, whose VALS / OUT elements differ from the identity's type, or -- for a
   strategy that combines lanes (:warp, :workgroup, :auto) -- whose elements a shuffle cannot move; for :flat (step 6b), whose elements are not 32 bits."
  (destructuring-bind (op fn vals offsets identity out &key strategy segments %broadcast) norm
    (declare (ignore op fn segments %broadcast))
    (let ((ity (resolve-type-alias
                (get-single-value-type (analyze-expression identity env context location)))))
      (flet ((rank-1 (v what)
               (let* ((vt (semantic-node-type (analyze-expression v env context location)))
                      (rank (%get-tensor-arity vt)))
                 (unless (eql rank 1)
                   (%228-fail "reduce-segments: the ~a ~s must be a vector (a rank-1 tensor), but its type ~s ~a."
                              what v vt (if rank (format nil "has rank ~d" rank) "is not a tensor")))
                 (resolve-type-alias (semantic-node-type
                                      (analyze-expression `(~ ,v 0) env context location))))))
        (let ((ot (rank-1 offsets "offsets")))
          (log:debug "228 reduce-segments: offsets ~s elements ~s" offsets ot)
          (unless (and (symbolp ot) (member (symbol-name ot) '("UINT" "INT" "ULONG" "LONG") :test #'string=))
            (%228-fail "reduce-segments: the offsets ~s are ~a.  Offsets are segment start positions (CSR row pointers): uint, int, ulong or long."
                       offsets ot)))
        (dolist (v (remove-duplicates (list vals out)))
          (let ((et (rank-1 v (if (eq v out) "output" "values"))))
            (log:debug "228 reduce-segments: ~s elements ~s; identity ~s; strategy ~s" v et ity strategy)
            (unless (and (symbolp ity) (symbolp et) (string-equal (symbol-name et) (symbol-name ity)))
              (%228-fail "reduce-segments: the elements of ~s are ~a but the identity ~s is ~a.  The identity must have the element type -- write it as a ~a."
                         v et identity ity et))
            (unless (or (eq strategy :thread)
                        (member (symbol-name et) (mapcar #'symbol-name *shuffle-value-types*) :test #'string=))
              (%228-fail "reduce-segments: the elements of ~s are ~a.  The ~(~s~) strategy combines lanes with shuffles, which move ~{~(~a~)~^, ~} -- use :strategy :thread for other element types."
                         v et strategy *shuffle-value-types*))
            (when (and (eq strategy :flat)
                       (not (member (symbol-name et) '("UINT" "INT" "FLOAT") :test #'string=)))
              (%228-fail "reduce-segments: the elements of ~s are ~a.  :strategy :flat carries each workgroup's partial fold to the next through a 32-bit word of its look-back, so it reduces 32-bit uint, int or float elements -- use :thread, :warp or :workgroup for ~a."
                         v et et))))))))

;; TEMPORARY (endeavour 228, step 6a tuning) -- do NOT fold into src; delete at the fold.  Lets one H100
;; rental sweep the per-lane count: CRISP_228_PER_LANE=2|4|8 in the environment of crisp-compile sets
;; *228-scan-vec-per-lane* and *228-flags-per-lane* when the program starts.
(defun %228-per-lane-from-env ()
  "Endeavour 228, step 6a, TEMPORARY tuning knob: read CRISP_228_PER_LANE (a positive integer) and set
   the per-lane element counts of scan-vec's and the flags forms' warp rounds from it."
  (let* ((e (uiop:getenv "CRISP_228_PER_LANE"))
         (v (and e (ignore-errors (parse-integer e)))))
    (when (and v (plusp v))
      (setf *228-scan-vec-per-lane* v
            *228-flags-per-lane* v
            *228-flat-per-lane* v)
      (log:info "228: per-lane count ~d from CRISP_228_PER_LANE" v))
    (let ((p (uiop:getenv "CRISP_228_PROBE")))
      (when (and p (plusp (length p)))
        (setf *228-flat-probe* (intern (string-upcase p) :keyword))))))
(uiop:register-image-restore-hook '%228-per-lane-from-env nil)

;; TEMPORARY (endeavour 228, step 6b probe for BUG 217) -- do NOT fold; delete at the fold.
(cffi:defcfun ("LLVMPassBuilderOptionsSetSLPVectorization" %228-pbo-set-slp) :void
  (options :pointer) (enable :int))
(cffi:defcfun ("LLVMPassBuilderOptionsSetLoopVectorization" %228-pbo-set-loop-vec) :void
  (options :pointer) (enable :int))

;; src/compiler.lisp -- TEMPORARY probe copy (delete at the fold): CRISP_228_NO_SLP
(defun %run-passes-in-process (input-ll-file output-ll-file passes-string)
  "Parse INPUT-LL-FILE into a fresh context, run PASSES-STRING (new pass manager)
   in-process via the loaded libLLVM, and write the optimized IR to
   OUTPUT-LL-FILE.  Returns T on success, NIL on any failure (caller falls back
   to the unoptimized IR)."
  (handler-case
      (let ((ctx (crisp.llvm-bindings::llvm-context-create)))
        (unwind-protect
            (cffi:with-foreign-objects ((mbuf :pointer) (modout :pointer) (msg :pointer))
              (setf (cffi:mem-ref msg :pointer) (cffi:null-pointer))
              (cond
                ((not (zerop (crisp.llvm-bindings::llvm-create-memory-buffer-with-contents-of-file
                              (namestring input-ll-file) mbuf msg)))
                 (log:warn "in-process opt: read failed") nil)
                ((not (zerop (crisp.llvm-bindings::llvm-parse-ir-in-context
                              ctx (cffi:mem-ref mbuf :pointer) modout msg)))
                 (log:warn "in-process opt: parse failed") nil)
                (t
                 (let* ((module (cffi:mem-ref modout :pointer))
                        (tm     (%make-target-machine-for-module module))
                        (opts   (crisp.llvm-bindings::llvm-create-pass-builder-options)))
                   ;; TEMPORARY (228 step 6b probe, BUG 217): CRISP_228_NO_SLP turns the vectorizers off
                   (when (uiop:getenv "CRISP_228_NO_SLP")
                     (log:info "228 probe: SLP and loop vectorization OFF")
                     (%228-pbo-set-slp opts 0)
                     (%228-pbo-set-loop-vec opts 0))
                   (unwind-protect
                       (let ((err (crisp.llvm-bindings::llvm-run-passes
                                   module (or (uiop:getenv "CRISP_228_PIPELINE") passes-string) tm opts)))
                         (if (cffi:null-pointer-p err)
                             (let ((s (crisp.llvm-bindings:llvm-print-module-to-string module)))
                               (unwind-protect
                                   (with-open-file (o output-ll-file :direction :output
                                                      :if-exists :supersede
                                                      :if-does-not-exist :create)
                                     (write-string (cffi:foreign-string-to-lisp s) o))
                                 (crisp.llvm-bindings:llvm-dispose-message s))
                               (log:info "in-process opt (~a) -> ~a" passes-string output-ll-file)
                               t)
                             (progn
                               (log:warn "in-process opt: RunPasses failed: ~a"
                                         (crisp.llvm-bindings::llvm-get-error-message err))
                               nil)))
                     (crisp.llvm-bindings::llvm-dispose-pass-builder-options opts)
                     (unless (cffi:null-pointer-p tm)
                       (crisp.llvm-bindings::llvm-dispose-target-machine tm))
                     (crisp.llvm-bindings::llvm-dispose-module module))))))
          (crisp.llvm-bindings::llvm-context-dispose ctx)))
    (error (e)
      (log:warn "in-process opt threw (~a), using unoptimized IR" e)
      nil)))

;; src/analysis/ops.lisp -- supersedes the copy above: tuned in step 6c (2026-12-27)
(defparameter *228-segment-auto-thresholds* '(64 1024)
  "Endeavour 228, step 4 (R3); tuned in step 6c.  reduce-segments :auto, by the AVERAGE segment length
   N/S at run time: :thread up to the first, :warp up to the second, :workgroup above.  64: at 2^24 an
   average of 32 runs fastest on :thread (H100 76 us against :warp's 89; BMG 170 against 485) and 128
   on :warp (H100 33 against 76).  1024: at 1000 :warp still beats :workgroup (H100 35 against 49).
   The average cannot see skew -- one giant segment among short ones -- for which :flat is the answer.")

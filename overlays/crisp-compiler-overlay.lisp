;;;; HOT-PATCH OVERLAY for CRISP.COMPILER
;;;;
;;;; INSTRUCTIONS:
;;;; 1. APPEND new/fixed function definitions to the end of this file.
;;;; 2. Add a comment naming the original file (e.g. ;; src/compiler.lisp).
;;;; 3. Do not modify the original file in src/ until cleanup time.
;;;;
;;;; EMPTY as of 2026-12-28 -- endeavour 228 (scan-warp / scan-workgroup, scan-vec, reduce-segments with
;;;; :thread / :warp / :workgroup / :flat / :auto, offsets-from-flags, reduce-segments-by-flags) folded into
;;;; src/ by script (put_temp_files_here/228-fold/fold.py: LIVE copies by offset; 92 forms, 65 live, one
;;;; capture wrapper MERGED):
;;;;   * new      -> src/analysis/ops.lisp: one 228 block at the end (the specials, the %228-* lowerings and
;;;;                 checks, register-228-scan-analyzers, the four scan-operator macrolets);
;;;;                 src/autodiff.lisp: the five %228-vjp-* + ONE eval-when of six register-vjp
;;;;   * replaced -> *176-implicit-scratch-specs* (ops), *warp-collective-operator-names* (codegen),
;;;;                 *ad-versioned-reductions* (macros)
;;;;   * merged   -> the register-ops-analyzers wrapper: (register-228-scan-analyzers) is its last call
;;;;   * dropped  -> 27 dead copies, *228-original-register-ops-analyzers*, the TEMPORARY probes
;;;;                 (CRISP_228_PER_LANE / _PROBE / _NO_SLP / _PIPELINE; kept in 228-fold/overlay-with-probes.lisp)
;;;;   Patched directly during the endeavour: tests/verify-autodiff-runner.lisp.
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

;;;; ============================================================================================
;;;; Endeavour 230: def-parameter, -D, and #+ / #- keyed on parameters.
;;;; Design + decision log: tests/spec/230-def-parameter/def-parameter.md.
;;;;
;;;; Everything happens while a .crisp file is READ (every read site binds *package* to
;;;; :crisp-language, and only then do these hooks act):
;;;;   * the `(` reader registers a top-level (def-parameter NAME DEFAULT) and drops it, and replaces
;;;;     parameter symbols in every list it returns by their value token, IN PLACE (endeavour 193 keys
;;;;     source lines on each list's identity);
;;;;   * #+ / #- test parameters, not *features*;
;;;;   * -D values (*230-defines*, set by the CLI / API / spec runner) override defaults as they register.
;;;; initialize-compiler and each read of a compile unit reset the table; compile-module refuses a -D
;;;; naming no def-parameter.
;;;; ============================================================================================

;; src/reader.lisp
(defvar *230-parameters* (make-hash-table :test 'equal)
  "Endeavour 230.  The def-parameters of the compile unit being read: NAME (upcased string) ->
   plist (:name NAME :type CRISP-TYPE :token TOKEN :value VALUE :source :default|:flag).  TOKEN is
   the Crisp literal put in place of the name (3.0, 7, |100UL|, TRUE); VALUE is its Lisp value
   (a number, or T / NIL for a bool).")

;; src/reader.lisp
(defvar *230-defines* nil
  "Endeavour 230.  The -D flags of this compile, as given (\"-DSCALE=5\" ...).  Set by the CLI (main),
   bound by the compile API and the spec runner.  Parsed and checked by %230-parsed-defines.")

;; src/reader.lisp
(defvar *230-substituted* (make-hash-table :test 'eq :weakness :key)
  "Endeavour 230.  Each cons whose CAR the reader replaced by a parameter's value -> the parameter's
   name, so a binding position that held a parameter name can be refused by name (decision 6).")

;; src/reader.lisp
(defvar *230-list-depth* 0
  "Endeavour 230.  How many `(` readers are active: 0 when the list being read is a top-level form.")

;; src/reader.lisp
(defvar *230-no-substitute* nil
  "Endeavour 230.  True while reading a #+ / #- test or a -D value: no substitution there.")

;; src/reader.lisp
(defvar *230-in-conditional* nil
  "Endeavour 230.  True while READ takes the form after a #+ / #- whose test held.")

;; src/reader.lisp
(defvar *230-registered-marker* (make-symbol "230-REGISTERED")
  "Endeavour 230.  What the `(` reader returns for a def-parameter read under #+ / #- (a reader macro
   returning no values there would make READ take the NEXT form as the conditional's).")

;; src/reader.lisp
(defun %230-fail (fmt &rest args)
  "Endeavour 230.  Signal a crisp-compiler-error whose message is FMT applied to ARGS."
  (let ((msg (apply #'format nil fmt args)))
    (log:debug "230: ~a" msg)
    (error 'crisp-compiler-error :message msg)))

;; src/reader.lisp
(defun %230-reset-parameters ()
  "Endeavour 230.  Forget the def-parameters (initialize-compiler, and each read of a compile unit --
   crisp-compile reads its files once per target).  The -D flags (*230-defines*) are kept."
  (clrhash *230-parameters*)
  (clrhash *230-substituted*)
  (log:debug "230: parameters reset; -D flags ~s" *230-defines*))

;; src/reader.lisp
(defun %230-crisp-reading-p ()
  "Endeavour 230.  True while .crisp source is being read for real (not skipped by *read-suppress*)."
  (and (not *read-suppress*)
       (eq *package* (find-package :crisp-language))))

;; src/reader.lisp
(defun %230-parsed-defines ()
  "Endeavour 230.  *230-defines* as a list of (NAME VALUE-STRING FLAG): NAME upcased.  A flag that is
   not -DNAME=VALUE, or a name given twice, is a compile error."
  (let ((out '()))
    (dolist (flag *230-defines* (nreverse out))
      (let* ((body (subseq flag 2))
             (eq-pos (position #\= body))
             (name (and eq-pos (string-upcase (subseq body 0 eq-pos))))
             (value (and eq-pos (subseq body (1+ eq-pos)))))
        (when (or (null eq-pos) (zerop (length name)) (zerop (length value)))
          (%230-fail "~a: a -D flag is -DNAME=VALUE, without spaces (e.g. -DMAX_INDEX=40)" flag))
        (when (assoc name out :test #'string=)
          (%230-fail "~a: -D~a is given twice" flag (subseq body 0 eq-pos)))
        (push (list name value flag) out)))))

;; src/reader.lisp
(defparameter *230-parameter-types*
  '(char uchar short ushort int uint long ulong half bfloat16 float double bool)
  "Endeavour 230.  The types a def-parameter can have: the scalar types with a literal form.")

;; src/reader.lisp
(defun %230-integer-range (type)
  "Endeavour 230.  (values LOW HIGH) of integer TYPE, or NIL when TYPE is not an integer type."
  (case type
    (char (values -128 127))           (uchar (values 0 255))
    (short (values -32768 32767))      (ushort (values 0 65535))
    (int (values (- (expt 2 31)) (1- (expt 2 31))))  (uint (values 0 (1- (expt 2 32))))
    (long (values (- (expt 2 63)) (1- (expt 2 63)))) (ulong (values 0 (1- (expt 2 64))))
    (t nil)))

;; src/reader.lisp
(defun %230-suffix (type)
  "Endeavour 230.  The literal suffix of TYPE (\"\" for int and float)."
  (ecase type
    (char "C") (uchar "UC") (short "S") (ushort "US") (int "") (uint "U") (long "L") (ulong "UL")
    (half "H") (bfloat16 "BF") (float "") (double "D")))

;; src/reader.lisp
(defun %230-a-type (type)
  "Endeavour 230.  TYPE with its article, for messages: \"an int\", \"a ulong\"."
  (format nil "~:[a~;an~] ~(~a~)" (eq type 'int) type))

;; src/reader.lisp
(defun %230-literal (obj)
  "Endeavour 230.  If OBJ is a Crisp literal -- an integer (int), a float (float), a suffixed literal
   (100ul, 0.25d, 0.5h ...) or true / false -- (values CRISP-TYPE LISP-VALUE), else NIL.  A bool's
   value is T / NIL."
  (cond ((integerp obj) (values 'int obj))
        ((floatp obj) (values 'float obj))
        ((and (symbolp obj) obj (not (eq obj t)) (not (keywordp obj)))
         (let ((lit (ignore-errors (%try-parse-typed-literal obj nil))))
           (when (and lit (semantic-literal-p lit))
             (let ((type (semantic-literal-value-type lit))
                   (value (semantic-literal-value lit)))
               (if (eq type 'bool)
                   (values 'bool (eql value 1))
                   (values type value))))))
        (t nil)))

;; src/reader.lisp
(defun %230-d-token (name type value-string flag)
  "Endeavour 230 (decision 3).  The token and value -D gives parameter NAME of TYPE: VALUE-STRING read
   as TYPE.  The suffix may be left off; the value must fit TYPE; a suffix, if given, must match.
   Returns (values TOKEN VALUE)."
  (when (eq type 'bool)
    (cond ((string-equal value-string "true") (return-from %230-d-token (values (intern "TRUE" :crisp-language) t)))
          ((string-equal value-string "false") (return-from %230-d-token (values (intern "FALSE" :crisp-language) nil)))
          (t (%230-fail "~a: ~a is a bool parameter; give it true or false" flag name))))
  (let* ((obj (handler-case
                  (let ((*package* (find-package :crisp-language))
                        (*read-eval* nil)
                        (*230-no-substitute* t))
                    (multiple-value-bind (o end) (read-from-string value-string)
                      (if (string= "" (string-trim " " (subseq value-string end))) o '%230-junk)))
                (error () '%230-junk)))
         (not-literal (lambda ()
                        (%230-fail "~a: a -D value must be a literal (a number, or true / false), not an expression"
                                   flag))))
    (when (or (consp obj) (eq obj '%230-junk)) (funcall not-literal))
    (multiple-value-bind (lit-type lit-value) (%230-literal obj)
      (unless lit-type (funcall not-literal))
      (when (eq lit-type 'bool)
        (%230-fail "~a: ~a is ~a parameter, and ~a is a bool" flag name (%230-a-type type) value-string))
      (let ((suffixed (symbolp obj)))
        (when (and suffixed (not (eq lit-type type)))
          (%230-fail "~a: ~a is ~a parameter, and ~a is ~a; leave the suffix off or write it as ~a"
                     flag name (%230-a-type type) value-string (%230-a-type lit-type) (%230-a-type type)))
        (multiple-value-bind (lo hi) (%230-integer-range type)
          (cond
            (lo                                  ; an integer parameter
             (unless (integerp lit-value)
               (%230-fail "~a: ~a is ~a parameter, and ~a is not an integer" flag name (%230-a-type type) value-string))
             (unless (<= lo lit-value hi)
               (%230-fail "~a: ~a is ~a parameter, and ~a is out of its range (~d to ~d)"
                          flag name (%230-a-type type) value-string lo hi))
             (values (cond (suffixed obj)
                           ((eq type 'int) lit-value)
                           (t (intern (format nil "~d~a" lit-value (%230-suffix type)) :crisp-language)))
                     lit-value))
            (t                                   ; a floating parameter
             (let ((digits (if (integerp lit-value) (format nil "~d.0" lit-value) (string-trim " " value-string))))
               (values (cond (suffixed obj)
                             ((eq type 'float) (float lit-value 1.0))
                             (t (intern (string-upcase (format nil "~a~a" digits (%230-suffix type)))
                                        :crisp-language)))
                       (if (eq type 'double) (coerce lit-value 'double-float) (float lit-value 1.0)))))))))))

;; src/reader.lisp
(defun %230-c-identifier-p (name)
  "Endeavour 230 (decision 7).  True when string NAME follows the C identifier rules."
  (and (plusp (length name))
       (not (digit-char-p (cl:char name 0)))
       (every (lambda (c) (or (alphanumericp c) (char= c #\_))) name)))

;; src/reader.lisp
(defun %230-register (form)
  "Endeavour 230.  Register the top-level (def-parameter NAME DEFAULT), with a -D override if one was
   given.  Every rule of decisions 2 and 7 is checked here, as the form is read."
  (let ((args (cdr form)))
    (unless (and args (symbolp (first args)) (first args) (not (keywordp (first args))))
      (%230-fail "def-parameter needs a name and a default value, e.g. (def-parameter MAX_INDEX 100ul)"))
    (let* ((sym (first args))
           (name (symbol-name sym)))
      (unless (%230-c-identifier-p name)
        (%230-fail "~a: a def-parameter name follows the C identifier rules (letters, digits and underscores, not starting with a digit), e.g. ~a"
                   name (substitute #\_ #\- name)))
      (unless (cdr args)
        (%230-fail "def-parameter ~a needs a default value, e.g. (def-parameter ~a 0); its literal form is the parameter's type"
                   name name))
      (when (cddr args)
        (%230-fail "def-parameter ~a takes a name and a default value only; the default's literal form is the type (100ul, 1.0d, true ...)"
                   name))
      (when (gethash name *230-parameters*)
        (%230-fail "~a is already a def-parameter" name))
      (let ((default (second args)))
        (multiple-value-bind (type value) (%230-literal default)
          (unless type
            (%230-fail "def-parameter ~a: the default must be a literal -- a number such as 100ul or 1.5, or true / false -- not ~s"
                       name default))
          (unless (member type *230-parameter-types*)
            (%230-fail "def-parameter ~a: ~(~a~) is not a parameter type" name type))
          (let* ((define (find name (%230-parsed-defines) :key #'first :test #'string=))
                 (rec (if define
                          (multiple-value-bind (tok val) (%230-d-token name type (second define) (third define))
                            (list :name name :type type :token tok :value val :source :flag))
                          (list :name name :type type :token default :value value :source :default))))
            (setf (gethash name *230-parameters*) rec)
            (log:debug "230: def-parameter ~s" rec)
            rec))))))

;; src/reader.lisp
(defun %230-def-parameter-form-p (form)
  "Endeavour 230.  True when FORM is (def-parameter ...)."
  (and (consp form) (symbolp (car form)) (string= (symbol-name (car form)) "DEF-PARAMETER")))

;; src/reader.lisp
(defun %230-parameter-of (sym)
  "Endeavour 230.  The record of the parameter named by symbol SYM, or NIL."
  (and sym (symbolp sym) (not (keywordp sym)) (not (eq sym t))
       (gethash (symbol-name sym) *230-parameters*)))

;; src/reader.lisp
(defun %230-substitute-list (list)
  "Endeavour 230.  Replace, IN PLACE, every element of LIST that names a parameter by the parameter's
   token (inner lists were handled when they were read).  Records each replaced cons."
  (loop for cell on list
        while (consp cell)
        do (let ((rec (%230-parameter-of (car cell))))
             (when rec
               (setf (car cell) (getf rec :token))
               (setf (gethash cell *230-substituted*) (getf rec :name))))))

;; src/reader.lisp
(defparameter *230-loop-forms*
  '("DOTIMES" "DOTIMES+" "DEC-TIMES" "DEC-TIMES+" "DEC-TIMES-BY-HALF" "DEC-TIMES-BY-HALF+"
    "DEC-TIMES-BY-FACTOR" "DEC-TIMES-BY-FACTOR+" "DO-TIMES-BY-DOUBLING" "DO-TIMES-BY-DOUBLING+"
    "DO-TIMES-BY-MULTIPLY" "DO-TIMES-BY-MULTIPLY+" "DO-POWER-STEP" "DO-POWER-STEP+"
    "DEC-POWER-STEP" "DEC-POWER-STEP+")
  "Endeavour 230.  The forms whose second element is (VAR ...): a parameter may not be VAR.")

;; src/reader.lisp
(defun %230-check-rebinding (form)
  "Endeavour 230 (decision 6).  Refuse FORM when it binds or sets a parameter's name: a let binding,
   a loop variable, a function or kernel name or parameter, or set!'s place."
  (flet ((check (cell)
           (let ((name (and (consp cell) (gethash cell *230-substituted*))))
             (when name
               (%230-fail "~a is a def-parameter: a value, not a variable -- it cannot be bound or set!; rename the variable"
                          name)))))
    (let ((op (and (symbolp (car form)) (symbol-name (car form)))))
      (cond
        ((null op))
        ((string= op "LET")
         (when (listp (second form))
           (dolist (b (second form))
             (when (consp b)
               (loop for cell on b while (consp (cdr cell)) do (check cell))))))
        ((member op *230-loop-forms* :test #'string=)
         (check (and (consp (second form)) (second form))))
        ((member op '("DEF-FUNCTION" "DEF-KERNEL" "DEF-KERNEL-EXACT" "DEF-GRID-FUNCTION") :test #'string=)
         (check (cdr form))
         (when (listp (third form))
           (loop for cell on (third form) while (consp cell) do (check cell))))
        ((string= op "SET!")
         (check (cdr form)))))))

;; src/reader.lisp
(defun %230-paren-reader (stream char)
  "Endeavour 230.  The `(` reader: endeavour 193's (source lines), then, while .crisp source is read,
   a top-level def-parameter is registered and dropped, and parameter names are replaced by their
   values in the list read."
  (if (not (%230-crisp-reading-p))
      (%193-paren-reader stream char)
      (let* ((top (zerop *230-list-depth*))
             (form (let ((*230-list-depth* (1+ *230-list-depth*)))
                     (%193-paren-reader stream char))))
        (cond
          ((%230-def-parameter-form-p form)
           (unless top
             (%230-fail "def-parameter is a top-level form: ~s" form))
           (%230-register form)
           ;; dropped: no values (READ goes on to the next form), or under #+ / #- the marker
           (if *230-in-conditional* *230-registered-marker* (values)))
          (t
           (when (and (consp form) (not *230-no-substitute*) (plusp (hash-table-count *230-parameters*)))
             (%230-substitute-list form)
             (%230-check-rebinding form))
           form)))))

;; src/reader.lisp
(defun %230-feature-true-p (test sign)
  "Endeavour 230 (decision 5).  The truth of the #+ / #- TEST: a parameter name (false is false and
   numeric zero), or (not e) / (and e ...) / (or e ...).  SIGN is #\\+ or #\\- (for messages)."
  (labels ((fail-shape ()
             (%230-fail "#~a~(~s~): a #+ / #- test is a def-parameter name, or (not ..) / (and ..) / (or ..) of them"
                        sign test))
           (truth (e)
             (cond
               ((and (symbolp e) e (not (keywordp e)))
                (let ((rec (gethash (symbol-name e) *230-parameters*)))
                  (unless rec
                    (%230-fail "#~a~(~a~): there is no def-parameter named ~a (a def-parameter must come before the #~a that tests it)"
                               sign (if (eq e test) e (format nil "~s" test)) (symbol-name e) sign))
                  (let ((v (getf rec :value)))
                    (if (numberp v) (not (zerop v)) (and v t)))))
               ((and (consp e) (symbolp (car e)))
                (let ((op (symbol-name (car e))))
                  (cond ((and (string= op "NOT") (= (length e) 2)) (not (truth (second e))))
                        ((string= op "AND") (every #'truth (cdr e)))
                        ((string= op "OR") (some #'truth (cdr e)))
                        (t (fail-shape)))))
               (t (fail-shape)))))
    (truth test)))

;; src/reader.lisp
(defun %230-read-conditional (stream sign)
  "Endeavour 230.  Read #+ / #- (SIGN #\\+ / #\\-) in .crisp source: the test, then the next form,
   which is returned when the test agrees with SIGN and skipped otherwise."
  (let* ((test (let ((*230-no-substitute* t)) (read stream t nil t)))
         (keep (eq (%230-feature-true-p test sign) (char= sign #\+))))
    (log:debug "230: #~a~s -> ~:[skip~;read~]" sign test keep)
    (if keep
        (let ((form (let ((*230-in-conditional* t)) (read stream t nil t))))
          (if (eq form *230-registered-marker*) (values) form))
        (let ((*read-suppress* t))
          (read stream t nil t)
          (values)))))

;; src/reader.lisp
(defvar *230-cl-sharp-plus* (get-dispatch-macro-character #\# #\+)
  "Endeavour 230.  SBCL's own #+, used for everything that is not .crisp source.")

;; src/reader.lisp
(defvar *230-cl-sharp-minus* (get-dispatch-macro-character #\# #\-)
  "Endeavour 230.  SBCL's own #-, used for everything that is not .crisp source.")

;; src/reader.lisp
(defun %230-sharp-plus (stream sub-char arg)
  "Endeavour 230.  #+ : on parameters in .crisp source, SBCL's otherwise."
  (if (%230-crisp-reading-p)
      (%230-read-conditional stream #\+)
      (funcall *230-cl-sharp-plus* stream sub-char arg)))

;; src/reader.lisp
(defun %230-sharp-minus (stream sub-char arg)
  "Endeavour 230.  #- : on parameters in .crisp source, SBCL's otherwise."
  (if (%230-crisp-reading-p)
      (%230-read-conditional stream #\-)
      (funcall *230-cl-sharp-minus* stream sub-char arg)))

;; src/reader.lisp
(defun %230-check-defines-used ()
  "Endeavour 230.  After the whole compile unit is read: every -D must name a def-parameter."
  (dolist (d (%230-parsed-defines))
    (unless (gethash (first d) *230-parameters*)
      (%230-fail "~a: there is no def-parameter named ~a" (third d) (first d)))))

;; src/reader.lisp
(defun %230-param-of-token (sym)
  "Endeavour 230.  The record of the parameter whose value token is the symbol SYM, or NIL."
  (and (symbolp sym)
       (loop for rec being the hash-values of *230-parameters*
             when (and (symbolp (getf rec :token)) (eq (getf rec :token) sym)) return rec)))

;; src/reader.lisp
(defun %230-macroexpand-hook (expander form env)
  "Endeavour 230.  *macroexpand-hook*: a defmacro's own Lisp logic that meets a suffixed parameter value
   (|3U| is a symbol to Lisp, so it is an unbound variable there) gets an error naming the parameter
   and the fix, not SBCL's \"The variable |3U| is unbound\"."
  (if (zerop (hash-table-count *230-parameters*))
      (funcall expander form env)
      (handler-bind
          ((unbound-variable
             (lambda (c)
               (let ((rec (%230-param-of-token (cell-error-name c))))
                 (when rec
                   (if (eq (getf rec :type) 'bool)
                       (%230-fail "~a is a bool parameter (~(~a~)); a macro's own logic cannot test it -- use #+~(~a~) / #-~(~a~) around the forms instead"
                                  (getf rec :name) (getf rec :token) (getf rec :name) (getf rec :name))
                       (%230-fail "~a is ~(~a~); a macro's own logic needs an unsuffixed default, such as (def-parameter ~a ~a)"
                                  (getf rec :name) (getf rec :token) (getf rec :name) (getf rec :value))))))))
        (funcall expander form env))))

;; src/reader.lisp
(defun %230-serialize-parameters (stream)
  "Endeavour 230.  The .metacrisp (:parameters ...) section: each parameter's name, type, value (a bool
   as :true / :false) and source (:default or :flag).  Nothing when there are none."
  (when (plusp (hash-table-count *230-parameters*))
    (format stream "(:parameters~%")
    (dolist (rec (sort (alexandria:hash-table-values *230-parameters*) #'string< :key (lambda (r) (getf r :name))))
      (let ((v (getf rec :value)))
        (format stream "  (:name ~s :type ~s :value ~s :source ~s)~%"
                (getf rec :name)
                (intern (symbol-name (getf rec :type)) :keyword)
                (if (eq (getf rec :type) 'bool) (if v :true :false) v)
                (getf rec :source))))
    (format stream ")~%~%")))

;; src/reader.lisp -- the reader hooks (installed in the standard readtable, as ## and `(` are)
(set-macro-character #\( #'%230-paren-reader)
(set-dispatch-macro-character #\# #\+ #'%230-sharp-plus)
(set-dispatch-macro-character #\# #\- #'%230-sharp-minus)
(setf *macroexpand-hook* #'%230-macroexpand-hook)


;; src/compiler.lisp  (whole-function copy, endeavour 230)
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
   Endeavour 224: registers the built-in complex templates (%224-register-builtin-complex).
   Endeavour 230: forgets the def-parameters (%230-reset-parameters); the -D flags are kept."
  (%194-clear-summaries)
  (%230-reset-parameters)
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

;; src/analysis/core.lisp  (whole-function copy, endeavour 230)
(defun compile-module (forms module builder di-builder di-compile-unit location-map)
  "Orchestrates the multi-pass compilation of a list of top-level forms.
   When --differentiate is enabled, pre-injects shadow def-struct forms for
   AD support before any of the passes see the forms list.
   Endeavour 230: the whole unit is read by now, so every -D must name a def-parameter."
  (%230-check-defines-used)
  (log:debug "*crisp-types*: ~s~%*expression-analyzers*: ~s"
             (alexandria:hash-table-keys *crisp-types*)
             (alexandria:hash-table-keys *expression-analyzers*))

  (let ((forms (if *differentiate-p*
                   (%inject-shadow-struct-forms forms)
                   forms)))
    ;; Pass 1: Gather all function signatures and build the call graph.
    (let ((*call-graph* (make-hash-table))
          (*originator-functions* (make-hash-table))
          (*implicit-arg-map* (make-hash-table)) ; Rebind for a clean state per module.
          (*async-barrier-modes* (make-hash-table)) ; Endeavor 137: barrier var -> mode.
          (*scratch-tile-dims* (make-hash-table :test 'equal)) ; Endeavor 137: (fn.tile) -> box-dims.
          (*async-barrier-load-count* (make-hash-table)) ; Endeavor 137: barrier -> #block loads.
          (*async-barrier-ring-counts* (make-hash-table)) ; Endeavor 138: barrier-ring -> ring-count.
          (*async-barrier-initial-phase* (make-hash-table)) ; Endeavor 139: ring -> initial await phase.
          (*call-site-args* (make-hash-table))      ; Endeavor 137: fn -> (callee . args) list.
          ;; NB: *tma-descriptor-info* is a PERSISTENT global (cleared via clrhash in the compiler
          ;; reset, like *implicit-scratch-size-expr-map*) — metadata emission reads it AFTER
          ;; compile-module returns, so it must NOT be dynamically rebound here.
          (*scratch-cell-counter* 0)) ; Reset counter for deterministic naming
      (let ((*defer-struct-validation* t)
            (*pending-struct-definitions* nil))
        (analyze-signatures-pass forms)
        ;; Now finalize any structs that were deferred
        (finalize-struct-definitions))

      ;; Pass 1.5: Propagate implicit argument requirements up the call graph.
      (propagate-implicit-arguments)

      ;; Pass 2: Now that all signatures are known, compile the function bodies.
      ;; Reset counter so codegen (Pass 2) generates the same unique IDs as Pass 1
      (setf *scratch-cell-counter* 0)
      (log:info "Reset *scratch-cell-counter* to 0 for Pass 2 Codegen")
      (compile-forms-pass forms module builder di-builder di-compile-unit location-map)
      ;; Endeavor 137 Phase 2c: resolve CUtensorMap descriptors' describes/box-dims through the
      ;; carrier chain.  Runs AFTER Pass 2 so *kernel-declared-signatures* (populated by each
      ;; def-kernel's eval-when during codegen) is available for the kernel's logical params;
      ;; still inside the per-module let, so the Pass-1 scan tables (*call-site-args*,
      ;; *scratch-tile-dims*, *implicit-arg-map*) are alive.
      (resolve-tma-descriptors)
      (check-for-recursion-cycles)
      ;; Endeavor 130 Phase 2: validate each kernel's local (shared) memory against the
      ;; active hardware profile, now that all signatures (incl. implicit scratch) are
      ;; finalized.
      (%hp-check-all-shared-memory))))

;; src/metadata.lisp  (whole-function copy, endeavour 230)
(defun generate-metadata-for-file (input-path output-path &key (output-targets nil) (source-file nil) (forms nil))
  "Generates .metacrisp sidecar files for each kernel in INPUT-PATH.
   In differentiate mode (*differentiate-p*), generates metadata for the backward
   (_GRAD) kernel rather than the forward kernel, while preserving the file-name
   convention established by main.lisp (output-path already carries the _grad prefix).

   When FORMS is supplied the kernel list is read from the source forms.  When it
   is not (the --single-pass path), it falls back to *COMPILED-KERNELS* -- the
   kernels registered by the DEF-KERNEL macro -- NOT to *FUNCTION-TABLE*, which
   holds every function including compiler internals and produced one bogus
   .metacrisp per accessor.  That fallback is filtered through
   %ONLY-FORWARD-KERNELS so AD-minted K_GRAD twins do not each get a sidecar of
   their own.  See BUG 042."
  (let ((kernel-names (if forms
                          (extract-defined-kernels forms)
                          (%only-forward-kernels (reverse *compiled-kernels*))))
        (generated-files nil))

    (let ((src-path (or source-file
                        (namestring input-path))))

      (when (null kernel-names)
        (multiple-value-bind (aliases structs)
            (collect-kernel-dependencies nil)
          (declare (ignore aliases structs))
          (with-open-file (stream output-path :direction :output :if-exists :supersede)
            (format stream ";; generated by crisp-compile~%~%")))
        (push output-path generated-files))

      (dolist (k kernel-names)
        ;; In differentiate mode, look up the backward kernel (k_GRAD) for all content.
        ;; The file name still uses k, because output-path already has the _grad prefix
        ;; added by main.lisp, giving e.g. "01-multiply_grad_cell_mult.metacrisp".
        (let* ((effective-k (if *differentiate-p*
                                (intern (format nil "~a_GRAD" (symbol-name k))
                                        (symbol-package k))
                                k))
               (final-path (make-pathname
                             :name (format nil "~a_~a"
                                           (pathname-name output-path)
                                           (string-downcase (symbol-name k)))
                             :type "metacrisp"
                             :defaults output-path)))

          ;; Fix up backward kernel's declared types before serialization:
          ;; resolve aliases to inline types and correct cell access modes.
          (when *differentiate-p*
            (%bwd-fixup-declared-types effective-k))

          (multiple-value-bind (aliases structs)
              (collect-kernel-dependencies (list effective-k))
            (with-open-file (stream final-path :direction :output :if-exists :supersede)
              (format stream ";; generated by crisp-compile~%~%")
              (serialize-aliases stream aliases)
              (serialize-structs stream structs)
              ;; Endeavor 130 Phase 5: carry the ACTIVE hardware profile (only the
              ;; selected one) into the metacrisp for the hoist / runtime compilation.
              (%hp-serialize-active-profile stream)
              ;; Endeavour 230: the value each def-parameter was compiled with.
              (%230-serialize-parameters stream)
              (serialize-kernels stream (list effective-k)
                                 :source src-path
                                 :output-targets output-targets)))

          (push final-path generated-files)))

      (nreverse generated-files))))

;;; ---- crisp.main ----
(in-package :crisp.main)

;; src/main.lisp  (whole-function copy, endeavour 230)
(defun %read-crisp-forms (files)
  "Every top-level form of FILES, in order, read in :crisp-language.
   Endeavour 193: records each list's file and line (*193-form-sites*) for the die report.
   Endeavour 230: a fresh parameter table per read (crisp-compile reads once per target)."
  (crisp.compiler::%230-reset-parameters)
  (let ((*package* (find-package :crisp-language)))
    (loop for f in files
          appending (crisp.compiler::%193-with-read-file (f)
                      (with-open-file (stream f)
                        (loop for form = (read stream nil :eof)
                              until (eq form :eof)
                              collect form))))))

;; src/main.lisp  (whole-function copy, endeavour 230)
(defun %compile-files-single-pass (files module builder di-builder di-compile-unit)
  "--single-pass: compile each file's forms as they are read, with one shared toplevel index so that
   location indices are unique across the entire compilation unit.
   Endeavour 193: records each list's file and line (*193-form-sites*) for the die report.
   Endeavour 230: a fresh parameter table per read; after the last form, every -D must name a
   def-parameter (compile-module checks it on the multi-pass path)."
  (crisp.compiler::%230-reset-parameters)
  (let ((toplevel-index 0)
        (*package* (find-package :crisp-language)))
    (dolist (f files)
      (crisp.compiler::%193-with-read-file (f)
        (with-open-file (stream f)
          (loop for form = (read stream nil :eof)
                until (eq form :eof)
                do (let ((location (list toplevel-index)))
                     (crisp.compiler:compile-toplevel-form form location module builder di-builder di-compile-unit nil)
                     (incf toplevel-index))))))
    (crisp.compiler::%230-check-defines-used)))

;; src/main.lisp  (whole-function copy, endeavour 230)
(defun main ()
  "Main entry point for the crisp-compile executable.  `crisp-compile --serve` runs the compile
   server instead (endeavour 190; serve-main, in src/api.lisp).
   Endeavour 230: the -DNAME=VALUE flags go to crisp.compiler::*230-defines*."
  (let ((args (%expand-link-bitcode-flags (uiop:command-line-arguments))))
    (if (equal (first args) "--serve")
        (serve-main)
        ;; Endeavour 190: --hoist-kernel=file|source.  `source` makes the launcher embed the .crisp
        ;; text and compile it at run time through the C API.
        (let* ((hk (find-if (lambda (a) (alexandria:starts-with-subseq "--hoist-kernel=" a)) args))
               (mode (and hk (subseq hk (length "--hoist-kernel="))))
               (args (remove-if (lambda (a) (alexandria:starts-with-subseq "--hoist-kernel=" a)) args)))
          (cond ((or (null mode) (string-equal mode "file")))
                ((string-equal mode "source")
                 (unless (or (member "--hoist=l0" args :test #'string-equal)
                             (member "--hoist=cuda" args :test #'string-equal))
                   (format *error-output* "ERROR: --hoist-kernel=source needs --hoist=l0 or --hoist=cuda.~%")
                   (uiop:quit 1))
                 (when (some (lambda (a) (string-equal (pathname-type a) "bc")) args)
                   (format *error-output* "ERROR: --hoist-kernel=source cannot embed foreign .bc libraries.~%")
                   (uiop:quit 1))
                 (setf *hoister-extra-args* (%hoist-kernel-source-args args)))
                (t (format *error-output* "ERROR: unknown --hoist-kernel '~a' (expected file|source).~%" mode)
                   (uiop:quit 1)))
          (multiple-value-bind (source-files output-file debug-p single-pass-p targets metadata-p hoist-targets bc-files)
              (parse-cli-args args)
            (setf crisp.compiler::*230-defines*
                  (remove-if-not (lambda (a) (alexandria:starts-with-subseq "-D" a)) args))
            (compile-files source-files output-file debug-p single-pass-p targets metadata-p hoist-targets bc-files))))))

;; src/api.lisp  (whole-function copy, endeavour 230)
(defun %api-parse-flags (flags)
  "FLAGS (a list of strings, as crisp-compile takes them) as a settings plist.
   Returns (values SETTINGS NIL) or (values NIL MESSAGE) -- MESSAGE names the offending flag.
   Unknown flags are REJECTED (the CLI ignores them; an API caller deserves to hear about a typo).
   --link-bitcode=PATH (repeatable) collects under :link-bitcode, in order; PATH must be absolute,
   because the compiler runs in its own directory, not the caller's.
   Endeavour 230: -DNAME=VALUE (repeatable) collects under :defines, in order; the compiler checks
   the name and value."
  (let ((settings (list :math-precision :ieee :force-math-precision nil :denormal-handling :preserve)))
    (dolist (flag flags)
      (let ((rejected (find-if (lambda (r) (alexandria:starts-with-subseq (car r) flag))
                               +api-rejected-flag-prefixes+))
            (choice (find-if (lambda (c) (alexandria:starts-with-subseq (first c) flag)) +api-choice-flags+))
            (free (find-if (lambda (c) (alexandria:starts-with-subseq (first c) flag)) +api-free-value-flags+))
            (bool (find flag +api-boolean-flags+ :key #'first :test #'string=)))
        (cond
          (rejected
           (return-from %api-parse-flags
             (values nil (format nil "flag ~a is not accepted: ~a" flag (cdr rejected)))))
          ((alexandria:starts-with-subseq "-D" flag)
           (setf (getf settings :defines) (append (getf settings :defines) (list flag))))
          ((alexandria:starts-with-subseq "--link-bitcode=" flag)
           (let* ((path (subseq flag (length "--link-bitcode=")))
                  (p (and (plusp (length path)) (uiop:parse-native-namestring path))))
             (cond ((null p)
                    (return-from %api-parse-flags (values nil "flag --link-bitcode= needs a path")))
                   ((not (uiop:absolute-pathname-p p))
                    (return-from %api-parse-flags
                      (values nil (format nil "flag ~a: the path must be absolute (the compiler does not run in the caller's directory)" flag))))
                   ((not (probe-file p))
                    (return-from %api-parse-flags (values nil (format nil "flag ~a: no such file" flag))))
                   (t (setf (getf settings :link-bitcode) (append (getf settings :link-bitcode) (list path)))))))
          (choice
           (destructuring-bind (prefix key choices) choice
             (let* ((value (subseq flag (length prefix)))
                    (kw (cdr (assoc value choices :test #'string-equal))))
               (unless kw
                 (return-from %api-parse-flags
                   (values nil (format nil "flag ~a: unknown value '~a' (expected ~{~a~^|~})"
                                       flag value (mapcar #'car choices)))))
               (setf (getf settings key) kw)
               ;; remembered so the fast-vs-preserve warning fires only on an EXPLICIT preserve
               (when (eq key :denormal-handling) (setf (getf settings :denormal-explicit) t)))))
          (free
           (destructuring-bind (prefix key) free
             (let ((value (subseq flag (length prefix))))
               (when (zerop (length value))
                 (return-from %api-parse-flags (values nil (format nil "flag ~a needs a value" flag))))
               (setf (getf settings key) value))))
          (bool (setf (getf settings (second bool)) t))
          (t (return-from %api-parse-flags (values nil (format nil "unknown flag ~a" flag)))))))
    (log:debug "compile API flags ~s -> ~s" flags settings)
    (values settings nil)))

;; src/api.lisp  (whole-function copy, endeavour 230)
(defun %api-compile-in-dir (files names settings backend)
  "Compiles FILES (the temp copies of the sources) for BACKEND with SETTINGS.  Returns the result
   plist.  Mirrors compile-files for ONE target, with metadata always on and every failure caught.
   Endeavour 230: binds the -D flags (settings :defines) for the compile, and the module carries
   :parameters, read back from the .metacrisp."
  (let* ((primary (car (last files)))
         (filepath (truename primary))
         (primary-name (%api-virtual-name primary names))
         (debug-p (getf settings :debug))
         (crisp.compiler:*target-backend* backend)
         (crisp.compiler::*emit-metadata* t)
         (captured-forms nil)
         (crisp.compiler::*230-defines* (getf settings :defines))
         (output nil))
    (crisp.compiler:initialize-compiler :log-level :off
                                        :runtime-checks (getf settings :runtime-checks)
                                        :differentiate (getf settings :differentiate)
                                        :math-precision (getf settings :math-precision)
                                        :force-math-precision (getf settings :force-math-precision)
                                        :denormal-handling (getf settings :denormal-handling)
                                        :hardware-profile (getf settings :hardware-profile))
    (setf crisp.compiler::*ir-target-arch*
          (let ((a (getf settings :ir-target-arch))) (and a (intern (string-upcase a) :keyword))))
    (let* ((module (crisp.llvm-bindings:llvm-module-create (pathname-name filepath)))
           (builder (crisp.llvm-bindings:llvm-create-builder))
           (di-builder (when debug-p (crisp.llvm-bindings:llvm-create-di-builder module)))
           (di-compile-unit (when debug-p (initialize-debug-context module di-builder filepath))))
      (unwind-protect
           (handler-case
               (progn
                 (if (getf settings :single-pass)
                     (%compile-files-single-pass files module builder di-builder di-compile-unit)
                     (let* ((*package* (find-package :crisp-language))
                            (forms (%read-crisp-forms files))
                            (location-map (when debug-p (crisp.compiler:generate-location-map forms))))
                       (setf captured-forms forms)
                       (crisp.compiler:compile-module forms module builder di-builder di-compile-unit location-map)))
                 ;; --link-bitcode: link each library (its definitions made internal) before the
                 ;; backend; a library that cannot be read, parsed or linked is a compile error
                 (dolist (bc (getf settings :link-bitcode))
                   (let ((problem (%link-bitcode-file module bc)))
                     (when problem (error "~a" problem))))
                 (setf output (%emit-target-output backend module filepath debug-p)))
             ;; A reader error knows its stream, so its file; anything else is charged to the primary.
             (stream-error (c)
               (log:info "compile API: stream error ~a" c)
               (return-from %api-compile-in-dir
                 (list :status :compile-error
                       :diagnostics (list (%api-diagnostic
                                           :error (if (typep c 'end-of-file)
                                                      (format nil "unexpected end of file (unbalanced parentheses?)")
                                                      (%api-condition-message c))
                                           :file (or (%api-virtual-name
                                                      (ignore-errors (pathname (stream-error-stream c))) names)
                                                     primary-name)))
                       :modules nil)))
             (error (c)
               (log:info "compile API: compile error ~a" c)
               (return-from %api-compile-in-dir
                 (list :status :compile-error
                       :diagnostics (list (%api-diagnostic :error (%api-condition-message c) :file primary-name))
                       :modules nil))))
        (when debug-p
          (crisp.llvm-bindings:llvm-di-builder-finalize di-builder)
          (crisp.llvm-bindings:llvm-dispose-di-builder di-builder))
        (crisp.llvm-bindings:llvm-dispose-builder builder)
        (crisp.llvm-bindings:llvm-dispose-module module)))
    ;; The backend ran; did it produce anything?
    (let ((out-path (second output)))
      (unless (and out-path (probe-file out-path))
        (return-from %api-compile-in-dir
          (list :status :internal-error
                :diagnostics (list (%api-diagnostic :error (format nil "the ~(~a~) backend produced no output" backend)
                                                    :file primary-name))
                :modules nil)))
      (let* ((meta-paths (%generate-file-metadata filepath (list output) captured-forms))
             (kernels (if (getf settings :differentiate)
                          (%api-differentiate-kernels filepath output captured-forms meta-paths)
                          (loop for p in meta-paths
                                when (probe-file p) append (%api-kernels-of-metacrisp p)))))
        (setf kernels (%api-pair-adjoints kernels))
        (log:debug "compile API: ~d byte module, kernels ~s" (with-open-file (s out-path) (file-length s))
                   (mapcar (lambda (k) (getf k :name)) kernels))
        (list :status :ok
              :diagnostics nil
              :modules (list (list :binary (%api-read-octets out-path) :kernels kernels
                                   :parameters (%230-api-parameters meta-paths))))))))

;; src/api.lisp
(defun %230-api-parameters (meta-paths)
  "Endeavour 230.  The (:parameters ...) section of the first .metacrisp in META-PATHS that has one, as
   the compile API reports it: ((:name STR :type KW :value V :source :default|:flag) ...), a bool's
   value T / NIL (the .metacrisp writes :true / :false)."
  (dolist (p meta-paths nil)
    (when (probe-file p)
      (let ((sec (find-if (lambda (f) (and (consp f) (eq (car f) :parameters)))
                          (%api-read-metacrisp p))))
        (when sec
          (return (mapcar (lambda (e)
                            (let ((e (copy-list e)))
                              (case (getf e :value)
                                (:true (setf (getf e :value) t))
                                (:false (setf (getf e :value) nil)))
                              e))
                          (rest sec))))))))

(in-package :crisp.compiler)

;; src/reader.lisp  (REPLACES the copy above: cl:float -- crisp.compiler shadows FLOAT)
(defun %230-d-token (name type value-string flag)
  "Endeavour 230 (decision 3).  The token and value -D gives parameter NAME of TYPE: VALUE-STRING read
   as TYPE.  The suffix may be left off; the value must fit TYPE; a suffix, if given, must match.
   Returns (values TOKEN VALUE)."
  (when (eq type 'bool)
    (cond ((string-equal value-string "true") (return-from %230-d-token (values (intern "TRUE" :crisp-language) t)))
          ((string-equal value-string "false") (return-from %230-d-token (values (intern "FALSE" :crisp-language) nil)))
          (t (%230-fail "~a: ~a is a bool parameter; give it true or false" flag name))))
  (let* ((obj (handler-case
                  (let ((*package* (find-package :crisp-language))
                        (*read-eval* nil)
                        (*230-no-substitute* t))
                    (multiple-value-bind (o end) (read-from-string value-string)
                      (if (string= "" (string-trim " " (subseq value-string end))) o '%230-junk)))
                (error () '%230-junk)))
         (not-literal (lambda ()
                        (%230-fail "~a: a -D value must be a literal (a number, or true / false), not an expression"
                                   flag))))
    (when (or (consp obj) (eq obj '%230-junk)) (funcall not-literal))
    (multiple-value-bind (lit-type lit-value) (%230-literal obj)
      (unless lit-type (funcall not-literal))
      (when (eq lit-type 'bool)
        (%230-fail "~a: ~a is ~a parameter, and ~a is a bool" flag name (%230-a-type type) value-string))
      (let ((suffixed (symbolp obj)))
        (when (and suffixed (not (eq lit-type type)))
          (%230-fail "~a: ~a is ~a parameter, and ~a is ~a; leave the suffix off or write it as ~a"
                     flag name (%230-a-type type) value-string (%230-a-type lit-type) (%230-a-type type)))
        (multiple-value-bind (lo hi) (%230-integer-range type)
          (cond
            (lo                                  ; an integer parameter
             (unless (integerp lit-value)
               (%230-fail "~a: ~a is ~a parameter, and ~a is not an integer" flag name (%230-a-type type) value-string))
             (unless (<= lo lit-value hi)
               (%230-fail "~a: ~a is ~a parameter, and ~a is out of its range (~d to ~d)"
                          flag name (%230-a-type type) value-string lo hi))
             (values (cond (suffixed obj)
                           ((eq type 'int) lit-value)
                           (t (intern (format nil "~d~a" lit-value (%230-suffix type)) :crisp-language)))
                     lit-value))
            (t                                   ; a floating parameter
             (let ((digits (if (integerp lit-value) (format nil "~d.0" lit-value) (string-trim " " value-string))))
               (values (cond (suffixed obj)
                             ((eq type 'float) (cl:float lit-value 1.0))
                             (t (intern (string-upcase (format nil "~a~a" digits (%230-suffix type)))
                                        :crisp-language)))
                       (if (eq type 'double) (coerce lit-value 'double-float) (cl:float lit-value 1.0)))))))))))

;; src/reader.lisp  (REPLACES the copy above: an unquoted parameter name, ,GAIN, gets its value)
(defun %230-macroexpand-hook (expander form env)
  "Endeavour 230.  *macroexpand-hook*, while a compile unit has def-parameters:
   * a parameter NAME evaluated by a defmacro's own Lisp code -- the unquoted ,GAIN of a backquote,
     which the comma reader hides from substitution -- takes the parameter's value token (USE-VALUE);
   * a suffixed value token (|3U| is a symbol to Lisp, so an unbound variable there) gets an error
     naming the parameter and the fix, not SBCL's \"The variable |3U| is unbound\"."
  (if (zerop (hash-table-count *230-parameters*))
      (funcall expander form env)
      (handler-bind
          ((unbound-variable
             (lambda (c)
               (let* ((sym (cell-error-name c))
                      (named (%230-parameter-of sym))
                      (rec (%230-param-of-token sym)))
                 (cond
                   (named
                    (log:debug "230: macro logic evaluated parameter ~a -> ~s" (getf named :name) (getf named :token))
                    (use-value (getf named :token) c))
                   ((and rec (eq (getf rec :type) 'bool))
                    (%230-fail "~a is a bool parameter (~(~a~)); a macro's own logic cannot test it -- use #+~(~a~) / #-~(~a~) around the forms instead"
                               (getf rec :name) (getf rec :token) (getf rec :name) (getf rec :name)))
                   (rec
                    (%230-fail "~a is ~(~a~); a macro's own logic needs an unsuffixed default, such as (def-parameter ~a ~a)"
                               (getf rec :name) (getf rec :token) (getf rec :name) (getf rec :value))))))))
        (funcall expander form env))))

;; src/reader.lisp  (re-register: *macroexpand-hook* holds the function object, not the name)
(setf *macroexpand-hook* #'%230-macroexpand-hook)

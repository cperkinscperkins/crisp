;;;; Crisp - Lisp for Developing GPU Kernels
;;;; Copyright (c) 2025 Christopher Perkins
;;;;
;;;; Licensed under the Apache License v2.0 with LLVM Exceptions. See LICENSE file in the project root.
;;;; SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

;; src/compiler.lisp
(in-package :crisp.compiler)

;; Initialization
;; ==============


(defvar *grid-functions* (make-hash-table :test #'eq)
  "Maps grid function name → T.
   Used to enforce that grid functions can only be called from
   dispatch contexts (def-kernel or def-grid-function bodies).")

(defun run-tool-command (args &key (log-prefix ""))
  "Runs a command using uiop:run-program."
  (log:info "~aRunning: ~{~a~^ ~}" log-prefix args)
  (let ((output (make-string-output-stream))
        (error-output (make-string-output-stream)))
    (handler-case
        (uiop:run-program args :output output :error-output error-output :force-shell t)
      (error (e)
        (let ((out-str (get-output-stream-string output))
              (err-str (get-output-stream-string error-output)))
          (log:error "Command failed: ~a" e)
          (unless (uiop:emptyp out-str) (log:error "Stdout: ~a" out-str))
          (unless (uiop:emptyp err-str) (log:error "Stderr: ~a" err-str))
          (error "Tool invocation failed: ~{~a~^ ~} (Reason: ~a)" args e))))
    (get-output-stream-string output)))

(defun crisp-install-root ()
  "The directory that holds Crisp's bin/ (libLLVM, llc, llvm-as, llvm-spirv, crisp-hoist-*).
   When this process is a saved crisp-* executable living in a directory named bin -- the release
   zip, the wheel, or this repo's own bin/ -- that is the parent of the executable's directory, so
   crisp-compile works from any current directory.  Otherwise (an interactive SBCL, the test
   runners, scripts) it is *default-pathname-defaults*, the current directory, as before.
   Computed on every call: a value cached at build time would bake in the build machine's path."
  (let* ((rt sb-ext:*runtime-pathname*)
         (exe (and rt (ignore-errors (probe-file (sb-ext:parse-native-namestring rt)))))
         (name (and exe (pathname-name exe)))
         (dir (and exe (pathname-directory exe)))
         (root (if (and (stringp name)
                        (alexandria:starts-with-subseq "crisp-" (string-downcase name))
                        (consp dir) (stringp (car (last dir)))
                        (string-equal (car (last dir)) "bin"))
                   (make-pathname :directory (butlast dir) :name nil :type nil :version nil
                                  :defaults exe)
                   *default-pathname-defaults*)))
    (log:debug "crisp-install-root: runtime ~a -> ~a" rt root)
    root))

;; CFFI tries "bin/libLLVM.so" against the current directory first and, when that fails, against
;; each entry here.  The function-call form is evaluated when initialize-compiler calls
;; use-foreign-library, i.e. in the running executable, not at build time, so the wheel's and the
;; release zip's crisp-compile find the libLLVM beside them from any current directory.
(pushnew '(crisp-install-root) cffi:*foreign-library-directories* :test #'equal)

(defun resolve-tool-executable (tool-base)
  "Resolves the path to a tool executable.
   Prefers bundled version in bin/ (under crisp-install-root), falls back to system PATH.
   Robustness:
   - Checks versioned suffixes (e.g. llc-21) if base name not in path.
   - Falls back to bundled tool if system tool is missing even if CRISP_USE_SYSTEM_TOOLS is set."
  (let* ((env-key (format nil "CRISP_~a" (string-upcase (substitute #\_ #\- tool-base))))
         (env-override (uiop:getenv env-key))
         (use-system (uiop:getenv "CRISP_USE_SYSTEM_TOOLS"))
         (ext (if (uiop:os-windows-p) ".exe" ""))
         (bundled-name (format nil "bin/~a~a" tool-base ext))
         (bundled-path (merge-pathnames bundled-name (crisp-install-root))))
    (log:debug "resolve-tool-executable ~a: bundled ~a" tool-base bundled-path)
    (cond
     (env-override env-override)
     ((and use-system (string-not-equal use-system "false"))
       (let ((versioned (unless (uiop:os-windows-p)
                          (loop for ver in '("-21" "-20" "-19" "-18" "-17" "-16" "-15" "-14" "")
                                for v-name = (format nil "~a~a" tool-base ver)
                                  ;; Manual PATH check or similar? Let's use which but ONLY on Unix.
                                  when (zerop (nth-value 2 (uiop:run-program (list "which" v-name) :ignore-error-status t)))
                                  return v-name))))
         (or versioned
             (if (probe-file bundled-path)
                 (namestring bundled-path)
                 tool-base))))
     (t
       (if (probe-file bundled-path)
           (namestring bundled-path)
           tool-base)))))

(defun %extract-spir-kernel-info (ir-text kernel-pos)
  "Extracts (values func-name define-pos brace-pos) for a kernel-pos in LLVM IR text."
  (let* ((define-pos (search "define" ir-text :start2 (max 0 (- kernel-pos 100)) :end2 kernel-pos :from-end t))
         (at-pos (position #\@ ir-text :start (or define-pos kernel-pos)))
         (paren-pos (position #\( ir-text :start at-pos))
         (func-name (subseq ir-text (1+ at-pos) paren-pos))
         (brace-pos (position #\{ ir-text :start paren-pos)))
    (values func-name define-pos brace-pos)))

(defun find-spir-kernels (ir-text)
  "Find all SPIR kernel functions in LLVM IR text.
   Returns list of (function-name start-pos end-pos-of-signature)."
  (let ((kernels '())
        (pos 0))
    (loop
     (let ((kernel-pos (search "spir_kernel" ir-text :start2 pos)))
       (unless kernel-pos
         (cl:return kernels))

       (multiple-value-bind (func-name define-pos brace-pos)
           (%extract-spir-kernel-info ir-text kernel-pos)
         (when (and func-name brace-pos)
               (push (list func-name define-pos brace-pos) kernels)))

       (setf pos (1+ kernel-pos))))))




(defun extract-kernel-params (ir-text func-start func-end)
  "Extract parameter types from a kernel function signature.
Returns list of type strings (e.g., 'ptr addrspace(1)', 'i64', '%POINT')."
  (let* ((sig-text (subseq ir-text func-start func-end))
         (paren-start (position #\( sig-text))
         (paren-end (position #\) sig-text :from-end t)))

    (unless (and paren-start paren-end (< paren-start paren-end))
      (log:warn "Could not find parameter parens!")
      (return-from extract-kernel-params nil))

    (let* ((params-text (subseq sig-text (1+ paren-start) paren-end))
           (params '()))

      (log:info "extract-kernel-params: params-text = ~s" params-text)

      (dolist (param-str (uiop:split-string params-text :separator ","))
        (let ((trimmed (string-trim '(#\Space #\Tab #\Newline #\Return) param-str)))
          (when (> (length trimmed) 0)
                (let ((percent-pos (position #\% trimmed)))
                  (if percent-pos
                      (if (zerop percent-pos)
                          ;; Struct type: starts with %, e.g. "%POINT %0".
                          ;; Use the LAST % as the name boundary.
                          (let* ((last-percent (position #\% trimmed :from-end t))
                                 (type-text (string-trim '(#\Space #\Tab)
                                                         (subseq trimmed 0 last-percent))))
                            (when (> (length type-text) 0)
                                  (log:info "  extracted struct type: ~s" type-text)
                                  (push type-text params)))
                          ;; Normal case: type precedes the first %.
                          (let ((type-text (string-trim '(#\Space #\Tab)
                                                        (subseq trimmed 0 percent-pos))))
                            (when (> (length type-text) 0)
                                  (log:info "  extracted type: ~s" type-text)
                                  (push type-text params))))
                      (progn
                       (log:info "  extracted type (no name): ~s" trimmed)
                       (push trimmed params)))))))

      (nreverse params))))

(defun ir-type-to-opencl-metadata (ir-type)
  "Convert LLVM IR type to OpenCL metadata (addr-space, access-qual, type-name).
Returns (values addr-space-int access-qual-string type-name-string)."
  (let ((addr-space 0)
        (access-qual "none")
        (type-name "void*"))

    (cond
     ;; Struct types: start with % (e.g. \"%POINT\")
     ;; Passed by value, addr-space 0, type-name is the struct name without %
     ((and (> (length ir-type) 0) (char= (cl:char ir-type 0) #\%))
       (setf addr-space 0
             type-name (subseq ir-type 1)))

     ;; Pointer types: ptr addrspace(N)
     ((search "ptr" ir-type)
       (cond
        ((search "addrspace(1)" ir-type)
          (setf addr-space 1 type-name "int*"))
        ((search "addrspace(2)" ir-type)
          (setf addr-space 2 type-name "int*"))
        ((search "addrspace(3)" ir-type)
          (setf addr-space 3 type-name "int*"))
        (t
          (setf addr-space 0 type-name "int*"))))

     ;; Integer types
     ((search "i64" ir-type)
       (setf addr-space 0 type-name "ulong"))
     ((search "i32" ir-type)
       (setf addr-space 0 type-name "uint"))
     ((search "i8" ir-type)
       (setf addr-space 0 type-name "uchar"))

     ;; Floating point
     ((search "float" ir-type)
       (setf addr-space 0 type-name "float"))
     ((search "double" ir-type)
       (setf addr-space 0 type-name "double")))

    (values addr-space access-qual type-name)))

(defun generate-kernel-metadata (params metadata-id-base)
  "Generate LLVM metadata definitions for kernel parameters.
 Returns (values metadata-refs-string metadata-defs-string next-id)."
  (let ((addr-spaces '())
        (access-quals '())
        (type-names '())
        (base-types '())
        (type-quals '()))

    ;; Extract metadata for each parameter
    (dolist (param params)
      (multiple-value-bind (addr-space access-qual type-name)
          (ir-type-to-opencl-metadata param)
        (push addr-space addr-spaces)
        (push access-qual access-quals)
        (push type-name type-names)
        (push type-name base-types) ; base-type same as type-name
        (push "" type-quals))) ; empty type qualifiers

    ;; Reverse to maintain parameter order
    (setf addr-spaces (nreverse addr-spaces))
    (setf access-quals (nreverse access-quals))
    (setf type-names (nreverse type-names))
    (setf base-types (nreverse base-types))
    (setf type-quals (nreverse type-quals))

    ;; Generate metadata IDs
    (let* ((id-addr (+ metadata-id-base 0))
           (id-access (+ metadata-id-base 1))
           (id-type (+ metadata-id-base 2))
           (id-base (+ metadata-id-base 3))
           (id-qual (+ metadata-id-base 4))
           (next-id (+ metadata-id-base 5)))

      ;; Build metadata reference string
      (let ((metadata-refs
             (format nil " !kernel_arg_addr_space !~a !kernel_arg_access_qual !~a !kernel_arg_type !~a !kernel_arg_base_type !~a !kernel_arg_type_qual !~a"
               id-addr id-access id-type id-base id-qual)))

        ;; Build metadata definitions string
        (let ((metadata-defs
               (format nil "!~a = !{~{i32 ~a~^, ~}}~%!~a = !{~{!\"~a\"~^, ~}}~%!~a = !{~{!\"~a\"~^, ~}}~%!~a = !{~{!\"~a\"~^, ~}}~%!~a = !{~{!\"~a\"~^, ~}}~%"
                 id-addr addr-spaces
                 id-access access-quals
                 id-type type-names
                 id-base base-types
                 id-qual type-quals)))

          (values metadata-refs metadata-defs next-id))))))




;;
;; WHY THIS CHANGED.  This function splices the OpenCL !kernel_arg_* refs into a kernel's define
;; line by taking everything from the signature's closing paren to the opening brace and REPLACING
;; it.  Anything LLVM had already attached to that function is silently discarded -- which is why
;; endeavour 156's !intel_reqd_sub_group_size vanished between the module and the .ll even though
;; the attachment demonstrably ran.
;;
;; The discarded tail is not only ours.  A kernel define line normally carries `#0 !dbg !N` there:
;; the attribute-group reference and the debug-info reference.  Both were being dropped for entry
;; points while every non-kernel function kept them.  That is a very plausible explanation for the
;; endeavour-126 observation that the `denormal-fp-math` function attribute "does NOT reach SPIR-V"
;; -- the attribute was fine; the reference to its attribute group was being deleted here.  126
;; worked around it with an explicit execution mode, which is why denormals still behave correctly
;; and why this went unnoticed.
;;
;; The fix is to APPEND rather than replace: keep whatever LLVM emitted, then add our refs.  That is
;; strictly more information in the IR, and it is what lets function-level metadata survive to the
;; SPIR-V translator at all.
(defun %max-metadata-id (ir-text)
  "BUG 107.  The highest numbered metadata id defined in IR-TEXT (a line starting `!N = `), or -1
   when there is none."
  (let ((best -1))
    (with-input-from-string (in ir-text)
      (loop for line = (read-line in nil) while line
            do (when (and (> (length line) 1) (char= (cl:char line 0) #\!) (digit-char-p (cl:char line 1)))
                 (let ((end (position-if-not #'digit-char-p line :start 1)))
                   (when (and end (search " = " line :start2 end :end2 (min (length line) (+ end 3))))
                     (setf best (max best (parse-integer line :start 1 :end end))))))))
    best))

(defun inject-spir-kernel-metadata (ir-text)
  "Inject OpenCL kernel metadata for all SPIR kernels found in IR text.
Returns modified IR text with metadata.

Endeavour 156: PRESERVES any metadata LLVM already attached to the kernel (attribute-group refs,
!dbg, !intel_reqd_sub_group_size) instead of overwriting it -- see the comment above.

BUG 107: the kernel-arg metadata is numbered from above the highest id already in IR-TEXT, not
from a fixed !100."
  (let ((kernels (find-spir-kernels ir-text)))
    (if (null kernels)
        ir-text
        (let ((result ir-text)
              ;; BUG 107: never 100 -- a module that already numbers past !99 (debug info; or, since
              ;; endeavour 180, one !llvm.loop node per annotated loop) would get a duplicate id.
              (metadata-id-base (max 100 (1+ (%max-metadata-id ir-text))))
              (all-metadata-defs ""))

          (dolist (kernel-info kernels)
            (destructuring-bind (func-name func-start brace-pos) kernel-info
              (log:info "Injecting metadata for kernel: ~a" func-name)

              (let ((params (extract-kernel-params result func-start brace-pos)))
                (log:info "  Parameters: ~a" params)

                (multiple-value-bind (metadata-refs metadata-defs next-id)
                    (generate-kernel-metadata params metadata-id-base)

                  (let* (;; Search for @funcname( to find the definition, not occurrences
                         ;; of func-name inside struct type names like S_file_funcname_TYPE
                         (at-name-str (format nil "@~a(" func-name))
                         (kernel-sig-start (search at-name-str result))
                         (new-brace-pos (when kernel-sig-start
                                          (position #\{ result :start kernel-sig-start)))
                         ;; Search for ) only AFTER kernel-sig-start to stay within the signature
                         (close-paren-pos (when (and kernel-sig-start new-brace-pos)
                                            (position #\) result
                                                      :start kernel-sig-start
                                                      :end new-brace-pos
                                                      :from-end t))))

                    (log:info "  at-name-str=~s kernel-sig-start=~a new-brace-pos=~a close-paren-pos=~a"
                              at-name-str kernel-sig-start new-brace-pos close-paren-pos)

                    (if (null close-paren-pos)
                        (log:warn "inject-spir-kernel-metadata: could not find ) for ~a, skipping" func-name)
                        ;; Endeavour 156: keep the existing tail (#N, !dbg, !intel_reqd_sub_group_size,
                        ;; anything else LLVM attached) and append our refs after it.
                        (let ((existing (string-trim '(#\Space #\Tab)
                                                     (subseq result (1+ close-paren-pos) new-brace-pos))))
                          (log:debug "  preserving existing kernel metadata for ~a: ~s" func-name existing)
                          (setf result (concatenate 'string
                                         (subseq result 0 (1+ close-paren-pos))
                                         (if (string= existing "")
                                             ""
                                             (concatenate 'string " " existing))
                                         metadata-refs
                                         " "
                                         (string #\{)
                                         (subseq result (1+ new-brace-pos))))
                          (setf all-metadata-defs (concatenate 'string all-metadata-defs metadata-defs))
                          (setf metadata-id-base next-id))))))))

          (concatenate 'string result (format nil "~%~%") all-metadata-defs)))))


;;; ===================================================================
;;; ENDEAVOR 144 Phase 1 — L2-aware tile VISIT ORDER inside tile-stride.
;;;
;;; WHAT.  `tile-stride` currently maps workgroups to output tiles per-axis and
;;; independently: start_i = get-workgroup-id(i), stride_i = get-num-groups(i).  With an exact
;;; tile cover that is a row-major walk, so the workgroups resident at any instant span ONE
;;; row-band of C — they share an A row-block but collectively stream ALL of B.  Grouping the
;;; walk into column strips of width W makes the resident set a W-wide, (R/W)-tall
;;; NEIGHBOURHOOD, which re-reads A and B out of L2 instead of HBM.
;;;
;;; DECISION D1: no user-facing key.  `tile-stride`'s contract is COVERAGE, NOT ORDER — it
;;; promises every tile is visited, never that consecutive workgroups get consecutive tiles —
;;; so reordering is inside the existing contract.  The A/B switch is `--hardware-profile`
;;; itself (no profile -> no :l2-cache-size -> linear).  A survey of all 64 tile-stride kernels
;;; found ZERO order-dependence (exact set intersection with atomic-using kernels is empty).
;;;
;;; THE MAPPING (a bijection, so coverage is preserved exactly).  Linearize the workgroup id,
;;; grid-stride over the FLAT tile count, then delinearize through the strip:
;;;     tpg = W * nt_rows                      tiles per full strip
;;;     grp = tid / tpg ;  idg = tid mod tpg
;;;     fc  = grp * W                          first column of this strip
;;;     gc  = min(W, nt_cols - fc)             the LAST strip may be narrower
;;;     row = idg / gc ;  col = fc + (idg mod gc)
;;; Bijectivity holds because every strip but the last has exactly tpg tiles and the partial
;;; strip is last, so `tid / tpg` never mis-assigns.  (Worked example: nt=(3 rows,5 cols),
;;; W=2 -> strips of 6,6,3 tiles = 15 = 3*5, each tile hit once.)
;;;
;;; SCOPE.  Rank-2 tile-stride with a compile-time `(M N)` size-list only.  Anything else
;;; (rank != 2, a tile-TENSOR spec whose extents are runtime) falls through to the untouched
;;; linear expansion — which is also why this is a hook on the short %expand-tile-stride-form
;;; rather than a rewrite of the 100-line loop builder.
;;; ===================================================================

;; src/compiler.lisp
(defparameter *tile-visit-max-strip-width* 4
  "Endeavor 144 Phase 1: ceiling on the derived strip width.

   MEASUREMENT-FITTED, not derived.  Swept on a B580 at 2048 (working set 50 MB vs 18 MB L2),
   TFLOPS: linear 17.1, W=2 27.6, W=4 27.9, W=8 26.9, W=16 28.0.  So (a) essentially the WHOLE
   win is captured by any W >= 2 — the grouped/linear distinction is worth ~60%, the width
   within 2..16 only ~4% — and (b) W=8 sits in a reproducible local dip, confirmed at 1024 too
   (W=4 23.2 vs W=8 22.4).  Hence 4 rather than the 8 this started at.

   Because the win is essentially BINARY (grouped at all vs not), Phase 3's occupancy-derived
   width would be a refinement, NOT a prerequisite — which is the opposite of what the
   theory-first analysis suggested.  Re-check the clamp on H100: more SMs means a larger
   resident set, which may prefer a wider strip.")

;; src/compiler.lisp
(defun %tile-visit-override ()
  "Endeavor 144 Phase 1: read the CRISP_TILE_VISIT escape hatch.  Returns :linear (force the
   old order), an INTEGER (force that strip width), or NIL (derive it).

   Per decision D1 the escape hatch is a compiler-level knob, never kernel syntax — a kernel
   must not encode a machine-tuning constant.  It is an env var rather than a CLI flag only
   because that needs no main.lisp surgery; it should GRADUATE to `--tile-visit=linear|grouped|grouped:N`
   once the width formula settles.  Its real job right now is sweeping W empirically so the
   formula can be fitted to measurements instead of guessed."
  (let ((v (uiop:getenv "CRISP_TILE_VISIT")))
    (when (and v (plusp (length v)))
      (let ((s (string-downcase v)))
        (cond
          ((string= s "linear") :linear)
          ((string= s "grouped") nil)                  ; derive
          ((and (> (length s) 8) (string= (subseq s 0 8) "grouped:"))
           (let ((n (ignore-errors (parse-integer (subseq s 8)))))
             (if (and n (plusp n)) n :linear)))
          (t nil))))))


(defun %tile-visit-strip-width (n tile-sizes)
  "Endeavor 144 Phase 1: the column-strip width for a rank-N tile-stride whose tile is
   TILE-SIZES.  1 means 'walk linearly' (the caller then emits the untouched expansion).

   Reads the ACTIVE PROFILE's measured :tile-visit-strip-width.  Absent => 1 => linear, so any
   profile that does not explicitly opt in keeps the original behaviour.  This replaced a
   derivation from :l2-cache-size, which was refuted by measurement on two devices (+63% on one,
   -14% on the other, both supplying that key) — see the block comment above.

   Still gated to rank 2 with a compile-time (M N) size-list: the swizzled expansion is written
   for a 2-D tile grid, and the width is meaningless without knowing the tile shape.
   CRISP_TILE_VISIT overrides everything, for bisecting and for sweeping the width empirically."
  (let ((override (%tile-visit-override)))
    (cond
      ((eq override :linear) 1)
      ((integerp override) override)
      ((/= n 2) 1)
      ((not (and (listp tile-sizes) (= (length tile-sizes) 2)
                 (every (lambda (x) (and (integerp x) (plusp x))) tile-sizes)))
       1)
      (t (let* ((profile (active-hardware-profile))
                (w (and profile (getf profile :tile-visit-strip-width))))
           (if (and (integerp w) (plusp w))
               (min w *tile-visit-max-strip-width*)
               1))))))


;; ======================================================================
;; opt -O3 pass between LLVM IR generation and target codegen
;; ======================================================================
;;
;; Crisp's existing pipeline went straight from emitted LLVM IR to llc /
;; llvm-spirv.  llc has its own -O2 default but it only does target-
;; codegen optimizations (regalloc, instruction selection, peephole) —
;; NOT whole-module IR optimizations like mem2reg, loop-unroll, DCE, etc.
;;
;; nvcc internally runs `opt -O3` (or equivalent) BEFORE llc.  Without
;; that step we leave significant performance on the table: dead allocas
;; survive, constant-trip-count loops don't unroll, runtime bounds checks
;; don't get eliminated.  Measured impact on the reduction benchmark:
;; ~13% kernel time improvement, with Phase 2 (tree-reduce) becoming
;; fully unrolled instead of a tight loop.
;;
;; Graceful fallback: if `opt` is not on the system, the pipeline runs
;; unchanged (just llc / llvm-spirv).  Local Windows builds without opt
;; in the toolchain still work; on Linux/CI/RunPod with `opt-21` on PATH
;; (via CRISP_USE_SYSTEM_TOOLS) the optimization runs automatically.



(defun %ensure-nvptx-target-initialized ()
  "Register the NVPTX target/MC so LLVMGetTargetFromTriple can resolve
   nvptx64-nvidia-cuda.  Called before every target machine is made.

   BUG 211: there is NO Lisp-side 'already done' flag.  initialize-compiler's
   use-foreign-library makes SBCL close and reopen LLVM-C.dll, which empties
   LLVM's target registry; a flag that survived the reload stopped NVPTX from
   being registered again, so every compile after the first in a process ran
   O3 with a NULL target machine (no NVPTX TTI: no partial / runtime unroll).
   LLVM's own registration is idempotent (RegisterTarget returns early for a
   registered target; pass initializers run once), so calling it every time is
   cheap and cannot go stale."
  (log:debug "BUG 211: registering the NVPTX target (idempotent)")
  (crisp.llvm-bindings::llvm-initialize-nvptx-target-info)
  (crisp.llvm-bindings::llvm-initialize-nvptx-target)
  (crisp.llvm-bindings::llvm-initialize-nvptx-target-mc))

(defun %make-target-machine-for-module (module)
  "Best-effort TargetMachine from MODULE's triple: NVPTX -> a real TM (target-
   aware opt/TTI); an unregistered target (e.g. spir64) -> NULL, which is the
   target-independent behavior opt fell back to on the SPV path anyway.

   BUG 211: an nvptx triple that yields NO target machine is logged as a
   warning -- O3 then silently loses NVPTX's tuning (it did, for every compile
   after the first in a process, until BUG 211 was fixed)."
  (%ensure-nvptx-target-initialized)
  (let ((triple (crisp.llvm-bindings::llvm-get-target module)))
    (if (or (null triple) (zerop (length triple)))
        (cffi:null-pointer)
        (let ((tm (cffi:with-foreign-objects ((tref :pointer) (err :pointer))
                    (setf (cffi:mem-ref err :pointer) (cffi:null-pointer))
                    (if (zerop (crisp.llvm-bindings::llvm-get-target-from-triple triple tref err))
                        (let ((tm (crisp.llvm-bindings::llvm-create-target-machine
                                   (cffi:mem-ref tref :pointer) triple "" ""
                                   2 0 0)))         ; opt=Default reloc=Default codemodel=Default
                          (if (cffi:null-pointer-p tm) (cffi:null-pointer) tm))
                        (cffi:null-pointer)))))
          (when (and (cffi:null-pointer-p tm) (search "nvptx" triple))
            (log:warn "BUG 211: no LLVM target machine for ~a -- opt runs without NVPTX tuning" triple))
          (log:debug "target machine for ~a: ~:[ok~;NULL~]" triple (cffi:null-pointer-p tm))
          tm))))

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
                   (unwind-protect
                       (let ((err (crisp.llvm-bindings::llvm-run-passes
                                   module passes-string tm opts)))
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

(defun %run-opt-O3 (input-ll-file output-ll-file)
  "Run default<O3> on INPUT-LL-FILE in-process (libLLVM), writing OUTPUT-LL-FILE.
   Returns T on success, NIL on failure (caller falls back to unoptimized IR)."
  (%run-passes-in-process input-ll-file output-ll-file "default<O3>"))




;; ======================================================================
;; ROOT CAUSE of the SPV -O3 destruction bug (resolved 2026-05-31)
;; ======================================================================
;;
;; Symptom: any Crisp-emitted SPV kernel that called an accessor function
;; (e.g. `length__tensor_int_1_global_compact_last`) was collapsed by
;; opt -O3 to `entry: unreachable`, triggering `ZE_RESULT_ERROR_DEVICE_LOST`
;; at launch.  Loop-vector-stride, tile-stride, and the sum-reduction
;; benchmark all tripped it.
;;
;; Real root cause: Crisp marks accessor (non-kernel) functions
;; `spir_func` via `mark-function-as-kernel` (LLVM CC=75), but every
;; `llvm-build-call2` call instruction is built with the default C
;; calling convention (CC=0).  Modern LLVM (opt-21) treats a caller/
;; callee CC mismatch as immediate UB.  InstCombine inserts
;;   `store i1 true, ptr poison`
;; at the entry of any function containing such a call and turns every
;; downstream branch condition into `i1 poison`; subsequent passes prune
;; the unreachable body and the kernel becomes `entry: unreachable`.
;;
;; Earlier theories (SROA poison from aggregate allocas, the
;; insertvalue-from-undef chain in accessor functions, etc.) all turned
;; out to be downstream noise: the destruction happens with just
;; InstCombine on raw IR, no SROA needed, and reproduces on a hand-written
;; minimal repro with no aggregates at all (see research/
;; spv-call-conv-bisect/test-bisect-min2.sh, T6).
;;
;; Fix: after every `llvm-build-call2`, copy the callee's CC onto the
;; call instruction.  This matches Clang's behaviour and is what
;; `LLVMBuildCall2` arguably should do automatically.  With the fix,
;; opt -O3 produces fully optimized SPV kernels — no destruction.
;;
;; Unaffected:
;;   - PTX path: opt loads the NVPTX target and runs with a proper data
;;     layout; the UB heuristic that fires on the data-layout-less SPV
;;     path doesn't trigger.  But the call-conv fix is still applied
;;     uniformly and is harmless on PTX (PTX kernels use ptx_kernel CC
;;     and non-kernel functions use the default CC, so the propagation
;;     is a no-op).
;;   - Intrinsic calls (llvm.trap, llvm.sin, etc.): these are declared
;;     with the default CC, so propagating their CC to the call site
;;     leaves it at 0.

(defparameter +spv-opt-pipeline+
  "default<O3>"
  "Full -O3 pipeline for SPV builds.  Safe now that the call-site CC
   mismatch (see overlay header) is fixed in `%build-function-call` and
   `generate-node-ir semantic-funcall` below.")



(defun %ll-has-spirv-illegal-int-p (ll-file)
  "T if LL-FILE mentions an integer type iN with N NOT in SPIR-V's legal set
   {1,8,16,32,64}.  opt's default<O3> can synthesize odd widths (e.g. i33 from the
   umul-high / (a*b)>>1 idiom) that llvm-spirv rejects with `InvalidBitWidth`."
  (handler-case
      (let ((text (uiop:read-file-string ll-file)))
        (block scan
          (cl-ppcre:do-register-groups ((#'parse-integer n)) ("\\bi(\\d+)\\b" text)
            (unless (member n '(1 8 16 32 64))
              (return-from scan t)))
          nil))
    (error () nil)))

(defun %run-opt-pipeline (input-ll-file output-ll-file passes-string)
  "SPV opt (in-process).  Run PASSES-STRING, but if the optimized IR contains a
   SPIR-V-illegal integer width, discard it and return NIL so the caller falls
   back to the unoptimized IR — llvm-spirv can't translate e.g. i33, whereas the
   PTX path (llc/NVPTX) legalizes it fine, so this guard is SPV-only."
  (let ((ok (%run-passes-in-process input-ll-file output-ll-file passes-string)))
    (cond
      ((not ok) nil)
      ((%ll-has-spirv-illegal-int-p output-ll-file)
       (log:warn "SPV opt produced a SPIR-V-illegal integer width; using unoptimized IR for this kernel")
       nil)
      (t t))))



(defun %module-uses-coop-matrix-p (module)
  "T if MODULE declares/calls any __spirv_CooperativeMatrix* builtin (Endeavor 133) — used
   to add --spirv-ext=+SPV_KHR_cooperative_matrix only when needed."
  (let ((fn (crisp.llvm-bindings::llvm-get-first-function module)))
    (loop until (cffi:null-pointer-p fn) do
      (let ((name (crisp.llvm-bindings::llvm-get-value-name fn)))
        (when (and name (search "CooperativeMatrix" name))
          (return-from %module-uses-coop-matrix-p t)))
      (setf fn (crisp.llvm-bindings::llvm-get-next-function fn)))
    nil))

(defun %module-uses-2d-block-io-p (module)
  "T if MODULE declares/calls any __spirv_Subgroup2DBlock* builtin (Endeavor 142 — prefetch / block
   load / block store) — used to add --spirv-ext=+SPV_INTEL_2d_block_io only when needed."
  (let ((fn (crisp.llvm-bindings::llvm-get-first-function module)))
    (loop until (cffi:null-pointer-p fn) do
      (let ((name (crisp.llvm-bindings::llvm-get-value-name fn)))
        (when (and name (search "Subgroup2DBlock" name))
          (return-from %module-uses-2d-block-io-p t)))
      (setf fn (crisp.llvm-bindings::llvm-get-next-function fn)))
    nil))




(defun %inject-cache-control-decorations (ll-path)
  "Re-attach CacheControlLoadINTEL !spirv.Decorations to the pointer operands of every
   __spirv_CooperativeMatrixLoadKHR call in the post-opt LLVM IR at LL-PATH, in place.

   No-op when CRISP_CACHE_CONTROL is unset.  Returns the number of pointer definitions
   decorated, so the caller can log it and a zero can be NOTICED rather than assumed away."
  (let ((spec (%cache-control-spec))
        (only (uiop:getenv "CRISP_CACHE_CONTROL_KERNELS")))
    ;; Optional per-kernel filter, so a decorated and an undecorated arm can be measured in the
    ;; SAME container session -- which is the rule that platform drift keeps punishing us for
    ;; breaking.  Unset means "every kernel", matching CRISP_TILE_VISIT's behaviour.
    (when (and spec only (plusp (length only)))
      (let* ((fn   (file-namestring ll-path))
             (base (subseq fn 0 (or (position #\. fn) (length fn)))))
        ;; EXACT stem match, not a substring test: "probe_loads" is a prefix of
        ;; "probe_loads_cc", so a substring test would decorate both arms and silently
        ;; destroy the comparison this filter exists to make.
        (unless (member base (uiop:split-string only :separator ",") :test (function string=))
          (setf spec nil))))
    (when spec
      (let ((lines '()))
        (with-open-file (in ll-path :direction :input)
          (loop for l = (read-line in nil nil) while l do (push l lines)))
        (setf lines (coerce (nreverse lines) 'vector))
        (let ((wanted (make-hash-table :test #'equal))
              (max-md 0))
          ;; Pass 1 -- pointer operands of coop-matrix LOADS, taken from the call sites.
          ;; BOTH the coop-matrix load AND the 2D block PREFETCH.  The prefetch was omitted the
          ;; first time round, which is the operation whose entire job is warming cache -- so the
          ;; "cache control does nothing" result of 2026-08-27 was measured with the prefetch
          ;; undecorated.  SYCL-TLA asks for kL1C_L3C on its prefetches as well as its loads, at
          ;; all 26 call sites.  The pointer is the FIRST argument of the load and the FIFTH of
          ;; the prefetch, so find it positionally rather than assuming it leads.
          (loop for l across lines do
            (when (or (search "@__spirv_CooperativeMatrixLoadKHR" l)
                      (search "@__spirv_Subgroup2DBlockPrefetchINTEL" l))
              (let ((p (search "ptr addrspace(" l)))
                (when p
                  (let ((pc (position #\% l :start p)))
                    (when pc
                      (let ((end (position-if (lambda (c) (member c (list #\, #\Space #\))))
                                              l :start pc)))
                        (setf (gethash (subseq l pc (or end (length l))) wanted) t)))))))
            (cl-ppcre:register-groups-bind ((#'parse-integer n))
                ("^!(\\d+) = " l)
              (when (> n max-md) (setf max-md n))))
          ;; Pass 2 -- append the attachment to each pointer's DEFINING instruction.
          (let* ((deco-id (1+ max-md))
                 (ids (loop for i from (+ deco-id 1) repeat (length spec) collect i))
                 (n 0))
            (loop for i from 0 below (length lines)
                  for l = (aref lines i) do
              (let ((trimmed (string-left-trim " " l)))
                (when (and (plusp (length trimmed)) (char= (aref trimmed 0) #\%)
                           (not (search "!spirv.Decorations" l)))
                  (let ((eq-pos (search " = " trimmed)))
                    (when (and eq-pos (gethash (subseq trimmed 0 eq-pos) wanted))
                      (setf (aref lines i)
                            (format nil "~a, !spirv.Decorations !~d" l deco-id))
                      (incf n))))))
            ;; Pass 3 -- the metadata definitions themselves.
            (with-open-file (out ll-path :direction :output :if-exists :supersede)
              (loop for l across lines do (write-line l out))
              (format out "!~d = !{~{!~d~^, ~}}~%" deco-id ids)
              (loop for pair in spec for id in ids
                    do (format out "!~d = !{i32 6442, i32 ~d, i32 ~d}~%"
                               id (car pair) (cdr pair))))
            (log:info "cache-control: re-attached ~d CacheControlLoadINTEL decoration sites after -O3 (~a)"
                      n (uiop:getenv "CRISP_CACHE_CONTROL"))
            (when (zerop n)
              (log:warn "cache-control: CRISP_CACHE_CONTROL is set but NO coop-matrix load pointer was decorated -- the arm is INERT; do not read its timing as a result about cache control."))
            n))))))

(defun %175-ll-uses-float-atomic-minmax-p (ll-path)
  "T when the emitted .ll text at LL-PATH contains a floating-point `atomicrmw fmin`/`fmax`,
   which is what requires SPV_EXT_shader_atomic_float_min_max.

   Deliberately narrow, in the same shape as %ll-uses-fp16-atomic-fadd-p: both `atomicrmw` and
   the fp opcode must appear on the SAME line, which is how LLVM prints the instruction.  An
   INTEGER atomic min/max (atomicrmw min / umax / ...) needs no extension and must not raise the
   flag, which is why only the f-prefixed opcodes are tested."
  (when (and ll-path (probe-file ll-path))
    (with-open-file (s ll-path :direction :input :if-does-not-exist nil)
      (when s
        (loop for line = (read-line s nil nil)
              while line
              thereis (and (search "atomicrmw" line)
                           (or (search " fmin " line) (search " fmax " line))))))))

;;;; ----------------------------------------------------------------------
;;;; Endeavour 192 (cache hints) -- the post-opt pass: walk each addrspace(1) access to its kernel argument and lower the hint
;;;; See tests/spec/192-cache-hints/cache-hints.md.
;;;; ----------------------------------------------------------------------

;; src/compiler.lisp
(defparameter +ll-ssa-name-re+ "%[-a-zA-Z$._0-9]+"
  "Endeavour 192.  An unquoted LLVM SSA name (named or numbered).")

;; src/compiler.lisp
(defun %ll-split-top-level-commas (s)
  "Endeavour 192.  Split S on commas outside () [] {} <> -- LLVM 21 parameter attributes such as
   captures(ret: address, provenance) contain commas."
  (let ((out '()) (depth 0) (start 0))
    (loop for i from 0 below (length s)
          for c = (cl:char s i)
          do (case c
               ((#\( #\[ #\{ #\<) (incf depth))
               ((#\) #\] #\} #\>) (decf depth))
               (#\, (when (zerop depth)
                      (push (subseq s start i) out)
                      (setf start (1+ i))))))
    (push (subseq s start) out)
    (mapcar (lambda (x) (string-trim " " x)) (nreverse out))))

;; src/compiler.lisp
(defun %ll-define-info (line)
  "Endeavour 192.  For a `define ... @NAME(PARAMS) ...` line return (values NAME PARAMS), PARAMS a
   list of (SSA-NAME . POINTER-ADDRSPACE1-P) in order; NIL for any other line."
  (when (alexandria:starts-with-subseq "define " line)
    (let ((at (search " @" line)))
      (when at
        (let* ((open (position #\( line :start at))
               (name (and open (string-trim "\"" (subseq line (+ at 2) open)))))
          (when open
            (let ((depth 0) (close nil))
              (loop for i from open below (length line)
                    for c = (cl:char line i)
                    do (case c
                         (#\( (incf depth))
                         (#\) (decf depth) (when (zerop depth) (setf close i) (cl:return)))))
              (when close
                (values name
                        (loop for chunk in (%ll-split-top-level-commas (subseq line (1+ open) close))
                              for ssa = (car (last (cl-ppcre:all-matches-as-strings +ll-ssa-name-re+ chunk)))
                              collect (cons ssa (alexandria:starts-with-subseq "ptr addrspace(1)" chunk))))))))))))

;; src/compiler.lisp
(defun %ll-pointer-roots (name defs params memo)
  "Endeavour 192.  The set (list) of addrspace(1) POINTER-parameter indices that the SSA value NAME
   is derived from, walking getelementptr / bitcast / addrspacecast / inttoptr / phi / select.  DEFS: SSA name
   -> right-hand side text.  PARAMS: SSA name -> (index . pointer-p).  MEMO guards cycles (a phi
   reached again contributes nothing)."
  (multiple-value-bind (cached found) (gethash name memo)
    (when found (return-from %ll-pointer-roots cached)))
  (setf (gethash name memo) nil)
  (let* ((param (gethash name params))
         (rhs (gethash name defs))
         (roots
           (cond
             (param (list (car param)))   ; PTX passes every handle field as i64, so any root counts
             ((null rhs) nil)
             ((or (alexandria:starts-with-subseq "getelementptr" rhs)
                  (alexandria:starts-with-subseq "bitcast" rhs)
                  (alexandria:starts-with-subseq "addrspacecast" rhs))
              (let ((base (cl-ppcre:scan-to-strings
                           "ptr(?: addrspace\\(\\d+\\))? (%[-a-zA-Z$._0-9]+)" rhs)))
                (when base
                  (%ll-pointer-roots (subseq base (position #\% base)) defs params memo))))
             ;; PTX: the kernel receives pointers as i64 and rebuilds them with inttoptr.
             ((alexandria:starts-with-subseq "inttoptr" rhs)
              (let ((op (cl-ppcre:scan-to-strings "^inttoptr i64 (%[-a-zA-Z$._0-9]+)" rhs)))
                (when op
                  (%ll-pointer-roots (subseq op (position #\% op)) defs params memo))))
             ((or (alexandria:starts-with-subseq "phi ptr" rhs)
                  (alexandria:starts-with-subseq "select" rhs))
              (let ((ops (if (alexandria:starts-with-subseq "phi" rhs)
                             (mapcar (lambda (m) (string-trim "[ " (subseq m 0 (position #\, m))))
                                     (cl-ppcre:all-matches-as-strings "\\[ *[^,\\]]+," rhs))
                             (mapcar (lambda (m) (subseq m (position #\% m)))
                                     (cl-ppcre:all-matches-as-strings
                                      "ptr(?: addrspace\\(\\d+\\))? %[-a-zA-Z$._0-9]+" rhs)))))
                (remove-duplicates
                 (loop for op in ops
                       when (char= (cl:char op 0) #\%)
                         append (%ll-pointer-roots op defs params memo)))))
             (t nil))))
    (setf (gethash name memo) roots)
    roots))

;; src/compiler.lisp
(defun %ptx-elem-asm (elem)
  "Endeavour 192.  (values PTX-SUFFIX ASM-CONSTRAINT) for an LLVM scalar type the hinted ld/st
   handles, or NIL (that access is left unhinted)."
  (cond ((string= elem "float")  (values "f32" "f"))
        ((string= elem "double") (values "f64" "d"))
        ((string= elem "i32")    (values "b32" "r"))
        ((string= elem "i64")    (values "b64" "l"))
        (t nil)))

;; src/compiler.lisp
(defun %ll-type-shape (type)
  "Endeavour 192.  For an LLVM type string return (values LANES ELEM): LANES 1 for a scalar,
   2 or 4 for <N x ELEM>; NIL for anything else."
  (let ((m (nth-value 1 (cl-ppcre:scan-to-strings "^<(\\d+) x ([a-z0-9]+)>$" type))))
    (cond (m (let ((n (parse-integer (aref m 0))))
               (when (member n '(2 4)) (values n (aref m 1)))))
          ((cl-ppcre:scan "^[a-z0-9]+$" type) (values 1 type))
          (t nil))))

;; src/compiler.lisp
(defun %ptx-target-sm ()
  "Endeavour 192.  The PTX target's SM number (sm_90a -> 90), defaulting to 80."
  (or (ignore-errors
       (parse-integer (string-left-trim "smSM_" (ptx-compute-capability-string)) :junk-allowed t))
      80))

;; src/compiler.lisp
(defun %ptx-cache-op (kind intent prefetch readonly lanes suffix)
  "Endeavour 192.  (values OPCODE POLICY-P) for a hinted PTX access.  KIND :load / :store.
   Qualifier order follows the PTX grammar ld.global{.cop}{.nc}{.L1::evict_last}{.L2::cache_hint}
   {.L2::NB}{.vN}.type: :streaming -> .cs; :no-l1 -> .cg; :reused -> .L2::cache_hint with an
   evict_last policy register (POLICY-P true: the caller emits the createpolicy and passes %crp) on
   sm_80+, else L1::evict_last (loads only); PREFETCH (loads) -> .L2::NB; READONLY (loads) -> .nc.
   Every combination this produces was assembled by CUDA 12.4 ptxas for sm_80 and sm_90."
  (let ((parts (list (if (eq kind :load) "ld" "st") "global"))
        (policy nil))
    (flet ((add (x) (setf parts (append parts (list x)))))
      (case intent
        (:streaming (add "cs"))
        (:no-l1     (add "cg")))
      (when (and readonly (eq kind :load)) (add "nc"))
      (when (eq intent :reused)
        (cond ((>= (%ptx-target-sm) 80) (add "L2::cache_hint") (setf policy t))
              ((eq kind :load) (add "L1::evict_last"))))
      (when (and prefetch (eq kind :load)) (add (format nil "L2::~dB" prefetch)))
      (when (> lanes 1) (add (format nil "v~d" lanes)))
      (add suffix))
    (values (format nil "~{~a~^.~}" parts) policy)))

;; src/compiler.lisp
(defun %ll-align-of (tail)
  "Endeavour 192.  The `align N` value in an instruction TAIL, or NIL."
  (let ((m (nth-value 1 (cl-ppcre:scan-to-strings "align (\\d+)" tail))))
    (when m (parse-integer (aref m 0)))))

;; src/compiler.lisp
(defun %ptx-policy-wrap (policy-p body)
  "Endeavour 192.  BODY (one PTX instruction, ending in ;) wrapped in its own scope with an
   L2 evict_last access policy in %crp when POLICY-P; BODY unchanged otherwise.  Lines are
   separated with the LLVM string escapes \\0A\\09 (newline, tab)."
  (if policy-p
      (format nil "{\\0A\\09.reg .b64 %crp;\\0A\\09createpolicy.fractional.L2::evict_last.b64 %crp, 1.0;\\0A\\09~a\\0A\\09}"
              body)
      body))

;; src/compiler.lisp
(defun %ptx-hinted-load-lines (result type ptr intent prefetch readonly tail counter)
  "Endeavour 192.  Replacement lines for `RESULT = load TYPE, ptr addrspace(1) PTR TAIL`, or NIL
   when the access cannot be hinted (unsupported type, or a vector load not naturally aligned --
   a .v4 ld needs 16-byte alignment, and LLVM marks a weaker one by splitting it).  COUNTER makes
   the helper names unique within the file."
  (multiple-value-bind (lanes elem) (%ll-type-shape type)
    (when lanes
      (multiple-value-bind (sfx con) (%ptx-elem-asm elem)
        (when sfx
          (let* ((elem-bytes (if (member elem '("double" "i64") :test #'string=) 8 4))
                 (align (or (%ll-align-of tail) 0)))
            (when (or (= lanes 1) (>= align (* lanes elem-bytes)))
              (multiple-value-bind (op policy) (%ptx-cache-op :load intent prefetch readonly lanes sfx)
                (let ((pol (if policy ", %crp" "")))
                  (if (= lanes 1)
                      (list (format nil "  ~a = call ~a asm sideeffect \"~a\", \"=~a,l,~~{memory}\"(ptr addrspace(1) ~a)"
                                    result type
                                    (%ptx-policy-wrap policy (format nil "~a $0, [$1]~a;" op pol))
                                    con ptr))
                      (let* ((base (format nil "%cr.l~d" counter))
                             (struct (format nil "{ ~{~a~^, ~} }" (make-list lanes :initial-element elem)))
                             (outs (format nil "{~{$~d~^, ~}}" (loop for i below lanes collect i)))
                             (cons-str (format nil "~{=~a,~}l,~~{memory}" (make-list lanes :initial-element con)))
                             (lines (list (format nil "  ~a = call ~a asm sideeffect \"~a\", \"~a\"(ptr addrspace(1) ~a)"
                                                  base struct
                                                  (%ptx-policy-wrap policy (format nil "~a ~a, [$~d]~a;" op outs lanes pol))
                                                  cons-str ptr))))
                        (dotimes (i lanes)
                          (push (format nil "  ~a.e~d = extractvalue ~a ~a, ~d" base i struct base i) lines))
                        (dotimes (i lanes)
                          (push (format nil "  ~a = insertelement ~a ~a, ~a ~a.e~d, i32 ~d"
                                        (if (= i (1- lanes)) result (format nil "~a.v~d" base i))
                                        type (if (zerop i) "poison" (format nil "~a.v~d" base (1- i)))
                                        elem base i i)
                                lines))
                        (nreverse lines))))))))))))

;; src/compiler.lisp
(defun %ptx-hinted-store-lines (type value ptr intent tail counter)
  "Endeavour 192.  Replacement lines for `store TYPE VALUE, ptr addrspace(1) PTR TAIL`, or NIL when
   the access cannot be hinted (see %ptx-hinted-load-lines; :reused below sm_80 has no store form)."
  (multiple-value-bind (lanes elem) (%ll-type-shape type)
    (when lanes
      (multiple-value-bind (sfx con) (%ptx-elem-asm elem)
        (when sfx
          (let* ((elem-bytes (if (member elem '("double" "i64") :test #'string=) 8 4))
                 (align (or (%ll-align-of tail) 0)))
            (when (or (= lanes 1) (>= align (* lanes elem-bytes)))
              (multiple-value-bind (op policy) (%ptx-cache-op :store intent nil nil lanes sfx)
                (let ((pol (if policy ", %crp" "")))
                  (when (or policy (not (eq intent :reused)))
                    (if (= lanes 1)
                        (list (format nil "  call void asm sideeffect \"~a\", \"l,~a,~~{memory}\"(ptr addrspace(1) ~a, ~a ~a)"
                                      (%ptx-policy-wrap policy (format nil "~a [$0], $1~a;" op pol))
                                      con ptr type value))
                        (let ((base (format nil "%cr.s~d" counter))
                              (lines '()))
                          (dotimes (i lanes)
                            (push (format nil "  ~a.e~d = extractelement ~a ~a, i32 ~d" base i type value i) lines))
                          (push (format nil "  call void asm sideeffect \"~a\", \"l,~{~a~^,~},~~{memory}\"(ptr addrspace(1) ~a~{, ~a~})"
                                        (%ptx-policy-wrap policy
                                                          (format nil "~a [$0], {~{$~d~^, ~}}~a;"
                                                                  op (loop for i from 1 to lanes collect i) pol))
                                        (make-list lanes :initial-element con) ptr
                                        (loop for i below lanes collect (format nil "~a ~a.e~d" elem base i)))
                                lines)
                          (nreverse lines)))))))))))))

;; src/compiler.lisp
(defun %spv-cache-controls (kind intent)
  "Endeavour 192.  ((LEVEL . CONTROL) ...) for a SPIR-V CacheControl{Load,Store}INTEL decoration,
   level 0 = L1, 1 = L3.  Load controls: Uncached 0, Cached 1, Streaming 2.  Store controls:
   Uncached 0, WriteThrough 1, WriteBack 2, Streaming 3.  NIL for :default (no decoration)."
  (if (eq kind :load)
      (case intent
        (:streaming '((0 . 2) (1 . 2)))
        (:reused    '((0 . 1) (1 . 1)))
        (:no-l1     '((0 . 0) (1 . 1))))
      (case intent
        (:streaming '((0 . 3) (1 . 3)))
        (:reused    '((0 . 2) (1 . 2)))
        (:no-l1     '((0 . 0) (1 . 2))))))

;; src/compiler.lisp
(defun %ll-max-metadata-id (lines)
  "Endeavour 192.  The largest N of a `!N = ` definition in LINES (0 when none)."
  (let ((mx 0))
    (loop for l across lines
          do (cl-ppcre:register-groups-bind ((#'parse-integer n)) ("^!(\\d+) = " l)
               (when (> n mx) (setf mx n))))
    mx))

;; src/compiler.lisp
(defun %ll-kernels-with-cache-entries (lines)
  "Endeavour 192.  T when some `define` in LINES names an entry point with a non-empty
   *KERNEL-CACHE-HINT-TABLE* entry -- so the pass (and the extra vectorizer run) costs nothing for
   kernels that carry no hint and no read-only argument."
  (loop for l across lines
        thereis (let ((name (%ll-define-info l)))
                  (and name (gethash name *kernel-cache-hint-table*)))))

;; src/compiler.lisp
(defun %ll-read-lines (path)
  "Endeavour 192.  The lines of the text file PATH, as a vector."
  (with-open-file (in path :direction :input)
    (coerce (loop for l = (read-line in nil nil) while l collect l) 'vector)))

;; src/compiler.lisp
(defun %apply-cache-hints-to-ll (ll-path backend)
  "Endeavour 192.  Lower :cache hints in the POST-OPT LLVM IR at LL-PATH, in place, for BACKEND
   (:ptx or :spirv).  Returns the number of accesses rewritten.

   Every addrspace(1) load / store inside an entry point listed in *KERNEL-CACHE-HINT-TABLE* has its
   pointer walked back to a kernel argument (%ll-pointer-roots); the argument's entry decides:
     PTX   -- a :cache hint (intent or prefetch) replaces the access with an `asm sideeffect` ld/st
              carrying the qualifiers (memory-clobbered for ordering; ptxas still schedules it as
              an ordinary load).  A read-only argument without a hint gets !invariant.load back,
              which -O3 drops when it narrows a lane-accessed vector load (BUG 134).  The
              load/store vectorizer is run FIRST, so hinted accesses are already vector-width.
     SPIRV -- a :cache intent decorates a fresh zero-offset GEP of the pointer with
              CacheControl{Load,Store}INTEL !spirv.Decorations (llvm-spirv keeps them; -O3 would not
              have).  The GEP is typed with the ACCESSED type: an i8 GEP makes llvm-spirv insert a
              pointer bitcast, and the access then goes through the undecorated bitcast.  Prefetch size and read-only-ness have no SPIR-V mapping here.
   Accesses whose pointer has no single root, and types the asm path does not handle, are left as
   they are (a hint is never required for correctness).  An argument the function stores to,
   updates atomically, or passes to a call is never (re-)marked read-only, whatever its position."
  (unless (and ll-path (probe-file ll-path))
    (return-from %apply-cache-hints-to-ll 0))
  (let ((lines (%ll-read-lines ll-path)))
    (unless (%ll-kernels-with-cache-entries lines)
      (return-from %apply-cache-hints-to-ll 0))
    (when (eq backend :ptx)
      ;; Vector width first: once an access is inline asm, llc's own vectorizer can no longer merge it.
      (let ((vec (make-pathname :type "lsv.ll" :defaults ll-path)))
        (if (%run-passes-in-process ll-path vec "function(load-store-vectorizer)")
            (progn (setf lines (%ll-read-lines vec)) (ignore-errors (delete-file vec)))
            (log:warn "192: load-store-vectorizer failed on ~a; hinting the unvectorized IR" ll-path))))
    (let* ((out '()) (rewritten 0) (counter 0)
           (next-md (1+ (%ll-max-metadata-id lines)))
           (invariant-md nil)
           (deco-mds (make-hash-table :test 'equal))   ; (kind . intent) -> metadata id
           (extra-md '())
           (i 0) (n (length lines)))
      (labels ((emit (l) (push l out))
               (md-id () (prog1 next-md (incf next-md)))
               (deco-md (kind intent)
                 (or (gethash (cons kind intent) deco-mds)
                     (let* ((outer (md-id))
                            (pairs (%spv-cache-controls kind intent))
                            (inner (loop repeat (length pairs) collect (md-id))))
                       (push (format nil "!~d = !{~{!~d~^, ~}}" outer inner) extra-md)
                       (loop for p in pairs for id in inner
                             do (push (format nil "!~d = !{i32 ~d, i32 ~d, i32 ~d}"
                                              id (if (eq kind :load) 6442 6443) (car p) (cdr p))
                                      extra-md))
                       (setf (gethash (cons kind intent) deco-mds) outer)))))
        (loop while (< i n)
              do (let ((line (aref lines i)))
                   (multiple-value-bind (fname fparams) (%ll-define-info line)
                     (let ((entries (and fname (gethash fname *kernel-cache-hint-table*))))
                       (if (null entries)
                           (progn (emit line) (incf i))
                           ;; ---- an entry point with hints: collect its body, then rewrite.
                           (let ((body '()) (defs (make-hash-table :test 'equal)) (written (make-hash-table))
                                 (call-decos (make-hash-table :test 'equal))
                                 (params (make-hash-table :test 'equal)) (memo (make-hash-table :test 'equal)))
                             (emit line) (incf i)
                             (loop for (ssa . ptr-p) in fparams for k from 0
                                   when ssa do (setf (gethash ssa params) (cons k ptr-p)))
                             (loop while (and (< i n) (not (string= (aref lines i) "}")))
                                   do (let ((b (aref lines i)))
                                        (cl-ppcre:register-groups-bind (lhs rhs)
                                            ("^\\s*(%[-a-zA-Z$._0-9]+) = (.*)$" b)
                                          (setf (gethash lhs defs) rhs))
                                        (push b body) (incf i)))
                             ;; Arguments this function may WRITE (store / atomicrmw / cmpxchg / a call
                             ;; that is handed the pointer): never re-mark those read-only.
                             (setf body (nreverse body))
                             (dolist (b body)
                               (when (or (search "store " b) (search "atomicrmw" b)
                                         (search "cmpxchg" b) (search "call " b))
                                 (dolist (m (cl-ppcre:all-matches-as-strings
                                             "ptr addrspace\\(1\\) %[-a-zA-Z$._0-9]+" b))
                                   (dolist (r (%ll-pointer-roots (subseq m (position #\% m)) defs params memo))
                                     (setf (gethash r written) t)))))
                             ;; SPIR-V block / coop-matrix builtins (2D block load / store / prefetch,
                             ;; CooperativeMatrixLoad/StoreKHR): their global pointer ARGUMENT is decorated
                             ;; on its DEFINING instruction, the placement the 2026-08-27 probe verified IGC
                             ;; accepts.  (prefetch-tile lowers to Subgroup2DBlockPrefetchINTEL.)
                             (when (eq backend :spirv)
                               (dolist (b body)
                                 (when (and (search "call " b) (search "@__spirv_" b))
                                   (let ((kind (cond ((search "Store" b) :store)
                                                     ((or (search "Load" b) (search "Prefetch" b)) :load))))
                                     (when kind
                                       (dolist (m (cl-ppcre:all-matches-as-strings
                                                   "ptr addrspace\\(1\\) %[-a-zA-Z$._0-9]+" b))
                                         (let* ((p (subseq m (position #\% m)))
                                                (roots (%ll-pointer-roots p defs params memo))
                                                (e (and (= (length roots) 1) (assoc (first roots) entries))))
                                           (when (and e (second e) (%spv-cache-controls kind (second e))
                                                      (gethash p defs))
                                             (setf (gethash p call-decos) (cons kind (second e)))))))))))
                             (dolist (b body)
                               (let ((done nil))
                                 ;; LOAD:  %r = load T, ptr addrspace(1) %p, tail
                                 (cl-ppcre:register-groups-bind (result type ptr tail)
                                     ("^\\s*(%[-a-zA-Z$._0-9]+) = load ([^,]+), ptr addrspace\\(1\\) (%[-a-zA-Z$._0-9]+)(.*)$" b)
                                   (unless (or (search "atomic" type) (search "volatile" type))
                                     (let* ((roots (%ll-pointer-roots ptr defs params memo))
                                            (e (and (= (length roots) 1) (assoc (first roots) entries))))
                                       (when e
                                         (destructuring-bind (idx intent prefetch ro-declared) e
                                           (let ((ro (and ro-declared (not (gethash idx written)))))
                                           (when (and ro-declared (not ro))
                                             (log:debug "192: ~a writes argument ~d -- not re-marked read-only" fname idx))
                                           (cond
                                             ((and (eq backend :ptx) (or intent prefetch))
                                              (let ((new (%ptx-hinted-load-lines result type ptr intent prefetch ro
                                                                                 tail (incf counter))))
                                                (cond (new (mapc #'emit new) (incf rewritten) (setf done t))
                                                      (t (log:debug "192: unhinted (type/alignment): ~a" b)))))
                                             ((and (eq backend :spirv) intent (%spv-cache-controls :load intent))
                                              (let ((g (format nil "%cr.d~d" (incf counter))))
                                                (emit (format nil "  ~a = getelementptr inbounds ~a, ptr addrspace(1) ~a, i64 0, !spirv.Decorations !~d"
                                                              g type ptr (deco-md :load intent)))
                                                (emit (format nil "  ~a = load ~a, ptr addrspace(1) ~a~a" result type g tail))
                                                (incf rewritten) (setf done t))))
                                           ;; read-only, PTX, not turned into asm: put !invariant.load back
                                           (when (and (not done) ro (eq backend :ptx)
                                                      (not (search "!invariant.load" tail)))
                                             (unless invariant-md
                                               (setf invariant-md (md-id))
                                               (push (format nil "!~d = !{}" invariant-md) extra-md))
                                             (emit (format nil "  ~a = load ~a, ptr addrspace(1) ~a~a, !invariant.load !~d"
                                                           result type ptr tail invariant-md))
                                             (incf rewritten) (setf done t))))))))
                                 ;; STORE: store T VALUE, ptr addrspace(1) %p, tail
                                 (unless done
                                   (cl-ppcre:register-groups-bind (tv ptr tail)
                                       ("^\\s*store (.+), ptr addrspace\\(1\\) (%[-a-zA-Z$._0-9]+)(.*)$" b)
                                     (unless (or (search "atomic" tv) (search "volatile" tv))
                                       (let* ((type (if (char= (cl:char tv 0) #\<)
                                                        (subseq tv 0 (1+ (position #\> tv)))
                                                        (subseq tv 0 (position #\Space tv))))
                                              (value (string-trim " " (subseq tv (length type))))
                                              (roots (%ll-pointer-roots ptr defs params memo))
                                              (e (and (= (length roots) 1) (assoc (first roots) entries)))
                                              (intent (second e)))
                                         (when intent
                                           (cond
                                             ((eq backend :ptx)
                                              (let ((new (%ptx-hinted-store-lines type value ptr intent tail (incf counter))))
                                                (cond (new (mapc #'emit new) (incf rewritten) (setf done t))
                                                      (t (log:debug "192: unhinted store (type/alignment): ~a" b)))))
                                             ((%spv-cache-controls :store intent)
                                              (let ((g (format nil "%cr.d~d" (incf counter))))
                                                (emit (format nil "  ~a = getelementptr inbounds ~a, ptr addrspace(1) ~a, i64 0, !spirv.Decorations !~d"
                                                              g type ptr (deco-md :store intent)))
                                                (emit (format nil "  store ~a, ptr addrspace(1) ~a~a" tv g tail))
                                                (incf rewritten) (setf done t)))))))))
                                 (unless done
                                   (let* ((lhs (cl-ppcre:register-groups-bind (l) ("^\\s*(%[-a-zA-Z$._0-9]+) = " b) l))
                                          (cd (and lhs (gethash lhs call-decos))))
                                     (cond ((and cd (not (search "!spirv.Decorations" b)))
                                            (emit (format nil "~a, !spirv.Decorations !~d" b (deco-md (car cd) (cdr cd))))
                                            (incf rewritten))
                                           (t (emit b))))))))))))))
      (with-open-file (o ll-path :direction :output :if-exists :supersede)
        (dolist (l (nreverse out)) (write-line l o))
        (dolist (l (nreverse extra-md)) (write-line l o)))
      (log:info "192: ~d access(es) rewritten for ~a in ~a" rewritten backend (file-namestring ll-path))
      rewritten)))

;; src/compiler.lisp
(defun %ll-uses-cache-control-decorations-p (ll-path)
  "Endeavour 192.  T when the .ll text at LL-PATH carries a CacheControl{Load,Store}INTEL
   !spirv.Decorations node (6442 / 6443), so llvm-spirv must be given SPV_INTEL_cache_controls."
  (when (and ll-path (probe-file ll-path))
    (with-open-file (s ll-path :direction :input :if-does-not-exist nil)
      (when s
        (loop for line = (read-line s nil nil)
              while line
              thereis (or (search "!{i32 6442," line) (search "!{i32 6443," line)))))))

(defun compile-to-spirv (module output-path &key debug-p)
  "Compiles an LLVM Module to SPIR-V via opt (full -O3) -> llvm-as -> llvm-spirv."
  (let* ((base-path (uiop:pathname-directory-pathname output-path))
         (name (pathname-name output-path))
         (ll-file     (merge-pathnames (format nil "~a.temp.ll" name) base-path))
         (ll-opt-file (merge-pathnames (format nil "~a.opt.ll"  name) base-path))
         (bc-file     (merge-pathnames (format nil "~a.temp.bc" name) base-path))
         (spv-file output-path))
    (%remove-dead-array-returning-functions module)
    (llvm-set-target module "spir64-unknown-unknown")
    (when (or (%module-uses-native-builtin-p module)
              (%module-uses-async-copy-builtin-p module))
      (%emit-opencl-version-metadata module))
    (let* ((ir (cffi:foreign-string-to-lisp (llvm-print-module-to-string module)))
           (ir-with-metadata (inject-spir-kernel-metadata ir)))
      (with-open-file (stream ll-file :direction :output :if-exists :supersede)
        (write-string ir-with-metadata stream)))
    (let* ((opt-ok        (%run-opt-pipeline ll-file ll-opt-file +spv-opt-pipeline+))
           (llvm-as-input (if opt-ok ll-opt-file ll-file)))
      ;; ARM A: -O3 has just discarded the decorations codegen attached, so put them back on
      ;; the FINAL address arithmetic.  Inert unless CRISP_CACHE_CONTROL is set.
      (%inject-cache-control-decorations llvm-as-input)
      ;; Endeavour 192: :cache hints -> CacheControl{Load,Store}INTEL on the post-opt IR.
      (%apply-cache-hints-to-ll llvm-as-input :spirv)
      (let ((tool (resolve-tool-executable "llvm-as")))
        (run-tool-command
         (list tool (namestring llvm-as-input) "-o" (namestring bc-file))
         :log-prefix "[SPIR-V] ")))
    (let* ((tool (resolve-tool-executable "llvm-spirv"))
           (debug-flags (if debug-p '("--spirv-debug-info-version=ocl-100") nil))
           (ext-flags (append '("--spirv-ext=+SPV_EXT_shader_atomic_float_add")
                              (when (%ll-uses-fp16-atomic-fadd-p
                                     (if (probe-file ll-opt-file) ll-opt-file ll-file))
                                '("--spirv-ext=+SPV_EXT_shader_atomic_float16_add"))
                              ;; Endeavour 175: a FLOAT atomic min/max needs its own extension.
                              ;; Without it llvm-spirv exits 18 on any kernel using atomic-min! /
                              ;; atomic-max! on floats -- i.e. every grid-reduce-atomic! with
                              ;; #'min or #'max.
                              (when (%175-ll-uses-float-atomic-minmax-p
                                     (if (probe-file ll-opt-file) ll-opt-file ll-file))
                                '("--spirv-ext=+SPV_EXT_shader_atomic_float_min_max"))
                              (when (%module-uses-coop-matrix-p module)
                                '("--spirv-ext=+SPV_KHR_cooperative_matrix"))
                              (when (%module-uses-2d-block-io-p module)
                                '("--spirv-ext=+SPV_INTEL_2d_block_io"))
                              (when (%module-uses-subgroup-mma-p module)
                                '("--spirv-ext=+SPV_INTEL_subgroup_matrix_multiply_accumulate"))
                              (when (%module-uses-split-barrier-p module)
                                '("--spirv-ext=+SPV_INTEL_split_barrier"))
                              (when (%module-uses-bfloat-p module)
                                '("--spirv-ext=+SPV_KHR_bfloat16"))
                              ;; Endeavour 225: op-bit-reverse -> llvm.bitreverse.  Without this the
                              ;; translator EMULATES it (a 23-instruction swap network per call);
                              ;; with it, one OpBitReverse.  The BMG driver accepts it (225 step 2).
                              (when (%225-module-uses-bitreverse-p module)
                                '("--spirv-ext=+SPV_KHR_bit_instructions"))
                              (when (or (and (%cache-control-spec)
                                             (%module-uses-coop-matrix-p module))
                                        ;; Endeavour 192: :cache hints decorated the IR.
                                        (%ll-uses-cache-control-decorations-p
                                         (if (probe-file ll-opt-file) ll-opt-file ll-file)))
                                '("--spirv-ext=+SPV_INTEL_cache_controls"))))
           (flags (append debug-flags ext-flags)))
      (run-tool-command
       (append (list tool) flags (list (namestring bc-file) "-o" (namestring spv-file)))
       :log-prefix "[SPIR-V] "))
    (unless debug-p
      (when (probe-file ll-file)     (delete-file ll-file))
      (when (probe-file ll-opt-file) (delete-file ll-opt-file))
      (when (probe-file bc-file)     (delete-file bc-file)))
    (log:info "Generated SPIR-V: ~a" spv-file)))

;;;; ============================================================
;;;; Bug 028 Part 2 — diagnostic redef: verbose logging to confirm
;;;; %remove-dead-array-returning-functions is called and what it sees.
;;;; Remove once confirmed working.
;;;; ============================================================

;; src/compiler.lisp
(defun %remove-dead-array-returning-functions (module)
  "Scans MODULE for functions whose return type is an LLVM array type
   ([N x T]) and that have no uses (no callers in this module).
   Deletes each such function.

   This is Part 2 of the IGC bug 028 workaround.
   Returns the number of functions deleted."
  (log:info "028-cleanup: starting scan of module for dead array-returning functions")
  (let ((to-delete '())
        (fn-count 0)
        (fn (crisp.llvm-bindings::llvm-get-first-function module)))
    (loop while (and fn (not (cffi:null-pointer-p fn))) do
      (incf fn-count)
      (let* ((fn-name  (crisp.llvm-bindings::llvm-get-value-name fn))
             (fn-type  (crisp.llvm-bindings::llvm-global-get-value-type fn))
             (ret-type (crisp.llvm-bindings::llvm-get-return-type fn-type))
             (is-arr   (crisp.llvm-bindings::llvm-type-kind-is-array? ret-type))
             (no-uses  (cffi:null-pointer-p (crisp.llvm-bindings::llvm-get-first-use fn))))
        (log:info "028-cleanup: fn=~a is-array-ret=~a no-uses=~a" fn-name is-arr no-uses)
        (when (and is-arr no-uses)
          (log:info "028-cleanup: queuing dead array-returning fn ~a for deletion" fn-name)
          (push fn to-delete)))
      (setf fn (crisp.llvm-bindings::llvm-get-next-function fn)))
    (log:info "028-cleanup: scanned ~a function(s), queued ~a for deletion" fn-count (length to-delete))
    (dolist (fn to-delete)
      (crisp.llvm-bindings::llvm-delete-function fn))
    (let ((n (length to-delete)))
      (when (> n 0)
        (log:info "028-cleanup: deleted ~a dead array-returning function(s)" n))
      n)))



;;;; ----------------------------------------------------------------------
;;;; Endeavour 204 -- integer wgmma needs PTX 8.4
;;;; See tests/spec/204-integer-mma/integer-mma.md.
;;;; ----------------------------------------------------------------------

(defun %ll-needs-ptx84-p (ll-file)
  "T when LL-FILE holds a mixed-sign wgmma, which ptxas accepts only at PTX ISA 8.4.  Read from the
   emitted IR so that every other module keeps llc's default version."
  (let ((text (alexandria:read-file-into-string ll-file)))
    (and (or (search ".s32.s8.u8" text) (search ".s32.u8.s8" text)) t)))

(defun %ll-needs-ptx87-p (ll-file)
  "Endeavour 208 phase 4.  T when LL-FILE holds a block-scaled tcgen05.mma (kind::mxf8f6f4 / mxf4 /
   mxf4nvf4 .block_scale), which ptxas accepts only at PTX ISA 8.7.  Read from the emitted IR, as
   %ll-needs-ptx84-p, so every other module keeps llc's default version."
  (let ((text (alexandria:read-file-into-string ll-file)))
    (and (search ".block_scale" text) t)))

(defun compile-to-ptx (module output-path &key (compute-capability "sm_80") debug-p)
  "Compiles an LLVM Module to PTX using llc.
   Pipeline: IR -> opt -O3 (if available) -> llc -> PTX.
   COMPUTE-CAPABILITY: Target GPU architecture (sm_50, sm_75, sm_86, etc.)
                       sm_80 = Ampere (required for endeavor 114's cp.async path).
                       Pre-Ampere targets can pass an explicit value if needed,
                       but kernels using request-load-tile / await-request will
                       fail to compile on anything earlier."
  (declare (ignore debug-p))
  (let* ((base-path (uiop:pathname-directory-pathname output-path))
         (name (pathname-name output-path))
         (ll-file     (merge-pathnames (format nil "~a.temp.ll" name) base-path))
         (ll-opt-file (merge-pathnames (format nil "~a.opt.ll"  name) base-path))
         (ptx-file output-path))

    ;; Set target triple for NVPTX before writing IR
    (llvm-set-target module "nvptx64-nvidia-cuda")

    ;; Endeavor 128 (Phase 4): if any transcendental was lowered to a libdevice
    ;; __nv_* symbol, verify libdevice.10.bc was linked (else a clear error) and set
    ;; the nvvm-reflect-ftz module flag so llc's NVVMReflect resolves __CUDA_FTZ.
    (%ptx-finalize-libdevice module)

    ;; 1. Write raw LLVM IR to .ll file
    (let ((ir (cffi:foreign-string-to-lisp (llvm-print-module-to-string module))))
      (with-open-file (stream ll-file :direction :output :if-exists :supersede)
        (write-string ir stream)))

    ;; 2. Try opt -O3 on the IR.  If it succeeds, feed the optimized IR
    ;;    to llc; otherwise fall back to the raw IR.
    (let* ((opt-ok  (%run-opt-O3 ll-file ll-opt-file))
           (llc-input (if opt-ok ll-opt-file ll-file))
           ;; Endeavour 192: lower :cache hints on the FINAL (post-opt) IR -- -O3 drops metadata, so
           ;; nothing placed in codegen survives -- and re-apply !invariant.load (BUG 134).
           (hint-count (%apply-cache-hints-to-ll llc-input :ptx)))

      ;; 3. llc: IR -> PTX
      (let ((tool (resolve-tool-executable "llc")))
        (run-tool-command
         (append
          (list tool
                "-march=nvptx64"
                (format nil "-mcpu=~a" compute-capability))
          ;; Endeavour 192: eviction priorities and L2::NNNB need PTX ISA 7.4.  +ptx74 only ever
          ;; RAISES the version (sm_80 7.0 -> 7.4; sm_90 stays 7.8, sm_100 8.6).
          (when (plusp hint-count) (list "-mattr=+ptx74"))
          ;; Endeavour 204: +ptx84 only ever raises the version too.
          (when (%ll-needs-ptx84-p llc-input) (list "-mattr=+ptx84"))
          ;; Endeavour 208 phase 4: the block-scaled tcgen05 kinds need PTX ISA 8.7.  Raise-only.
          (when (%ll-needs-ptx87-p llc-input) (list "-mattr=+ptx87"))
          (list (namestring llc-input)
                "-o" (namestring ptx-file)))
         :log-prefix "[PTX] ")))

    ;; Cleanup temp files
    (when (probe-file ll-file)     (delete-file ll-file))
    (when (probe-file ll-opt-file) (delete-file ll-opt-file))

    (log:info "Generated PTX: ~a" ptx-file)))


(defun register-builtins ()
  "Registers built-in storage handle templates (storage, cell, tensor) and
   their system-generated accessor functions.  Called by initialize-compiler."
  (log:info "Registering built-in structs...")

  (when (boundp '*brand-instance-cache*) (clrhash *brand-instance-cache*))
  (when (boundp '*brand-instance-types*) (clrhash *brand-instance-types*))
  (when (boundp '*brand-cache-last-function*) (setf *brand-cache-last-function* nil))

  ;; STORAGE: parameterized by address space only.
  (eval '(with-template-type ((Addr address-space :global))
           (def-record storage
             (address (c-pointer :address-space Addr))
             (byte-size ulong)
             (address-space address-space :c-t Addr))))

  ;; CELL: opaque handle to a storage slice.
  (eval '(with-template-type ((To T) (Addr address-space :global))
           (def-record cell
             (parent (storage Addr))
             (offset ulong)
             (element-type type-spec :c-t To)
             (address-space address-space :c-t Addr))))

  ;; ARRIVAL-SYNC-HANDLE: opaque handle to a sync point.
  (eval '(def-struct crisp-language:arrival-sync-handle
           (crisp-language::counter (cell int :address-space :global))
           (crisp-language::count int)))

  ;; bytes~ helper for cell.
  (register-template 'bytes~ '(To (Addr address-space :global)) nil
    '(def-function bytes~ (c)
       (declare (function ((cell To Addr) => ulong)))
       (declare (crisp-system-generated))
       (return (sizeof To)))
    '((cell To Addr) => ulong))

  ;; TENSOR: N-dimensional strided view over a storage handle.
  (eval '(with-template-type ((To T) (N integer 1) (Addr address-space :global)
                               (Aln align :compact) (Ct contiguity :last))
           (def-record tensor
             (parent  (storage Addr))
             (offset (array ulong N))
             (strides (array ulong N))
             (extents (array ulong N))
             (length  ulong)
             (element-type      type-spec   :c-t To)
             (num-dims          ulong       :c-t N)
             (address-space     address-space :c-t Addr)
             (align             align       :c-t Aln)
             (contiguous-term   contiguity  :c-t Ct))))

  ;; bytes~ helper for tensor.
  (register-template 'bytes~
    '(To (N integer 1) (Addr address-space :global)
      (Aln align :compact) (Ct contiguity :last)) nil
    '(def-function bytes~ (t1)
       (declare (function ((tensor To N Addr Aln Ct) => ulong)))
       (declare (crisp-system-generated))
       (return (sizeof To)))
    '((tensor To N Addr Aln Ct) => ulong))

  ;; Endeavor 122 (FFI) Pass 3: base-ptr~ — returns a storage handle's underlying
  ;; pointer in its NATIVE address space (a (c-pointer :address-space Addr)).
  ;; Pass-through like bytes~: works on a cell/tensor (via parent~) or on a
  ;; storage directly. Used to pass a buffer's base pointer to a foreign function.
  (register-template 'base-ptr~ '(To (Addr address-space :global)) nil
    '(def-function base-ptr~ (c)
       (declare (function ((cell To Addr) => (c-pointer :address-space Addr))))
       (declare (crisp-system-generated))
       (return (address~ (parent~ c))))
    '((cell To Addr) => (c-pointer :address-space Addr)))

  (register-template 'base-ptr~
    '(To (N integer 1) (Addr address-space :global)
      (Aln align :compact) (Ct contiguity :last)) nil
    '(def-function base-ptr~ (t1)
       (declare (function ((tensor To N Addr Aln Ct) => (c-pointer :address-space Addr))))
       (declare (crisp-system-generated))
       (return (address~ (parent~ t1))))
    '((tensor To N Addr Aln Ct) => (c-pointer :address-space Addr)))

  (register-template 'base-ptr~ '((Addr address-space :global)) nil
    '(def-function base-ptr~ (s)
       (declare (function ((storage Addr) => (c-pointer :address-space Addr))))
       (declare (crisp-system-generated))
       (return (address~ s)))
    '((storage Addr) => (c-pointer :address-space Addr)))

  ;; num-rows — return extents[0] (height dimension) of a 2D tensor.
  (register-template 'num-rows
    '(To (Addr address-space :global) (Aln align :compact) (Ct contiguity :last))
    nil
    '(def-function num-rows (m)
       (declare (function ((tensor To 2 Addr Aln Ct) => ulong)))
       (declare (crisp-system-generated))
       (return (~ (extents~ m) 0)))
    '((tensor To 2 Addr Aln Ct) => ulong))

  ;; num-cols — return extents[1] (width dimension) of a 2D tensor.
  (register-template 'num-cols
    '(To (Addr address-space :global) (Aln align :compact) (Ct contiguity :last))
    nil
    '(def-function num-cols (m)
       (declare (function ((tensor To 2 Addr Aln Ct) => ulong)))
       (declare (crisp-system-generated))
       (return (~ (extents~ m) 1)))
    '((tensor To 2 Addr Aln Ct) => ulong))

  ;; get-layout — classify 2D tensor layout at runtime via stride inspection.
  (register-template 'get-layout
    '(To (Addr address-space :global) (Aln align :compact) (Ct contiguity :last))
    nil
    '(def-function get-layout (m)
       (declare (function ((tensor To 2 Addr Aln Ct) => int)))
       (declare (crisp-system-generated))
       (if (= (~ (strides~ m) 1) 1ul)
           0
           (if (= (~ (strides~ m) 0) 1ul)
               1
               2)))
    '((tensor To 2 Addr Aln Ct) => int))

  ;; contiguous-term~ — returns compile-time contiguity value for any tensor.
  (register-template 'contiguous-term~
    '(To (N integer 1) (Addr address-space :global)
      (Aln align :compact) (Ct contiguity :last))
    nil
    '(def-function contiguous-term~ (t1)
       (declare (function ((tensor To N Addr Aln Ct) => contiguity)))
       (declare (crisp-system-generated))
       (return Ct))
    '((tensor To N Addr Aln Ct) => contiguity))

  (log:info "Built-in structs registered.")

  ;; Endeavour 222: the soa-vector record, its bytes~ / footprint~, and footprint~ for tensor.
  (%222-register-soa-vector-record))


(defvar *differentiable-hof-store* (make-hash-table :test 'eq)
  "Maps HOF function name to info plist for inline backward differentiation.")


(defvar *implicit-scratch-size-expr-map* (make-hash-table)
  "Maps implicit scratch tensor param-name → size-expr form as written by the user
   (e.g. :match-warp-tile, 1, 4).  Used by generate-implicit-signature for metadata.")

(defvar *reduction-launch-init* (make-hash-table :test 'equal)
  "Endeavour 179.  (KERNEL-NAME . PARAM-NAME) -> the :launch-init plist for that kernel parameter,
   e.g. (:identity 0.0).  Filled during analysis by the :atomic / :cas reduction lowerings, which
   combine INTO their return cell, so the host must put the identity there before every launch.
   Read by generate-declared-signature.  A PERSISTENT global cleared by initialize-compiler, like
   *implicit-scratch-size-expr-map*: metadata emission runs after compile-module returns.")



(defvar *kernel-dispatch-declarations* (make-hash-table :test #'eq)
  "Maps kernel name symbol → plist of dispatch declarations extracted from def-kernel.
   Keys: :global-size, :local-size, :num-groups. Values: the raw s-expression forms
   e.g. :global-size = (global-size :derive-from (width height) :strategy :one-thread-per).")

;; Endeavour 182 -- the occupancy target (tests/spec/182-nvidia-register-budget/).
(defvar *kernel-occupancy-targets* (make-hash-table :test 'equal)
  "Endeavour 182.  Kernel name -> its DECLARED (occupancy-target N) value: a positive integer, or NIL
   for an explicit opt-out.  A kernel ABSENT from the table declared nothing, so the hardware profile's
   :stream-occupancy-target applies if the kernel streams.  Written by internal-def-function for every
   entry point it analyzes (and removed when the declaration is gone), so a recompile cannot see a stale
   entry.")

(defvar *stream-functions* (make-hash-table :test 'equal)
  "Endeavour 182.  Function name -> T when its own body contains a stream loop (a loop-vector-stride,
   which reduce-vec expands to).  Recorded by %expand-loop-vector-stride-form against
   *analyzing-function*.  A stream loop in a separately defined grid function marks THAT function, not
   the kernel calling it -- such a kernel gets no automatic bound (declare one).")

(defvar *analyzing-function* nil
  "Endeavour 182.  The name of the function internal-def-function is analyzing, or NIL.")

  

(defun register-foreign-function (c-name signature &optional backward-name)
  "Registers a (def-foreign-function C-NAME SIGNATURE [BACKWARD-NAME]). SIGNATURE
   is a Crisp arrow spec, possibly wrapped as (function (...)) from #'(...).
   Builds a single function-signature in *function-table* (synthetic param names;
   only the types matter for resolution) and records the verbatim C name in
   *foreign-functions*.

   Endeavor 123 (FFI-AD): when BACKWARD-NAME is supplied, also wires the foreign
   function into *differentiable-functions* (via %register-foreign-backward) so a
   call to it inside a --differentiate kernel routes its backward pass through
   BACKWARD-NAME (the user-supplied VJP)."
  (let* ((spec (if (and (consp signature) (symbolp (first signature))
                        (string-equal (symbol-name (first signature)) "FUNCTION"))
                   (second signature)
                   signature))
         (arrow-pos (position-if (lambda (x) (and (symbolp x)
                                                  (string-equal (symbol-name x) "=>")))
                                 spec))
         (param-type-specs (subseq spec 0 (or arrow-pos (length spec))))
         (return-types (analyze-return-type-from-spec spec))
         (params (loop for ty in param-type-specs
                       for i from 0
                       collect (make-parameter-def
                                :name (intern (format nil "ARG~a" i) (symbol-package c-name))
                                :type (parse-type-specifier ty)
                                :kind :in)))
         (sig (make-function-signature :name c-name
                                       :parameters params
                                       :return-types return-types)))
    (setf (gethash c-name *function-table*) (list sig))
    (setf (gethash c-name *foreign-functions*) (%foreign-c-name c-name))
    (log:info "FFI: registered foreign function ~a -> C name ~s (~a params, returns ~a)"
              c-name (gethash c-name *foreign-functions*) (length params) return-types)
    (when backward-name
      (%register-foreign-backward c-name params return-types backward-name))
    c-name))

(defun %register-foreign-backward (c-name params return-types backward-name)
  "Endeavor 123 (FFI-AD): registers C-NAME in *differentiable-functions* so the
   backward walk (%handle-sub-fn-call-backward / the void-statement branch ->
   %emit-foreign-backward) drives the user-supplied VJP BACKWARD-NAME.

   Unlike the sub-function convention (%count-differentiable-contributions, which
   treats integer scalars as gradient-inert), FFI treats every active scalar
   input — float AND integer — as differentiable, matching Crisp's kernel-level
   integer differentiation.

   Stored slots:
   - :ACTIVE-SCALAR-INDICES — param positions of float/int scalars, in forward
     order. The VJP returns one gradient per such input (accumulated into that
     input's adjoint). :N-FLOAT-PARAMS mirrors the count for legacy callers.
   - :POINTER-PARAM-INDICES — param positions of c-pointer / voidp (active
     memory) inputs. Each gets a shadow pointer appended to the VJP call,
     sourced from <storage>_GRAD (Pass 2 shadow routing).
   - Handles (c-handle) and other types are passive: in neither list, so they
     contribute no seed, no shadow, and no returned gradient."
  (let* ((active-scalar-indices
          (loop for p in params for i from 0
                  when (%ffi-active-scalar-param-p (parameter-def-type p))
                collect i))
         (pointer-param-indices
          (loop for p in params for i from 0
                  when (%ffi-pointer-param-p (parameter-def-type p))
                collect i))
         (n-return (length (remove nil return-types))))
    (setf (gethash c-name *differentiable-functions*)
          (list :bkwd-name backward-name
                :n-float-params (length active-scalar-indices)
                :active-scalar-indices active-scalar-indices
                :pointer-param-indices pointer-param-indices
                :n-return n-return
                :tensor-param-indices nil
                :foreign t))
    (log:info "FFI-AD: registered VJP ~a for foreign ~a (active-scalars=~a pointers=~a n-return=~a)"
              backward-name c-name active-scalar-indices pointer-param-indices n-return)))

(defun %ffi-active-scalar-param-p (type-spec)
  "T if TYPE-SPEC is an active (differentiable) scalar for FFI VJP purposes:
   a float-category OR integer-category scalar. Integers are active here (Crisp
   differentiates them, promoting gradients to float/double), in contrast to the
   sub-function delta convention which treats integer scalars as inert."
  (or (%crisp-float-type-p type-spec)
      (%crisp-integer-scalar-type-p type-spec)))

(defun %ffi-pointer-param-p (type-spec)
  "T if TYPE-SPEC is a c-pointer / voidp (active memory) for FFI shadow routing.
   voidp is matched by name (it is a convenience alias for a generic c-pointer
   and may not canonicalize to a (c-pointer ...) head)."
  (let ((canon (ignore-errors (canonicalize-type-specifier type-spec))))
    (or (and (symbolp canon) (string-equal (symbol-name canon) "VOIDP"))
        (and (symbolp type-spec) (string-equal (symbol-name type-spec) "VOIDP"))
        (and (consp canon) (symbolp (first canon))
             (string-equal (symbol-name (first canon)) "C-POINTER")))))



(defvar *math-precision* :ieee
  "Endeavor 126: active math-precision mode for FP codegen — :ieee (plain, strict FP)
   or :fast (per-instruction fast-math flags stamped on FP ops). Set by
   initialize-compiler from --math-precision / --force-math-precision. Default :ieee
   (PENDING DECISION 2026-07-02): the language's stated default is `fast`, but
   flipping it globally breaks every numerical-correctness check (HOIST-EXPECT exact
   output, VERIFY-AUTODIFF finite-difference) — those must run under :ieee. Kept :ieee
   until we decide precise-default (nvcc/clang style, fast opt-in) vs. fast-default +
   forcing :ieee for all correctness runs.")

(defvar *force-math-precision* nil
  "Endeavor 126: when non-NIL (:fast/:ieee), the --force-math-precision hard override
   is active — it LOCKS the precision, so in-source `(declaim (precision …))` and
   `with-precision` choices are ignored. NIL means no force: declaim (pass 4) /
   with-precision (pass 5) may set *math-precision*. Precedence:
   --force > with-precision > declaim > --math-precision > default(:ieee).")

(defvar *denormal-handling* :preserve
  "Endeavor 126: subnormal handling for FP codegen — :preserve (strict IEEE gradual
   underflow) or :ftz (flush subnormals to sign-preserved zero). Orthogonal to
   *math-precision*. Set by initialize-compiler from --denormal-handling. Stamped as
   the `denormal-fp-math` function attribute (PTX/NVPTX honours it directly; SPIR-V
   needs a DenormFlushToZero execution mode, emitted separately). Default :preserve
   matches the precise (:ieee) default and nvcc (-ftz=false).")

;; Endeavor 130: hardware profiles. (Defined in src — not the overlay — because
;; initialize-compiler references them; forward-referencing a special var from
;; earlier-compiled code is unsafe.)
(defvar *hardware-profiles* (make-hash-table :test 'equal)
  "Endeavor 130: upcased profile-name string -> normalized plist of the target's
   capabilities/limits.  Populated by def-hardware-profile / register-hardware-profile.
   Cleared per-compile by initialize-compiler (so profiles don't leak across files in
   the in-process test runner); the current file's def-hardware-profile forms register
   after that clear.")

(defvar *requested-hardware-profile* nil
  "Endeavor 130: profile name (string) requested via --hardware-profile, or NIL.
   Resolved lazily against *hardware-profiles* by active-hardware-profile.")

(defun %drop-terminal-io-log-appender ()
  "Removes the root logger's plain CONSOLE-APPENDER, leaving the stderr one (BUG 122).
   log4cl's `(log:config :sane :stream S level)` installs TWO root appenders: :SANE's console
   appender, which writes to the dynamic value of *TERMINAL-IO*, and a TRICKY-CONSOLE-APPENDER on S.
   In the crisp-compile executable *TERMINAL-IO* is the process's stdout, so above --log-level=off
   every log line also landed in the IR stream (measured: 303 <INFO> lines on BOTH stdout and stderr
   for 001/01).  Under `sbcl --script` *TERMINAL-IO* is not stdout, which is why no in-process run
   ever showed it.  Logging belongs on stderr only."
  (dolist (a (copy-list (log4cl:logger-appenders log4cl:*root-logger*)))
    (when (eq (type-of a) 'log4cl:console-appender)
      (log4cl:remove-appender log4cl:*root-logger* a))))

(defun %reset-gensym-counter ()
  "Sets *GENSYM-COUNTER* to *GENSYM-COUNTER-BASE*, so gensym-derived names in the output are the
   same for every build and every position in a multi-compilation run (see src/globals.lisp).
   On the first call of the process it first checks that the base exceeds every gensym the image
   has already made; if not, it raises the base above them -- names stay unique, at the cost of
   reproducibility -- and warns that *GENSYM-COUNTER-BASE* needs raising."
  (unless *gensym-base-checked*
    (setf *gensym-base-checked* t)
    (when (>= *gensym-counter* *gensym-counter-base*)
      (log:warn "*gensym-counter-base* (~a) is not above the image's gensym count (~a); output names are no longer reproducible across builds.  Raise *gensym-counter-base* in src/globals.lisp."
                *gensym-counter-base* *gensym-counter*)
      (setf *gensym-counter-base* (* 10 *gensym-counter*))))
  (log:debug "%reset-gensym-counter: ~a -> ~a" *gensym-counter* *gensym-counter-base*)
  (setf *gensym-counter* *gensym-counter-base*))

;;;; Endeavour 193 (logging-output): die, the die record, runtime checks, the log.

(defvar *may-die-functions* (make-hash-table)
  "Endeavour 193.  Function name -> T for every function that may reach a die: directly, or by
   calling one that may.  Filled by the Pass-1 scan (%193-compute-may-die-functions, multi-pass)
   and by analysis (analyze-die-expression / analyze-function-call, both modes).  Such a function
   gets the trailing die-flag parameter.")

(defvar *die-messages* (make-hash-table :test 'equal)
  "Endeavour 193.  Source location of a die -> its compile-time message string (or NIL).
   Phase B turns these into the site table.")

(defvar *die-sites* nil
  "Endeavour 193.  Per-module list of (site-id location message), newest first.  Site ids start
   at 1; 0 in the die record means nobody died.")

(defvar *die-flag-ptr* nil
  "Endeavour 193.  While a may-die function's body is generated: the LLVM pointer to the thread's
   i32 die flag (the kernel's entry alloca, or the function's trailing parameter).  NIL otherwise.")

(defvar *193-form-sites* (make-hash-table :test 'eq :weakness :key)
  "Endeavour 193.  A list read from a .crisp file -> (FILE-NAMESTRING . LINE).  Weak, so it never
   holds a form alive; filled only while *193-read-file* is bound.")

(defvar *193-enclosing-site* nil
  "Endeavour 193.  (FILE . LINE) of the innermost form being analysed that came from a file.")

(defvar *193-enclosing-form* nil
  "Endeavour 193.  The innermost form being analysed that came from a file (has a *193-form-sites* entry).")

(defvar *193-location-sites* (make-hash-table :test 'equal)
  "Endeavour 193.  Under --runtime-checks: analysis location -> (FILE . LINE) of the innermost
   enclosing source form, so a check placed at codegen can name its line.")

(defvar *193-check-site* nil
  "Endeavour 193.  While a node that may emit a bounds check is generated: (LOCATION . MESSAGE).")

(defvar *logging-output-enabled* nil
  "Endeavour 193.  T when compiling with --logging-output (r-t-output and assert messages go to the
   log).  Set by initialize-compiler; implies *runtime-checks-enabled*.")

(defvar *logging-size-bytes* (* 4 1024 1024)
  "Endeavour 193.  --logging-size: the bytes reserved for @__crisp_log (header included).")

(defvar *log-sites* nil
  "Endeavour 193.  Per-module list of (site-id file line pieces location), newest first.  PIECES is
   the message in order: compile-time strings, and a type keyword (:int :uint :long :ulong :float
   :double) for each runtime value.")

(defvar *193-log-messages* (make-hash-table :test 'equal)
  "Endeavour 193.  Analysis location of a log message -> (PIECES FILE LINE).")

(defun %193-die-symbol-p (sym)
  "Endeavour 193.  T when SYM names die (by name: user code is read in :crisp-language)."
  (and (symbolp sym) (string= (symbol-name sym) "DIE")))

(defun %193-may-die-p (name)
  "Endeavour 193.  T when the function NAME may reach a die (see *may-die-functions*).  Under
   --runtime-checks every function may: bounds checks are placed at codegen, after prototypes."
  (and name (or *runtime-checks-enabled* (gethash name *may-die-functions*)) t))

(defun %193-body-dies-directly-p (body)
  "Endeavour 193.  T when the SURFACE forms BODY contain (die ...) -- or, under --runtime-checks,
   an r-t-assert / r-t-assert-0, which then expand to (unless test (die)).  A raw walk: no macro
   expansion, because expanding Crisp macros in Pass 1 has side effects (scratch counters).  A die
   that only a user macro produces is caught at analysis instead (analyze-die-expression), which
   covers every case except a caller compiled BEFORE such a callee -- and that one fails loudly in
   %193-call-flag-arg rather than miscompiling."
  (labels ((walk (f depth)
             (cond ((or (atom f) (> depth 400)) nil)
                   ((%193-die-symbol-p (car f)) t)
                   ((and *runtime-checks-enabled* (symbolp (car f))
                         (member (symbol-name (car f)) '("R-T-ASSERT" "R-T-ASSERT-0") :test #'string=))
                    t)
                   (t (loop for tail on f
                            thereis (and (consp tail) (walk (car tail) (1+ depth))))))))
    (walk body 0)))

(defun %193-parse-size (text)
  "Endeavour 193.  \"4M\" / \"512K\" / \"1G\" / \"65536\" -> bytes."
  (let* ((s (string-trim " " text))
         (last (char-upcase (cl:char s (1- (length s)))))
         (mult (case last (#\K 1024) (#\M (* 1024 1024)) (#\G (* 1024 1024 1024)) (t 1)))
         (digits (if (= mult 1) s (subseq s 0 (1- (length s))))))
    (* mult (parse-integer digits))))

(defun %193-log-capacity-words ()
  "Endeavour 193.  Data words in the log: the size, less the 4-word header (at least 64)."
  (max 64 (- (cl:floor *logging-size-bytes* 4) 4)))

;;;; ----------------------------------------------------------------------
;;;; Endeavour 220 -- the built-in in-/out- storage-handle aliases
;;;; See tests/spec/220-in-out-xxxx/in-out-xxxx.md.
;;;; ----------------------------------------------------------------------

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

;;;; ============================================================================================
;;;; Folded in from overlays/crisp-compiler-overlay.lisp on 2026-08-26.
;;;; These were appended to the overlay in this order and are kept in it, because
;;;; later definitions here reference earlier ones.
;;;; ============================================================================================
(defun %module-uses-bfloat-p (module)
  "Always NIL now.

   Endeavour 155: Crisp no longer emits the LLVM `bfloat` TYPE at all — a bf16 cooperative matrix
   is a 16-bit INTEGER matrix plus an operands-mask bit (see the bf16 header).  So no module needs
   SPV_KHR_bfloat16, and requesting it is what the BMG driver refused to read.

   Kept as a function rather than deleted because compile-to-spirv calls it, and because the day a
   backend DOES want a real bfloat type this is the single place that decides."
  (declare (ignore module))
  cl:nil)

;; tests/run-specs.lisp  (REPLACES validate-spv-bf16-coop -- 155 bf16)
(defun validate-spv-bf16-coop (spv-path)
  "Endeavour 155 — assert a bf16 register tile reached the hardware in INTEL'S bf16 ENCODING.

   That encoding is: A/B cooperative matrices with 16-BIT INTEGER components, an fp32 accumulator,
   and NO SPV_KHR_bfloat16 (there is no bfloat type in the module to require it).  Verified
   against what Intel's own bf16 joint_matrix kernel emits.

   This rung previously asserted the opposite — a 16-bit FLOAT component and a declared
   SPV_KHR_bfloat16 — which is the encoding this driver refuses.  The change is not a relaxation:
   it is the same per-operand strictness applied to the correct target."
  (%validate-coop-operand-elem spv-path 16 "bfloat16 (as i16)" :int-components cl:t))

;; TEMPORARY BISECTION PROBE -- not a fix.  Neuters the Step 4 split so %coop-tensor-ptr+stride
;; emits exactly the pre-155-Step-4 address arithmetic, to determine whether the 256x256 :warps
;; probe's MMA_WRONG is caused by base-plus-delta or was already there.
(defun %coop-split-origin (builder origin)
  "BISECTION STUB: always declines to split."
  (declare (ignore builder))
  (values origin 0))

(defun %module-uses-subgroup-mma-p (module)
  "T if MODULE calls __spirv_SubgroupMatrixMultiplyAccumulateINTEL -- i.e. some kernel in it chose
   the :xe-native lowering.  Mirrors %module-uses-2d-block-io-p exactly, and for the same reason:
   the extension is requested only when it is used, so a kernel on the portable path does not oblige
   the driver to support it."
  (let ((fn (crisp.llvm-bindings::llvm-get-first-function module)))
    (loop until (cffi:null-pointer-p fn) do
      (let ((name (crisp.llvm-bindings::llvm-get-value-name fn)))
        (when (and name (search "SubgroupMatrixMultiplyAccumulate" name))
          (return-from %module-uses-subgroup-mma-p t)))
      (setf fn (crisp.llvm-bindings::llvm-get-next-function fn)))
    nil))

(defun %module-uses-split-barrier-p (module)
  "T if MODULE calls either half of the INTEL split barrier.

   Mirrors %module-uses-2d-block-io-p and %module-uses-subgroup-mma-p: the extension is requested
   only when it is used, so a kernel that never splits does not oblige the driver to support it."
  (let ((fn (crisp.llvm-bindings::llvm-get-first-function module)))
    (loop until (cffi:null-pointer-p fn) do
      (let ((name (crisp.llvm-bindings::llvm-get-value-name fn)))
        (when (and name (search "ControlBarrier" name) (search "INTEL" name))
          (return-from %module-uses-split-barrier-p t)))
      (setf fn (crisp.llvm-bindings::llvm-get-next-function fn)))
    nil))

;;; ==================================================================
;;; Endeavour 163 — helpers folded in from overlays/crisp-compiler-overlay.lisp
;;; on 2026-09-06.  Appended rather than placed beside their callers; move them
;;; if a tidier home is wanted.  Function calls are late-bound, so position only
;;; affects compile-time style warnings, not behaviour.
;;; ==================================================================

;;; ======================================================================
;;; Endeavour 163 — a 16-BIT kernel's BACKWARD needs SPV_EXT_shader_atomic_float16_add.
;;;
;;; Found while building the on-metal numeric gradient check that BUG 054's own note asked for.
;;; The forward of an fp16 MMA kernel translates fine.  Its BACKWARD does not:
;;;
;;;     RequiresExtension: Feature requires the following SPIR-V extension:
;;;      SPV_EXT_shader_atomic_float16_add            (llvm-spirv exit 18)
;;;
;;; because the gradient SCATTER accumulates into A_GRAD / B_GRAD, and those carry the INPUT's
;;; element type -- half -- so the scatter is a half-typed `atomicrmw fadd`.  The ext list asked
;;; for SPV_EXT_shader_atomic_float_add (fp32) and nothing else, so any 16-bit kernel was
;;; untranslatable under --differentiate.  Verified by hand: adding the extension to the exact
;;; failing invocation translates the same .bc cleanly.
;;;
;;; WHY A TEXT SCAN RATHER THAN A MODULE PREDICATE.  Its siblings (%module-uses-coop-matrix-p,
;;; %module-uses-2d-block-io-p) scan FUNCTION NAMES, which cannot see this: `atomicrmw` is an
;;; INSTRUCTION, not a named builtin call.  A module walk would need LLVMGetFirstBasicBlock /
;;; GetFirstInstruction bindings, none of which exist yet.  %inject-cache-control-decorations
;;; already text-scans the emitted .ll in this very function, so this follows local precedent
;;; instead of adding four bindings for one predicate.  Swap it for a module walk if those
;;; bindings ever land for another reason.
;;;
;;; SCOPED TIGHT: the clause fires only when a half-typed atomic fadd is actually present, so
;;; every fp32 and tf32 module gets byte-identical flags.
;;; ======================================================================
(defun %ll-uses-fp16-atomic-fadd-p (ll-path)
  "T when the emitted .ll text at LL-PATH contains a HALF-typed `atomicrmw fadd`, which is what
   requires SPV_EXT_shader_atomic_float16_add.

   This is the gradient-scatter shape: a backward kernel accumulates into <input>_GRAD, whose
   element type is the INPUT's, so differentiating any 16-bit kernel emits one of these.

   Deliberately narrow -- all three of `atomicrmw`, `fadd` and `half` must appear on the SAME
   line, which is how LLVM prints the instruction.  A module with fp32 atomics only answers NIL
   and its flag list is unchanged."
  (and ll-path
       (probe-file ll-path)
       (with-open-file (s ll-path :direction :input :if-does-not-exist cl:nil)
         (and s
              (loop for line = (read-line s cl:nil cl:nil)
                    while line
                      thereis (and (search "atomicrmw" line)
                                   (search "fadd" line)
                                   (search "half" line)))))))

;;;; ----------------------------------------------------------------------
;;;; BUG 135 / Endeavour 206 -- register budgets, launch bounds, microfloat blocks
;;;; See tests/spec/182-nvidia-register-budget/register-budget.md, tests/spec/206-microfloat-blocks/microfloat-blocks.md.
;;;; ----------------------------------------------------------------------

(defvar *kernel-register-budgets* (make-hash-table :test 'equal)
  "BUG 135.  Kernel name -> (:max N :warn M) from (declare (max-registers N)) and
   (declare (warn-max-registers M)).  A kernel with neither has no entry.")

(defparameter *launch-bound-workgroup-threshold* 256
  "BUG 135.  Largest workgroup that cannot be refused at launch for its registers: 256 threads at
   ptxas's default cap of 255 registers fit one compute unit's 65536.  Above this, a kernel with no
   .maxntid can compile to something the GPU will not launch.")

(defvar *microfloat-blocks* (make-hash-table :test 'equal)
  "Endeavour 206.  Block type name -> (:base B :scale S :accum A).  Rebuilt by each compile.")


;;;; ===========================================================================================
;;;; Endeavour 222 -- soa-vector.  tests/spec/222-soa-vector/soa-vector.md
;;;; ===========================================================================================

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

;;;; ----------------------------------------------------------------------
;;;; Endeavour 224 -- complex numbers (folded from the overlay, 2026-12-16)
;;;; See tests/spec/224-complex/complex.md.
;;;; ----------------------------------------------------------------------

(defun %224-read-prelude (relative)
  "Endeavour 224: the top-level forms of the Crisp source file RELATIVE (to the crisp system), read
   as a user file is -- standard readtable, *package* crisp-language."
  (let ((path (asdf:system-relative-pathname :crisp relative))
        (*package* (find-package :crisp-language)))
    (with-open-file (s path :direction :input :external-format :utf-8)
      (loop for form = (read s nil :eof)
            until (eq form :eof)
            collect form))))

(defparameter *224-complex-prelude-forms* (%224-read-prelude "src/prelude/complex.crisp")
  "Endeavour 224: the forms of src/prelude/complex.crisp, read at load time.")

;; Endeavour 225: read by %224-register-builtin-complex below.
(defparameter *225-fft-prelude-forms* (%224-read-prelude "src/prelude/fft.crisp")
  "Endeavour 225: the forms of src/prelude/fft.crisp (cis, twiddle, fft-butterfly, reverse-index),
   read at load time.  Evaluated after complex.crisp, which they use.")

(defparameter *234-sort-prelude-forms* (%224-read-prelude "src/prelude/sort.crisp")
  "Endeavour 234: the forms of src/prelude/sort.crisp (sort-workgroup! and its building blocks), read at
   load time.  Every one is a template, so a kernel that does not sort is unchanged.")

(defun %224-register-builtin-complex ()
  "Endeavour 224: registers the built-in complex numbers -- the (complex T) struct template and its
   function templates -- by evaluating *224-complex-prelude-forms*.  Templates compile nothing until
   instantiated, so a kernel that does not use complex is unchanged.  The redefinition warnings for
   the GEN- / -TYPE helper macros (each initialize-compiler redefines them) are muffled.  Then the
   struct operator dispatch (%224-install-struct-operator-dispatch), which the reset un-did.
   Endeavour 225: then the FFT building blocks, *225-fft-prelude-forms* -- templates too.
   Endeavour 234: then the sort prelude, *234-sort-prelude-forms* -- templates too."
  (let ((*package* (find-package :crisp-language)))
    (handler-bind ((warning #'muffle-warning))
      (dolist (form *224-complex-prelude-forms*)
        (eval form))
      (dolist (form *225-fft-prelude-forms*)
        (eval form))))
  ;; Steps 3 / 4: an operator or math function with a struct operand calls S-<word>.
  (%224-install-struct-operator-dispatch)
  (log:debug "224: built-in complex registered (~d prelude forms); 225: FFT prelude (~d forms)"
             (length *224-complex-prelude-forms*) (length *225-fft-prelude-forms*))
  ;; Endeavour 234: the sort prelude
  (let ((*package* (find-package :crisp-language)))
    (handler-bind ((warning #'muffle-warning))
      (dolist (form *234-sort-prelude-forms*)
        (eval form))))
  (log:debug "234: sort prelude registered (~d forms)" (length *234-sort-prelude-forms*)))

;;;; ----------------------------------------------------------------------
;;;; Endeavour 225 -- in-kernel FFT (folded from the overlay, 2026-12-19)
;;;; See tests/spec/225-fft/fft.md.
;;;; ----------------------------------------------------------------------

(defun %225-module-uses-bitreverse-p (module)
  "Endeavour 225: T if MODULE declares the llvm.bitreverse intrinsic (op-bit-reverse) -- used to add
   --spirv-ext=+SPV_KHR_bit_instructions only when needed, as %module-uses-coop-matrix-p does for
   its extension."
  (let ((fn (crisp.llvm-bindings::llvm-get-first-function module)))
    (loop until (cffi:null-pointer-p fn) do
      (let ((name (crisp.llvm-bindings::llvm-get-value-name fn)))
        (when (and name (search "llvm.bitreverse" name))
          (log:debug "225: ~a uses llvm.bitreverse -> SPV_KHR_bit_instructions" name)
          (return-from %225-module-uses-bitreverse-p t)))
      (setf fn (crisp.llvm-bindings::llvm-get-next-function fn)))
    nil))

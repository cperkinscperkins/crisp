;;;; Crisp - Lisp for Developing GPU Kernels
;;;; Copyright (c) 2025 Christopher Perkins
;;;;
;;;; Licensed under the Apache License v2.0 with LLVM Exceptions. See LICENSE file in the project root.
;;;; SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception


;; src/main.lisp
(in-package :crisp.main)


(defun print-compiler-error (c filename)
  "Prints a formatted compiler error to *error-output*.

   Endeavour 164: *PRINT-RIGHT-MARGIN* is widened for the whole report.  A source location is a
   list of path indices, and the pretty printer breaks a long one across ONE LINE PER ELEMENT —
   a 27-deep location became 27 lines, twice (the condition's own report carries a location too),
   burying the actual message in a column of digits.

   The margin, NOT *print-pretty*.  Binding *print-pretty* to NIL also switches off the printer's
   ABBREVIATIONS, so `#'+` comes out as `(FUNCTION +)` — which changed a diagnostic's text and
   broke 033/errors/08-illegal-function-descendant, whose CHECK-FAIL expects `#'+`.  Widening the
   margin stops the wrapping and leaves every message character-for-character as it was."
  (let ((*print-right-margin* 100000))
    (format *error-output* "~&~%Crisp compilation failed in ~a~@[ at ~a~]:~%  ~a~&"
      filename
      (ignore-errors (crisp.compiler:error-source-location c))
      c)))

(defun initialize-debug-context (module di-builder filepath)
  "Creates and returns the top-level DICompileUnit for a file."
  (let* ((f (file-namestring filepath))
         (d (directory-namestring filepath))
         (flags "") ;; will eventually have to support some pass through flags.
         (di-file (crisp.llvm-bindings:llvm-di-builder-create-file di-builder f (length f) d (length d)))
         (producer "Crisp Compiler"))

    ;; Set Module Flags for Debug Info Version (Required by LLVM/llc)
    ;; Key: "Debug Info Version", Value: 3 (DEBUG_METADATA_VERSION)
    ;; Behavior: 1 (Warning). (Note: C API Error=0, Warning=1, Require=2)
    (let ((key "Debug Info Version")
          (val (crisp.llvm-bindings::llvm-value-as-metadata
                (crisp.llvm-bindings:llvm-const-int (crisp.llvm-bindings:llvm-int32-type) 3 nil))))
      (crisp.llvm-bindings::llvm-add-module-flag module 1 key (length key) val))

    ;; Set Module Flags for DWARF Version (Optional but good)
    (let ((key "Dwarf Version")
          (val (crisp.llvm-bindings::llvm-value-as-metadata
                (crisp.llvm-bindings:llvm-const-int (crisp.llvm-bindings:llvm-int32-type) 4 nil))))
      (crisp.llvm-bindings::llvm-add-module-flag module 1 key (length key) val))

    (crisp.llvm-bindings:llvm-di-builder-create-compile-unit
     di-builder
     39 ; DW_LANG_OpenCL (was 12 C99)
     di-file
     producer (length producer)
     nil ; isOptimized
     flags (length flags)
     0 ; runtimeVersion
     (cffi:null-pointer) 0 ; splitName
     1 ; DW_Emission_Kind_Full
     0 ; DWOId
     nil ; splitDebugInlining
     nil ; debugInfoForProfiling
     (cffi:null-pointer) 0 ; sysroot
     (cffi:null-pointer) 0 ; sdk
     )))



(defun %flag-value (flags prefix)
  "The text after PREFIX (e.g. \"--log-level=\") of the first of FLAGS that starts with it, or NIL."
  (let ((flag (find-if (lambda (f) (alexandria:starts-with-subseq prefix f)) flags)))
    (when flag (subseq flag (length prefix)))))

(defun %parse-choice-flag (value choices default label expected)
  "VALUE (a flag's text, or NIL when the flag is absent) mapped through CHOICES, an alist of
   (\"text\" . keyword) compared case-insensitively.  NIL gives DEFAULT; anything else is an error
   naming LABEL and the EXPECTED spellings, and exits."
  (cond ((null value) default)
        ((cdr (assoc value choices :test #'string-equal)))
        (t (format *error-output* "ERROR: unknown ~a '~a' (expected ~a).~%" label value expected)
           (uiop:quit 1))))

(defun %parse-ir-target (value)
  "An --ir-target= value as a backend keyword (spv / spirv -> :SPIRV, ptx -> :PTX, else its keyword)."
  (let ((val (string-upcase value)))
    (cond
     ((string= val "SPV") :spirv)
     ((string= val "SPIRV") :spirv)
     ((string= val "PTX") :ptx)
     (t (intern val :keyword)))))

(defun %parse-hoist-target (value)
  "A --hoist= value as a hoister keyword (l0 / levelzero -> :L0, opencl / cl -> :OPENCL, cuda -> :CUDA)."
  (let ((val (string-upcase value)))
    (cond
     ((or (string= val "L0") (string= val "LEVELZERO")) :L0)
     ((or (string= val "OPENCL") (string= val "CL")) :OPENCL)
     ((string= val "CUDA") :CUDA)
     (t (intern val :keyword)))))

(defun %reconcile-hoist-target (targets hoist-name target-name target-kw)
  "A hoister needs one IR target.  With no --ir-target at all, enable TARGET-KW and say so; with targets
   that do not include it, it is an error.  Returns the (possibly defaulted) TARGETS."
  (if (null targets)
      ;; Helpful default (e.g. --hoist=L0 -> spv)
      (progn
       (format *error-output* "; Auto-enabling --ir-target=~a (required for --hoist=~a)~%" target-name hoist-name)
       (list target-kw))
      ;; Validation (e.g. L0 requires spv)
      (progn
        (unless (member target-kw targets)
          (format *error-output* "ERROR: --hoist=~a requires --ir-target=~a. Found targets: ~a~%"
                  hoist-name target-name targets)
          (uiop:quit 1))
        targets)))

(defun parse-cli-args (args)
  "Parses command-line arguments and returns (values files output-file debug-p single-pass-p targets metadata-p hoist-targets).
Supports one or more .crisp source files: the last file is treated as the primary (determines output name)."
  (let* ((flags (remove-if-not (lambda (arg) (char= (cl:char arg 0) #\-)) args))
         (files (remove-if (lambda (arg) (char= (cl:char arg 0) #\-)) args))
         ;; Endeavor 122 (FFI): foreign-library bitcode files are passed
         ;; alongside the .crisp sources; split them out here.
         (bc-files (remove-if-not (lambda (f) (string-equal (pathname-type f) "bc")) files))
         (source-files (remove-if (lambda (f) (string-equal (pathname-type f) "bc")) files))
         (log-level-value (%flag-value flags "--log-level="))
         (log-level (if log-level-value
                        (intern (string-upcase log-level-value) :keyword)
                        :off))
         (single-pass-p (member "--single-pass" flags :test #'string=))
         (debug-p (or (member "-g" flags :test #'string=)
                      (member "--debug" flags :test #'string=)))
         (runtime-checks-p (member "--runtime-checks" flags :test #'string=))
         ;; Endeavour 193: --logging-output (implies --runtime-checks) and the log's size.
         (logging-output-p (member "--logging-output" flags :test #'string=))
         (logging-size-value (%flag-value flags "--logging-size="))
         (differentiate-p (member "--differentiate" flags :test #'string=))

         ;; Endeavor 126: precision axis. --force-math-precision overrides
         ;; --math-precision (and, later, all in-source precision choices).
         (force-prec-value (%flag-value flags "--force-math-precision="))
         ;; Parsed SEPARATELY (not pre-resolved) so the compiler knows which is the
         ;; hard lock: force > with-precision > declaim > math > default(:ieee).
         (math-precision-mode
          (%parse-choice-flag (%flag-value flags "--math-precision=")
                              '(("fast" . :fast) ("ieee" . :ieee)) :ieee
                              "math precision" "ieee|fast"))
         (force-precision-mode
          (%parse-choice-flag force-prec-value
                              '(("fast" . :fast) ("ieee" . :ieee)) nil
                              "forced math precision" "ieee|fast"))
         ;; Endeavor 126: default subnormal handling is :preserve.
         (denormal-handling
          (%parse-choice-flag (%flag-value flags "--denormal-handling=")
                              '(("ftz" . :ftz) ("preserve" . :preserve)) :preserve
                              "denormal handling" "ftz|preserve"))

         ;; Endeavor 130: hardware profile selection — a profile NAME, resolved
         ;; lazily during compilation against registered def-hardware-profile forms.
         (hardware-profile-name (%flag-value flags "--hardware-profile="))

         ;; Endeavor 137 — --ir-target-arch=<ID> (sm_90, dg2, ...); NIL if unset (defaults
         ;; applied per-backend by crisp.compiler:resolved-target-arch).
         (arch-value (%flag-value flags "--ir-target-arch="))
         (ir-target-arch-kw (when arch-value (intern (string-upcase arch-value) :keyword)))

         (targets (mapcar (lambda (f) (%parse-ir-target (subseq f (length "--ir-target="))))
                          (remove-if-not (lambda (f) (alexandria:starts-with-subseq "--ir-target=" f)) flags)))
         (hoist-targets (mapcar (lambda (f) (%parse-hoist-target (subseq f (length "--hoist="))))
                                (remove-if-not (lambda (f) (alexandria:starts-with-subseq "--hoist=" f)) flags)))
         ;; Auto-enable metadata if --hoist is specified
         (metadata-p (or (member "--metadata" flags :test #'string=)
                         (and hoist-targets t))))

    (when (and differentiate-p hoist-targets)
          (format *error-output* "ERROR: --differentiate and --hoist are incompatible and cannot be used together.~%")
          (uiop:quit 1))

    ;; Endeavor 126: --force-math-precision overrides all in-source precision intent.
    (when force-prec-value
      (format *error-output* "WARNING: --force-math-precision overrides all in-source precision choices; use for testing/validation only.~%"))

    ;; Endeavor 126: `fast` precision flushes denormals; a competing `preserve` request
    ;; is not honored under `fast` (denorm is not per-region on SPIR-V) — warn, don't silently flush.
    ;; (Flag-level check; a declaim-set fast + preserve is a later refinement.)
    (when (and (eq (or force-precision-mode math-precision-mode) :fast) (eq denormal-handling :preserve))
      (format *error-output* "WARNING: `fast` precision flushes denormals; the `preserve` request is not honored under `fast` -- use `ieee` if you need denormal preservation.~%"))

    ;; Initialize the compiler system.
    (crisp.compiler:initialize-compiler :log-level log-level
                                        :runtime-checks runtime-checks-p
                                        :logging-output (and logging-output-p t)
                                        :logging-size (when logging-size-value
                                                        (crisp.compiler::%193-parse-size logging-size-value))
                                        :differentiate differentiate-p
                                        :math-precision math-precision-mode
                                        :force-math-precision force-precision-mode
                                        :denormal-handling denormal-handling
                                        :hardware-profile hardware-profile-name)

    ;; Endeavor 137: set the target arch AFTER initialize-compiler (which doesn't clear it).
    (setf crisp.compiler::*ir-target-arch* ir-target-arch-kw)

    ;; Require at least one source file; support multiple files.
    (unless (>= (length source-files) 1)
      (format *error-output* "Usage: crisp-compile [flags] [lib1.bc ...] <file1.crisp> [file2.crisp ...]~%")
      (uiop:quit 1))

    ;; --- Hoisting Logic: each hoister needs its IR target ---
    (when (member :L0 hoist-targets)
      (setf targets (%reconcile-hoist-target targets "L0" "spv" :spirv)))
    (when (member :CUDA hoist-targets)
      (setf targets (%reconcile-hoist-target targets "CUDA" "ptx" :ptx)))

    ;; Endeavor 122 (FFI): linking a foreign .bc requires lowering to a real
    ;; device target (ptx or spv). The .bc is target-specific (triple, datalayout,
    ;; calling convention) and llvmir/generic output cannot bind it.
    (when (and bc-files
               (or (null targets)
                   (notevery (lambda (tg) (member tg '(:ptx :spirv))) targets)))
      (format *error-output* "ERROR: linking a foreign .bc requires --ir-target=ptx or --ir-target=spv (not llvmir/generic).~%")
      (uiop:quit 1))

    (values source-files nil debug-p single-pass-p targets metadata-p hoist-targets bc-files)))

(defvar *hoister-extra-args* nil
  "Endeavour 190: extra arguments for the hoister -- the --hoist-kernel=source request, the source
   files to embed and the flags to compile them with (see %hoist-kernel-source-args).")

(defparameter +api-unforwarded-flag-prefixes+
  '("--hoist" "--metadata" "--ir-target=" "--log-level=")
  "Flags a --hoist-kernel=source launcher does NOT pass to the compile API: they are about this
   invocation's outputs, and the API refuses them (src/api.lisp +api-rejected-flag-prefixes+).")

(defun %hoist-kernel-source-args (args)
  "Endeavour 190: the hoister arguments for `--hoist-kernel=source` -- one --kernel-source=<path> per
   .crisp source and one --kernel-flag=<flag> per flag the generated launcher must hand the compile
   API, so the kernel it compiles at run time is the one hoisted now."
  (append (list "--hoist-kernel=source")
          (loop for a in args
                when (and (plusp (length a)) (char/= (cl:char a 0) #\-)
                          (not (string-equal (pathname-type a) "bc")))
                  collect (format nil "--kernel-source=~a" (uiop:native-namestring (uiop:truename* a))))
          (loop for a in args
                when (and (plusp (length a)) (char= (cl:char a 0) #\-)
                          (notany (lambda (p) (alexandria:starts-with-subseq p a)) +api-unforwarded-flag-prefixes+))
                  collect (format nil "--kernel-flag=~a" a))))

(defun get-hoister-binary-path (hoist-id)
  "Returns path to crisp-hoist-{id}.exe on Windows or crisp-hoist-{id} on Unix, in the bin/ under
   crisp-install-root (beside the running crisp-compile; the current directory in a dev session)."
  (let* ((bin-name (format nil "crisp-hoist-~(~a~)" hoist-id))
         (target-path (merge-pathnames (format nil "bin/~a~a" bin-name (if (uiop:os-windows-p) ".exe" ""))
                                       (crisp.compiler::crisp-install-root))))
    (log:debug "get-hoister-binary-path ~a -> ~a" hoist-id target-path)
    (cond
     ((probe-file target-path) target-path)
     (t (format *error-output* "~&ERROR: Hoister binary not found: ~a~%" target-path)
        nil))))

(defun invoke-hoister (hoist-id metacrisp-file)
  "Invokes crisp-hoist-{id}.exe with the given .metacrisp file"
  (let ((hoister-bin (get-hoister-binary-path hoist-id)))
    (if hoister-bin
        (progn
         (log:info "Invoking hoister: ~a ~a"
                   (file-namestring hoister-bin)
                   (file-namestring metacrisp-file))
         ;; uiop:run-program with :ignore-error-status t returns exit code as first value
         (let ((exit-code (uiop:wait-process
                            (uiop:launch-program
                              (append (list (uiop:native-namestring hoister-bin))
                                      *hoister-extra-args*
                                      (list (uiop:native-namestring metacrisp-file)))
                              :output :interactive
                              :error-output :interactive))))
           (if (zerop exit-code)
               (log:info "Hoister completed successfully.")
               (progn
                (format *error-output* "~&ERROR: Hoister exited with code ~a~%" exit-code)
                (uiop:quit exit-code)))))
        (progn
         (format *error-output* "~&ERROR: Cannot invoke hoister '~a' - binary not found.~%" hoist-id)
         (format *error-output* "~&       Please build the hoister: sbcl --load build/build-hoist-~(~a~).lisp~%" hoist-id)
         (uiop:quit 1)))))




(defun %link-bitcode-file (module path)
  "Parse the bitcode file PATH and link it into MODULE so that linking a library changes the
   module only by the functions its kernels CALL:
     * every function the library defined gets internal linkage -- what clang's
       -mlink-builtin-bitcode does -- so opt -O3 inlines what is called (BUG 089: otherwise every
       libdevice function reached the PTX, and one never called made the module unloadable);
     * every function the link added that nothing uses is deleted at once (repeatedly: library
       functions call each other), so later passes -- %ptx-finalize-libdevice's 'uses libdevice'
       test, the nvvm-reflect-ftz flag -- see only what is used;
     * the module keeps its OWN data layout (Crisp's modules have none; libdevice's would change
       how -O3 optimizes the kernels).
   Kernels and Crisp's own functions are defined before the link and are never touched.
   Returns NIL, or a message saying what failed (callers decide: the CLI quits, the API reports)."
  (let ((ctx (crisp.llvm-bindings::llvm-get-module-context module))
        (layout (or (crisp.llvm-bindings::llvm-get-data-layout-str module) ""))
        (before (make-hash-table :test #'equal)))   ; name -> :definition | :declaration
    (labels ((msg-string (msg)
               (let ((p (cffi:mem-ref msg :pointer)))
                 (if (cffi:null-pointer-p p)
                     "<no message>"
                     (prog1 (cffi:foreign-string-to-lisp p)
                       (crisp.llvm-bindings::llvm-dispose-message p)))))
             (fname (fn) (or (crisp.llvm-bindings::llvm-get-value-name fn) ""))
             (definition-p (fn) (plusp (crisp.llvm-bindings::llvm-count-basic-blocks fn)))
             (functions ()
               (loop for fn = (crisp.llvm-bindings::llvm-get-first-function module)
                       then (crisp.llvm-bindings::llvm-get-next-function fn)
                     until (cffi:null-pointer-p fn) collect fn)))
      (dolist (fn (functions))
        (setf (gethash (fname fn) before) (if (definition-p fn) :definition :declaration)))
      (log:info "Linking bitcode: ~a (~d functions before)" path (hash-table-count before))
      (cffi:with-foreign-objects ((mbuf :pointer) (msg :pointer) (srcmod :pointer))
        (setf (cffi:mem-ref msg :pointer) (cffi:null-pointer))
        (unless (zerop (crisp.llvm-bindings::llvm-create-memory-buffer-with-contents-of-file path mbuf msg))
          (return-from %link-bitcode-file (format nil "cannot read bitcode ~a: ~a" path (msg-string msg))))
        ;; parse-ir consumes the memory buffer; link-modules2 consumes srcmod.
        (unless (zerop (crisp.llvm-bindings::llvm-parse-ir-in-context ctx (cffi:mem-ref mbuf :pointer) srcmod msg))
          (return-from %link-bitcode-file (format nil "cannot parse bitcode ~a: ~a" path (msg-string msg))))
        (unless (zerop (crisp.llvm-bindings::llvm-link-modules2 module (cffi:mem-ref srcmod :pointer)))
          (return-from %link-bitcode-file (format nil "cannot link bitcode ~a into the kernel module" path))))
      (crisp.llvm-bindings::llvm-set-data-layout module layout)
      ;; ADDED = what the library brought: functions new to the module, and definitions of what was
      ;; only declared before (__nv_expf, a def-foreign-function callee).
      (let ((added (remove-if-not (lambda (fn)
                                    (let ((was (gethash (fname fn) before)))
                                      (or (null was) (and (eq was :declaration) (definition-p fn)))))
                                  (functions)))
            (internal 0) (deleted 0))
        (dolist (fn added)
          (when (definition-p fn)
            (crisp.llvm-bindings::llvm-set-linkage fn 8)   ; LLVMInternalLinkage
            (incf internal)))
        (loop for unused = (remove-if-not (lambda (fn) (cffi:null-pointer-p (crisp.llvm-bindings::llvm-get-first-use fn)))
                                          added)
              while unused
              do (dolist (fn unused)
                   (crisp.llvm-bindings::llvm-delete-function fn)
                   (incf deleted))
                 (setf added (set-difference added unused :test #'cffi:pointer-eq)))
        (log:info "Linked bitcode ~a: ~d definition(s) made internal, ~d unused function(s) deleted, ~d kept; data layout kept as ~s"
                  path internal deleted (length added) layout))
      nil)))

(defun link-foreign-bitcode (module bc-files)
  "Endeavor 122 (FFI): link each .bc in BC-FILES into MODULE (%link-bitcode-file: its definitions
   become internal) so def-foreign-function calls and libdevice transcendentals resolve at compile
   time.  Quits with a clear error when a file is missing or cannot be read, parsed or linked."
  (dolist (bc bc-files)
    (let* ((true (uiop:truename* bc))
           (problem (if true
                        (%link-bitcode-file module (namestring true))
                        (format nil "cannot find bitcode ~a" bc))))
      (when problem
        (format *error-output* "ERROR: FFI ~a~%" problem)
        (uiop:quit 1)))))

(defun %output-base-name (filepath)
  "The name every output of FILEPATH is written under: its own name, or <name>_grad under --differentiate."
  (if crisp.compiler::*differentiate-p*
      (format nil "~a_grad" (pathname-name filepath))
      (pathname-name filepath)))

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

(defun %emit-target-output (target-backend module filepath debug-p)
  "Writes MODULE for TARGET-BACKEND next to FILEPATH -- .spv, .ptx or .ll -- and returns (KIND PATH);
   the generic backend prints the IR to stdout and returns NIL."
  (let ((base-name (%output-base-name filepath)))
    (case target-backend
      (:spirv
       (let ((out-path (make-pathname :name base-name :type "spv" :defaults filepath)))
         (crisp.compiler:compile-to-spirv module out-path :debug-p debug-p)
         (list :spv out-path)))
      (:ptx
       (let ((out-path (make-pathname :name base-name :type "ptx" :defaults filepath)))
         (crisp.compiler:compile-to-ptx module out-path
                                        :compute-capability (crisp.compiler::ptx-compute-capability-string)
                                        :debug-p debug-p)
         (list :ptx out-path)))
      (:llvmir
       (let ((out-path (make-pathname :name base-name :type "ll" :defaults filepath)))
         (let ((ir-ptr (crisp.llvm-bindings:llvm-print-module-to-string module)))
           (unwind-protect
               (with-open-file (stream out-path :direction :output :if-exists :supersede)
                 (write-string (cffi:foreign-string-to-lisp ir-ptr) stream))
             (crisp.llvm-bindings:llvm-dispose-message ir-ptr)))
         (list :llvmir out-path)))
      ;; Default/Generic: Print IR to stdout
      (t
       (let ((ir-ptr (crisp.llvm-bindings:llvm-print-module-to-string module)))
         (unwind-protect
             (format t "--- Generated LLVM IR (~a): ---~%~a~%" target-backend (cffi:foreign-string-to-lisp ir-ptr))
           (crisp.llvm-bindings:llvm-dispose-message ir-ptr)))
       nil))))

(defun %generate-file-metadata (filepath generated-outputs captured-forms)
  "Writes FILEPATH's .metacrisp (once, after every target's output exists) and returns the list of
   metacrisp files written -- the hoisters' inputs."
  (let* ((meta-path (make-pathname :name (%output-base-name filepath) :type "metacrisp" :defaults filepath))
         (meta-paths
          (crisp.compiler::generate-metadata-for-file filepath
                                                      meta-path
                                                      :output-targets (reverse generated-outputs)
                                                      :forms captured-forms)))
    (if (listp meta-paths) meta-paths (list meta-paths))))

(defun %run-hoisters (hoist-targets metacrisp-files)
  "Invokes each requested hoister on each metacrisp file that exists."
  (log:info "Starting hoisting phase.")
  (dolist (hoist-id hoist-targets)
    (dolist (metacrisp-file metacrisp-files)
      (when (probe-file metacrisp-file)
            (invoke-hoister hoist-id metacrisp-file))))
  (log:info "All hoisting finished."))

(defun compile-files (files output-file debug-p single-pass-p targets metadata-p hoist-targets &optional bc-files)
  "Compiles the given files as a single unit (in order), iterating over requested targets, then invokes hoisters.
When multiple files are given, forms are read from each file in order and compiled together as if they
had been one file.  The LAST file is the primary: its name determines output file names and the debug
compile-unit filepath."
  (declare (ignore output-file)) ; Handled per-target
  ;; The last file is the primary: determines output naming and debug context.
  (let* ((filename (car (last files)))
         (filepath (uiop:truename* filename))
         ;; For error messages, show all files (list them if more than one).
         (file-display (if (= (length files) 1)
                           filename
                           (format nil "[~{~a~^, ~}]" (mapcar #'file-namestring files))))
         ;; Default to :generic (stdout) if no targets specified
         (passes (if targets targets '(:generic))))

    (let ((generated-outputs nil)
          (captured-forms nil)
          (generated-metacrisp-files nil))
      (dolist (target-backend passes)
        (let ((crisp.compiler:*target-backend* target-backend)
              (crisp.compiler::*emit-metadata* metadata-p))
          (log:info "Starting pass for target: ~a" target-backend)

          (let* ((module (crisp.llvm-bindings:llvm-module-create (pathname-name filename)))
                 (builder (crisp.llvm-bindings:llvm-create-builder))
                 ;; Only create the DIBuilder if the debug flag is present.
                 (di-builder (when debug-p (crisp.llvm-bindings:llvm-create-di-builder module)))
                 (di-compile-unit (when debug-p (initialize-debug-context module di-builder filepath))))
            (unwind-protect
                (handler-case
                    (progn
                     (if single-pass-p
                         (%compile-files-single-pass files module builder di-builder di-compile-unit)
                         ;; MULTI-PASS (default): all forms of all files, in order, then compile-module --
                         ;; which, like the read, runs in :crisp-language.
                         (let* ((*package* (find-package :crisp-language))
                                (forms (%read-crisp-forms files))
                                (location-map (when debug-p (crisp.compiler:generate-location-map forms))))
                           (setf captured-forms forms)
                           (crisp.compiler:compile-module forms module builder di-builder di-compile-unit location-map)))

                     ;; Endeavor 122 (FFI): link any foreign .bc libraries into the
                     ;; freshly-built module (per target) before opt/output, so
                     ;; foreign calls resolve and can be optimized/inlined.
                     (link-foreign-bitcode module bc-files)

                     ;; Output Generation — keyed off the primary (last) file.
                     (let ((output (%emit-target-output target-backend module filepath debug-p)))
                       (when output (push output generated-outputs))))

                  ;; Error Handling — report all files involved.
                  (crisp.compiler:crisp-compiler-error (c)
                                                       (print-compiler-error c file-display)
                                                       (uiop:quit 1))
                  (end-of-file ()
                               (print-compiler-error (make-condition 'crisp.compiler:crisp-unexpected-eof-error) file-display)
                               (uiop:quit 1))
                  (error (c)
                    (print-compiler-error c file-display)
                    (uiop:quit 1)))

              ;; Cleanup resources
              (when debug-p
                    (crisp.llvm-bindings:llvm-di-builder-finalize di-builder)
                    (crisp.llvm-bindings:llvm-dispose-di-builder di-builder))
              (crisp.llvm-bindings:llvm-dispose-builder builder)
              (crisp.llvm-bindings:llvm-dispose-module module)))))

      ;; Metadata Generation (Once, after collecting all outputs)
      (when metadata-p
            (setf generated-metacrisp-files
              (%generate-file-metadata filepath generated-outputs captured-forms)))

      (log:info "All compilation passes finished.")

      ;; Invoke hoisters if specified
      (when hoist-targets
            (%run-hoisters hoist-targets generated-metacrisp-files)))))

(defun %expand-link-bitcode-flags (args)
  "ARGS with each --link-bitcode=PATH replaced by PATH: the flag is another spelling of a positional
   .bc library (the compile API's only spelling), so every rule about .bc arguments applies to both.
   Quits when PATH is empty or not a .bc file."
  (loop for a in args
        collect (if (alexandria:starts-with-subseq "--link-bitcode=" a)
                    (let ((path (subseq a (length "--link-bitcode="))))
                      (unless (and (plusp (length path)) (string-equal (pathname-type path) "bc"))
                        (format *error-output* "ERROR: ~a: expected a .bc file~%" a)
                        (uiop:quit 1))
                      (log:debug "--link-bitcode= -> ~a" path)
                      path)
                    a)))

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





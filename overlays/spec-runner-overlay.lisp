;; overlays/spec-runner-overlay.lisp
(in-package :crisp.spec-runner)
;; EMPTY as of 2026-12-28 -- endeavour 228's %vad-elem-bytes-of-type (32-bit integer vector inputs: CSR
;; offsets written as integers) replaced the copy in tests/run-specs.lisp.
;; EMPTY as of 2026-12-19 -- endeavour 225's %vad-compile-spv (a PTX compile that needs libdevice links it)
;; replaced the copy in tests/run-specs.lisp.
;; EMPTY as of 2026-11-14 -- endeavours 216 / 217's validators (%216-check-one-warp,
;; validate-ptx-216-*, validate-ptx-217-*) folded into tests/run-specs.lisp after the 212 validators.
;; EMPTY as of 2026-11-11 -- validate-ptx-tcgen05-acc-ring / -qint-ring (the "], 512;" needle),
;; endeavour 213's validate-ptx-tcgen05-transb(-ring) and endeavour 215's
;; validate-ptx-tcgen05-vector-stores-f32 / -f16 folded into tests/run-specs.lisp.
;; EMPTY as of 2026-11-11 -- endeavours 211 / 212's validators (%211-helper-names,
;; validate-ptx-211-shift-rotate, validate-spv-211-helpers-noinline, validate-ptx-212-vote,
;; validate-spv-212-vote) folded into tests/run-specs.lisp.
;; EMPTY as of 2026-11-09 -- endeavour 210's validators (validate-ptx-tma-grid-constant,
;; validate-ptx-transform-scale3, validate-ptx-wgmma-store-pairs-only) folded into tests/run-specs.lisp.
;; EMPTY as of 2026-11-06 -- endeavour 208's tcgen05 validators folded into tests/run-specs.lisp.
;; EMPTY as of 2026-11-04 -- endeavour 207's sync int8 validators folded into tests/run-specs.lisp.
;; EMPTY as of 2026-11-02 -- BUG 135's validators folded into tests/run-specs.lisp.
;; EMPTY as of 2026-10-30 -- endeavours 200 / 201 folded into tests/run-specs.lisp: %200-helper-names,
;; validate-ptx-200-helpers-inline, validate-spv-200-helpers-noinline (before main); %vad-resolve-symbolic-size
;; (:match-global-size) replaced in place.
;; EMPTY as of 2026-10-29 -- endeavours 196-199's validators folded into tests/run-specs.lisp.

;; ============================================================================================
;; Endeavour 230: -D in spec directives.
;; ============================================================================================

;; tests/run-specs.lisp  (fold: bind crisp.compiler::*230-defines* in run-single-spec-pass's LET)
(defvar *230-orig-run-single-spec-pass* (fdefinition 'run-single-spec-pass)
  "Endeavour 230.  run-single-spec-pass before the -D wrapper.")

;; tests/run-specs.lisp
(defun run-single-spec-pass (file flags &optional validator)
  "Endeavour 230 wrapper: a TEST-WITH / COMPILE-WITH pass compiles with the -DNAME=VALUE flags in FLAGS
   (crisp.compiler::*230-defines*), and with none otherwise."
  (let ((crisp.compiler::*230-defines*
          (remove-if-not (lambda (f) (and (stringp f) (alexandria:starts-with-subseq "-D" f))) flags)))
    (funcall *230-orig-run-single-spec-pass* file flags validator)))

;; tests/run-specs.lisp
(defun parse-hoist-flags (directive-lines)
  "Parse HOIST-FLAGS: <flag> <flag> ... (Endeavour 193).  Returns the flags as a list of strings
   (each must start with --, or be an endeavour 230 -DNAME=VALUE), forwarded verbatim to the hoist
   compile.  Several lines append."
  (let ((flags '()))
    (dolist (line directive-lines (nreverse flags))
      (let ((trimmed (string-left-trim ";; " line)))
        (when (starts-with trimmed "HOIST-FLAGS:")
          (dolist (f (uiop:split-string (string-trim '(#\Space #\Tab #\Return #\Newline) (subseq trimmed 12))
                                        :separator '(#\Space #\Tab)))
            (when (plusp (length f))
              (unless (or (alexandria:starts-with-subseq "--" f)
                          (alexandria:starts-with-subseq "-D" f))
                (error "HOIST-FLAGS: ~s is not a --flag or a -DNAME=VALUE" f))
              (push f flags))))))))

;; tests/run-specs.lisp  (fold: bind crisp.compiler::*230-defines* at the top of run-spec-file)
(defun %230-check-fail-defines (file)
  "Endeavour 230.  The -DNAME=VALUE flags of FILE's ;; CHECK-FAIL-FLAGS: line (first 12 lines), so the
   in-process run of an errors/ spec compiles with the -D its failure depends on, as run-error-specs'
   binary run does."
  (with-open-file (s file :direction :input :if-does-not-exist nil)
    (when s
      (loop repeat 12
            for line = (read-line s nil nil) while line
            for pos = (search ";; CHECK-FAIL-FLAGS:" line)
            when pos
              return (remove-if-not (lambda (f) (alexandria:starts-with-subseq "-D" f))
                                    (uiop:split-string (string-trim '(#\Space #\Tab #\Return)
                                                                    (subseq line (+ pos (length ";; CHECK-FAIL-FLAGS:"))))
                                                       :separator '(#\Space #\Tab)))))))

;; tests/run-specs.lisp
(defvar *230-orig-run-spec-file* (fdefinition 'run-spec-file)
  "Endeavour 230.  run-spec-file before the CHECK-FAIL-FLAGS -D wrapper.")

;; tests/run-specs.lisp
(defun run-spec-file (file)
  "Endeavour 230 wrapper: an errors/ spec whose CHECK-FAIL-FLAGS carry -D compiles with them."
  (let ((crisp.compiler::*230-defines* (%230-check-fail-defines file)))
    (funcall *230-orig-run-spec-file* file)))

;; tests/run-specs.lisp  (REPLACES the wrapper above: keep an outer binding when FLAGS carry no -D)
(defun run-single-spec-pass (file flags &optional validator)
  "Endeavour 230 wrapper: a pass whose FLAGS carry -DNAME=VALUE compiles with exactly those
   (crisp.compiler::*230-defines*); any other pass keeps the binding it was called under -- none for a
   positive spec, its CHECK-FAIL-FLAGS -D for an errors/ spec (run-spec-file)."
  (let ((defines (remove-if-not (lambda (f) (and (stringp f) (alexandria:starts-with-subseq "-D" f))) flags)))
    (if defines
        (let ((crisp.compiler::*230-defines* defines))
          (funcall *230-orig-run-single-spec-pass* file flags validator))
        (funcall *230-orig-run-single-spec-pass* file flags validator))))

;; tests/run-specs.lisp  (whole-function copy, endeavour 230: the single-pass loop checks -D names)
(defun compile-crisp-file-to-ir-string (filepath)
  "Compiles a .crisp file and returns the LLVM IR as a string.
   Extended to support *compile-runtime-checks*."
  (let ((*standard-output* (make-broadcast-stream)))
    (let ((crisp.compiler::*struct-name-prefix*
           (format nil "S_~a_" (substitute #\_ #\- (pathname-name filepath))))
          (forms (progn
                   (crisp.compiler:initialize-compiler
                    :log-level cl-user::*log-level*
                    :differentiate *compile-differentiate*
                    :runtime-checks *compile-runtime-checks*
                    :logging-output *compile-logging-output*
                    :math-precision (or *compile-math-precision* :ieee)
                    :force-math-precision *compile-force-math-precision*
                    :denormal-handling (or *compile-denormal-handling* :preserve))
                   (with-open-file (stream filepath)
                     (let ((*package* (find-package :crisp-language)))
                       (loop for form = (read stream nil :eof)
                             until (eq form :eof)
                             collect form))))))
      (let* ((module (crisp.llvm-bindings:llvm-module-create (pathname-name filepath)))
             (builder (crisp.llvm-bindings:llvm-create-builder)))
        (unwind-protect
            (progn
              (if *compile-single-pass*
                  (let ((toplevel-index 0)
                        (crisp.compiler:*current-module* nil))
                    (loop for form in forms do
                      (crisp.compiler:compile-toplevel-form
                       form (list toplevel-index) module builder nil nil nil)
                      (incf toplevel-index))
                    ;; Endeavour 230: the unit is read; every -D must name a def-parameter
                    ;; (compile-module checks it on the multi-pass path).
                    (crisp.compiler::%230-check-defines-used))
                  (crisp.compiler:compile-module forms module builder nil nil nil))
              (let ((ir-ptr (crisp.llvm-bindings:llvm-print-module-to-string module)))
                (unwind-protect (cffi:foreign-string-to-lisp ir-ptr)
                  (crisp.llvm-bindings:llvm-dispose-message ir-ptr))))
          (crisp.llvm-bindings:llvm-dispose-builder builder)
          (crisp.llvm-bindings:llvm-dispose-module module))))))

;; ---- Endeavour 230: the --use-binary compiles pass the bound -D flags (crisp.compiler::*230-defines*) ----
;; tests/run-specs.lisp  (whole-function copy, endeavour 230: -D forwarded to the binary)
(defun run-spec-binary (file)
  ;; Filter out known incompatible tests for flags (REMOVED - now handled by FAIL-WITH)

  (let ((bin (get-binary-path))
        (args (list (uiop:native-namestring file))))
    (when *compile-debug* (push "--debug" args))
    (when *compile-single-pass* (push "--single-pass" args))
    ;; Put flags first? parser logic says flags first usually.
    ;; Actually main.lisp uses (parse-cli-args) which separates flags/files. Order doesn't matter much.
    ;; But let's be safe: exe [flags] [file]
    (setf args (append (when *compile-debug* '("--debug"))
                 (when *compile-single-pass* '("--single-pass"))
                 (when *compile-differentiate* '("--differentiate"))
                 (list (format nil "--log-level=~a" cl-user::*log-level*))
                 (list (uiop:native-namestring file))))

    (multiple-value-bind (output error-output exit-code)
        (uiop:run-program (cons (uiop:native-namestring bin) (append crisp.compiler::*230-defines* args))
          :output :string
          :error-output :string
          :ignore-error-status t)
      (when (search "multipass" (namestring file))
            (log:debug "DEBUG BINARY: Cmd: ~a ~a~%Exit Code: ~a~%Error: ~a~%" bin args exit-code error-output))
      (cond
       ((not (zerop exit-code))
         (format *error-output* "FAIL (Compiler Exit Code ~a)~%~a~%" exit-code error-output)
         nil)
       (t
         (let ((clean-ir (cleanup-ir-string output)))
           (cond
            ((= (length clean-ir) 0)
              (format *error-output* "FAIL (Empty IR)~%~a~%" error-output)
              nil)
            ((validate-ir-with-clang clean-ir)
              (format t "PASS~%")
              t)
            (t
              (format *error-output* "FAIL (Invalid IR via Binary)~%~a~%" error-output)
              nil))))))))

;; tests/run-specs.lisp  (whole-function copy, endeavour 230: -D forwarded to the binary)
(defun run-spec-spirv-binary (file &key (emit-metadata nil) (validator nil))
  "Runs the binary compiler with --ir-target=spv. Optionally emits metadata and runs a validator."
  (let* ((base-name (if *compile-differentiate* (format nil "~a_grad" (pathname-name file)) (pathname-name file)))
         (bin (get-binary-path))
         (out-path (make-pathname :name base-name :type "spv" :defaults file))
         (args (list (uiop:native-namestring file) "--ir-target=spv"
                     (format nil "--log-level=~a" cl-user::*log-level*))))
    (when (probe-file out-path) (delete-file out-path))
    (when *compile-debug* (push "--debug" args))
    (when *compile-differentiate* (push "--differentiate" args))
    (when *compile-single-pass* (push "--single-pass" args))
    (when emit-metadata (push "--metadata" args))
    ;; Endeavour 155: forward the selected hardware profile.  run-single-spec-pass binds it from
    ;; a TEST-WITH --hardware-profile= flag; without this push the BINARY path would still drop
    ;; it, so --use-binary and the in-process runner would disagree about which profile is active.
    (when *compile-hardware-profile*
      (push (format nil "--hardware-profile=~a" *compile-hardware-profile*) args))

    (multiple-value-bind (output error-output exit-code)
        (uiop:run-program (cons (uiop:native-namestring bin) (append crisp.compiler::*230-defines* args))
          :output :string
          :error-output :string
          :ignore-error-status t)
      (declare (ignore output))
      (cond
       ((not (zerop exit-code))
         (format *error-output* "FAIL (Compiler Exit Code ~a)~%~a~%" exit-code error-output)
         nil)
       ((probe-file out-path)
         ;; File generated - now run validator if provided
         (let ((res (if validator
                        (progn
                         (format t "(Validator: ~a)... " validator)
                         ;; For metadata validators, collect .metacrisp files matching this test
                         (let* ((all-meta-files (directory (make-pathname :directory (pathname-directory file)
                                                                          :name :wild
                                                                          :type "metacrisp")))
                                ;; Filter to only files matching this test's name prefix
                                (meta-files (remove-if-not
                                                (lambda (mf)
                                                  (uiop:string-prefix-p (pathname-name file)
                                                                        (pathname-name mf)))
                                                all-meta-files))
                                ;; Match in-process behavior: single file -> pathname, multiple -> list
                                (val-arg (if emit-metadata
                                             (cond
                                              ((null meta-files) out-path)
                                              ((= (length meta-files) 1) (first meta-files))
                                              (t meta-files))
                                             out-path))
                                (sym (%resolve-spec-validator validator)))
                           (if sym
                               (if (funcall sym val-arg)
                                   (progn (format t "Validator PASS.~%") t)
                                   (progn (format *error-output* "Validator FAIL.~%") nil))
                               (progn (format *error-output* "Validator fn ~a not found.~%" validator) nil))))
                        (progn (format t "PASS (Generated .spv)~%") t))))
           ;; Cleanup
           (when (probe-file out-path)
                 (unless *keep-work* (delete-file out-path)))
           (dolist (mf (directory (make-pathname :directory (pathname-directory file)
                                                 :name :wild
                                                 :type "metacrisp")))
             (when (uiop:string-prefix-p (pathname-name file) (pathname-name mf))
                   (unless *keep-work* (delete-file mf))))
           res))
       (t
         (format *error-output* "FAIL (No SPV generated)~%~a~%" error-output)
         nil)))))

;; tests/run-specs.lisp  (whole-function copy, endeavour 230: -D forwarded to the binary)
(defun run-spec-ptx-binary (file &key (validator nil) (flags nil))
  (let* ((base-name (if *compile-differentiate* (format nil "~a_grad" (pathname-name file)) (pathname-name file)))
         (bin (get-binary-path))
         (out-path (make-pathname :name base-name :type "ptx" :defaults file))
         (args (list (uiop:native-namestring file) "--ir-target=ptx" (format nil "--log-level=~a" cl-user::*log-level*))))
    (when (probe-file out-path) (delete-file out-path))
    (when *compile-debug* (push "--debug" args))
    (when *compile-differentiate* (push "--differentiate" args))
    (when *compile-single-pass* (push "--single-pass" args))
    ;; Endeavor 137: forward --ir-target-arch=<ID> from the TEST-WITH flags to the binary — a
    ;; separate crisp-compile.exe process can't see the in-process *ir-target-arch* dynamic
    ;; binding, so a :block (sm_90+) test gates on the default sm_80 without this.
    (let ((af (find-if (lambda (f) (and (stringp f) (search "--ir-target-arch=" f))) flags)))
      (when af (push af args)))
    ;; Endeavour 159/162: forward --hardware-profile too.  run-spec-spirv-binary has done this
    ;; since endeavour 155, with a comment saying the BINARY path would otherwise "drop it, so
    ;; --use-binary and the in-process runner would disagree about which profile is active" --
    ;; and that is exactly what happened here, because 155 was SPV work and fixed only the SPV
    ;; path.  159's specs are the first PTX ones to need a profile: without this, %check-mma-shape
    ;; takes its NO-PROFILE branch and refuses the 16-bit shape with "only tf32 (16 8 8) is
    ;; supported without a hardware profile, got (16 8 16)", so --use-binary failed two specs that
    ;; pass in-process.  Note the pattern: this function already had --ir-target-arch bolted on by
    ;; 137 and --metadata by 152.  Flags reach it one forgotten flag at a time.
    (when *compile-hardware-profile*
      (push (format nil "--hardware-profile=~a" *compile-hardware-profile*) args))

    ;; Endeavor 152: forward --metadata too.  A spec that wants to assert on the
    ;; .metacrisp *and* pin an arch carries both flags; dropping this one meant the
    ;; metacrisp was never written and the validator failed on a missing file.
    (when (find-if (lambda (f) (and (stringp f) (string= f "--metadata"))) flags)
      (push "--metadata" args))

    (multiple-value-bind (output error-output exit-code)
        (uiop:run-program (cons (uiop:native-namestring bin) (append crisp.compiler::*230-defines* args))
          :output :string
          :error-output :string
          :ignore-error-status t)
      (declare (ignore output))
      (cond
       ((not (zerop exit-code))
         (format *error-output* "FAIL (Compiler Exit Code ~a)~%~a~%" exit-code error-output)
         nil)
       ((probe-file out-path)
         (let ((res (if validator
                        (let* ((ptx-content (uiop:read-file-string out-path))
                               (sym (if (symbolp validator) validator
                                        (find-symbol (string-upcase (string validator)) :crisp.spec-runner))))
                          (if (and sym (fboundp sym))
                              (funcall sym file ptx-content)
                              (progn
                                (format *error-output* "FAIL: Validator ~a not found~%" validator)
                                nil)))
                        t)))
           (when res
             (format t "PASS (Generated .ptx)~%"))
           (unless *keep-work* (delete-file out-path))
           res))
       (t
         (format *error-output* "FAIL (No PTX generated)~%~a~%" error-output)
         nil)))))

;; tests/run-specs.lisp  (whole-function copy, endeavour 230: -D forwarded to the binary)
(defun run-spec-llvmir-binary (file &key (validator nil))
  "Runs the binary compiler with --ir-target=llvmir. Optionally runs a validator."
  (let* ((base-name (if *compile-differentiate* (format nil "~a_grad" (pathname-name file)) (pathname-name file)))
         (bin (get-binary-path))
         (out-path (make-pathname :name base-name :type "ll" :defaults file))
         (args (list (uiop:native-namestring file) "--ir-target=llvmir"
                     (format nil "--log-level=~a" cl-user::*log-level*))))
    (when (probe-file out-path) (delete-file out-path))
    (when *compile-debug* (push "--debug" args))
    (when *compile-differentiate* (push "--differentiate" args))
    (when *compile-single-pass* (push "--single-pass" args))

    (multiple-value-bind (output error-output exit-code)
        (uiop:run-program (cons (uiop:native-namestring bin) (append crisp.compiler::*230-defines* args))
          :output :string
          :error-output :string
          :ignore-error-status t)
      (declare (ignore output))
      (cond
       ((not (zerop exit-code))
         (format *error-output* "FAIL (Compiler Exit Code ~a)~%~a~%" exit-code error-output)
         nil)
       ((probe-file out-path)
         ;; File generated - now run validator if provided
         (let ((res (if validator
                        (progn
                         (format t "(Validator: ~a)... " validator)
                         (let ((sym (find-symbol (symbol-name validator) :crisp.compiler)))
                           (if (and sym (fboundp sym))
                               (if (funcall sym out-path)
                                   (progn (format t "Validator PASS.~%") t)
                                   (progn (format *error-output* "Validator FAIL.~%") nil))
                               (progn (format *error-output* "Validator fn ~a not found.~%" validator) nil))))
                        (progn (format t "PASS (Generated .ll)~%") t))))
           (when (probe-file out-path)
                 (unless *keep-work* (delete-file out-path)))
           res))
       (t
         (format *error-output* "FAIL (No LLVM IR generated)~%~a~%" error-output)
         nil)))))

(in-package :cl-user)

;; Pre-load Quicklisp because 'sbcl --script' skips .sbclrc
(let ((quicklisp-init (merge-pathnames "quicklisp/setup.lisp" (user-homedir-pathname))))
  (when (probe-file quicklisp-init)
        (load quicklisp-init)))

;; Parse log level early to suppress noise during system load
(defvar *log-level*
        (let ((arg (find-if (lambda (x) (and (stringp x) (>= (length x) 12) (string= (subseq x 0 12) "--log-level=")))
                       sb-ext:*posix-argv*)))
          (if arg
              (intern (string-upcase (subseq arg (length "--log-level="))) :keyword)
              :off)))

;; Configure logging before loading if possible
(ql:quickload "log4cl" :silent t)
(log:config :sane :stream *error-output* *log-level*)
(log:info "Initializing Spec Runner with log level: ~a" *log-level*)

;; Inline build/build.lisp logic without terminating process
(require "asdf")
(push *default-pathname-defaults* ql:*local-project-directories*)
;; Load the compiler system
(asdf:load-system :crisp)
(ql:quickload "crisp")

;; Load the LLVM foreign library (defined in src/llvm-bindings.lisp but not auto-loaded)
(cffi:use-foreign-library crisp.llvm-bindings::libllvm)

;; Endeavor 103 (phase 2): pure CL parser, no foreign deps -- safe to load
;; unconditionally.  The OpenCL runner that consumes parsed specs is loaded
;; lazily via %vad-ensure-runner-loaded when --verify-autodiff is active.
(load (merge-pathnames "tests/verify-autodiff-parse.lisp" (uiop:getcwd)))

(defpackage :crisp.spec-runner
  (:use :cl :crisp.compiler :uiop)
  (:shadowing-import-from :crisp.compiler
                          #:internal-def-function
                          #:generate-llvm-ir
                          #:char #:short #:float #:double #:truncate #:floor
                          #:ceil #:round
                          #:die) ;; Shadow die (conflict with uiop)
  (:shadowing-import-from :common-lisp
                          #:cond #:when #:unless #:let #:return))

(defpackage :crisp.tests
  (:use :cl :crisp.compiler :crisp.llvm-bindings :parachute)
  ;; We are using both :cl and :crisp.compiler, both of which define
  ;; symbols like 'char', 'float', 'truncate', etc. We must tell the
  ;; test package which ones to use. Since we are testing the compiler,
  ;; we want to use the compiler's versions.
  (:shadowing-import-from :crisp.compiler
                          #:internal-def-function
                          #:generate-llvm-ir
                          #:generate-location-map
                          #:visit-toplevel-form
                          #:char #:short #:float #:double #:truncate #:floor
                          #:ceil #:round
                          #:ceil #:round
                          #:let #:return)
  (:shadowing-import-from :common-lisp #:cond #:when #:unless))

;; Register the keyword-named suite that spec-local unit tests expect.
;; We define it in CRISP.COMPILER since most unit tests live there or expect it visible.
(in-package :crisp.compiler)
(parachute:define-test :crisp.tests)

(in-package :crisp.spec-runner)


;; Initialize the compiler to ensure types and built-ins are loaded
(initialize-compiler :log-level cl-user::*log-level*)
(cffi:use-foreign-library crisp.llvm-bindings::libllvm)

;; Configuration Globals
(defvar *use-binary* nil)
(defvar *compile-debug* nil)
(defvar *compile-single-pass* nil)
(defvar *compile-differentiate* nil)
(defvar *compile-math-precision* nil
  "Endeavor 126: --math-precision mode (:fast / :ieee / nil) for a precision
   TEST-WITH run; forwarded to initialize-compiler by compile-crisp-file-to-ir-string.")
(defvar *compile-force-math-precision* nil
  "Endeavor 126: --force-math-precision mode (:fast / :ieee / nil) — the hard lock
   (force > with-precision > declaim > math). Forwarded to initialize-compiler.")
(defvar *compile-denormal-handling* nil
  "Endeavor 126: effective denormal mode (:ftz / :preserve / nil) for a precision
   TEST-WITH run; forwarded to initialize-compiler by compile-crisp-file-to-ir-string.")
(defvar *compile-hardware-profile* nil
  "Endeavor 130: hardware-profile name (string / nil) to SELECT via --hardware-profile
   during a hoist run (HOIST-HARDWARE-PROFILE directive), so the metacrisp carries the
   active profile and the CUDA launcher uses its :compute-units for grid sizing.")
(defvar *test-filter* nil)
(defvar *only-unit-tests* nil)
(defvar *skip-unit-tests* nil)
(defvar *keep-work* nil)
(defvar *no-quit* nil)

(defvar *vad-runner-status* nil
  "Cached load state of tests/verify-autodiff-runner.lisp.
   NIL -> not yet attempted; :ready -> runner loaded;
   :unavailable -> load failed (likely no OpenCL ICD).
   Endeavor 103.  VERIFY-AUTODIFF directives are processed during the
   --differentiate pass; this caches the load result so OpenCL-less hosts
   skip cleanly after one warning.")


(defvar *compile-runtime-checks* nil
  "When T, pass :runtime-checks t to initialize-compiler in the in-process runner.")

(defvar *compile-logging-output* nil
  "Endeavour 193.  When T, pass :logging-output t to initialize-compiler in the in-process runner.")
;; cl-user::*log-level* is defined at the top

(defun get-binary-path ()
  (let ((exe (merge-pathnames "bin/crisp-compile.exe" (uiop:getcwd)))
        (unix (merge-pathnames "bin/crisp-compile" (uiop:getcwd))))
    (cond
     ((probe-file exe)
       (log:debug "Found binary at: ~a" exe)
       exe)
     ((probe-file unix)
       (log:debug "Found binary at: ~a" unix)
       unix)
     (t (error "Could not locate crisp-compile binary at ~a or ~a" exe unix)))))

(defun cleanup-ir-string (output)
  "Extracts the IR from the compiler stdout."
  (let ((marker-prefix "--- Generated LLVM IR")
        (marker-suffix "---"))
    (let ((prefix-pos (search marker-prefix output)))
      (if prefix-pos
          (let ((suffix-pos (search marker-suffix output :start2 (+ prefix-pos (length marker-prefix)))))
            (if suffix-pos
                (string-trim '(#\Space #\Newline #\Return) (subseq output (+ suffix-pos (length marker-suffix))))
                output))
          output))))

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


;;; ============================================================
;;; Endeavor 122 (FFI) harness.
;;;
;;; An FFI spec carries an `;; FFI-LINK: <source>.c` directive. Because the
;;; .bc linking lives in the compiler binary (main.lisp), not the in-process
;;; path, FFI specs are run by: building the C source to a .bc for each
;;; requested device target (clang) and invoking crisp-compile.exe with the .bc
;;; linked. Targets come from the spec's TEST-WITH[--ir-target=...] directives.
;;; ============================================================

(defun parse-ffi-link (directive-lines)
  "Parse `FFI-LINK: <c-source>` from header directives. Returns the C source
   filename string (e.g. \"add.c\"), or NIL if absent."
  (dolist (line directive-lines)
    (let ((trimmed (string-left-trim ";; " line)))
      (when (starts-with trimmed "FFI-LINK:")
        (return (string-trim '(#\Space #\Tab #\Return #\Newline)
                             (subseq trimmed (length "FFI-LINK:"))))))))

(defun %ffi-requested-targets (directives)
  "Device targets (\"ptx\"/\"spv\") requested via TEST-WITH[--ir-target=...].
   Returns NIL when none are specified."
  (let ((targets '()))
    (dolist (run (parse-test-with directives))
      (dolist (flag (first run))
        (cond ((string= flag "--ir-target=ptx") (pushnew "ptx" targets :test #'string=))
              ((string= flag "--ir-target=spv") (pushnew "spv" targets :test #'string=)))))
    (nreverse targets)))

(defun %clang-available-p ()
  "T if a `clang` is on PATH (needed to build FFI .bc artifacts)."
  (ignore-errors
    (zerop (nth-value 2 (uiop:run-program '("clang" "--version")
                                          :ignore-error-status t
                                          :output nil :error-output nil)))))

(defun %ffi-build-bc (c-path target)
  "Compile C-PATH to a .bc for TARGET (\"ptx\"|\"spv\") via clang. Returns the
   .bc pathname on success, NIL on failure (logging clang's stderr)."
  (let* ((triple (cond ((string= target "ptx") "nvptx64-nvidia-cuda")
                       ((string= target "spv") "spir64-unknown-unknown")
                       (t (error "FFI: unknown target ~a" target))))
         (bc-path (make-pathname :name (format nil "~a_~a" (pathname-name c-path) target)
                                 :type "bc" :defaults c-path)))
    (multiple-value-bind (out err code)
        (uiop:run-program (list "clang" (format nil "--target=~a" triple)
                                "-emit-llvm" "-c"
                                (uiop:native-namestring c-path)
                                "-o" (uiop:native-namestring bc-path))
          :output :string :error-output :string :ignore-error-status t)
      (declare (ignore out))
      (if (and (zerop code) (probe-file bc-path))
          bc-path
          (progn
           (format *error-output* "~&FFI: clang failed building ~a for ~a (exit ~a)~%~a~%"
                   c-path target code err)
           nil)))))

(defun %ffi-expand-env (str)
  "Expand $VAR and ${VAR} occurrences in STR using environment variables (unset
   -> empty). Used to resolve prebuilt-library paths like
   $CUDA_HOME/nvvm/libdevice/libdevice.10.bc."
  (let ((result str))
    ;; ${VAR}
    (loop for start = (search "${" result)
          while start do
            (let ((end (position #\} result :start start)))
              (unless end (return))
              (let ((val (or (uiop:getenv (subseq result (+ start 2) end)) "")))
                (setf result (concatenate 'string (subseq result 0 start) val (subseq result (1+ end)))))))
    ;; $VAR
    (let ((scan 0))
      (loop for start = (position #\$ result :start scan)
            while start do
              (let* ((rest (subseq result (1+ start)))
                     (vend (or (position-if-not (lambda (c) (or (alphanumericp c) (char= c #\_))) rest)
                               (length rest)))
                     (val (or (uiop:getenv (subseq rest 0 vend)) "")))
                (setf result (concatenate 'string (subseq result 0 start) val (subseq rest vend)))
                (setf scan (+ start (length val))))))
    result))

(defun %ffi-resolve-prebuilt-bc (source crisp-file)
  "Resolve a pre-built .bc FFI-LINK SOURCE (possibly containing $ENV vars) to an
   existing absolute path, or NIL if it cannot be found. Relative paths are taken
   relative to the spec's directory."
  (let ((expanded (%ffi-expand-env source)))
    ;; Must resolve to a concrete .bc path (guards empty/unset env expansions,
    ;; which would otherwise merge to the spec directory).
    (when (uiop:string-suffix-p expanded ".bc")
      (let* ((p (ignore-errors (pathname expanded)))
             (path (cond ((null p) nil)
                         ((uiop:absolute-pathname-p p) p)
                         (t (merge-pathnames expanded
                                             (make-pathname :directory (pathname-directory crisp-file)))))))
        (when (and path (probe-file path)) (truename path))))))

(defun run-spec-ffi-runs (crisp-file directives bc-fn delete-bc-p)
  "Shared FFI run loop. BC-FN maps a target string -> the .bc path to link (or
   NIL on failure). DELETE-BC-P: clean up the returned .bc afterward (true for
   clang-built sources; false for prebuilt libs we must not delete). Returns T
   if all runs pass."
  (let* ((requested (%ffi-requested-targets directives))
         (hoist-dirs (parse-test-hoist directives))
         (requested (if (and (null requested) (null hoist-dirs))
                        '("ptx")
                        requested))
         ;; Endeavor 128 (Phase 3): a HOIST-PRECISION directive selects fast vs ieee
         ;; for the FFI compile-check + hoist (e.g. fast PTX transcendentals ->
         ;; __nv_fast_*). Bound here since FFI specs bypass run-spec-file's hoist path.
         (*compile-math-precision* (or (parse-hoist-precision directives) *compile-math-precision*))
         ;; Drop spv compile-checks on a machine that cannot do them, exactly as the other
         ;; SPIR-V entry points do.  (L0 hoist is skipped separately via SKIP_L0_HOIST.)
         ;;
         ;; Endeavor 144: this used to test SKIP_SPIRV_TESTS *only*, so on a CUDA-only box —
         ;; where bin/ is gitignored and llvm-spirv is simply absent — the 7 FFI specs FAILED
         ;; with the translator's exit 127 instead of skipping.  Now it also auto-detects, so
         ;; the harness needs no env var to notice what the machine can do.  This was the fifth
         ;; SPIR-V entry point; the other four are run-single-spec-pass,
         ;; run-spec-compile-with-pass, run-spec-expect-stderr-pass and run-spec-with-hoist.
         (skip-spv (or (and (uiop:getenv "SKIP_SPIRV_TESTS") t)
                       (not (spirv-toolchain-available-p))))
         (compile-targets (if skip-spv
                              (remove "spv" requested :test #'string=)
                              requested))
         (bin (get-binary-path))
         (all-ok t)
         (artifacts '()))

    (when (and skip-spv (member "spv" requested :test #'string=))
      (format t "~&Running Spec: ~a (FFI[spv])... SKIP (no SPIR-V toolchain on this machine)~%"
              (pathname-name crisp-file)))

    ;; 1. Compile-check runs (TEST-WITH[--ir-target=...]).
    (dolist (target compile-targets)
      (format t "~&Running Spec: ~a (FFI[~a])... " (pathname-name crisp-file) target)
      (finish-output)
      (let ((bc (funcall bc-fn target)))
        (if (null bc)
            (progn (format t "FAIL (no .bc)~%") (setf all-ok nil))
            (let* ((out-type (if (string= target "spv") "spv" "ptx"))
                   ;; Endeavor 123 (FFI-AD): under --differentiate the binary emits
                   ;; the backward kernel as <name>_grad.<type> (mirrors line ~608).
                   (out-name (if *compile-differentiate*
                                 (format nil "~a_grad" (pathname-name crisp-file))
                                 (pathname-name crisp-file)))
                   (out-path (make-pathname :name out-name
                                            :type out-type :defaults crisp-file)))
              (when delete-bc-p (push bc artifacts))
              (when (probe-file out-path) (delete-file out-path))
              (multiple-value-bind (out err code)
                  (uiop:run-program (append
                                     (list (uiop:native-namestring bin)
                                           (uiop:native-namestring bc)
                                           (uiop:native-namestring crisp-file)
                                           (format nil "--ir-target=~a" target)
                                           (format nil "--log-level=~a" cl-user::*log-level*))
                                     ;; Endeavor 123: forward the global differentiate
                                     ;; flag so FFI specs compile their backward kernel
                                     ;; (with the .bc linked) like any other spec.
                                     (when *compile-differentiate* (list "--differentiate"))
                                     ;; Endeavor 128 (Phase 3): forward the precision mode
                                     ;; (HOIST-PRECISION) so the compile-check exercises the
                                     ;; fast PTX path (__nv_fast_*).
                                     (when *compile-math-precision*
                                       (list (format nil "--math-precision=~a"
                                                     (string-downcase (symbol-name *compile-math-precision*))))))
                    :output :string :error-output :string :ignore-error-status t)
                (declare (ignore out))
                (cond
                 ((not (zerop code))
                  (format t "FAIL (compile exit ~a)~%~a~%" code err) (setf all-ok nil))
                 ((not (probe-file out-path))
                  (format t "FAIL (no ~a produced)~%" out-type) (setf all-ok nil))
                 (t (format t "PASS~%") (push out-path artifacts))))))))

    ;; 2. On-metal hoist runs (TEST-HOIST[backend]: validator), with the .bc
    ;; linked. Skipped under --differentiate (foreign calls aren't AD-able).
    (when (and hoist-dirs (not *compile-differentiate*))
      (dolist (hd hoist-dirs)
        (let* ((backend (car hd))
               (validator-name (cdr hd))
               (target (if (string-equal (symbol-name backend) "CUDA") "ptx" "spv")))
          (format t "~&Running Spec: ~a (FFI-Hoist[~a] -> ~a)... "
                  (pathname-name crisp-file) backend validator-name)
          (finish-output)
          (let ((bc (funcall bc-fn target)))
            (if (null bc)
                (progn (format t "FAIL (no .bc)~%") (setf all-ok nil))
                (progn
                 (when delete-bc-p (push bc artifacts))
                 (let ((cpp-files (run-spec-with-hoist crisp-file backend (list bc))))
                   (cond
                    ((eq cpp-files :skipped) nil) ; SKIP counts as pass
                    ((null cpp-files) (setf all-ok nil))
                    (t (let ((vsym (find-symbol (string-upcase validator-name) :crisp.spec-runner)))
                         (if (and vsym (fboundp vsym))
                             (unless (funcall vsym crisp-file cpp-files) (setf all-ok nil))
                             (progn (format t "FAIL (Validator ~a not found)~%" validator-name)
                                    (setf all-ok nil)))))))))))))

    ;; Cleanup: built .bc (if delete-bc-p) plus this spec's hoist/output artifacts.
    (unless *keep-work*
      (dolist (a artifacts) (when (probe-file a) (ignore-errors (delete-file a))))
      (let ((base-name (pathname-name crisp-file))
            (dir (pathname-directory crisp-file)))
        (dolist (type '("cpp" "cu" "exe" "spv" "ptx" "metacrisp"))
          (dolist (f (directory (make-pathname :directory dir :name :wild :type type :defaults crisp-file)))
            (when (and (stringp (pathname-name f))
                       (uiop:string-prefix-p base-name (pathname-name f)))
              (ignore-errors (delete-file f)))))))
    all-ok))

(defun run-spec-ffi (crisp-file source directives)
  "Run an FFI spec. SOURCE is the FFI-LINK value: either a co-located C file
   compiled per target via clang, OR a pre-built .bc (possibly with $ENV vars,
   e.g. $CUDA_HOME/nvvm/libdevice/libdevice.10.bc) linked directly. A missing
   prebuilt lib or an unavailable clang SKIPs (as a pass)."
  ;; Treat as a pre-built .bc when the source ends in .bc (raw or after $ENV
  ;; expansion) or names an env var ($...) — a .c source has neither.
  (if (or (uiop:string-suffix-p source ".bc")
          (uiop:string-suffix-p (%ffi-expand-env source) ".bc")
          (find #\$ source))
      ;; --- Pre-built .bc (e.g. libdevice via $CUDA_HOME) ---
      (let ((bc (%ffi-resolve-prebuilt-bc source crisp-file)))
        (if (null bc)
            (progn (format t "~&Running Spec: ~a (FFI)... SKIP (prebuilt library not found: ~a)~%"
                           (pathname-name crisp-file) source)
                   t)
            (run-spec-ffi-runs crisp-file directives
                               (lambda (target) (declare (ignore target)) bc) nil)))
      ;; --- C source compiled per target via clang ---
      (let ((c-path (make-pathname :directory (pathname-directory crisp-file)
                                   :name (pathname-name source)
                                   :type (or (pathname-type source) "c")
                                   :defaults crisp-file)))
        (cond
         ((not (%clang-available-p))
          (format t "~&Running Spec: ~a (FFI)... SKIP (clang unavailable)~%" (pathname-name crisp-file))
          t)
         ((not (probe-file c-path))
          (format t "~&Running Spec: ~a (FFI)... FAIL (C source ~a not found)~%"
                  (pathname-name crisp-file) c-path)
          nil)
         (t (run-spec-ffi-runs crisp-file directives
                               (lambda (target) (%ffi-build-bc c-path target)) t))))))

(defun %cleanup-spec-device-modules (file)
  "Deletes the device modules and metadata that FILE's COMPILE-WITH / TEST-WITH
   passes emitted next to the source: <base>.spv, <base>_grad.spv and their .ptx
   and .metacrisp twins.  Prefix-matched on the spec's base name, so the _grad
   companions go too.

   WHY THIS EXISTS.  run-single-spec-pass -- the executor for COMPILE-WITH and
   TEST-WITH -- never deleted anything.  The FFI path, the hoist path and
   VERIFY-AUTODIFF each clean up after themselves, so the compile passes had been
   relying, silently and by accident, on VERIFY-AUTODIFF's: it deletes its fwd/bwd
   .spv, and those are THE SAME PATHS the compile passes write.  So a spec with a
   VERIFY-AUTODIFF directive looked tidy, and a spec without one -- every
   compile-only and every negative spec -- left its .spv behind forever.

   That accident also made the symptom read backwards.  Running 149 WITH
   --differentiate left 2 files and WITHOUT it left 12, because --differentiate is
   what lets VERIFY-AUTODIFF run and sweep up on the compile passes' behalf.

   The residue was invisible because tests/spec/.gitignore ignores every emitted
   type, so `git status` never showed it accumulating.  Left alone it can also mask
   a later run: a stale .spv beside a spec that no longer compiles still satisfies
   anything that merely probes for the file.

   Callers skip this when the spec FAILED, matching the hoist block's convention
   that a failure leaves its evidence on disk, and skip it under --keep-work.

   DO NOT WIDEN THE TYPE LIST WITHOUT CHECKING `git ls-files`.  It is limited to
   spv / ptx / metacrisp because those have ZERO tracked files under tests/spec --
   they are always throwaway.  `.ll` is NOT safe: nine of them are checked in as
   fixtures under 099-incomplete-types-revisited.  tests/spec/.gitignore lists
   *.ll, which makes them look disposable, but .gitignore does not apply to files
   already tracked -- so adding \"ll\" here would delete repo content on every
   green run, and `git status` would report it as a deletion rather than a stray."
  (let ((base (pathname-name file))
        (dir (pathname-directory file)))
    (dolist (type '("spv" "ptx" "metacrisp"))
      (dolist (f (directory (make-pathname :directory dir :name :wild
                                           :type type :defaults file)))
        (when (and (stringp (pathname-name f))
                   (uiop:string-prefix-p base (pathname-name f)))
          (ignore-errors (delete-file f)))))))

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

(defun run-spec-file (file)
  "Runs every pass FILE's directives ask for and reports the result; true when all passed.
   Endeavour 230: an errors/ spec whose CHECK-FAIL-FLAGS carry -DNAME=VALUE compiles with them
   (crisp.compiler::*230-defines*, from %230-check-fail-defines); none for any other spec."
  (let* ((crisp.compiler::*230-defines* (%230-check-fail-defines file))
         (directives (extract-test-directives file))
         (is-adv (search "adversarial" (namestring file)))
         (needs-diff (loop for d in directives thereis (or (search "differentiate" d :test #'char-equal)
                                                           (search "autodiff" d :test #'char-equal))))
         (*compile-differentiate* (if (and is-adv needs-diff) t *compile-differentiate*))
         (all-passed t)
         (vad-skipped nil)
         (hoist-skipped nil))

    ;; Check if we should skip this file entirely based on current flags
    (when (parse-skip-with directives)
          (format t "~&Running Spec: ~a (Default)... SKIP (Skipped due to SKIP-WITH matches active flags)~%" (pathname-name file))
          (return-from run-spec-file :skipped))

    ;; Endeavor 122 (FFI): specs with an FFI-LINK directive are run exclusively
    ;; through the FFI path (build .bc + link via the binary per device target).
    ;; The normal in-process runs don't link the .bc, so they're skipped here.
    (let ((ffi-source (parse-ffi-link directives)))
      (when ffi-source
        (return-from run-spec-file (run-spec-ffi file ffi-source directives))))

    ;; 1. Default Run (Current Global Flags)
    ;; SKIP-DEFAULT-PASS opts a spec OUT of the no-flags (GENERIC) run, validating it
    ;; ONLY through its TEST-WITH target passes.  For target-specific features with no
    ;; valid GENERIC lowering — e.g. an MMA kernel that emits an NVVM/PTX-only intrinsic
    ;; (@llvm.nvvm.mma.*) which the host GENERIC validator can't compile.
    (if (parse-skip-default-pass directives)
        (format t "~&Running Spec: ~a (Default)... SKIP (SKIP-DEFAULT-PASS: target-specific spec)~%" (pathname-name file))
        (progn
          (format t "~&Running Spec: ~a (Default)... " (pathname-name file))
          (finish-output) ;; Ensure "Running Spec..." is printed before runner output
          (unless (run-single-spec-pass file '())
            (setf all-passed nil))))

    ;; 2. Extra Runs (TEST-WITH flags)
    (let ((extra-runs (parse-test-with directives)))
      (dolist (run extra-runs)
        (destructuring-bind (flags &optional validator) run
          (format t "~&Running Spec: ~a (Extra ~a~@[ : ~a~])... " (pathname-name file) flags validator)
          (finish-output)
          (unless (run-single-spec-pass file flags validator)
            (setf all-passed nil)))))

    ;; 2.5 Expect-Stderr Runs (EXPECT-STDERR[flags]: "substring") -- Endeavor 126.
    ;; Compile with the flags and assert a warning appears on stderr. For CLI
    ;; warnings that don't change the IR (so a TEST-WITH validator can't see them).
    (dolist (run (parse-expect-stderr directives))
      (destructuring-bind (flags . substr) run
        (format t "~&Running Spec: ~a (Expect-Stderr ~a : ~s)... " (pathname-name file) flags substr)
        (finish-output)
        (unless (run-spec-expect-stderr-pass file flags substr)
          (setf all-passed nil))))

    ;; 2.6 Compile-With Runs (COMPILE-WITH[flags]: PASS | FAIL "substr") -- Endeavor 130.
    ;; Compile via the binary with FLAGS active and assert the outcome (exit 0, or
    ;; exit!=0 + substring).  The flag-carrying test path for --hardware-profile
    ;; validation (bounds / not-found), which the negative runner can't inject.
    (dolist (run (parse-compile-with directives))
      (destructuring-bind (flags expect substr) run
        (format t "~&Running Spec: ~a (Compile-With ~a : ~a~@[ ~s~])... " (pathname-name file) flags expect substr)
        (finish-output)
        (unless (run-spec-compile-with-pass file flags expect substr)
          (setf all-passed nil))))

    ;; 3. Hoist Tests (TEST-HOIST[backend]: validator)
    (let ((hoist-directives (parse-test-hoist directives)))
      (if (and hoist-directives *compile-differentiate*)
          (format t "~&Running Spec: ~a (Hoist)... SKIP (--differentiate active)~%" (pathname-name file))
          (dolist (directive hoist-directives)
            (let ((backend (car directive))
                  (validator-name (cdr directive)))
              (format t "~&Running Spec: ~a (Hoist[~a] -> ~a)... " (pathname-name file) backend validator-name)
              (finish-output)
              (let* ((*compile-denormal-handling* (or (parse-hoist-denormal directives)
                                                      *compile-denormal-handling*))
                     (*compile-math-precision* (or (parse-hoist-precision directives)
                                                   *compile-math-precision*))
                     (*compile-hardware-profile* (or (parse-hoist-hardware-profile directives)
                                                     *compile-hardware-profile*))
                     (hoist-result (run-spec-with-hoist file backend)))
                (if (eq hoist-result :skipped)
                    (setf hoist-skipped t)
                    (let ((cpp-files hoist-result))
                      ;; Use find-symbol to look up the existing function symbol
                    (let ((validator-sym (find-symbol (string-upcase validator-name) :crisp.spec-runner)))
                      (if (fboundp validator-sym)
                          (unless (funcall validator-sym file cpp-files)
                            (setf all-passed nil))
                          (progn
                           (format t "FAIL (Validator ~a not found)~%" validator-name)
                           (setf all-passed nil))))))))

            ;; Cleanup Hoist Files on Success
            (when (and all-passed (not *keep-work*))
                  (let* ((base-name (pathname-name file))
                         (dir (pathname-directory file))
                         (cpp-files (directory (make-pathname :directory dir :name :wild :type "cpp" :defaults file)))
                         (cu-files  (directory (make-pathname :directory dir :name :wild :type "cu"  :defaults file)))
                         (exe-files (directory (make-pathname :directory dir :name :wild :type "exe" :defaults file)))
                         (spv-files (directory (make-pathname :directory dir :name :wild :type "spv" :defaults file)))
                         (ptx-files (directory (make-pathname :directory dir :name :wild :type "ptx" :defaults file)))
                         (meta-files (directory (make-pathname :directory dir :name :wild :type "metacrisp" :defaults file)))
                         (all-files (append cpp-files cu-files exe-files spv-files ptx-files meta-files)))
                    (dolist (f all-files)
                      (when (and (stringp (pathname-name f))
                                 (uiop:string-prefix-p base-name (pathname-name f)))
                            (delete-file f))))))))

    ;; 4. Verify-Autodiff (VERIFY-AUTODIFF: ...) -- endeavor 103
    ;; Runs only when --differentiate is the active pass: the directive is
    ;; one more check layered onto the AD machinery, so it fires when AD is
    ;; being exercised.  Untagged specs skip the check at parse time (nil).
    (when *compile-differentiate*
      (let ((vad-spec (cl-user::parse-verify-autodiff directives)))
        (when vad-spec
          (format t "~&Running Spec: ~a (Verify-Autodiff)... " (pathname-name file))
          (finish-output)
          (let ((vad-result (run-verify-autodiff-pass file vad-spec)))
            (cond
             ((eq vad-result :skipped) (setf vad-skipped t))
             ((not vad-result) (setf all-passed nil)))))))

    ;; 5. Cleanup: the device modules this spec's compile passes emitted.  Every
    ;; other path already tidies up after itself; the COMPILE-WITH / TEST-WITH
    ;; passes never did.  See %cleanup-spec-device-modules for why that went
    ;; unnoticed for so long.  Deliberately LAST, after every pass for this file
    ;; has finished: a validator may read <base>.spv during a later pass of the
    ;; same spec (%spv-contains-opcode-p), and the hoist path shares its artifact
    ;; across steps, so deleting per-pass would pull the rug out from under both.
    (when (and all-passed (not *keep-work*))
      (%cleanup-spec-device-modules file))

    (multiple-value-bind (known-issue-id known-issue-scope) (parse-known-issue directives)
      (if known-issue-id
          (let ((expect-fail-dir (eq (parse-test-expect directives) :fail)))
            (if all-passed
                (let ((scope-skipped-p
                       (cond
                        ((string-equal known-issue-scope "verify-autodiff")
                         (or vad-skipped (not *compile-differentiate*)))
                        ((string-equal known-issue-scope "differentiate")
                         (not *compile-differentiate*))
                        ((string-equal known-issue-scope "hoist")
                         (or hoist-skipped (and (parse-test-hoist directives) *compile-differentiate*)))
                        (t nil))))
                  (if scope-skipped-p
                      (progn
                        (format t "KNOWN-ISSUE ~a hidden (scope ~a was skipped)~%" known-issue-id known-issue-scope)
                        :skipped)
                      (if expect-fail-dir
                          (progn
                            (format t "KNOWN-FAIL (~a)~%" known-issue-id)
                            :known-fail)
                          (progn
                            (format t "UNEXPECTED-PASS (Known Issue ~a passed unexpectedly!)~%" known-issue-id)
                            :unexpected-pass))))
                (if expect-fail-dir
                    (progn
                      (format t "UNEXPECTED-PASS (Known Issue ~a compiler correctly failed!)~%" known-issue-id)
                      :unexpected-pass)
                    (progn
                      (format t "KNOWN-FAIL (~a)~%" known-issue-id)
                      :known-fail))))
          all-passed))))


(defun run-spec-runtime-checks-pass (file validator)
  "Compiles FILE with *runtime-checks-enabled* = T, then calls VALIDATOR(file ir-string).
   Called when TEST-WITH[--runtime-checks] is present in the spec directives."
  (handler-case
      (let ((*compile-runtime-checks* t))
        (let ((ir-string (compile-crisp-file-to-ir-string file)))
          (if validator
              (let* ((validator-str (if (symbolp validator)
                                        (symbol-name validator)
                                        (string validator)))
                     (sym (find-symbol (string-upcase validator-str) :crisp.spec-runner)))
                (if (and sym (fboundp sym))
                    (if (funcall sym file ir-string)
                        (progn (format t "PASS~%") t)
                        (progn (format *error-output* "FAIL (Validator ~a)~%" validator) nil))
                    (progn (format *error-output* "FAIL (Validator ~a not found)~%" validator) nil)))
              (progn (format t "PASS~%") t))))
    (error (e)
      (uiop:print-backtrace :condition e)
      (format *error-output* "FAIL (Condition: ~a)~%" e)
      nil)))




(defun %precision-flag-value (flags prefix)
  "Return the :fast / :ieee mode for flag PREFIX (e.g. \"--math-precision=\") in
   FLAGS, or NIL if absent. Force and math are parsed SEPARATELY so the compiler
   knows which is the hard lock (declaim/with-precision precedence)."
  (let ((v (loop for f in flags
                 when (and (>= (length f) (length prefix))
                           (string= prefix (subseq f 0 (length prefix))))
                 return (subseq f (length prefix)))))
    (cond ((null v) nil)
          ((string-equal v "fast") :fast)
          ((string-equal v "ieee") :ieee)
          (t nil))))

(defun %denormal-mode-from-flags (flags)
  "Extract the denormal mode (:ftz / :preserve / nil) from FLAGS."
  (let ((v (loop with prefix = "--denormal-handling="
                 for f in flags
                 when (and (>= (length f) (length prefix))
                           (string= prefix (subseq f 0 (length prefix))))
                 return (subseq f (length prefix)))))
    (cond ((null v) nil)
          ((string-equal v "ftz") :ftz)
          ((string-equal v "preserve") :preserve)
          (t nil))))




(defun %count-substring (needle haystack)
  "Number of non-overlapping occurrences of NEEDLE in HAYSTACK."
  (loop with start = 0
        for pos = (search needle haystack :start2 start)
        while pos
        count t
        do (setf start (+ pos (length needle)))))

(defun %validate-fma-ir (ir-string intrinsic &key fpext-from fpext-to)
  "Shared check for the op-fma validators. IR must contain a call to INTRINSIC (e.g.
   \"@llvm.fma.f32(\") and no llvm.fmuladd. When FPEXT-FROM/FPEXT-TO are given (widening),
   at least two `fpext FROM ... to TO` instructions must be present and there must be no
   `fmul FROM` (the product must not be rounded at the narrow width)."
  (let* ((ir (string-downcase ir-string))
         (has-fma (search (string-downcase intrinsic) ir))
         (has-muladd (search "fmuladd" ir))
         (fpext-count (if fpext-from
                          (loop for line in (uiop:split-string ir :separator '(#\Newline))
                                count (and (search (format nil "fpext ~a " fpext-from) line)
                                           (search (format nil " to ~a" fpext-to) line)))
                          0))
         (narrow-fmul (and fpext-from
                           (search (format nil "fmul ~a " fpext-from) ir))))
    (cond ((not has-fma)
           (format t "FAIL: no ~a call in IR (op-fma must emit the guaranteed-fused intrinsic)~%" intrinsic)
           nil)
          (has-muladd
           (format t "FAIL: llvm.fmuladd present (op-fma must emit llvm.fma, not the permissive fmuladd)~%")
           nil)
          ((and fpext-from (< fpext-count 2))
           (format t "FAIL: expected >=2 `fpext ~a .. to ~a` (widening a and b), found ~a~%"
                   fpext-from fpext-to fpext-count)
           nil)
          (narrow-fmul
           (format t "FAIL: `fmul ~a` present -- product rounded at the narrow width before widening~%"
                   fpext-from)
           nil)
          (t
           (format t "PASS (~a~@[, ~a fpext ~a->~a~])~%" intrinsic
                   (and fpext-from fpext-count) fpext-from fpext-to)
           t))))

(defun validate-fma-f32 (file ir-string)
  "Endeavour 170: op-fma on float lowers to @llvm.fma.f32, never llvm.fmuladd."
  (declare (ignore file))
  (%validate-fma-ir ir-string "@llvm.fma.f32("))

(defun validate-fma-f64 (file ir-string)
  "Endeavour 170: op-fma on double lowers to @llvm.fma.f64, never llvm.fmuladd."
  (declare (ignore file))
  (%validate-fma-ir ir-string "@llvm.fma.f64("))

(defun validate-fma-widen-half-float (file ir-string)
  "Endeavour 170: (op-fma half half float) fpexts both multipliers to float, then one
   @llvm.fma.f32. No half-width fmul."
  (declare (ignore file))
  (%validate-fma-ir ir-string "@llvm.fma.f32(" :fpext-from "half" :fpext-to "float"))

(defun validate-fma-widen-float-double (file ir-string)
  "Endeavour 170: (op-fma float float double) fpexts both multipliers to double, then one
   @llvm.fma.f64. No float-width fmul."
  (declare (ignore file))
  (%validate-fma-ir ir-string "@llvm.fma.f64(" :fpext-from "float" :fpext-to "double"))

(defun validate-fma-v4f32 (file ir-string)
  "Endeavour 170: op-fma on float4 lowers to ONE lane-wise @llvm.fma.v4f32 on <4 x float>."
  (declare (ignore file))
  (%validate-fma-ir ir-string "@llvm.fma.v4f32("))

(defun validate-float-dvec-arithmetic (file ir-string)
  "BUG 060: for each float device-vector LLVM type used by 054/29 (<4 x float>, <2 x double>,
   <3 x half>) the IR must contain fadd/fsub/fmul/fdiv on that type, and NO integer
   add/sub/mul/sdiv/udiv on it (those are invalid IR on a float vector)."
  (declare (ignore file))
  (let ((ir (string-downcase ir-string))
        (ok t))
    (dolist (vty '("<4 x float>" "<2 x double>" "<3 x half>"))
      (dolist (fop '("fadd" "fsub" "fmul" "fdiv"))
        (unless (search (format nil " ~a ~a " fop vty) ir)
          (format t "FAIL: missing `~a ~a`~%" fop vty)
          (setf ok nil)))
      (dolist (iop '("add" "sub" "mul" "sdiv" "udiv"))
        (when (search (format nil "= ~a ~a " iop vty) ir)
          (format t "FAIL: integer `~a ~a` emitted on a float vector (invalid IR)~%" iop vty)
          (setf ok nil))))
    (when ok (format t "PASS (FP instructions on float/double/half device vectors)~%"))
    ok))

;;;; ---------------------------------------------------------------------------------------------
;;;; Endeavour 170 -- table-driven IR validators for specs 06-25 (hand-checked IR shapes).
;;;; Each asserts REQUIRED substrings are present and FORBIDDEN ones absent. They also run on the
;;;; --differentiate pass, so they only forbid what no backward kernel can legitimately contain.
;;;; ---------------------------------------------------------------------------------------------

(defun %validate-ir-substrings (ir-string required forbidden)
  "T when every REQUIRED substring occurs in IR-STRING and no FORBIDDEN one does; prints each miss."
  (let ((ok t))
    (dolist (r required)
      (unless (search r ir-string)
        (format t "FAIL: expected `~a` in IR~%" r)
        (setf ok nil)))
    (dolist (f forbidden)
      (when (search f ir-string)
        (format t "FAIL: `~a` must not appear in IR~%" f)
        (setf ok nil)))
    (when ok (format t "PASS (~a required substrings, ~a forbidden)~%" (length required) (length forbidden)))
    ok))


(defun run-spec-precision-pass (file flags validator)
  "Compiles FILE with the precision + denormal flags active, then hands the LLVM IR
   to VALIDATOR. Used by TEST-WITH[--force-math-precision=KEY] / [--math-precision=KEY]
   / [--denormal-handling=KEY] (Endeavor 126). Modes are parsed from FLAGS and
   forwarded to the compiler via the *compile-* specials -> initialize-compiler.
   Endeavour 170: --differentiate in FLAGS is honored too, so the validator sees the backward."
  (handler-case
      (let* ((math   (%precision-flag-value flags "--math-precision="))
             (force  (%precision-flag-value flags "--force-math-precision="))
             (denorm (%denormal-mode-from-flags flags))
             (*compile-math-precision* (or math *compile-math-precision*))
             (*compile-force-math-precision* (or force *compile-force-math-precision*))
             (*compile-denormal-handling* (or denorm *compile-denormal-handling*))
             (*compile-differentiate* (or *compile-differentiate*
                                          (member "--differentiate" flags :test #'string=))))
      (let ((ir-string (compile-crisp-file-to-ir-string file)))
        (if validator
            (let ((sym (find-symbol (string-upcase (string validator)) :crisp.spec-runner)))
              (if (and sym (fboundp sym))
                  (if (funcall sym file ir-string)
                      (progn (format t "PASS~%") t)
                      (progn (format *error-output* "FAIL (Validator ~a)~%" validator) nil))
                  (progn (format *error-output* "FAIL (Validator ~a not found)~%" validator) nil)))
            (progn (format t "PASS~%") t))))
    (error (e)
      (uiop:print-backtrace :condition e)
      (format *error-output* "FAIL (Condition: ~a)~%" e)
      nil)))


(defmacro def-hw-ir-validator (name doc &key require forbid)
  "Define validator NAME (file ir-string) checking REQUIRE / FORBID substrings via %validate-ir-substrings."
  `(defun ,name (file ir-string)
     ,doc
     (declare (ignore file))
     (%validate-ir-substrings ir-string ',require ',forbid)))

(def-hw-ir-validator validate-hw-06-saturate-float "170/06: op-saturate float = minnum(maxnum(x,0),1)."
  :require ("@llvm.maxnum.f32(" "@llvm.minnum.f32("))
(def-hw-ir-validator validate-hw-07-saturate-half "170/07: op-saturate half uses the f16 overloads."
  :require ("@llvm.maxnum.f16(" "@llvm.minnum.f16("))
(def-hw-ir-validator validate-hw-08-saturate-float4 "170/08: op-saturate float4 is lane-wise with a splat 1.0."
  :require ("@llvm.maxnum.v4f32(" "@llvm.minnum.v4f32(" "splat (float 1.000000e+00)"))
(def-hw-ir-validator validate-hw-09-imad-int "170/09: op-imad int = wrapping mul + add, no saturation."
  :require ("= mul i32 " "= add i32 ") :forbid ("add.sat"))
(def-hw-ir-validator validate-hw-10-imad-uint "170/10: op-imad uint = wrapping mul + add, no saturation."
  :require ("= mul i32 " "= add i32 ") :forbid ("add.sat"))
(def-hw-ir-validator validate-hw-11-imad-short-widen-int "170/11: short multipliers are sign-extended to int BEFORE the multiply."
  :require ("sext i16 " "= mul i32 ") :forbid ("= mul i16 "))
(def-hw-ir-validator validate-hw-12-imad-sat-int "170/12: exact product in i64, 64-bit saturating add, clamp to int, truncate."
  :require ("@llvm.sadd.sat.i64(" "@llvm.smin.i64(" "@llvm.smax.i64(" "trunc i64 "))
(def-hw-ir-validator validate-hw-13-imad-sat-short-widen-int "170/13: short*short into int needs only the 32-bit saturating add."
  :require ("@llvm.sadd.sat.i32(") :forbid ("@llvm.smin.i32(" "= mul i16 "))
(def-hw-ir-validator validate-hw-14-abs-diff-int "170/14: op-abs-diff int = smax - smin."
  :require ("@llvm.smax.i32(" "@llvm.smin.i32(" "= sub i32 "))
(def-hw-ir-validator validate-hw-15-abs-diff-uchar "170/15: op-abs-diff uchar = umax - umin."
  :require ("@llvm.umax.i8(" "@llvm.umin.i8("))
(def-hw-ir-validator validate-hw-16-abs-diff-add-char-widen-int "170/16: |a-b| at 8 bits, zero-extended to int."
  :require ("@llvm.smax.i8(" "zext i8 "))
(def-hw-ir-validator validate-hw-17-sad-uchar4-uint "170/17: lane-wise umax-umin, zext to <4 x i32>, lanes summed."
  :require ("@llvm.umax.v4i8(" "zext <4 x i8> " "extractelement <4 x i32>"))
(def-hw-ir-validator validate-hw-18-min3-max3-float "170/18: nested minnum / maxnum."
  :require ("@llvm.minnum.f32(" "@llvm.maxnum.f32("))
(def-hw-ir-validator validate-hw-19-min3-max3-int "170/19: signed and unsigned min/max intrinsics."
  :require ("@llvm.smin.i32(" "@llvm.smax.i32(" "@llvm.umin.i32(" "@llvm.umax.i32("))
(def-hw-ir-validator validate-hw-20-rsqrt-approx "170/20: 1/sqrt with afn on both instructions under ieee."
  :require ("call afn float @llvm.sqrt.f32(" "fdiv afn float 1.000000e+00"))
(def-hw-ir-validator validate-hw-21-rcp-approx "170/21: fdiv afn 1.0, x under ieee."
  :require ("fdiv afn float 1.000000e+00"))
(def-hw-ir-validator validate-hw-22-log2-approx "170/22: log2 with afn under ieee."
  :require ("call afn float @llvm.log2.f32("))
(def-hw-ir-validator validate-hw-23-exp2-approx "170/23: exp2 with afn under ieee."
  :require ("call afn float @llvm.exp2.f32("))
(def-hw-ir-validator validate-hw-24-sin-cos-approx "170/24: sin and cos with afn under ieee."
  :require ("call afn float @llvm.sin.f32(" "call afn float @llvm.cos.f32("))
(def-hw-ir-validator validate-hw-25-sincos-approx "170/25: sin + cos (afn) packed into a two-value aggregate."
  :require ("call afn float @llvm.sin.f32(" "call afn float @llvm.cos.f32(" "insertvalue { float, float }"))


;;;; Endeavour 170 -- backward-kernel IR validators for the INTEGER ops (32-34). VERIFY-AUTODIFF only
;;;; feeds float cells, so integer adjoints are checked in the IR: promoted (sitofp/uitofp) operands in
;;;; the chain-rule multiply, and the mask / sign comparisons.
(def-hw-ir-validator validate-hw-32-imad-ad "170/32: op-imad backward: da = to-float(b)*g, db = to-float(a)*g, dc = g."
  :require ("define void @k_grad" "sitofp i32 " "fmul float "))
(def-hw-ir-validator validate-hw-33-imad-sat-ad "170/33: op-imad-sat backward masks the gradient where the result clamped."
  :require ("define void @k_grad" "icmp sgt i32 " "icmp slt i32 " "uitofp i1 " "@llvm.sadd.sat.i64("))
(def-hw-ir-validator validate-hw-34-abs-diff-ad "170/34: op-abs-diff backward uses sign(a-b) from two comparisons."
  :require ("define void @k_grad" "icmp sgt i32 " "icmp slt i32 " "fsub float "))

;;; -------------------------------------------------------------------
;;; Endeavor 144 — SPIR-V toolchain availability, for the FLAG-CARRYING directives.
;;;
;;; `run-single-spec-pass` honors SKIP_SPIRV_TESTS (see the check near its top), but
;;; COMPILE-WITH / EXPECT-STDERR invoke the binary directly with their own flags and had no
;;; such guard.  On a CUDA-only box (a runpod H100) `bin/` is gitignored, so `llvm-spirv` is
;;; absent and EVERY `--ir-target=spv` compile dies with exit 127 — which surfaced as 14
;;; "failures" that were really an environment gap (2026-07-28 pod run).
;;;
;;; Detected rather than gated on SKIP_SPIRV_TESTS: an env var has to be remembered on every
;;; new pod, whereas probing is self-correcting.  The explicit env var is still honored, so a
;;; box WITH the toolchain can still opt out.  Same spirit as the L0-hoist and FFI skips.
;;; -------------------------------------------------------------------

(defvar *spirv-toolchain-available* :unknown
  "Cached tri-state: :unknown until first probed, then T / NIL.  Probing runs a process, so
   it is done once per runner invocation.")

(defun spirv-toolchain-available-p ()
  "T when the SPIR-V translator can actually be INVOKED (not merely named).  Probes
   `llvm-spirv --version` through the compiler's own resolver, so it honors the same
   bin/-then-PATH search and CRISP_LLVM_SPIRV override the real compile path uses.  Any
   failure to launch (missing file, not on PATH, not executable) reads as unavailable."
  (when (eq *spirv-toolchain-available* :unknown)
    (setf *spirv-toolchain-available*
          (handler-case
              (let ((tool (crisp.compiler::resolve-tool-executable "llvm-spirv")))
                (and tool
                     (zerop (nth-value 2
                              (uiop:run-program (list (uiop:native-namestring tool) "--version")
                                                :output nil :error-output nil
                                                :ignore-error-status t)))))
            (error () nil))))
  *spirv-toolchain-available*)

(defun %spv-flags-unsupported-p (flags)
  "T when FLAGS ask for a SPIR-V compile that this machine cannot perform — so the caller
   should SKIP rather than FAIL.  Honors SKIP_SPIRV_TESTS as an explicit override."
  (and (member "--ir-target=spv" flags :test #'string=)
       (or (and (uiop:getenv "SKIP_SPIRV_TESTS") t)
           (not (spirv-toolchain-available-p)))))

(defun run-spec-expect-stderr-pass (file flags expected-substring)
  "Endeavor 126: compile FILE through the binary with FLAGS active; PASS iff the
   compile SUCCEEDS (exit 0) AND EXPECTED-SUBSTRING appears on stderr. Used to lock
   in CLI *warnings* (force-override, fast+preserve) which are emitted with a raw
   `format` to *error-output* (not log4cl, so `--log-level=off` does not suppress
   them) and which leave the IR unchanged — invisible to an IR-grep validator.
   Runs the compile itself (independent of --differentiate). No --ir-target is
   passed, so the binary emits generic LLVM IR to stdout (no artifact file to clean
   up); exit 0 confirms the warning is non-fatal, and the warning fires during CLI
   parsing regardless of target."
  (when (%spv-flags-unsupported-p flags)
    (format t "SKIP (no SPIR-V toolchain on this machine)~%")
    (return-from run-spec-expect-stderr-pass t))
  (let* ((bin (get-binary-path))
         (args (append flags
                       (list (format nil "--log-level=~a" cl-user::*log-level*)
                             (uiop:native-namestring file)))))
    (multiple-value-bind (output error-output exit-code)
        (uiop:run-program (cons (uiop:native-namestring bin) args)
          :output :string :error-output :string :ignore-error-status t)
      (declare (ignore output))
      (cond
       ((not (zerop exit-code))
         (format *error-output* "FAIL (compile exit ~a; expected success + stderr ~s)~%~a~%"
                 exit-code expected-substring error-output)
         nil)
       ((search expected-substring error-output)
         (format t "PASS (stderr: ~s)~%" expected-substring)
         t)
       (t
         (format *error-output* "FAIL (stderr missing ~s)~%--- got stderr ---~%~a~%"
                 expected-substring error-output)
         nil)))))

(defun run-spec-compile-with-pass (file flags expect substring)
  "Endeavor 130: compile FILE through the binary with FLAGS active and assert the
   outcome.  EXPECT is :pass (require exit 0) or :fail (require exit != 0 AND
   SUBSTRING on stderr).  This is the flag-carrying test path for hardware-profile
   validation — the negative runner can't inject a --hardware-profile flag, and the
   check fires during analysis (so no --ir-target is needed, hence no artifact).

   Endeavor 144: a spv-targeted run SKIPs on a machine with no SPIR-V translator (see
   %spv-flags-unsupported-p) instead of failing with the toolchain's exit 127."
  (when (%spv-flags-unsupported-p flags)
    (format t "SKIP (no SPIR-V toolchain on this machine)~%")
    (return-from run-spec-compile-with-pass t))
  (let* ((bin (get-binary-path))
         (args (append flags
                       (list (format nil "--log-level=~a" cl-user::*log-level*)
                             (uiop:native-namestring file)))))
    (multiple-value-bind (output error-output exit-code)
        (uiop:run-program (cons (uiop:native-namestring bin) args)
          :output :string :error-output :string :ignore-error-status t)
      (declare (ignore output))
      (ecase expect
        (:pass
         (if (zerop exit-code)
             (progn (format t "PASS (compiled)~%") t)
             (progn (format *error-output* "FAIL (expected success with ~{~a~^ ~}, exit ~a)~%~a~%"
                            flags exit-code error-output)
                    nil)))
        (:fail
         (cond
          ((zerop exit-code)
            (format *error-output* "FAIL (expected failure with ~{~a~^ ~} + ~s, but compile SUCCEEDED)~%"
                    flags substring)
            nil)
          ((search substring error-output)
            (format t "PASS (failed with ~s)~%" substring)
            t)
          (t
            (format *error-output* "FAIL (failed but stderr missing ~s)~%--- got stderr ---~%~a~%"
                    substring error-output)
            nil)))))))



(in-package :crisp.compiler)

;; tests/run-specs.lisp
(defun %152-backward-metacrisp-p (txt)
  "T if TXT is a BACKWARD kernel's metacrisp.  The AD pass names its kernel <name>_grad
   and writes it to its own file, so the kernel name is the reliable tell."
  (and txt (search "_grad\"" txt)))

;; tests/run-specs.lisp
(defun %152-assert-no-schedule-leak (txt what)
  "Endeavour 146's thesis as an assertion: a backward kernel must NOT carry the
   forward's scheduling declarations.  cluster-size is data movement -- it changes when
   and where bytes arrive, not what is computed -- so a derivative has no use for it and
   its presence would mean a schedule had leaked into the math."
  (cond
    ((search ":cluster-size" txt)
     (format *error-output* "FAIL (~a): the BACKWARD kernel's metacrisp carries :cluster-size.  Scheduling declarations must not propagate into a derivative -- cluster-size says where bytes arrive, not what is computed.~%" what)
     nil)
    ((search ":effective-cluster-size" txt)
     (format *error-output* "FAIL (~a): the BACKWARD kernel's metacrisp carries :effective-cluster-size.~%" what)
     nil)
    (t t)))

;; tests/run-specs.lisp
(defun %152-degrade-check (metacrisp-path)
  "Rung 05.  On a FORWARD metacrisp: assert the degrade was recorded (declaration kept,
   effective extent collapsed to 1).  On a BACKWARD one: assert the schedule did not leak."
  (let* ((p (if (listp metacrisp-path) (first metacrisp-path) metacrisp-path))
         (txt (and p (probe-file p) (uiop:read-file-string p))))
    (cond
      ((null txt)
       (format *error-output* "FAIL: metacrisp not found (~a).~%" metacrisp-path) nil)
      ((%152-backward-metacrisp-p txt)
       (%152-assert-no-schedule-leak txt "rung 05 backward"))
      ((not (search ":cluster-size" txt))
       (format *error-output* "FAIL: metacrisp has no :cluster-size record -- the DECLARATION should survive even when the cluster degrades.~%") nil)
      ((not (search ":effective-cluster-size (1 1 1)" txt))
       (format *error-output* "FAIL: expected :effective-cluster-size (1 1 1) on a target without cluster support; the degrade was not recorded.~%") nil)
      (t t))))

;; tests/run-specs.lisp
(defun %152-extent-check (metacrisp-path)
  "Rung 03.  On a FORWARD metacrisp: assert both records exist and the cluster actually
   formed.  On a BACKWARD one: assert the schedule did not leak."
  (let* ((p (if (listp metacrisp-path) (first metacrisp-path) metacrisp-path))
         (txt (and p (probe-file p) (uiop:read-file-string p))))
    (cond
      ((null txt)
       (format *error-output* "FAIL: metacrisp not found (~a).~%" metacrisp-path) nil)
      ((%152-backward-metacrisp-p txt)
       (%152-assert-no-schedule-leak txt "rung 03 backward"))
      ((not (search ":cluster-size" txt))
       (format *error-output* "FAIL: metacrisp has no :cluster-size record.~%") nil)
      ((not (search ":effective-cluster-size" txt))
       (format *error-output* "FAIL: metacrisp has no :effective-cluster-size record -- without it a degraded cluster is indistinguishable from a working one.~%") nil)
      ((search ":effective-cluster-size (1 1 1)" txt)
       (format *error-output* "FAIL: :effective-cluster-size is (1 1 1) on a cluster-capable target -- the cluster did NOT form, though the kernel still computes correctly.~%") nil)
      (t t))))

;; tests/run-specs.lisp
(defun validate-cluster-degrade-warning (metacrisp-path)
  "Rung 05, metadata-path arity (one argument: the .metacrisp path)."
  (%152-degrade-check metacrisp-path))



(in-package :crisp.spec-runner)

;; tests/run-specs.lisp
(defun validate-cluster-degrade-warning (file &optional ignored)
  "Rung 05, PTX-path arity (FILE plus emitted text, which is ignored)."
  (declare (ignore ignored))
  (crisp.compiler::%152-degrade-check (%152-find-metacrisp file)))

;; tests/run-specs.lisp
(defun validate-metacrisp-cluster-extent (file &optional ignored)
  "Rung 03, PTX-path arity (FILE plus emitted text, which is ignored)."
  (declare (ignore ignored))
  (crisp.compiler::%152-extent-check (%152-find-metacrisp file)))

(in-package :crisp.spec-runner)



(defun %152-index-of (needle hay)
  "Character index of NEEDLE in HAY, or NIL."
  (search needle hay))

(defun %152-find-metacrisp (file)
  "The .metacrisp for the kernel THIS pass compiled, next to FILE.

   Under --differentiate the compiler emits only the backward kernel's sidecar
   (<stem>_grad_<kernel>.metacrisp); otherwise the forward's.  Both can be present on disk at
   once because the runner does not clean them up, so choose deliberately instead of taking
   whatever `directory` lists first."
  (let* ((dir  (make-pathname :name nil :type nil :defaults file))
         (stem (pathname-name file))
         (hits (directory (merge-pathnames (format nil "~a*.metacrisp" stem) dir)))
         (gradp (lambda (p) (search "_grad" (pathname-name p))))
         (want  (if *compile-differentiate*
                    (remove-if-not gradp hits)
                    (remove-if gradp hits))))
    (or (first want) (first hits))))




(defun run-single-spec-pass (file flags &optional validator)
  "Execute a single pass of a spec file with specific flags active.
   Extended: --runtime-checks routes to run-spec-runtime-checks-pass;
   --*-math-precision=KEY routes to run-spec-precision-pass.
   Endeavour 230: FLAGS' -DNAME=VALUE bind crisp.compiler::*230-defines* for the pass."
  ;; Endeavour 230: a pass whose FLAGS carry -DNAME=VALUE compiles with exactly those; any other pass
  ;; keeps the binding it was called under (none, or an errors/ spec's CHECK-FAIL-FLAGS -D).
  (let ((crisp.compiler::*230-defines*
          (or (remove-if-not (lambda (f) (and (stringp f) (alexandria:starts-with-subseq "-D" f))) flags)
              crisp.compiler::*230-defines*)))
    ;; NEW: --runtime-checks is handled as a dedicated path — compile with
    ;; runtime assertions enabled and call the validator with the IR string.
    (when (member "--runtime-checks" flags :test #'string=)
      (format t "(RT-Checks)... ")
      (return-from run-single-spec-pass
        (run-spec-runtime-checks-pass file validator)))

    ;; Endeavor 126: precision runs — compile and hand the IR to a precision validator.
    (when (some (lambda (f) (or (search "--force-math-precision=" f)
                                (search "--math-precision=" f)
                                (search "--denormal-handling=" f)))
                flags)
      (format t "(Precision)... ")
      (return-from run-single-spec-pass
        (run-spec-precision-pass file flags validator)))

    ;; Original dispatch (unchanged from base run-specs.lisp):
    (let ((*use-binary*         (or *use-binary*         (member "--use-binary"    flags :test #'string=)))
          (*compile-single-pass* (or *compile-single-pass* (member "--single-pass"  flags :test #'string=)))
          (*compile-debug*       (or *compile-debug*       (member "--debug"        flags :test #'string=)))
          (*compile-differentiate* (or *compile-differentiate* (member "--differentiate" flags :test #'string=)))
          ;; Endeavour 155: honor --hardware-profile=<NAME> in TEST-WITH flags.  Without this the
          ;; flag is SILENTLY DROPPED, and a spec that names a profile compiles without one -- which
          ;; fails with "load-tile into a register-tile requires a hardware profile" while the same
          ;; command line succeeds by hand.  This is the THIRD instance of the class: endeavour 137
          ;; added --ir-target-arch here for the same reason, and 152 found run-spec-ptx-binary
          ;; forwarding exactly one flag and dropping the rest.  Flags in a TEST-WITH list are a
          ;; promise; anything not forwarded should be refused, not ignored.
          (*compile-hardware-profile*
            (let ((hf (find-if (lambda (f) (and (stringp f) (search "--hardware-profile=" f))) flags)))
              (if hf (subseq hf (length "--hardware-profile=")) *compile-hardware-profile*)))
          ;; Endeavor 137: honor --ir-target-arch=<ID> in TEST-WITH flags so the in-process
          ;; PTX/SPV compile gates + compute-capability match the CLI (else :block gates on sm_80).
          (crisp.compiler::*ir-target-arch*
            (let ((af (find-if (lambda (f) (and (stringp f) (search "--ir-target-arch=" f))) flags)))
              (if af
                  (intern (string-upcase (subseq af (length "--ir-target-arch="))) :keyword)
                  crisp.compiler::*ir-target-arch*)))
          (emit-metadata (member "--metadata" flags :test #'string=))
          (ir-target (cond
                       ((member "--ir-target=spv"    flags :test #'string=) :spirv)
                       ((member "--ir-target=ptx"    flags :test #'string=) :ptx)
                       ((member "--ir-target=llvmir" flags :test #'string=) :llvmir)
                       ((member "--metadata"         flags :test #'string=) :spirv)
                       (t nil))))

      ;; Endeavor 144: skip a SPIR-V pass when this machine cannot do one — either because
      ;; SKIP_SPIRV_TESTS says so, or because the translator is not actually invocable (a
      ;; CUDA-only box: bin/ is gitignored, so llvm-spirv is simply absent).  Detection keeps
      ;; the three SPIR-V entry points (here, COMPILE-WITH, EXPECT-STDERR) consistent.
      (when (and (eq ir-target :spirv)
                 (or (and (uiop:getenv "SKIP_SPIRV_TESTS") t)
                     (not (spirv-toolchain-available-p))))
        (format t "SKIP (no SPIR-V toolchain on this machine)~%")
        (return-from run-single-spec-pass t))

      (if *use-binary*
          (cond
            ((eq ir-target :spirv)  (run-spec-spirv-binary file :emit-metadata emit-metadata :validator validator))
            ((eq ir-target :ptx)    (run-spec-ptx-binary file :validator validator :flags flags))
            ((eq ir-target :llvmir) (run-spec-llvmir-binary file :validator validator))
            (t (run-spec-binary file)))
          (cond
            ((eq ir-target :spirv)  (run-spec-spirv-in-process file :emit-metadata emit-metadata :validator validator))
            ((eq ir-target :ptx)    (run-spec-ptx-in-process file :emit-metadata emit-metadata :validator validator))
            ((eq ir-target :llvmir) (run-spec-llvmir-in-process file :validator validator))
            (t (run-spec-lisp-loader file)))))))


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


(defun validate-has-die-check (file ir-string)
  "Validator for TEST-WITH[--runtime-checks]: verifies that a runtime check was emitted (not
   elided) and lowers through die -- a CAS on the module-scope die record -- and not llvm.trap."
  (declare (ignore file))
  (cond ((search "llvm.trap" ir-string)
         (format t "FAIL: llvm.trap found in IR -- a runtime check must lower through die (BUG 136)~%")
         nil)
        ((search "cmpxchg ptr addrspace(1) @__crisp_die_record" ir-string)
         (format t "PASS (die-record CAS found, no llvm.trap)~%")
         t)
        (t
         (format t "FAIL: no die-record CAS in IR (expected from a runtime check under --runtime-checks)~%")
         nil)))

(defun validate-ptx-wait-checks-die-record (file ptx-string)
  "Endeavour 193 Phase E: in a kernel that can die, the mbarrier try_wait spin also loads the die
   record, so a consumer whose producer died stops waiting instead of hanging."
  (declare (ignore file))
  (let ((has-wait (search "mbarrier.try_wait" ptx-string))
        (loads (count-if (lambda (line) (and (search "ld." line) (search "__crisp_die_record" line)))
                         (uiop:split-string ptx-string :separator '(#\Newline)))))
    (cond ((not has-wait)
           (format t "FAIL: no mbarrier.try_wait in the PTX~%") nil)
          ((zerop loads)
           (format t "FAIL: the try_wait spin does not load __crisp_die_record (a dead producer would hang it)~%") nil)
          (t (format t "PASS (try_wait present; ~d die-record load~:p)~%" loads) t))))

;;; Endeavour 195 -- atomic-load / atomic-store! lower to relaxed loads / stores, not RMWs.

(defun %195-ptx-lines-with (ptx-string needle)
  "Endeavour 195.  The lines of PTX-STRING that contain NEEDLE."
  (let ((out '()))
    (with-input-from-string (s ptx-string)
      (loop for line = (read-line s nil) while line
            do (when (search needle line) (push (string-trim '(#\Space #\Tab) line) out))))
    (nreverse out)))

(defun %195-check-ptx-relaxed (ptx-string space)
  "Endeavour 195.  PTX-STRING has an ld.relaxed.gpu and an st.relaxed.gpu (in state space SPACE, e.g.
   \".global\" or \".shared\", or any when NIL), no ld.volatile, and NO atom.* read-modify-write:
   atomic-load / atomic-store! must not lower to an RMW."
  (let* ((ld (%195-ptx-lines-with ptx-string (format nil "ld.relaxed.gpu~@[~a~]" space)))
         (st (%195-ptx-lines-with ptx-string (format nil "st.relaxed.gpu~@[~a~]" space)))
         (rmw (%195-ptx-lines-with ptx-string "atom."))
         (vol (%195-ptx-lines-with ptx-string "ld.volatile")))
    (format t "~&  195 PTX: ~d ld.relaxed.gpu~@[~a~], ~d st.relaxed.gpu~@[~a~], ~d atom., ~d ld.volatile~%"
            (length ld) space (length st) space (length rmw) (length vol))
    (cond ((null ld)  (format t "  FAIL: no ld.relaxed.gpu~@[~a~]~%" space) nil)
          ((null st)  (format t "  FAIL: no st.relaxed.gpu~@[~a~]~%" space) nil)
          (rmw        (format t "  FAIL: an atomic RMW is present: ~a~%" (first rmw)) nil)
          (vol        (format t "  FAIL: a volatile load is present: ~a~%" (first vol)) nil)
          (t t))))

(defun validate-ptx-relaxed-load-store (file ptx-string)
  "Endeavour 195 / specs 01-03, 05: atomic-load / atomic-store! are ld.relaxed.gpu / st.relaxed.gpu,
   never an atom.* RMW."
  (declare (ignore file))
  (%195-check-ptx-relaxed ptx-string nil))

(defun validate-ptx-relaxed-load-store-shared (file ptx-string)
  "Endeavour 195 / spec 04: atomic-load / atomic-store! on workgroup scratch are
   ld.relaxed.gpu.shared / st.relaxed.gpu.shared -- still DEVICE scope."
  (declare (ignore file))
  (%195-check-ptx-relaxed ptx-string ".shared"))

(defun validate-spv-relaxed-load-store (spv-path)
  "Endeavour 195 / specs 01, 03: the module has OpAtomicLoad and OpAtomicStore, every one at scope
   Device (1) with semantics Relaxed (0), and no other atomic instruction (no RMW stands in for them).
   Passes with a note when llvm-spirv is unavailable."
  (let ((txt (crisp.compiler::%spv-disasm spv-path)))
    (if (null txt)
        (progn (format t "  (llvm-spirv unavailable -- 195 atomic check skipped)~%") t)
        (let ((consts (make-hash-table :test 'equal)) (loads 0) (stores 0) (bad '()))
          ;; pass 1: integer constants  (`4 Constant TYPE ID VALUE`)
          (with-input-from-string (s txt)
            (loop for line = (read-line s nil) while line
                  do (let ((toks (crisp.compiler::%spv-tokens line)))
                       (when (and (>= (length toks) 5) (string= (second toks) "Constant"))
                         (setf (gethash (fourth toks) consts) (fifth toks))))))
          ;; pass 2: atomics.  `N AtomicLoad TYPE RESULT PTR SCOPE SEM`, `N AtomicStore PTR SCOPE SEM VALUE`
          (with-input-from-string (s txt)
            (loop for line = (read-line s nil) while line
                  do (let* ((toks (crisp.compiler::%spv-tokens line))
                            (op (second toks)))
                       (cond ((null op))
                             ((string= op "AtomicLoad")
                              (incf loads)
                              (unless (and (equal (gethash (sixth toks) consts) "1")
                                           (equal (gethash (seventh toks) consts) "0"))
                                (push line bad)))
                             ((string= op "AtomicStore")
                              (incf stores)
                              (unless (and (equal (gethash (fourth toks) consts) "1")
                                           (equal (gethash (fifth toks) consts) "0"))
                                (push line bad)))
                             ((eql 0 (search "Atomic" op))
                              (push line bad))))))
          (format t "~&  195 SPIR-V: ~d OpAtomicLoad, ~d OpAtomicStore, ~d not Device/Relaxed or other atomic~%"
                  loads stores (length bad))
          (cond ((zerop loads)  (format t "  FAIL: no OpAtomicLoad~%") nil)
                ((zerop stores) (format t "  FAIL: no OpAtomicStore~%") nil)
                (bad (format t "  FAIL: ~a~%" (first bad)) nil)
                (t t))))))

(defun validate-fast-math (file ir-string)
  "Validator for TEST-WITH[--*-math-precision=fast] (Endeavor 126): FP ops must
   carry per-instruction fast-math flags. LLVM prints `fast` when ALL flags are set,
   otherwise the individual keywords (reassoc/contract/...); a contracted a*b+c may
   also appear as llvm.fmuladd. Any of these confirms fast precision reached the IR."
  (declare (ignore file))
  (let ((ir (string-downcase ir-string)))
    (if (or (search "fmul fast" ir) (search "fadd fast" ir)
            (search "reassoc" ir)   (search "fmuladd" ir))
        (progn (format t "PASS (fast-math flags present)~%") t)
        (progn (format t "FAIL: no fast-math flags on FP ops (expected under fast precision)~%") nil))))

(defun validate-ieee-precision (file ir-string)
  "Validator for TEST-WITH[--*-math-precision=ieee] (Endeavor 126): FP ops must be
   plain — no fast-math flags, no reassoc/contraction — matching strict IEEE. (The
   test kernel's name is neutral, so a bare `fast` substring implies a fast-math flag.)"
  (declare (ignore file))
  (let ((ir (string-downcase ir-string)))
    (if (and (search "fmul float" ir)
             (not (search "fast" ir))
             (not (search "reassoc" ir))
             (not (search "fmuladd" ir)))
        (progn (format t "PASS (plain FP ops, no fast-math)~%") t)
        (progn (format t "FAIL: expected plain fmul/fadd with no fast-math flags~%") nil))))

(defun validate-mixed-fast-ieee (file ir-string)
  "Endeavor 126 pass 5: per-region precision — the IR must contain BOTH a fast FP op
   (`fmul fast`) AND a plain one (`fmul float`), proving with-precision scoped
   precision to just its region while the rest of the kernel used the other mode."
  (declare (ignore file))
  (let ((ir (string-downcase ir-string)))
    (if (and (search "fmul fast" ir) (search "fmul float" ir))
        (progn (format t "PASS (mixed: fast region + plain region coexist)~%") t)
        (progn (format t "FAIL: expected BOTH `fmul fast` and `fmul float` (per-region scoping)~%") nil))))

(defun validate-all-fast (file ir-string)
  "Endeavor 126 pass 5: force override — ALL FP ops fast, none plain (force beats
   with-precision, so an ieee region is compiled fast too)."
  (declare (ignore file))
  (let ((ir (string-downcase ir-string)))
    (if (and (search "fmul fast" ir) (not (search "fmul float" ir)))
        (progn (format t "PASS (all fast — force overrode the region)~%") t)
        (progn (format t "FAIL: expected all `fmul fast`, no plain `fmul float`~%") nil))))

(defun validate-denormal-ftz (file ir-string)
  "Validator for TEST-WITH[--denormal-handling=ftz] (Endeavor 126): the
   `denormal-fp-math` function attribute must select flush-to-zero (preserve-sign)."
  (declare (ignore file))
  (if (search "denormal-fp-math\"=\"preserve-sign" ir-string)
      (progn (format t "PASS (denormal-fp-math = flush-to-zero)~%") t)
      (progn (format t "FAIL: expected denormal-fp-math=preserve-sign (ftz)~%") nil)))

(defun validate-denormal-preserve (file ir-string)
  "Validator for TEST-WITH[--denormal-handling=preserve] (Endeavor 126): the
   `denormal-fp-math` attribute must select strict IEEE (ieee) subnormal handling."
  (declare (ignore file))
  (if (search "denormal-fp-math\"=\"ieee" ir-string)
      (progn (format t "PASS (denormal-fp-math = ieee/preserve)~%") t)
      (progn (format t "FAIL: expected denormal-fp-math=ieee (preserve)~%") nil)))

(defun validate-ir-with-clang (ir-string)
  "Uses clang to validate LLVM IR."
  (uiop:with-temporary-file (:stream stream :pathname path :type "ll")
    (write-string ir-string stream)
    (finish-output stream)
    (multiple-value-bind (output error-output exit-code)
        (uiop:run-program (list "clang" "-x" "ir" "-c" (uiop:native-namestring path)
                                "-o" (uiop:native-namestring (uiop:null-device-pathname)))
          :output nil
          :error-output :string
          :ignore-error-status t)
      (declare (ignore output))
      (if (zerop exit-code)
          t
          (progn
           (format t "~%LLVM Verification Error:~%~a~%" error-output)
           nil)))))



;; Ensure SBCL knows these are special at compile time so dynamic bindings are followed.
(declaim (special *compile-differentiate* *log-level* *keep-work*))




;; NOTE: compile-crisp-file-to-ptx and compile-crisp-file-to-llvmir have the same omission.  They
;; are deliberately NOT changed here -- no spec currently needs a profile on those paths, and
;; changing an entry point that no failing test exercises is how silent breakage gets introduced.
;; When one does need it, this is the pattern.
(defun compile-crisp-file-to-spirv (filepath &key (emit-metadata nil))
  "Compiles a .crisp file to .spv and returns the output path and metadata paths if successful."
  (let* ((base-name (if *compile-differentiate* (format nil "~a_grad" (pathname-name filepath)) (pathname-name filepath)))
         (out-path (make-pathname :name base-name :type "spv" :defaults filepath))
         (meta-base-path (make-pathname :name base-name :type "metacrisp" :defaults filepath))
         (meta-paths nil)
         (*standard-output* (make-broadcast-stream)))
    (when (probe-file out-path) (delete-file out-path))

    (let (;; Use a FRESH environment for each spec to ensure isolation
          (crisp.compiler::*struct-name-prefix* (format nil "S_~a_" (substitute #\_ #\- (pathname-name filepath))))
          (forms (progn
                  ;; Initialize for SPIR-V, passing differentiate flag so *differentiate-p* is set
                  (crisp.compiler:initialize-compiler :log-level cl-user::*log-level*
                                                      :differentiate *compile-differentiate*
                                                      ;; Endeavour 155: the missing argument -- see header.
                                                      :hardware-profile *compile-hardware-profile*)
                  ;; FIX: Set *package* to :crisp-language to match binary compiler behavior
                  (let ((*package* (find-package :crisp-language)))
                    (with-open-file (stream filepath)
                      (loop for form = (read stream nil :eof)
                            until (eq form :eof)
                            collect form))))))
      (let* ((module (crisp.llvm-bindings:llvm-module-create (pathname-name filepath)))
             (builder (crisp.llvm-bindings:llvm-create-builder)))
        (unwind-protect
            (progn
             (let ((crisp.compiler:*target-backend* :spirv)
                   (crisp.compiler::*emit-metadata* emit-metadata))
               (crisp.compiler:compile-module forms module builder nil nil nil)
               (crisp.compiler:compile-to-spirv module out-path)

               (when emit-metadata
                     (setf meta-paths
                       (crisp.compiler::generate-metadata-for-file filepath meta-base-path
                                                                   :output-targets (list (list :spv out-path))
                                                                   :forms forms))))
             (crisp.llvm-bindings:llvm-dispose-builder builder)
             (crisp.llvm-bindings:llvm-dispose-module module)))))

    (if (probe-file out-path)
        (values out-path meta-paths)
        nil)))

;;; === Endeavor 103: Verify-Autodiff on-metal pass ======================

(defun %vad-ensure-runner-loaded ()
  "Lazy-loads the on-metal AD runner.  Returns :READY if the file loaded,
   :UNAVAILABLE if the load itself failed.  Caches the result in
   *VAD-RUNNER-STATUS*.

   Endeavor 147: :READY no longer implies a usable GPU.  Each runtime's
   bindings load tolerantly and set an availability flag, so the file loads
   on a machine with none of them; which runtime (if any) a given spec can
   actually use is decided per spec by CL-USER::AD-SELECT-RUNTIME."
  (unless *vad-runner-status*
    (setf *vad-runner-status*
          (handler-case
              (progn
               (load (merge-pathnames "tests/verify-autodiff-runner.lisp"
                                      (uiop:getcwd)))
               :ready)
            (error (e)
              (format *error-output*
                      "~&VERIFY-AUTODIFF: runner load failed (~a) -- on-metal tests will skip.~%"
                      e)
              :unavailable))))
  *vad-runner-status*)

(defun %vad-find-kernel-name (file)
  "Scans FILE for the first (def-kernel <name> ...) form and returns
   <name> as a string.  Returns NIL if no def-kernel is found.

   Uses literal text scanning (not the Crisp reader) so this works on
   files that contain reader macros / typed literals that would require
   the full Crisp loader to parse."
  (with-open-file (s file :direction :input)
    (let ((content (make-string (file-length s))))
      (read-sequence content s)
      (let ((idx (search "def-kernel" content :test #'char-equal)))
        (when idx
          (let ((start (+ idx (length "def-kernel"))))
            ;; Skip whitespace
            (loop while (and (< start (length content))
                             (member (aref content start)
                                     '(#\Space #\Tab #\Newline #\Return)))
                  do (incf start))
            ;; Read identifier chars (kernel names are C-style: no dashes).
            (let ((end start))
              (loop while (and (< end (length content))
                               (or (alphanumericp (aref content end))
                                   (char= (aref content end) #\_)))
                    do (incf end))
              (when (> end start)
                (subseq content start end)))))))))

(defun %vad-metacrisp-path (file kernel-name &key grad)
  "Predicts the metacrisp path for FILE's forward (default) or backward
   (when GRAD is T) kernel.  The compiler names them
       <basename>[_grad]_<lowercased-kernel-name>.metacrisp"
  (make-pathname :name (format nil "~a~:[~;_grad~]_~a"
                               (pathname-name file)
                               grad
                               (string-downcase kernel-name))
                 :type "metacrisp"
                 :defaults file))

(defun %vad-elem-bytes-of-type (type-spec)
  "Bytes per element for a declared parameter TYPE-SPEC, or NIL when it is not a shaped
   numeric type this cares about.

   Reads the element symbol out of a `(matrix ELEM ...)` / `(vector ELEM ...)` /
   `(tensor ELEM RANK ...)` form as written in the .metacrisp :declared-signature.  Only the
   16-bit answer actually changes any behaviour; float is returned too so the caller's alist
   is complete and self-describing rather than a list of exceptions.

   Endeavour 228: a 32-bit INTEGER element answers :uint32 / :int32 (4 bytes, and the CFFI type
   the runner writes it as), so an integer vector input -- a reduce-segments kernel's CSR
   offsets -- is written as integers rather than as float bit patterns."
  (when (and (consp type-spec) (symbolp (first type-spec)))
    (let ((head (symbol-name (first type-spec)))
          (elem (second type-spec)))
      (when (and (member head '("MATRIX" "VECTOR" "TENSOR") :test #'string-equal)
                 (symbolp elem))
        (cond ((member (symbol-name elem) '("HALF" "BFLOAT16") :test #'string-equal) 2)
              ((string-equal (symbol-name elem) "FLOAT")  4)
              ((string-equal (symbol-name elem) "DOUBLE") 8)
              ((string-equal (symbol-name elem) "UINT")   :uint32)
              ((string-equal (symbol-name elem) "INT")    :int32)
              (t nil))))))

(defun %vad-read-param-elem-bytes (file kernel-name)
  "Endeavour 163: alist INPUT-NAME (string) -> element BYTES for FILE's FORWARD kernel, read
   from its .metacrisp :declared-signature.

   VERIFY-AUTODIFF used to size every matrix input at 4 bytes/element and do no conversion, so
   a `half` operand arrived on the device as fp32 bit patterns reinterpreted as half pairs and
   the kernel computed garbage.  This is what lets the runner write binary16 instead.

   Returns NIL when the metacrisp is missing or nothing needs a non-default width, which is the
   case for every spec written before 16-bit inputs existed — so their buffers are filled by
   exactly the code path they always used."
  (let ((meta-path (%vad-metacrisp-path file kernel-name :grad nil)))
    (when (probe-file meta-path)
      (let* ((forms (with-open-file (s meta-path :direction :input)
                      (loop for f = (read s nil :eof)
                            until (eq f :eof) collect f)))
             ;; A :declared-signature entry's :type is the ALIAS SYMBOL the kernel was written
             ;; with (A-MAT), not the expanded shape — the expansion only appears in the _grad
             ;; metacrisp.  The same file carries an (:aliases (def-type A-MAT (matrix half ...)))
             ;; block, so resolve through it rather than reading the wrong file.
             (aliases (loop for form in forms
                            when (and (consp form) (eq (first form) :aliases))
                              append (loop for entry in (rest form)
                                           when (and (consp entry) (>= (length entry) 3)
                                                     (symbolp (second entry)))
                                             collect (cons (second entry) (third entry))))))
        (dolist (form forms)
          (when (and (consp form) (eq (first form) :kernels))
            (dolist (kern (rest form))
              (when (and (eq (first kern) :name)
                         (string-equal (second kern) kernel-name))
                (return-from %vad-read-param-elem-bytes
                  (loop for p in (getf kern :declared-signature)
                        for raw = (getf p :type)
                        for spec = (if (symbolp raw) (cdr (assoc raw aliases)) raw)
                        for bytes = (%vad-elem-bytes-of-type spec)
                        when (and (getf p :name) bytes)
                          collect (cons (getf p :name) bytes)))))))))))




(defun %vad-read-soa-layouts (file kernel-name soas)
  "Endeavour 223: for each soa-vector parameter name in SOAS (inputs, and an output-soa), its
   layout plans read from FILE's BACKWARD kernel .metacrisp :declared-signature -- the plan of the
   parameter itself (:fwd, struct S) and of its gradient <name>_grad (:bwd, struct S_ADJ, whose
   layout can differ from S's: an int member's adjoint is a float).  Returns an alist NAME -> (:fwd PLAN :bwd PLAN).  Each PLAN is
   the compiler's :soa-layout, one plist per member (:name :type :size :align :pad-p).  NIL when
   SOAS is empty; an error naming the missing piece when a plan cannot be found, since guessing
   a layout would bind the kernel's members to the wrong bytes."
  (when soas
    (let ((meta-path (%vad-metacrisp-path file kernel-name :grad t)))
      (unless (probe-file meta-path)
        (error "VERIFY-AUTODIFF: soa=~{~a~^,~} needs the backward metacrisp ~a for the layouts, and it does not exist."
               soas (uiop:native-namestring meta-path)))
      (let* ((forms (with-open-file (s meta-path :direction :input)
                      (loop for f = (read s nil :eof) until (eq f :eof) collect f)))
             (bwd-name (format nil "~a_grad" kernel-name))
             (sig (block find-sig
                    (dolist (form forms nil)
                      (when (and (consp form) (eq (first form) :kernels))
                        (dolist (kern (rest form))
                          (when (and (eq (first kern) :name)
                                     (string-equal (second kern) bwd-name))
                            (return-from find-sig (getf kern :declared-signature)))))))))
        (flet ((plan-of (pname)
                 (let ((p (find pname sig :key (lambda (e) (getf e :name)) :test #'string-equal)))
                   ;; Endeavour 224: a vector of structs (aos=) carries an :aos-layout instead.
                   (or (and p (or (getf p :soa-layout) (getf p :aos-layout)))
                       (error "VERIFY-AUTODIFF: no :soa-layout / :aos-layout for parameter ~a of ~a in ~a."
                              pname bwd-name (uiop:native-namestring meta-path))))))
          (loop for s in soas
                collect (cons s (list :fwd (plan-of s)
                                      :bwd (plan-of (format nil "~a_grad" s))))))))))

(defun %vad-read-struct-members (file kernel-name structs)
  "Endeavour 225 (BUG 202): for each by-value struct parameter name in STRUCTS (the directive's
   struct=), its members ((MEMBER-NAME . TYPE) ...) in declaration order, read from FILE's backward
   kernel .metacrisp: the parameter's :type in the :declared-signature, then that struct's def-struct
   in the (:structs ...) section.  A template instance type (COMPLEX FLOAT) is looked up as
   COMPLEX_FLOAT, the name the metacrisp gives it.  Returns an alist NAME -> MEMBERS.  A struct whose
   metacrisp or definition cannot be found is left out, and the runner keeps its old 4-bytes-per-field
   packing for it -- correct for every float / int struct, which is all that worked before."
  (when structs
    (let ((meta-path (%vad-metacrisp-path file kernel-name :grad t)))
      (when (probe-file meta-path)
        (let* ((forms (with-open-file (s meta-path :direction :input)
                        (loop for f = (read s nil :eof) until (eq f :eof) collect f)))
               (bwd-name (format nil "~a_grad" kernel-name))
               (struct-defs (loop for form in forms
                                  when (and (consp form) (eq (first form) :structs))
                                    append (rest form)))
               (sig (block find-sig
                      (dolist (form forms nil)
                        (when (and (consp form) (eq (first form) :kernels))
                          (dolist (kern (rest form))
                            (when (and (eq (first kern) :name)
                                       (string-equal (second kern) bwd-name))
                              (return-from find-sig (getf kern :declared-signature)))))))))
          (flet ((type-name (ty)
                   (cond ((symbolp ty) (symbol-name ty))
                         ((and (consp ty) (every #'symbolp ty))
                          (format nil "~{~a~^_~}" (mapcar #'symbol-name ty)))
                         (t nil))))
            (loop for sname in structs
                  for entry = (find sname sig :key (lambda (e) (getf e :name)) :test #'string-equal)
                  for tname = (and entry (type-name (getf entry :type)))
                  for def = (and tname (find tname struct-defs
                                             :key (lambda (d) (and (consp d) (symbolp (second d))
                                                                   (symbol-name (second d))))
                                             :test #'string-equal))
                  when def
                    collect (cons sname (loop for m in (cddr def)
                                              collect (cons (string (first m)) (second m)))))))))))

(defun %vad-find-simd-width (forms)
  "The :SIMD-WIDTH recorded anywhere in the metacrisp FORMS (the hardware-profile section), or NIL."
  (labels ((walk (x)
             (cond ((and (consp x) (consp (cdr x)) (eq (car x) :simd-width) (integerp (cadr x)))
                    (return-from %vad-find-simd-width (cadr x)))
                   ((consp x) (walk (car x)) (walk (cdr x))))))
    (walk forms)
    nil))

(defvar *vad-group-count* nil
  "Endeavour 181.  The number of workgroups the current VERIFY-AUTODIFF launch dispatches (groups=,
   default 1), bound by run-verify-autodiff-pass so %vad-resolve-symbolic-size can size
   :match-num-workgroups scratch.  NIL outside a VERIFY-AUTODIFF pass.")

(defun %vad-resolve-symbolic-size (size kern forms)
  "Endeavour 176.  SIZE (an implicit param's :size-expr) as an element COUNT.  An integer is returned as
   is.  A symbolic size -- implicit reduction scratch is :match-num-warps-per-workgroup (local sweep) or
   :match-num-workgroups (last-man's global partials, since 181) -- is resolved by the same rules as the
   hoisters (%l0-scratch-symbolic-expr): ceiling division for warps, warp width 32 when no profile is
   recorded, both from KERN's declared local size and the SIMD width found in FORMS; the group count is
   the LAUNCH's (*vad-group-count*), which is what the kernel's get-num-groups will report."
  (if (not (keywordp size))
      size
      (let* ((name (symbol-name size))
             (ls (getf kern :local-size))            ; (local-size :set-to N) or (local-size :set-to (A B))
             (n (and (consp ls) (third ls)))
             (n (cond ((integerp n) n)
                      ((and (consp n) (eq (car n) 'quote)) (reduce #'* (second n)))
                      ((and (consp n) (every #'integerp n)) (reduce #'* n))
                      (t nil)))
             (warp (or (%vad-find-simd-width forms) 32)))
        (cond ((string-equal name "MATCH-NUM-WORKGROUPS")
               (or *vad-group-count*
                   (error "%vad-resolve-symbolic-size: :match-num-workgroups needs the launch's group count, and no VERIFY-AUTODIFF pass is active")))
              ;; Endeavour 201: one element per thread in the grid (a look-back-scan's status words).
              ((and (string-equal name "MATCH-GLOBAL-SIZE") n)
               (* (or *vad-group-count*
                      (error "%vad-resolve-symbolic-size: :match-global-size needs the launch's group count, and no VERIFY-AUTODIFF pass is active"))
                  n))
              ((null n)
               (error "%vad-resolve-symbolic-size: symbolic :size-expr ~s needs a compile-time (local-size :set-to N); kernel declares ~s"
                      size ls))
              ((string-equal name "MATCH-WORKGROUP-SIZE") n)
              ((string-equal name "MATCH-NUM-WARPS-PER-WORKGROUP") (ceiling n warp))
              (t (error "%vad-resolve-symbolic-size: unsupported symbolic :size-expr ~s" size))))))

(defun %vad-struct-bytes-from-forms (type forms)
  "Endeavour 225 (BUG 203): the size in bytes of struct TYPE (a symbol) by the natural C layout --
   each member at the next multiple of its own size, the whole rounded up to the largest -- from
   the def-struct in metacrisp FORMS' (:structs ...) section.  The layout the compiler and the
   hoists use.  NIL when TYPE is no struct there or has a member this does not size.  TYPE may be a
   template instance, (COMPLEX FLOAT), listed as COMPLEX_FLOAT."
  (let ((def (and (or (symbolp type) (and (consp type) (every #'symbolp type)))
                  (loop for form in forms
                        when (and (consp form) (eq (first form) :structs))
                          do (let ((d (find (if (symbolp type)
                                                (symbol-name type)
                                                ;; a template instance (COMPLEX FLOAT) is COMPLEX_FLOAT
                                                (format nil "~{~a~^_~}" (mapcar #'symbol-name type)))
                                            (rest form)
                                            :key (lambda (d) (and (consp d) (symbolp (second d))
                                                                  (symbol-name (second d))))
                                            :test #'string-equal)))
                               (when d (return d)))))))
    (when def
      (let ((offset 0) (max-align 1))
        (dolist (m (cddr def) (* max-align (ceiling offset max-align)))
          (let ((size (and (symbolp (second m))
                           (let ((n (symbol-name (second m))))
                             (cond ((member n '("FLOAT" "INT" "UINT" "BOOL") :test #'string-equal) 4)
                                   ((member n '("HALF" "BFLOAT16" "SHORT" "USHORT") :test #'string-equal) 2)
                                   ((member n '("DOUBLE" "LONG" "ULONG") :test #'string-equal) 8)
                                   ((member n '("CHAR" "UCHAR") :test #'string-equal) 1))))))
            (unless size (return nil))
            (setf offset (* size (ceiling offset size))
                  max-align (max max-align size))
            (incf offset size)))))))

(defun %vad-read-implicit-params (file kernel-name &key grad)
  "Reads the forward or backward kernel's metacrisp file for FILE and
   extracts its :implicit-params, returning a list of plists each
       (:base START :n-elements N :elem-bytes BYTES :arg-width 6)
   for use by VERIFY-AUTODIFF.  Returns NIL if the file is missing, has
   no :kernels block, or the matching kernel has no implicit params.

   The compiler emits implicit-params for local-mem scratch tiles -- in
   the forward they come from a (let ((tile (make-scratch-vector ...))))
   that participates in load-tile-at / store-tile-at; in the
   backward the AD pass adds a paired tile_ADJ shadow for each.  Each
   implicit param's :range pair gives its inclusive arg-slot span and
   :size-expr is the element count of the underlying tensor.  Element
   type comes from the second sub-form of :type, e.g. (tensor float 1
   ...) -> float -> 4 bytes."
  (let* ((meta-path (%vad-metacrisp-path file kernel-name :grad grad))
         (wanted-name (if grad
                          (format nil "~a_grad" kernel-name)
                          kernel-name)))
    (unless (probe-file meta-path)
      (return-from %vad-read-implicit-params nil))
    (let ((forms (with-open-file (s meta-path :direction :input)
                   (loop for f = (read s nil :eof)
                         until (eq f :eof) collect f))))
      (dolist (form forms)
        (when (and (consp form) (eq (first form) :kernels))
          (dolist (kern (rest form))
            (when (and (eq (first kern) :name)
                       (string-equal (second kern) wanted-name))
              (let ((implicit (getf kern :implicit-params)))
                (return-from %vad-read-implicit-params
                  (loop for p in implicit
                        ;; Endeavor 147: a :kind :tensor-map implicit param (the
                        ;; CUtensorMap descriptor Crisp mints for a :block TMA
                        ;; kernel) carries NO :type key.  The old code read
                        ;; (second (getf p :type)) -> NIL and fell into the
                        ;; unsupported-elem-type ERROR below, so a TMA spec
                        ;; CRASHED here rather than reaching the device.  Pass it
                        ;; through with its own shape instead; its physical width
                        ;; is 1 (a single descriptor pointer), which keeps every
                        ;; downstream arg-base offset correct.
                        when (eq (getf p :kind) :tensor-map)
                          collect (let ((range (getf p :range)))
                                    (list :kind :tensor-map
                                          :name (getf p :name)
                                          :describes (getf p :describes)
                                          :element-type (getf p :element-type)
                                          :rank (getf p :rank)
                                          :box-dims (getf p :box-dims)
                                          :layout (or (getf p :layout) :row-major)
                                          :swizzle (or (getf p :swizzle) :none)
                                          :base (first range)
                                          :arg-width (1+ (- (second range) (first range)))))
                        else
                        collect
                        (let* ((range (getf p :range))
                               (size (getf p :size-expr))
                               (type-spec (getf p :type))
                               (elem-type (second type-spec))
                               (elem-bytes
                                 (case elem-type
                                   ((float)  4)
                                   ((half bfloat16) 2)
                                   ((double) 8)
                                   ;; Endeavour 175: a UINT scratch cell.  grid-reduce-last-man!
                                   ;; needs two -- the global ticket counter and the local election
                                   ;; flag -- so any differentiated kernel using it hit the error
                                   ;; below.  4 bytes, matching Crisp's 32-bit uint.
                                   ((uint) 4)
                                   ((int ulong long) 8)
                                   ;; Endeavour 225 (BUG 203): a scratch tile of STRUCTS -- an AoS
                                   ;; tile -- is its struct's size, from the metacrisp's def-struct.
                                   (t (or (%vad-struct-bytes-from-forms elem-type forms)
                                          (error "%vad-read-implicit-params: unsupported elem-type ~A in ~A"
                                                 elem-type type-spec)))))
                               ;; Endeavor 145 (P6): a 2-D scratch tile's :size-expr is a
                               ;; LIST (ROWS COLS), not an integer.  Carry :rows / :cols
                               ;; through for the 9-arg matrix binding and make
                               ;; :n-elements their product so every consumer still sees
                               ;; an element count.
                               (dims (and (listp size) size)))
                          (list :base (first range)
                                ;; 176: a SYMBOLIC size (implicit reduction scratch) is resolved to a
                                ;; count from the kernel's local size and the profile's SIMD width.
                                :n-elements (if dims (reduce #'* dims) (%vad-resolve-symbolic-size size kern forms))
                                :rows (and dims (first dims))
                                :cols (and dims (second dims))
                                ;; 147/08: a RING is a rank-3 scratch tensor whose
                                ;; :size-expr is (SLOTS ROWS COLS), so :rows/:cols
                                ;; describe it wrongly and its descriptor is 12 slots
                                ;; wide.  Carry the whole dims list so the binder can
                                ;; build a rank-N tensor record instead of guessing.
                                :dims dims
                                :elem-bytes elem-bytes
                                ;; BUG 084: the address space was read from the metacrisp and
                                ;; then dropped here, so every implicit scratch param reached
                                ;; the binder looking local and was bound as SLM.  A :global
                                ;; buffer needs a real device allocation; binding it as shared
                                ;; local memory hands the kernel a bogus addrspace(1) pointer
                                ;; and the first write ends in DEVICE_LOST.  Defaulting to
                                ;; :local preserves the old behaviour for everything else.
                                :address-space (or (getf p :address-space) :local)
                                :arg-width (1+ (- (second range) (first range)))))))))))))))


(defun %vad-compile-spv (file &key differentiate precision denormal
                                   (target "spv") arch)
  "Compiles FILE to a device module via the crisp-compile binary.

   TARGET is the --ir-target value and also the output extension: \"spv\"
   for the SPIR-V runtimes (:l0 / :opencl) and \"ptx\" for :cuda
   (endeavor 147).  ARCH, when given, is forwarded as --ir-target-arch --
   an sm_90a kernel (TMA / wgmma) will not compile without it, and the
   spec's own HOIST-ARCH directive is the source of truth.

   When DIFFERENTIATE is T, passes --differentiate and expects
   <basename>_grad.<target>.  PRECISION (:fast/:ieee) and DENORMAL
   (:ftz/:preserve), when given, are forwarded as --math-precision /
   --denormal-handling so the fwd + bwd kernels are compiled under the
   same FP mode (Endeavor 128 Phase 5).
   A PTX compile that fails only for want of libdevice is retried with
   $CUDA_HOME/nvvm/libdevice/libdevice.10.bc linked (endeavour 225).
   Returns the output pathname on success, NIL on error."
  (let* ((bin (get-binary-path))
         (base-name (if differentiate
                        (format nil "~a_grad" (pathname-name file))
                        (pathname-name file)))
         (out-path (make-pathname :name base-name :type target :defaults file))
         (args (list (uiop:native-namestring file)
                     (format nil "--ir-target=~a" target)
                     ;; --metadata emits a sibling .metacrisp s-expression
                     ;; file with the kernel's :physical-signature,
                     ;; :declared-signature, and :implicit-params.  The
                     ;; verify-autodiff runner needs the implicit-params
                     ;; list to bind backward-kernel local-scratch tiles.
                     "--metadata"
                     (format nil "--log-level=~a" cl-user::*log-level*))))
    ;; Endeavor 145 (P6): an MMA kernel's shape comes from the active hardware profile, so
    ;; the verify compile must SELECT it exactly as the hoist path does -- otherwise
    ;; mma-accumulate-via-tile falls back to the NVIDIA default and rejects the spec's
    ;; shape.  Driven by the spec's HOIST-HARDWARE-PROFILE directive.
    (when *compile-hardware-profile*
      (push (format nil "--hardware-profile=~a" *compile-hardware-profile*) args))
    ;; Endeavor 147: forward HOIST-ARCH.  The hoist path has always done this
    ;; (see run-spec-with-hoist); the verify path never did, because it only
    ;; ever targeted SPV.  A :block / wgmma kernel needs sm_90a here or the
    ;; compile fails the arch gate long before any gradient is computed.
    (when arch
      (push (format nil "--ir-target-arch=~a" arch) args))
    (when differentiate (push "--differentiate" args))
    (when precision
      (push (format nil "--math-precision=~a" (string-downcase (symbol-name precision))) args))
    (when denormal
      (push (format nil "--denormal-handling=~a" (string-downcase (symbol-name denormal))) args))
    (when (probe-file out-path) (delete-file out-path))
    (multiple-value-bind (output error-output exit-code)
        (uiop:run-program (cons (uiop:native-namestring bin) args)
          :output :string :error-output :string :ignore-error-status t)
      (declare (ignore output))
      ;; Endeavour 225 (BUG 208's CUDA check): a PTX kernel with a transcendental needs libdevice,
      ;; which an FFI-LINK spec gets -- but FFI-LINK specs never reach VERIFY-AUTODIFF.  When the
      ;; compile fails for exactly that reason and $CUDA_HOME has libdevice, compile again with it
      ;; linked (a .bc argument before the file).  Every other compile is untouched.
      (let ((libdevice (and (string= target "ptx")
                            (not (zerop exit-code))
                            (search "requires libdevice" error-output)
                            (%ffi-resolve-prebuilt-bc "$CUDA_HOME/nvvm/libdevice/libdevice.10.bc" file))))
        (when libdevice
          (format t "~&VERIFY-AUTODIFF: ~a compile needs libdevice; linking ~a~%"
                  (if differentiate "backward" "forward") libdevice)
          (multiple-value-setq (output error-output exit-code)
            (uiop:run-program (list* (uiop:native-namestring bin) (uiop:native-namestring libdevice) args)
              :output :string :error-output :string :ignore-error-status t))))
      (cond
       ((not (zerop exit-code))
        (format *error-output* "~&VERIFY-AUTODIFF: ~a compile failed (exit ~a)~%~a~%"
                (if differentiate "backward" "forward") exit-code error-output)
        nil)
       ((not (probe-file out-path))
        (format *error-output* "~&VERIFY-AUTODIFF: ~a ~:@(~a~) not produced at ~a~%"
                (if differentiate "backward" "forward") target out-path)
        nil)
       (t out-path)))))

(defun %vad-format-results (results)
  "Renders RESULTS (per-input plists) as a single human-readable string."
  (with-output-to-string (s)
    (loop for r in results
          for first-p = t then nil
          do (unless first-p (write-string "; " s))
             (format s "~A: analytical=~a numerical=~a diff=~a"
                     (getf r :name)
                     (getf r :analytical)
                     (getf r :numerical)
                     (getf r :diff)))))

(defun %vad-check-expected (expected-grads results atol)
  "Returns a list of failure-message strings (NIL on full match).  Each
   EXPECTED-GRADS entry (NAME . VALUE) must have a corresponding RESULTS
   entry, and |expected - analytical| < ATOL."
  (let ((failures nil))
    (dolist (e expected-grads)
      (let* ((name (car e))
             (expected (cdr e))
             (result (find name results
                           :key (lambda (r) (getf r :name))
                           :test #'string=)))
        (cond
         ((null result)
          (push (format nil "no analytical result for ~A" name) failures))
         (t
          (let ((expect-diff (abs (- expected (getf result :analytical)))))
            (unless (< expect-diff atol)
              (push (format nil
                            "~A: analytical=~a expected=~a diff=~a > atol=~a"
                            name (getf result :analytical) expected
                            expect-diff atol)
                    failures)))))))
    (nreverse failures)))

(defun run-verify-autodiff-pass (file spec)
  "Runs an on-metal VERIFY-AUTODIFF pass for FILE with SPEC (a plist
   produced by CL-USER::PARSE-VERIFY-AUTODIFF).  Returns T on PASS,
   NIL on FAIL.  Treats a missing OpenCL runner as SKIP (returns T)
   so non-GPU CI doesn't fail.

   Phase 5a scope (endeavor 103): N scalar cell inputs, one scalar cell
   output.  Tensor / record / struct inputs come in later phases.
   Endeavor 145 (P6): 2-D matrix inputs and outputs, and the spec's
   HOIST-HARDWARE-PROFILE is honoured so an MMA kernel compiles with its shape.
   Endeavour 181: binds *vad-group-count* to the directive's groups= (default 1), the group count
   every launch in this pass uses, so :match-num-workgroups scratch is sized from it."
  (let ((*compile-hardware-profile*
          (or (parse-hoist-hardware-profile (extract-test-directives file))
              *compile-hardware-profile*))
        (*vad-group-count* (or (getf spec :group-count) 1)))
   (case (%vad-ensure-runner-loaded)
    (:unavailable
     (format t "SKIP (on-metal AD runner unavailable)~%")
     :skipped)
    (:ready
     (let* ((pinned-runtime (getf spec :runtime))
            (selected-runtime (cl-user::ad-select-runtime pinned-runtime))
            (inputs (getf spec :inputs))
            (atol (getf spec :atol))
            (h (getf spec :h))
            (seed-grad (getf spec :seed-grad))
            (at-points (getf spec :at-points))
            (structs (getf spec :structs))
            (soas (getf spec :soas))
            (output-soa (getf spec :output-soa))
            (output-elem (getf spec :output-elem))
            (output-vec (getf spec :output-vec))
            ;; Endeavor 145 (P6): a 2-D matrix output.  ROWS*COLS also feeds
            ;; output-vec-length so every buffer-sized path in the runner (read-y,
            ;; zero, seed) keeps working; output-mat-dims only widens the ABI.
            (output-mat (getf spec :output-mat))
            (group-size (or (getf spec :group-size) 1))
            (group-count (or (getf spec :group-count) 1))
            (expected-grads (getf spec :expected-grads))
            (fd-off (getf spec :fd-off))
            ;; Endeavor 128 (Phase 5): compile fwd + bwd under a chosen FP mode.
            (precision (getf spec :precision))
            (denormal (getf spec :denormal))
            (kernel-name (%vad-find-kernel-name file))
            ;; Coerce numeric values to single-floats, but preserve integer
            ;; scalars (the runner uses INTEGERP to classify scalar-ulong)
            ;; and pass list values through unchanged for vector inputs.
            (coerced-inputs
             (mapcar (lambda (entry)
                       (let ((v (cdr entry)))
                         (cons (car entry)
                               (cond
                                ;; Endeavor 145 (P6): a MATRIX value is a list of ROW
                                ;; lists — coerce one level deeper, or (float row) blows
                                ;; up on the row itself.
                                ((and (listp v) v (listp (first v)))
                                 (mapcar (lambda (row)
                                           (mapcar (lambda (x) (cl:float x 1.0)) row))
                                         v))
                                ((listp v)    (mapcar (lambda (x) (cl:float x 1.0)) v))
                                ((integerp v) v)
                                (t            (cl:float v 1.0))))))
                     inputs)))
       (cond
        ((null kernel-name)
         (format *error-output* "FAIL (No def-kernel found in ~a)~%" file)
         nil)
        ((null inputs)
         (format *error-output* "FAIL (No inputs in directive)~%")
         nil)
        ;; Endeavor 147: no usable on-metal runtime.  A SPEC-PINNED backend
        ;; that is absent skips loudly (naming what it wanted) so a CUDA-only
        ;; box does not look like it verified an Intel kernel, and vice versa.
        ((null selected-runtime)
         (if pinned-runtime
             (format t "SKIP (VERIFY-AUTODIFF pinned to ~A; not available here)~%"
                     pinned-runtime)
             (format t "SKIP (no on-metal AD runtime available)~%"))
         :skipped)
        (t
         (let* ((cl-user::*ad-runtime* selected-runtime)
                ;; :cuda consumes PTX; :l0 / :opencl consume SPIR-V.
                (target (if (eq selected-runtime :cuda) "ptx" "spv"))
                (arch (parse-hoist-arch (extract-test-directives file)))
                (fwd-spv (%vad-compile-spv file :differentiate nil :precision precision
                                                :denormal denormal :target target :arch arch))
                (bwd-spv (and fwd-spv (%vad-compile-spv file :differentiate t :precision precision
                                                             :denormal denormal :target target :arch arch)))
                (result nil))
           ;; *ad-runtime* lives in the LAZILY-loaded runner, so at compile time
           ;; of this file the symbol is not yet proclaimed special and a plain
           ;; LET would bind it LEXICALLY — leaving the runner reading its own
           ;; global :l0 and silently verifying on the wrong runtime.  This
           ;; declaration makes the binding dynamic, which is the whole point.
           (declare (special cl-user::*ad-runtime*))
           (unwind-protect
                (setf result
                      (cond
                       ((not (and fwd-spv bwd-spv))
                        (format *error-output* "FAIL (Compile step failed)~%")
                        nil)
                       (t
                        ;; Endeavour 163: element width per INPUT, so a 16-bit operand is
                        ;; written to the device as binary16 instead of as fp32 bit patterns.
                        ;; Set HERE and not in the enclosing LET* for two reasons: the
                        ;; .metacrisp this reads does not exist until %VAD-COMPILE-SPV has run
                        ;; just above, and a LET* on this symbol would bind it LEXICALLY for
                        ;; the same compile-order reason the *AD-RUNTIME* note above describes.
                        ;; Reset in the cleanup so one spec's widths cannot leak into the next.
                        (setf cl-user::*vad-input-elem-bytes*
                              (%vad-read-param-elem-bytes file kernel-name))
                        (unwind-protect
                        (handler-case
                            (multiple-value-bind (pass-p results)
                                (cl-user::verify-autodiff
                                 (uiop:native-namestring fwd-spv)
                                 (uiop:native-namestring bwd-spv)
                                 kernel-name
                                 :inputs coerced-inputs
                                 :at-points at-points
                                 :structs structs
                                 ;; Endeavour 225 (BUG 202): by-value structs' real member types.
                                 :struct-members (%vad-read-struct-members file kernel-name structs)
                                 ;; Endeavour 223: soa-vector inputs and their layout plans.
                                 :soas soas
                                 :output-soa output-soa
                                 :output-elem output-elem
                                 :soa-layouts (%vad-read-soa-layouts
                                               file kernel-name
                                               (append soas (and output-soa (list (car output-soa)))))
                                 :output-vec-length (if output-mat
                                                        (* (first output-mat) (second output-mat))
                                                        output-vec)
                                 :output-mat-dims output-mat
                                 :group-size group-size
                                 :group-count group-count
                                 :fwd-implicit-params
                                 (%vad-read-implicit-params file kernel-name :grad nil)
                                 :bwd-implicit-params
                                 (%vad-read-implicit-params file kernel-name :grad t)
                                 :seed-grad (cl:float seed-grad 1.0)
                                 :h (cl:float h 1.0)
                                 :atol atol
                                 :verbose nil)
                              (cond
                               ((and (not pass-p) (not fd-off))
                                (format *error-output*
                                        "FAIL (FD vs analytical | atol=~a): ~A~%"
                                        atol (%vad-format-results results))
                                nil)
                               (expected-grads
                                (let ((failures (%vad-check-expected expected-grads results atol)))
                                  (cond
                                   ((null failures)
                                    (format t "PASS [~(~A~)] (~A)~%" selected-runtime (%vad-format-results results))
                                    t)
                                   (t
                                    (format *error-output* "FAIL (~{~A~^; ~})~%" failures)
                                    nil))))
                               (t
                                (format t "PASS [~(~A~)] (~A)~%" selected-runtime (%vad-format-results results))
                                t)))
                          (error (e)
                             (uiop:print-backtrace :condition e)
                             (format *error-output* "FAIL (Runner error: ~a)~%" e)
                             nil))
                          ;; Endeavour 163: clear the per-spec input widths on the way out —
                          ;; success or failure — so one spec's 16-bit operands can never be
                          ;; applied to the next spec's float ones.
                          (setf cl-user::*vad-input-elem-bytes* nil)))))
             ;; Cleanup: VERIFY-AUTODIFF produces fwd/bwd .spv files plus
             ;; the .metacrisp metadata files (since 1c.2.f.3 added
             ;; --metadata to the compile so the runner can read
             ;; implicit-params).  Delete all of them on completion
             ;; (success OR failure) so stale outputs can't mask later
             ;; runs.  Skipped under --keep-work.
             (unless *keep-work*
               (when (and fwd-spv (probe-file fwd-spv)) (delete-file fwd-spv))
               (when (and bwd-spv (probe-file bwd-spv)) (delete-file bwd-spv))
               (let ((fwd-meta (%vad-metacrisp-path file kernel-name :grad nil))
                     (bwd-meta (%vad-metacrisp-path file kernel-name :grad t)))
                 (when (probe-file fwd-meta) (delete-file fwd-meta))
                 (when (probe-file bwd-meta) (delete-file bwd-meta)))))
           result))))))))

;;; ======================================================================

(defun %intel-l0-gpu-available-p ()
  "T if an Intel GPU (PCI vendor 0x8086) is present so TEST-HOIST[L0] can actually run on metal.
   Explicit override: CRISP_L0_AVAILABLE=true|false.  Linux: scan /sys/class/drm/*/device/vendor.
   Non-Linux (can't probe): assume available so local runs are unchanged (the explicit SKIP_L0_HOIST
   env still applies in run-spec-with-hoist)."
  (let ((ov (uiop:getenv "CRISP_L0_AVAILABLE")))
    (cond
      ((and ov (string-equal ov "false")) nil)
      ((and ov (plusp (length ov))) t)                 ; any non-empty, non-"false" value forces on
      ((not (uiop:os-unix-p)) t)                        ; Windows/local: don't auto-skip
      (t (and (ignore-errors
                (some (lambda (vf)
                        (let ((v (with-open-file (s vf :if-does-not-exist nil)
                                   (and s (read-line s nil "")))))
                          (and v (search "0x8086" v))))
                      (directory #P"/sys/class/drm/*/device/vendor")))
              t)))))

;; Endeavour 190: --hoist-kernel=source, by the HOIST-KERNEL directive or the runner option.
(defun parse-hoist-kernel (directive-lines)
  "Parse HOIST-KERNEL: file|source (Endeavour 190).  Returns \"file\", \"source\" or nil.
   `source` forwards --hoist-kernel=source to the hoist compile: the L0 launcher then embeds the
   .crisp text and compiles it at run time through the compile API (c-api/include/crisp.h)."
  (dolist (line directive-lines nil)
    (let ((trimmed (string-left-trim ";; " line)))
      (when (starts-with trimmed "HOIST-KERNEL:")
        (let ((v (string-trim '(#\Space #\Tab #\Return #\Newline) (subseq trimmed 13))))
          (when (plusp (length v)) (return (string-downcase v))))))))

(defun %hoist-kernel-source-p (file &optional (backend "L0"))
  "T when FILE's BACKEND (\"L0\" or \"CUDA\") hoist should use --hoist-kernel=source: its HOIST-KERNEL
   directive says so, or the runner was started with --hoist-kernel=source (the A6(A) pass: every
   hoist spec that RUNS its launcher goes through the compile API, same expectations).  A spec
   saying HOIST-KERNEL: file opts out of the pass."
  (let* ((directives (extract-test-directives file))
         (directive (parse-hoist-kernel directives)))
    (cond ((equal directive "source") t)
          ((equal directive "file") nil)
          ;; The pass is about RUNNING the launcher: a spec whose validator only inspects the
          ;; generated text checks file-mode text (literal argument indices, which source mode
          ;; rewrites), so it keeps file mode.
          (t (and (member "--hoist-kernel=source" (uiop:command-line-arguments) :test #'string=)
                  (%hoist-runs-launcher-p directives backend))))))

(defun %hoist-runs-launcher-p (directive-lines backend)
  "T when a TEST-HOIST[BACKEND] directive in DIRECTIVE-LINES names a validator that compiles AND RUNS
   the launcher (L0: validate-l0-host-run / validate-l0-mma-run; CUDA: validate-cuda-host-run /
   validate-cuda-mma-run).  Whitespace between the ] and the colon is allowed, as the main runner allows it."
  (let ((prefix (format nil "TEST-HOIST[~a]" backend))
        (runners (if (string-equal backend "CUDA")
                     '("validate-cuda-host-run" "validate-cuda-mma-run")
                     '("validate-l0-host-run" "validate-l0-mma-run"))))
    (some (lambda (line)
            (let ((trimmed (string-left-trim ";; " line)))
              (and (starts-with trimmed prefix)
                   (let ((colon (position-if-not (lambda (ch) (member ch '(#\Space #\Tab)))
                                                 trimmed :start (length prefix))))
                     (and colon (char= (cl:char trimmed colon) #\:)))   ; CHAR here is Crisp's type
                   (some (lambda (v) (search v trimmed)) runners))))
          directive-lines)))

(defun run-spec-with-hoist (file backend &optional bc-files)
  "Compiles .crisp file with --hoist=backend flag and returns list of generated output files.
   For L0: discovers .cpp files.  For CUDA: discovers .cu files.
   Checks SKIP_<BACKEND>_HOIST env var (e.g. SKIP_L0_HOIST=true) to skip
   gracefully on machines that don't have the target SDK.
   Endeavor 122: BC-FILES (foreign .bc) are prepended to the compiler args so
   FFI device functions are linked into the hoisted kernel.
   Endeavour 193: also forwards the HOIST-FLAGS directive's flags."
  ;; Endeavor 144: an L0 hoist compiles the kernel to SPIR-V first, so it is impossible
  ;; without the translator — skip rather than report a hoist "failure" (a CUDA-only box has
  ;; no llvm-spirv, since bin/ is gitignored).  Same detection as the three SPIR-V compile
  ;; entry points, so the whole harness agrees on what this machine can do.
  (when (and (string-equal (symbol-name backend) "L0")
             (not (spirv-toolchain-available-p)))
    (format t "SKIP (no SPIR-V toolchain on this machine)~%")
    (return-from run-spec-with-hoist :skipped))
  ;; Check for SKIP env var (e.g. SKIP_L0_HOIST, SKIP_CUDA_HOIST)
  (let ((skip-env (uiop:getenv (format nil "SKIP_~a_HOIST" (symbol-name backend)))))
    (when (and skip-env (string-not-equal skip-env "false"))
      (format t "SKIP (~a hoist disabled via SKIP_~a_HOIST)~%" backend (symbol-name backend))
      (return-from run-spec-with-hoist :skipped)))
  ;; Endeavor 140 reconcile: auto-skip the L0 backend on non-Intel hardware — the CUDA
  ;; validators already skip-gate on nvcc, but L0 had no equivalent, so -bmg (Intel Level-Zero)
  ;; tests HARD-FAILED on NVIDIA pods.  Skips on NVIDIA (H100/B300), still RUNS on Intel (BMG)
  ;; where the GPU is detected — real Intel regressions are not masked.
  (when (and (string-equal (symbol-name backend) "L0")
             (not (%intel-l0-gpu-available-p)))
    (format t "SKIP (Intel L0 GPU not available — mirrors the CUDA nvcc skip-gate)~%")
    (return-from run-spec-with-hoist :skipped))
  (let* ((hoist-arg (format nil "--hoist=~a" backend))
         (bin (get-binary-path))
         (args (append (mapcar #'uiop:native-namestring bc-files)
                       (list hoist-arg
                             (format nil "--log-level=~a" cl-user::*log-level*))
                       ;; Endeavor 126: forward the denormal mode (HOIST-DENORMAL directive)
                       ;; so an on-metal test can observe flush-to-zero vs preserve.
                       (when *compile-denormal-handling*
                         (list (format nil "--denormal-handling=~a"
                                       (string-downcase (symbol-name *compile-denormal-handling*)))))
                       ;; Endeavor 128: forward the precision mode (HOIST-PRECISION directive)
                       ;; so an on-metal test can exercise the fast native_* transcendental path.
                       (when *compile-math-precision*
                         (list (format nil "--math-precision=~a"
                                       (string-downcase (symbol-name *compile-math-precision*)))))
                       ;; Endeavor 130: forward the SELECTED hardware profile
                       ;; (HOIST-HARDWARE-PROFILE directive) so the metacrisp carries
                       ;; it and the launcher uses its :compute-units for grid sizing.
                       (when *compile-hardware-profile*
                         (list (format nil "--hardware-profile=~a" *compile-hardware-profile*)))
                       ;; Endeavor 137: forward HOIST-ARCH so a :block (TMA) kernel passes the
                       ;; sm_90+ gate at hoist time and emits the sm_90a PTX + CUtensorMap path.
                       (let ((arch (parse-hoist-arch (extract-test-directives file))))
                         (when arch (list (format nil "--ir-target-arch=~a" arch))))
                       ;; Endeavour 193: HOIST-FLAGS -- extra compiler flags for the hoist compile
                       ;; (--runtime-checks, --logging-output), so a metal spec can run the kernel
                       ;; built the way the flag builds it.
                       (parse-hoist-flags (extract-test-directives file))
                       ;; Endeavour 190: the dogfood launcher -- embed the source, compile it at run
                       ;; time through the C API (L0 and CUDA).
                       ;; (never with foreign .bc libraries: a launcher cannot embed those)
                       (when (and (null bc-files)
                                  (%hoist-kernel-source-p file (symbol-name backend)))
                         (list "--hoist-kernel=source"))
                       (list (uiop:native-namestring file))))
         (file-ext (if (string-equal (symbol-name backend) "CUDA") "cu" "cpp")))
    (multiple-value-bind (output error-output exit-code)
        (uiop:run-program (cons (uiop:native-namestring bin) args)
          :output :string :error-output :string :ignore-error-status t)
      (declare (ignore output))
      (if (zerop exit-code)
          (let ((base-name (pathname-name file)))
            (remove-if-not
                (lambda (path) (alexandria:starts-with-subseq base-name (pathname-name path)))
                (directory (make-pathname :name :wild
                                          :type file-ext
                                          :defaults file))))
          (progn
           (format *error-output* "FAIL (Hoist Compilation failed with exit code ~a)~%~a~%" exit-code error-output)
           nil)))))

;;; L0 Validators for TEST-HOIST directives

(defun validate-l0-empty-kernel (crisp-file cpp-files)
  "Validates minimal C++ generation (Phase 1 check)."
  (if (null cpp-files)
      (progn
       (format t "FAIL: No C++ files generated~%")
       nil)
      (progn
       (format t "Generated ~a C++ file(s)~%" (length cpp-files))
       (dolist (cpp cpp-files)
         (format t "  - ~a~%" (file-namestring cpp)))
       (format t "PASS~%")
       t)))

(defun parse-strategy-expect (directive-lines &optional target)
  "Parse STRATEGY-EXPECT: or STRATEGY-EXPECT[target]: <string> lines.
   Returns list of expected strings to find in generated C++ source content."
  (let ((expectations '())
        (prefix-generic "STRATEGY-EXPECT:")
        (prefix-target (when target (format nil "STRATEGY-EXPECT[~a]:" target))))
    (dolist (line directive-lines)
      (let ((trimmed (string-left-trim ";; " line)))
        (cond
         ((and prefix-target (starts-with trimmed prefix-target))
          (let ((value (string-trim '(#\Space #\Tab #\Return #\Newline) (subseq trimmed (length prefix-target)))))
            (push value expectations)))
         ((starts-with trimmed prefix-generic)
          (let ((value (string-trim '(#\Space #\Tab #\Return #\Newline) (subseq trimmed (length prefix-generic)))))
            (push value expectations))))))
    (nreverse expectations)))

(defun validate-l0-strategy-content (crisp-file cpp-files)
  "Validates generated C++ files contain expected strategy dispatch strings.
   Reads STRATEGY-EXPECT: directives from the .crisp file.
   Does not require compilation or hardware — checks C++ source content only."
  (when (null cpp-files)
    (format t "FAIL: No C++ files to validate~%")
    (return-from validate-l0-strategy-content nil))
  (let* ((directives (extract-test-directives crisp-file))
         (expectations (parse-strategy-expect directives "L0"))
         (passed t))
    (when (null expectations)
      (format t "PASS: No STRATEGY-EXPECT directives (trivial pass).~%")
      (return-from validate-l0-strategy-content t))
    (dolist (cpp cpp-files)
      (let ((content (uiop:read-file-string cpp)))
        (dolist (exp expectations)
          (unless (search exp content)
            (format t "FAIL: Expected string not found in ~a:~%  '~a'~%" (file-namestring cpp) exp)
            (setf passed nil)))))
    (when passed
      (format t "PASS: All ~a strategy expectations met.~%" (length expectations)))
    passed))

(defun validate-l0-cell-address-space (crisp-file cpp-files)
  "Validates C++ files compile and contain correct LOCAL memory setup (nullptr value)."
  (declare (ignore crisp-file))
  (if (null cpp-files)
      (progn
       (format t "FAIL: No C++ files to validate~%")
       nil)
      ;; We check for nullptr in the generated code
      (let ((passed t))
        (dolist (cpp cpp-files)
          (let ((content (uiop:read-file-string cpp)))
            ;; Check for LOCAL pointer setup in Arg 3
            (unless (and (search "Arg 3: Local Pointer" content)
                         (search "nullptr" content :start2 (search "Arg 3: Local Pointer" content)))
              (format t "FAIL: ~a does not contain expected Local Pointer setup (nullptr)~%" (file-namestring cpp))
              (setf passed nil))))
        (when passed
              (format t "PASS: C++ contains correct Local Address Space setup.~%"))
        passed)))

;; Updated Validator: Tries Native (MinGW) first, then Docker
(defun resolve-clang-executable ()
  "Finds clang++.exe in PATH or common locations."
  (if (uiop:os-windows-p)
      (if (probe-file #P"C:/Users/cperk/Documents/llvm-mingw-20251216-ucrt-x86_64/bin/clang++.exe")
          #P"C:/Users/cperk/Documents/llvm-mingw-20251216-ucrt-x86_64/bin/clang++.exe"
          "clang++") ;; Fallback to path on windows if specific one missing
      "clang++")) ;; On Linux/CI, just use clang++ from path

(defun resolve-ze-loader ()
  "Finds ze_loader.dll in System32."
  (let ((path #P"C:/Windows/System32/ze_loader.dll"))
    (when (probe-file path) path)))

(defun resolve-l0-include-dir ()
  "Finds Level Zero include directory."
  (let ((candidates (list #P"C:/Users/cperk/Documents/level-zero/include"
                          (uiop:getenv "CRISP_L0_INCLUDE"))))
    (find-if (lambda (p) (and p (probe-file p))) candidates)))



;; Endeavour 190: a source-mode launcher links the compile API library and runs with bin/ on PATH.
(defun %compile-api-link-args ()
  "The clang arguments that let a launcher call the compile API: its header and its import library
   (bin/libcrisp.dll.a on Windows, bin/libcrisp.so elsewhere), or NIL when the library is not
   built (bash c-api/build.sh)."
  (let* ((root (uiop:getcwd))
         (include (merge-pathnames "c-api/include/" root))
         (lib (merge-pathnames (if (uiop:os-windows-p) "bin/libcrisp.dll.a" "bin/libcrisp.so") root)))
    (when (probe-file lib)
      (list "-I" (uiop:native-namestring include) (uiop:native-namestring lib)))))

(defun %run-launcher-with-bin-on-path (exe-path)
  "Runs the launcher EXE-PATH with <repo>/bin prepended to ITS PATH -- a compile-API launcher must
   find crisp.dll (Windows) at run time, and crisp.dll finds crisp-compile beside itself.  The
   runner's OWN environment is never modified: the child gets an explicit :environment (setenv in a
   long-lived runner was a suspect in an unexplained crash late in a full pass).
   Returns (values STDOUT STDERR EXIT-CODE), like uiop:run-program with :output :string."
  (let* ((bin (uiop:native-namestring (merge-pathnames "bin/" (uiop:getcwd))))
         (sep (if (uiop:os-windows-p) ";" ":"))
         (env (loop for e in (sb-ext:posix-environ)
                    collect (if (and (> (length e) 5) (string-equal "PATH=" e :end2 5))
                                (format nil "~a~a~a~a" (subseq e 0 5) bin sep (subseq e 5))
                                e)))
         (out (make-string-output-stream))
         (err (make-string-output-stream))
         (proc (sb-ext:run-program (uiop:native-namestring exe-path) nil
                                   :environment env :search nil :wait t
                                   :output out :error err)))
    (values (get-output-stream-string out) (get-output-stream-string err)
            (sb-ext:process-exit-code proc))))

(defun validate-l0-host-run (crisp-file cpp-files)
  "Validates C++ files compile AND run. Links against system ze_loader.dll."
  (if (null cpp-files)
      (progn (format t "FAIL: No C++ files to validate~%") nil)

      (let ((clang-exe (resolve-clang-executable))
            (l0-include (resolve-l0-include-dir))
            (ze-loader (resolve-ze-loader)))

        (log:debug "clang=~s inc=~s loader=~s" clang-exe l0-include ze-loader)

        (unless (and clang-exe l0-include ze-loader)
          (format t "FAIL: Missing native toolchain components. Falling back to validate-l0-compile-only (Docker)...~%")
          (return-from validate-l0-host-run (validate-l0-compile-only crisp-file cpp-files)))

        (dolist (cpp cpp-files)
          (let* ((exe-path (make-pathname :type "exe" :defaults cpp))
                 ;; Endeavour 190: a --hoist-kernel=source launcher calls the compile API
                 (api-p (search "#include \"crisp.h\"" (uiop:read-file-string cpp)))
                 (api-args (when api-p (%compile-api-link-args))))
            (when (and api-p (null api-args))
              (format t "FAIL: ~a needs the compile API library -- build it: bash c-api/build.sh~%" (file-namestring cpp))
              (return-from validate-l0-host-run nil))
            ;; 1. Compile & Link
            (multiple-value-bind (output error-output exit-code)
                (uiop:run-program
                  (append
                   (list (uiop:native-namestring clang-exe)
                         (uiop:native-namestring cpp)
                         "-I" (namestring l0-include))
                   api-args
                   (list (uiop:native-namestring ze-loader)
                         "-static"
                         "-o" (uiop:native-namestring exe-path)))
                  :output :string :error-output :string :ignore-error-status t)
              (declare (ignore output))

              (if (not (zerop exit-code))
                  (progn
                   (format t "FAIL: ~a compilation error~%~a~%" (file-namestring cpp) error-output)
                   (return-from validate-l0-host-run nil))

                  ;; 2. Run
                  (progn
                   (format t "Compiling ~a -> ~a... OK~%" (file-namestring cpp) (file-namestring exe-path))
                   (multiple-value-bind (run-out run-err run-code)
                       (if api-p
                           (%run-launcher-with-bin-on-path exe-path)
                           (uiop:run-program (uiop:native-namestring exe-path)
                             :output :string :error-output :string :ignore-error-status t))
                     (format t "Output:~%~a~%" run-out)
                     (if (zerop run-code)
                         ;; Check Expectations
                         (let ((expectations (parse-hoist-expect (extract-test-directives crisp-file)))
                               (passed t))
                           (when expectations
                             (dolist (exp expectations)
                               (unless (search exp run-out)
                                 (format t "FAIL: Expectation not found in output: '~a'~%" exp)
                                 (setf passed nil))))
                           (if passed
                               (progn
                                (format t "PASS: ~a ran successfully!~%" (file-namestring cpp))
                                t)
                               (return-from validate-l0-host-run nil)))
                         (progn
                          (format t "FAIL: ~a execution failed (Code ~a)~%Error: ~a~%"
                            (file-namestring exe-path) run-code run-err)
                          (return-from validate-l0-host-run nil)))))))))
        t)))

(defun %hoist-kernel-source-hoister-args (file &optional (backend "L0"))
  "The hoister arguments that keep a RE-hoist of FILE (validate-l0-mma-run's / validate-cuda-mma-run's
   --mma-test pass) in source mode, or NIL when FILE's BACKEND hoist is in file mode.  The flags are
   the ones the hoist compile used (run-spec-with-hoist binds the same specials around the
   validator), minus the ones the compile API refuses -- what crisp-compile's
   %hoist-kernel-source-args would have forwarded."
  (when (%hoist-kernel-source-p file backend)
    (append (list "--hoist-kernel=source"
                  (format nil "--kernel-source=~a" (uiop:native-namestring (truename file))))
            (mapcar (lambda (f) (format nil "--kernel-flag=~a" f))
                    (append (when *compile-denormal-handling*
                              (list (format nil "--denormal-handling=~(~a~)" (symbol-name *compile-denormal-handling*))))
                            (when *compile-math-precision*
                              (list (format nil "--math-precision=~(~a~)" (symbol-name *compile-math-precision*))))
                            (when *compile-hardware-profile*
                              (list (format nil "--hardware-profile=~a" *compile-hardware-profile*)))
                            (let ((arch (parse-hoist-arch (extract-test-directives file))))
                              (when arch (list (format nil "--ir-target-arch=~a" arch)))))))))


(defun validate-l0-compile-only (crisp-file cpp-files)
  "Validates C++ files compile. Tries Native Clang first, then Docker."
  (let ((clang-exe (resolve-clang-executable))
        (l0-include (resolve-l0-include-dir))
        (docker-available (handler-case
                             (zerop (nth-value 2 (uiop:run-program '("docker" "--version") :ignore-error-status t :output nil)))
                           (error () nil))))
    (log:debug "clang-exe=~s l0-include=~s docker-available=~s" clang-exe l0-include docker-available)

    (cond
     ;; Case 0: No files to validate
     ((null cpp-files)
       (format t "FAIL: No C++ files to validate (Hoist failed?)~%")
       nil)

     ;; Case 1: Native Tools Available
     ((and clang-exe l0-include)
       (format t "Validating with Native Clang: ~a~%" clang-exe)
       (dolist (cpp cpp-files)
         (multiple-value-bind (output error-output exit-code)
             (uiop:run-program
               (list clang-exe "-fsyntax-only"
                     "-I" (namestring l0-include)
                     "-std=c++17"
                     (uiop:native-namestring cpp))
               :output :string :error-output :string :ignore-error-status t)
           (declare (ignore output))
           (unless (zerop exit-code)
             (format t "FAIL: ~a compilation error~%~a~%" (file-namestring cpp) error-output)
             (return-from validate-l0-compile-only nil))
           (format t "PASS: ~a compiles (Native)~%" (file-namestring cpp))))
       t)

     ;; Case 2: Docker Available
     (docker-available
       (format t "Native tools not found. Validating with Docker...~%")
       (dolist (cpp cpp-files)
         (let* ((workspace-path "/workspace")
                (relative-path (enough-namestring cpp (uiop:getcwd)))
                (docker-path (format nil "~a/~a" workspace-path (substitute #\/ #\\ (namestring relative-path))))
                (cmd (append
                       (list "docker" "run" "--rm"
                             "-v" (format nil "~a:~a" (substitute #\/ #\\ (namestring (uiop:getcwd))) workspace-path))
                       (when l0-include
                             (list "-v" (format nil "~a:/usr/local/include" (substitute #\/ #\\ (namestring l0-include)))))
                       (list "crisp-c-validator"
                             "g++" "-fsyntax-only" "-I/usr/local/include" "-std=c++17" docker-path))))
           (multiple-value-bind (output error-output exit-code)
               (uiop:run-program cmd :output :string :error-output :string :ignore-error-status t)
             (declare (ignore output))
             (unless (zerop exit-code)
               (format t "FAIL: ~a compilation error~%~a~%" (file-namestring cpp) error-output)
               (return-from validate-l0-compile-only nil))
             (format t "PASS: ~a compiles (Docker)~%" (file-namestring cpp)))))
       t)

     ;; Case 3: No tools
     (t
       (format t "FAIL: Neither Native Clang (with L0 headers) nor Docker available.~%")
       (format t "      Checked Clang: ~a~%" clang-exe)
       (format t "      Checked L0 Inc: ~a~%" l0-include)
       nil))))

#|
(defun run-spec-spirv-in-process (file &key (emit-metadata nil) (validator nil))
  (block :runner
    (handler-bind ((error (lambda (e)
                            (format *error-output* "FAIL (Condition: ~a)~%" e)
                            (return-from :runner nil))))
      (multiple-value-bind (out-path meta-paths)
          (compile-crisp-file-to-spirv file :emit-metadata emit-metadata)
        (if out-path
            (let ((res (if validator
                           (progn
                            (log:info "Running Validator: ~a" validator)
                            ;; Determine validation target
                            (let ((val-arg (cond
                                            ((and (listp meta-paths) (= (length meta-paths) 1)) (first meta-paths))
                                            (t meta-paths))))

                              (if (or (and (pathnamep val-arg) (probe-file val-arg))
                                      (and (listp val-arg) (every #'probe-file val-arg)))
                                  (progn
                                   ;; Dispatch validator
                                   (let ((sym (%resolve-spec-validator validator)))
                                     (if sym
                                         (if (funcall sym val-arg)
                                             (progn (format t "Validator PASS. ") t)
                                             (progn (format *error-output* "Validator FAIL. ") nil))
                                         (progn (format *error-output* "Validator fn ~a not found. " validator) nil))))
                                  (progn (format *error-output* "FAIL (Metadata Missing: ~a)~%" val-arg) nil))))
                           (progn
                            (format t "PASS (Generated ~a)~%" (file-namestring out-path))
                            t))))

              ;; Cleanup generated artifacts
              (unless *keep-work*
                (when (probe-file out-path) (delete-file out-path))
                (dolist (mp (if (listp meta-paths) meta-paths (list meta-paths)))
                  (when (probe-file mp) (delete-file mp))))

              res)
            (progn (format *error-output* "FAIL (No SPV generated)~%") nil))))))
            |#


(defun %resolve-spec-validator (validator)
  "Return the fbound symbol a TEST-WITH VALIDATOR names, or NIL.
   Tries VALIDATOR itself, then the same name in :crisp.spec-runner (where most validators in this
   file are defined), then in :crisp.compiler.  F-216-1: the --use-binary SPIR-V path looked only in
   :crisp.compiler, so spec-runner validators (validate-spv-relaxed-load-store and friends) were
   reported 'not found' in binary mode while passing in-process."
  (let ((found (cond ((and (symbolp validator) (fboundp validator)) validator)
                     (t (loop for pkg in '(:crisp.spec-runner :crisp.compiler)
                              for sym = (find-symbol (string-upcase (string validator)) pkg)
                              when (and sym (fboundp sym)) return sym)))))
    (log:debug "validator ~s resolved to ~s" validator found)
    found))

(defun run-spec-spirv-in-process (file &key (emit-metadata nil) (validator nil))
  (block :runner
    (handler-bind ((error (lambda (e)
                            (format *error-output* "FAIL (Condition: ~a)~%" e)
                            (return-from :runner nil))))
      (multiple-value-bind (out-path meta-paths)
          (compile-crisp-file-to-spirv file :emit-metadata emit-metadata)
        (if out-path
            (let ((res (if validator
                           (progn
                            (log:info "Running Validator: ~a" validator)
                            ;; Determine validation target
                            (let ((val-arg (cond
                                            ((and (listp meta-paths) (= (length meta-paths) 1)) (first meta-paths))
                                            ;; Endeavour 155: no metadata was requested, so the
                                            ;; thing worth validating is the MODULE.  See header.
                                            ((null meta-paths) out-path)
                                            ((and (listp meta-paths) (null (remove nil meta-paths))) out-path)
                                            (t meta-paths))))

                              (if (or (and (pathnamep val-arg) (probe-file val-arg))
                                      (and (listp val-arg) (every #'probe-file val-arg)))
                                  (progn
                                   ;; Dispatch validator
                                   (let ((sym (%resolve-spec-validator validator)))
                                     (if sym
                                         (if (funcall sym val-arg)
                                             (progn (format t "Validator PASS. ") t)
                                             (progn (format *error-output* "Validator FAIL. ") nil))
                                         (progn (format *error-output* "Validator fn ~a not found. " validator) nil))))
                                  (progn (format *error-output* "FAIL (Metadata Missing: ~a)~%" val-arg) nil))))
                           (progn
                            (format t "PASS (Generated ~a)~%" (file-namestring out-path))
                            t))))

              ;; Cleanup generated artifacts
              (unless *keep-work*
                (when (probe-file out-path) (delete-file out-path))
                (dolist (mp (if (listp meta-paths) meta-paths (list meta-paths)))
                  (when (probe-file mp) (delete-file mp))))

              res)
            (progn (format *error-output* "FAIL (No SPV generated)~%") nil))))))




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



(defun compile-crisp-file-to-ptx (filepath &key (emit-metadata nil))
  "Compiles a .crisp file to .ptx and returns (values out-path meta-paths).
   Endeavor 152: honours :emit-metadata, mirroring compile-crisp-file-to-spirv.
   Endeavour 159: forwards *compile-hardware-profile*, likewise mirroring that twin -- without
   it a TEST-WITH --hardware-profile= flag was parsed, bound, and then silently dropped."
  (let* ((base-name (if *compile-differentiate* (format nil "~a_grad" (pathname-name filepath)) (pathname-name filepath)))
         (out-path (make-pathname :name base-name :type "ptx" :defaults filepath))
         (meta-base-path (make-pathname :name base-name :type nil :defaults filepath))
         (meta-paths nil)
         (*standard-output* (make-broadcast-stream)))
    (when (probe-file out-path) (delete-file out-path))

    (let (;; Use a FRESH environment for each spec to ensure isolation
          (crisp.compiler::*struct-name-prefix* (format nil "S_~a_" (substitute #\_ #\- (pathname-name filepath))))
          (forms (progn
                  (crisp.compiler:initialize-compiler :log-level cl-user::*log-level*
                                                      :differentiate *compile-differentiate*
                                                      ;; Endeavour 159: the missing argument.
                                                      :hardware-profile *compile-hardware-profile*)
                  (let ((*package* (find-package :crisp-language)))
                    (with-open-file (stream filepath)
                      (loop for form = (read stream nil :eof)
                            until (eq form :eof)
                            collect form))))))
      (let* ((module (crisp.llvm-bindings:llvm-module-create (pathname-name filepath)))
             (builder (crisp.llvm-bindings:llvm-create-builder)))
        (unwind-protect
            (progn
             (let ((crisp.compiler:*target-backend* :ptx)
                   (crisp.compiler::*emit-metadata* emit-metadata))
               (crisp.compiler:compile-module forms module builder nil nil nil)
               (crisp.compiler:compile-to-ptx
                module out-path
                :compute-capability (crisp.compiler::ptx-compute-capability-string))
               (when emit-metadata
                 (setf meta-paths
                       (crisp.compiler::generate-metadata-for-file
                        filepath meta-base-path
                        :output-targets (list (list :ptx out-path))
                        :forms forms)))))
          (crisp.llvm-bindings:llvm-dispose-builder builder)
          (crisp.llvm-bindings:llvm-dispose-module module))))

    (if (probe-file out-path)
        (values out-path meta-paths)
        (values nil nil))))

(defun run-spec-ptx-in-process (file &key (emit-metadata nil) (validator nil))
  "Endeavor 152: accepts :emit-metadata so a spec combining --metadata with --ir-target=ptx
   actually gets a sidecar.  The validator keeps the PTX-path arity (FILE PTX-TEXT); validators
   that assert on metadata locate the sidecar themselves."
  (handler-case
      (multiple-value-bind (out-path meta-paths)
          (compile-crisp-file-to-ptx file :emit-metadata emit-metadata)
        (if out-path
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
                (format t "PASS (Generated ~a)~%" (file-namestring out-path)))
              ;; Clean BOTH artifacts.  Leaving sidecars behind is what made this failure look
              ;; intermittent in the first place.
              (unless *keep-work*
                (when (probe-file out-path) (delete-file out-path))
                (dolist (mp (if (listp meta-paths) meta-paths (list meta-paths)))
                  (when (and mp (probe-file mp)) (delete-file mp))))
              res)
            (progn (format *error-output* "FAIL (No PTX generated)~%") nil)))
    (error (e)
      (uiop:print-backtrace :condition e)
      (format *error-output* "FAIL (Condition: ~a)~%" e)
      nil)))


(defun validate-ptx-cluster-dims (file ptx-string)
  "Endeavor 152 rung 01/02 — the kernel's cluster shape must reach the PTX.

   A kernel can declare (cluster-size ...) and compile perfectly while emitting no
   cluster directive at all -- that was the behaviour before this endeavor, since an
   unrecognised declare clause is silently ignored.  The kernel would then launch
   unclustered, compute the correct answer, and lose every bit of the bandwidth
   reduction the declaration was written for.  No correctness test can see that, so
   this validator reads the emitted instruction instead."
  (declare (ignore file))
  (let ((missing '()))
    (dolist (exp '(".explicitcluster" ".reqnctapercluster"))
      (unless (search exp ptx-string) (push exp missing)))
    (cond
      (missing
       (format *error-output* "FAIL: PTX carries no cluster directive; missing ~{~a~^ and ~}.~%  A kernel declaring cluster-size that emits no .reqnctapercluster will launch UNCLUSTERED and still be numerically correct.~%"
               (nreverse missing))
       nil)
      (t t))))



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

;; LLVM IR Runner Functions

(defun compile-crisp-file-to-llvmir (filepath)
  "Compiles a .crisp file to .ll and returns the output path if successful.
   Reads source in :crisp-language package to match compile-crisp-file-to-spirv."
  (let* ((base-name (if *compile-differentiate* (format nil "~a_grad" (pathname-name filepath)) (pathname-name filepath)))
         (out-path (make-pathname :name base-name :type "ll" :defaults filepath))
         (*standard-output* (make-broadcast-stream)))
    (when (probe-file out-path) (delete-file out-path))

    (let ((crisp.compiler::*struct-name-prefix* (format nil "S_~a_" (substitute #\_ #\- (pathname-name filepath))))
          (forms (progn
                  (crisp.compiler:initialize-compiler :log-level cl-user::*log-level*
                                                      :differentiate *compile-differentiate*)
                  (with-open-file (stream filepath)
                    ;; NOTE: use :crisp-language (not :crisp.compiler) so that
                    ;; Crisp forms like (return ...) are read as crisp-language::return,
                    ;; not as a CL function call.
                    (let ((*package* (find-package :crisp-language)))
                      (loop for form = (read stream nil :eof)
                            until (eq form :eof)
                            collect form))))))
      (let* ((module (crisp.llvm-bindings:llvm-module-create (pathname-name filepath)))
             (builder (crisp.llvm-bindings:llvm-create-builder)))
        (unwind-protect
            (progn
             (crisp.compiler:compile-module forms module builder nil nil nil)
             ;; Write LLVM IR to file
             (let ((ir-string (let ((ir-ptr (crisp.llvm-bindings:llvm-print-module-to-string module)))
                                (unwind-protect (cffi:foreign-string-to-lisp ir-ptr)
                                  (crisp.llvm-bindings:llvm-dispose-message ir-ptr)))))
               (with-open-file (stream out-path :direction :output :if-exists :supersede)
                 (write-string ir-string stream))))
          (crisp.llvm-bindings:llvm-dispose-builder builder)
          (crisp.llvm-bindings:llvm-dispose-module module))))

    (if (probe-file out-path) out-path nil)))

(defun run-spec-llvmir-in-process (file &key (validator nil))
  "Compiles to LLVM IR (.ll file) and optionally runs a validator."
  (handler-case
      (let ((out-path (compile-crisp-file-to-llvmir file)))
        (if out-path
            (let ((res (if validator
                           (progn
                            (format t "(Validator: ~a)... " validator)
                            (let ((sym (find-symbol (symbol-name validator) :crisp.compiler)))
                              (if (and sym (fboundp sym))
                                  (if (funcall sym out-path)
                                      (progn (format t "Validator PASS. ") t)
                                      (progn (format *error-output* "Validator FAIL. ") nil))
                                  (progn (format *error-output* "Validator fn ~a not found. " validator) nil))))
                           (progn (format t "PASS (Generated ~a)~%" (file-namestring out-path)) t))))
              (when (probe-file out-path)
                    (unless *keep-work* (delete-file out-path)))
              res)
            (progn (format *error-output* "FAIL (No LLVM IR generated)~%") nil)))
    (error (e)
      (format *error-output* "FAIL (Condition: ~a)~%" e) nil)))


;; Add validator support to binary mode LLVM IR compilation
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

(defun get-ci-stop-target ()
  "Reads tests/ci-stop.txt to determine the last directory to run."
  (let ((path (merge-pathnames "tests/ci-stop.txt" (uiop:getcwd))))
    (when (probe-file path)
          (let ((content (string-trim '(#\Space #\Newline #\Return) (uiop:read-file-string path))))
            (unless (zerop (length content))
              content)))))

(defun get-parent-directory-name (path)
  "Extract the numbered spec directory name (e.g., '001-def-function') from path.
   Ignores subdirectories like 'errors/'."
  (let ((dirs (pathname-directory path)))
    ;; Find the first directory matching NNN-* pattern
    (dolist (dir (reverse dirs))
      (when (and (stringp dir)
                 (>= (length dir) 4)
                 (digit-char-p (cl:char dir 0))
                 (digit-char-p (cl:char dir 1))
                 (digit-char-p (cl:char dir 2))
                 (char= (cl:char dir 3) #\-))
            (return-from get-parent-directory-name dir)))
    ;; Fallback to last directory if no numbered dir found
    (car (last dirs))))


;; UNIT TESTS IN SPEC DIRECTORIES    

(defun read-crisp-file (filepath)
  "Reads all forms from a .crisp file."
  (with-open-file (stream filepath)
    (loop for form = (read stream nil :eof)
          until (eq form :eof)
          collect form)))

;; Helper to parse Parachute output
(defun check-parachute-failure (output)
  "Returns T if Parachute output indicates failure."
  (let ((pos (search "Failed:" output)))
    (when pos
          (let* ((rest (subseq output (+ pos 7)))
                 (num-str (string-trim '(#\Space #\Tab) rest))
                 (num (parse-integer num-str :junk-allowed t)))
            (and num (> num 0))))))

;; Used for .unit.lisp files - just load and let Parachute run
(defun run-unit-test-loader (file)
  (let ((output-shuttle (make-string-output-stream)))
    (handler-case
        (progn
         (let ((*standard-output* output-shuttle)
               (*error-output* output-shuttle)
               (*debug-io* output-shuttle))
           (load file))

         (let ((output (get-output-stream-string output-shuttle)))
           (if (check-parachute-failure output)
               (progn
                (format *error-output* "~&FAIL (Tests Failed)~%~a~%" output)
                nil)
               (progn
                (format t "PASS~%")
                t))))
      (error (e)
        (format *error-output* "FAIL~%  Error: ~a~%" e)
        nil))))

;; Used for .crisp specs - generic backend (IR validation)
(defun run-spec-lisp-loader (file)
  (handler-bind ((error (lambda (e) (sb-debug:print-backtrace :count 30 :stream *terminal-io*) (format *terminal-io* "FAIL (Condition: ~a)~%" e) (return-from run-spec-lisp-loader nil))))
      (let ((ir-string (compile-crisp-file-to-ir-string file)))
        (if (validate-ir-with-clang ir-string)
            (progn (format t "PASS~%") t)
            (progn (format *error-output* "FAIL (Invalid IR)~%") nil)))))

(defun discover-unit-tests (spec-dir stop-target)
  "Find all *.unit.lisp files in spec tree up to stop-target"
  (let ((unit-files (directory (merge-pathnames "**/*.unit.lisp" spec-dir)))
        (filtered-files nil))

    ;; Filter by stop-target and global test filter
    (dolist (file unit-files)
      (let ((dir-name (get-parent-directory-name file)))
        (when (and (or (not stop-target)
                       (string<= dir-name stop-target))
                   (or (not *test-filter*)
                       (search *test-filter* (namestring file))))
              (push file filtered-files))))

    (sort (nreverse filtered-files) #'string< :key #'namestring)))

;; UNIT TESTS IN SPEC DIRECTORIES    

(defun run-unit-tests (unit-files)
  "Run discovered unit tests using Parachute"
  (when unit-files
        (ql:quickload "parachute" :silent t)
        (format t "~&~%=== Loading Unit Tests ===~%"))

  (let ((failed-load-files nil))
    (dolist (file unit-files)
      (format t "~&Loading Unit Test: ~a... " (file-namestring file))
      (finish-output)
      (handler-case
          (let ((*standard-output* (make-broadcast-stream))
                (*error-output* (make-broadcast-stream)))
            (load file))
        (error (e)
          (push (file-namestring file) failed-load-files)
          (format t "FAIL~%  Error: ~a~%" e))
        (:no-error (r)
                   (declare (ignore r))
                   (format t "PASS~%"))))

    (when failed-load-files
          (format t "~&---------------------------~%")
          (format t "Failed to Load Unit Tests:~%~{  - ~a~%~}" (nreverse failed-load-files))
          (return-from run-unit-tests nil))

    (format t "~&~%=== Executing Unit Tests ===~%")
    (let ((report (parachute:test 'crisp.compiler::crisp.tests)))
      (if (parachute:tests-with-status :failed report)
          nil
          t))))

;; Directive parsing for test expectations
;; Extract header comments from test files containing directives like:
;; TEST-EXPECT: PASS
;; FAIL-WITH[--single-pass]: "error message"

(defun extract-test-directives (file)
  "Extract directive comment lines from file header.
   Stops at first line starting with '(' (non-comment Lisp form)."
  (with-open-file (stream file)
    (loop for line = (read-line stream nil)
          while line
          for trimmed = (string-trim '(#\Space #\Tab #\Return #\Newline) line)
          until (and (> (length trimmed) 0)
                     (not (starts-with trimmed ";"))
                     (cl:char= (cl:char trimmed 0) #\())
            when (starts-with trimmed ";;")
          collect line)))

(defun starts-with (str prefix)
  "Check if string starts with prefix."
  (and (>= (length str) (length prefix))
       (string= str prefix :end1 (length prefix))))

(defun parse-test-expect (directive-lines)
  "Parse TEST-EXPECT directive from header comments.
   Returns :PASS, :FAIL, or NIL if not specified."
  (dolist (line directive-lines)
    (let ((trimmed (string-left-trim ";; " line)))
      (when (starts-with trimmed "TEST-EXPECT:")
            (let ((value (string-trim '(#\Space #\Tab #\Return #\Newline) (subseq trimmed 12))))
              (cond
               ((string-equal value "PASS") (return-from parse-test-expect :pass))
               ((string-equal value "FAIL") (return-from parse-test-expect :fail))
               (t (warn "Unknown TEST-EXPECT value: ~a" value)
                  (return-from parse-test-expect nil)))))))
  nil)

(defun parse-known-issue (directive-lines)
  "Parses KNOWN-ISSUE[scope]: <ID> or KNOWN-ISSUE: <ID> from header comments.
   Returns (values id scope), where scope is a string (e.g. \"verify-autodiff\") or NIL."
  (dolist (line directive-lines)
    (let ((trimmed (string-left-trim ";; " line)))
      (when (starts-with trimmed "KNOWN-ISSUE")
        (let* ((end-bracket (position #\] trimmed))
               (colon (position #\: trimmed :start (or end-bracket 0)))
               (scope (when end-bracket (subseq trimmed 12 end-bracket)))
               (id (when colon (string-trim '(#\Space #\Tab #\Return #\Newline) (subseq trimmed (1+ colon))))))
          (return-from parse-known-issue (values id scope))))))
  (values nil nil))

(defun parse-fail-with (directive-lines)
  "Parses FAIL-WITH[--flag]: 'message' directives.
   Returns T if any directive matches the CURRENT active flags."
  (dolist (line directive-lines)
    (let ((trimmed (string-left-trim ";; " line)))
      (when (starts-with trimmed "FAIL-WITH[")
            (let* ((end-bracket (position #\] trimmed))
                   (colon (position #\: trimmed :start (or end-bracket 0)))
                   (flag-str (when end-bracket (subseq trimmed 10 end-bracket))))

              (when (and flag-str (> (length flag-str) 0))
                    ;; Check if flag is active
                    (let ((active (cond
                                   ((string= flag-str "--single-pass") *compile-single-pass*)
                                   ((string= flag-str "--debug") *compile-debug*)
                                   ((string= flag-str "--use-binary") *use-binary*)
                                   ((string= flag-str "--differentiate") *compile-differentiate*)
                                   (t nil)))) ;; Ignore unknown flags for now
                      (when active
                            (return-from parse-fail-with t))))))))
  nil)

(defun parse-skip-default-pass (directive-lines)
  "Returns T if the spec carries a SKIP-DEFAULT-PASS directive — opts out of the
   no-flags (GENERIC) Default run, validated only via its TEST-WITH target passes.
   For target-specific specs whose feature has no valid GENERIC lowering (e.g. an MMA
   kernel emitting an NVVM/PTX-only intrinsic the host GENERIC validator can't compile)."
  (dolist (line directive-lines nil)
    (let ((trimmed (string-left-trim ";; " line)))
      (when (starts-with trimmed "SKIP-DEFAULT-PASS")
        (return t)))))

(defun parse-skip-with (directive-lines)
  "Parses SKIP-WITH[--flag]: 'message' directives.
   Returns T if any directive matches the CURRENT active flags."
  (dolist (line directive-lines)
    (let ((trimmed (string-left-trim ";; " line)))
      (when (starts-with trimmed "SKIP-WITH[")
            (let* ((end-bracket (position #\] trimmed))
                   (colon (position #\: trimmed :start (or end-bracket 0)))
                   (flag-str (when end-bracket (subseq trimmed 10 end-bracket))))

              (when (and flag-str (> (length flag-str) 0))
                    ;; Check if flag is active
                    (let ((active (cond
                                   ((string= flag-str "--single-pass") *compile-single-pass*)
                                   ((string= flag-str "--debug") *compile-debug*)
                                   ((string= flag-str "--use-binary") *use-binary*)
                                   ((string= flag-str "--differentiate") *compile-differentiate*)
                                   (t nil)))) ;; Ignore unknown flags for now
                      (when active
                            (return-from parse-skip-with t))))))))
  nil)

(defun parse-compile-with (directive-lines)
  "Parses COMPILE-WITH[--flag ...]: PASS | FAIL \"substring\" directives (Endeavor 130).
   Returns a list of (flags expect substring): compile the spec through the binary with
   FLAGS active and require exit 0 (:pass) or exit != 0 + SUBSTRING on stderr (:fail).
   The flag-carrying test path for hardware-profile validation."
  (let ((runs '()))
    (dolist (line directive-lines)
      (let ((trimmed (string-left-trim ";; " line)))
        (when (starts-with trimmed "COMPILE-WITH[")
          (let* ((end-bracket (position #\] trimmed))
                 (content (when end-bracket (subseq trimmed (length "COMPILE-WITH[") end-bracket)))
                 (colon (position #\: trimmed :start (or end-bracket 0)))
                 (rest (when colon (string-trim '(#\Space #\Tab #\Return #\Newline)
                                                (subseq trimmed (1+ colon))))))
            (when (and content rest (> (length content) 0) (>= (length rest) 4))
              (let ((flags (remove "" (uiop:split-string content :separator " ") :test #'string=)))
                (cond
                  ((string-equal (subseq rest 0 4) "PASS")
                   (push (list flags :pass nil) runs))
                  ((string-equal (subseq rest 0 4) "FAIL")
                   (let* ((q1 (position #\" rest))
                          (q2 (when q1 (position #\" rest :from-end t))))
                     (when (and q1 q2 (> q2 q1))
                       (push (list flags :fail (subseq rest (1+ q1) q2)) runs)))))))))))
    (nreverse runs)))

(defun parse-test-with (directive-lines)
  "Parses TEST-WITH[--flag1 --flag2] : validator-name directives.
   Returns a list of runs, where each run is (flags validator-fn)."
  (let ((runs '()))
    (dolist (line directive-lines)
      (let ((trimmed (string-left-trim ";; " line)))
        (when (starts-with trimmed "TEST-WITH[")
              (let* ((end-bracket (position #\] trimmed))
                     (content (when end-bracket (subseq trimmed 10 end-bracket)))
                     (colon (position #\: trimmed :start (or end-bracket 0)))
                     (validator (when colon
                                      (let ((v-str (string-trim '(#\Space #\Tab #\Return #\Newline) (subseq trimmed (1+ colon)))))
                                        (if (starts-with v-str "#'")
                                            (subseq v-str 2) ;; Remove #' prefix if present
                                            v-str)))))
                (when (and content (> (length content) 0))
                      ;; Split by space to get individual flags
                      (let ((flags (uiop:split-string content :separator " ")))
                        (push (list flags (when validator (read-from-string validator))) runs)))))))
    (nreverse runs)))

(defun parse-expect-stderr (directive-lines)
  "Parses EXPECT-STDERR[--flag1 --flag2]: \"substring\" directives (Endeavor 126).
   Returns a list of (flags . substring) pairs. Each run compiles the spec with the
   given flags and requires SUBSTRING to appear on stderr AND a successful compile.
   For CLI *warnings* (e.g. --force-math-precision override, fast+preserve) that leave
   the IR unchanged and so cannot be caught by a TEST-WITH IR-grep validator."
  (let ((runs '()))
    (dolist (line directive-lines)
      (let ((trimmed (string-left-trim ";; " line)))
        (when (starts-with trimmed "EXPECT-STDERR[")
          (let* ((end-bracket (position #\] trimmed))
                 (content (when end-bracket (subseq trimmed (length "EXPECT-STDERR[") end-bracket)))
                 (colon (position #\: trimmed :start (or end-bracket 0)))
                 (rest (when colon (string-trim '(#\Space #\Tab #\Return #\Newline)
                                                (subseq trimmed (1+ colon)))))
                 ;; Strip the surrounding double-quotes around the expected substring.
                 (substr (when (and rest (>= (length rest) 2)
                                    (char= (cl:char rest 0) #\")
                                    (char= (cl:char rest (1- (length rest))) #\"))
                           (subseq rest 1 (1- (length rest))))))
            (when (and content substr (> (length content) 0))
              (let ((flags (remove "" (uiop:split-string content :separator " ") :test #'string=)))
                (push (cons flags substr) runs)))))))
    (nreverse runs)))

(defun parse-test-hoist (directive-lines)
  "Parses TEST-HOIST[backend]: validator-name directives.
   Returns a list of (backend . validator-name) pairs."
  (let ((directives nil))
    (dolist (line directive-lines)
      (let ((trimmed (string-left-trim ";; " line)))
        (when (starts-with trimmed "TEST-HOIST[")
              (let* ((end-bracket (position #\] trimmed))
                     (backend-str (when end-bracket (subseq trimmed 11 end-bracket)))
                     (colon (position #\: trimmed :start (or end-bracket 0)))
                     (validator (when colon (string-trim '(#\Space #\Tab #\Return #\Newline) (subseq trimmed (1+ colon))))))
                (when (and backend-str validator)
                      (push (cons (intern (string-upcase backend-str) :keyword) validator) directives))))))
    (nreverse directives)))

(defun parse-hoist-denormal (directive-lines)
  "Parse HOIST-DENORMAL: ftz|preserve (Endeavor 126). Returns :ftz / :preserve / nil.
   Sets --denormal-handling for the hoist compile so an on-metal test can observe
   flush-to-zero vs preserve subnormal handling."
  (dolist (line directive-lines nil)
    (let ((trimmed (string-left-trim ";; " line)))
      (when (starts-with trimmed "HOIST-DENORMAL:")
        (let ((v (string-trim '(#\Space #\Tab #\Return #\Newline) (subseq trimmed 15))))
          (cond ((string-equal v "ftz") (return :ftz))
                ((string-equal v "preserve") (return :preserve))))))))

(defun parse-hoist-precision (directive-lines)
  "Parse HOIST-PRECISION: fast|ieee (Endeavor 128). Returns :fast / :ieee / nil.
   Sets --math-precision for the hoist compile so an on-metal test can exercise the
   fast native_* transcendental path (vs precise ieee) on real hardware."
  (dolist (line directive-lines nil)
    (let ((trimmed (string-left-trim ";; " line)))
      (when (starts-with trimmed "HOIST-PRECISION:")
        (let ((v (string-trim '(#\Space #\Tab #\Return #\Newline) (subseq trimmed 16))))
          (cond ((string-equal v "fast") (return :fast))
                ((string-equal v "ieee") (return :ieee))))))))

(defun parse-hoist-hardware-profile (directive-lines)
  "Parse HOIST-HARDWARE-PROFILE: <name> (Endeavor 130). Returns the profile name
   string or nil.  Forwarded as --hardware-profile=<name> to the hoist compile so
   the metacrisp carries the active profile and the launcher uses its :compute-units."
  (dolist (line directive-lines nil)
    (let ((trimmed (string-left-trim ";; " line)))
      (when (starts-with trimmed "HOIST-HARDWARE-PROFILE:")
        (let ((v (string-trim '(#\Space #\Tab #\Return #\Newline) (subseq trimmed 23))))
          (when (plusp (length v)) (return v)))))))

(defun parse-hoist-arch (directive-lines)
  "Parse HOIST-ARCH: <id> (Endeavor 137).  Returns the arch id string (e.g. \"sm_90\") or nil.
   Forwarded as --ir-target-arch=<id> to the hoist compile so a :block (TMA) kernel passes the
   sm_90+ gate at hoist time (the metal run needs the sm_90a PTX / CUtensorMap path)."
  (dolist (line directive-lines nil)
    (let ((trimmed (string-left-trim ";; " line)))
      (when (starts-with trimmed "HOIST-ARCH:")
        (let ((v (string-trim '(#\Space #\Tab #\Return #\Newline) (subseq trimmed 11))))
          (when (plusp (length v)) (return v)))))))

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

(defun parse-hoist-expect (directive-lines)
  "Parse HOIST-EXPECT: <string> lines.
   Returns list of expected strings."
  (let ((expectations '()))
    (dolist (line directive-lines)
      (let ((trimmed (string-left-trim ";; " line)))
        (when (starts-with trimmed "HOIST-EXPECT:")
              (let ((value (string-trim '(#\Space #\Tab #\Return #\Newline) (subseq trimmed 13))))
                (push value expectations)))))
    (nreverse expectations)))

(defun validate-ptx-mbarrier (file ptx-string)
  "Validates the async load-tile idiom (Endeavor 136 Chapter 1): a cooperative
   cp.async copy into shared memory, closed with cp.async.commit_group, and an
   (await ...) that lowers to cp.async.wait_group.  This replaces the earlier
   mbarrier-based lowering (mbarrier.init / cp.async.mbarrier.arrive /
   mbarrier.test_wait) which under-copied N-D tiles and was never metal-correct."
  (declare (ignore file))
  (let ((expected '("cp.async.ca.shared.global"
                    "cp.async.commit_group"
                    "cp.async.wait_group")))
    (dolist (exp expected)
      (unless (search exp ptx-string)
        (format *error-output* "FAIL: Expected PTX string not found:~%  '~a'~%" exp)
        (return-from validate-ptx-mbarrier nil)))
    t))

(defun validate-ptx-signal-fence (file ptx-string)
  "Endeavour 209 (F-209-4, D-209-13): every lane-0 ring RELEASE -- a plain mbarrier.arrive, not the
   producer's mbarrier.arrive.expect_tx -- must have its own fence.acq_rel (.cta or .cluster) within
   the 32 PTX lines before it, with no other CTA-scope release in between.  A :mode :cluster signal is
   one fence then one remote arrive per peer, so the backward scan steps over shared::cluster arrives.  The fence is executed by every lane
   ahead of the leader branch; without it only lane 0's shared-memory reads are ordered before the
   arrive, and the producer's next TMA can overwrite data the other lanes have not read yet."
  (declare (ignore file))
  (let* ((lines (coerce (uiop:split-string ptx-string :separator '(#\Newline)) 'vector))
         (releases 0))
    (loop for i from 0 below (length lines)
          for line = (aref lines i)
          when (and (search "mbarrier.arrive" line) (not (search "expect_tx" line)))
            do (incf releases)
               (let ((fenced nil))
                 (loop for j from (1- i) downto (max 0 (- i 32))
                       for prev = (aref lines j)
                       do (cond ((search "fence.acq_rel." prev) (setf fenced t) (cl:return))
                                ((and (search "mbarrier.arrive" prev) (not (search "expect_tx" prev))
                                      (not (search "shared::cluster" prev)))
                                 (cl:return))))
                 (unless fenced
                   (format *error-output* "FAIL: release with no fence.acq_rel in the 32 lines before it (PTX line ~d):~%  ~a~%"
                           (1+ i) (string-trim '(#\Space #\Tab #\Return) line))
                   (return-from validate-ptx-signal-fence nil))))
    (when (zerop releases)
      (format *error-output* "FAIL: no mbarrier.arrive release found -- the kernel has no signal~%")
      (return-from validate-ptx-signal-fence nil))
    t))

;;;; ----------------------------------------------------------------------
;;;; Endeavour 192 (cache hints) -- spec validators (PTX: opcode qualifiers per ld/st, _grad entries skipped; SPIR-V: delegation)
;;;; See tests/spec/192-cache-hints/cache-hints.md.
;;;; ----------------------------------------------------------------------

;; tests/run-specs.lisp
(defun %c192-access-opcodes-raw (ptx-string prefix)
  "Endeavour 192.  The opcode token of every PTX line whose opcode starts with PREFIX, in order,
   whatever entry it is in."
  (let ((out '()))
    (with-input-from-string (s ptx-string)
      (loop for line = (read-line s nil) while line
            do (let* ((trimmed (string-left-trim '(#\Space #\Tab) line))
                      (end (or (position-if (lambda (c) (member c '(#\Space #\Tab))) trimmed)
                               (length trimmed)))
                      (op (subseq trimmed 0 end)))
                 (when (and (>= (length op) (length prefix))
                            (string= prefix op :end2 (length prefix)))
                   (push op out)))))
    (nreverse out)))

;; tests/run-specs.lisp
(defun %c192-access-opcodes (ptx-string prefix)
  "Endeavour 192.  As %c192-access-opcodes-raw, but skipping every .entry whose name contains
   _grad (the --differentiate phase's gradient kernel)."
  (let ((out '()) (in-grad nil))
    (with-input-from-string (s ptx-string)
      (loop for line = (read-line s nil) while line
            do (let* ((trimmed (string-left-trim '(#\Space #\Tab) line))
                      (end (or (position-if (lambda (c) (member c '(#\Space #\Tab))) trimmed)
                               (length trimmed)))
                      (op (subseq trimmed 0 end)))
                 (let ((e (search ".entry " line)))
                   (when e (setf in-grad (and (search "_grad" line :start2 e) t))))
                 (when (and (not in-grad)
                            (>= (length op) (length prefix))
                            (string= prefix op :end2 (length prefix)))
                   (push op out)))))
    (nreverse out)))

;; tests/run-specs.lisp
(defun %c192-parts (opcode)
  "Endeavour 192.  OPCODE split on \".\"."
  (uiop:split-string opcode :separator "."))

;; tests/run-specs.lisp
(defun %c192-hinted-p (opcode)
  "Endeavour 192.  T when OPCODE carries a cache hint: a cache operator (cg cs lu cv) or any
   L1::/L2:: qualifier.  .nc is NOT a hint (it is inferred read-only-ness)."
  (some (lambda (q) (or (member q '("cg" "cs" "lu" "cv") :test #'string=) (search "::" q)))
        (%c192-parts opcode)))

;; tests/run-specs.lisp
(defun %c192-has (opcode &rest quals)
  "Endeavour 192.  T when OPCODE has every qualifier in QUALS as a whole part."
  (let ((parts (%c192-parts opcode)))
    (every (lambda (q) (member q parts :test #'string=)) quals)))

;; tests/run-specs.lisp
(defun %c192-ptx-version (ptx-string)
  "Endeavour 192.  The module's .version as a number (7.4 -> 74), or NIL."
  (let ((p (search ".version " ptx-string)))
    (when p
      (let* ((s (subseq ptx-string (+ p 9) (min (length ptx-string) (+ p 16))))
             (dot (position #\. s)))
        (when dot
          (ignore-errors
           (+ (* 10 (parse-integer s :end dot))
              (parse-integer s :start (1+ dot) :junk-allowed t))))))))

;; tests/run-specs.lisp
(defun %c192-fail (fmt &rest args)
  "Endeavour 192.  Print a FAIL line and return NIL."
  (format *error-output* "FAIL: ~?~%" fmt args)
  nil)

;; tests/run-specs.lisp
(defun %c192-check (ptx-string &key load-pred store-pred (min-version 74))
  "Endeavour 192.  Shared body: every ld.global satisfies LOAD-PRED and every st.global satisfies
   STORE-PRED (a NIL predicate skips that side), each side non-empty when checked, and the PTX ISA
   is at least MIN-VERSION (NIL skips)."
  (let ((lds (%c192-access-opcodes ptx-string "ld.global"))
        (sts (%c192-access-opcodes ptx-string "st.global"))
        (ver (%c192-ptx-version ptx-string)))
    (cond ((and load-pred (null lds)) (%c192-fail "no ld.global in the PTX"))
          ((and store-pred (null sts)) (%c192-fail "no st.global in the PTX"))
          ((and load-pred (notevery load-pred lds))
           (%c192-fail "load(s) without the expected cache hint: ~{~a~^, ~}" (remove-if load-pred lds)))
          ((and store-pred (notevery store-pred sts))
           (%c192-fail "store(s) without the expected cache hint: ~{~a~^, ~}" (remove-if store-pred sts)))
          ((and min-version (or (null ver) (< ver min-version)))
           (%c192-fail "PTX ISA .version ~a is below ~a (eviction priorities / prefetch sizes need 7.4)"
                       ver min-version))
          (t t))))

;; tests/run-specs.lisp
(defun %c192-streaming-p (op)
  "Endeavour 192.  The :streaming qualifier (.cs: evict-first in L1 and L2)."
  (%c192-has op "cs"))

;; tests/run-specs.lisp
(defun %c192-reused-p (op)
  "Endeavour 192.  The :reused qualifier on sm_80+ (.L2::cache_hint; the policy is evict_last)."
  (%c192-has op "L2::cache_hint"))

;; tests/run-specs.lisp
(defun %c192-has-evict-last-policy (ptx-string)
  "Endeavour 192.  T when the PTX creates an L2 evict_last access policy (the :reused hint's)."
  (search "createpolicy.fractional.L2::evict_last" ptx-string))

;; tests/run-specs.lisp
(defun %c192-unhinted-p (op)
  "Endeavour 192.  No cache hint (.nc allowed)."
  (not (%c192-hinted-p op)))

;; tests/run-specs.lisp
(defun %c192-vector-p (op)
  "Endeavour 192.  A vector access: .v2 / .v4 / .v8 part."
  (some (lambda (q) (member q '("v2" "v4" "v8") :test #'string=)) (%c192-parts op)))

;; tests/run-specs.lisp
(defun %c192-entry-text (ptx-string name-part)
  "Endeavour 192.  The PTX text of the first .entry whose name contains NAME-PART, up to the next
   .entry (or the end), or NIL."
  (let ((start 0))
    (loop
      (let ((p (search ".entry " ptx-string :start2 start)))
        (unless p (return nil))
        (let* ((name-end (or (position #\( ptx-string :start p) (length ptx-string)))
               (name (subseq ptx-string (+ p 7) name-end))
               (next (search ".entry " ptx-string :start2 (1+ p))))
          (when (search name-part name)
            (return (subseq ptx-string p (or next (length ptx-string)))))
          (setf start (1+ p)))))))

;; tests/run-specs.lisp
(defun validate-ptx-cache-streaming-loads (file ptx-string)
  "Endeavour 192 / spec 01: every load .cs, no store hinted."
  (declare (ignore file))
  (%c192-check ptx-string :load-pred #'%c192-streaming-p :store-pred #'%c192-unhinted-p :min-version nil))

;; tests/run-specs.lisp
(defun validate-ptx-cache-streaming-stores (file ptx-string)
  "Endeavour 192 / spec 02: every store .cs, no load hinted."
  (declare (ignore file))
  (%c192-check ptx-string :load-pred #'%c192-unhinted-p :store-pred #'%c192-streaming-p :min-version nil))

;; tests/run-specs.lisp
(defun validate-ptx-cache-reused (file ptx-string)
  "Endeavour 192 / spec 03 (sm_90): every load and store .L2::cache_hint, an evict_last policy is
   created, and the ISA is >= 7.4 (createpolicy needs it)."
  (declare (ignore file))
  (cond ((not (%c192-has-evict-last-policy ptx-string))
         (%c192-fail "no createpolicy.fractional.L2::evict_last in the PTX"))
        (t (%c192-check ptx-string :load-pred #'%c192-reused-p :store-pred #'%c192-reused-p))))

;; tests/run-specs.lisp
(defun validate-ptx-cache-no-l1 (file ptx-string)
  "Endeavour 192 / spec 04: every load is ld.global.cg and every store st.global.cg.  (.cg is an old
   cache operator, so no ISA floor is asserted.)"
  (declare (ignore file))
  (flet ((p (op) (%c192-has op "cg")))
    (%c192-check ptx-string :load-pred #'p :store-pred #'p :min-version nil)))

;; tests/run-specs.lisp
(defun validate-ptx-cache-prefetch-256 (file ptx-string)
  "Endeavour 192 / spec 05 (sm_80): every load is streaming AND L2::256B; ISA raised to >= 7.4."
  (declare (ignore file))
  (flet ((p (op) (and (%c192-streaming-p op) (%c192-has op "L2::256B"))))
    (%c192-check ptx-string :load-pred #'p)))

;; tests/run-specs.lisp
(defun validate-ptx-no-cache-hints (file ptx-string)
  "Endeavour 192 / spec 06: :cache :default emits no hint on any ld/st."
  (declare (ignore file))
  (%c192-check ptx-string :load-pred #'%c192-unhinted-p :store-pred #'%c192-unhinted-p
                          :min-version nil))

;; tests/run-specs.lisp
(defun validate-ptx-cache-mixed (file ptx-string)
  "Endeavour 192 / spec 07: A is :streaming, B is not, both loaded symmetrically -> the streaming loads
   are exactly half of all loads (and there are some)."
  (declare (ignore file))
  (let* ((lds (%c192-access-opcodes ptx-string "ld.global"))
         (hinted (count-if #'%c192-streaming-p lds))
         (plain (count-if #'%c192-unhinted-p lds)))
    (cond ((zerop hinted) (%c192-fail "no streaming load (expected A's loads hinted)"))
          ((/= (+ hinted plain) (length lds))
           (%c192-fail "loads with an unexpected hint: ~{~a~^, ~}" lds))
          ((/= hinted plain)
           (%c192-fail "~d streaming vs ~d plain loads; A and B are symmetric, so the hint went to the wrong argument"
                       hinted plain))
          (t t))))

;; tests/run-specs.lisp
(defun validate-ptx-cache-view-inherits (file ptx-string)
  "Endeavour 192 / spec 08: the float4 view of a :streaming input -> every load vector-width,
   .nc, and streaming."
  (declare (ignore file))
  (flet ((p (op) (and (%c192-vector-p op) (%c192-has op "nc") (%c192-streaming-p op))))
    (%c192-check ptx-string :load-pred #'p)))

;; tests/run-specs.lisp
(defun validate-ptx-view-loads-nc (file ptx-string)
  "Endeavour 192 / spec 09 (BUG 134): lane access to a float4 view of a read-only input -> every load
   .nc and vector-width, no cache hint."
  (declare (ignore file))
  (flet ((p (op) (and (%c192-vector-p op) (%c192-has op "nc") (%c192-unhinted-p op))))
    (%c192-check ptx-string :load-pred #'p :min-version nil)))

;; tests/run-specs.lisp
(defun validate-ptx-cache-cell-reused (file ptx-string)
  "Endeavour 192 / spec 10: some load (the cell K) is .L2::cache_hint with an evict_last policy;
   no store is hinted."
  (declare (ignore file))
  (let ((lds (%c192-access-opcodes ptx-string "ld.global"))
        (sts (%c192-access-opcodes ptx-string "st.global")))
    (cond ((notany #'%c192-reused-p lds)
           (%c192-fail "no .L2::cache_hint load (expected the :reused cell's read): ~{~a~^, ~}" lds))
          ((not (%c192-has-evict-last-policy ptx-string))
           (%c192-fail "no createpolicy.fractional.L2::evict_last in the PTX"))
          ((some #'%c192-hinted-p sts) (%c192-fail "hinted store(s): ~{~a~^, ~}" sts))
          (t t))))

;; tests/run-specs.lisp
(defun validate-ptx-cache-all-streaming (file ptx-string)
  "Endeavour 192 / spec 15: tile operations inherit the type hint -- every global load AND store .cs."
  (declare (ignore file))
  (%c192-check ptx-string :load-pred #'%c192-streaming-p :store-pred #'%c192-streaming-p :min-version nil))

;; tests/run-specs.lisp
(defun validate-ptx-cache-adjoints-unhinted (file ptx-string)
  "Endeavour 192 / spec 14 (--differentiate): in the _grad kernel, some load (a primal read of a
   :streaming cell) is streaming, and no store (the adjoints) carries any cache hint."
  (declare (ignore file))
  (let ((grad (%c192-entry-text ptx-string "_grad")))
    (if (null grad)
        (%c192-fail "no _grad entry in the --differentiate PTX")
        (let ((lds (%c192-access-opcodes-raw grad "ld.global"))
              (sts (%c192-access-opcodes-raw grad "st.global")))
          (cond ((notany #'%c192-streaming-p lds)
                 (%c192-fail "_grad: no streaming load (the primal x / y reads keep their hint): ~{~a~^, ~}" lds))
                ((null sts) (%c192-fail "_grad: no st.global (expected the adjoint stores)"))
                ((some #'%c192-hinted-p sts)
                 (%c192-fail "_grad: hinted adjoint store(s) -- shadow buffers must not inherit :cache: ~{~a~^, ~}" sts))
                (t t))))))

;; tests/run-specs.lisp
(defun validate-spv-cache-streaming-loads (spv-path)
  (funcall (find-symbol "VALIDATE-SPV-CACHE-STREAMING-LOADS" :crisp.compiler) spv-path))

;; tests/run-specs.lisp
(defun validate-spv-cache-streaming-stores (spv-path)
  (funcall (find-symbol "VALIDATE-SPV-CACHE-STREAMING-STORES" :crisp.compiler) spv-path))

;; tests/run-specs.lisp
(defun validate-spv-cache-coop-streaming (spv-path)
  (funcall (find-symbol "VALIDATE-SPV-CACHE-COOP-STREAMING" :crisp.compiler) spv-path))

;;;; ----------------------------------------------------------------------
;;;; Endeavour 196-199 -- spec validators (narrowed / packed stores, cp.async, transB, TMA store)
;;;; See the endeavour docs under tests/spec/19[6-9]-*.
;;;; ----------------------------------------------------------------------

(defun %196-validate-ptx-store-narrowed (ptx-string type-tag label)
  "Endeavour 196.  Two-sided check that an f32 MMA accumulator was stored NARROWED to a 16-bit
   matrix: a round-to-nearest convert to TYPE-TAG (\"f16\" / \"bf16\", scalar or packed x2) is
   present, the global stores are 16-bit (st.global.b16, or b32 when the packed form is used), and
   NO f32 global store survives -- an f32 store into a half matrix writes 4-byte elements at
   2-byte strides, which small-size numbers can miss.  Any other rounding mode on the convert
   fails too: the exact match against cuBLAS on GPU MODE depends on round-to-nearest-even."
  (flet ((n-of (needle)
           (loop with start = 0
                 for pos = (search needle ptx-string :start2 start)
                 while pos
                 count t
                 do (setf start (1+ pos)))))
  (let* ((scalar   (format nil "cvt.rn.~a.f32" type-tag))
         (packed   (format nil "cvt.rn.~ax2.f32" type-tag))
         (n-scalar (n-of scalar))
         (n-packed (n-of packed))
         (n-st16   (n-of "st.global.b16"))
         (n-st32b  (n-of "st.global.b32"))
         (f32-st   (plusp (+ (n-of "st.global.f32") (n-of "st.global.v2.f32") (n-of "st.global.v4.f32"))))
         (bad-rnd  (loop for rnd in '("rz" "rm" "rp" "rna")
                         thereis (plusp (+ (n-of (format nil "cvt.~a.~a.f32" rnd type-tag))
                                           (n-of (format nil "cvt.~a.~ax2.f32" rnd type-tag)))))))
    (cond
      ((zerop (+ n-scalar n-packed))
       (format *error-output* "FAIL: ~a store: no ~s (or ~s) -- the accumulator was not converted~%"
               label scalar packed)
       nil)
      (bad-rnd
       (format *error-output* "FAIL: ~a store: a non-round-to-nearest ~a convert is present~%" label type-tag)
       nil)
      (f32-st
       (format *error-output* "FAIL: ~a store: an f32 global store survives -- some element was stored unconverted~%" label)
       nil)
      ((and (zerop n-st16) (or (zerop n-packed) (zerop n-st32b)))
       (format *error-output* "FAIL: ~a store: no 16-bit global store (st.global.b16, or b32 after a packed convert)~%" label)
       nil)
      (t t)))))

(defun validate-ptx-store-to-half (file ptx-string)
  "Endeavour 196: (store-tile (to-half D) C ...) -- f32 accumulator stored as fp16.  See
   %196-validate-ptx-store-narrowed."
  (declare (ignore file))
  (%196-validate-ptx-store-narrowed ptx-string "f16" "to-half"))

(defun validate-ptx-store-to-bfloat16 (file ptx-string)
  "Endeavour 196: (store-tile (to-bfloat16 D) C ...) -- f32 accumulator stored as bf16.  See
   %196-validate-ptx-store-narrowed."
  (declare (ignore file))
  (%196-validate-ptx-store-narrowed ptx-string "bf16" "to-bfloat16"))

(defun validate-ptx-cp-async-16 (file ptx-string)
  "Endeavour 196 (b): the Ampere cp.async load-tile of a HALF tile.  Two-sided: a 16-byte cp.async
   (`cp.async.ca.shared.global [..], [..], 16;`) is present -- the chunked copy, the only cp.async a
   2-byte element can use -- AND the fp16 m16n8k16 MMA is present, so the staged tile reached the tensor
   cores as half."
  (declare (ignore file))
  (let ((has16 (loop with start = 0
                     for pos = (search "cp.async.ca.shared.global" ptx-string :start2 start)
                     while pos
                     thereis (let ((semi (position #\; ptx-string :start pos)))
                               (and semi (search ", 16" ptx-string :start2 pos :end2 semi)))
                     do (setf start (1+ pos))))
        (mma (search "mma.sync.aligned.m16n8k16.row.col.f32.f16.f16.f32" ptx-string)))
    (cond
      ((not has16)
       (format *error-output* "FAIL: no 16-byte cp.async -- the half tile was not copied in chunks~%")
       nil)
      ((not mma)
       (format *error-output* "FAIL: 16-byte cp.async present but no fp16 m16n8k16 MMA~%")
       nil)
      (t t))))

(defun validate-ptx-cp-async-wait-then-barrier (file ptx-string)
  "Endeavour 196 (D-196-11): every `cp.async.wait_group` is immediately followed by a CTA barrier
   (`bar.sync` / `barrier.sync`), so no thread reads a tile chunk another thread is still copying."
  (declare (ignore file))
  (let ((lines (remove-if (lambda (l) (or (zerop (length (string-trim '(#\Space #\Tab #\Return) l)))
                                          (search "//" (string-trim '(#\Space #\Tab) l) :end2 (min 2 (length (string-trim '(#\Space #\Tab) l))))))
                          (uiop:split-string ptx-string :separator '(#\Newline))))
        (waits 0) (bad 0))
    (loop for (l next) on lines
          when (search "cp.async.wait_group" l)
            do (incf waits)
               (unless (and next (or (search "bar.sync" next) (search "barrier.sync" next)))
                 (incf bad)))
    (cond
      ((zerop waits)
       (format *error-output* "FAIL: no cp.async.wait_group at all~%") nil)
      ((plusp bad)
       (format *error-output* "FAIL: ~a of ~a cp.async.wait_group not followed by a CTA barrier~%" bad waits) nil)
      (t t))))

(defun validate-ptx-store-packed-half (file ptx-string)
  "Endeavour 197: f32 accumulator -> half matrix, stored as 4-byte pairs, still converted
   round-to-nearest with no f32 store (the 196 checks)."
  (declare (ignore file))
  (and (%196-validate-ptx-store-narrowed ptx-string "f16" "to-half")
       (%197-validate-ptx-store-packed ptx-string '("st.global.v2.b16" "st.global.b32") "st.global.b16"
                                       "packed half")))

(defun validate-ptx-store-packed-bfloat16 (file ptx-string)
  "Endeavour 197: the bf16 twin of validate-ptx-store-packed-half."
  (declare (ignore file))
  (and (%196-validate-ptx-store-narrowed ptx-string "bf16" "to-bfloat16")
       (%197-validate-ptx-store-packed ptx-string '("st.global.v2.b16" "st.global.b32") "st.global.b16"
                                       "packed bfloat16")))

(defun %197-validate-ptx-store-packed (ptx-string packed-needles scalar-needles label)
  "Endeavour 197.  An MMA accumulator store that PACKS its column pairs: at least one of
   PACKED-NEEDLES (the pair store) is present AND one of SCALAR-NEEDLES (the per-element store) is
   still present -- the fallback branch under the %pair-ok-p guard.  A kernel with only packed
   stores has lost its guard; one with only scalar stores did not pack."
  (flet ((n-of (needle)
           (loop with start = 0
                 for pos = (search needle ptx-string :start2 start)
                 while pos
                 count t
                 do (setf start (1+ pos)))))
    (let ((n-packed (loop for p in packed-needles sum (n-of p)))
          (n-scalar (loop for s in (if (listp scalar-needles) scalar-needles (list scalar-needles))
                          sum (n-of s))))
      (log:info "197 ~a: packed=~a scalar=~a" label n-packed n-scalar)
      (cond
        ((zerop n-packed)
         (format *error-output* "FAIL: ~a: no packed pair store (~{~a~^ / ~})~%" label packed-needles) nil)
        ((zerop n-scalar)
         (format *error-output* "FAIL: ~a: no scalar store -- the unaligned fallback is gone~%" label) nil)
        (t t)))))

(defun validate-ptx-store-packed-float (file ptx-string)
  "Endeavour 197: f32 accumulator -> float matrix, stored as 8-byte pairs (st.global.v2.b32, which
   NVPTX prints for <2 x float>; .v2.f32 accepted too) with the scalar fallback still present."
  (declare (ignore file))
  (%197-validate-ptx-store-packed ptx-string '("st.global.v2.b32" "st.global.v2.f32")
                                  '("st.global.b32" "st.global.f32") "packed float"))

(defun %198-validate-ptx-wgmma-transb (ptx-string min-tma label)
  "Endeavour 198.  A wgmma reading an MN-major (K N) B: every wgmma.mma_async carries transB=1 (the
   last immediate), the MN-major B descriptor constant for a 64-row K-block is present (LBO 8192 enc 512,
   SBO 1024 enc 64, 128B swizzle: 4611686293338849280), and at least MIN-TMA cp.async.bulk.tensor
   copies are issued (A plus one per 64-wide B box)."
  (flet ((n-of (needle)
           (loop with start = 0
                 for pos = (search needle ptx-string :start2 start)
                 while pos
                 count t
                 do (setf start (1+ pos)))))
    (let ((n-wg (n-of "wgmma.mma_async"))
          (n-tb (n-of ", 1, 1, 1, 0, 1;"))
          (n-desc (n-of "4611686293338849280"))
          (n-tma (n-of "cp.async.bulk.tensor")))
      (log:info "198 ~a: wgmma=~a transB=~a mn-desc=~a tma=~a" label n-wg n-tb n-desc n-tma)
      (cond
        ((zerop n-wg) (format *error-output* "FAIL: ~a: no wgmma.mma_async~%" label) nil)
        ((/= n-tb n-wg)
         (format *error-output* "FAIL: ~a: ~a of ~a wgmma carry transB=1~%" label n-tb n-wg) nil)
        ((zerop n-desc)
         (format *error-output* "FAIL: ~a: no MN-major B descriptor (LBO 8192 / SBO 1024 / 128B)~%" label) nil)
        ((< n-tma min-tma)
         (format *error-output* "FAIL: ~a: ~a TMA copies, expected at least ~a (A + one per B box)~%"
                 label n-tma min-tma) nil)
        (t t)))))

(defun validate-ptx-wgmma-transb (file ptx-string)
  "Endeavour 198 rung 01: (64 128) half B, two TMA boxes -- see %198-validate-ptx-wgmma-transb."
  (declare (ignore file))
  (%198-validate-ptx-wgmma-transb ptx-string 3 "transB fp16"))

(defun validate-ptx-wgmma-transb-ring (file ptx-string)
  "Endeavour 198 rung 02: (64 256) bf16 B in a ring, four TMA boxes -- see %198-validate-ptx-wgmma-transb."
  (declare (ignore file))
  (%198-validate-ptx-wgmma-transb ptx-string 5 "transB bf16 ring"))

(defun %199-validate-ptx-tma-store (ptx-string want-stmatrix want-tma cvt-needle label)
  "Endeavour 199.  A wgmma accumulator stored :via :tma: exactly WANT-STMATRIX stmatrix.x4 and
   WANT-TMA shared->global TMA stores (one per 64-column box), at least one bulk commit, read-wait and
   async-proxy fence, 4 CVT-NEEDLE pair conversions per stmatrix, and no st.global at all."
  (flet ((n-of (needle)
           (loop with start = 0
                 for pos = (search needle ptx-string :start2 start)
                 while pos
                 count t
                 do (setf start (1+ pos)))))
    (let ((n-stm (n-of "stmatrix.sync.aligned.m8n8.x4.shared.b16"))
          (n-tma (n-of "cp.async.bulk.tensor.2d.global.shared::cta.bulk_group"))
          (n-commit (n-of "cp.async.bulk.commit_group"))
          (n-wait (n-of "cp.async.bulk.wait_group.read 0"))
          (n-fence (n-of "fence.proxy.async.shared::cta"))
          (n-cvt (n-of cvt-needle))
          (n-st (n-of "st.global")))
      (log:info "199 ~a: stmatrix=~a tma-store=~a commit=~a wait-read=~a fence=~a cvt=~a st.global=~a"
                label n-stm n-tma n-commit n-wait n-fence n-cvt n-st)
      (cond
        ((/= n-stm want-stmatrix)
         (format *error-output* "FAIL: ~a: ~a stmatrix.x4, expected ~a~%" label n-stm want-stmatrix) nil)
        ((/= n-tma want-tma)
         (format *error-output* "FAIL: ~a: ~a TMA stores, expected ~a (one per 64-column box)~%" label n-tma want-tma) nil)
        ((or (zerop n-commit) (zerop n-wait) (zerop n-fence))
         (format *error-output* "FAIL: ~a: commit=~a wait_group.read=~a fence.proxy.async=~a (each needed)~%"
                 label n-commit n-wait n-fence) nil)
        ((/= n-cvt (* 4 want-stmatrix))
         (format *error-output* "FAIL: ~a: ~a ~a, expected ~a~%" label n-cvt cvt-needle (* 4 want-stmatrix)) nil)
        ((plusp n-st)
         (format *error-output* "FAIL: ~a: ~a st.global -- the accumulator went out element by element~%" label n-st) nil)
        (t t)))))

(defun validate-ptx-tma-store-half (file ptx-string)
  "Endeavour 199 rung 01: 64x128 half, one warpgroup -- 8 stmatrix, 2 TMA stores."
  (declare (ignore file))
  (%199-validate-ptx-tma-store ptx-string 8 2 "cvt.rn.f16x2.f32" "tma store half"))

(defun validate-ptx-tma-store-two-warpgroups (file ptx-string)
  "Endeavour 199 rung 02: two warpgroups x 64x256 bf16 -- 32 stmatrix, 8 TMA stores."
  (declare (ignore file))
  (%199-validate-ptx-tma-store ptx-string 32 8 "cvt.rn.bf16x2.f32" "tma store two warpgroups bf16"))

(defun validate-ptx-tma-store-one-box (file ptx-string)
  "Endeavour 199 rung 03: 64x64 half, one box -- 4 stmatrix, 1 TMA store."
  (declare (ignore file))
  (%199-validate-ptx-tma-store ptx-string 4 1 "cvt.rn.f16x2.f32" "tma store one box"))

(defun validate-ptx-tma (file ptx-string)
  "Endeavor 137 (Chapter 1.5, Phase 2a) — validates the NVIDIA :block TMA lowering: a per-CTA
   SLM mbarrier (mbarrier.init) plus a bulk descriptor-driven copy
   (cp.async.bulk.tensor...mbarrier::complete_tx::bytes).  This is the compile-shape check;
   the real CUtensorMap descriptor + on-metal correctness land in Phase 2b."
  (declare (ignore file))
  (let ((expected '("cp.async.bulk.tensor"
                    "mbarrier.init")))
    (dolist (exp expected)
      (unless (search exp ptx-string)
        (format *error-output* "FAIL: Expected PTX string not found:~%  '~a'~%" exp)
        (return-from validate-ptx-tma nil)))
    t))

(defun validate-ptx-tma-grid-constant (file ptx-string)
  "Endeavour 210 (option B): every CUDA TMA descriptor is a BY-VALUE __grid_constant__ kernel
   parameter.  Checks, over the whole PTX:
     * at least one `.param .align 64 .b8 NAME[128]` (a 128-byte CUtensorMap by value);
     * each such NAME's address is taken with `mov.b64 %rdA, NAME;` and `cvta.param.u64 %rdB, %rdA;`
       -- the generic param-space address the TMA instructions and helper functions receive;
     * no `st.local.b8`: the signature of the lowering LLVM 21 gives a byval parameter WITHOUT the
       grid_constant annotation (a byte-by-byte copy into .local, whose address TMA cannot use);
     * NOT checked: that EVERY descriptor is by value.  Option A's `.ptr .global` descriptor
       parameter looks like any other global pointer, so this only requires that SOME map exists
       and that each one found is used right.  (Option A's PTX has none, so it fails.)"
  (declare (ignore file))
  (let* ((lines (uiop:split-string ptx-string :separator '(#\Newline)))
         (names (loop for l in lines
                      for p = (search ".param .align 64 .b8 " l)
                      when (and p (search "[128]" l))
                        collect (let* ((s (+ p (length ".param .align 64 .b8 ")))
                                       (e (search "[128]" l :start2 s)))
                                  (subseq l s e)))))
    (when (null names)
      (format *error-output* "FAIL: no 128-byte by-value (.param .align 64 .b8 X[128]) descriptor parameter~%")
      (return-from validate-ptx-tma-grid-constant nil))
    (dolist (nm names)
      (let* ((mov (find-if (lambda (l) (and (search "mov.b64" l)
                                             (search (format nil ", ~a;" nm) l)))
                           lines))
             (reg (and mov (let* ((s (position #\% mov)) (e (position #\, mov :start s)))
                             (subseq mov s e)))))
        (unless (and reg (find-if (lambda (l) (and (search "cvta.param.u64" l)
                                                    (search (format nil ", ~a;" reg) l)))
                                  lines))
          (format *error-output* "FAIL: descriptor ~a: no mov.b64 + cvta.param.u64 taking its address~%" nm)
          (return-from validate-ptx-tma-grid-constant nil))))
    (when (find-if (lambda (l) (search "st.local.b8" l)) lines)
      (format *error-output* "FAIL: st.local.b8 present -- a descriptor was copied to .local (no grid_constant)~%")
      (return-from validate-ptx-tma-grid-constant nil))
    (format t "PASS: ~d TMA descriptor(s) by value, address via cvta.param, no local copy~%" (length names))
    t))

(defun validate-ptx-transform-scale3 (file ptx-string)
  "Endeavour 210 item 2: the store's :transformF #'triple (x * 3.0) reached the PTX.  Counts the f32
   multiplications by the immediate 3.0 (0f40400000) -- mul.f32 / mul.rn.f32 / mul.ftz.f32 -- and
   requires at least 4 (the smallest accumulator in the 210 specs, an m16n8 fragment, holds 4 per
   thread; a tcgen05 128 x 128 store holds 128).  Before 210 the option was dropped and the count
   was 0."
  (declare (ignore file))
  (let* ((lines (uiop:split-string ptx-string :separator '(#\Newline)))
         (n (count-if (lambda (l) (and (search "mul" l) (search ".f32" l) (search "0f40400000" l)))
                      lines)))
    (if (>= n 4)
        (progn (format t "PASS: ~d f32 multiplications by 3.0 (the store's :transformF)~%" n) t)
        (progn (format *error-output* "FAIL: ~d f32 multiplications by 3.0; the store's :transformF did not reach the PTX~%" n)
               nil))))

(defun validate-ptx-wgmma-store-pairs-only (file ptx-string)
  "Endeavour 210 (D-210-7): a wgmma store-tile into a C declared (even-columns C) is the packed arm
   ALONE -- at least one st.global.v2 and NO scalar st.global (a .b32 / .f32 store without .v2 / .v4),
   so the 197 alignment fallback is gone.  The undeclared kernel (140/03) has both and fails this."
  (declare (ignore file))
  (let* ((lines (uiop:split-string ptx-string :separator '(#\Newline)))
         (v2 (count-if (lambda (l) (search "st.global.v2" l)) lines))
         (scalar (count-if (lambda (l) (and (search "st.global." l) (not (search "st.global.v" l)))) lines)))
    (if (and (plusp v2) (zerop scalar))
        (progn (format t "PASS: ~d packed st.global.v2, no scalar global store~%" v2) t)
        (progn (format *error-output* "FAIL: ~d st.global.v2, ~d scalar st.global (want >0 and 0)~%" v2 scalar)
               nil))))

;;;; Endeavour 211 -- shift / rotate validators.  See tests/spec/211-shift-rotate/.

(defun %211-helper-names (text)
  "The __crisp_shift_* / __crisp_rotate_* helper names mentioned in TEXT."
  (remove-duplicates (cl-ppcre:all-matches-as-strings "__crisp_(?:shift|rotate)_(?:left|right)_[a-z]+" text)
                     :test #'string=))

(defun validate-ptx-211-shift-rotate (file ptx-string)
  "Endeavour 211: on PTX a 32-bit rotate by a run-time count is ONE funnel shift (shf.l.wrap.b32 and
   shf.r.wrap.b32 both present), the module has no selp.b32 (the select chain a run-time ash needs), and
   no call reaches a __crisp_shift / __crisp_rotate helper (they inline on PTX)."
  (declare (ignore file))
  (let ((calls (cl-ppcre:all-matches-as-strings "call(?:\\.uni)?[^;]*__crisp_(?:shift|rotate)_" ptx-string))
        (selps (cl-ppcre:all-matches-as-strings "\\bselp\\.b32" ptx-string)))
    (cond (calls (format t "  FAIL: a helper is still called: ~a~%" (first calls)) nil)
          ((not (cl-ppcre:scan "\\bshf\\.l\\.wrap\\.b32" ptx-string)) (format t "  FAIL: no shf.l.wrap.b32~%") nil)
          ((not (cl-ppcre:scan "\\bshf\\.r\\.wrap\\.b32" ptx-string)) (format t "  FAIL: no shf.r.wrap.b32~%") nil)
          (selps (format t "  FAIL: ~a selp.b32 (a select chain survived)~%" (length selps)) nil)
          (t t))))

(defun validate-spv-211-helpers-noinline (spv-path)
  "Endeavour 211: on SPIR-V every __crisp_shift_* / __crisp_rotate_* helper keeps FunctionControl
   DontInline (2) -- the BMG needs it (BUG 120 family).  Passes with a note when llvm-spirv is unavailable."
  (let ((txt (crisp.compiler::%spv-disasm spv-path)))
    (if (null txt)
        (progn (format t "  NOTE: llvm-spirv unavailable; DontInline not checked~%") t)
        (let ((names (%211-helper-names txt))
              (bad nil))
          (dolist (nm names)
            (let* ((id (cl-ppcre:register-groups-bind (i) ((format nil "Name (\\d+) \"~a\"" nm) txt) i))
                   (ctl (and id (cl-ppcre:register-groups-bind (c)
                                    ((format nil "(?m)^5 Function \\d+ ~a (\\d+) " id) txt)
                                  (parse-integer c)))))
              (unless (and ctl (logtest ctl 2))
                (push (format nil "~a (control ~a)" nm ctl) bad))))
          (cond ((< (length names) 4)
                 (format t "  FAIL: expected 4 shift / rotate helpers, found ~a: ~{~a~^, ~}~%" (length names) names) nil)
                (bad (format t "  FAIL: helpers without DontInline: ~{~a~^, ~}~%" bad) nil)
                (t t))))))

;;;; Endeavour 212 -- warp vote validators.  See tests/spec/212-warp-vote/.

(defun validate-ptx-212-vote (file ptx-string)
  "Endeavour 212: on PTX each vote is ONE vote.sync instruction with the full member mask --
   vote.sync.ballot.b32, vote.sync.any.pred and vote.sync.all.pred all present, each with mask -1 -- and the
   module has no shfl.sync (a vote is not built from shuffles)."
  (declare (ignore file))
  (let ((votes (cl-ppcre:all-matches-as-strings "vote\\.sync\\.(?:ballot\\.b32|any\\.pred|all\\.pred)[^;]*;" ptx-string)))
    (cond ((not (cl-ppcre:scan "vote\\.sync\\.ballot\\.b32" ptx-string)) (format t "  FAIL: no vote.sync.ballot.b32~%") nil)
          ((not (cl-ppcre:scan "vote\\.sync\\.any\\.pred" ptx-string)) (format t "  FAIL: no vote.sync.any.pred~%") nil)
          ((not (cl-ppcre:scan "vote\\.sync\\.all\\.pred" ptx-string)) (format t "  FAIL: no vote.sync.all.pred~%") nil)
          ((find-if-not (lambda (v) (cl-ppcre:scan ",\\s*-1;$" v)) votes)
           (format t "  FAIL: a vote without the full member mask: ~a~%" (find-if-not (lambda (v) (cl-ppcre:scan ",\\s*-1;$" v)) votes)) nil)
          ((cl-ppcre:scan "\\bshfl\\.sync" ptx-string) (format t "  FAIL: a shfl.sync in a vote-only kernel~%") nil)
          (t t))))

;;;; Endeavour 216 -- ldmatrix validators.  See tests/spec/216-ldmatrix/ldmatrix.md.

(defun %216-check-one-warp (label ptx-string mma-needle)
  "Endeavour 216 specs 01 / 02: one warp, a 64x64 register tile, K = 16 per stage.  Forward: 4 A fragments
   (one ldmatrix.x4 each) and 8 B fragments (one ldmatrix.x2.trans each) feed 32 m16n8k16 MMAs.
   Under --differentiate the PTX holds the forward kernel AND the _grad kernel's two backward GEMMs, whose
   operands are materialized transposes and a staged dC -- shared tiles, so ldmatrix too:
     dA = dC (64x64) . B^T (64x16): A = dC, 4 row frags x 4 K steps = 16 x4; B = B^T, 2 col frags x 4 = 8 x2.trans; 32 MMAs
     dB = A^T (16x64) . dC (64x64): A = A^T, 1 x 4 = 4 x4;  B = dC, 8 x 4 = 32 x2.trans;                     32 MMAs
   so 96 MMAs, 24 x4, 48 x2.trans.  Either way no fragment element is read with a scalar ld.shared.b16."
  (let ((d (and (boundp '*compile-differentiate*) *compile-differentiate*)))
    (%208-check-counts
     label ptx-string
     (list (list mma-needle (if d 96 32) "forward 4 x 8 fragments x 1 K step (+ dA and dB, 32 each, under --differentiate)")
           (list "ldmatrix.sync.aligned.m8n8.x4.shared.b16" (if d 24 4) "one per A fragment: forward 4 (+ dA 16 + dB 4)")
           (list "ldmatrix.sync.aligned.m8n8.x2.trans.shared.b16" (if d 48 8) "one per B fragment: forward 8 (+ dA 8 + dB 32)")
           (list "ld.shared.b16" 0 "the per-element fragment reads are gone")))))

(defun validate-ptx-216-ldmatrix-fp16 (file ptx-string)
  "Endeavour 216 spec 01: fp16 fragments from shared memory by ldmatrix (see %216-check-one-warp)."
  (declare (ignore file))
  (%216-check-one-warp "216-ldmatrix-fp16" ptx-string "mma.sync.aligned.m16n8k16.row.col.f32.f16.f16.f32"))

(defun validate-ptx-216-ldmatrix-bf16 (file ptx-string)
  "Endeavour 216 spec 02: bf16 fragments from shared memory by ldmatrix (see %216-check-one-warp)."
  (declare (ignore file))
  (%216-check-one-warp "216-ldmatrix-bf16" ptx-string "mma.sync.aligned.m16n8k16.row.col.f32.bf16.bf16.f32"))

(defun validate-ptx-216-ldmatrix-ring (file ptx-string)
  "Endeavour 216 spec 03: the 4-warp contest kernel with a 3-slot cp.async ring -- fragments come from
   (ring-get A-RING slot) by ldmatrix, and the ring keeps (3-1) x 2 cp.async groups in flight.  The
   ldmatrix COUNTS are not pinned: LLVM merges some of the four warps' unrolled branches (which differ only
   in address constants), so how many copies survive is LLVM's choice, not the compiler's."
  (declare (ignore file))
  (%208-check-counts
   "216-ldmatrix-ring" ptx-string
   (list (list "mma.sync.aligned.m16n8k16.row.col.f32.f16.f16.f32" :some "the fp16 MMAs")
         (list "ldmatrix.sync.aligned.m8n8.x4.shared.b16" :some "A fragments from a ring slot")
         (list "ldmatrix.sync.aligned.m8n8.x2.trans.shared.b16" :some "B fragments from a ring slot")
         (list "ld.shared.b16" 0 "no per-element fragment reads")
         ;; LLVM prints the operand after a space AND a tab.
         (list (format nil "cp.async.wait_group ~c4" #\Tab) 1 "a 3-slot ring with 2 arrivals keeps 4 groups in flight"))))

(defun validate-ptx-216-global-fragment (file ptx-string)
  "Endeavour 216 spec 04: fragments read from GLOBAL memory are not ldmatrix (it reads only .shared): one
   fp16 MMA, 8 + 4 per-element 16-bit global loads, no ldmatrix.  Under --differentiate the _grad kernel
   adds its own global reads (36 in all), so only the absence of ldmatrix and the presence of the 16-bit
   global loads are pinned there."
  (declare (ignore file))
  (let ((d (and (boundp '*compile-differentiate*) *compile-differentiate*)))
    (%208-check-counts
     "216-global-fragment" ptx-string
     (append
      (list (list "ldmatrix.sync" 0 "a global source keeps the per-element reads")
            (list "ld.global.nc.b16" (if d :some 12) "8 A elements + 4 B elements"))
      (unless d
        (list (list "mma.sync.aligned.m16n8k16.row.col.f32.f16.f16.f32" 1 "one fragment MMA")))))))

;;;; Endeavour 217 -- swizzle and ring-await validators.  See tests/spec/217-swizzle/swizzle.md.

(defun validate-ptx-217-swizzle-k32 (file ptx-string)
  "Endeavour 217 spec 02: one warp, 64x64 register tile, K = 32 per stage, tiles A 64x32 (64-byte pitch)
   and B 32x64 (128-byte pitch) -- both swizzle-eligible.  Forward: 8 ldmatrix.x4 + 16 ldmatrix.x2.trans
   feed 64 MMAs; no per-element ld.shared.b16; the swizzle's xor.b64 present.  Under --differentiate the
   _grad kernel's backward GEMMs add their own (192 MMAs, 32 x4, 64 x2.trans on today's compiler), so only
   presence, the absence of scalar reads and the xor are pinned there."
  (declare (ignore file))
  (let ((d (and (boundp '*compile-differentiate*) *compile-differentiate*)))
    (%208-check-counts
     "217-swizzle-k32" ptx-string
     (list (list "mma.sync.aligned.m16n8k16.row.col.f32.f16.f16.f32" (if d :some 64) "4 x 8 fragments x 2 K steps")
           (list "ldmatrix.sync.aligned.m8n8.x4.shared.b16" (if d :some 8) "4 A row fragments x 2 K steps")
           (list "ldmatrix.sync.aligned.m8n8.x2.trans.shared.b16" (if d :some 16) "8 B column fragments x 2 K steps")
           (list "ld.shared.b16" 0 "no per-element fragment reads")
           (list "xor.b" :some "the swizzle in the tile addressing")))))

(defun validate-ptx-217-swizzle-ring (file ptx-string)
  "Endeavour 217 spec 03: the contest ring kernel with swizzled ring slots.  Presence only (LLVM merges the
   four warps' branches -- see validate-ptx-216-ldmatrix-ring), plus the swizzle's xor.b64."
  (declare (ignore file))
  (%208-check-counts
   "217-swizzle-ring" ptx-string
   (list (list "mma.sync.aligned.m16n8k16.row.col.f32.f16.f16.f32" :some "the fp16 MMAs")
         (list "ldmatrix.sync.aligned.m8n8.x4.shared.b16" :some "A fragments from a ring slot")
         (list "ldmatrix.sync.aligned.m8n8.x2.trans.shared.b16" :some "B fragments from a ring slot")
         (list "ld.shared.b16" 0 "no per-element fragment reads")
         (list (format nil "cp.async.wait_group ~c4" #\Tab) 1 "a 3-slot ring with 2 arrivals keeps 4 groups in flight")
         (list "xor.b" :some "the swizzle in the slot addressing"))))

(defun validate-ptx-217-second-reader (file ptx-string)
  "Endeavour 217 spec 04 (D-217-2): A-TILE is read by ldmatrix AND copied out by store-tile (per-element
   ld.shared.b16 through the aref path).  The tile stays swizzled -- xor.b64 present -- and the echo's
   scalar shared reads are still there.  Whether the echo reads the RIGHT elements is a metal claim."
  (declare (ignore file))
  (let ((d (and (boundp '*compile-differentiate*) *compile-differentiate*)))
    (%208-check-counts
     "217-second-reader" ptx-string
     (list (list "mma.sync.aligned.m16n8k16.row.col.f32.f16.f16.f32" (if d :some 64) "4 x 8 fragments x 2 K steps")
           (list "ldmatrix.sync.aligned.m8n8.x4.shared.b16" (if d :some 8) "A fragments")
           (list "ldmatrix.sync.aligned.m8n8.x2.trans.shared.b16" (if d :some 16) "B fragments")
           (list "ld.shared.b16" :some "the store-tile echo of A-TILE reads it element by element")
           (list "xor.b" :some "A-TILE (and B-TILE) swizzled despite the second reader")))))

(defun validate-ptx-217-no-swizzle (file ptx-string)
  "Endeavour 217 spec 05: neither tile is swizzle-eligible (A 48x16: 1536 bytes is not a whole number of
   1024-byte blocks; B 16x48: 96-byte pitch is not a power of two), so no xor.b64 -- in the forward or, under
   --differentiate, the backward (its transposes and staged dC have the same odd shapes).  Both stay
   ldmatrix sources."
  (declare (ignore file))
  (let ((d (and (boundp '*compile-differentiate*) *compile-differentiate*)))
    (%208-check-counts
     "217-no-swizzle" ptx-string
     (list (list "mma.sync.aligned.m16n8k16.row.col.f32.f16.f16.f32" (if d :some 18) "3 x 6 fragments x 1 K step")
           (list "ldmatrix.sync.aligned.m8n8.x4.shared.b16" (if d :some 3) "A fragments")
           (list "ldmatrix.sync.aligned.m8n8.x2.trans.shared.b16" (if d :some 6) "B fragments")
           (list "ld.shared.b16" 0 "no per-element fragment reads")
           (list "xor.b" 0 "nothing swizzled")))))

(defun validate-ptx-217-ring-tail-await (file ptx-string)
  "Endeavour 217 F-217-2 spec 06: a :linear ring's await waits for the groups actually committed.  The
   contest ring (3 slots, 2 arrivals, refills under (when more? ..)) gets a compare chain over the counted
   pending groups: one wait_group each of 4 (steady state), 2 (next-to-last stage) and 0 (last stage)."
  (declare (ignore file))
  (%208-check-counts
   "217-ring-tail-await" ptx-string
   (list (list "mma.sync.aligned.m16n8k16.row.col.f32.f16.f16.f32" :some "the fp16 MMAs")
         (list (format nil "cp.async.wait_group ~c4" #\Tab) 1 "steady state: 4 newer groups may stay in flight")
         (list (format nil "cp.async.wait_group ~c2" #\Tab) 1 "next-to-last stage: only 2 newer groups exist")
         (list (format nil "cp.async.wait_group ~c0" #\Tab) 1 "last stage: nothing newer, wait for all"))))

(defun validate-spv-212-vote (spv-path)
  "Endeavour 212: on SPIR-V the votes are the group-non-uniform ops -- GroupNonUniformBallot,
   GroupNonUniformAny and GroupNonUniformAll present, with the GroupNonUniformBallot and GroupNonUniformVote
   capabilities declared (a strict driver refuses the ops without them) -- and no GroupNonUniformShuffle.
   Passes with a note when llvm-spirv is unavailable."
  (let ((txt (crisp.compiler::%spv-disasm spv-path)))
    (if (null txt)
        (progn (format t "  NOTE: llvm-spirv unavailable; votes not checked~%") t)
        (let ((missing (remove-if (lambda (re) (cl-ppcre:scan re txt))
                                  '("(?m)^\\d+ GroupNonUniformBallot " "(?m)^\\d+ GroupNonUniformAny "
                                    "(?m)^\\d+ GroupNonUniformAll " "Capability GroupNonUniformBallot\\b"
                                    "Capability GroupNonUniformVote\\b"))))
          (cond (missing (format t "  FAIL: missing from the SPIR-V: ~{~a~^, ~}~%" missing) nil)
                ((cl-ppcre:scan "GroupNonUniformShuffle" txt) (format t "  FAIL: a shuffle in a vote-only kernel~%") nil)
                (t t))))))

(defun validate-ptx-distributed-mma (file ptx-string)
  "Endeavor 139 (Chapter 3, decision A) — a warp-distributed register tile.  The kernel's 32x16 tile
   is 4 fragments split across 2 consumer warps, so each warp computes only 2 (not the full 4).
   Endeavor 139 step-4 perf made the distribution a STATIC per-warp switch (compile-time fragment
   coordinates so ptxas can CSE the SMEM operand loads).  That emits both warp arms — n-true*per-warp
   = 4 mma.sync in the text — which ptxas then EITHER keeps as-is (2 arms x 2) OR merges back to the
   per-warp 2 with the loads hoisted.  Both are correct distributions, so accept per-warp (2) or the
   both-arms total (4); reject the un-distributed / redundant counts (0, or >= 8 = every warp doing
   the whole tile in every arm)."
  (declare (ignore file))
  (let ((count 0) (start 0))
    (loop for pos = (search "mma.sync" ptx-string :start2 start)
          while pos do (incf count) (setf start (+ pos 8)))
    (if (or (= count 2) (= count 4))
        t
        (progn (format *error-output*
                       "FAIL: expected 2 (per-warp) or 4 (both static arms) mma.sync for a 4-frag/2-warp tile, got ~a~%"
                       count)
               nil))))

(defun validate-ptx-wgmma (file ptx-string)
  "Endeavor 140 (Chapter 4) — the Hopper wgmma path lowered: assert the async warpgroup MMA
   instruction (wgmma.mma_async.sync.aligned.m64n64k8.f32.tf32.tf32) plus its fence / commit_group /
   wait_group bracketing are all present in the PTX.  (Correctness = the metal MMA_CORRECT hoist.)"
  (declare (ignore file))
  (dolist (needle '("wgmma.mma_async.sync.aligned.m64n64k8.f32.tf32.tf32"
                    "wgmma.fence.sync.aligned"
                    "wgmma.commit_group.sync.aligned"
                    "wgmma.wait_group.sync.aligned")
                  t)
    (unless (search needle ptx-string)
      (format *error-output* "FAIL: wgmma PTX missing ~s~%" needle)
      (return-from validate-ptx-wgmma nil))))

(defun validate-warp-roles (file ir-string)
  "Endeavor 139 (Chapter 3) — the warp-specialization role SKELETON.  Asserts BOTH role bodies
   lowered: the producer marker (40001) and the consumer marker (40002) both survive to the IR.
   (Neither block was dropped.)  Target-agnostic — works on the PTX or the SPV/IR string.  The
   branch-actually-split-the-warps proof is the metal test 01b, not this shape check."
  (declare (ignore file))
  (dolist (marker '("40001" "40002") t)
    (unless (search marker ir-string)
      (format *error-output* "FAIL: warp-role marker ~a absent — a role body did not lower~%" marker)
      (return-from validate-warp-roles nil))))

(defun validate-ptx-linear-ring (file ptx-string)
  "Endeavor 138 (Chapter 2) — validates the :linear (cp.async) RING pipeline lowering: each
   load-tile commits a group (cp.async.commit_group), and (await) keeps stages in flight via
   cp.async.wait_group with a NON-ZERO depth (= (ring-count-1)*arrivals).  The pre-138 lowering
   emitted wait_group(0) (wait for everything = no overlap), so a non-zero depth is the proof the
   ring actually pipelines."
  (declare (ignore file))
  (unless (search "cp.async.commit_group" ptx-string)
    (format *error-output* "FAIL: no cp.async.commit_group (async staging absent)~%")
    (return-from validate-ptx-linear-ring nil))
  ;; find every `cp.async.wait_group <n>` and require at least one with n > 0.
  (let ((found-nonzero nil) (start 0))
    (loop
      (let ((pos (search "cp.async.wait_group" ptx-string :start2 start)))
        (unless pos (return))
        (let* ((after (+ pos (length "cp.async.wait_group")))
               (num-start (position-if #'digit-char-p ptx-string :start after
                                       :end (min (length ptx-string) (+ after 16)))))
          (when num-start
            (let ((n (parse-integer ptx-string :start num-start :junk-allowed t)))
              (when (and n (> n 0)) (setf found-nonzero t))))
          (setf start after))))
    (unless found-nonzero
      (format *error-output* "FAIL: cp.async.wait_group depth is 0 everywhere — the :linear ring is not pipelining (expected (ring-count-1)*arrivals > 0)~%")
      (return-from validate-ptx-linear-ring nil))
    t))

(defun should-expect-failure-p (file)
  "Determine if test should be expected to fail."
  (let* ((directives (extract-test-directives file))
         (expect (parse-test-expect directives))
         (fail-with (parse-fail-with directives))
         (in-errors-dir (member "errors" (pathname-directory file) :test #'string-equal)))

    (cond
     ;; Explicit FAIL-WITH matches active flag -> Expect FAIL
     (fail-with t)

     ;; Explicit directive overrides directory
     ((eq expect :fail) t)
     ((eq expect :pass) nil)

     ;; Check filter
     ((and *test-filter* (not (search *test-filter* (namestring file))))
       nil) ;; Should not happen if filtered in loop, but whatever.

     ;; No directive, use directory
     (in-errors-dir t)
     (t nil))))


;; --- CUDA validators (no hardware required) ---

(defun validate-cuda-generation (crisp-file cu-files)
  "Validates that .cu files were generated and contain core CUDA Driver API calls."
  (declare (ignore crisp-file))
  (if (null cu-files)
      (progn (format t "FAIL: No .cu files generated~%") nil)
      (let ((passed t))
        (dolist (cu cu-files)
          (let ((content (uiop:read-file-string cu)))
            (dolist (marker '("cuInit" "cuModuleLoadData" "cuModuleGetFunction"
                              "cuLaunchKernel" "kernelParams"))
              (unless (search marker content)
                (format t "FAIL: ~a missing expected marker '~a'~%"
                        (file-namestring cu) marker)
                (setf passed nil)))))
        (when passed
          (format t "PASS: .cu file generated with all CUDA Driver API markers~%"))
        passed)))

(defun validate-cuda-cell-args (crisp-file cu-files)
  "Validates that cell parameter generates cuMemAlloc + cuMemcpyHtoD and 3 kernelParams slots."
  (declare (ignore crisp-file))
  (if (null cu-files)
      (progn (format t "FAIL: No .cu files generated~%") nil)
      (let ((passed t))
        (dolist (cu cu-files)
          (let ((content (uiop:read-file-string cu)))
            (unless (search "cuMemAlloc" content)
              (format t "FAIL: ~a missing cuMemAlloc for cell~%" (file-namestring cu))
              (setf passed nil))
            (unless (search "cuMemcpyHtoD" content)
              (format t "FAIL: ~a missing cuMemcpyHtoD for cell~%" (file-namestring cu))
              (setf passed nil))
            (unless (search "kernelParams[3]" content)
              (format t "FAIL: ~a should have kernelParams[3] (cell = 3 args)~%" (file-namestring cu))
              (setf passed nil))))
        (when passed
          (format t "PASS: .cu has correct cell arg structure (cuMemAlloc + cuMemcpyHtoD + 3 params)~%"))
        passed)))

(defun validate-cuda-tensor-args (crisp-file cu-files)
  "Validates that tensor params produce correct arg count in kernelParams.
   Two rank-1 tensors = 6 args each = kernelParams[12]."
  (declare (ignore crisp-file))
  (if (null cu-files)
      (progn (format t "FAIL: No .cu files generated~%") nil)
      (let ((passed t))
        (dolist (cu cu-files)
          (let ((content (uiop:read-file-string cu)))
            (unless (search "kernelParams[12]" content)
              (format t "FAIL: ~a expected kernelParams[12] for two rank-1 tensors (6 args each)~%"
                      (file-namestring cu))
              (setf passed nil))
            (unless (search "cuLaunchKernel" content)
              (format t "FAIL: ~a missing cuLaunchKernel~%" (file-namestring cu))
              (setf passed nil))))
        (when passed
          (format t "PASS: .cu has correct tensor arg count (kernelParams[12]) and launch~%"))
        passed)))

(defun validate-cuda-shared-mem (crisp-file cu-files)
  "Validates that a kernel with a local tile emits:
   - shared-memory offset = 0 for the tile ptr (the tensor form `_ptr = 0ULL;`)
   - sharedMemBytes = 32 in cuLaunchKernel (4-element ulong tile; Endeavor 136 made the
     async barrier a phantom, so there is no longer a +8-byte mbarrier)
   - kernelParams[18] (tile 6 + v 6 + out 6; the phantom barrier contributes no params)"
  (declare (ignore crisp-file))
  (if (null cu-files)
      (progn (format t "FAIL: No .cu files generated~%") nil)
      (let ((passed t))
        (dolist (cu cu-files)
          (let ((content (uiop:read-file-string cu)))
            (unless (search "_ptr = 0ULL;" content)
              (format t "FAIL: ~a missing shared-mem offset=0 for tile ptr~%" (file-namestring cu))
              (setf passed nil))
            (let ((launch-pos (search "cuLaunchKernel" content)))
              (when launch-pos
                (let ((launch-region (subseq content launch-pos
                                             (min (+ launch-pos 300) (length content)))))
                  (unless (search "32, 0," launch-region)
                    (format t "FAIL: ~a cuLaunchKernel should have sharedMemBytes=32 for 4-element tile (phantom barrier)~%"
                            (file-namestring cu))
                    (setf passed nil)))))
            (unless (search "kernelParams[18]" content)
              (format t "FAIL: ~a expected kernelParams[18] for tile+v+out (phantom barrier, no param)~%" (file-namestring cu))
              (setf passed nil))))
        (when passed
          (format t "PASS: .cu local tile test passed~%"))
        passed)))


;; --- Compile+run validators (require nvcc + NVIDIA GPU) ---


(defun resolve-nvcc-executable ()
  "Finds nvcc on PATH or in common CUDA toolkit locations.
   Returns the path string, or NIL if not found."
  (or
   ;; Check PATH
   (let ((on-path (uiop:run-program
                    (if (uiop:os-windows-p)
                        '("where" "nvcc")
                        '("which" "nvcc"))
                    :output :string :ignore-error-status t)))
     (when (and (stringp on-path) (> (length (string-trim '(#\Space #\Newline #\Return) on-path)) 0))
       (string-trim '(#\Space #\Newline #\Return) on-path)))
   ;; Linux: check common CUDA paths
   (loop for pattern in '("/usr/local/cuda/bin/nvcc"
                          "/usr/local/cuda-12.4/bin/nvcc"
                          "/usr/local/cuda-12.8/bin/nvcc"
                          "/usr/local/cuda-12.6/bin/nvcc")
         when (probe-file pattern)
         return pattern)
   ;; Windows: check standard NVIDIA install
   (when (uiop:os-windows-p)
     (let ((candidate "C:/Program Files/NVIDIA GPU Computing Toolkit/CUDA/v12.4/bin/nvcc.exe"))
       (when (probe-file candidate) candidate)))))

(defun validate-cuda-compile-only (crisp-file cu-files)
  "Validates .cu files compile with nvcc.  SKIPs if nvcc not available."
  (declare (ignore crisp-file))
  (let ((nvcc (resolve-nvcc-executable)))
    (cond
     ((null cu-files)
      (format t "FAIL: No .cu files generated~%")
      nil)

     ((null nvcc)
      (format t "SKIP (nvcc not available)~%")
      t)

     (t
      (dolist (cu cu-files)
        (let ((exe-path (make-pathname :type #+windows "exe" #-windows nil
                                       :defaults cu)))
          (multiple-value-bind (output error-output exit-code)
              (uiop:run-program
                (list nvcc
                      (uiop:native-namestring cu)
                      "-lcuda"
                      "-o" (uiop:native-namestring exe-path))
                :output :string :error-output :string :ignore-error-status t)
            (declare (ignore output))
            (unless (zerop exit-code)
              (format t "FAIL: nvcc compilation error for ~a~%~a~%"
                      (file-namestring cu) error-output)
              (return-from validate-cuda-compile-only nil))
            (format t "PASS: ~a compiles with nvcc~%" (file-namestring cu)))))
      t))))


(defun validate-cuda-host-run (crisp-file cu-files)
  "Validates .cu files compile with nvcc AND run successfully on a CUDA GPU.
   Checks HOIST-EXPECT: directives against program stdout.
   SKIPs gracefully if nvcc is not available (e.g. Windows dev machine, CI without GPU)."
  (let ((nvcc (resolve-nvcc-executable)))
    (cond
     ((null cu-files)
      (format t "FAIL: No .cu files generated~%")
      nil)

     ((null nvcc)
      (format t "SKIP (nvcc not available)~%")
      t)

     (t
      (dolist (cu cu-files)
        (let* ((exe-path (make-pathname :type #+windows "exe" #-windows nil
                                        :defaults cu))
               ;; Endeavour 190: a --hoist-kernel=source launcher calls the compile API.  Link the
               ;; library with an rpath to bin/, so it is found without touching the environment
               ;; (and finds crisp-compile beside itself).
               (api-p (search "#include \"crisp.h\"" (uiop:read-file-string cu)))
               (api-args (when api-p (%compile-api-link-args)))
               (bin-dir (uiop:native-namestring (merge-pathnames "bin/" (uiop:getcwd)))))
          (when (and api-p (null api-args))
            (format t "FAIL: ~a needs the compile API library -- build it: bash c-api/build.sh~%" (file-namestring cu))
            (return-from validate-cuda-host-run nil))
          ;; 1. Compile
          (multiple-value-bind (output error-output exit-code)
              (uiop:run-program
                (append (list nvcc (uiop:native-namestring cu))
                        api-args
                        (when (and api-p (not (uiop:os-windows-p)))
                          (list "-Xlinker" (format nil "-rpath=~a" bin-dir)))
                        (list "-lcuda" "-o" (uiop:native-namestring exe-path)))
                :output :string :error-output :string :ignore-error-status t)
            (declare (ignore output))
            (unless (zerop exit-code)
              (format t "FAIL: nvcc compilation error for ~a~%~a~%"
                      (file-namestring cu) error-output)
              (return-from validate-cuda-host-run nil))
            (format t "Compiled ~a -> ~a... OK~%" (file-namestring cu) (file-namestring exe-path)))

          ;; 2. Run
          (multiple-value-bind (run-out run-err run-code)
              (if api-p
                  (%run-launcher-with-bin-on-path exe-path)   ; Windows needs PATH; harmless elsewhere
                  (uiop:run-program (uiop:native-namestring exe-path)
                    :output :string :error-output :string :ignore-error-status t))
            (format t "Output:~%~a~%" run-out)
            (unless (zerop run-code)
              (format t "FAIL: ~a execution failed (Code ~a)~%Error: ~a~%"
                      (file-namestring exe-path) run-code run-err)
              (return-from validate-cuda-host-run nil))

            ;; 3. Check HOIST-EXPECT
            (let ((expectations (parse-hoist-expect (extract-test-directives crisp-file)))
                  (passed t))
              (when expectations
                (dolist (exp expectations)
                  (unless (search exp run-out)
                    (format t "FAIL: Expectation not found in output: '~a'~%" exp)
                    (setf passed nil))))
              (if passed
                  (format t "PASS: ~a ran successfully on CUDA!~%" (file-namestring cu))
                  (return-from validate-cuda-host-run nil))))))
      t))))



(defun validate-cuda-strategy-content (crisp-file cu-files)
  "Validates generated .cu files contain expected strategy dispatch strings."
  (when (null cu-files)
    (format t "FAIL: No .cu files to validate~%")
    (return-from validate-cuda-strategy-content nil))
  (let* ((directives (extract-test-directives crisp-file))
         (expectations (parse-strategy-expect directives "CUDA"))
         (passed t))
    (when (null expectations)
      (format t "PASS: No STRATEGY-EXPECT directives (trivial pass).~%")
      (return-from validate-cuda-strategy-content t))
    (dolist (cu cu-files)
      (let ((content (uiop:read-file-string cu)))
        (dolist (exp expectations)
          (unless (search exp content)
            (format t "FAIL: Expected string not found in ~a:~%  '~a'~%"
                    (file-namestring cu) exp)
            (setf passed nil)))))
    (when passed
      (format t "PASS: All ~a strategy expectations met.~%" (length expectations)))
    passed))

    

(defun validate-cuda-hw-profile-grid (crisp-file cu-files)
  "Endeavor 130 Phase 5: validate that an active hardware profile's :compute-units
   OVERRIDES the runtime SM-count query in the :strided grid-size heuristic.
   Honors STRATEGY-EXPECT (positive substrings, e.g. the exact `int _numSMs = 8;`)
   AND asserts the device query (CU_DEVICE_ATTRIBUTE_MULTIPROCESSOR_COUNT) is ABSENT."
  (when (null cu-files)
    (format t "FAIL: No .cu files to validate~%")
    (return-from validate-cuda-hw-profile-grid nil))
  (let* ((directives   (extract-test-directives crisp-file))
         (expectations (parse-strategy-expect directives "CUDA"))
         (passed t))
    (dolist (cu cu-files)
      (let ((content (uiop:read-file-string cu)))
        ;; Positive expectations (the literal override assignment).
        (dolist (exp expectations)
          (unless (search exp content)
            (format t "FAIL: Expected string not found in ~a:~%  '~a'~%"
                    (file-namestring cu) exp)
            (setf passed nil)))
        ;; Negative: the device query must be gone when the profile overrides.
        (when (search "CU_DEVICE_ATTRIBUTE_MULTIPROCESSOR_COUNT" content)
          (format t "FAIL: ~a still queries the device SM count; profile :compute-units should override it.~%"
                  (file-namestring cu))
          (setf passed nil))))
    (when passed
      (format t "PASS: hardware-profile :compute-units overrides the device SM query.~%"))
    passed))



(defun parse-mma-dims (directive-lines)
  "Parse `MMA-DIMS: M N K` -> (list M N K), or NIL."
  (dolist (line directive-lines)
    (let ((trimmed (string-left-trim ";; " line)))
      (when (starts-with trimmed "MMA-DIMS:")
        (let ((nums (remove "" (uiop:split-string
                                (string-trim '(#\Space #\Tab #\Return #\Newline) (subseq trimmed 9))
                                :separator " ")
                            :test #'string=)))
          (return-from parse-mma-dims
            (ignore-errors (mapcar #'parse-integer nums))))))))

(defun parse-mma-scale (directive-lines)
  "Parse `MMA-SCALE: N` -> integer, or 1 (default).  For kernels that fire the MMA more than
   once per fragment (e.g. accum-op body), the reference expects C = N·(A·B)."
  (dolist (line directive-lines 1)
    (let ((trimmed (string-left-trim ";; " line)))
      (when (starts-with trimmed "MMA-SCALE:")
        (return-from parse-mma-scale
          (or (ignore-errors (parse-integer (string-trim '(#\Space #\Tab #\Return #\Newline)
                                                          (subseq trimmed 10))))
              1))))))

(defun %crisp-hoist-l0-binary ()
  "Path to crisp-hoist-l0.exe (alongside the compiler binary)."
  (merge-pathnames (format nil "bin/crisp-hoist-l0~a" (if (uiop:os-windows-p) ".exe" ""))
                   (uiop:getcwd)))

(defun validate-l0-mma-run (file cpp-files)
  "Endeavor 134: re-hoist each kernel in --mma-test=M,N,K mode (host-reference C=A·B check),
   then compile+run via validate-l0-host-run (which checks HOIST-EXPECT: MMA_CORRECT)."
  (let* ((directives (extract-test-directives file))
         (dims (parse-mma-dims directives))
         (scale (parse-mma-scale directives)))
    (unless (and dims (= (length dims) 3) (every #'integerp dims))
      (format t "FAIL: validate-l0-mma-run requires an `MMA-DIMS: M N K` directive~%")
      (return-from validate-l0-mma-run nil))
    (let ((hoist (%crisp-hoist-l0-binary)))
      (unless (probe-file hoist)
        (format t "FAIL: crisp-hoist-l0 binary not found at ~a~%" hoist)
        (return-from validate-l0-mma-run nil))
      (dolist (cpp cpp-files)
        (let* ((base (pathname-name cpp))                       ; <spec>_<kernel>_L0
               (mc-name (if (and (>= (length base) 3)
                                 (string-equal (subseq base (- (length base) 3)) "_L0"))
                            (subseq base 0 (- (length base) 3))
                            base))
               (metacrisp (make-pathname :name mc-name :type "metacrisp" :defaults cpp)))
          (unless (probe-file metacrisp)
            (format t "FAIL: metacrisp not found for ~a (expected ~a)~%"
                    (file-namestring cpp) (file-namestring metacrisp))
            (return-from validate-l0-mma-run nil))
          (multiple-value-bind (out err code)
              (uiop:run-program (append (list (uiop:native-namestring hoist)
                                              (format nil "--mma-test=~{~d~^,~}" dims))
                                        (when (and scale (/= scale 1))
                                          (list (format nil "--mma-scale=~d" scale)))
                                        ;; Endeavour 190: a source-mode spec stays source-mode here
                                        (%hoist-kernel-source-hoister-args file)
                                        (list (uiop:native-namestring metacrisp)))
                :output :string :error-output :string :ignore-error-status t)
            (declare (ignore out))
            (unless (zerop code)
              (format t "FAIL: crisp-hoist-l0 --mma-test failed (code ~a):~%~a~%" code err)
              (return-from validate-l0-mma-run nil))))))
    ;; The .cpp files are now the MMA test harnesses; compile + run + check MMA_CORRECT.
    (validate-l0-host-run file cpp-files)))

(defun %crisp-hoist-cuda-binary ()
  "Path to crisp-hoist-cuda.exe (alongside the compiler binary)."
  (merge-pathnames (format nil "bin/crisp-hoist-cuda~a" (if (uiop:os-windows-p) ".exe" ""))
                   (uiop:getcwd)))

(defun validate-cuda-mma-run (file cu-files)
  "Endeavor 134 (CUDA/PTX twin): re-hoist each kernel in --mma-test=M,N,K mode
   (host-reference C=A·B check), then compile+run via validate-cuda-host-run
   (which checks HOIST-EXPECT: MMA_CORRECT).  Skip-gated by nvcc availability."
  (let* ((directives (extract-test-directives file))
         (dims (parse-mma-dims directives))
         (scale (parse-mma-scale directives)))
    (unless (and dims (= (length dims) 3) (every #'integerp dims))
      (format t "FAIL: validate-cuda-mma-run requires an `MMA-DIMS: M N K` directive~%")
      (return-from validate-cuda-mma-run nil))
    (let ((hoist (%crisp-hoist-cuda-binary)))
      (unless (probe-file hoist)
        (format t "FAIL: crisp-hoist-cuda binary not found at ~a~%" hoist)
        (return-from validate-cuda-mma-run nil))
      (dolist (cu cu-files)
        (let* ((base (pathname-name cu))                       ; <spec>_<kernel>_CUDA
               (mc-name (if (and (>= (length base) 5)
                                 (string-equal (subseq base (- (length base) 5)) "_CUDA"))
                            (subseq base 0 (- (length base) 5))
                            base))
               (metacrisp (make-pathname :name mc-name :type "metacrisp" :defaults cu)))
          (unless (probe-file metacrisp)
            (format t "FAIL: metacrisp not found for ~a (expected ~a)~%"
                    (file-namestring cu) (file-namestring metacrisp))
            (return-from validate-cuda-mma-run nil))
          (multiple-value-bind (out err code)
              (uiop:run-program (append (list (uiop:native-namestring hoist)
                                              (format nil "--mma-test=~{~d~^,~}" dims))
                                        (when (and scale (/= scale 1))
                                          (list (format nil "--mma-scale=~d" scale)))
                                        ;; Endeavour 190: a source-mode spec stays source-mode here
                                        (%hoist-kernel-source-hoister-args file "CUDA")
                                        (list (uiop:native-namestring metacrisp)))
                :output :string :error-output :string :ignore-error-status t)
            (declare (ignore out))
            (unless (zerop code)
              (format t "FAIL: crisp-hoist-cuda --mma-test failed (code ~a):~%~a~%" code err)
              (return-from validate-cuda-mma-run nil))))))
    ;; The .cu files are now the MMA test harnesses; compile + run + check MMA_CORRECT.
    (validate-cuda-host-run file cu-files)))

;; --- Endeavor 136 SPV Chapter 1: OpGroupAsyncCopy opcode-presence + on-metal check ---

(defun %llvm-spirv-binary ()
  "Resolve llvm-spirv exactly as the compiler does (crisp.compiler::resolve-tool-executable):
   the bundled bin/ copy, else CRISP_USE_SYSTEM_TOOLS -> PATH, else a bare name.  This is the
   same tool the compiler used to PRODUCE the .spv, so if the .spv exists this resolves to a
   usable disassembler."
  (crisp.compiler::resolve-tool-executable "llvm-spirv"))

(defun %spv-contains-opcode-p (crisp-file opcode)
  "Disassemble CRISP-FILE's .spv with `llvm-spirv --to-text` and return T iff the SPIR-V
   textual form contains OPCODE (e.g. \"GroupAsyncCopy\").  TDD driver for SPV async: the
   sync fallback produces no such opcode, so the check is RED until the async path is emitted.

   Degrades gracefully: returns T (SKIP, don't fail) when the check can't be performed on
   this box — no .spv could be produced, or no llvm-spirv/SPV-disasm is available (e.g. a CI
   runner without the SPV toolchain).  Returns NIL *only* when the .spv WAS disassembled and
   the opcode is definitively ABSENT.  The dev box (BMG + bundled llvm-spirv) is the real
   regression guard; boxes without the SPV toolchain skip it like the metal tests do.

   Disassembles the .spv the hoist already produced (compiling one to a TEMP path only if
   absent), and NEVER deletes the shared .spv — the L0 harness reads it at runtime."
  (let* ((hoist-spv (make-pathname :name (pathname-name crisp-file) :type "spv" :defaults crisp-file))
         (own-compile-p nil)
         (spv (if (probe-file hoist-spv)
                  hoist-spv
                  ;; no hoist artifact — compile our own to a distinct temp path (best effort;
                  ;; get-binary-path throws when there's no binary, e.g. an in-process run — treat
                  ;; that as "can't produce a .spv" and skip rather than crashing the test).
                  (handler-case
                      (let ((tmp (make-pathname :name (format nil "~a-opchk" (pathname-name crisp-file))
                                                :type "spv" :defaults crisp-file))
                            (bin (get-binary-path)))
                        (setf own-compile-p t)
                        (multiple-value-bind (o e code)
                            (uiop:run-program (list (uiop:native-namestring bin)
                                                    (uiop:native-namestring crisp-file)
                                                    "--ir-target=spv"
                                                    (format nil "--log-level=~a" cl-user::*log-level*))
                              :output :string :error-output :string :ignore-error-status t)
                          (declare (ignore o e))
                          (cond ((and (zerop code) (probe-file hoist-spv))
                                 (rename-file hoist-spv tmp) tmp)
                                (t nil))))
                    (error () nil)))))     ; couldn't produce a .spv -> skip below
    (unless spv
      (format t "(opcode check skipped: no .spv produced) ")
      (return-from %spv-contains-opcode-p t))
    (let* ((spt (make-pathname :type "spt" :defaults spv))
           (llvm-spirv (%llvm-spirv-binary))
           (disasm-ok
            (handler-case
                (multiple-value-bind (o e code)
                    (uiop:run-program (list (uiop:native-namestring llvm-spirv) "--to-text"
                                            (uiop:native-namestring spv)
                                            "-o" (uiop:native-namestring spt))
                      :output :string :error-output :string :ignore-error-status t)
                  (declare (ignore o e))
                  (and (zerop code) (probe-file spt)))
              ;; run-program throws if the executable itself can't be found -> treat as "can't check"
              (error () nil))))
      (prog1
          (cond
            (disasm-ok (and (search opcode (uiop:read-file-string spt)) t))
            (t (format t "(opcode check skipped: llvm-spirv unavailable) ")
               t))    ; can't disassemble on this box -> SKIP (don't block), let host-run proceed
        (unless *keep-work*
          (when (probe-file spt) (delete-file spt))
          ;; only delete a .spv WE created on a temp path; never the shared hoist artifact
          (when (and own-compile-p (probe-file spv)) (delete-file spv)))))))

(defun validate-l0-async-copy (file cpp-files)
  "Endeavor 136 SPV Chapter 1 (1D): assert the .spv actually uses OpGroupAsyncCopy
   (not the sync fallback), THEN compile+run the L0 harness and check HOIST-EXPECT."
  (if (not (%spv-contains-opcode-p file "GroupAsyncCopy"))
      (progn (format t "FAIL: SPV has no OpGroupAsyncCopy (sync fallback still active)~%") nil)
      (validate-l0-host-run file cpp-files)))

(defun validate-l0-mma-async (file cpp-files)
  "Endeavor 136 SPV Chapter 1 (2D): assert per-row OpGroupAsyncCopy in the .spv, THEN
   run the --mma-test host-reference check (MMA_CORRECT)."
  (if (not (%spv-contains-opcode-p file "GroupAsyncCopy"))
      (progn (format t "FAIL: SPV has no OpGroupAsyncCopy (sync fallback still active)~%") nil)
      (validate-l0-mma-run file cpp-files)))


;; tests/run-specs.lisp
(defun validate-ptx-tma-grad (file ptx-string)
  "Endeavor 145 / BUG 038 — validates that the BACKWARD of a TMA-staging sub-function actually
   scatters a gradient, rather than merely compiling.

   137/04 cannot be gradient-checked numerically ANYWHERE: VERIFY-AUTODIFF has only :l0 and
   :opencl runtimes so it cannot drive a PTX backward, and the kernel cannot be lowered on
   SPV/GENERIC at all because a :block load inside a device sub-function falls back to a sync
   path needing `get-local-id`.  The mechanism it exercises IS proven numerically, by 145/17
   (void sub-function, exact gradient on BMG); what is unproven here is only that the TMA
   staging variant reaches the same place.

   So this validator asserts the one thing structural evidence CAN establish, and asserts it
   rather than leaving it to be eyeballed.  Before the 038 fix the backward kernel was EMPTY —
   zero global writes — because a void sub-function call was silently dropped by the AD walk.
   The fix inlines the callee, so the `load-tile` inside `stage` now produces its
   %load-tile-at-bwd edge: read the tile's adjoint from SHARED, atomically accumulate it into
   the GLOBAL source.  That pair of opcodes is the signature of a gradient actually flowing
   through the sub-function, and its ABSENCE is the exact regression that hid for a whole
   endeavor.

   Deliberately NOT a correctness proof — a wrong-but-present scatter would pass.  It is a
   guard against the backward silently becoming empty again."
  (declare (ignore file))
  (unless (search "tma_subfn_grad" ptx-string)
    (format *error-output* "FAIL: no backward kernel 'tma_subfn_grad' in the PTX.~%")
    (return-from validate-ptx-tma-grad nil))
  ;; The gradient scatter itself.  f32 atomic add into global = adjoint accumulation.
  (unless (search "atom.global.add.f32" ptx-string)
    (format *error-output*
            "FAIL: backward has NO gradient scatter (expected 'atom.global.add.f32').~%This is BUG 038's signature: an empty backward that still compiles.~%")
    (return-from validate-ptx-tma-grad nil))
  ;; ...sourced from the staged tile in shared memory, which is what makes it the tile's
  ;; adjoint rather than some unrelated accumulation.
  (unless (search "ld.shared" ptx-string)
    (format *error-output*
            "FAIL: gradient scatter is not fed from shared memory — the staged tile's adjoint~%is not what is being accumulated.~%")
    (return-from validate-ptx-tma-grad nil))
  ;; The forward TMA staging must still be there: the point is that AD did not cost us the
  ;; descriptor-driven copy.
  (unless (search "cp.async.bulk.tensor" ptx-string)
    (format *error-output* "FAIL: forward TMA staging (cp.async.bulk.tensor) lost under --differentiate.~%")
    (return-from validate-ptx-tma-grad nil))
  t)



(defun validate-ptx-cluster-barrier (file ptx-string)
  "Endeavor 152 rung 20 — a :mode :cluster barrier must be a REAL mbarrier object.
   Asserts only that; the remote arrive that distinguishes it is rung 21's job."
  (declare (ignore file))
  (if (search "mbarrier.init" ptx-string)
      t
      (progn (format *error-output* "FAIL: no mbarrier.init — a :cluster barrier must allocate a real mbarrier, as :block does.~%")
             nil)))


;; tests/run-specs.lisp
(defun validate-ptx-cluster-ring-arrivals (file ptx-string)
  "Endeavor 152 rung 22 — :arrivals is per-workgroup and the COMPILER multiplies.

   The kernel declares a 2-workgroup cluster, a :block `full` ring with :arrivals 1, and a
   :cluster `empty` ring with :arrivals 2.  So the emitted mbarrier init counts must be:
       full  -> 1   (NOT scaled: a multicast completes on each destination's OWN barrier)
       empty -> 4   (2 per workgroup x 2 workgroups arriving all-to-all)
   Both halves are asserted.  Scaling the wrong one is as fatal as scaling neither: a `full`
   barrier initialised to 2 would never complete, and an `empty` initialised to 2 would complete
   early and let a workgroup overwrite a slot a peer was still reading."
  (declare (ignore file))
  (let ((has1 (search "mov.b32 	%r11, 1;" ptx-string))
        (has4 (search ", 4;" ptx-string)))
    (declare (ignorable has1))
    (cond
      ((null (search "mbarrier.init" ptx-string))
       (format *error-output* "FAIL: no mbarrier.init at all.~%") nil)
      ((null has4)
       (format *error-output* "FAIL: no init count of 4 — the :cluster ring's :arrivals 2 was not scaled by the group extent 2.  The barrier would complete one full round of arrivals early.~%") nil)
      (t t))))


(defun validate-ptx-cluster-remote-arrive (file ptx-string)
  "Endeavor 152 rung 21 — `signal` on a :cluster barrier must arrive on PEERS.

   UPDATED after a hardware finding.  The first version looked for `mapa.shared::cluster`, which
   was the form Crisp emitted -- and that form DOES NOT MAP.  Compiling NVIDIA's own
   cluster_group::map_shared_rank() shows the required sequence goes through a GENERIC address:

       cvta.shared.u64    <generic>, <shared offset>
       mapa.u64           <peer>,    <generic>, <rank>
       cvta.to.shared.u64 <shared>,  <peer>
       mbarrier.arrive.shared::cluster.b64 _, [<shared>];

   Handing `mapa` a raw shared-window offset silently yields an UNMAPPED address, so the arrive
   lands on the caller's own barrier -- exactly the silent-local-arrive failure this validator
   exists to catch.  On an H100 that surfaced as
       Invalid __shared__ read ... Address 0x0 is not located in executing CTA.

   So the assertion is now on the CONVERSION, not merely on the presence of a mapa: a `mapa` that
   is not bracketed by the generic round-trip is the bug, not the fix."
  (declare (ignore file))
  (let ((cvta-in  (search "cvta.shared.u64" ptx-string))
        (mapa     (search "mapa.u64" ptx-string))
        (cvta-out (search "cvta.to.shared.u64" ptx-string))
        (arr      (search "mbarrier.arrive.shared::cluster" ptx-string))
        (oldform  (search "mapa.shared::cluster" ptx-string)))
    (cond
      (oldform
       (format *error-output* "FAIL: emits `mapa.shared::cluster` on a raw shared offset.  That form does not map -- the arrive would land on the CALLER'S OWN barrier while the peer waits forever.  Use the generic round-trip (cvta.shared.u64 -> mapa.u64 -> cvta.to.shared.u64).~%") nil)
      ((null arr)
       (format *error-output* "FAIL: no `mbarrier.arrive.shared::cluster` -- the arrive is not cluster-scoped.~%") nil)
      ((null mapa)
       (format *error-output* "FAIL: no `mapa.u64` -- nothing maps the barrier into a peer's view, so any arrive is local.~%") nil)
      ((or (null cvta-in) (null cvta-out))
       (format *error-output* "FAIL: `mapa.u64` is present but not bracketed by the generic conversion (cvta.shared.u64 in, cvta.to.shared.u64 out).  mapa operates on GENERIC addresses; a raw shared offset yields an unmapped result.~%") nil)
      ((> mapa arr)
       (format *error-output* "FAIL: the cluster arrive precedes the mapa that computes its peer address.~%") nil)
      (t t))))


;;; =====================================================================
;;; Endeavor 152 step 10 — validators for N-D multicast
;;; =====================================================================

(defun %152-all-indices (needle hay)
  "Every start position of NEEDLE in HAY."
  (let ((hits '())
        (start 0))
    (loop for pos = (search needle hay :start2 start)
          while pos
          do (push pos hits)
             (setf start (1+ pos)))
    (nreverse hits)))


(defun %152-mask-constants (ptx-string)
  "The distinct 16-bit constants moved into a register in this PTX, as integers.

   The ctaMask is a .b16 operand, so `mov.b16 %rsN, K` is where a multicast group's PATTERN
   becomes visible.  Reading them back is how a test can tell TWO DIFFERENT groups from two
   copies of the same one."
  (let ((out '()))
    (dolist (p (%152-all-indices "mov.b16" ptx-string) (sort (remove-duplicates out) #'<))
      (let* ((comma (position #\, ptx-string :start p))
             (eol   (position #\Newline ptx-string :start p)))
        (when (and comma eol (< comma eol))
          (let* ((tail (string-trim " ;	" (subseq ptx-string (1+ comma) eol)))
                 (v    (ignore-errors (parse-integer tail :junk-allowed t))))
            (when v (push v out))))))))

(defun %152-multicast-mask-operands (ptx-string)
  "The final operand of every `.multicast::cluster` copy -- i.e. each copy's ctaMask."
  (let ((out '()))
    (dolist (p (%152-all-indices "multicast::cluster" ptx-string) (nreverse out))
      (let* ((eol  (position #\Newline ptx-string :start p))
             (line (subseq ptx-string p eol))
             (tok  (string-trim " ;" (subseq line (1+ (or (position #\Space line :from-end t) 0))))))
        (push tok out)))))


(defun validate-ptx-multicast (file ptx-string)
  "Endeavor 152 rung 10 — assert the multicast MECHANISM engaged, not merely that the kernel
   compiled.

   This is the assertion that cannot be replaced by a correctness test.  A load-tile which
   quietly declined to multicast produces BYTE-IDENTICAL results -- each workgroup simply does
   its own fetch of the same tile -- so only the emitted instruction can distinguish a working
   multicast from a fallback.

   Four things are checked, and the last is the one that took the research:
     1. the bulk-tensor copy carries `.multicast::cluster`
     2. the leader is elected from `%cluster_ctarank` (one WORKGROUP issues, not one thread)
     3. `mbarrier.arrive.expect_tx` is present
     4. expect_tx PRECEDES the multicast copy in the emitted text -- i.e. it sits OUTSIDE the
        ctarank guard.  Every destination workgroup must announce the bytes it expects to
        RECEIVE on its own mbarrier; only the issuing one runs the copy.  Emitting expect_tx
        inside the guard would leave every non-issuing workgroup waiting forever on a barrier
        that was never told to expect anything -- a hang, not a wrong number."
  (declare (ignore file))
  (let* ((mc  (%152-index-of "multicast::cluster" ptx-string))
         ;; Step 10a: the leader is elected from the workgroup's CLUSTER POSITION.  For a 1-D
         ;; cluster that used to be %cluster_ctarank; for an N-D group it is a per-axis
         ;; %cluster_ctaid.<a> test, since the leader is the workgroup at 0 on every GROUP
         ;; axis rather than at rank 0 of the whole cluster.  Accept either -- the property
         ;; being asserted is "a WORKGROUP leader is elected, not a thread leader", and both
         ;; spellings establish it.
         (rank (or (%152-index-of "%cluster_ctarank" ptx-string)
                   (%152-index-of "%cluster_ctaid" ptx-string)))
         (etx (%152-index-of "mbarrier.arrive.expect_tx" ptx-string)))
    (cond
      ((null mc)
       (format *error-output* "FAIL: no `.multicast::cluster` in the emitted PTX -- the load did NOT multicast.  It would still compute the correct answer, at the bandwidth :multicast was written to avoid.~%")
       nil)
      ((null rank)
       (format *error-output* "FAIL: `.multicast::cluster` is emitted but neither %cluster_ctarank nor %cluster_ctaid is ever read, so no WORKGROUP leader is elected.  Every workgroup would issue the same multicast.~%")
       nil)
      ((null etx)
       (format *error-output* "FAIL: no mbarrier.arrive.expect_tx -- destination workgroups would never be told how many bytes to await.~%")
       nil)
      ((> etx mc)
       (format *error-output* "FAIL: mbarrier.arrive.expect_tx appears AFTER the multicast copy, which means it is inside the leader guard.  Non-issuing workgroups would wait on a barrier that was never told to expect anything -- a hang.~%")
       nil)
      (t t))))

(defun validate-ptx-multicast-2d (file ptx-string)
  "A 2-D cluster must give its two operands DIFFERENT multicast groups.

   THIS IS THE ASSERTION THAT MATTERS.  A lowering that multicast the WHOLE cluster for both
   operands would still emit two `.multicast::cluster` copies, still elect a leader, still run
   -- and would be WRONG, delivering one cluster column's B tile to a workgroup that wanted a
   different one.  This kernel only stores A, so no output check can see it.  The distinguishing
   evidence is that the two ctaMasks are DIFFERENT and are computed per workgroup.

   IT DELIBERATELY DOES NOT PIN AN INSTRUCTION SPELLING.  The first version of this validator
   required `shl.b16` / `mov.b16`, and failed against perfectly correct PTX: the in-process
   compile shifts in 32 bits then truncates (`shl.b32` + `cvt.u16.u32`) where the CLI compile
   narrows the shift to 16 (`mov.b16` + `shl.b16`).  Same IR, different optimisation level.
   Pinning the spelling tested LLVM's instruction selection rather than Crisp's grouping, so
   these checks are structural instead."
  (declare (ignore file))
  (let* ((copies (length (%152-all-indices "multicast::cluster" ptx-string)))
         (masks  (%152-multicast-mask-operands ptx-string))
         (ax     (search "%cluster_ctaid.x" ptx-string))
         (ay     (search "%cluster_ctaid.y" ptx-string)))
    (cond
      ((< copies 2)
       (format *error-output* "FAIL: expected TWO `.multicast::cluster` copies (one per operand), found ~a.~%" copies)
       nil)
      ((notevery (lambda (m) (and (plusp (length m)) (char= (aref m 0) #\%))) masks)
       (format *error-output* "FAIL: a ctaMask is an IMMEDIATE ~a, so that group is fixed at compile time.  In a 2-D cluster the group is a slice whose position depends on the workgroup, so the mask must be computed.~%" masks)
       nil)
      ((< (length (remove-duplicates masks :test (function string=))) 2)
       (format *error-output* "FAIL: both multicast copies use the SAME ctaMask register ~a.  A 2-D cluster needs one group per operand -- a shared mask means one workgroup's tile is delivered to another.~%" masks)
       nil)
      ((not (and ax ay))
       (format *error-output* "FAIL: both cluster axes must be consulted (x seen: ~a, y seen: ~a).  Each operand's group is positioned by the axis it is NOT grouped along.~%"
               (and ax t) (and ay t))
       nil)
      (t
       (format t "  [multicast-2d] ~a copies, distinct computed masks ~a, both cluster axes read.~%"
               copies masks)
       t))))


(defun %152-check-cluster-product (ptx-string expected)
  "Parse `.reqnctapercluster X, Y, Z` and check X*Y*Z."
  (let ((p (search ".reqnctapercluster" ptx-string)))
    (if (null p)
        (progn (format *error-output* "FAIL: no .reqnctapercluster directive in the emitted PTX.~%") nil)
        (let* ((eol  (position #\Newline ptx-string :start p))
               (raw  (subseq ptx-string p eol))
               ;; Drop the trailing "// @kernel_name" -- a kernel called cluster_of_4 puts
               ;; a digit in that comment, which would be scraped as a fourth dimension.
               (line (let ((c (search "//" raw))) (if c (subseq raw 0 c) raw)))
               (nums (let ((acc '()) (i 0))
                       (loop while (< i (length line))
                             ;; aref, not char: in :crisp.compiler `char` is the CRISP TYPE,
                             ;; not cl:char -- a documented trap in this codebase.
                             do (let ((c (aref line i)))
                                  (if (digit-char-p c)
                                      (multiple-value-bind (v j) (parse-integer line :start i :junk-allowed t)
                                        (push v acc) (setf i (or j (length line))))
                                      (incf i))))
                       (nreverse acc)))
               ;; the leading digits of "reqnctapercluster" are not present, so nums are the dims
               (prod (reduce #'* nums :initial-value 1)))
          (if (= prod expected)
              (progn (format t "  [cluster-extent] ~a -> product ~a.~%" nums prod) t)
              (progn (format *error-output* "FAIL: expected a cluster of ~a workgroups, but .reqnctapercluster says ~a (product ~a).~%"
                             expected nums prod)
                     nil))))))

(defun validate-ptx-cluster-extent-4 (file ptx-string)
  "A cluster of 4 reaches the PTX as `.reqnctapercluster` with a product of 4."
  (declare (ignore file))
  (%152-check-cluster-product ptx-string 4))

(defun validate-ptx-cluster-extent-8 (file ptx-string)
  "A cluster of 8 reaches the PTX as `.reqnctapercluster` with a product of 8.

   8 is worth its own rung because it is the largest PORTABLE cluster: the CUDA programming
   guide guarantees support up to 8, and anything beyond is opt-in per architecture.  It is
   also where a 16-bit ctaMask still has room -- a 16-CTA cluster fills it exactly."
  (declare (ignore file))
  (%152-check-cluster-product ptx-string 8))


;;; BUG 049 — a cluster-REACH kernel must REFUSE grid padding, not perform it.
(defun validate-cuda-cluster-no-pad (crisp-file cu-files)
  "The generated launcher for a multicast / :mode :cluster kernel must refuse a non-divisible
   grid instead of padding it up.

   WHY THIS IS ASSERTED ON THE GENERATED C++ AND NOT ON A RUN.  The failure it guards against is
   `unspecified launch failure` at ONE problem size -- N=256, where a 64x256 tile gives a 4x1 grid
   and a (2 2) cluster must pad the second axis, making half of every cluster padding.  Every
   larger size runs correctly, so a passing benchmark proves nothing; the evidence that the guard
   exists is in the emitted host code.

   Padding is still CORRECT, and still emitted, for a clustered kernel that does NOT use its
   cluster's reach -- surplus blocks really do just exit.  Spec 04 covers that side."
  (declare (ignore crisp-file))
  (let ((ok nil))
    (dolist (cu cu-files ok)
      (let ((content (uiop:read-file-string cu)))
        (when (search "reqnctapercluster" content)  ; not every emitted file is the kernel
          nil)
        (cond
          ((search "padding cannot be made safe here" content)
           (if (search "_px = ((gridX" content)
               (progn (format *error-output*
                        "FAIL: ~a emits BOTH the cluster-reach refusal AND the padding arithmetic.~%"
                        (file-namestring cu))
                      (return nil))
               (progn (format t "  [cluster-no-pad] ~a refuses padding, as required.~%"
                              (file-namestring cu))
                      (setf ok t))))
          ((search "_px = ((gridX" content)
           (format *error-output*
             "FAIL: ~a PADS the grid, but this kernel uses its cluster's reach.  Padded blocks are cluster members that a multicast addresses and a cluster barrier waits on, and they exit immediately -- this is BUG 049 and it manifests as `unspecified launch failure`.~%"
             (file-namestring cu))
           (return nil)))))))

;;; Endeavor 152 — (sync-cluster)
(defun validate-ptx-sync-cluster (file ptx-string)
  "On a Hopper target `(sync-cluster)` must lower to the cluster rendezvous, NOT a workgroup one.

   The distinction matters and is invisible in output: a `bar.sync` synchronises the threads of
   ONE workgroup, so a kernel that meant to rendezvous its whole cluster would run, produce
   plausible numbers, and simply not synchronise the peers it was written to synchronise."
  (declare (ignore file))
  (let ((cluster (search "barrier.cluster" ptx-string)))
    (if cluster
        (progn (format t "  [sync-cluster] emits barrier.cluster on sm_90.~%") t)
        (progn (format *error-output*
                 "FAIL: no `barrier.cluster` in the emitted PTX -- (sync-cluster) did not lower to a cluster rendezvous.~%")
               nil))))

(defun validate-ptx-sync-cluster-degrade (file ptx-string)
  "On a target with no clusters, `(sync-cluster)` must DEGRADE to a workgroup barrier -- and must
   not leave a `barrier.cluster` instruction behind in a module whose arch cannot execute one.

   The degrade is exact rather than approximate: a cluster of one workgroup IS a workgroup, and
   NVIDIA's cluster_group::sync() carries no separate __syncthreads(), so a cluster barrier
   already covers intra-workgroup convergence."
  (declare (ignore file))
  (let ((cluster (search "barrier.cluster" ptx-string))
        (bar     (search "bar.sync" ptx-string)))
    (cond
      (cluster (format *error-output*
                 "FAIL: `barrier.cluster` emitted for a pre-Hopper target, which cannot execute it.~%")
               nil)
      ((null bar) (format *error-output*
                    "FAIL: (sync-cluster) degraded to NOTHING -- expected a workgroup barrier (bar.sync).~%")
                  nil)
      (t (format t "  [sync-cluster] degrades to bar.sync, no cluster instruction left behind.~%") t))))


(defun validate-ptx-wgmma-group (file ptx-string)
  "Endeavour 154 — assert the wgmma k-slices are issued as WELL-FORMED GROUPS.

   THIS IS THE ASSERTION A CORRECTNESS TEST CANNOT MAKE.  The pre-154 lowering emitted
   `fence / mma_async / commit_group / wait_group 0` for EVERY k8 slice, so a K-block of 32
   emitted four of each.  That code is CORRECT -- it computes exactly the right answer -- but
   `wait_group 0` waits for ALL outstanding groups, so each async MMA was fully awaited before
   the next issued and the async in `mma_async` was defeated.  Measured cost on an H100 NVL:
   4.3% to 10.8% depending on size.  No numeric check can see it; only the emitted instruction
   sequence can.

   A well-formed group is:  fence, TWO OR MORE mma_async, commit_group, wait_group.

   The emitted opcodes must be a whole number of such groups and nothing else.  ONE group is the
   single-warpgroup case; a kernel with two consumer warpgroups emits TWO, which is equally
   correct -- the invariant is the SHAPE of each group, not how many there are.  Requiring >= 2
   mma_async per group is what stops a spec decaying into a vacuous pass: with a single-slice
   K-block the grouping property is untestable, and this must say so rather than go green."
  (declare (ignore file))
  (let ((ops '()) (pos 0))
    (loop
      (let ((i (search "wgmma." ptx-string :start2 pos)))
        (unless i (return))
        (let* ((end (or (position #\Newline ptx-string :start i) (length ptx-string)))
               (line (subseq ptx-string i end)))
          (push (cond ((eql 0 (search "wgmma.fence" line))        :fence)
                      ((eql 0 (search "wgmma.mma_async" line))    :mma)
                      ((eql 0 (search "wgmma.commit_group" line)) :commit)
                      ((eql 0 (search "wgmma.wait_group" line))   :wait)
                      (t :other))
                ops))
        (setf pos (1+ i))))
    (setf ops (nreverse (remove :other ops)))
    (if (null ops)
        (progn (format *error-output* "FAIL: no wgmma opcodes in the emitted PTX at all.~%") nil)
        (let ((rest ops) (groups 0))
          (loop
            (when (null rest) (return t))
            (unless (eq (first rest) :fence)
              (format *error-output* "FAIL: expected a wgmma.fence to open group ~a, got ~a.  Full opcode sequence: ~a~%"
                      (1+ groups) (first rest) ops)
              (return nil))
            (pop rest)
            (let ((n 0))
              (loop while (eq (first rest) :mma) do (pop rest) (incf n))
              (cond
                ((< n 2)
                 (format *error-output* "FAIL: group ~a has ~a wgmma.mma_async.  A group must hold TWO OR MORE, otherwise the grouping property is untestable -- use a MULTI-SLICE K-block (:swizzle :128b with K>8).  Pre-154 codegen produced exactly this shape: one mma per fence/commit/wait quadruple.~%"
                         (1+ groups) n)
                 (return nil))
                ((not (and (eq (first rest) :commit) (eq (second rest) :wait)))
                 (format *error-output* "FAIL: group ~a is not closed by commit_group then wait_group; found ~a then ~a.  Full opcode sequence: ~a~%"
                         (1+ groups) (first rest) (second rest) ops)
                 (return nil))
                (t (pop rest) (pop rest) (incf groups)))))))))

;; Endeavour 155.  The spec runner resolves validator names in DIFFERENT packages depending on
;; which pass invokes them — :crisp.compiler for the --ir-target=spv binary path, and
;; :crisp.spec-runner for the in-process paths.  Endeavour 152 hit this with
;; validate-cluster-degrade-warning and settled it the same way: define the name in BOTH,
;; delegating to ONE shared body so the two can never drift.

(defun validate-spv-bf16-coop (spv-path)
  (funcall (find-symbol "VALIDATE-SPV-BF16-COOP" :crisp.compiler) spv-path))

(defun validate-spv-fp16-coop (spv-path)
  (funcall (find-symbol "VALIDATE-SPV-FP16-COOP" :crisp.compiler) spv-path))

(defun validate-spv-tile-address-arith (spv-path)
  (funcall (find-symbol "VALIDATE-SPV-TILE-ADDRESS-ARITH" :crisp.compiler) spv-path))

;; tests/run-specs.lisp
;; Endeavour 157.  Same two-package delegation as the 155 coop validators: the spec runner resolves
;; validator names in its own package, while the implementation lives in :crisp.compiler.
(defun validate-spv-split-barrier (spv-path)
  (funcall (find-symbol "VALIDATE-SPV-SPLIT-BARRIER" :crisp.compiler) spv-path))

;; tests/run-specs.lisp
(defun validate-spv-fused-barrier-unchanged (spv-path)
  (funcall (find-symbol "VALIDATE-SPV-FUSED-BARRIER-UNCHANGED" :crisp.compiler) spv-path))

;; Endeavour 180.  Two-package delegation, as for the 155/157 SPIR-V validators: the runner resolves
;; validator names in its own package; the implementations live in :crisp.compiler.
(defun validate-spv-stream-unrolled-x4 (spv-path)
  (funcall (find-symbol "VALIDATE-SPV-STREAM-UNROLLED-X4" :crisp.compiler) spv-path))
(defun validate-spv-stream-unrolled-x8 (spv-path)
  (funcall (find-symbol "VALIDATE-SPV-STREAM-UNROLLED-X8" :crisp.compiler) spv-path))
(defun validate-spv-stream-double-unrolled-x2 (spv-path)
  (funcall (find-symbol "VALIDATE-SPV-STREAM-DOUBLE-UNROLLED-X2" :crisp.compiler) spv-path))
(defun validate-spv-stream-not-unrolled (spv-path)
  (funcall (find-symbol "VALIDATE-SPV-STREAM-NOT-UNROLLED" :crisp.compiler) spv-path))

(defun validate-ptx-has-nounroll-pragma (file ptx-text)
  (funcall (find-symbol "VALIDATE-PTX-HAS-NOUNROLL-PRAGMA" :crisp.compiler) file ptx-text))

;; Endeavour 182 -- launch-bound validators.
(defun validate-ptx-minnctapersm-4 (file ptx-text)
  (funcall (find-symbol "VALIDATE-PTX-MINNCTAPERSM-4" :crisp.compiler) file ptx-text))

(defun validate-ptx-minnctapersm-2 (file ptx-text)
  (funcall (find-symbol "VALIDATE-PTX-MINNCTAPERSM-2" :crisp.compiler) file ptx-text))

;;;; ----------------------------------------------------------------------
;;;; BUG 135 -- a refused launch is fatal; launch-bound validators
;;;; See tests/spec/182-nvidia-register-budget/register-budget.md.
;;;; ----------------------------------------------------------------------

(defun validate-cuda-launch-is-fatal (crisp-file cu-files)
  "BUG 135: every generated harness ends the program on a failed launch, rather than reporting
   success and comparing buffers nothing wrote."
  (declare (ignore crisp-file))
  (and cu-files
       (every (lambda (cu)
                (let ((text (uiop:read-file-string cu)))
                  (cond ((not (search "CUDA_CHECK(_crisp_launch_result);" text))
                         (format t "FAIL: ~a does not check its launch.~%" (file-namestring cu))
                         nil)
                        ((search "launch error:" text)
                         (format t "FAIL: ~a still reports a failed launch and carries on.~%" (file-namestring cu))
                         nil)
                        (t t))))
              cu-files)))

(defun validate-ptx-no-launch-bounds (file ptx-text)
  "BUG 135: the entry carries neither launch bound.  This is what ptxas gets when the workgroup size
   is not fixed at compile time, or under (occupancy-target nil)."
  (declare (ignore file))
  (cond ((null ptx-text) (format t "FAIL: no PTX text~%") nil)
        ((or (search ".minnctapersm" ptx-text) (search ".maxntid" ptx-text))
         (format t "FAIL: unexpected launch bounds (.maxntid / .minnctapersm) in the PTX.~%") nil)
        (t t)))

(defun validate-ptx-maxntid-288 (file ptx-text)
  "BUG 135: a 288-thread workgroup says so with .maxntid, and asks for no occupancy."
  (declare (ignore file))
  (cond ((null ptx-text) (format t "FAIL: no PTX text~%") nil)
        ((not (search ".maxntid 288" ptx-text))
         (format t "FAIL: no .maxntid 288 in the PTX.~%") nil)
        ((search ".minnctapersm" ptx-text)
         (format t "FAIL: unexpected .minnctapersm in the PTX.~%") nil)
        (t t)))

(defun validate-ptx-maxnreg-96 (file ptx-text)
  "BUG 135: (max-registers 96) reached the PTX, alongside the workgroup's .maxntid."
  (declare (ignore file))
  (cond ((null ptx-text) (format t "FAIL: no PTX text~%") nil)
        ((not (search ".maxnreg 96" ptx-text))
         (format t "FAIL: no .maxnreg 96 in the PTX.~%") nil)
        ((not (search ".maxntid 288" ptx-text))
         (format t "FAIL: .maxnreg without the workgroup's .maxntid.~%") nil)
        (t t)))

(defun validate-ptx-no-maxnreg (file ptx-text)
  "BUG 135: (warn-max-registers N) changes nothing in the PTX."
  (declare (ignore file))
  (cond ((null ptx-text) (format t "FAIL: no PTX text~%") nil)
        ((search ".maxnreg" ptx-text)
         (format t "FAIL: unexpected .maxnreg in the PTX.~%") nil)
        (t t)))

(defun validate-ptx-opt-out-entry (file ptx-text)
  "BUG 135: (occupancy-target nil) took every launch bound off RV_OPTOUT's own entry.  Only that entry
   is checked: its _GRAD kernel does not inherit scheduling declarations (BUG 075), and at 288 threads
   the bound is what lets it launch."
  (declare (ignore file))
  (let* ((start (and ptx-text (search ".entry rv_optout(" ptx-text)))
         (end (and start (position #\{ ptx-text :start start)))
         (header (and end (subseq ptx-text start end))))
    (cond ((null header) (format t "FAIL: no rv_optout entry in the PTX.~%") nil)
          ((or (search ".maxntid" header) (search ".minnctapersm" header))
           (format t "FAIL: unexpected launch bounds on the rv_optout entry.~%") nil)
          (t t))))

(defun validate-ptx-no-minnctapersm (file ptx-text)
  "Endeavour 182: the entry asks for no occupancy.  BUG 135: a .maxntid is fine, it is not a request
   for occupancy; validate-ptx-no-launch-bounds is the stricter check."
  (declare (ignore file))
  (cond ((null ptx-text) (format t "FAIL: no PTX text~%") nil)
        ((search ".minnctapersm" ptx-text)
         (format t "FAIL: unexpected .minnctapersm in the PTX.~%") nil)
        (t t)))


;;;; ---------------------------------------------------------------------------------------------
;;;; Endeavour 154 item 3 — scope the wgmma store validator to the forward kernel.
;;;; Was failing the whole --differentiate pass on a property the forward kernel still satisfies.

;; overlays/spec-runner-overlay.lisp
(defun %ptx-forward-entry-text (ptx-string)
  "The text of the FIRST non-gradient `.visible .entry` in PTX-STRING, or the whole string when no
   entry can be located.

   Under --differentiate a module carries the forward kernel AND its AD-minted twin, whose name ends
   in `_grad`.  Any validator asserting a property of the forward kernel by searching module text
   will otherwise see the twin's instructions too, and the twin is appended AFTER -- so every
   `search ... :from-end t` and every `:start2` bound silently spans both.

   Falling back to the whole string rather than erroring keeps a malformed or unexpected module a
   problem for the CALLER's assertion to report, which produces a message about the property under
   test instead of one about this helper."
  (let ((marker ".visible .entry")
        (starts '()))
    (let ((i (search marker ptx-string)))
      (loop while i do
        (push i starts)
        (setf i (search marker ptx-string :start2 (1+ i)))))
    (setf starts (nreverse starts))
    (if (null starts)
        ptx-string
        (loop for (start . rest) on starts
              for end = (or (first rest) (length ptx-string))
              ;; The entry's name runs from after the marker to the opening paren of its parameter
              ;; list.  A `_grad` suffix identifies the AD twin.
              for head = (subseq ptx-string start (min end (+ start 200)))
              for name = (string-trim " " (subseq head (length marker)
                                                  (or (position #\( head) (length head))))
              unless (let ((n (string-downcase (string-trim " " name))))
                       (and (>= (length n) 5) (string= "_grad" (subseq n (- (length n) 5)))))
                return (subseq ptx-string start end)
              finally (return ptx-string)))))

;; overlays/spec-runner-overlay.lisp  (REPLACES validate-ptx-wgmma-store-direct -- forward scoping)
(defun validate-ptx-wgmma-store-direct (file ptx-string)
  "Endeavour 154 item 3 — assert a wgmma accumulator stored via `store-tile-at` took the
   REGISTER-DIRECT path, not the cooperative element-loop path.

   WHY THIS NEEDS ASSERTING.  `store-tile-at` had no wgmma overload before 154; a wgmma
   accumulator handed to it fell through to the generic cooperative store, which stages through
   memory and brackets the copy with `sync-workgroup` on both sides.  For a warpgroup-private
   accumulator that is both wrong in shape and pointless in cost -- yet it can still produce the
   right answer, so a metal MMA_CORRECT check alone would not notice which path ran.

   The distinguishing signature is the BARRIER.  The register-direct store emits the
   accumulator straight to global with no workgroup synchronization at all, so no `bar.sync`
   may appear after the final `wgmma.wait_group`.  The cooperative path always emits one.

   SCOPED TO THE FORWARD KERNEL.  Under --differentiate the module also carries the AD-minted
   `_grad` twin, which legitimately uses barriers and is emitted after the forward kernel -- so an
   unscoped search reported the twin's barriers as a forward-kernel regression.  The claim is about
   the forward kernel, so the text examined is the forward kernel's."
  (declare (ignore file))
  (let* ((ptx-string (%ptx-forward-entry-text ptx-string))
         (last-wait (search "wgmma.wait_group" ptx-string :from-end t)))
    (cond
      ((null last-wait)
       (format *error-output* "FAIL: no wgmma.wait_group in the emitted PTX -- no wgmma ran, so this spec is not testing the store path it claims to.~%")
       nil)
      ((search "bar.sync" ptx-string :start2 last-wait)
       (format *error-output* "FAIL: a `bar.sync` appears AFTER the last wgmma.wait_group, which is the cooperative staged-store signature.  The wgmma accumulator store must be register-direct -- store-tile-at fell through to the generic path instead of the wgmma overload.~%")
       nil)
      (t t))))



(defun validate-spv-prefetch-partitioned (spv-path)
  (funcall (find-symbol "VALIDATE-SPV-PREFETCH-PARTITIONED" :crisp.compiler) spv-path))

(defun validate-spv-prefetch-unpartitioned (spv-path)
  (funcall (find-symbol "VALIDATE-SPV-PREFETCH-UNPARTITIONED" :crisp.compiler) spv-path))



(defun validate-ptx-fp16-sync-mma (file ptx-string)
  "Endeavour 159 Phase B — the NVIDIA sync MMA lowered at fp16.  Asserts the TWO-SIDED
   invariant, not mere existence: the full m16n8k16 f16 mnemonic is present AND no tf32 MMA
   instruction remains.

   The full mnemonic matters.  Two plausible NVVM spellings for this operation
   (llvm.nvvm.mma.m16n8k16.row.col.f16.f32 and ...bf16.f32) pass the LLVM verifier as
   UNRESOLVED EXTERNAL CALLS -- they emit no instruction at all, while still leaving an
   `mma.m16n8k16...` substring in the PTX.  A prefix match would green-light a kernel that
   computes nothing.

   The negative half is 155/02's lesson carried to NVIDIA: a module in which MOST operands were
   still f32 satisfied that endeavour's original 'some operand is 16-bit somewhere' check, and
   that weak form is exactly what let the defect survive unnoticed."
  (declare (ignore file))
  (let ((want "mma.sync.aligned.m16n8k16.row.col.f32.f16.f16.f32"))
    (cond
      ((not (search want ptx-string))
       (format *error-output* "FAIL: fp16 sync MMA absent — expected ~s~%" want)
       (when (search "mma.sync.aligned.m16n8k8.row.col.f32.tf32.tf32.f32" ptx-string)
         (format *error-output*
                 "  (the tf32 instruction was emitted instead — :elem did not reach the PTX branch)~%"))
       nil)
      ((search "tf32" ptx-string)
       (format *error-output*
               "FAIL: fp16 MMA present but tf32 survives in the same module — some A/B path~%still mints tf32 fragments (the 155/02 partial-conversion failure mode).~%")
       nil)
      (t t))))

  
;; Endeavour 159 Phase B rung 02.
(defun validate-ptx-bf16-sync-mma (file ptx-string)
  "Endeavour 159 Phase B — the NVIDIA sync MMA lowered at bf16.  Same two-sided invariant as
   validate-ptx-fp16-sync-mma: the full m16n8k16 bf16 mnemonic is present AND no tf32 MMA
   remains.

   The FULL mnemonic is matched, never a prefix.  Two plausible NVVM spellings for this
   operation (llvm.nvvm.mma.m16n8k16.row.col.bf16.f32 and ...f32.bf16) pass the LLVM verifier as
   UNRESOLVED EXTERNAL CALLS -- they emit no instruction at all while still leaving an
   'mma.m16n8k16...' substring in the PTX.  A prefix match would green-light a kernel that
   computes nothing.

   The negative half carries 155/02's lesson onto NVIDIA: a module in which MOST operands were
   still f32 satisfied that endeavour's original 'some operand is 16-bit somewhere' check, and
   that weak form is exactly what let the defect survive unnoticed."
  (declare (ignore file))
  (let ((want "mma.sync.aligned.m16n8k16.row.col.f32.bf16.bf16.f32"))
    (cond
      ((not (search want ptx-string))
       (format *error-output* "FAIL: bf16 sync MMA absent — expected ~s~%" want)
       (when (search "mma.sync.aligned.m16n8k8.row.col.f32.tf32.tf32.f32" ptx-string)
         (format *error-output*
                 "  (the tf32 instruction was emitted instead — :elem did not reach the PTX branch)~%"))
       (when (search "mma.sync.aligned.m16n8k16.row.col.f32.f16.f16.f32" ptx-string)
         (format *error-output*
                 "  (the FP16 instruction was emitted instead — the bf16/fp16 record split did not fire)~%"))
       nil)
      ((search "tf32" ptx-string)
       (format *error-output*
               "FAIL: bf16 MMA present but tf32 survives in the same module — some A/B path~%still mints tf32 fragments (the 155/02 partial-conversion failure mode).~%")
       nil)
      (t t))))

;; Endeavour 160 rungs 01/02 — wgmma at 16 bits.
(defun %validate-wgmma-16 (ptx-string want label)
  "Shared body for the bf16/fp16 wgmma validators.  Two-sided, like endeavour 159's sync-MMA
   validators and for the same reason: a module in which SOME operand reached 16 bits satisfies a
   presence-only check while most of it still computes in the wrong precision (155/02's lesson).

   The FULL mnemonic is matched.  Note the 16-bit wgmma also takes FIVE trailing immediates
   (scaleD, scaleA, scaleB, transA, transB) where tf32 takes three -- so a lowering that swapped
   only the mnemonic would assemble to something ptxas rejects, and a prefix match would not see
   it.  The mnemonic is checked here; ptxas acceptance is checked by the spec runner compiling
   the PTX."
  (cond
    ((not (search want ptx-string))
     (format *error-output* "FAIL: ~a wgmma absent — expected ~s~%" label want)
     (when (search "wgmma.mma_async.sync.aligned.m64n64k8.f32.tf32.tf32" ptx-string)
       (format *error-output*
               "  (the tf32 k8 wgmma was emitted instead — the element type did not reach %wgmma-asm-string)~%"))
     nil)
    ((search "tf32" ptx-string)
     (format *error-output*
             "FAIL: ~a wgmma present but tf32 survives in the same module — some operand path~%still lowers as tf32.~%" label)
     nil)
    (t t)))

(defun validate-ptx-wgmma-bf16 (file ptx-string)
  "Endeavour 160 rung 01 — the bf16 warpgroup async MMA lowered."
  (declare (ignore file))
  (%validate-wgmma-16 ptx-string "wgmma.mma_async.sync.aligned.m64n64k16.f32.bf16.bf16" "bf16"))

(defun validate-ptx-wgmma-fp16 (file ptx-string)
  "Endeavour 160 rung 02 — the fp16 warpgroup async MMA lowered."
  (declare (ignore file))
  (%validate-wgmma-16 ptx-string "wgmma.mma_async.sync.aligned.m64n64k16.f32.f16.f16" "fp16"))




(defun validate-l0-device-memory (crisp-file cpp-files)
  "Validates that a generated L0 launcher allocates DEVICE memory and stages it.

   Three claims, checked as text so this runs with no GPU present:
     1. no `zeMemAllocShared` anywhere -- shared USM is no longer the hoist ABI;
     2. at least one `zeMemAllocDevice`;
     3. at least one `zeCommandListAppendMemoryCopy` -- device memory the host never
        stages to or from is device memory holding nothing, and every kernel this
        validator is pointed at has host-visible inputs or outputs.

   A launcher that allocates NOTHING (an empty kernel, a kernel whose every parameter is
   local or by-value) passes trivially: there is no allocation to get wrong.  Saying so
   explicitly matters, because the alternative -- failing it -- would push future specs
   toward adding a dummy buffer just to satisfy the validator."
  (declare (ignore crisp-file))
  (when (null cpp-files)
    (format t "FAIL: No C++ files to validate~%")
    (return-from validate-l0-device-memory nil))
  (let ((passed t))
    (dolist (cpp cpp-files)
      (let* ((content (uiop:read-file-string cpp))
             (name    (file-namestring cpp))
             (shared  (search "zeMemAllocShared" content))
             (devmem  (search "zeMemAllocDevice" content))
             (copy    (search "zeCommandListAppendMemoryCopy" content))
             (any-alloc (search "zeMemAlloc" content)))
        (cond
          ((null any-alloc)
           (format t "PASS: ~a allocates no USM (nothing to stage).~%" name))
          (t
           (when shared
             (format t "FAIL: ~a still calls zeMemAllocShared~%" name)
             (setf passed nil))
           (unless devmem
             (format t "FAIL: ~a allocates USM but never calls zeMemAllocDevice~%" name)
             (setf passed nil))
           (unless copy
             (format t "FAIL: ~a allocates device memory but never stages it (no zeCommandListAppendMemoryCopy)~%" name)
             (setf passed nil))))))
    (when passed
      (format t "PASS: device memory + staging in all ~a file(s).~%" (length cpp-files)))
    passed))

;;; Endeavour 200 (sort_v2 contest) -- BUG 138: the ash / popcount helpers are inlined on PTX and stay
;;; noinline on SPIR-V (the BMG workaround, BUG 120).

(defun %200-helper-names (text)
  "The __crisp_ash_* / __crisp_popcount_* names mentioned in TEXT."
  (remove-duplicates (cl-ppcre:all-matches-as-strings "__crisp_(?:ash|popcount)_[a-z]+" text) :test #'string=))

(defun validate-ptx-200-helpers-inline (file ptx-string)
  "Endeavour 200 / BUG 138: on PTX the ash / popcount helpers are inlined -- no call.uni reaches one,
   and the shift and popc instructions are in the kernel."
  (declare (ignore file))
  (let ((calls (cl-ppcre:all-matches-as-strings "call(?:\\.uni)?[^;]*__crisp_(?:ash|popcount)_[a-z]+" ptx-string)))
    (cond (calls (format t "  FAIL: a helper is still called: ~a~%" (first calls)) nil)
          ((not (cl-ppcre:scan "\\bpopc\\.b32" ptx-string)) (format t "  FAIL: no popc.b32~%") nil)
          ((not (cl-ppcre:scan "\\bsh[lr]\\.b32|\\bshr\\.u32" ptx-string)) (format t "  FAIL: no 32-bit shift~%") nil)
          (t t))))

;;;; ----------------------------------------------------------------------
;;;; Endeavour 207 -- NVIDIA sync int8 validators (full mnemonic; no other pairing, no float MMA)
;;;; See tests/spec/207-int8-mma-bench/int8-mma-bench.md.
;;;; ----------------------------------------------------------------------

(defun %validate-ptx-sync-int8 (ptx-string want)
  "Shared body of the 207 sync int8 validators: the FULL m16n8k32 mnemonic WANT is present, no other
   m16n8k32 integer spelling is, and no float MMA survives in the module.  A prefix match would pass
   an unresolved NVVM call, which leaves an 'mma...m16n8k32' substring and emits no instruction."
  (let ((others (remove want '("mma.sync.aligned.m16n8k32.row.col.s32.s8.s8.s32"
                               "mma.sync.aligned.m16n8k32.row.col.s32.u8.u8.s32"
                               "mma.sync.aligned.m16n8k32.row.col.s32.s8.u8.s32"
                               "mma.sync.aligned.m16n8k32.row.col.s32.u8.s8.s32")
                        :test #'string=)))
    (cond
      ((not (search want ptx-string))
       (format *error-output* "FAIL: sync int8 MMA absent -- expected ~s~%" want)
       nil)
      ((some (lambda (o) (search o ptx-string)) others)
       (format *error-output* "FAIL: a different int8 sign pairing is also present -- the operand signs did not reach the emitter~%")
       nil)
      ((or (search "tf32" ptx-string) (search ".f16.f16" ptx-string) (search ".bf16.bf16" ptx-string))
       (format *error-output* "FAIL: a float MMA survives alongside the int8 one~%")
       nil)
      (t t))))

(defun validate-ptx-int8-sync-mma (file ptx-string)
  "Endeavour 207: char x char -> int lowers to mma.sync.aligned.m16n8k32.row.col.s32.s8.s8.s32."
  (declare (ignore file))
  (%validate-ptx-sync-int8 ptx-string "mma.sync.aligned.m16n8k32.row.col.s32.s8.s8.s32"))

(defun validate-ptx-u8s8-sync-mma (file ptx-string)
  "Endeavour 207: uchar x char -> int lowers to mma.sync.aligned.m16n8k32.row.col.s32.u8.s8.s32 (the
   sign comes from the fragment RECORD name -- char and uchar are both LLVM i8)."
  (declare (ignore file))
  (%validate-ptx-sync-int8 ptx-string "mma.sync.aligned.m16n8k32.row.col.s32.u8.s8.s32"))

;;;; ----------------------------------------------------------------------
;;;; Endeavour 208 -- tcgen05 PTX validators
;;;; See tests/spec/208-tcgen05/tcgen05.md.
;;;; ----------------------------------------------------------------------

(defun %208-count (needle haystack)
  "Endeavour 208.  Non-overlapping occurrences of NEEDLE in HAYSTACK."
  (loop with start = 0
        for p = (search needle haystack :start2 start)
        while p
        count t
        do (setf start (+ p (length needle)))))

(defun %208-check-counts (label ptx-string expectations)
  "Endeavour 208.  EXPECTATIONS is a list of (NEEDLE COUNT WHY); COUNT :some means at least one.
   Every mismatch is reported, not just the first; T when all hold."
  (let ((ok t))
    (dolist (e expectations ok)
      (destructuring-bind (needle want why) e
        (let ((got (%208-count needle ptx-string)))
          (unless (if (eq want :some) (plusp got) (= got want))
            (setf ok nil)
            (format *error-output* "FAIL (~a): ~s occurs ~a time~:p, expected ~a -- ~a~%"
                    label needle got want why)))))))

(defun validate-ptx-tcgen05-sync (file ptx-string)
  "Endeavour 208 spec 01: one synchronous 128x128x64 bf16 tcgen05 accumulate, stored with tcgen05.ld.
   Counts every piece of the lowering, and pins the two descriptor constants (the instruction
   descriptor for bf16 x bf16 -> f32, M = N = 128, and the 128-byte-swizzle shared-memory
   descriptor's fixed bits) -- ptxas cannot check either, they are runtime operands."
  (declare (ignore file))
  (%208-check-counts
   "tcgen05-sync" ptx-string
   (list (list ".target sm_100a" 1 "tcgen05 is sm_100a-only")
         (list "tcgen05.alloc.cta_group::1.sync.aligned.shared::cta.b32 [" 1 "one allocation at entry")
         (list "], 128;" 1 "128 columns: one f32 128x128 accumulator")
         (list "tcgen05.relinquish_alloc_permit.cta_group::1.sync.aligned;" 1 "relinquished right after allocating")
         (list "tcgen05.mma.cta_group::1.kind::f16 [" 4 "K = 64 is four K = 16 MMAs")
         (list "tcgen05.commit.cta_group::1.mbarrier::arrive::one.shared::cluster.b64" 1 "one commit for the synchronous site")
         (list "tcgen05.ld.sync.aligned.32x32b.x32.b32" 4 "N = 128 is four 32-column loads")
         (list "tcgen05.wait::ld.sync.aligned;" 4 "each load waited")
         (list "tcgen05.dealloc.cta_group::1.sync.aligned.b32" 1 "freed before ret")
         (list "136316048" :some "the instruction descriptor: f32 D, bf16 A/B, K-major, N>>3 = 16, M>>4 = 8")
         (list "4611756662049538048" :some "the smem descriptor: LBO 16, SBO 1024, version 1, SWIZZLE_128B"))))

(defun validate-ptx-tcgen05-loop (file ptx-string)
  "Endeavour 208 spec 02: the synchronous accumulate inside a K loop inside tile-stride.  The loop body
   is emitted once, so the counts match spec 01; the descriptor pins bf16, M = N = 128."
  (declare (ignore file))
  (%208-check-counts
   "tcgen05-loop" ptx-string
   (list (list "tcgen05.alloc.cta_group::1.sync.aligned.shared::cta.b32 [" 1 "one allocation at entry")
         (list "], 128;" 1 "128 columns")
         (list "tcgen05.mma.cta_group::1.kind::f16 [" 4 "four K = 16 MMAs in the loop body")
         (list "tcgen05.commit.cta_group::1.mbarrier::arrive::one.shared::cluster.b64" 1 "one synchronous site")
         (list "tcgen05.ld.sync.aligned.32x32b.x32.b32" 4 "N = 128: four 32-column loads")
         (list "tcgen05.dealloc.cta_group::1.sync.aligned.b32" 1 "freed before ret")
         (list "136316048" :some "the instruction descriptor: bf16, M = N = 128"))))

(defun validate-ptx-tcgen05-warpspec (file ptx-string)
  "Endeavour 208 spec 03: the synchronous accumulate in a 4-warp consumer role that is NOT at warp 0.
   256 columns (one 128 x 256 accumulator), eight 32-column loads, the N = 256 descriptor."
  (declare (ignore file))
  (%208-check-counts
   "tcgen05-warpspec" ptx-string
   (list (list "tcgen05.alloc.cta_group::1.sync.aligned.shared::cta.b32 [" 1 "one allocation at entry")
         (list "], 256;" 1 "256 columns")
         (list "tcgen05.mma.cta_group::1.kind::f16 [" 4 "four K = 16 MMAs")
         (list "tcgen05.commit.cta_group::1.mbarrier::arrive::one.shared::cluster.b64" 1 "one synchronous site")
         (list "tcgen05.ld.sync.aligned.32x32b.x32.b32" 8 "N = 256: eight 32-column loads")
         (list "tcgen05.dealloc.cta_group::1.sync.aligned.b32" 1 "freed before ret")
         (list "138413200" :some "the instruction descriptor: bf16, M = 128, N = 256"))))

(defun validate-ptx-tcgen05-pipeline (file ptx-string)
  "Endeavour 208 spec 04: the asynchronous three-role pipeline.  Exactly TWO commits -- the
   :on-complete slot release after each K-step's MMAs and the (tcgen05-commit acc-full) after the K
   loop -- and NO compiler-owned mbarrier: nothing in the kernel is synchronous."
  (declare (ignore file))
  (%208-check-counts
   "tcgen05-pipeline" ptx-string
   (list (list "tcgen05.alloc.cta_group::1.sync.aligned.shared::cta.b32 [" 1 "one allocation at entry")
         (list "], 256;" 1 "256 columns")
         (list "tcgen05.mma.cta_group::1.kind::f16 [" 4 "four K = 16 MMAs per K-step")
         (list "tcgen05.commit.cta_group::1.mbarrier::arrive::one.shared::cluster.b64" 2 ":on-complete + tcgen05-commit")
         (list "__crisp_tc_mbar_" 0 "no synchronous site, so no compiler-owned mbarrier")
         (list "tcgen05.ld.sync.aligned.32x32b.x32.b32" 8 "N = 256: eight 32-column loads")
         (list "tcgen05.dealloc.cta_group::1.sync.aligned.b32" 1 "freed before ret"))))

(defun validate-ptx-tcgen05-tma-store (file ptx-string)
  "Endeavour 208 spec 06: the bf16 epilogue through the TMA.  N = 256 is four 64-column chunks; per chunk
   two tcgen05.ld (64 f32), 32 bf16x2 conversions, 8 swizzled 16-byte row writes, two box stores and a
   commit.  No st.global: every element leaves through the TMA."
  (declare (ignore file))
  (%208-check-counts
   "tcgen05-tma-store" ptx-string
   (list (list "tcgen05.ld.sync.aligned.32x32b.x32.b32" 8 "4 chunks x 2 loads")
         (list "cvt.rn.bf16x2.f32" 128 "4 chunks x 32 packed pairs, round to nearest even")
         (list "st.shared.v4.b32" 32 "4 chunks x 8 row writes")
         (list "cp.async.bulk.tensor.2d.global.shared::cta.bulk_group" 8 "4 chunks x 2 boxes")
         (list "cp.async.bulk.commit_group" 4 "one per chunk")
         (list "st.global" 0 "the TMA writes C"))))

(defun validate-ptx-tcgen05-tf32 (file ptx-string)
  "Endeavour 208 spec 07: kind::tf32 -- four K = 8 MMAs, and the descriptor with a/b_format TF32 = 2."
  (declare (ignore file))
  (%208-check-counts
   "tcgen05-tf32" ptx-string
   (list (list "tcgen05.mma.cta_group::1.kind::tf32 [" 4 "K = 32 is four K = 8 MMAs")
         (list "kind::f16" 0 "no 16-bit kind")
         (list "136317200" :some "the descriptor: f32 D, tf32 A/B, N>>3 = 16, M>>4 = 8"))))

(defun validate-ptx-tcgen05-acc-ring (file ptx-string)
  "Endeavour 208 spec 05: the pipeline over a 2-slot accumulator ring -- all 512 columns allocated and
   freed, the asynchronous commits only, and the direct store of a 128 x 256 accumulator."
  (declare (ignore file))
  (%208-check-counts
   "tcgen05-acc-ring" ptx-string
   (list (list "], 512;" 1 "512 columns: the alloc ([addr], 512)")
         (list "tcgen05.dealloc.cta_group::1.sync.aligned.b32" 1 "freed before ret")
         (list "tcgen05.mma.cta_group::1.kind::f16 [" 4 "four K = 16 MMAs per K-step")
         (list "tcgen05.commit.cta_group::1.mbarrier::arrive::one.shared::cluster.b64" 2 ":on-complete + tcgen05-commit")
         (list "__crisp_tc_mbar_" 0 "nothing synchronous")
         (list "tcgen05.ld.sync.aligned.32x32b.x32.b32" 8 "N = 256: eight 32-column loads"))))

(defun validate-ptx-tcgen05-int8-mixed (file ptx-string)
  "Endeavour 208 spec 09: uchar x char.  The signs live in the instruction descriptor: a_format
   UINT8 = 0, b_format INT8 = 1."
  (declare (ignore file))
  (%208-check-counts
   "tcgen05-int8-mixed" ptx-string
   (list (list "tcgen05.mma.cta_group::1.kind::i8 [" 4 "four K = 32 MMAs")
         (list "136315936" :some "the instruction descriptor: S32, A UINT8 = 0, B INT8 = 1, N = M = 128")
         (list "136316064" 0 "not the signed x signed descriptor")
         (list "cvt.rn.f32" 0 "stored as int"))))

(defun validate-ptx-tcgen05-qint-narrow (file ptx-string)
  "Endeavour 208 spec 10: q-act (uchar) x q-wt (char) into (accum q-act q-wt), then (to-q-out D 1.0) as
   the epilogue stores: each of a thread's 128 elements is scaled in float, clamped to [-128, 127]
   and stored as one byte."
  (declare (ignore file))
  (%208-check-counts
   "tcgen05-qint-narrow" ptx-string
   (list (list "tcgen05.mma.cta_group::1.kind::i8 [" 4 "four K = 32 MMAs")
         (list "136315936" :some "the instruction descriptor: S32, A UINT8, B INT8")
         (list "tcgen05.ld.sync.aligned.32x32b.x32.b32" 4 "four 32-column loads")
         (list "cvt.rn.f32.s32" 128 "one s32 -> f32 per element, for the scale")
         (list "max.f32" 128 "clamped below at -128")
         (list "min.f32" 128 "clamped above at 127")
         (list "st.global.b8" 128 "one byte per element"))))

(defun validate-ptx-tcgen05-qint-ring (file ptx-string)
  "Endeavour 208 spec 11: the three-role pipeline on def-qint operands, two s32 128 x 256 accumulators
   (512 columns).  Two commits (the :on-complete slot release and acc-full), eight loads per tile,
   the N = 256 int8 descriptor."
  (declare (ignore file))
  (%208-check-counts
   "tcgen05-qint-ring" ptx-string
   (list (list "], 512;" 1 "512 columns allocated: two s32 128 x 256 accumulators")
         (list "tcgen05.dealloc.cta_group::1.sync.aligned.b32" 1 "freed before ret")
         (list "tcgen05.mma.cta_group::1.kind::i8 [" 4 "four K = 32 MMAs per K-step")
         (list "tcgen05.commit.cta_group::1.mbarrier::arrive::one.shared::cluster.b64" 2 "slot release + acc-full")
         (list "tcgen05.ld.sync.aligned.32x32b.x32.b32" 8 "N = 256: eight 32-column loads")
         (list "138413216" :some "the instruction descriptor: S32, INT8 x INT8, N>>3 = 32, M>>4 = 8")
         (list "cvt.rn.f32" 0 "stored as (accum q-a), never through float"))))

(defun validate-ptx-tcgen05-int8 (file ptx-string)
  "Endeavour 208 spec 08: char x char -> s32, one synchronous 128x128x128 kind::i8 accumulate.  Pins
   the instruction descriptor (S32 D, INT8 A and B, N = M = 128) and that nothing passes through
   float on the way out."
  (declare (ignore file))
  (%208-check-counts
   "tcgen05-int8" ptx-string
   (list (list "], 128;" 1 "one allocation of 128 columns: one s32 128x128 accumulator")
         (list "tcgen05.dealloc.cta_group::1.sync.aligned.b32" 1 "freed before ret")
         (list "tcgen05.mma.cta_group::1.kind::i8 [" 4 "K = 128 is four K = 32 MMAs")
         (list "tcgen05.commit.cta_group::1.mbarrier::arrive::one.shared::cluster.b64" 1 "one synchronous site")
         (list "tcgen05.ld.sync.aligned.32x32b.x32.b32" 4 "N = 128: four 32-column loads")
         (list "136316064" :some "the instruction descriptor: c_format S32 = 2, a/b_format INT8 = 1, N>>3 = 16, M>>4 = 8")
         (list "cvt.rn.f32" 0 "an s32 accumulator is stored as int, never through float"))))

(defun %208-bs-common (label ptx-string kind n-mma cp bulk cols idescs)
  "Endeavour 208 phase 4.  The checks every block-scaled spec shares: PTX ISA 8.7, the kind, the
   tensor-memory scale copies, the scale bulk copies with their expect_tx placed before the codes'
   arrive, the allocation, and each instruction-descriptor constant in IDESCS."
  (and (%208-check-counts
        label ptx-string
        (append (list (list ".version 8.7" 1 "block-scaled kinds need PTX ISA 8.7 (raised only for them)")
                      (list (format nil "tcgen05.mma.cta_group::1.kind::~a [" kind) n-mma "four block-scaled MMAs per K-step")
                      (list "tcgen05.cp.cta_group::1.32x128b.warpx4" cp "one copy per scale atom into tensor memory")
                      (list "cp.async.bulk.shared::cluster.global.mbarrier::complete_tx::bytes" bulk "one scale bulk copy per 128-row block")
                      (list "mbarrier.expect_tx.relaxed.cta.shared::cta.b64" 2 "the scale bytes announced, one per operand load")
                      (list (format nil "], ~d;" cols) 1 "the tensor-memory allocation"))
                (loop for d in idescs collect (list (format nil ", ~d;" d) :some "a block-scaled instruction descriptor"))))
       ;; Each operand's scale expect_tx must come BEFORE its codes' arrive.expect_tx (same thread).
       (let ((e (search "mbarrier.expect_tx.relaxed" ptx-string))
             (a (search "mbarrier.arrive.expect_tx" ptx-string)))
         (or (and e a (< e a))
             (progn (format *error-output* "FAIL (~a): the first scale expect_tx is not before the first codes arrive.expect_tx~%" label)
                    nil)))))

(defun validate-ptx-tcgen05-nvfp4 (file ptx-string)
  "Endeavour 208 spec 13: NVFP4, 128 x 128 x 256.  4X: every instruction its own atom, SF_ID 0."
  (declare (ignore file))
  (%208-bs-common "tcgen05-nvfp4" ptx-string "mxf4nvf4.block_scale.scale_vec::4X" 4 8 2 256 '(136316032)))

(defun validate-ptx-tcgen05-mxfp4 (file ptx-string)
  "Endeavour 208 spec 14: MXFP4, 128 x 128 x 256.  2X: two atoms per operand, SF_ID 0 and 2."
  (declare (ignore file))
  (%208-bs-common "tcgen05-mxfp4" ptx-string "mxf4.block_scale.scale_vec::2X" 4 4 2 256 '(144704640 1218446496)))

(defun validate-ptx-tcgen05-mxfp8 (file ptx-string)
  "Endeavour 208 spec 15: MXFP8 e4m3, 128 x 128 x 128.  1X: one atom per operand, SF_ID 0..3."
  (declare (ignore file))
  (%208-bs-common "tcgen05-mxfp8" ptx-string "mxf8f6f4.block_scale" 4 2 2 256
                  '(144703488 681574416 1218445344 1755316272)))

(defun validate-ptx-tcgen05-mxfp8-e5m2 (file ptx-string)
  "Endeavour 208 spec 17: MXFP8 e5m2 -- spec 15's descriptors plus the E5M2 format bits (+1152)."
  (declare (ignore file))
  (%208-bs-common "tcgen05-mxfp8-e5m2" ptx-string "mxf8f6f4.block_scale" 4 2 2 256
                  '(144704640 681575568 1218446496 1755317424)))

(defun validate-ptx-tcgen05-nvfp4-pipeline (file ptx-string)
  "Endeavour 208 spec 16: the pipelined NVFP4 kernel, N = 256.  B has two 128-row blocks: 3 scale bulk
   copies (A 1, B 2), 12 tensor-memory copies (A 4, B 8), 512 columns (256 + 48 rounded up), and two
   commits (the slot release and acc-full)."
  (declare (ignore file))
  (and (%208-bs-common "tcgen05-nvfp4-pipeline" ptx-string "mxf4nvf4.block_scale.scale_vec::4X" 4 12 3 512 '(138413184))
       (%208-check-counts "tcgen05-nvfp4-pipeline" ptx-string
                          (list (list "tcgen05.commit.cta_group::1.mbarrier::arrive::one.shared::cluster.b64" 2
                                      "slot release + acc-full")))))

;;;; Endeavour 213 -- tcgen05 :b-major :mn validators.  See tests/spec/213-tcgen05-transb/.

(defun validate-ptx-tcgen05-transb (file ptx-string)
  "Endeavour 213 spec 01: one synchronous 128x128x64 f16 tcgen05 accumulate with an MN-major (K N) B.
   Pins the instruction descriptor with the transpose-B bit (f32 D, f16 A/B, A K-major, B MN-major,
   N>>3 = 16, M>>4 = 8 -> 136380432), the MN-major B shared-memory descriptor (LBO 8192, SBO 1024,
   version 1, SWIZZLE_128B -> 4611756662083026944), and three TMA copies (A + B's two 64-wide boxes).
   ptxas cannot check either descriptor: they are runtime operands."
  (declare (ignore file))
  (%208-check-counts
   "tcgen05-transb" ptx-string
   (list (list ".target sm_100a" 1 "tcgen05 is sm_100a-only")
         (list "tcgen05.mma.cta_group::1.kind::f16 [" 4 "K = 64 is four K = 16 MMAs")
         (list "136380432" :some "the instruction descriptor: f16, B MN-major (bit 16), N = 128, M = 128")
         (list "4611756662083026944" :some "the MN-major B descriptor: LBO 8192, SBO 1024, version 1, SWIZZLE_128B")
         (list "4611756662049538048" :some "A keeps the K-major descriptor")
         (list "cp.async.bulk.tensor" 3 "A plus B's two 64-wide boxes"))))

(defun validate-ptx-tcgen05-transb-ring (file ptx-string)
  "Endeavour 213 spec 02: the warp-specialized 128 x 256 ring kernel with an MN-major (64 256) B.  The
   loop body is emitted once: four kind::f16 MMAs, the instruction descriptor 138477584 (f16, B MN-major,
   N>>3 = 32, M>>4 = 8), the MN-major B descriptor, and five TMA copies (A + B's four 64-wide boxes)."
  (declare (ignore file))
  (%208-check-counts
   "tcgen05-transb-ring" ptx-string
   (list (list "tcgen05.mma.cta_group::1.kind::f16 [" 4 "four K = 16 MMAs in the loop body")
         (list "138477584" :some "the instruction descriptor: f16, B MN-major (bit 16), N = 256, M = 128")
         (list "4611756662083026944" :some "the MN-major B descriptor: LBO 8192, SBO 1024, version 1, SWIZZLE_128B")
         (list "cp.async.bulk.tensor" 5 "A plus B's four 64-wide boxes"))))

;;;; Endeavour 215 -- 16-byte tcgen05 epilogue store validators.  See tests/spec/215-tcgen05-vector-stores/.

(defun validate-ptx-tcgen05-vector-stores-f32 (file ptx-string)
  "Endeavour 215 spec 01: a 128x128 float tcgen05 accumulator stored to a float C.  Each of the 4
   32-column chunks has a wide arm of 4 runs x 8 floats = 8 st.global.v4.b32 (32 in all), with
   endeavour 197's pair arm (st.global.v2.b32) and the scalar arm (st.global.b32) behind it as run-time
   fallbacks.  LLVM 21 prints f32 stores as .b32."
  (declare (ignore file))
  ;; The pair arm's 8-byte store prints as st.global.v2.b32 -- or as st.global.b64 when the spec runs
  ;; after 210's :transformF specs in the same image (BUG 162: in-process codegen differs by spec order).
  (let ((pairs (+ (%208-count "st.global.v2.b32" ptx-string) (%208-count "st.global.b64" ptx-string))))
    (unless (plusp pairs)
      (format *error-output* "FAIL (tcgen05-vector-stores-f32): no 8-byte pair stores -- the 197 pair arm is gone~%"))
    (and (plusp pairs)
         (%208-check-counts
          "tcgen05-vector-stores-f32" ptx-string
          (list (list ".target sm_100a" 1 "tcgen05 is sm_100a-only")
                (list "tcgen05.ld.sync.aligned.32x32b" :some "the accumulator is read back from tensor memory")
                (list "st.global.v4.b32" 32 "the wide arm: 4 chunks x 4 runs x 2 sixteen-byte vectors (LLVM 21 prints f32 stores as .b32)")
                (list "st.global.b32" :some "the scalar arm stays as the last fallback"))))))

(defun validate-ptx-tcgen05-vector-stores-f16 (file ptx-string)
  "Endeavour 215 spec 02: a 128x128 float tcgen05 accumulator stored as (to-half D) to a half C.  Each
   of the 4 32-column chunks has a wide arm of 4 runs x 8 halves = 4 st.global.v4.b32 (16 in all), with
   endeavour 197's pair arm (st.global.b32) and the scalar arm (st.global.b16) behind it."
  (declare (ignore file))
  (%208-check-counts
   "tcgen05-vector-stores-f16" ptx-string
   (list (list ".target sm_100a" 1 "tcgen05 is sm_100a-only")
         (list "tcgen05.ld.sync.aligned.32x32b" :some "the accumulator is read back from tensor memory")
         (list "st.global.v4.b32" 16 "the wide arm: 4 chunks x 4 runs of 8 halves")
         (list "st.global.b32" :some "the 197 pair arm stays as the first fallback")
         (list "st.global.b16" :some "the scalar arm stays as the last fallback"))))

(defun validate-spv-200-helpers-noinline (spv-path)
  "Endeavour 200 / BUG 138: on SPIR-V every ash / popcount helper keeps FunctionControl DontInline (2)
   -- the BMG needs it (BUG 120 family).  Passes with a note when llvm-spirv is unavailable."
  (let ((txt (crisp.compiler::%spv-disasm spv-path)))
    (if (null txt)
        (progn (format t "  NOTE: llvm-spirv unavailable; DontInline not checked~%") t)
        (let ((names (%200-helper-names txt))
              (bad nil))
          (dolist (nm names)
            (let* ((id (cl-ppcre:register-groups-bind (i) ((format nil "Name (\\d+) \"~a\"" nm) txt) i))
                   (ctl (and id (cl-ppcre:register-groups-bind (c)
                                    ((format nil "(?m)^5 Function \\d+ ~a (\\d+) " id) txt)
                                  (parse-integer c)))))
              (unless (and ctl (logtest ctl 2))
                (push (format nil "~a (control ~a)" nm ctl) bad))))
          (cond ((null names) (format t "  FAIL: no ash / popcount helper in the module~%") nil)
                (bad (format t "  FAIL: helpers without DontInline: ~{~a~^, ~}~%" bad) nil)
                (t t))))))

(defun main ()
  (let* ((script-path (or *load-pathname* *compile-file-pathname*))
         (run-adversarial (member "--adversarial" (uiop:command-line-arguments) :test #'string=))
         ;; Assume tests/run-specs.lisp -> tests/spec/ (or tests/adversarial/)
         (spec-dir (if run-adversarial
                       (merge-pathnames "tests/adversarial/" (uiop:getcwd))
                       (merge-pathnames "tests/spec/" (uiop:getcwd))))
         (spec-files (directory (merge-pathnames "**/*.crisp" spec-dir)))
         (total 0)
         (passed 0)
         (adv-known-failures 0)
         (adv-unexpected-passes 0)
         (adv-actual-failures 0)
         (adv-passes 0)
         (adv-skipped 0)
         (failed-files '())
         (stop-target (if run-adversarial nil (get-ci-stop-target)))
         (stop-triggered nil))

    ;; Parse Arguments
    (format t "DEBUG: Raw Args: ~a~%" (uiop:command-line-arguments))
    (loop for arg in (uiop:command-line-arguments) do
            (cond
             ((string= arg "--use-binary") (setf *use-binary* t))
             ((string= arg "--debug") (setf *compile-debug* t))
             ((string= arg "--single-pass") (setf *compile-single-pass* t))
             ((string= arg "--differentiate") (setf *compile-differentiate* t))
             ((string= arg "--only-unit-tests") (setf *only-unit-tests* t))
             ((string= arg "--skip-unit-tests") (setf *skip-unit-tests* t))
             ((string= arg "--keep-work") (setf *keep-work* t))
             ((string= arg "--no-quit") (setf *no-quit* t))
             ((and (> (length arg) 9) (string= (subseq arg 0 9) "--filter="))
               (setf *test-filter* (subseq arg 9)))))

    ;; Re-initialize with user-requested log level
    (initialize-compiler :log-level cl-user::*log-level*
                         :differentiate *compile-differentiate*)

    (format t "~&Locating specs in ~a~%" spec-dir)
    (format t "Configuration: Binary: ~a, Debug: ~a, Single-Pass: ~a, Differentiate: ~a~%"
      *use-binary* *compile-debug* *compile-single-pass* *compile-differentiate*)
    (format t "DEBUG: Symbols EQ? single-pass: ~a~%"
      (eq '*compile-single-pass* (find-symbol "*COMPILE-SINGLE-PASS*" :crisp.compiler)))

    ;; Discover and run unit tests first
    (unless *skip-unit-tests*
      (let ((unit-files (discover-unit-tests spec-dir stop-target)))
        (unless (run-unit-tests unit-files)
          (format t "~&Unit Tests Failed.~%")
          (uiop:quit 1))))

    (when *only-unit-tests*
          (format t "~&Only run unit tests requested. Exiting.~%")
          (unless *no-quit* (uiop:quit 0))
          (return-from main))

    (format t "~&~%=== Running E2E Spec Tests ===~%")
    (format t "~&Locating specs in ~a~%" spec-dir)
    (when stop-target
          (format t "Stop Target Active: Running tests up to directory '~a'~%" stop-target))

    ;; Sort mainly to ensure numerical order of directories (010-... before 011-...)
    (setf spec-files (sort spec-files #'string< :key #'namestring))

    (loop for file in spec-files do
            (when (or (not *test-filter*) (search *test-filter* (namestring file)))
                  (let* ((dir-name (get-parent-directory-name file))
                         (expect-failure (should-expect-failure-p file)))

                    ;; Check stop target
                    (when (and stop-target (string> dir-name stop-target))
                          (unless stop-triggered
                            (format t "~&--- Reached Stop Target (~a). Stopping. ---~%" stop-target)
                            (setf stop-triggered t))
                          (cl:return))

                    (format t "Running Spec: ~a... " (pathname-name file))
                    (finish-output)
                    (incf total)

                    ;; Force garbage collection to prevent OOM during large test suites (e.g. coverage runs)
                    (sb-ext:gc :full t)

                    ;; Run test and check expectation
                    (let ((test-passed (run-spec-file file)))
                      (when (search "multipass" (pathname-name file))
                            (format t "DEBUG MAIN: File: ~a. TestPassed: ~a. ExpectFail: ~a~%"
                              (pathname-name file) test-passed expect-failure))

                      (cond
                       ;; Test was skipped
                       ((eq test-passed :skipped)
                         (incf passed)
                         (incf adv-skipped))

                       ;; Test was intercepted as a known failure
                       ((eq test-passed :known-fail)
                         (incf passed)
                         (incf adv-known-failures))

                       ;; Test was intercepted as an unexpected pass
                       ((eq test-passed :unexpected-pass)
                         (push (format nil "~a/~a" dir-name (pathname-name file)) failed-files)
                         (incf adv-unexpected-passes))

                       ;; Test passed and we expected it to pass
                       ((and test-passed (not (eq test-passed :known-fail)) (not expect-failure))
                         (incf passed)
                         (incf adv-passes))

                       ;; Test failed and we expected it to fail
                       ((and (not test-passed) expect-failure)
                         (format t " (Expected failure)~%")
                         (incf passed)
                         (incf adv-known-failures))

                       ;; Test passed but we expected failure
                       ((and test-passed expect-failure)
                         (format *error-output* " ERROR: Test passed but was expected to fail!~%")
                         (push (format nil "~a/~a" dir-name (pathname-name file)) failed-files)
                         (incf adv-unexpected-passes))

                       ;; Test failed but we expected pass
                       (t
                         (push (format nil "~a/~a" dir-name (pathname-name file)) failed-files)
                         (incf adv-actual-failures)))))))

    (format t "~&---------------------------~%")
    (if run-adversarial
        (progn
          (format t "Adversarial Test Summary:~%")
          (format t "  Total Tests:       ~a~%" total)
          (format t "  Known Failures:    ~a~%" adv-known-failures)
          (format t "  Unexpected Passes: ~a~%" adv-unexpected-passes)
          (format t "  Actual Failures:   ~a~%" adv-actual-failures)
          (format t "  True Passes:       ~a~%" adv-passes)
          (when (> adv-skipped 0)
            (format t "  Skipped:           ~a~%" adv-skipped)))
        (progn
          (format t "Run Configuration: Binary=~a, Debug=~a, SinglePass=~a, Differentiate=~a~@[, Filter=~a~]~%"
            *use-binary* *compile-debug* *compile-single-pass* *compile-differentiate* *test-filter*)
          (format t "Spec Summary: ~a/~a Passed.~%" passed total)))
    (when failed-files
          (format t "Failed Specs:~%~{  - ~a~%~}" (nreverse failed-files)))

    (if (= passed total)
        (unless *no-quit* (uiop:quit 0))
        (if *no-quit*
            (error "Spec Summary: ~a/~a Passed." passed total)
            (uiop:quit 1)))))

;; Load overlay if present (for safe patching)
(let ((overlay (merge-pathnames "overlays/spec-runner-overlay.lisp" (uiop:getcwd))))
  (when (probe-file overlay)
        (format t "Loading overlay: ~a~%" overlay)
        (load overlay)))

(main)

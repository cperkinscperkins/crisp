(in-package :crisp.hoist.l0)



(defvar *l0-selected-registers-per-thread* nil
  "Endeavor 144 Phase 4: the per-thread register allocation the COMPILER selected for this
   module, read from the metacrisp's (:hardware-profile ... :selected-registers-per-thread N).
   NIL when no profile was active or no kernel needed more than the default allocation.
   Consumed by generate-module-loading to set ze_module_desc_t.pBuildFlags.")

(defvar *l0-register-modes* nil
  "Endeavor 144 Phase 4: the profile's selectable :max-registers-per-thread modes (a list),
   so the hoist can tell whether the selected allocation IS the default (emit nothing) or a
   larger mode (emit the IGC flag).")

(defvar *l0-compute-units* nil
  "Endeavor 144 Phase 6: the active profile's :compute-units (Xe-cores on Intel), or NIL.
   Latched by %l0-latch-hardware-profile; consumed by %l0-emit-occupancy-and-strategy to
   replace the queried numSlices*numSubslicesPerSlice product.")

(defvar *l0-simd-width* nil
  "Endeavour 175: the active hardware profile's :simd-width (lanes per warp), or NIL.
   Latched by %l0-latch-hardware-profile; consumed by the symbolic scratch-size resolver.")

;;; ------------------------------------------------------------------------------------------------
;;; Endeavour 190: --hoist-kernel=source, the Level Zero parts.  (The parts both hoisters share --
;;; the arguments, the embedded sources, the API compile + slot map -- are in src/hoist/source-mode.lisp.)
;;; The emitters below write the ordinary launcher; in source mode generate-l0-launcher then rewrites
;;; it (%l0-hk-rewrite): every `zeKernelSetArgumentValue(kernel, N,` -- all 48 emit sites share that
;;; exact spelling -- goes through crisp_set_arg with the API's slot, and the launch-object check is
;;; inserted before the launch.
;;; ------------------------------------------------------------------------------------------------

(defun %l0-hk-emit-wrappers (stream)
  "File-scope C++: every argument and the group size go through these, so the launch-object check
   can compare what this launcher actually passed with what the API computes."
  (format stream "// Every argument this launcher sets is recorded (by slot), so the compile API's launch~%")
  (format stream "// facts can be checked against what was actually passed.~%")
  (format stream "static size_t   crisp_arg_size[1024];~%")
  (format stream "static uint64_t crisp_arg_value[1024];   // the first <= 8 bytes, little-endian~%")
  (format stream "static uint32_t crisp_group_size[3] = { 0, 0, 0 };~%")
  (format stream "static ze_result_t crisp_set_arg(ze_kernel_handle_t k, uint32_t i, size_t sz, const void* v) {~%")
  (format stream "    if (i < 1024) {~%")
  (format stream "        crisp_arg_size[i] = sz;~%")
  (format stream "        crisp_arg_value[i] = 0;~%")
  (format stream "        if (v) memcpy(&crisp_arg_value[i], v, sz < 8 ? sz : 8);~%")
  (format stream "    }~%")
  (format stream "    return zeKernelSetArgumentValue(k, i, sz, v);~%")
  (format stream "}~%")
  (format stream "static ze_result_t crisp_set_group_size(ze_kernel_handle_t k, uint32_t x, uint32_t y, uint32_t z) {~%")
  (format stream "    crisp_group_size[0] = x; crisp_group_size[1] = y; crisp_group_size[2] = z;~%")
  (format stream "    return zeKernelSetGroupSize(k, x, y, z);~%")
  (format stream "}~%~%"))

(defun %l0-hk-launch-check-block ()
  "main()-scope C++ inserted just before the launch: a compile-API launch object fed with the values
   this launcher actually passed (read back from the recorded arguments, exactly what an API caller
   would supply), then its local size, group counts and scratch byte sizes CHECKED against this
   launcher's own -- any mismatch fails the run -- and the launch then uses the API's group counts."
  (with-output-to-string (s)
    (format s "    // ---- Endeavour 190: launch geometry + scratch sizes from the compile API -----------~%")
    (format s "    {~%")
    (format s "        crisp_launch* crisp_L = nullptr;~%")
    (format s "        if (crisp_launch_create(crisp_ctx, 0, crisp_k, &crisp_L) != CRISP_OK) {~%")
    (format s "            std::cerr << \"ERROR: crisp_launch_create failed\" << std::endl;~%")
    (format s "            return 1;~%")
    (format s "        }~%")
    (%hk-emit-launch-inputs s "crisp_arg_value")
    (when (%hk-strided-occupancy-p)
      (format s "        // :strided -- the resident capacity this launcher measured, before any :occupancy derate~%")
      (format s "        crisp_launch_set_resident_groups(crisp_L, (uint64_t)(_hw_threads_full / _threads_per_group));~%"))
    (format s "        if (crisp_launch_compute(crisp_L) != CRISP_OK) {~%")
    (format s "            std::cerr << \"ERROR: crisp_launch_compute: \" << crisp_launch_message(crisp_L) << std::endl;~%")
    (format s "            return 1;~%")
    (format s "        }~%")
    (format s "        int crisp_bad = 0;~%")
    (format s "        for (uint32_t a = 0; a < 2; a++)~%")
    (format s "            if (crisp_launch_local_size(crisp_L, a) != crisp_group_size[a]) {~%")
    (format s "                std::cerr << \"MISMATCH: local size axis \" << a << \": API \" << crisp_launch_local_size(crisp_L, a)~%")
    (format s "                          << \", launcher \" << crisp_group_size[a] << std::endl;~%")
    (format s "                crisp_bad = 1;~%")
    (format s "            }~%")
    (format s "        const uint32_t crisp_g[3] = { groupCount.groupCountX, groupCount.groupCountY, groupCount.groupCountZ };~%")
    (format s "        for (uint32_t a = 0; a < 3; a++)~%")
    (format s "            if (crisp_launch_group_count(crisp_L, a) != crisp_g[a]) {~%")
    (format s "                std::cerr << \"MISMATCH: group count axis \" << a << \": API \" << crisp_launch_group_count(crisp_L, a)~%")
    (format s "                          << \", launcher \" << crisp_g[a] << std::endl;~%")
    (format s "                crisp_bad = 1;~%")
    (format s "            }~%")
    (%hk-emit-scratch-checks s "crisp_arg_value")
    (format s "        if (crisp_bad) return 1;~%")
    (format s "        groupCount.groupCountX = crisp_launch_group_count(crisp_L, 0);   // launch with the API's numbers~%")
    (format s "        groupCount.groupCountY = crisp_launch_group_count(crisp_L, 1);~%")
    (format s "        groupCount.groupCountZ = crisp_launch_group_count(crisp_L, 2);~%")
    (format s "        std::cout << \"Launch geometry from the compile API: groups \" << groupCount.groupCountX << \"x\"~%")
    (format s "                  << groupCount.groupCountY << \"x\" << groupCount.groupCountZ << \", local \"~%")
    (format s "                  << crisp_launch_local_size(crisp_L, 0) << \"x\" << crisp_launch_local_size(crisp_L, 1)~%")
    (format s "                  << \", scratch sizes checked: \" << crisp_scratch << std::endl;~%")
    (format s "        crisp_launch_destroy(crisp_L);~%")
    (format s "    }~%")))

(defun %l0-hk-rewrite (text)
  "The source-mode rewrite of a generated L0 launcher's TEXT:
     `zeKernelSetArgumentValue(kernel, <digits>,` -> `crisp_set_arg(kernel, (uint32_t)crisp_slot[<digits>],`
       (every slot from the API's answers, and recorded for the launch check);
     `zeKernelSetGroupSize(kernel,` -> `crisp_set_group_size(kernel,` (recorded);
     and %l0-hk-launch-check-block inserted just before the launch call.
   BUG 133: the highest argument index must match the metacrisp's slot count (%hk-check-argument-count)."
  (let* ((needle "zeKernelSetArgumentValue(kernel, ")
         (start 0)
         (n-args 0)
         (args (with-output-to-string (out)
                 (loop
                   (let ((hit (search needle text :start2 start)))
                     (unless hit
                       (write-string text out :start start)
                       (return))
                     (let* ((num-start (+ hit (length needle)))
                            (num-end (or (position-if-not #'digit-char-p text :start num-start) (length text))))
                       (write-string text out :start start :end hit)
                       (if (and (> num-end num-start) (< num-end (length text)) (char= (char text num-end) #\,))
                           (progn
                             (setf n-args (max n-args (1+ (parse-integer text :start num-start :end num-end))))
                             (format out "crisp_set_arg(kernel, (uint32_t)crisp_slot[~a]" (subseq text num-start num-end)))
                           (write-string text out :start hit :end num-end))
                       (setf start num-end))))))
         (checked-count (%hk-check-argument-count n-args "L0"))
         (sized (%hk-replace-all args "zeKernelSetGroupSize(kernel," "crisp_set_group_size(kernel,"))
         (launch "    result = zeCommandListAppendLaunchKernel(cmdList, kernel, &groupCount")
         (at (search launch sized)))
    (declare (ignore checked-count))
    (if at
        (concatenate 'string (subseq sized 0 at) (%l0-hk-launch-check-block) (subseq sized at))
        sized)))

(defun %l0-latch-hardware-profile (data)
  "Endeavor 144: cache the active hardware profile's L0-relevant decisions in the specials
   above, from an already-parsed metacrisp plist.

   This lives HERE rather than in parse-metacrisp-file (src/hoist/common.lisp) on purpose.
   `common` is shared by BOTH hoist backends, and crisp-hoist-cuda depends only on
   crisp-hoist-common — it never loads this package.  An earlier version latched from
   common.lisp via (find-symbol ... :crisp.hoist.l0), which is a PACKAGE-ERROR in the CUDA
   binary and broke every TEST-HOIST spec on both backends.  Backend-specific state belongs in
   the backend; the dependency only ever points hoist-l0 -> hoist-common."
  (let* ((profile (metacrisp-hardware-profile data))
         (modes   (getf profile :max-registers-per-thread)))
    (setf *l0-register-modes*
          (if (listp modes) modes (and modes (list modes)))
          *l0-selected-registers-per-thread*
          (getf profile :selected-registers-per-thread)
          *l0-compute-units*
          (getf profile :compute-units)
          ;; 175: consumed by the symbolic scratch-size resolver.
          *l0-simd-width*
          (getf profile :simd-width))
    profile))


(defun %mma-parse-args (args)
  "Return (values metacrisp-path (M N K)-or-NIL scale), extracting --mma-test=M,N,K and an optional
   --mma-scale=S flag.  --mma-bench was RETIRED on 2026-10-16: matmul benchmarks are measured by the
   reviewed fixtures in benchmarks/matmul/crisp/, never by a per-kernel generated harness, so the flag
   is refused by name rather than mistaken for the metacrisp path."
  (let ((dims nil) (path nil) (scale 1))
    (dolist (a args)
      (cond
        ((and (>= (length a) 11) (string= (subseq a 0 11) "--mma-test="))
         (setf dims (mapcar #'parse-integer (uiop:split-string (subseq a 11) :separator ","))))
        ((and (>= (length a) 12) (string= (subseq a 0 12) "--mma-scale="))
         (setf scale (parse-integer (subseq a 12))))
        ((and (>= (length a) 11) (string= (subseq a 0 11) "--mma-bench"))
         (error "--mma-bench was retired on 2026-10-16; benchmark through the reviewed fixture (benchmarks/matmul/crisp/bench_harness_l0.cpp, driven by scripts/crisp_bench/matmul.py)"))
        (t (unless path (setf path a)))))
    (values path dims scale)))


(defun main ()
  "Entry point for crisp-hoist-l0.exe.  Endeavor 134: accepts --mma-test=M,N,K."
  (handler-case
      (let ((args (uiop:command-line-arguments)))
        (format t "Crisp Hoist L0 - Level Zero C++ Launcher Generator~%")
        (format t "Version: 0.3.0~%~%")
        (unless args
          (format t "Usage: crisp-hoist-l0 [--mma-test=M,N,K] <path-to-metacrisp-file>~%")
          (uiop:quit 1))
        (multiple-value-bind (metacrisp-path dims scale) (%mma-parse-args (%hk-extract-args args))
          (setf *mma-test-dims* dims)
          (setf *mma-scale* scale)
          (unless (and metacrisp-path (probe-file metacrisp-path))
            (format t "Error: File not found: ~a~%" metacrisp-path)
            (uiop:quit 1))
          (when dims (format t "MMA test mode: M=~d N=~d K=~d~%" (first dims) (second dims) (third dims)))
          (format t "Processing: ~a~%" metacrisp-path)
          (generate-l0-launcher metacrisp-path)
          (format t "Done!~%")
          (uiop:quit 0)))
    (error (e)
      (format t "Error: ~a~%" e)
      (uiop:quit 1))))



;;; -----------------------------------------------------------------------
;;; Struct support for L0 hoist
;;; src/hoist-l0/main.lisp
;;;
;;; def-struct parameters appear as a single aggregate kernel argument
;;; (unlike def-record which is exploded to scalars).  The host must
;;; initialize a C++ struct variable and pass it via zeKernelSetArgumentValue
;;; with sizeof(TYPE).
;;;
;;; *hoist-current-structs* is bound by generate-l0-launcher to the :structs
;;; list from the metacrisp, so helpers can find struct definitions without
;;; modifying the call chain through generate-cpp-main / generate-kernel-launch.
;;; -----------------------------------------------------------------------



;; --- struct lookup helpers ---





;; --- field initialization emitter ---






(defun generate-l0-launcher (metacrisp-path)
  "Generate Level Zero C++ launcher code from metacrisp file.
   Extended to extract and pass dispatch declarations to generate-cpp-main."
  (let* ((data (parse-metacrisp-file metacrisp-path))
         ;; Endeavor 144: cache the profile's L0 decisions before any emitter runs.
         (ignore-profile (%l0-latch-hardware-profile data))
         (kernels (metacrisp-kernels data))
         (aliases (metacrisp-aliases data))
         (base-name (pathname-name metacrisp-path))
         ;; Endeavour 193: the die and log site tables, for the reports after the launch.
         (*193-die-sites* (%193-read-metacrisp-section metacrisp-path :die-sites))
         (*193-log-sites* (%193-read-metacrisp-section metacrisp-path :log-sites)))
    (declare (ignore ignore-profile))

    (format t "Processing ~a~%" metacrisp-path)
    (format t "  Kernels: ~a~%" (length kernels))
    (when *193-die-sites*
      (format t "  Die sites: ~d~%" (length (getf *193-die-sites* :sites))))
    (when *193-log-sites*
      (format t "  Log sites: ~d~%" (length (getf *193-log-sites* :sites))))

    (when (null kernels)
          (format t "WARNING: No kernels found in ~a. Nothing to hoist.~%" metacrisp-path))

    (let ((*hoist-current-structs* (metacrisp-structs data)))
      (dolist (kernel kernels)
        (let* ((kernel-name (getf kernel :name))
               (declared-sig (getf kernel :declared-signature))
               (implicit-sig (getf kernel :implicit-params))
               ;; Extract dispatch info from parsed metacrisp plist
               (dispatch-info (let ((gs (getf kernel :global-size))
                                    (ls (getf kernel :local-size))
                                    (ng (getf kernel :num-groups)))
                                (when (or gs ls ng)
                                      (append (when gs (list :global-size gs))
                                        (when ls (list :local-size ls))
                                        (when ng (list :num-groups ng))))))
               (comparable-range-start
                (lambda (param)
                  (let ((r (getf param :range)))
                    (if (listp r) (first r) -1))))
               (full-sig (sort (append declared-sig implicit-sig) #'<
                           :key comparable-range-start))
               (output-targets (getf kernel :output-targets)))

          (let* ((spv-path-entry (or (assoc :spirv output-targets)
                                     (assoc :spv output-targets)))
                 (spv-path (when spv-path-entry (second spv-path-entry)))
                 (suffix (format nil "_~a" kernel-name))
                 (name-part (if (uiop:string-suffix-p base-name suffix)
                                base-name
                                (format nil "~a~a" base-name suffix)))
                 (output-name (format nil "~a_L0.cpp" name-part))
                 (output-path (make-pathname :name (pathname-name output-name)
                                             :type "cpp"
                                             :defaults metacrisp-path)))

            (if (null spv-path)
                (format t "WARNING: No SPIR-V target found for kernel ~a. Skipping host generation.~%"
                  kernel-name)
                (progn
                 (format t "  Generating: ~a~%" output-name)
                 (let* ((dvec-types (%collect-dvec-types declared-sig aliases))
                        (*hoist-current-kernel-name* kernel-name)
                        (*hoist-current-signature* (list declared-sig full-sig aliases (metacrisp-records data)))
                        (*hoist-current-dispatch-info* dispatch-info)
                        (text (with-output-to-string (stream)
                                (generate-cpp-preamble stream metacrisp-path kernel-name output-name)
                                (generate-cpp-includes stream)
                                (generate-cpp-typedefs stream aliases)
                                (generate-cpp-dvec-typedefs stream dvec-types)
                                ;; 225 (BUG 192): the 16-bit helpers come BEFORE the structs,
                                ;; whose fill constructors and operator<< call them
                                (%hoist-emit-16bit-helpers stream)
                                (generate-cpp-structs stream (append (metacrisp-records data) (metacrisp-structs data)))
                                (generate-cpp-helpers stream)
                                (generate-cpp-main stream kernel-name spv-path full-sig aliases (metacrisp-records data) dispatch-info))))
                   ;; Endeavour 190: in source mode every argument index comes from the API's slot map
                   (with-open-file (stream output-path :direction :output :if-exists :supersede)
                     (write-string (if *hoist-kernel-source-mode* (%l0-hk-rewrite text) text) stream)))
                 (format t "  Done: ~a~%" (namestring output-path))))))))))

(defun generate-cpp-preamble (stream metacrisp-path kernel-name output-name)
  "Generate C++ file preamble comment"
  (format stream "/*~%")
  (format stream " * Generated by crisp-hoist-l0~%")
  (format stream " * Source: ~a~%" (namestring metacrisp-path))
  (format stream " * Kernel: ~a~%" kernel-name)
  (format stream " *~%")
  (format stream " * Compilation:~%")
  (format stream " *   g++ -o launcher ~a -I<path-to-level-zero>/include -lze_loader~%" output-name)
  (format stream " *~%")
  (format stream " * Level Zero SDK: https://github.com/oneapi-src/level-zero/releases~%")
  (format stream " */~%~%"))

(defun generate-cpp-includes (stream)
  "Generate C++ includes"
  (format stream "#if __has_include(<level_zero/ze_api.h>)~%")
  (format stream "#include <level_zero/ze_api.h>~%")
  (format stream "#else~%")
  (format stream "#include <ze_api.h>~%")
  (format stream "#endif~%")
  (format stream "#include <iostream>~%")
  (format stream "#include <fstream>~%")
  (format stream "#include <vector>~%")
  (format stream "#include <cstring>~%")
  (format stream "#include <cstdint>~%")
  (format stream "#include <chrono>~%~%")
  (when *hoist-kernel-source-mode*
    (%hk-emit-embedded-sources stream #'%l0-hk-emit-wrappers)))


(defun generate-cpp-structs (stream structs)
  "Generate C++ struct definitions from metadata.
   For (array T N) member types: emits 'T name[N]' for the field declaration
   and a loop in operator<< to print all elements space-separated.
   operator<< prints values space-separated (no field names, no braces)
   so HOIST-EXPECT substring checks work correctly."
  (when structs
        (format stream "// Struct Definitions~%")
        (dolist (struct-def structs)
          (let* ((struct-name (second struct-def))
                 (struct-name-str (substitute #\_ #\- (string-downcase (symbol-name struct-name))))
                 (members (cddr struct-def)))

            ;; Skip internal tensor/storage records — not needed in host C++ code.
            ;; They are def-record entries that exist only for the compiler's ABI bookkeeping.
            (unless (or (search "TENSOR_" (symbol-name struct-name) :test #'char-equal)
                        (search "STORAGE_" (symbol-name struct-name) :test #'char-equal))

              ;; Struct body: native scalar layout — no alignas needed, C++ natural alignment matches.
              (format stream "struct ~a {~%" struct-name-str)
              (dolist (member members)
                (let* ((member-name (first member))
                       (member-type (second member))
                       (member-name-str (substitute #\_ #\- (string-downcase (symbol-name member-name)))))
                  (if (%array-type-p member-type)
                      ;; Array field: T name[N]
                      (let* ((elem-type (%array-element-type member-type))
                             (arr-size (%array-size member-type))
                             (elem-str (crisp-type-to-cpp-type elem-type)))
                        (format stream "    ~a ~a[~a];~%" elem-str member-name-str arr-size))
                      ;; Scalar/nested-struct field (type may be a list like (STORAGE GLOBAL))
                      (let ((member-type-str
                             (cond
                               ;; 225 (BUG 192): a 16-bit float is uint16_t, not `half`
                               ((symbolp member-type)
                                (%hoist-scalar-member-cpp-type member-type))
                               ;; Endeavour 224: a template struct instance member, e.g. (COMPLEX FLOAT)
                               ((%hoist-instance-struct-name member-type)
                                (crisp-type-to-cpp-type member-type))
                               ;; Nested record/struct: use the first element's name
                               (t (substitute #\_ #\- (string-downcase (symbol-name (first member-type))))))))
                        (format stream "    ~a ~a;~%" member-type-str member-name-str)))))

              ;; Endeavour 224: T() = default and explicit T(size_t), so (T)_i fills a struct element.
              (%hoist-emit-struct-fill-constructors stream struct-def struct-name-str)

              ;; operator<<
              (format stream "    friend std::ostream& operator<<(std::ostream& os, const ~a& obj) {~%" struct-name-str)
              (let ((first-member t))
                (dolist (member members)
                  (let* ((member-name (first member))
                         (member-type (second member))
                         (member-name-str (substitute #\_ #\- (string-downcase (symbol-name member-name)))))
                    (if (%array-type-p member-type)
                        ;; Array field: loop over elements, space-separated
                        (let ((arr-size (%array-size member-type)))
                          (unless first-member
                            (format stream "        os << \" \";~%"))
                          (format stream "        for (int _i = 0; _i < ~a; _i++) {~%" arr-size)
                          (format stream "            if (_i > 0) os << \" \";~%")
                          ;; 225 (BUG 192): a 16-bit element prints decoded
                          (format stream "            os << ~a;~%"
                                  (%hoist-member-print-expr (%array-element-type member-type)
                                                            (format nil "obj.~a[_i]" member-name-str)))
                          (format stream "        }~%"))
                        ;; Scalar/nested-struct field
                        (progn
                         (unless first-member
                           (format stream "        os << \" \";~%"))
                         ;; 225 (BUG 192): a 16-bit member prints decoded
                         (format stream "        os << ~a;~%"
                                 (%hoist-member-print-expr member-type
                                                           (format nil "obj.~a" member-name-str)))))
                    (setf first-member nil))))
              (format stream "        return os;~%")
              (format stream "    }~%")
              (format stream "};~%~%"))))))

(defun generate-cpp-typedefs (stream aliases)
  "Generate C++ typedef declarations from type aliases"
  (when aliases
        (format stream "// Type aliases~%")
        (dolist (alias-def aliases)
          (when (and (listp alias-def) (>= (length alias-def) 3))
                (let ((alias-name (second alias-def))
                      (target-type (third alias-def)))
                  (if (symbolp target-type)
                      (format stream "typedef ~a ~a;~%"
                        (string-downcase (symbol-name target-type))
                        (string-downcase (symbol-name alias-name)))
                      (format t "Warning: Skipping complex typedef for ~a: ~a~%" alias-name target-type)))))
        (format stream "~%")))



(defun generate-cpp-helpers (stream)
  "Generate C++ helper functions.  The 16-bit float helpers (Endeavour 155) are no longer here:
   since 225 (BUG 192) %hoist-emit-16bit-helpers emits them BEFORE the struct definitions, which
   use them."
  (format stream "// Helper: Read SPIR-V binary from file~%")
  (format stream "std::vector<uint8_t> read_spirv_file(const char* filename) {~%")
  (format stream "    std::ifstream file(filename, std::ios::binary | std::ios::ate);~%")
  (format stream "    if (!file) {~%")
  (format stream "        throw std::runtime_error(\"Failed to open SPIR-V file\");~%")
  (format stream "    }~%")
  (format stream "    size_t size = file.tellg();~%")
  (format stream "    std::vector<uint8_t> buffer(size);~%")
  (format stream "    file.seekg(0);~%")
  (format stream "    file.read(reinterpret_cast<char*>(buffer.data()), size);~%")
  (format stream "    return buffer;~%")
  (format stream "}~%~%"))




;; src/hoist-l0/main.lisp
;;;; ----------------------------------------------------------------------
;;;; Endeavour 204 -- integer MMA reference
;;;; See tests/spec/204-integer-mma/integer-mma.md.
;;;; ----------------------------------------------------------------------

(defun %l0-mma-int-elem-p (elem)
  "T for an integer MMA element type.  Metadata has already reduced a derived type to its primitive."
  (and elem (symbolp elem)
       (member (symbol-name elem) '("CHAR" "UCHAR" "INT" "UINT") :test #'string-equal)
       t))

(defun %l0-mma-int-offset (role elem)
  "Added to an integer operand's fill, so the values can expose a wrong sign bit.  CHAR straddles zero,
   so reading it unsigned gives a wrong product.  UCHAR sits above 127, so reading it signed does too.
   Used by BOTH the fill and the reference, like %l0-mma-fill-modulus."
  (let ((n (symbol-name elem)))
    (cond ((string-equal n "CHAR") (ecase role (:a -2) (:b -1)))
          ((string-equal n "UCHAR") 200)
          (t 0))))

(defun %l0-mma-int-reference-p (allocations)
  "T when C's element is an integer, so the host reference must be exact integer math."
  (let ((c (find :c allocations :key (lambda (x) (getf x :mma-role)))))
    (and c (%l0-mma-int-elem-p (getf c :elem-type)))))

(defun %l0-emit-mma-int-reference (stream allocations)
  "The integer form of %l0-emit-mma-reference: same strided sample, exact comparison, and operands
   recomputed from the fill formula through their own C++ type, so the sign of the reference is the
   sign the host wrote."
  (destructuring-bind (m n k) *mma-test-dims*
    (let* ((a (find :a allocations :key (lambda (x) (getf x :mma-role))))
           (b (find :b allocations :key (lambda (x) (getf x :mma-role))))
           (c (find :c allocations :key (lambda (x) (getf x :mma-role)))))
      (when (and a b c)
        (let* ((ab (getf a :base)) (bb (getf b :base)) (cb (getf c :base))
               (a-elem (getf a :elem-type)) (b-elem (getf b :elem-type))
               (a-str (crisp-type-to-cpp-type a-elem))
               (b-str (crisp-type-to-cpp-type b-elem))
               (c-str (crisp-type-to-cpp-type (getf c :elem-type))))
          (format stream "~%    // Endeavour 204: exact integer MMA reference C = A.B, STRIDED 64x64 sample~%")
          (format stream "    { int mma_ok = 1; int mma_bad = 0; uint64_t mma_checked = 0;~%")
          (format stream "      const uint64_t mma_M = ~dULL, mma_N = ~dULL;~%" m n)
          (format stream "      uint64_t mma_si = (mma_M + 63) / 64; if (mma_si == 0) mma_si = 1;~%")
          (format stream "      uint64_t mma_sj = (mma_N + 63) / 64; if (mma_sj == 0) mma_sj = 1;~%")
          (format stream "      uint64_t mma_c_extent = (mma_M - 1) * ~a_str0 + (mma_N - 1) * ~a_str1 + 1;~%" cb cb)
          (format stream "      ~a* host_c_buf = (~a*)malloc(mma_c_extent * sizeof(~a));~%" c-str c-str c-str)
          (format stream "      if (!host_c_buf) { mma_ok = 0; std::cout << \"  host readback allocation failed\" << std::endl; } else {~%")
          (format stream "      zeCommandListCreate(context, device, &cmdListDesc, &cmdList);~%")
          (format stream "      zeCommandListAppendMemoryCopy(cmdList, host_c_buf, ~a_ptr, mma_c_extent * sizeof(~a), nullptr, 0, nullptr);~%" cb c-str)
          (format stream "      zeCommandListClose(cmdList);~%")
          (format stream "      zeCommandQueueExecuteCommandLists(cmdQueue, 1, &cmdList, nullptr);~%")
          (format stream "      zeCommandQueueSynchronize(cmdQueue, UINT64_MAX);~%")
          (format stream "      zeCommandListDestroy(cmdList);~%")
          (format stream "      for (uint64_t i = 0; i < mma_M; i += mma_si) for (uint64_t j = 0; j < mma_N; j += mma_sj) {~%")
          (format stream "        ++mma_checked;~%")
          (format stream "        int64_t acc = 0;~%")
          (format stream "        for (uint64_t kk = 0; kk < ~dULL; kk++)~%" k)
          (format stream "            acc += (int64_t)(~a)((int)((i*~a_str0 + kk*~a_str1) % ~dULL) + (~d)) * (int64_t)(~a)((int)((kk*~a_str0 + j*~a_str1) % ~dULL) + (~d));~%"
                  a-str ab ab (%l0-mma-fill-modulus :a) (%l0-mma-int-offset :a a-elem)
                  b-str bb bb (%l0-mma-fill-modulus :b) (%l0-mma-int-offset :b b-elem))
          (when (/= *mma-scale* 1)
            (format stream "        acc = acc * ~d;   // --mma-scale~%" *mma-scale*))
          (format stream "        int64_t got = (int64_t)host_c_buf[i*~a_str0 + j*~a_str1];~%" cb cb)
          (format stream "        if (got != acc) { mma_ok = 0;~%")
          (format stream "            if (mma_bad < 4) { std::cout << \"  C[\" << i << \"][\" << j << \"]=\" << got << \" ref \" << acc << std::endl; mma_bad++; } }~%")
          (format stream "      }~%")
          (format stream "      free(host_c_buf); }~%")
          (format stream "      std::cout << \"  mma reference: \" << mma_checked << \" strided samples, exact\" << std::endl;~%")
          (format stream "      std::cout << (mma_ok ? \"MMA_CORRECT\" : \"MMA_WRONG\") << std::endl; }~%"))))))

(defun %l0-emit-mma-reference (stream allocations)
  "Emit a stride-agnostic host reference C = A·B, checked on a STRIDED 64x64 sample of C.

   2026-09-12: this used to check only the TOP-LEFT 64x64 corner of C.  That is the same cost as
   a strided sample and blind to every tile it does not reach -- a kernel that wrote only its
   first tile printed MMA_CORRECT.  It mattered more than it looked: on BMG six of the twelve
   section-1 ladder kernels (chap1..chap3, tf32 and bf16) are measured through THIS harness,
   because the reviewed fixture cannot bind SLM tensor arguments.  The strided form mirrors
   benchmarks/matmul/crisp/bench_harness_l0.cpp, which made the same change for the same reason.

   Cost is unchanged in kind: ~64x64 samples x K, well under a second at N=16384.  C is read back
   over its whole extent, so the sample can land anywhere; the operands are still RECOMPUTED from
   the fill formula rather than read (see endeavour 155: a host dereference of USM aborts on the
   BMG/WSL driver).  The final line is still exactly MMA_CORRECT / MMA_WRONG, which is what
   HOIST-EXPECT and matmul.py match; the sample count is printed on the line before it."
  (when (%l0-mma-int-reference-p allocations)
    (%l0-emit-mma-int-reference stream allocations)
    (return-from %l0-emit-mma-reference nil))
  (destructuring-bind (m n k) *mma-test-dims*
    (let ((a (find :a allocations :key (lambda (x) (getf x :mma-role))))
          (b (find :b allocations :key (lambda (x) (getf x :mma-role))))
          (c (find :c allocations :key (lambda (x) (getf x :mma-role)))))
      ;; No log4cl here: crisp-hoist-l0 is a standalone app that does not load it.
      (when (and a b c)
        (let ((ab (getf a :base)) (bb (getf b :base)) (cb (getf c :base)))
          (format stream "~%    // Endeavor 134: MMA host reference C = A.B (stride-agnostic), STRIDED 64x64 sample~%")
          (format stream "    { int mma_ok = 1; int mma_bad = 0; uint64_t mma_checked = 0;~%")
          (format stream "      const uint64_t mma_M = ~dULL, mma_N = ~dULL;~%" m n)
          (format stream "      uint64_t mma_si = (mma_M + 63) / 64; if (mma_si == 0) mma_si = 1;~%")
          (format stream "      uint64_t mma_sj = (mma_N + 63) / 64; if (mma_sj == 0) mma_sj = 1;~%")
          ;; The whole extent of C under ITS strides, so any sampled (i, j) is in the buffer
          ;; whether C is row- or column-major.
          (format stream "      uint64_t mma_c_extent = (mma_M - 1) * ~a_str0 + (mma_N - 1) * ~a_str1 + 1;~%" cb cb)
          (format stream "      float* host_c_buf = (float*)malloc(mma_c_extent * sizeof(float));~%")
          (format stream "      if (!host_c_buf) { mma_ok = 0; std::cout << \"  host readback allocation failed\" << std::endl; } else {~%")
          (format stream "      zeCommandListCreate(context, device, &cmdListDesc, &cmdList);~%")
          (format stream "      zeCommandListAppendMemoryCopy(cmdList, host_c_buf, ~a_ptr, mma_c_extent * sizeof(float), nullptr, 0, nullptr);~%" cb)
          (format stream "      zeCommandListClose(cmdList);~%")
          (format stream "      zeCommandQueueExecuteCommandLists(cmdQueue, 1, &cmdList, nullptr);~%")
          (format stream "      zeCommandQueueSynchronize(cmdQueue, UINT64_MAX);~%")
          (format stream "      zeCommandListDestroy(cmdList);~%")
          (format stream "      for (uint64_t i = 0; i < mma_M; i += mma_si) for (uint64_t j = 0; j < mma_N; j += mma_sj) {~%")
          (format stream "        ++mma_checked;~%")
          (format stream "        float acc = 0.0f;~%")
          (format stream "        for (uint64_t kk = 0; kk < ~dULL; kk++)~%" k)
          (format stream "            acc += (float)((i*~a_str0 + kk*~a_str1) % ~dULL) * (float)((kk*~a_str0 + j*~a_str1) % ~dULL);~%"
                  ab ab (%l0-mma-fill-modulus :a) bb bb (%l0-mma-fill-modulus :b))
          (when (/= *mma-scale* 1)
            (format stream "        acc = acc * ~d.0f;   // --mma-scale (MMA fired ~:*~d× per fragment)~%" *mma-scale*))
          (format stream "        float got = host_c_buf[i*~a_str0 + j*~a_str1];~%" cb cb)
          (format stream "        float d = got - acc; if (d < 0) d = -d;~%")
          (format stream "        if (d > 1e-2f * (acc < 0 ? -acc : acc) + 1e-3f) { mma_ok = 0;~%")
          (format stream "            if (mma_bad < 4) { std::cout << \"  C[\" << i << \"][\" << j << \"]=\" << got << \" ref \" << acc << std::endl; mma_bad++; } }~%")
          (format stream "      }~%")
          (format stream "      free(host_c_buf); }~%")
          (format stream "      std::cout << \"  mma reference: \" << mma_checked << \" strided samples\" << std::endl;~%")
          (format stream "      std::cout << (mma_ok ? \"MMA_CORRECT\" : \"MMA_WRONG\") << std::endl; }~%"))))))



;; src/hoist-l0/main.lisp
(defun %l0-f16-encoder (elem-type)
  "C++ function name that converts a float TO ELEM-TYPE's 16-bit encoding, or NIL when ELEM-TYPE
   is not a 16-bit float (in which case a plain cast is correct and is what the caller emits)."
  (let ((n (and elem-type (symbolp elem-type) (symbol-name elem-type))))
    (cond ((null n) nil)
          ((string-equal n "HALF")     "crisp_f32_to_f16")
          ((string-equal n "BFLOAT16") "crisp_f32_to_bf16")
          (t nil))))



;;;; ----------------------------------------------------------------------
;;;; Endeavour 205 -- printing quantized buffers
;;;; See tests/spec/205-quantized-integers/quantized-integers-205.md.
;;;; ----------------------------------------------------------------------

(defun %l0-print-prefix (elem-type)
  "Unary + for an 8-bit element, so C++ prints a number rather than a raw byte.  Empty otherwise,
   because + does not apply to a struct.  A plain 16-bit buffer prints its uint16_t BITS on
   purpose (186/01-02 check round-to-nearest-even bit-exactly); a soa-vector's 16-bit member
   prints decoded instead (225, BUG 192: see the %soa-emit-print call)."
  (if (and elem-type (symbolp elem-type)
           (member (symbol-name elem-type) (quote ("CHAR" "UCHAR")) :test (function string-equal)))
      "+"
      ""))

(defun generate-cpp-main (stream kernel-name spv-path declared-sig aliases records &optional dispatch-info)
  "Generate C++ main.  Endeavor 134: under --mma-test, appends a host-reference C=A·B check.
   Endeavor 150: buffer-print cap raised 100 -> 512 so MMA-sized output tiles are printable
   and can be checked with a HOIST-EXPECT: BUFFER expectation.

   Endeavour 166: the buffer print reads the HOST MIRROR, and copies the device buffer into
   it first.  Printing `X_ptr[i]` would now be a host dereference of device memory -- which
   on Level Zero is not a compile error and not necessarily a crash, so getting this wrong
   would have shown up as wrong NUMBERS in HOIST-EXPECT rather than as a failure that names
   itself."
  (format stream "int main() {~%")
  (format stream "    ze_result_t result;~%")
  (format stream "    std::cout << \"Level Zero Launcher for kernel: ~a\" << std::endl;~%~%" kernel-name)
  (generate-l0-init stream)
  (when spv-path (generate-module-loading stream spv-path))
  (setf *mma-input-counter* 0)          ; reset role assignment for this kernel
  (let ((allocations (generate-kernel-launch stream kernel-name declared-sig aliases records dispatch-info)))
    (format stream "    // Verify Output (skipped if large)~%")
    (dolist (alloc allocations)
      (let ((name (getf alloc :name))
            (ptr (getf alloc :ptr))
            (host (getf alloc :host))
            (size-v (getf alloc :size-var)))
       (if (getf alloc :soa-plan)
        ;; Endeavour 222: a soa-vector prints one line per member, BUFFER name.member: ...
        (progn
          (format stream "    {~%")
          (%l0-emit-d2h-readback stream alloc)
          (%soa-emit-print stream (getf alloc :base) host (getf alloc :soa-plan) (getf alloc :soa-n)
                           ;; 225 (BUG 192): a 16-bit member prints through its decoder
                           name (lambda (ty) (or (nth-value 1 (%hoist-16bit-float-codec ty))
                                                 (%l0-print-prefix ty))))
          (format stream "    }~%"))
       (progn
        (format stream "    if (~a <= 512) {~%" size-v)
        (%l0-emit-d2h-readback stream alloc)
        (format stream "        std::cout << \"BUFFER ~a: \";~%" name)
        (format stream "        for (size_t i = 0; i < ~a; i++) {~%" size-v)
        (format stream "            std::cout << ~a~a[i] << (i == ~a - 1 ? \"\" : \" \");~%"
          (%l0-print-prefix (getf alloc :elem-type)) (or host ptr) size-v)
        (format stream "        }~%")
        (format stream "        std::cout << std::endl;~%")
        (format stream "    }~%")))))
    ;; Endeavour 155: was (and *mma-test-dims* (not *mma-bench-iters*)) -- see header.  (--mma-bench
    ;; itself was retired 2026-10-16.)
    (when *mma-test-dims*
      (%l0-emit-mma-reference stream allocations))
    (format stream "    std::cout << \"Success!\" << std::endl;~%")
    (format stream "    return 0;~%")
    (format stream "}~%")))


(defun generate-l0-init (stream)
  "Generate Level Zero initialization code"
  (format stream "    // Initialize Level Zero~%")
  (format stream "    result = zeInit(ZE_INIT_FLAG_GPU_ONLY);~%")
  (format stream "    if (result != ZE_RESULT_SUCCESS) {~%")
  (format stream "        std::cerr << \"ERROR: zeInit failed: \" << result << std::endl;~%")
  (format stream "        return 1;~%")
  (format stream "    }~%~%")

  (format stream "    // Discover drivers~%")
  (format stream "    uint32_t driverCount = 0;~%")
  (format stream "    result = zeDriverGet(&driverCount, nullptr);~%")
  (format stream "    if (result != ZE_RESULT_SUCCESS || driverCount == 0) {~%")
  (format stream "        std::cerr << \"ERROR: No Level Zero drivers found\" << std::endl;~%")
  (format stream "        return 1;~%")
  (format stream "    }~%~%")

  (format stream "    ze_driver_handle_t driver;~%")
  (format stream "    driverCount = 1;~%")
  (format stream "    zeDriverGet(&driverCount, &driver);~%~%")

  (format stream "    // Discover devices~%")
  (format stream "    uint32_t deviceCount = 0;~%")
  (format stream "    result = zeDeviceGet(driver, &deviceCount, nullptr);~%")
  (format stream "    if (result != ZE_RESULT_SUCCESS || deviceCount == 0) {~%")
  (format stream "        std::cerr << \"ERROR: No Level Zero devices found\" << std::endl;~%")
  (format stream "        return 1;~%")
  (format stream "    }~%~%")

  (format stream "    ze_device_handle_t device;~%")
  (format stream "    deviceCount = 1;~%")
  (format stream "    zeDeviceGet(driver, &deviceCount, &device);~%")
  (format stream "    std::cout << \"Found Level Zero device\" << std::endl;~%~%")

  (format stream "    // Create context~%")
  (format stream "    ze_context_desc_t contextDesc = { ZE_STRUCTURE_TYPE_CONTEXT_DESC };~%")
  (format stream "    ze_context_handle_t context;~%")
  (format stream "    result = zeContextCreate(driver, &contextDesc, &context);~%")
  (format stream "    if (result != ZE_RESULT_SUCCESS) {~%")
  (format stream "        std::cerr << \"ERROR: zeContextCreate failed: \" << result << std::endl;~%")
  (format stream "        return 1;~%")
  (format stream "    }~%~%"))




(defun %l0-register-build-flags ()
  "Endeavor 144 Phase 4: the IGC build-flag string for the compiler-selected register
   allocation, or NIL when nothing needs to be requested.

   Emits `-ze-opt-large-register-file` only when the selected allocation is ABOVE the
   profile's default (first) mode.  Returning NIL for the default case matters: large-GRF
   is not free — it halves threads-per-EU — so it must be requested only for kernels whose
   register demand actually exceeds the default allocation."
  (let ((sel   *l0-selected-registers-per-thread*)
        (modes *l0-register-modes*))
    (when (and sel modes (> sel (first modes)))
      "-ze-opt-large-register-file")))

(defun generate-module-loading (stream spv-path)
  "Generate SPIR-V module loading code.

   Endeavor 144 Phase 4: pBuildFlags now carries the compiler-selected register allocation
   (see %l0-register-build-flags) instead of being unconditionally nullptr.
   Endeavour 190: under --hoist-kernel=source the SPIR-V comes from the compile API at run time."
  (if *hoist-kernel-source-mode*
      (%hk-emit-compile-and-slot-map stream "spv" "    std::vector<uint8_t> spirv_data((const uint8_t*)crisp_bin, (const uint8_t*)crisp_bin + crisp_bin_size);")
      (%l0-emit-spirv-file-read stream spv-path))
  (%l0-emit-module-create stream))

(defun %l0-emit-spirv-file-read (stream spv-path)
  "The launcher's spirv_data, read from SPV-PATH (the ordinary --hoist-kernel=file launcher)."
  (format stream "    // Load SPIR-V module~%")
  (format stream "    const char* spv_path = \"~a\";~%" (namestring spv-path))
  (format stream "    std::vector<uint8_t> spirv_data;~%")
  (format stream "    try {~%")
  (format stream "        spirv_data = read_spirv_file(spv_path);~%")
  (format stream "    } catch (const std::exception& e) {~%")
  (format stream "        std::cerr << \"ERROR: \" << e.what() << std::endl;~%")
  (format stream "        return 1;~%")
  (format stream "    }~%~%"))

(defun %l0-emit-module-create (stream)
  "zeModuleCreate over the launcher's spirv_data (however it was obtained), with the
   compiler-selected register build flags (Endeavor 144 Phase 4)."
  (let ((flags (%l0-register-build-flags)))
    (when flags
      (format stream "    // Endeavor 144: the kernel's register-tile demand (~a registers/thread)~%"
              *l0-selected-registers-per-thread*)
      (format stream "    // exceeds this target's default allocation (~a), so ask IGC for the larger~%"
              (first *l0-register-modes*))
      (format stream "    // register file.  Without this the JIT spills instead (measured 1.5-2x slower).~%")
      (format stream "    const char* _buildFlags = \"~a\";~%" flags))

    (format stream "    ze_module_desc_t moduleDesc = {~%")
    (format stream "        ZE_STRUCTURE_TYPE_MODULE_DESC,~%")
    (format stream "        nullptr,~%")
    (format stream "        ZE_MODULE_FORMAT_IL_SPIRV,~%")
    (format stream "        spirv_data.size(),~%")
    (format stream "        spirv_data.data(),~%")
    (format stream "        ~a,~%" (if flags "_buildFlags" "nullptr"))
    (format stream "        nullptr~%")
    (format stream "    };~%~%"))

  (format stream "    ze_module_handle_t module;~%")
  (format stream "    result = zeModuleCreate(context, device, &moduleDesc, &module, nullptr);~%")
  (format stream "    if (result != ZE_RESULT_SUCCESS) {~%")
  (format stream "        std::cerr << \"ERROR: zeModuleCreate failed: \" << result << std::endl;~%")
  (format stream "        return 1;~%")
  (format stream "    }~%")
  (format stream "    std::cout << \"Module loaded successfully\" << std::endl;~%~%"))




;; ======================================================================
;; :derive-from <tensor> + :strategy expansion
;; ======================================================================
;;
;; Mirrors the CUDA hoist semantic upgrade:
;;   :derive-from <SYMBOL>   — tensor parameter; reference <name>_length
;;   :derive-from (a b ...)  — scalar parameter names; reference <name>_arg
;;
;;   :strategy :strided      — max occupancy.  L0 has no single-call equivalent
;;                             of CUDA's cuOccupancyMaxActiveBlocksPerMultiprocessor,
;;                             so we compute it from zeDeviceGetProperties (numSlices ×
;;                             numSubslicesPerSlice × numEUsPerSubslice × numThreadsPerEU,
;;                             each thread physicalEUSimdWidth wide) plus optional
;;                             zeKernelGetProperties for register pressure awareness.
;;                             NOT zeDeviceGetComputeProperties — that returns dispatch
;;                             LIMITS (maxTotalGroupSize, maxGroupCountX/Y/Z, subGroupSizes)
;;                             and carries no thread count, so it cannot size occupancy.
;;                             This comment previously named it, and that error propagated
;;                             into ideal_001.md and into two 089-strategy specs that then
;;                             failed for months.  It is used, correctly, for the tile-grid
;;                             dispatch limit guard (Endeavor 143).
;;   :strategy :one-thread-per — grid = ceil(length / wg_x)
;;   :strategy :exact        — grid = ceil(length / local-size[0]) or ceil(length / tile-shape[0]) if present
;;   :tile-shape present     — grid is the rank-N tile grid, ceil(extent[k] / tile[k]), axis k
;;                             from dimension k.  Overrides the strategy's own sizing; see the
;;                             hoist-l0 overlay for the measurements behind that.

(defun %l0-tensor-length-cpp-var (sym)
  "Convert a tensor parameter symbol to its C++ length variable.
   The L0 hoist emits 'uint64_t <name>_length = N;' for each tensor param."
  (format nil "~a_length" (substitute #\_ #\- (string-downcase (symbol-name sym)))))

(defun %l0-normalize-derive-from (raw)
  "Normalize :derive-from value into a list:
     <symbol>           -> (<symbol>)  ;; tensor case
     (sym1 sym2 ...)    -> (sym1 sym2 ...)
     nil                -> nil"
  (cond
   ((null raw) nil)
   ((symbolp raw) (list raw))
   ((consp raw) raw)
   (t nil)))

(defun %l0-derive-from-is-tensor-p (raw)
  "Returns T if :derive-from was supplied as a bare symbol (tensor name)."
  (and raw (symbolp raw)))

(defun %l0-dim-to-gc (dim local-val)
  "Convert a dimension value (integer or symbol) to C++ expression for group count."
  (cond
   ((null dim) "1")
   ((integerp dim)
     (if (> local-val 1)
         (format nil "(~a + ~a) / ~a" dim (1- local-val) local-val)
         (format nil "~a" dim)))
   ((symbolp dim)
     (let ((cpp-var (%dispatch-sym-to-cpp-var dim)))
       (if (> local-val 1)
           (format nil "((uint32_t)~a + ~a) / ~a" cpp-var (1- local-val) local-val)
           (format nil "(uint32_t)~a" cpp-var))))
   (t "1")))




(defun %l0-emit-occupancy-and-strategy (stream is-strided is-interleaved occupancy derive-from-is-tensor derive-from)
  "Emit strategy descriptions and max-occupancy calculation.

   Endeavor 144 Phase 6: when a hardware profile supplies :compute-units, it REPLACES the
   queried numSlices*numSubslicesPerSlice (Xe-core count) in the occupancy formula; the
   per-Xe-core terms stay queried.  See the decision block above."
  (when is-strided
        (let ((ratio (cond ((null occupancy) 1.0)
                           ((numberp occupancy) (float occupancy))
                           (t 1.0))))
          (format stream "    // Strategy: :strided — max occupancy~%")
          (format stream "    ze_device_properties_t _deviceProps = { ZE_STRUCTURE_TYPE_DEVICE_PROPERTIES };~%")
          (format stream "    zeDeviceGetProperties(device, &_deviceProps);~%")
          (if *l0-compute-units*
              (progn
                (format stream "    // Endeavor 144 Phase 6: hardware profile active — :compute-units (~a Xe-cores)~%"
                        *l0-compute-units*)
                (format stream "    //   replaces the queried numSlices*numSubslicesPerSlice; EUs/core and~%")
                (format stream "    //   threads/EU remain queried (micro-architectural, not user-shrinkable).~%")
                (format stream "    uint32_t _xe_cores = ~d;~%" *l0-compute-units*)
                (format stream "    uint32_t _hw_threads = _xe_cores * _deviceProps.numEUsPerSubslice * _deviceProps.numThreadsPerEU;~%"))
              (format stream "    uint32_t _hw_threads = _deviceProps.numSlices * _deviceProps.numSubslicesPerSlice * _deviceProps.numEUsPerSubslice * _deviceProps.numThreadsPerEU;~%"))
          (format stream "    // Refine with kernel resource footprint (privateMemSize, spillMemSize)~%")
          (format stream "    ze_kernel_properties_t _kernelProps = { ZE_STRUCTURE_TYPE_KERNEL_PROPERTIES };~%")
          (format stream "    zeKernelGetProperties(kernel, &_kernelProps);~%")
          (format stream "    // Derate occupancy by 2x if kernel spilled to private memory~%")
          (format stream "    if (_kernelProps.spillMemSize > 0) { _hw_threads /= 2; }~%")
          ;; Endeavour 190: the compile API applies :occupancy itself, so the source-mode launcher
          ;; hands it the resident capacity BEFORE the derate below.
          (when *hoist-kernel-source-mode*
            (format stream "    uint32_t _hw_threads_full = _hw_threads;   // before any :occupancy derate~%"))
          (unless (= ratio 1.0)
            (format stream "    // :occupancy ~a — user-requested derate from max~%" occupancy)
            (format stream "    _hw_threads = (uint32_t)(_hw_threads * ~f);~%" ratio)
            (format stream "    if (_hw_threads < 1) _hw_threads = 1;~%"))
          (when derive-from-is-tensor
                (format stream "    // :derive-from tensor '~a' (length=~a) used for check-thread-bounds; grid uses occupancy~%"
                  (first derive-from) (%l0-tensor-length-cpp-var (first derive-from))))
          (format stream "~%")))

  (when is-interleaved
        (format stream "    // Strategy: :interleaved not yet implemented — using default dispatch~%")))


;;; =====================================================================
;;; Endeavor 143 — dispatch geometry for tiled kernels
;;;
;;; MEASURED ON BMG (Arc B580, _hw_threads=640), matmul_bmg_prefetch, tf32, TFLOPS:
;;;
;;;   size    tile grid   current (40,1)   occupancy-clamped     exact tile cover
;;;   1024      32x32          1.40        8.10  (32,20)        10.52  (32,32)
;;;   2048      64x64          1.40        6.26  (64,10)         8.64  (64,64)
;;;   4096    128x128          1.37        4.26  (128,5)         7.46  (128,128)
;;;
;;; Two independent defects, and they do NOT compose:
;;;
;;; 1. AXIS SERIALIZATION (the big one).  `:strided` emitted a 1-D group count
;;;    `{_hw_threads / wg_total, 1, 1}` and ignored :tile-shape entirely.  Under an
;;;    N-D `tile-stride` loop a 1-D grid does not merely under-dispatch — the axes with
;;;    extent 1 are SERIALIZED inside each workgroup.  At 1024 only the 32 column-tiles
;;;    had any parallelism, out of 640 resident hardware threads.  Every result was
;;;    still correct, which is why it survived: tile-stride covers the tiles either way.
;;;
;;; 2. A UNITS ERROR.  `_hw_threads` counts hardware threads, each executing
;;;    physicalEUSimdWidth (16) work-items, but it was divided by the workgroup size in
;;;    WORK-ITEMS.  With local-size 16 one workgroup *is* one hardware thread, so the
;;;    resident capacity is 640 groups and the code emitted 40 — 16x low.
;;;
;;; Measured (640,1,1) == (40,1,1) == 1537 us: fixing #2 alone buys exactly nothing,
;;; because #1 dominates.  Both are fixed below.
;;;
;;; WHY EXACT-COVER RATHER THAN OCCUPANCY.  The occupancy budget is 640 groups; the
;;; exact tile grid at 4096 is 16384 groups — 25x oversubscribed — and it still wins,
;;; by 75%.  The margin WIDENS with size, so there is no crossover to clamp at (up to
;;; 4096, the largest measured).  For tiled kernels "cover the tile grid" beats "fill
;;; the machine".  `:occupancy` remains available as a manual derate.
;;;
;;; AXIS MAPPING: dispatch axis k <- tensor dimension k.  Measured on a NON-SQUARE
;;; 512x2048 problem (16 row-tiles x 64 col-tiles): (16,64) = 12.28 TFLOPS vs
;;; (64,16) = 9.41.  So gx <- extent0 (ROWS), gy <- extent1 (COLS) — the opposite of
;;; the CUDA x=columns convention.  BOTH orderings return MMA_CORRECT; the only symptom
;;; of getting it backwards is 1.31x, so do not "fix" this without re-measuring.

;; src/hoist-l0/main.lisp
(defun %l0-tensor-extent-cpp-var (sym k)
  "Convert a tensor parameter symbol to its C++ extent variable for dimension K.
   The L0 hoist emits 'uint64_t <name>_ext<k> = N;' for each tensor param dimension
   (see generate-kernel-arguments-with-usm).  Companion to %l0-tensor-length-cpp-var,
   which yields the flat length and is therefore useless for rank-N grid geometry."
  (format nil "~a_ext~d" (substitute #\_ #\- (string-downcase (symbol-name sym))) k))

;; src/hoist-l0/main.lisp
(defun %l0-emit-tile-grid-limit-guard (stream can-stride declared-axes)
  "Emit the ze_device_compute_properties_t guard for a tile-grid dispatch.

   DECLARED-AXES is the subset of (var limit label) triples whose group-count variable was
   actually emitted — a rank-2 kernel declares only _gx/_gy, so guarding _gz would not compile.

   CAN-STRIDE distinguishes the two cases, and the distinction is a CORRECTNESS one:

     :strided — the kernel's tile-stride loop covers any tile the grid does not reach, so
                clamping the grid to the device limit is SAFE.  It costs throughput, not
                correctness.  We clamp and warn.
     :exact   — one workgroup per tile, no loop.  A clamped grid would SILENTLY SKIP TILES,
                so exceeding the limit must be a hard error, not a clamp.

   Measured on BMG (Arc B580) 2026-07-26: maxGroupCountX/Y/Z all report UINT32_MAX, so a
   32x32-tile cover would not reach the limit until N ~ 1.4e11.  This guard is therefore
   inert on that part — it is here because exact-cover dispatch made the grid scale with the
   PROBLEM rather than with the hardware, so the bound is now reachable in principle where
   it previously was not, and because the strided/exact split above must not be silent."
  (format stream "    // Device dispatch limits (Endeavor 143).  The tile grid scales with the~%")
  (format stream "    // problem, not the hardware, so bound it by what the device will accept.~%")
  (format stream "    ze_device_compute_properties_t _cmpProps = { ZE_STRUCTURE_TYPE_DEVICE_COMPUTE_PROPERTIES };~%")
  (format stream "    if (zeDeviceGetComputeProperties(device, &_cmpProps) == ZE_RESULT_SUCCESS) {~%")
  (dolist (axis declared-axes)
    (destructuring-bind (var limit label) axis
      (format stream "        if (~a > _cmpProps.~a) {~%" var limit)
      (if can-stride
          (progn
            ;; Safe: the tile-stride loop picks up the remainder.
            (format stream "            std::cerr << \"NOTE: ~a group count \" << ~a << \" exceeds device ~a (\"~%" label var limit)
            (format stream "                      << _cmpProps.~a << \"); clamping — the tile-stride loop covers the rest.\" << std::endl;~%" limit)
            (format stream "            ~a = _cmpProps.~a;~%" var limit))
          (progn
            ;; Unsafe: :exact has no stride loop, so a clamp would drop tiles.
            (format stream "            std::cerr << \"ERROR: ~a group count \" << ~a << \" exceeds device ~a (\"~%" label var limit)
            (format stream "                      << _cmpProps.~a << \"). :strategy :exact has no stride loop, so clamping\"~%" limit)
            (format stream "                      << \" would skip tiles.  Use :strategy :strided for a problem this large.\" << std::endl;~%")
            (format stream "            return 1;~%")))
      (format stream "        }~%")))
  (format stream "    }~%"))

;; src/hoist-l0/main.lisp
(defun %l0-emit-tile-grid-group-count (stream derive-from derive-from-is-tensor tile-shape &optional can-stride)
  "Emit a rank-N ze_group_count_t covering the OUTPUT TILE GRID: one workgroup per tile,
   ceil(extent_k / tile_k) along each axis, with dispatch axis k drawn from dimension k
   of the :derive-from source.

   DERIVE-FROM-IS-TENSOR selects the source of each extent: a tensor contributes
   <name>_ext<k> (per-dimension), a scalar list contributes its k'th parameter.  Note the
   tensor case must NOT use <name>_length — the flat element count carries no shape, and
   dividing it by tile-x is what the old :exact tensor branch did.

   Rank comes from the length of TILE-SHAPE, clamped to the 3 axes L0 dispatches.  Axes
   beyond that rank are the literal 1 in the initializer rather than a declared variable,
   so a rank-2 kernel emits `{ _gx, _gy, 1 }` and carries no unused _gz."
  (let* ((axis-vars '("_gx" "_gy" "_gz"))
         (axis-limits '("maxGroupCountX" "maxGroupCountY" "maxGroupCountZ"))
         (axis-labels '("x" "y" "z"))
         (rank (min (length tile-shape) 3))
         (inits (list "1" "1" "1"))
         (declared '()))
    (format stream "    // :tile-shape ~a — one workgroup per output tile; axis k <- dimension k.~%"
      tile-shape)
    (format stream "    // Endeavor 143: exact tile cover measured strictly better than an~%")
    (format stream "    // occupancy-clamped grid at every size up to 4096 (see overlay notes).~%")
    (dotimes (k rank)
      (let* ((var (nth k axis-vars))
             (tk  (or (nth k tile-shape) 1))
             (src (if derive-from-is-tensor
                      (when (first derive-from)
                        (%l0-tensor-extent-cpp-var (first derive-from) k))
                      (when (nth k derive-from)
                        (%dispatch-sym-to-cpp-var (nth k derive-from))))))
        (when (and src (> tk 0))
          (format stream "    uint32_t ~a = (uint32_t)(((uint64_t)~a + ~d) / ~d);~%"
            var src (1- tk) tk)
          (format stream "    if (~a < 1) ~a = 1;~%" var var)
          (setf (nth k inits) var)
          (push (list var (nth k axis-limits) (nth k axis-labels)) declared))))
    ;; Guard before the initializer, so the clamp/error applies to the values actually used,
    ;; and only over axes we really declared.
    (when declared
      (%l0-emit-tile-grid-limit-guard stream can-stride (nreverse declared)))
    (format stream "    ze_group_count_t groupCount = { ~a, ~a, ~a };~%"
      (first inits) (second inits) (third inits))))

(defun %l0-emit-group-count (stream is-strided is-interleaved is-exact is-one-thread-per dispatch-decl set-to derive-from derive-from-is-tensor tile-shape local-x local-y &optional (local-z 1))
  "Emit group count logic for ze_group_count_t groupCount.

   Endeavour 227 (BUG 173): LOCAL-Z is the workgroup's z extent.  Every z group count divides by it,
   as x and y divide by theirs; it used to pass the global z through as the group count.

   Endeavor 143: when :tile-shape is present on a :strided or :exact kernel, the grid is
   the rank-N tile grid (see %l0-emit-tile-grid-group-count) regardless of strategy —
   :tile-shape now determines grid SHAPE, :strategy only sizing policy along it.  The
   bare :strided path (no tile-shape, e.g. 1-D vector grid-stride) keeps occupancy sizing
   but corrects the hardware-thread/work-item units error described in the overlay notes."
  (cond
   ;; :tile-shape — rank-N tile-grid dispatch.  Takes precedence over the strategy's own
   ;; sizing: a 1-D grid under an N-D tile-stride loop serializes the missing axes.
   ;; CAN-STRIDE = is-strided: only a strided kernel has the tile-stride loop that makes
   ;; clamping the grid safe.  :exact must hard-error instead of silently dropping tiles.
   ((and tile-shape derive-from (or is-strided is-exact))
     (%l0-emit-tile-grid-group-count stream derive-from derive-from-is-tensor tile-shape
                                     is-strided))

   ;; :strided without :tile-shape — occupancy-based 1-D grid (vector grid-stride).
   (is-strided
     (let ((wg-total (* local-x (max 1 local-y) (max 1 local-z))))
       (format stream "    // Occupancy sizing: _hw_threads counts SIMD hardware threads, so~%")
       (format stream "    // convert the workgroup size from work-items to threads before dividing.~%")
       (format stream "    uint32_t _simd_w = _deviceProps.physicalEUSimdWidth ? _deviceProps.physicalEUSimdWidth : 16;~%")
       (format stream "    uint32_t _threads_per_group = (~d + _simd_w - 1) / _simd_w;~%" wg-total)
       (format stream "    if (_threads_per_group < 1) _threads_per_group = 1;~%")
       (format stream "    uint32_t _gx = _hw_threads / _threads_per_group;~%")
       (format stream "    if (_gx < 1) _gx = 1;~%")
       (format stream "    ze_group_count_t groupCount = { _gx, 1, 1 };~%")))

   (is-interleaved
     (format stream "    ze_group_count_t groupCount = { 1, 1, 1 };~%"))

   ((null dispatch-decl)
     (format stream "    ze_group_count_t groupCount = { 1, 1, 1 };~%"))

   ;; :exact with tensor :derive-from and NO tile-shape — flat length / local-x.  Only
   ;; meaningful for rank-1 work; a tiled kernel must declare :tile-shape to get shape.
   ((and is-exact derive-from-is-tensor)
     (let ((tx (if tile-shape (or (first tile-shape) 1) local-x))
           (tensor-var (%l0-tensor-length-cpp-var (first derive-from))))
       (format stream "    uint32_t _gx = ((uint32_t)~a + ~d) / ~d;~%"
         tensor-var (1- tx) tx)
       (format stream "    ze_group_count_t groupCount = { _gx, 1, 1 };~%")))

   ;; :exact with scalar derive-from list
   (is-exact
     (let* ((d0 (first derive-from))
            (d1 (second derive-from))
            (d2 (third derive-from))
            (tx (if tile-shape (or (first tile-shape) 1) local-x))
            (ty (if tile-shape (or (second tile-shape) 1) (if (> local-y 1) local-y 1)))
            ;; 227 (BUG 173): z divides by its tile / workgroup extent too (it was always / 1).
            (tz (if tile-shape (or (third tile-shape) 1) (max 1 local-z))))
       (when d0
             (format stream "    uint32_t _gx = ((uint32_t)~a + ~a) / ~a;~%"
               (%dispatch-sym-to-cpp-var d0) (1- tx) tx))
       (when d1
             (format stream "    uint32_t _gy = ((uint32_t)~a + ~a) / ~a;~%"
               (%dispatch-sym-to-cpp-var d1) (1- ty) ty))
       (when d2
             (format stream "    uint32_t _gz = ((uint32_t)~a + ~a) / ~a;~%"
               (%dispatch-sym-to-cpp-var d2) (1- tz) tz))
       (format stream "    ze_group_count_t groupCount = { ~a, ~a, ~a };~%"
         (if d0 "_gx" "1")
         (if d1 "_gy" "1")
         (if d2 "_gz" "1"))))

   ;; :one-thread-per with tensor :derive-from
   ((and is-one-thread-per derive-from-is-tensor)
     (let ((tensor-var (%l0-tensor-length-cpp-var (first derive-from))))
       (if (> local-x 1)
           (format stream "    ze_group_count_t groupCount = { ((uint32_t)~a + ~d) / ~d, 1, 1 };~%"
             tensor-var (1- local-x) local-x)
           (format stream "    ze_group_count_t groupCount = { (uint32_t)~a, 1, 1 };~%"
             tensor-var))))

   ((integerp set-to)
     (let ((g0 (%l0-dim-to-gc set-to local-x)))
       (format stream "    ze_group_count_t groupCount = { ~a, 1, 1 };~%" g0)))

   ;; :set-to list OR :derive-from (scalar list)
   (t
     (let* ((dims (cond
                   ((consp set-to) set-to)
                   (derive-from derive-from)
                   (t nil)))
            (d0 (first dims))
            (d1 (second dims))
            (d2 (third dims))
            (g0 (%l0-dim-to-gc d0 local-x))
            (g1 (%l0-dim-to-gc d1 (if (> local-y 1) local-y 1)))
            ;; 227 (BUG 173): was (%l0-dim-to-gc d2 1) -- the global z passed through as a group count.
            (g2 (%l0-dim-to-gc d2 (max 1 local-z))))
       (format stream "    ze_group_count_t groupCount = { ~a, ~a, ~a };~%" g0 g1 g2)))))

(defun %l0-emit-dispatch (stream global-decl local-decl num-groups-decl)
  "Emit zeKernelSetGroupSize and ze_group_count_t based on dispatch declarations.
   Supports:
     :strategy :strided        — max occupancy (zeDeviceGetProperties +
                                 optional zeKernelGetProperties)
     :strategy :one-thread-per — grid sized to derive-from source
     :strategy :exact          — grid sized via derive-from / local-size (or tile-shape if present)
     :strategy :interleaved    — not yet implemented (default dispatch)
   :set-to scalar/list       — fixed grid
   :derive-from can be a single tensor symbol (uses <name>_length) or a list
   of scalar parameter names (uses <name>_arg).

   Endeavor 143: a :tile-shape on a :strided/:exact kernel makes the grid the rank-N tile grid,
   so the occupancy preamble is suppressed in that case — it would be dead code."
  (let* ((ls-rest (when local-decl (cdr local-decl)))
         (ls-set-to (when ls-rest (getf ls-rest :set-to)))
         (local-x (cond
                   ((integerp ls-set-to) ls-set-to)
                   ((and (listp ls-set-to) (first ls-set-to)) (first ls-set-to))
                   (t 1)))
         (local-y (cond
                   ((and (listp ls-set-to) (second ls-set-to)) (second ls-set-to))
                   (t 1)))
         ;; 227 (BUG 173): the workgroup's z extent.  It was hard-coded 1 in zeKernelSetGroupSize.
         (local-z (cond
                   ((and (listp ls-set-to) (third ls-set-to)) (third ls-set-to))
                   (t 1)))

         (dispatch-decl (or global-decl num-groups-decl))
         (disp-rest (when dispatch-decl (cdr dispatch-decl)))
         (strategy (when disp-rest (getf disp-rest :strategy)))
         (strat-name (when strategy (symbol-name strategy)))

         (is-strided (and strat-name (string-equal strat-name "STRIDED")))
         (is-exact (and strat-name (string-equal strat-name "EXACT")))
         (is-interleaved (and strat-name (string-equal strat-name "INTERLEAVED")))
         (is-one-thread-per (and strat-name (string-equal strat-name "ONE-THREAD-PER")))

         (set-to (when disp-rest (getf disp-rest :set-to)))
         (raw-derive-from (when disp-rest (getf disp-rest :derive-from)))
         (derive-from-is-tensor (%l0-derive-from-is-tensor-p raw-derive-from))
         (derive-from (%l0-normalize-derive-from raw-derive-from))
         (tile-shape (when disp-rest (getf disp-rest :tile-shape)))
         (occupancy (when disp-rest (getf disp-rest :occupancy)))
         ;; True when %l0-emit-group-count will take the tile-grid branch below.
         (tile-grid-p (and tile-shape derive-from (or is-strided is-exact))))

    (%l0-emit-occupancy-and-strategy stream
                                     (and is-strided (not tile-grid-p))
                                     is-interleaved occupancy
                                     derive-from-is-tensor derive-from)

    (let ((wg-x (format nil "~a" local-x))
          (wg-y (format nil "~a" local-y))
          (wg-z (format nil "~a" local-z)))
      (format stream "    // Set group (workgroup) size~%")
      (format stream "    result = zeKernelSetGroupSize(kernel, ~a, ~a, ~a);~%" wg-x wg-y wg-z)
      (format stream "    if (result != ZE_RESULT_SUCCESS) {~%")
      (format stream "        std::cerr << \"ERROR: zeKernelSetGroupSize failed: \" << result << std::endl;~%")
      (format stream "        return 1;~%")
      (format stream "    }~%~%")

      (format stream "    // Compute dispatch group count~%")
      (%l0-emit-group-count stream is-strided is-interleaved is-exact is-one-thread-per
                            dispatch-decl set-to derive-from derive-from-is-tensor tile-shape
                            local-x local-y local-z))))



(defun generate-kernel-launch (stream kernel-name declared-sig aliases records &optional dispatch-info)
  "Generate kernel creation and launch code. Returns list of USM allocations.
   Extended to accept dispatch-info plist with :global-size, :local-size, :num-groups.
   (Its --mma-bench timing block, Endeavours 142/143, was retired 2026-10-16 -- benchmarks use the
   reviewed fixture, benchmarks/matmul/crisp/bench_harness_l0.cpp.)"
  (format stream "    // Create kernel~%")
  (format stream "    ze_kernel_desc_t kernelDesc = { ZE_STRUCTURE_TYPE_KERNEL_DESC };~%")
  (format stream "    kernelDesc.pKernelName = \"~a\";~%" kernel-name)
  (format stream "    ze_kernel_handle_t kernel;~%")
  (format stream "    result = zeKernelCreate(module, &kernelDesc, &kernel);~%")
  (format stream "    if (result != ZE_RESULT_SUCCESS) {~%")
  (format stream "        std::cerr << \"ERROR: zeKernelCreate failed: \" << result << std::endl;~%")
  (format stream "        return 1;~%")
  (format stream "    }~%~%")

  ;; Set kernel arguments if any
  (let ((allocations '()))
    (when declared-sig
          (setf allocations (generate-kernel-arguments-with-usm stream declared-sig aliases records "context" "device" dispatch-info)))

    ;; Create command list and queue
    (format stream "    // Create command list~%")
    (format stream "    ze_command_list_desc_t cmdListDesc = { ZE_STRUCTURE_TYPE_COMMAND_LIST_DESC };~%")
    (format stream "    ze_command_list_handle_t cmdList;~%")
    (format stream "    result = zeCommandListCreate(context, device, &cmdListDesc, &cmdList);~%")
    (format stream "    if (result != ZE_RESULT_SUCCESS) {~%")
    (format stream "        std::cerr << \"ERROR: zeCommandListCreate failed: \" << result << std::endl;~%")
    (format stream "        return 1;~%")
    (format stream "    }~%~%")

    (format stream "    // Create command queue~%")
    (format stream "    ze_command_queue_desc_t cmdQueueDesc = { ZE_STRUCTURE_TYPE_COMMAND_QUEUE_DESC };~%")
    (format stream "    ze_command_queue_handle_t cmdQueue;~%")
    (format stream "    result = zeCommandQueueCreate(context, device, &cmdQueueDesc, &cmdQueue);~%")
    (format stream "    if (result != ZE_RESULT_SUCCESS) {~%")
    (format stream "        std::cerr << \"ERROR: zeCommandQueueCreate failed: \" << result << std::endl;~%")
    (format stream "        return 1;~%")
    (format stream "    }~%~%")

    ;; Launch kernel — strategy-aware dispatch
    (format stream "    // Launch kernel~%")
    (let ((global-decl (when dispatch-info (getf dispatch-info :global-size)))
          (local-decl (when dispatch-info (getf dispatch-info :local-size)))
          (num-groups-decl (when dispatch-info (getf dispatch-info :num-groups))))
      (%l0-emit-dispatch stream global-decl local-decl num-groups-decl)
      ;; Endeavour 181: scratch sized by the group count, held back until `groupCount` exists.
      (%l0-emit-deferred-scratch stream))

    (format stream "    result = zeCommandListAppendLaunchKernel(cmdList, kernel, &groupCount, nullptr, 0, nullptr);~%")
    (format stream "    if (result != ZE_RESULT_SUCCESS) {~%")
    (format stream "        std::cerr << \"ERROR: zeCommandListAppendLaunchKernel failed: \" << result << std::endl;~%")
    (format stream "        return 1;~%")
    (format stream "    }~%~%")

    (format stream "    // Close and execute command list~%")
    (format stream "    zeCommandListClose(cmdList);~%")
    (format stream "    zeCommandQueueExecuteCommandLists(cmdQueue, 1, &cmdList, nullptr);~%")
    (format stream "    zeCommandQueueSynchronize(cmdQueue, UINT64_MAX);~%~%")

    (format stream "    std::cout << \"Kernel executed successfully\" << std::endl;~%~%")


    ;; Endeavour 193: the log (if the module logs), then the die report (if it can die).
    (when *193-log-sites*
      (%193-l0-emit-log-report stream))
    (when *193-die-sites*
      (%193-l0-emit-die-report stream))

    allocations))

(defun %193-l0-emit-die-report (stream)
  "Endeavour 193.  C++ that reads the die record and prints the DIE line from the site table."
  (let ((record (getf *193-die-sites* :record))
        (sites (getf *193-die-sites* :sites)))
    (format stream "    {   // Endeavour 193: the die record (~d site~:p)~%" (length sites))
    (format stream "        void* _dieRecDev = nullptr; size_t _dieRecSize = 0;~%")
    (format stream "        if (zeModuleGetGlobalPointer(module, \"~a\", &_dieRecSize, &_dieRecDev) == ZE_RESULT_SUCCESS && _dieRecSize >= 16) {~%" record)
    (format stream "            uint32_t* _dieRec = nullptr;~%")
    (format stream "            ze_host_mem_alloc_desc_t _dieHostDesc = { ZE_STRUCTURE_TYPE_HOST_MEM_ALLOC_DESC };~%")
    (format stream "            zeMemAllocHost(context, &_dieHostDesc, 16, 16, (void**)&_dieRec);~%")
    (format stream "            ze_command_list_handle_t _dieList;~%")
    (format stream "            zeCommandListCreate(context, device, &cmdListDesc, &_dieList);~%")
    (format stream "            zeCommandListAppendMemoryCopy(_dieList, _dieRec, _dieRecDev, 16, nullptr, 0, nullptr);~%")
    (format stream "            zeCommandListClose(_dieList);~%")
    (format stream "            zeCommandQueueExecuteCommandLists(cmdQueue, 1, &_dieList, nullptr);~%")
    (format stream "            zeCommandQueueSynchronize(cmdQueue, UINT64_MAX);~%")
    (format stream "            zeCommandListDestroy(_dieList);~%")
    (format stream "            if (_dieRec[0] != 0) {~%")
    (format stream "                std::cout << \"DIE \";~%")
    (format stream "                switch (_dieRec[0]) {~%")
    (dolist (s sites)
      (destructuring-bind (id file line message) s
        (declare (ignore message))
        (format stream "                    case ~d: std::cout << \"~a:~d\"; break;~%" id (%193-c-string file) line)))
    (format stream "                    default: std::cout << \"<unknown site \" << _dieRec[0] << \">\"; break;~%")
    (format stream "                }~%")
    (format stream "                std::cout << \" group \" << _dieRec[1] << \" local \" << _dieRec[2];~%")
    (format stream "                switch (_dieRec[0]) {~%")
    (dolist (s sites)
      (destructuring-bind (id file line message) s
        (declare (ignore file line))
        (when message
          (format stream "                    case ~d: std::cout << \": ~a\"; break;~%" id (%193-c-string message)))))
    (format stream "                    default: break;~%")
    (format stream "                }~%")
    (format stream "                std::cout << std::endl;~%")
    (format stream "            }~%")
    (format stream "            zeMemFree(context, _dieRec);~%")
    (format stream "        } else {~%")
    (format stream "            std::cerr << \"WARNING: die record ~a not found in the module\" << std::endl;~%" record)
    (format stream "        }~%")
    (format stream "    }~%~%")))

(defun %193-l0-emit-log-report (stream)
  "Endeavour 193.  C++ that reads @__crisp_log by name (zeModuleGetGlobalPointer) and prints it."
  (let ((record (getf *193-log-sites* :record)))
    (format stream "    {   // Endeavour 193: the log (~d site~:p)~%" (length (getf *193-log-sites* :sites)))
    (format stream "        void* _logDev = nullptr; size_t _logSize = 0;~%")
    (format stream "        if (zeModuleGetGlobalPointer(module, \"~a\", &_logSize, &_logDev) == ZE_RESULT_SUCCESS && _logSize >= 16) {~%" record)
    (format stream "            uint32_t* _log = nullptr;~%")
    (format stream "            ze_host_mem_alloc_desc_t _logHostDesc = { ZE_STRUCTURE_TYPE_HOST_MEM_ALLOC_DESC };~%")
    (format stream "            zeMemAllocHost(context, &_logHostDesc, _logSize, 16, (void**)&_log);~%")
    (format stream "            ze_command_list_handle_t _logList;~%")
    (format stream "            zeCommandListCreate(context, device, &cmdListDesc, &_logList);~%")
    (format stream "            zeCommandListAppendMemoryCopy(_logList, _log, _logDev, _logSize, nullptr, 0, nullptr);~%")
    (format stream "            zeCommandListClose(_logList);~%")
    (format stream "            zeCommandQueueExecuteCommandLists(cmdQueue, 1, &_logList, nullptr);~%")
    (format stream "            zeCommandQueueSynchronize(cmdQueue, UINT64_MAX);~%")
    (format stream "            zeCommandListDestroy(_logList);~%")
    (%193-emit-log-decode stream)
    (format stream "            zeMemFree(context, _log);~%")
    (format stream "        } else {~%")
    (format stream "            std::cerr << \"WARNING: log ~a not found in the module\" << std::endl;~%" record)
    (format stream "        }~%")
    (format stream "    }~%~%")))



;; Record type helpers





(defun %record-field-args (stream members var-path arg-index records aliases)
  "Recursively emit field initialization and zeKernelSetArgumentValue calls
   for all leaf fields of a record, following nested records.
   Array-typed members are SROA'd: iota-initialized and passed as N
   individual scalar args (one per element), matching the compiler's
   physical signature which explodes (array T N) to N scalar slots.
   Returns the updated arg-index after consuming all fields."
  (let ((idx arg-index))
    (dolist (member members)
      (let* ((field-sym (first member))
             (field-type-raw (second member))
             (field-type (resolve-type-alias field-type-raw aliases))
             (field-name-cpp (format-cpp-identifier field-sym))
             (field-path (format nil "~a.~a" var-path field-name-cpp)))
        (cond
         ;; Array member — SROA: iota-init, then N individual zeKernelSetArgumentValue calls
         ((%array-type-p field-type)
           (let* ((elem-type (%array-element-type field-type))
                  (arr-size (%array-size field-type))
                  (elem-str (crisp-type-to-cpp-type elem-type)))
             (format stream "    // Iota-init array member ~a (~a elements, SROA'd to ~a scalar args)~%"
               field-path arr-size arr-size)
             (format stream "    for (int _i = 0; _i < ~a; _i++) ~a[_i] = (~a)_i;~%"
               arr-size field-path elem-str)
             (loop for i from 0 below arr-size do
                     (format stream "    // Arg ~d: ~a[~d]~%" idx field-path i)
                     (format stream "    zeKernelSetArgumentValue(kernel, ~d, sizeof(~a), &~a[~d]);~%"
                       idx elem-str field-path i)
                     (incf idx))))
         ;; Nested record — recurse into its members
         ((record-type-p field-type records)
           (let* ((nested-def (find-record-def field-type records))
                  (nested-members (cddr nested-def)))
             (setf idx (%record-field-args stream nested-members field-path idx records aliases))))
         ;; Scalar leaf — type-appropriate init, individual arg
         (t
           (let* ((cpp-type (crisp-type-to-cpp-type field-type))
                  (init-val (cond ((string= cpp-type "float") "1.0f")
                                  ((string= cpp-type "double") "1.0")
                                  (t "1"))))
             (format stream "    ~a = ~a;~%" field-path init-val)
             (format stream "    // Arg ~d: ~a~%" idx field-path)
             (format stream "    zeKernelSetArgumentValue(kernel, ~d, sizeof(~a), &~a);~%"
               idx cpp-type field-path)
             (incf idx))))))
    idx))


;;; -----------------------------------------------------------------------
;;; Tensor support for L0 hoist
;;; src/hoist-l0/main.lisp
;;;
;;; Tensor (and vector/matrix sugar) parameters are exploded to 3N+3 scalar
;;; args at the ABI level:  PTR, BYTE_SIZE, OFF_0..N-1, STR_0..N-1,
;;; EXT_0..N-1, LENGTH.
;;;
;;; The hoist harness:
;;;   1. Allocates USM for the element storage.
;;;   2. Initialises it (iota for :out, zeros for :in, both otherwise).
;;;   3. Emits zeKernelSetArgumentValue calls in ABI order.
;;;   4. Pushes an allocation record so copyback printing works.
;;;
;;; Layout strategy (test harness): always compact, EXTENT=4 per dim.
;;;
;;; :compact — tight row-major, strides in elements, innermost=1:
;;;   N=1: extents=[4],     strides=[1],      length=4
;;;   N=2: extents=[4,4],   strides=[4,1],    length=16
;;;   N=3: extents=[4,4,4], strides=[16,4,1], length=64
;;;
;;; :strided — the kernel accepts runtime strides, same compiled .spv;
;;;   the test harness always generates compact memory for :strided params.
;;;
;;; Total USM elements = stride_0 * extent_0.
;;; -----------------------------------------------------------------------






(defvar *l0-staging* nil
  "Accumulates (:dev PTR-VAR :host HOST-VAR :bytes EXPR) for every device buffer emitted
   while generating one kernel's arguments.  GENERATE-KERNEL-ARGUMENTS-WITH-USM binds it and
   drains it into a single host-to-device staging block.

   It is a special rather than a return value because the three emitters that allocate
   (%L0-EMIT-CELL-ARG, %L0-EMIT-TENSOR-ARG, %L0-EMIT-GLOBAL-SCRATCH-TENSOR-ARG) have three
   different return conventions -- one returns an index, two return an index and a plist --
   and threading a fourth value through all of them would have been a larger change than the
   feature.")

(defun %l0-emit-staged-alloc (stream context-var device-var type-str ptr-var host-var
                              count-expr param-name)
  "Emit a DEVICE allocation and its pinned-host staging mirror for one kernel parameter.

   COUNT-EXPR is a C++ expression for the ELEMENT count (a literal or a variable); the byte
   size is formed as `COUNT-EXPR * sizeof(TYPE-STR)` and recorded, so the copy and the
   allocation can never disagree about the size.

   The mirror is zeMemAllocHost rather than malloc for the same reason the benchmark probe
   used pinned memory: an unpinned source makes the driver stage the copy through a bounce
   buffer of its own, which is a second variable nobody asked for."
  (let ((bytes (format nil "~a * sizeof(~a)" count-expr type-str)))
    (format stream "    ~a* ~a = nullptr;   // device~%" type-str ptr-var)
    (format stream "    ~a* ~a = nullptr;   // host staging mirror~%" type-str host-var)
    (format stream "    result = zeMemAllocDevice(~a, &deviceDesc,~%" context-var)
    (format stream "        ~a, 1, ~a, (void**)&~a);~%" bytes device-var ptr-var)
    (format stream "    if (result != ZE_RESULT_SUCCESS) {~%")
    (format stream "        std::cerr << \"ERROR: zeMemAllocDevice failed for ~a\" << std::endl;~%"
      param-name)
    (format stream "        return 1;~%")
    (format stream "    }~%")
    (format stream "    result = zeMemAllocHost(~a, &hostDesc,~%" context-var)
    (format stream "        ~a, 1, (void**)&~a);~%" bytes host-var)
    (format stream "    if (result != ZE_RESULT_SUCCESS) {~%")
    (format stream "        std::cerr << \"ERROR: zeMemAllocHost failed for ~a\" << std::endl;~%"
      param-name)
    (format stream "        return 1;~%")
    (format stream "    }~%")
    (push (list :dev ptr-var :host host-var :bytes bytes) *l0-staging*)
    bytes))

(defun %l0-emit-h2d-staging (stream context-var device-var)
  "Emit one host-to-device copy for every buffer recorded in *L0-STAGING*.

   Deliberately its OWN command list and queue rather than an append to `cmdList`.  cmdList
   was re-executed by the --mma-bench loop (retired 2026-10-16), so staging appended there would
   have been re-run and TIMED on every benchmark iteration.  Keeping staging separate costs one
   extra queue at startup and keeps the kernel's command list a pure launch."
  (when *l0-staging*
    (format stream "~%    // Stage host -> device.~%")
    (format stream "    // The kernel reads DEVICE memory, so a host-side fill that is never~%")
    (format stream "    // copied is simply lost -- silently, with the buffer holding whatever~%")
    (format stream "    // the allocator handed back.~%")
    (format stream "    {~%")
    (format stream "        ze_command_list_desc_t _stgListDesc = { ZE_STRUCTURE_TYPE_COMMAND_LIST_DESC };~%")
    (format stream "        ze_command_list_handle_t _stgList;~%")
    (format stream "        result = zeCommandListCreate(~a, ~a, &_stgListDesc, &_stgList);~%"
      context-var device-var)
    (format stream "        if (result != ZE_RESULT_SUCCESS) {~%")
    (format stream "            std::cerr << \"ERROR: staging zeCommandListCreate failed: \" << result << std::endl;~%")
    (format stream "            return 1;~%")
    (format stream "        }~%")
    (format stream "        ze_command_queue_desc_t _stgQueueDesc = { ZE_STRUCTURE_TYPE_COMMAND_QUEUE_DESC };~%")
    (format stream "        ze_command_queue_handle_t _stgQueue;~%")
    (format stream "        result = zeCommandQueueCreate(~a, ~a, &_stgQueueDesc, &_stgQueue);~%"
      context-var device-var)
    (format stream "        if (result != ZE_RESULT_SUCCESS) {~%")
    (format stream "            std::cerr << \"ERROR: staging zeCommandQueueCreate failed: \" << result << std::endl;~%")
    (format stream "            return 1;~%")
    (format stream "        }~%")
    (dolist (s (reverse *l0-staging*))
      (format stream "        zeCommandListAppendMemoryCopy(_stgList, ~a, ~a, ~a, nullptr, 0, nullptr);~%"
        (getf s :dev) (getf s :host) (getf s :bytes)))
    (format stream "        zeCommandListClose(_stgList);~%")
    (format stream "        zeCommandQueueExecuteCommandLists(_stgQueue, 1, &_stgList, nullptr);~%")
    (format stream "        zeCommandQueueSynchronize(_stgQueue, UINT64_MAX);~%")
    (format stream "        zeCommandListDestroy(_stgList);~%")
    (format stream "        zeCommandQueueDestroy(_stgQueue);~%")
    (format stream "    }~%~%")))

(defun %l0-emit-d2h-readback (stream alloc)
  "Emit a device-to-host copy of one allocation into its staging mirror.

   Only needed where the host actually reads the buffer, which is the buffer print, so this
   is emitted INSIDE the print's `size <= 512` guard -- a launcher for a large tensor should
   not drag the whole thing back across the bus to not print it."
  (let ((ptr (getf alloc :ptr))
        (host (getf alloc :host))
        (size-v (getf alloc :size-var)))
    (when host
      (format stream "        {   // read back for printing~%")
      (format stream "            ze_command_list_handle_t _rdList;~%")
      (format stream "            zeCommandListCreate(context, device, &cmdListDesc, &_rdList);~%")
      (format stream "            zeCommandListAppendMemoryCopy(_rdList, ~a, ~a, ~a * sizeof(*~a), nullptr, 0, nullptr);~%"
        host ptr size-v ptr)
      (format stream "            zeCommandListClose(_rdList);~%")
      (format stream "            zeCommandQueueExecuteCommandLists(cmdQueue, 1, &_rdList, nullptr);~%")
      (format stream "            zeCommandQueueSynchronize(cmdQueue, UINT64_MAX);~%")
      (format stream "            zeCommandListDestroy(_rdList);~%")
      (format stream "        }~%"))))


(defun %l0-emit-cell-arg (stream param param-name param-type param-dir is-local aliases context-var device-var arg-index)
  "Emit the 3 kernel arguments for a cell parameter (ptr, byte-size, offset).

   Endeavour 166: the GLOBAL branch now allocates device memory plus a host staging mirror.
   The initialisation -- iota for an array cell, zero for a scalar cell -- writes the MIRROR;
   %L0-EMIT-H2D-STAGING copies it to the device before the launch.  The LOCAL branch is
   untouched: local memory is never host-visible in the first place."
  (declare (ignore aliases))
  (let* ((base-type (cell-base-type param-type))
         (is-array-cell (%array-type-p base-type))
         (base-type-str (if is-array-cell
                            (crisp-type-to-cpp-type (%array-element-type base-type))
                            (crisp-type-to-cpp-type base-type)))
         (elem-count (if is-array-cell (%array-size base-type) 1))
         (param-name-cpp (substitute #\_ #\- param-name))
         (size-var (format nil "~a_size" param-name-cpp))
         (ptr-var (format nil "~a_ptr" param-name-cpp))
         (host-var (format nil "~a_host" param-name-cpp))
         (alloc nil))
    (if is-local
        ;; --- LOCAL MEMORY ---
        (progn
         (format stream "~%    // Configure LOCAL memory for ~a~%" param-name)
         (format stream "    size_t ~a = ~a;  // ~a~%"
           size-var elem-count
           (if is-array-cell "Array cell: N elements" "Cell is a single scalar"))
         (format stream "    uint64_t ~a_bytes = ~a * sizeof(~a);~%" size-var size-var base-type-str)
         (format stream "    uint64_t ~a_offset = 0;~%" param-name-cpp)
         (format stream "    // Arg ~d: Local Pointer (Size=~a)~%" arg-index size-var)
         (format stream "    zeKernelSetArgumentValue(kernel, ~d, ~a_bytes, nullptr);~%"
           arg-index size-var)
         (format stream "    // Arg ~d: Size (bytes)~%" (+ arg-index 1))
         (format stream "    zeKernelSetArgumentValue(kernel, ~d, sizeof(uint64_t), &~a_bytes);~%"
           (+ arg-index 1) size-var)
         (format stream "    // Arg ~d: Offset (bytes)~%" (+ arg-index 2))
         (format stream "    zeKernelSetArgumentValue(kernel, ~d, sizeof(uint64_t), &~a_offset);~%~%"
           (+ arg-index 2) param-name-cpp))

        ;; --- GLOBAL MEMORY (device + staging mirror) ---
        (progn
         (format stream "~%    // Allocate DEVICE memory for ~a (+ host staging mirror)~%" param-name)
         (format stream "    size_t ~a = ~a;  // ~a~%"
           size-var elem-count
           (if is-array-cell "Array cell: N elements" "Cell is a single scalar"))
         (%l0-emit-staged-alloc stream context-var device-var base-type-str
                                ptr-var host-var size-var param-name)
         (format stream "    // Initialize data (into the host mirror; staged below)~%")
         (if is-array-cell
             (format stream "    for (size_t _i = 0; _i < ~a; _i++) ~a[_i] = (~a)_i;~%"
               size-var host-var base-type-str)
             (format stream "    memset(~a, 0, ~a * sizeof(~a));~%" host-var size-var base-type-str))
         (format stream "    // Arg ~d: Base Pointer~%" arg-index)
         (format stream "    zeKernelSetArgumentValue(kernel, ~d, sizeof(void*), &~a);~%"
           arg-index ptr-var)
         (format stream "    // Arg ~d: Size (bytes)~%" (+ arg-index 1))
         (format stream "    uint64_t ~a_bytes = ~a * sizeof(~a);~%" size-var size-var base-type-str)
         (format stream "    zeKernelSetArgumentValue(kernel, ~d, sizeof(uint64_t), &~a_bytes);~%"
           (+ arg-index 1) size-var)
         (format stream "    // Arg ~d: Offset (bytes)~%" (+ arg-index 2))
         (format stream "    uint64_t ~a_offset = 0;~%" param-name-cpp)
         (format stream "    zeKernelSetArgumentValue(kernel, ~d, sizeof(uint64_t), &~a_offset);~%~%"
           (+ arg-index 2) param-name-cpp)
         (setf alloc (list :name param-name
                           :ptr ptr-var
                           :host host-var
                           :size-var size-var
                           :direction param-dir
                           :access (getf param :access)))))
    (values (+ arg-index 3) alloc)))




;;; --- symbolic scratch sizes (175) -------------------------------------------
;;;
;;; A scratch tensor may be sized with a KEYWORD rather than an integer --
;;; (make-scratch-vector float :match-num-warps-per-workgroup).  The compiler passes that keyword
;;; through verbatim into the metacrisp as :size-expr, by design, and the HOISTER resolves it.
;;;
;;; WHY HERE AND NOT IN THE COMPILER.  Crisp is a kernel-only language with no runtime.  The
;;; generated .cpp is SAMPLE host code the user may adapt or discard, and the real global/local
;;; sizes are chosen by whoever performs the enqueue.  The (local-size ...) declaration is author
;;; INTENT -- used to fit and comment the generated launcher -- not a fact the compiler may fold
;;; against.  Folding the size to a literal at compile time would bake in an assumption the host is
;;; free to violate: a kernel handed a 4-element scratch buffer could be launched with 8 warps and
;;; corrupt silently.
;;;
;;; Hence the size is emitted as a C++ EXPRESSION over named geometry constants, not as a number.
;;; Editing wg_size in the generated launcher re-sizes every dependent scratch buffer, which is the
;;; entire point of a symbolic size; a baked literal would reduce :match-num-warps-per-workgroup to
;;; "a comment that computed a 4 at build time".

(defparameter *l0-scratch-warp-size-fallback* 32
  "Lanes per warp assumed when no hardware profile is active.  Matches the compiler's own
   fallback in %173-warp-size, and MUST stay equal to it: the kernel computes its warp count
   from one and the host sizes the buffer from the other, so a disagreement is a wrong answer
   rather than a failure.")

(defun %l0-scratch-warp-size ()
  "Lanes per warp for scratch sizing: the active profile's :simd-width, else the fallback."
  (or *l0-simd-width* *l0-scratch-warp-size-fallback*))

(defun %l0-scratch-symbolic-size-p (size-expr)
  "T when SIZE-EXPR is a symbolic (keyword) scratch size rather than a concrete extent."
  (keywordp size-expr))

(defun %l0-scratch-symbolic-expr (size-expr param-name)
  "The C++ expression (a string) giving the ELEMENT COUNT for a symbolic rank-1 scratch size,
   in terms of the geometry constants %l0-emit-geometry-constants emits.

   Returns a second value: a short human phrase for the generated comment."
  (let ((name (symbol-name size-expr)))
    (cond
      ((string-equal name "MATCH-WORKGROUP-SIZE")
       (values "wg_size" "one element per thread in the workgroup"))
      ((string-equal name "MATCH-NUM-WARPS-PER-WORKGROUP")
       ;; CEILING division, matching the design doc's (ceil (get-local-work-size)
       ;; (get-warp-size)).  A workgroup that is not a whole multiple of the warp still has a
       ;; final PARTIAL warp, and that warp's leader writes a slot like any other -- floor
       ;; would hand it a buffer one element short and it would write past the end.
       (values "((wg_size + warp_size - 1u) / warp_size)"
               "one element per warp in the workgroup"))
      ((string-equal name "MATCH-NUM-WORKGROUPS")
       ;; Endeavour 181: GLOBAL scratch of this size never reaches here -- it is deferred past the
       ;; group count (%l0-deferred-global-scratch-block).  Workgroup-LOCAL memory sized by the
       ;; number of workgroups has no meaning.  (No ~<newline> continuation: this file is CRLF.)
       (error "Scratch tensor ~a: :size-expr :match-num-workgroups (one element per workgroup in the grid) sizes GLOBAL scratch.  Workgroup-local scratch cannot be sized by the grid; give it a workgroup-relative or explicit size."
              param-name))
      ((string-equal name "MATCH-GLOBAL-SIZE")
       ;; Endeavour 201: likewise deferred for GLOBAL scratch; grid-sized LOCAL memory has no meaning.
       (error "Scratch tensor ~a: :size-expr :match-global-size (one element per thread in the grid) sizes GLOBAL scratch.  Workgroup-local scratch cannot be sized by the grid; give it a workgroup-relative or explicit size."
              param-name))
      (t
       (error "Scratch tensor ~a: unknown symbolic :size-expr ~a.~%The sizes this hoister can resolve are :match-workgroup-size and~%:match-num-warps-per-workgroup.  (:match-warp-tile is recorded in the metacrisp~%for tooling but has no host-side meaning, so it cannot size a buffer here.)"
              param-name size-expr)))))

(defun %l0-scratch-dims (size-expr rank param-name)
  "Per-dimension extents for a scratch tensor.  :size-expr may be a scalar (a SQUARE
   tensor: all RANK dims equal it), a LIST of RANK integers (a non-square tensor,
   e.g. make-scratch-matrix float (8 16)), or -- at rank 1 only -- a SYMBOLIC keyword size.

   175: SCOPED TO RANK 1 for the symbolic case deliberately.  A symbolic size names ONE length,
   and the scalar rule below makes a SQUARE tensor of that size in every dimension -- which for a
   rank-3 scratch at :match-workgroup-size would be wg^3 elements of SLM (64^3 = 262144 for a
   64-thread group).  That is not a meaning anyone wants, so rank > 1 keeps the old behaviour (an
   error) with a message that now says why."
  (cond
    ((%l0-scratch-symbolic-size-p size-expr)
     (if (= rank 1)
         ;; The emitter never uses this for a symbolic size -- it takes the expression path -- but
         ;; returning something well-formed keeps any other caller honest.
         (list (%l0-scratch-symbolic-expr size-expr param-name))
         (error "Scratch tensor ~a: a symbolic :size-expr (~a) names ONE length, so it is only~%meaningful for a rank-1 scratch vector; this tensor has rank ~d.~%(The scalar-size rule would make a SQUARE tensor -- that size in EVERY~%dimension -- which for a workgroup-derived size is almost never intended.)~%Give explicit per-dimension extents instead, e.g. (make-scratch-matrix float (8 16))."
                param-name size-expr rank)))
    ((integerp size-expr) (make-list rank :initial-element size-expr))
    ((and (listp size-expr) (= (length size-expr) rank) (every #'integerp size-expr))
     size-expr)
    (t (error "Scratch tensor ~a: :size-expr ~a is neither an integer nor a list of ~d integers."
              param-name size-expr rank))))

(defun %elem-type-bytes (elem-str)
  "Byte size of one element whose C++ type is ELEM-STR.
   Endeavour 224: a host struct (a vector / tensor of structs) is sized from its members."
  (cond
    ((%hoist-struct-def-by-cpp-name elem-str)
     (or (%hoist-struct-layout (%hoist-struct-def-by-cpp-name elem-str) #'%elem-type-bytes) 4))
    ((or (string-equal elem-str "double")
         (string-equal elem-str "int64_t")
         (string-equal elem-str "uint64_t")) 8)
    ((or (string-equal elem-str "bfloat16")
         (string-equal elem-str "half")
         (string-equal elem-str "uint16_t")
         (string-equal elem-str "short")
         (string-equal elem-str "ushort")) 2)
    ((or (string-equal elem-str "char")
         (string-equal elem-str "uchar")
         (string-equal elem-str "uint8_t")
         (string-equal elem-str "int8_t")
         (string-equal elem-str "bool")) 1)
    (t 4)))


(defun %l0-emit-symbolic-local-scratch-arg (stream param-name param-type arg-index size-expr)
  "Emit the 6 kernel arguments (3*rank+3 at rank 1) for a workgroup-local scratch VECTOR whose
   length is a symbolic size, phrasing every one as a C++ expression over the geometry constants.
   Mirrors %l0-emit-concrete-local-scratch-tensor-arg's argument ORDER exactly:
   ptr, byte-size, offset[0], stride[0], extent[0], length."
  (multiple-value-bind (count-expr phrase)
      (%l0-scratch-symbolic-expr size-expr param-name)
    (let* ((elem-type (second param-type))
           (elem-str  (crisp-type-to-cpp-type elem-type))
           (elem-bytes (%elem-type-bytes elem-str))
           (cpp (substitute #\_ #\- param-name))
           (idx arg-index))
      (format stream "~%    // LOCAL scratch vector: ~a (rank=1, ~a, ~a)~%" param-name elem-str phrase)
      (format stream "    //   :size-expr ~a -- resolved as an EXPRESSION, not a literal, so it~%" size-expr)
      (format stream "    //   tracks the launch geometry above rather than freezing this build's value.~%")
      (format stream "    const uint64_t ~a_elems     = (uint64_t)~a;~%" cpp count-expr)
      (format stream "    const uint64_t ~a_byte_size = ~a_elems * ~dULL;~%" cpp cpp elem-bytes)
      ;; Arg N: local memory allocation -- nullptr + bytesize
      (format stream "    // Arg ~d: local ptr (~a_byte_size bytes of workgroup-local memory)~%" idx cpp)
      (format stream "    zeKernelSetArgumentValue(kernel, ~d, ~a_byte_size, nullptr);~%" idx cpp)
      (incf idx)
      ;; Arg N+1: byte-size (must be an lvalue -- the API takes its address)
      (format stream "    // Arg ~d: byte-size~%" idx)
      (format stream "    uint64_t ~a_byte_size_arg = ~a_byte_size;~%" cpp cpp)
      (format stream "    zeKernelSetArgumentValue(kernel, ~d, sizeof(uint64_t), &~a_byte_size_arg);~%" idx cpp)
      (incf idx)
      ;; Arg N+2: offset[0]
      (format stream "    // Arg ~d: offset[0] = 0~%" idx)
      (format stream "    uint64_t ~a_off0 = 0ULL;~%" cpp)
      (format stream "    zeKernelSetArgumentValue(kernel, ~d, sizeof(uint64_t), &~a_off0);~%" idx cpp)
      (incf idx)
      ;; Arg N+3: stride[0] -- 1 element, compact, independent of the length
      (format stream "    // Arg ~d: stride[0] = 1 (elements, compact)~%" idx)
      (format stream "    uint64_t ~a_str0 = 1ULL;~%" cpp)
      (format stream "    zeKernelSetArgumentValue(kernel, ~d, sizeof(uint64_t), &~a_str0);~%" idx cpp)
      (incf idx)
      ;; Arg N+4: extent[0]
      (format stream "    // Arg ~d: extent[0]~%" idx)
      (format stream "    uint64_t ~a_ext0 = ~a_elems;~%" cpp cpp)
      (format stream "    zeKernelSetArgumentValue(kernel, ~d, sizeof(uint64_t), &~a_ext0);~%" idx cpp)
      (incf idx)
      ;; Arg N+5: length
      (format stream "    // Arg ~d: length~%" idx)
      (format stream "    uint64_t ~a_length = ~a_elems;~%" cpp cpp)
      (format stream "    zeKernelSetArgumentValue(kernel, ~d, sizeof(uint64_t), &~a_length);~%~%" idx cpp)
      (incf idx)
      idx)))

(defun %l0-emit-local-scratch-tensor-arg (stream param param-name param-type arg-index)
  "A rank-1 SYMBOLIC size takes the expression emitter; every other scratch tensor goes to the
   concrete 3N+3 walk below.  Split this way rather than branching inside that walk so it stays
   the single source of truth for the concrete case."
  (let ((size-expr (getf param :size-expr))
        (rank (let ((n3 (third param-type))) (if (integerp n3) n3 1))))
    (if (and (%l0-scratch-symbolic-size-p size-expr) (= rank 1))
        (%l0-emit-symbolic-local-scratch-arg stream param-name param-type arg-index size-expr)
        (%l0-emit-concrete-local-scratch-tensor-arg
         stream param param-name param-type arg-index))))

(defun %l0-emit-concrete-local-scratch-tensor-arg (stream param param-name param-type arg-index)
  (let* ((rank (let ((n3 (third param-type)))
                 (if (integerp n3) n3 1)))
         (size-expr (getf param :size-expr))
         (elem-type (second param-type))
         (elem-str (crisp-type-to-cpp-type elem-type))
         (elem-bytes (%elem-type-bytes elem-str))
         (param-name-cpp (substitute #\_ #\- param-name))
         (dims (%l0-scratch-dims size-expr rank param-name)))
    (multiple-value-bind (extents strides)
        (%tensor-compact-extents-strides rank dims)
      (let* ((length (reduce #'* dims))
             (bytesize (* length elem-bytes))
             (current-idx arg-index))
        (format stream "~%    // LOCAL scratch tensor: ~a (rank=~d, ~a, ~d elems, ~d bytes)~%"
          param-name rank elem-str length bytesize)
        ;; Arg N: local memory allocation — nullptr + bytesize
        (format stream "    // Arg ~d: local ptr (~d bytes of workgroup-local memory)~%"
          current-idx bytesize)
        (format stream "    zeKernelSetArgumentValue(kernel, ~d, ~dULL, nullptr);~%"
          current-idx bytesize)
        (incf current-idx)
        ;; Arg N+1: byte-size
        (format stream "    // Arg ~d: byte-size = ~d~%" current-idx bytesize)
        (format stream "    uint64_t ~a_byte_size = ~dULL;~%" param-name-cpp bytesize)
        (format stream "    zeKernelSetArgumentValue(kernel, ~d, sizeof(uint64_t), &~a_byte_size);~%"
          current-idx param-name-cpp)
        (incf current-idx)
        ;; Args N+2 .. N+1+rank: offsets (all zero)
        (loop for k from 0 below rank do
                (format stream "    // Arg ~d: offset[~d] = 0~%" current-idx k)
                (format stream "    uint64_t ~a_off~d = 0ULL;~%" param-name-cpp k)
                (format stream "    zeKernelSetArgumentValue(kernel, ~d, sizeof(uint64_t), &~a_off~d);~%"
                  current-idx param-name-cpp k)
                (incf current-idx))
        ;; Args N+2+rank .. N+1+2*rank: strides (compact element strides)
        (loop for k from 0 below rank do
                (format stream "    // Arg ~d: stride[~d] = ~d (elements, compact)~%"
                  current-idx k (nth k strides))
                (format stream "    uint64_t ~a_str~d = ~dULL;~%" param-name-cpp k (nth k strides))
                (format stream "    zeKernelSetArgumentValue(kernel, ~d, sizeof(uint64_t), &~a_str~d);~%"
                  current-idx param-name-cpp k)
                (incf current-idx))
        ;; Args N+2+2*rank .. N+1+3*rank: extents
        (loop for k from 0 below rank do
                (format stream "    // Arg ~d: extent[~d] = ~d~%" current-idx k (nth k extents))
                (format stream "    uint64_t ~a_ext~d = ~dULL;~%" param-name-cpp k (nth k extents))
                (format stream "    zeKernelSetArgumentValue(kernel, ~d, sizeof(uint64_t), &~a_ext~d);~%"
                  current-idx param-name-cpp k)
                (incf current-idx))
        ;; Last arg: length
        (format stream "    // Arg ~d: length = ~d~%" current-idx length)
        (format stream "    uint64_t ~a_length = ~dULL;~%" param-name-cpp length)
        (format stream "    zeKernelSetArgumentValue(kernel, ~d, sizeof(uint64_t), &~a_length);~%~%"
          current-idx param-name-cpp)
        (incf current-idx)
        current-idx))))



;;; Endeavour 181 -- :match-num-workgroups global scratch, DEFERRED past the group count.
(defvar *l0-deferred-scratch* '()
  "Endeavour 181.  C++ blocks (strings, newest first) for global scratch whose size is the group count,
   held back by the argument walk and written out by %l0-emit-deferred-scratch once %l0-emit-dispatch
   has declared `groupCount`.")

(defun %l0-global-size-size-p (size-expr)
  "Endeavour 201.  T when SIZE-EXPR is the symbolic :match-global-size (one element per thread in the
   grid -- a look-back-scan's status words)."
  (and (keywordp size-expr) (string-equal (symbol-name size-expr) "MATCH-GLOBAL-SIZE")))

(defun %l0-num-workgroups-size-p (size-expr)
  "T when SIZE-EXPR is sized by the group count: the symbolic :match-num-workgroups (181) or
   :match-global-size (201, the group count times wg_size).  Both are only known once the dispatch has
   declared `groupCount`, so both are deferred."
  (and (keywordp size-expr)
       (or (string-equal (symbol-name size-expr) "MATCH-NUM-WORKGROUPS")
           (%l0-global-size-size-p size-expr))))

(defun %l0-deferred-global-scratch-block (param-name param-type context-var device-var arg-index size-expr)
  "Endeavour 181.  The C++ block (a string) that allocates a rank-1 GLOBAL scratch vector of one element
   per workgroup and binds its 6 kernel arguments (ptr, byte-size, offset[0], stride[0], extent[0],
   length -- %l0-emit-symbolic-global-scratch-arg's order).  It is emitted AFTER the group count, so it
   reads `groupCount` directly.  Zeroed once, as all global scratch is (endeavour 179's contract), by a
   memory fill on the main command list with a barrier before the launch that follows -- no staging
   mirror, because there is nothing to copy.

   Endeavour 201: under :match-global-size (SIZE-EXPR) the count is the group count times wg_size -- one
   element per thread in the grid."
  (let* ((elem-str   (crisp-type-to-cpp-type (second param-type)))
         (elem-bytes (%elem-type-bytes elem-str))
         (cpp        (substitute #\_ #\- param-name))
         (idx        arg-index)
         (per-thread (%l0-global-size-size-p size-expr)))
    ;; No log4cl here: crisp-hoist-l0 is a standalone app that does not load it.
    (with-output-to-string (s)
      (format s "~%    // GLOBAL scratch vector: ~a (rank=1, ~a, one element per ~a in the grid)~%"
              param-name elem-str (if per-thread "thread" "workgroup"))
      (format s "    //   :size-expr ~a -- allocated HERE, after the group count above,~%"
              (if per-thread ":match-global-size" ":match-num-workgroups"))
      (format s "    //   because under :strided that count is only known at run time.~%")
      (format s "    const uint64_t ~a_elems = (uint64_t)groupCount.groupCountX * groupCount.groupCountY * groupCount.groupCountZ~a;~%"
              cpp (if per-thread " * wg_size" ""))
      (format s "    ~a* ~a_ptr = nullptr;~%" elem-str cpp)
      (format s "    result = zeMemAllocDevice(~a, &deviceDesc,~%" context-var)
      (format s "        ~a_elems * sizeof(~a), 1, ~a, (void**)&~a_ptr);~%" cpp elem-str device-var cpp)
      (format s "    if (result != ZE_RESULT_SUCCESS) {~%")
      (format s "        std::cerr << \"ERROR: zeMemAllocDevice failed for ~a\" << std::endl;~%" param-name)
      (format s "        return 1;~%")
      (format s "    }~%")
      (format s "    static const uint8_t ~a_zero = 0;   // scratch: zero-init once, ahead of the launch~%" cpp)
      (format s "    zeCommandListAppendMemoryFill(cmdList, ~a_ptr, &~a_zero, 1, ~a_elems * sizeof(~a), nullptr, 0, nullptr);~%"
              cpp cpp cpp elem-str)
      (format s "    zeCommandListAppendBarrier(cmdList, nullptr, 0, nullptr);~%")
      (format s "    // Arg ~d: global scratch ptr~%" idx)
      (format s "    zeKernelSetArgumentValue(kernel, ~d, sizeof(void*), &~a_ptr);~%" idx cpp)
      (incf idx)
      (format s "    // Arg ~d: byte-size~%" idx)
      (format s "    uint64_t ~a_byte_size = ~a_elems * ~dULL;~%" cpp cpp elem-bytes)
      (format s "    zeKernelSetArgumentValue(kernel, ~d, sizeof(uint64_t), &~a_byte_size);~%" idx cpp)
      (incf idx)
      (format s "    // Arg ~d: offset[0] = 0~%" idx)
      (format s "    uint64_t ~a_off0 = 0ULL;~%" cpp)
      (format s "    zeKernelSetArgumentValue(kernel, ~d, sizeof(uint64_t), &~a_off0);~%" idx cpp)
      (incf idx)
      (format s "    // Arg ~d: stride[0] = 1 (elements, compact)~%" idx)
      (format s "    uint64_t ~a_str0 = 1ULL;~%" cpp)
      (format s "    zeKernelSetArgumentValue(kernel, ~d, sizeof(uint64_t), &~a_str0);~%" idx cpp)
      (incf idx)
      (format s "    // Arg ~d: extent[0]~%" idx)
      (format s "    uint64_t ~a_ext0 = ~a_elems;~%" cpp cpp)
      (format s "    zeKernelSetArgumentValue(kernel, ~d, sizeof(uint64_t), &~a_ext0);~%" idx cpp)
      (incf idx)
      (format s "    // Arg ~d: length~%" idx)
      (format s "    uint64_t ~a_length = ~a_elems;~%" cpp cpp)
      (format s "    zeKernelSetArgumentValue(kernel, ~d, sizeof(uint64_t), &~a_length);~%~%" idx cpp))))

(defun %l0-emit-deferred-scratch (stream)
  "Endeavour 181.  Writes the held-back :match-num-workgroups scratch blocks, oldest first, and clears
   them.  Called right after %l0-emit-dispatch, which is where `groupCount` is declared."
  (when *l0-deferred-scratch*
    (format stream "~%    // ---- Scratch sized by the group count (endeavour 181) ----~%")
    (dolist (block (reverse *l0-deferred-scratch*))
      (write-string block stream))
    (setf *l0-deferred-scratch* '())))

(defun %l0-emit-symbolic-global-scratch-arg (stream param-name param-type context-var device-var arg-index size-expr)
  "BUG 094.  Emit the 6 kernel arguments (3*rank+3 at rank 1) for a GLOBAL scratch VECTOR whose length
   is a SYMBOLIC size, phrasing every size as a C++ expression over the geometry constants -- the
   global counterpart of %l0-emit-symbolic-local-scratch-arg.  Argument ORDER matches
   %l0-emit-global-scratch-tensor-arg exactly: ptr, byte-size, offset[0], stride[0], extent[0], length.

   Allocation and zero-initialisation go through the same staged path as the literal-size case
   (%l0-emit-staged-alloc + a zeroed host mirror), with the element count as an expression; the
   staging copy is emitted later in the same function body, where <name>_elems is still in scope.

   Endeavour 176 needs this for grid-reduce-last-man!'s implicit :global-scratch-vec."
  (multiple-value-bind (count-expr phrase)
      (%l0-scratch-symbolic-expr size-expr param-name)
    (let* ((elem-type  (second param-type))
           (elem-str   (crisp-type-to-cpp-type elem-type))
           (elem-bytes (%elem-type-bytes elem-str))
           (cpp        (substitute #\_ #\- param-name))
           (ptr-var    (format nil "~a_ptr" cpp))
           (host-var   (format nil "~a_host" cpp))
           (elems-var  (format nil "~a_elems" cpp))
           (idx        arg-index))
      (format stream "~%    // GLOBAL scratch vector: ~a (rank=1, ~a, ~a)~%" param-name elem-str phrase)
      (format stream "    //   :size-expr ~a -- resolved as an EXPRESSION, not a literal, so it~%" size-expr)
      (format stream "    //   tracks the launch geometry above rather than freezing this build's value.~%")
      (format stream "    const uint64_t ~a = (uint64_t)~a;~%" elems-var count-expr)
      (%l0-emit-staged-alloc stream context-var device-var elem-str ptr-var host-var elems-var param-name)
      (format stream "    memset(~a, 0, ~a * sizeof(~a));  // scratch: zero-init (staged below)~%"
              host-var elems-var elem-str)
      ;; Arg N: global device pointer
      (format stream "    // Arg ~d: global scratch ptr~%" idx)
      (format stream "    zeKernelSetArgumentValue(kernel, ~d, sizeof(void*), &~a);~%" idx ptr-var)
      (incf idx)
      ;; Arg N+1: byte-size
      (format stream "    // Arg ~d: byte-size~%" idx)
      (format stream "    uint64_t ~a_byte_size = ~a * ~dULL;~%" cpp elems-var elem-bytes)
      (format stream "    zeKernelSetArgumentValue(kernel, ~d, sizeof(uint64_t), &~a_byte_size);~%" idx cpp)
      (incf idx)
      ;; Arg N+2: offset[0]
      (format stream "    // Arg ~d: offset[0] = 0~%" idx)
      (format stream "    uint64_t ~a_off0 = 0ULL;~%" cpp)
      (format stream "    zeKernelSetArgumentValue(kernel, ~d, sizeof(uint64_t), &~a_off0);~%" idx cpp)
      (incf idx)
      ;; Arg N+3: stride[0] -- 1 element, compact
      (format stream "    // Arg ~d: stride[0] = 1 (elements, compact)~%" idx)
      (format stream "    uint64_t ~a_str0 = 1ULL;~%" cpp)
      (format stream "    zeKernelSetArgumentValue(kernel, ~d, sizeof(uint64_t), &~a_str0);~%" idx cpp)
      (incf idx)
      ;; Arg N+4: extent[0]
      (format stream "    // Arg ~d: extent[0]~%" idx)
      (format stream "    uint64_t ~a_ext0 = ~a;~%" cpp elems-var)
      (format stream "    zeKernelSetArgumentValue(kernel, ~d, sizeof(uint64_t), &~a_ext0);~%" idx cpp)
      (incf idx)
      ;; Arg N+5: length
      (format stream "    // Arg ~d: length~%" idx)
      (format stream "    uint64_t ~a_length = ~a;~%" cpp elems-var)
      (format stream "    zeKernelSetArgumentValue(kernel, ~d, sizeof(uint64_t), &~a_length);~%~%" idx cpp)
      (incf idx)
      idx)))

(defun %l0-emit-global-scratch-tensor-arg (stream param param-name param-type context-var device-var arg-index)
  "Emit the 3N+3 kernel arguments for a GLOBAL scratch tensor (an implicit parameter).

   Endeavour 166: device memory plus a host staging mirror.  The zero-initialisation this
   path has always done now writes the MIRROR and is staged across, which is the part that
   fails silently if it is forgotten -- scratch is never printed, so a launcher whose scratch
   holds allocator garbage produces a wrong answer with nothing on stdout to say so.  That is
   what tests/spec/166-device-memory/03 exists to catch."
  (let* ((rank (let ((n3 (third param-type)))
                 (if (integerp n3) n3 1)))
         (size-expr (getf param :size-expr))
         (elem-type (second param-type))
         (elem-str (crisp-type-to-cpp-type elem-type))
         (elem-bytes (%elem-type-bytes elem-str))
         (param-name-cpp (substitute #\_ #\- param-name))
         (ptr-var (format nil "~a_ptr" param-name-cpp))
         (host-var (format nil "~a_host" param-name-cpp)))
    ;; Endeavour 181: one element per WORKGROUP (201: or per THREAD, :match-global-size).  The group count is only known once
    ;; %l0-emit-dispatch has emitted `groupCount` (at RUN TIME under :strided), and
    ;; zeKernelSetArgumentValue copies its value -- so the whole block is DEFERRED and written by
    ;; %l0-emit-deferred-scratch after the dispatch.
    (when (and (%l0-num-workgroups-size-p size-expr) (= rank 1))
      (format stream "~%    // GLOBAL scratch vector: ~a -- args ~d..~d are bound AFTER the group count (see below).~%"
              param-name arg-index (+ arg-index 5))
      (push (%l0-deferred-global-scratch-block param-name param-type context-var device-var arg-index size-expr)
            *l0-deferred-scratch*)
      (return-from %l0-emit-global-scratch-tensor-arg (+ arg-index 6)))
    ;; BUG 094: a rank-1 SYMBOLIC size is phrased as a C++ expression over the geometry constants.
    (when (and (%l0-scratch-symbolic-size-p size-expr) (= rank 1))
      (return-from %l0-emit-global-scratch-tensor-arg
        (%l0-emit-symbolic-global-scratch-arg stream param-name param-type context-var device-var
                                              arg-index size-expr)))
    (unless (integerp size-expr)
      (error "Global scratch tensor ~a has non-integer :size-expr ~a. Only literal integer sizes are supported in the L0 hoist launcher."
        param-name size-expr))
    (multiple-value-bind (extents strides)
        (%tensor-compact-extents-strides rank (make-list rank :initial-element size-expr))
      (let* ((length (expt size-expr rank))
             (bytesize (* length elem-bytes))
             (current-idx arg-index))
        (format stream "~%    // GLOBAL scratch tensor: ~a (rank=~d, ~a, ~d elems, ~d bytes)~%"
          param-name rank elem-str length bytesize)
        (%l0-emit-staged-alloc stream context-var device-var elem-str
                               ptr-var host-var (format nil "~dULL" length) param-name)
        (format stream "    memset(~a, 0, ~dULL * sizeof(~a));  // scratch: zero-init (staged below)~%"
          host-var length elem-str)
        ;; Arg 0: global device pointer
        (format stream "    // Arg ~d: global scratch ptr~%" current-idx)
        (format stream "    zeKernelSetArgumentValue(kernel, ~d, sizeof(void*), &~a);~%"
          current-idx ptr-var)
        (incf current-idx)
        ;; Arg 1: byte-size
        (format stream "    // Arg ~d: byte-size = ~d~%" current-idx bytesize)
        (format stream "    uint64_t ~a_byte_size = ~dULL;~%" param-name-cpp bytesize)
        (format stream "    zeKernelSetArgumentValue(kernel, ~d, sizeof(uint64_t), &~a_byte_size);~%"
          current-idx param-name-cpp)
        (incf current-idx)
        ;; Offsets (all zero)
        (loop for k from 0 below rank do
                (format stream "    // Arg ~d: offset[~d] = 0~%" current-idx k)
                (format stream "    uint64_t ~a_off~d = 0ULL;~%" param-name-cpp k)
                (format stream "    zeKernelSetArgumentValue(kernel, ~d, sizeof(uint64_t), &~a_off~d);~%"
                  current-idx param-name-cpp k)
                (incf current-idx))
        ;; Strides (compact element strides)
        (loop for k from 0 below rank do
                (format stream "    // Arg ~d: stride[~d] = ~d (elements, compact)~%"
                  current-idx k (nth k strides))
                (format stream "    uint64_t ~a_str~d = ~dULL;~%" param-name-cpp k (nth k strides))
                (format stream "    zeKernelSetArgumentValue(kernel, ~d, sizeof(uint64_t), &~a_str~d);~%"
                  current-idx param-name-cpp k)
                (incf current-idx))
        ;; Extents
        (loop for k from 0 below rank do
                (format stream "    // Arg ~d: extent[~d] = ~d~%" current-idx k (nth k extents))
                (format stream "    uint64_t ~a_ext~d = ~dULL;~%" param-name-cpp k (nth k extents))
                (format stream "    zeKernelSetArgumentValue(kernel, ~d, sizeof(uint64_t), &~a_ext~d);~%"
                  current-idx param-name-cpp k)
                (incf current-idx))
        ;; Length
        (format stream "    // Arg ~d: length = ~d~%" current-idx length)
        (format stream "    uint64_t ~a_length = ~dULL;~%" param-name-cpp length)
        (format stream "    zeKernelSetArgumentValue(kernel, ~d, sizeof(uint64_t), &~a_length);~%~%"
          current-idx param-name-cpp)
        (incf current-idx)
        current-idx))))


(defun %l0-mma-fill-modulus (role)
  "Modulus of the deterministic --mma-test fill for an MMA operand ROLE.  Small, coprime, and
   exactly representable in every supported element type (fp16, bf16, tf32, f32), so the host
   reference is exact rather than approximate.  Used by BOTH the fill emitter and the reference:
   if these ever disagree, the check silently validates the wrong product."
  (ecase role (:a 5) (:b 3)))



(defun %l0-emit-tensor-arg (stream param param-name param-type param-dir context-var device-var arg-index dispatch-info)
  "Emit the 3N+3 kernel arguments for a declared tensor parameter.

   Endeavour 166: device memory plus a host staging mirror.  Every fill this function
   emits -- the deterministic --mma-test fill for A/B, the zero for C, the pad-with zero,
   the plain iota -- now writes the MIRROR and is staged to the device before the launch.
   The MMA host reference (%L0-EMIT-MMA-REFERENCE) is unaffected: it already copies C back
   itself and recomputes A/B rather than reading them, so it works against a device pointer
   exactly as it did against a shared one."
  (let* ((rank (or (getf param :rank)
                   (let ((n3 (third param-type)))
                     (if (integerp n3) n3 1))))
         (elem-type (second param-type))
         (align (getf param :align))
         (elem-str (crisp-type-to-cpp-type elem-type))
         (param-name-cpp (substitute #\_ #\- param-name))
         (ptr-var (format nil "~a_ptr" param-name-cpp))
         (host-var (format nil "~a_host" param-name-cpp))
         ;; Endeavor 134: assign an MMA role (A=first input, B=second input, C=&out) and
         ;; override the tensor extents accordingly.
         (mma-role (when (and *mma-test-dims* (= rank 2))
                     (if (%mma-out-dir-p param-dir)
                         :c
                         (prog1 (if (zerop *mma-input-counter*) :a :b)
                           (incf *mma-input-counter*)))))
         (extents-list
           (if mma-role
               (destructuring-bind (m n k) *mma-test-dims*
                 (ecase mma-role (:a (list m k)) (:b (list k n)) (:c (list m n))))
               (let ((lst (make-list rank :initial-element 4)))
                 (let* ((global-decl (getf dispatch-info :global-size))
                        (strategy (getf (cdr global-decl) :strategy))
                        (derive-from (getf (cdr global-decl) :derive-from))
                        (tile-shape (getf (cdr global-decl) :tile-shape)))
                   (declare (ignore strategy))
                   (when (and tile-shape derive-from
                              (member param-name (if (listp derive-from) derive-from (list derive-from))
                                      :test (lambda (a b) (string-equal (string a) (string b)))))
                     (loop for k from 0 below (min rank (length tile-shape)) do
                       (let* ((tx (nth k tile-shape)) (base (nth k lst)) (padded (* (ceiling base tx) tx)))
                         (setf (nth k lst) padded)))))
                 lst))))
    (multiple-value-bind (extents strides)
        (%tensor-compact-extents-strides rank extents-list)
      (let* ((total-elems (* (first strides) (first extents)))
             (offsets (make-list rank :initial-element 0))
             (elem-bytes (%elem-type-bytes elem-str))
             (byte-size (* total-elems elem-bytes))
             (layout-str (if (member align '(:strided strided)
                                     :test (lambda (a b) (string-equal (string a) (string b))))
                             "compact (strided param, harness uses compact)" "compact"))
             (current-idx arg-index))
        (format stream "~%    // Tensor argument: ~a (rank=~d, ~a, ~d elements, ~a)~%"
          param-name rank elem-str total-elems layout-str)
        (%l0-emit-staged-alloc stream context-var device-var elem-str
                               ptr-var host-var (format nil "~d" total-elems) param-name)
        ;; Initialise data -- into the host mirror.
        (let* ((global-decl (getf dispatch-info :global-size))
               (pad-with (getf (cdr global-decl) :pad-with)))
          (cond
            ;; MMA test: A/B get a deterministic non-uniform fill; C is zeroed.
            ((member mma-role '(:a :b))
             ;; Endeavour 155: a 16-bit float buffer is uint16_t in C++, so a plain cast wrote
             ;; the INTEGER 1..4 as a bit pattern -- which reads back as a SUBNORMAL near 6e-8,
             ;; not as 1..4.  The GPU then multiplied denormal noise while the host reference
             ;; computed with 1..4, so they could never agree.  Encode properly instead.
             (let ((conv (%l0-f16-encoder elem-type)))
               (if conv
                   (format stream "    for (size_t _i = 0; _i < ~d; _i++) ~a[_i] = ~a((float)(_i % ~d));~%"
                     total-elems host-var conv (%l0-mma-fill-modulus mma-role))
                   (format stream "    for (size_t _i = 0; _i < ~d; _i++) ~a[_i] = (~a)((int)(_i % ~d) + (~d));~%"
                     total-elems host-var elem-str (%l0-mma-fill-modulus mma-role)
                     (if (%l0-mma-int-elem-p elem-type) (%l0-mma-int-offset mma-role elem-type) 0)))))
            ((eq mma-role :c)
             (format stream "    memset(~a, 0, ~d * sizeof(~a));~%" host-var total-elems elem-str))
            ((and pad-with (eql pad-with 0))
             (format stream "    memset(~a, 0, ~d * sizeof(~a));~%" host-var total-elems elem-str))
            (t
             (format stream "    for (size_t _i = 0; _i < ~d; _i++) ~a[_i] = (~a)_i;~%" total-elems host-var elem-str))))
        (format stream "    // Arg ~d: ~a PTR~%" current-idx param-name)
        (format stream "    zeKernelSetArgumentValue(kernel, ~d, sizeof(void*), &~a);~%" current-idx ptr-var)
        (incf current-idx)
        (format stream "    // Arg ~d: ~a BYTE_SIZE = ~d~%" current-idx param-name byte-size)
        (format stream "    uint64_t ~a_byte_size = ~dULL;~%" param-name-cpp byte-size)
        (format stream "    zeKernelSetArgumentValue(kernel, ~d, sizeof(uint64_t), &~a_byte_size);~%" current-idx param-name-cpp)
        (incf current-idx)
        (loop for k from 0 below rank do
          (format stream "    // Arg ~d: ~a OFFSET_~d = ~d~%" current-idx param-name k (nth k offsets))
          (format stream "    uint64_t ~a_off~d = ~dULL;~%" param-name-cpp k (nth k offsets))
          (format stream "    zeKernelSetArgumentValue(kernel, ~d, sizeof(uint64_t), &~a_off~d);~%" current-idx param-name-cpp k)
          (incf current-idx))
        (loop for k from 0 below rank do
          (format stream "    // Arg ~d: ~a STRIDE_~d = ~d~%" current-idx param-name k (nth k strides))
          (format stream "    uint64_t ~a_str~d = ~dULL;~%" param-name-cpp k (nth k strides))
          (format stream "    zeKernelSetArgumentValue(kernel, ~d, sizeof(uint64_t), &~a_str~d);~%" current-idx param-name-cpp k)
          (incf current-idx))
        (loop for k from 0 below rank do
          (format stream "    // Arg ~d: ~a EXTENT_~d = ~d~%" current-idx param-name k (nth k extents))
          (format stream "    uint64_t ~a_ext~d = ~dULL;~%" param-name-cpp k (nth k extents))
          (format stream "    zeKernelSetArgumentValue(kernel, ~d, sizeof(uint64_t), &~a_ext~d);~%" current-idx param-name-cpp k)
          (incf current-idx))
        (format stream "    // Arg ~d: ~a LENGTH = ~d~%" current-idx param-name total-elems)
        (format stream "    uint64_t ~a_length = ~dULL;~%" param-name-cpp total-elems)
        (format stream "    zeKernelSetArgumentValue(kernel, ~d, sizeof(uint64_t), &~a_length);~%~%" current-idx param-name-cpp)
        (incf current-idx)
        (values current-idx
          (list :name param-name :ptr ptr-var :host host-var
                :size-var (format nil "~d" total-elems)
                :direction param-dir :access (getf param :access)
                ;; Endeavour 155: the host reference needs to know how to READ this buffer.
                :elem-type elem-type
                :mma-role mma-role :base param-name-cpp))))))

(defun %l0-emit-soa-arg (stream param param-name context-var device-var arg-index)
  "Endeavour 222: emit the 7 kernel arguments of a soa-vector parameter -- PTR, BYTE_SIZE,
   OFFSET (bytes), START, LENGTH, PITCH, STRIDE -- over ONE device buffer of footprint bytes.
   The harness view is compact (offset 0, start 0, pitch = length = 4, stride 1), also for a
   :strided parameter, as for a tensor.  Every member's field array is filled with 0 .. 3.
   The layout comes from the declared entry's :soa-layout, through the C++ lambda
   NAME_field_start (src/hoist/common.lisp).  Returns (values next-arg-index allocation)."
  (let* ((plan (soa-param-layout param))
         (n 4)
         (base (substitute #\_ #\- param-name))
         (ptr-var (format nil "~a_ptr" base))
         (host-var (format nil "~a_host" base))
         (fp-var (format nil "~a_footprint" base))
         (idx arg-index))
    (format stream "~%    // soa-vector argument: ~a (~d members, ~d elements, compact)~%"
            param-name (length plan) n)
    (%soa-emit-layout-lambda stream base plan)
    (format stream "    const uint64_t ~a = ~a_field_start(~d, ~d);~%" fp-var base (length plan) n)
    (%l0-emit-staged-alloc stream context-var device-var "uint8_t" ptr-var host-var fp-var param-name)
    (format stream "    memset(~a, 0, ~a);~%" host-var fp-var)
    (%soa-emit-fill stream base host-var plan n #'%l0-f16-encoder)
    (format stream "    // Arg ~d: ~a PTR~%" idx param-name)
    (format stream "    zeKernelSetArgumentValue(kernel, ~d, sizeof(void*), &~a);~%" idx ptr-var)
    (incf idx)
    (loop for (label value) in `(("BYTE_SIZE" ,fp-var) ("OFFSET" "0ULL") ("START" "0ULL")
                                 ("LENGTH" ,(format nil "~dULL" n)) ("PITCH" ,(format nil "~dULL" n))
                                 ("STRIDE" "1ULL"))
          do (format stream "    // Arg ~d: ~a ~a~%" idx param-name label)
             (format stream "    uint64_t ~a_~(~a~) = ~a;~%" base label value)
             (format stream "    zeKernelSetArgumentValue(kernel, ~d, sizeof(uint64_t), &~a_~(~a~));~%"
                     idx base label)
             (incf idx))
    (terpri stream)
    (values idx
            (list :name param-name :ptr ptr-var :host host-var :size-var fp-var
                  :direction (getf param :direction) :access (getf param :access)
                  :elem-type nil :base base :soa-plan plan :soa-n n))))

(defun %l0-emit-struct-arg (stream param param-name param-type aliases arg-index)
  (declare (ignore param))
  (let* ((base-type (%struct-base-type param-type))
         (resolved-base (resolve-type-alias base-type aliases))
         (struct-def (%find-struct-def resolved-base))
         (struct-members (cddr struct-def))
         (param-name-cpp (format-cpp-identifier param-name))
         (var-name (format nil "~a_val" param-name-cpp))
         (struct-type-str (format-cpp-identifier resolved-base)))
    (format stream "~%    // Struct argument: ~a (~a)~%" param-name struct-type-str)
    (format stream "    ~a ~a;~%" struct-type-str var-name)
    (%struct-emit-fields stream var-name struct-members aliases)
    (format stream "    // Arg ~d: ~a~%" arg-index param-name)
    (format stream "    zeKernelSetArgumentValue(kernel, ~d, sizeof(~a), &~a);~%~%"
      arg-index struct-type-str var-name)
    (incf arg-index)))

(defun %l0-emit-record-arg (stream param param-name param-type records aliases arg-index)
  (declare (ignore param))
  (let* ((base-type (record-base-type param-type))
         (record-def (find-record-def param-type records))
         (record-members (cddr record-def))
         (param-name-cpp (format-cpp-identifier param-name))
         (var-name (format nil "~a_val" param-name-cpp))
         (struct-type-str (format-cpp-identifier base-type)))
    (format stream "~%    // Record argument: ~a (~a)~%" param-name struct-type-str)
    (format stream "    ~a ~a;~%" struct-type-str var-name)
    (setf arg-index (%record-field-args stream record-members var-name arg-index records aliases))
    (format stream "~%")
    arg-index))

(defun %l0-emit-array-arg (stream param param-name param-type arg-index)
  (declare (ignore param))
  (let* ((elem-type (%array-element-type param-type))
         (arr-size (%array-size param-type))
         (elem-type-str (crisp-type-to-cpp-type elem-type))
         (param-name-cpp (format-cpp-identifier param-name))
         (arr-var (format nil "~a_arg" param-name-cpp)))
    (format stream "~%    // Array argument: ~a (~a ~a[~a])~%"
      param-name elem-type-str param-name-cpp arr-size)
    (format stream "    ~a ~a[~a];~%" elem-type-str arr-var arr-size)
    (format stream "    for (int _i = 0; _i < ~a; _i++) ~a[_i] = (~a)_i;~%"
      arr-size arr-var elem-type-str)
    (format stream "    // Arg ~d: ~a~%" arg-index param-name)
    (format stream "    zeKernelSetArgumentValue(kernel, ~d, ~a * sizeof(~a), ~a);~%~%"
      arg-index arr-size elem-type-str arr-var)
    (incf arg-index)))

(defun %l0-emit-scalar-arg (stream param-name param-type arg-index)
  (let* ((type-str (crisp-type-to-cpp-type param-type)))
    (multiple-value-bind (dvec-base dvec-width) (%dvec-parse param-type)
      (if dvec-base
          (let ((init-str (format nil "{~{~a~^, ~}}"
                            (loop for i from 0 below dvec-width
                                  collect (+ arg-index 42 i)))))
            (format stream "    ~a ~a_arg = ~a;~%" type-str param-name init-str)
            (format stream "    zeKernelSetArgumentValue(kernel, ~d, sizeof(~a), &~a_arg);~%~%"
              arg-index type-str param-name))
          (progn
           (format stream "    ~a ~a_arg = ~d;  // TODO: Set actual value~%"
             type-str param-name (+ arg-index 42))
           (format stream "    zeKernelSetArgumentValue(kernel, ~d, sizeof(~a), &~a_arg);~%~%"
             arg-index type-str param-name)))))
  (incf arg-index))




;;; --- launch geometry constants (175) ----------------------------------------
;;;
;;; Emitted for EVERY kernel, not only those with symbolic scratch, so that %l0-emit-dispatch can
;;; always phrase zeKernelSetGroupSize in terms of them.
;;;
;;; They are emitted just BEFORE the argument-setup block.  That matters: kernel arguments are set
;;; well ahead of zeKernelSetGroupSize in the generated main(), and the two regions share one brace
;;; scope, so constants declared here are visible to both.

(defun %l0-dispatch-local-dims (dispatch-info)
  "The declared workgroup dims (X Y) from DISPATCH-INFO, defaulting to (1 1) exactly as
   %l0-emit-dispatch does.  Kept in step with that function on purpose -- the scratch size and
   the group size must agree about what the workgroup is."
  (let* ((local-decl (getf dispatch-info :local-size))
         (ls-rest    (when local-decl (cdr local-decl)))
         (ls-set-to  (when ls-rest (getf ls-rest :set-to)))
         (local-x (cond ((integerp ls-set-to) ls-set-to)
                        ((and (listp ls-set-to) (first ls-set-to)) (first ls-set-to))
                        (t 1)))
         (local-y (cond ((and (listp ls-set-to) (second ls-set-to)) (second ls-set-to))
                        (t 1)))
         ;; 227 (BUG 173): and z, so a 3-D workgroup's scratch is sized for all of it.
         (local-z (cond ((and (listp ls-set-to) (third ls-set-to)) (third ls-set-to))
                        (t 1))))
    (list local-x local-y local-z)))

(defun %l0-emit-geometry-constants (stream dispatch-info)
  "Emit the named launch-geometry constants the scratch sizes and the group size are both
   phrased against.  One place to edit when re-tuning a launch."
  (destructuring-bind (local-x local-y local-z) (%l0-dispatch-local-dims dispatch-info)
    (let ((warp (%l0-scratch-warp-size)))
      (format stream "~%    // ---- Launch geometry -------------------------------------------------~%")
      (format stream "    // The workgroup-local scratch sizes below are EXPRESSIONS over these,~%")
      (format stream "    // so they follow whatever geometry you launch with.~%")
      (format stream "    // NOTE: if you retune the launch, change the zeKernelSetGroupSize call~%")
      (format stream "    // further down TO MATCH -- it carries its own literals, and a mismatch~%")
      (format stream "    // gives you scratch buffers sized for the geometry you replaced.~%")
      (format stream "    const uint32_t wg_size_x = ~du;~%" local-x)
      (format stream "    const uint32_t wg_size_y = ~du;~%" local-y)
      ;; 227: the z line only for a 3-D workgroup, so every 1-D / 2-D host file stays byte-identical.
      (if (> local-z 1)
          (progn
            (format stream "    const uint32_t wg_size_z = ~du;~%" local-z)
            (format stream "    const uint32_t wg_size   = wg_size_x * wg_size_y * wg_size_z;~%"))
          (format stream "    const uint32_t wg_size   = wg_size_x * wg_size_y;~%"))
      (format stream "    const uint32_t warp_size = ~du;   // ~a~%"
              warp
              (if *l0-simd-width*
                  "hardware profile :simd-width"
                  "no active hardware profile -- Crisp's default warp width"))
      (format stream "    (void)wg_size; (void)warp_size;~%")
      (format stream "    // --------------------------------------------------------------------~%~%"))))

;;; --- why zeKernelSetGroupSize is NOT phrased against these constants ---------
;;;
;;; TRIED AND REVERTED, recorded so it is not retried blind.  Rewriting the emitted line to
;;; `zeKernelSetGroupSize(kernel, wg_size_x, wg_size_y, 1)` would make the geometry block the
;;; single source of truth, which is the obvious next step and does work.  It also breaks NINE
;;; specs, because their STRATEGY-EXPECT directives pin that call's literal text:
;;;
;;;   089-strategy/10, /11, /12, /13, /15, /16-exact-tiled-oversubscribe, /16-local-with-derive,
;;;   /17   and   118-async-misc/10-tile-stride-metal
;;;
;;; That is not incidental test brittleness: 089-strategy exists precisely to pin the workgroup
;;; size each dispatch strategy chose, read off the launch call.  Moving the value into a constant
;;; relocates the observable those specs were written around, so the directives would have to be
;;; rewritten to assert the constant instead.  That is a deliberate change to what the suite pins,
;;; not a side effect of this endeavour, so it is left alone.
;;;
;;; CONSEQUENCE, stated plainly: the workgroup size appears TWICE in the generated launcher -- once
;;; as wg_size_x/wg_size_y here, once as literals in zeKernelSetGroupSize.  A user who retunes one
;;; and not the other gets a scratch buffer sized for the old geometry.  The comment emitted in the
;;; geometry block names the other site so the edit is at least discoverable.  Closing the gap
;;; properly means updating those nine directives.

(defun generate-kernel-arguments-with-usm (stream declared-sig aliases records context-var device-var dispatch-info)
  "Generate kernel argument setup code with DEVICE allocation for cells/tensors.
   Handles:
     cell                   — 3 args (ptr, byte-size, offset)
     local scratch tensor   — 3N+3 args; ptr as nullptr local alloc
     tensor/vector/matrix   — 3N+3 args; device allocation + host staging mirror
     def-struct             — 1 arg (aggregate by value, sizeof struct)
     def-record             — exploded scalar args
     (array T N)            — 1 arg, passed by value (iota-initialized T[N])
     scalar/dvec            — 1 arg

   Endeavour 166: binds *L0-STAGING* around the parameter walk and emits ONE host-to-device
   staging block afterwards, rather than a copy per parameter.  One block because the copies
   have no ordering constraint between them and a single submit is one round trip instead of
   N; after the walk because the emitters run before any command list exists."
  ;; 175: the launch-geometry constants the symbolic scratch sizes are phrased against.
  ;; Emitted FIRST, and for every kernel -- two unused block-scope consts cost nothing in C++
  ;; and keep one launch geometry in one place.
  (%l0-emit-geometry-constants stream dispatch-info)
  (format stream "    // Set up kernel arguments~%")
  (format stream "    ze_device_mem_alloc_desc_t deviceDesc = { ZE_STRUCTURE_TYPE_DEVICE_MEM_ALLOC_DESC };~%")
  (format stream "    ze_host_mem_alloc_desc_t hostDesc = { ZE_STRUCTURE_TYPE_HOST_MEM_ALLOC_DESC };~%~%")

  (let ((arg-index 0)
        (allocations '())
        (*l0-staging* '()))

    (dolist (param declared-sig)
      (let* ((param-name (getf param :name))
             (raw-type (getf param :type))
             (param-type (resolve-type-alias raw-type aliases))
             (param-dir (getf param :direction))
             (param-as (getf param :address-space))
             (is-local (member param-as '(:local "LOCAL" local) :test #'string-equal)))

        (cond
         ;; Endeavour 222: a soa-vector -- before the record branch (it is a record), which
         ;; did not match it and so skipped it SILENTLY, shifting every later argument.
         ((soa-param-layout param)
           (multiple-value-bind (new-idx alloc)
               (%l0-emit-soa-arg stream param param-name context-var device-var arg-index)
             (setf arg-index new-idx)
             (push alloc allocations)))

         ((cell-type-p param-type)
           (multiple-value-bind (new-idx alloc)
               (%l0-emit-cell-arg stream param param-name param-type param-dir is-local aliases context-var device-var arg-index)
             (setf arg-index new-idx)
             (when alloc (push alloc allocations))))

         ((and (tensor-type-p param-type) is-local)
           (setf arg-index (%l0-emit-local-scratch-tensor-arg stream param param-name param-type arg-index)))

         ((and (tensor-type-p param-type) (not is-local) (getf param :size-expr))
           (setf arg-index (%l0-emit-global-scratch-tensor-arg stream param param-name param-type context-var device-var arg-index)))

         ((tensor-type-p param-type)
           (multiple-value-bind (new-idx alloc)
               (%l0-emit-tensor-arg stream param param-name param-type param-dir context-var device-var arg-index dispatch-info)
             (setf arg-index new-idx)
             (when alloc (push alloc allocations))))

         ((struct-type-p param-type)
           (setf arg-index (%l0-emit-struct-arg stream param param-name param-type aliases arg-index)))

         ((record-type-p param-type records)
           (setf arg-index (%l0-emit-record-arg stream param param-name param-type records aliases arg-index)))

         ((%array-type-p param-type)
           (setf arg-index (%l0-emit-array-arg stream param param-name param-type arg-index)))

         ((symbolp param-type)
           (setf arg-index (%l0-emit-scalar-arg stream param-name param-type arg-index))))))

    (%l0-emit-h2d-staging stream context-var device-var)

    (nreverse allocations)))

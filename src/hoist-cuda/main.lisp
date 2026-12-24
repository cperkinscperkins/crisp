(in-package :crisp.hoist.cuda)

;;; -----------------------------------------------------------------------
;;; CUDA Driver API hoist — generates a self-contained C++ launcher for
;;; Crisp-compiled PTX kernels.  Parallel to the L0 hoist
;;; (src/hoist-l0/main.lisp) with CUDA Driver API equivalents.
;;;
;;; Usage:  crisp-hoist-cuda.exe <path-to-metacrisp-file>
;;; Output: {kernel}_CUDA.cu
;;;
;;; Compile the output: nvcc -o runner {kernel}_CUDA.cu -lcuda
;;; (links the CUDA Driver API; -lcuda NOT -lcudart)
;;; -----------------------------------------------------------------------



;;; ===================================================================
;;; Endeavor 134 — MMA on-metal TEST mode (CUDA/PTX twin of the L0 path).
;;;
;;; `crisp-hoist-cuda --mma-test=M,N,K <metacrisp>` regenerates the launcher as a
;;; correctness test for a matmul kernel C[M×N] = A[M×K]·B[K×N]:
;;;   - the declared A/B/C tensor buffers are sized by ROLE (first input = A = M×K,
;;;     second input = B = K×N, &out = C = M×N) instead of the default 4×4;
;;;   - A/B get a deterministic non-uniform fill;
;;;   - after launch, A/B/C are copied back to the host and a STRIDE-AGNOSTIC host
;;;     reference C = A·B is computed and compared, printing MMA_CORRECT / MMA_WRONG.
;;; All other args (implicit SLM/scratch tuples, launch config) are emitted by the stock
;;; generator unchanged — so this works for SLM-staged kernels (the Chapters) too.
;;;
;;; NVIDIA B is :col-major, but the reference is stride-agnostic — it reads whatever
;;; a_str/b_str the hoist emitted (the SAME strides the kernel was compiled against),
;;; so the layout is handled automatically.
;;; ===================================================================




(defvar *mma-swizzle-describes* nil
  "Endeavor 140 (col-major B): tensor names (strings) feeding a :128b + :col-major swizzle descriptor
   (wgmma's B).  Such a matrix must be K-CONTIGUOUS in global memory (the wgmma descriptor reads SMEM
   directly), so the generated harness emits col-major (dim-0 contiguous) strides for it.  Populated by
   emit-kernel-args pre-scanning the sig; consumed by %cuda-emit-tensor-arg.  Gated on swizzle-fed +
   col-major so 137/138's nominal :col-major (mma.sync, row-major SMEM) path is untouched.")

(defun %mma-parse-args (args)
  "Return (values metacrisp-path (M N K)-or-NIL scale), extracting --mma-test=M,N,K and an optional
   --mma-scale=S flag.  --mma-bench and its --grid-tile were RETIRED on 2026-10-16: matmul benchmarks
   are measured by the reviewed fixture (benchmarks/matmul/crisp/bench_harness.cu), never by a
   per-kernel generated harness, so both flags are refused by name rather than mistaken for the path."
  (let ((dims nil) (path nil) (scale 1))
    (dolist (a args)
      (cond
        ((and (>= (length a) 11) (string= (subseq a 0 11) "--mma-test="))
         (setf dims (mapcar #'parse-integer (uiop:split-string (subseq a 11) :separator ","))))
        ((and (>= (length a) 12) (string= (subseq a 0 12) "--mma-scale="))
         (setf scale (parse-integer (subseq a 12))))
        ((or (and (>= (length a) 11) (string= (subseq a 0 11) "--mma-bench"))
             (and (>= (length a) 11) (string= (subseq a 0 11) "--grid-tile")))
         (error "~a was retired on 2026-10-16; benchmark through the reviewed fixture (benchmarks/matmul/crisp/bench_harness.cu, driven by scripts/crisp_bench/matmul.py)"
                (subseq a 0 11)))
        (t (unless path (setf path a)))))
    (values path dims scale)))



(defun main ()
  "Entry point for crisp-hoist-cuda.exe.  Endeavor 134: accepts --mma-test=M,N,K."
  (handler-case
      (let ((args (uiop:command-line-arguments)))
        (format t "Crisp Hoist CUDA - CUDA Driver API C++ Launcher Generator~%")
        (format t "Version: 0.1.0~%~%")
        (unless args
          (format t "Usage: crisp-hoist-cuda [--mma-test=M,N,K] <path-to-metacrisp-file>~%")
          (uiop:quit 1))
        (multiple-value-bind (metacrisp-path dims scale) (%mma-parse-args (%hk-extract-args args))
          (setf *mma-test-dims* dims)
          (setf *mma-scale* scale)
          (setf *mma-input-counter* 0)     ; reset role assignment for this run
          (unless (and metacrisp-path (probe-file metacrisp-path))
            (format t "Error: File not found: ~a~%" metacrisp-path)
            (uiop:quit 1))
          (when dims (format t "MMA test mode: M=~d N=~d K=~d~%" (first dims) (second dims) (third dims)))
          (format t "Processing: ~a~%" metacrisp-path)
          (generate-cuda-launcher metacrisp-path)
          (format t "Done!~%")
          (uiop:quit 0)))
    (error (e)
      (format t "Error: ~a~%" e)
      (uiop:quit 1))))

;;; -----------------------------------------------------------------------
;;; Struct support (mirrors L0 hoist)
;;; -----------------------------------------------------------------------









;;; -----------------------------------------------------------------------
;;; Record type helpers (mirrors L0 hoist)
;;; -----------------------------------------------------------------------





;;; -----------------------------------------------------------------------
;;; Tensor helpers (mirrors L0 hoist)
;;; -----------------------------------------------------------------------




;;; -----------------------------------------------------------------------
;;; Device vector ostream operators for CUDA
;;;
;;; CUDA's <cuda.h> already defines ushort2, float4, etc. via vector_types.h.
;;; We must NOT re-declare the struct — only add the operator<< for output.
;;; -----------------------------------------------------------------------

(defun emit-cuda-dvec-ostream-operators (stream dvec-types)
  "Emit operator<< free functions for device vector types.
   Unlike the L0 hoist, does NOT emit struct definitions since CUDA already
   provides them via <cuda.h>."
  (when dvec-types
    (format stream "// Device vector output operators (types provided by <cuda.h>)~%")
    (dolist (type-sym dvec-types)
      (multiple-value-bind (base width) (%dvec-parse type-sym)
        (when base
          (let* ((type-str (string-downcase (symbol-name type-sym)))
                 (member-names (subseq (list "x" "y" "z" "w") 0 width)))
            (format stream "std::ostream& operator<<(std::ostream& os, const ~a& v) {~%" type-str)
            (let ((firstp t))
              (dolist (m member-names)
                (if firstp
                    (format stream "    os << v.~a" m)
                    (format stream " << \" \" << v.~a" m))
                (setf firstp nil)))
            (format stream ";~%")
            (format stream "    return os;~%")
            (format stream "}~%~%")))))))


;;; -----------------------------------------------------------------------
;;; Top-level launcher generator
;;; -----------------------------------------------------------------------



;;; Endeavor 152 rung 04 (fix) — `%%` is a printf escape, not a CL format escape
;;;
;;; CL's FORMAT only treats `~` specially; `%` passes through verbatim.  Writing
;;; `%%` (C printf habit) therefore emitted a LITERAL `%%` into the generated C++.
;;; In the comment that is merely wrong-looking; in the :exact branch it produced
;;; `(gridX %% _ccx)`, which does not compile.
;;;
;;; It hid because no spec in this endeavor declares :strategy :exact WITH a cluster,
;;; so the broken branch is never generated -- and the :strided branch, which is the
;;; one every spec exercises, has no modulus in it at all.
;;; =====================================================================
(defun %cuda-cluster-grid-fixup-string (dispatch-info)
  "The C++ that reconciles the computed grid with the cluster shape, or \"\" when the
   kernel has no cluster.

   :strided pads the grid up (the tile-stride loop covers every tile, so surplus
   blocks simply find nothing to claim); :exact refuses, because it has no stride loop
   and so can neither pad (blocks with no tile) nor truncate (skipped tiles).

   The driver rejects a non-divisible grid per axis with CUDA_ERROR_INVALID_CLUSTER_SIZE
   -- measured on H100 PCIe / CUDA 12.4, see 00-verification-findings.md -- so doing
   nothing is not an option."
  (let* ((dims (and dispatch-info (getf dispatch-info :effective-cluster-size)))
         (cx (or (first dims) 1))
         (cy (or (second dims) 1))
         (cz (or (third dims) 1)))
    (if (or (null dims) (<= (* cx cy cz) 1))
        ""
        (let* ((gs (and dispatch-info (getf dispatch-info :global-size)))
               (strategy (and (consp gs) (getf (cdr gs) :strategy)))
               (exact-p (and strategy (symbolp strategy)
                             (string-equal (symbol-name strategy) "EXACT")))
               ;; BUG 049: a kernel that USES its cluster's reach cannot tolerate padding.
               ;; Padded blocks are still cluster members -- a multicast addresses them and a
               ;; cluster barrier waits on them -- but they claim no tile and exit, so the
               ;; survivors wait on peers that are gone.  Treat it exactly like :exact: refuse,
               ;; with a message that names the real constraint.
               (reach-p (and dispatch-info (getf dispatch-info :cluster-reach)))
               (s (make-string-output-stream)))
          (format s "~%    // --- Endeavor 152: cluster grid reconciliation ---~%")
          (format s "    // The driver requires gridDim % clusterDim == 0 on EVERY axis and~%")
          (format s "    // rejects a non-divisible grid with CUDA_ERROR_INVALID_CLUSTER_SIZE.~%")
          (format s "    { const unsigned int _ccx = ~d, _ccy = ~d, _ccz = ~d;~%" cx cy cz)
          (if (or exact-p reach-p)
              (progn
                (format s "      // :strategy :exact has no stride loop -- padding would launch blocks~%")
                (format s "      // with no tile, and truncating would silently skip tiles.~%")
                (format s "      if ((gridX % _ccx) || (gridY % _ccy) || (gridZ % _ccz)) {~%")
                (format s "        std::cerr << \"error: grid (\" << gridX << \",\" << gridY << \",\" << gridZ~%")
                (format s "                  << \") is not divisible by cluster (~d,~d,~d).\"~%" cx cy cz)
                (format s "                  << \"  ~a\"~%"
                        (if reach-p
                            "this kernel MULTICASTS or uses a :mode :cluster barrier, so padded blocks would be cluster members that exit before their peers' multicast lands or their barrier completes -- padding cannot be made safe here"
                            ":strategy :exact cannot pad (blocks with no tile) or truncate"))
                (format s "                  << \" (skipped tiles).  Use :strategy :strided, or a :tile-shape that\"~%")
                (format s "                  << \" divides the problem evenly by the cluster shape.\" << std::endl;~%")
                (format s "        return;~%")
                (format s "      }~%"))
              (progn
                (format s "      // :strategy :strided has a tile-stride loop, so padding UP is safe:~%")
                (format s "      // the surplus blocks find no tiles left to claim and exit.~%")
                (format s "      unsigned int _px = ((gridX + _ccx - 1) / _ccx) * _ccx;~%")
                (format s "      unsigned int _py = ((gridY + _ccy - 1) / _ccy) * _ccy;~%")
                (format s "      unsigned int _pz = ((gridZ + _ccz - 1) / _ccz) * _ccz;~%")
                (format s "      if (_px != gridX || _py != gridY || _pz != gridZ) {~%")
                (format s "        std::cerr << \"note: grid padded (\" << gridX << \",\" << gridY << \",\" << gridZ~%")
                (format s "                  << \") -> (\" << _px << \",\" << _py << \",\" << _pz~%")
                (format s "                  << \") for cluster (~d,~d,~d)\" << std::endl;~%" cx cy cz)
                (format s "      }~%")
                (format s "      gridX = _px; gridY = _py; gridZ = _pz;~%")))
          (format s "    }~%")
          (get-output-stream-string s)))))

(defun generate-cuda-launcher (metacrisp-path)
  "Generate CUDA Driver API C++ launcher code from metacrisp file.
   Endeavor 152: also threads :effective-cluster-size (what codegen actually built,
   NOT what the source declared) into dispatch-info, so the launch can enforce the
   driver's grid-divisibility requirement."
  (let* ((data     (parse-metacrisp-file metacrisp-path))
         (kernels  (metacrisp-kernels data))
         (aliases  (metacrisp-aliases data))
         ;; Endeavor 130 Phase 5: an active hardware profile's :compute-units
         ;; OVERRIDES the runtime device query for grid sizing (so a deliberately
         ;; shrunken profile actually takes effect host-side).
         (hw-profile (metacrisp-hardware-profile data))
         (hw-compute-units (getf hw-profile :compute-units))
         (base-name (pathname-name metacrisp-path))
         ;; Endeavour 193: the die and log site tables, for the reports after the launch.
         (*193-die-sites* (%193-read-metacrisp-section metacrisp-path :die-sites))
         (*193-log-sites* (%193-read-metacrisp-section metacrisp-path :log-sites)))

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
        (let* ((kernel-name    (getf kernel :name))
               (declared-sig  (getf kernel :declared-signature))
               (implicit-sig  (getf kernel :implicit-params))
               (dispatch-info (let ((gs (getf kernel :global-size))
                                    (ls (getf kernel :local-size))
                                    (ng (getf kernel :num-groups))
                                    (cd (getf kernel :effective-cluster-size))
                                    ;; BUG 049: does this kernel USE its cluster's reach?  If so
                                    ;; the grid must not be padded -- padded blocks are cluster
                                    ;; members that a multicast addresses and a cluster barrier
                                    ;; waits on, and they exit immediately.
                                    (cr (getf kernel :cluster-reach)))
                                 (when (or gs ls ng cd)
                                   (append (when gs (list :global-size gs))
                                           (when ls (list :local-size  ls))
                                           (when ng (list :num-groups  ng))
                                           (when cr (list :cluster-reach cr))
                                           (when cd (list :effective-cluster-size cd))))))
               (comparable-range-start
                 (lambda (param)
                   (let ((r (getf param :range)))
                     (if (listp r) (first r) -1))))
               (full-sig      (sort (append declared-sig implicit-sig) #'<
                                    :key comparable-range-start))
               (output-targets (getf kernel :output-targets)))

          (let* ((ptx-path-entry (assoc :ptx output-targets))
                 (ptx-path  (when ptx-path-entry (second ptx-path-entry)))
                 (suffix    (format nil "_~a" kernel-name))
                 (name-part (if (uiop:string-suffix-p base-name suffix)
                                base-name
                                (format nil "~a~a" base-name suffix)))
                 (output-name (format nil "~a_CUDA.cu" name-part))
                 (output-path (make-pathname :name (pathname-name output-name)
                                             :type "cu"
                                             :defaults metacrisp-path)))

            (if (null ptx-path)
                (format t "WARNING: No PTX target found for kernel ~a. Skipping host generation.~%"
                        kernel-name)
                (progn
                 (format t "  Generating: ~a~%" output-name)
                 (let* ((dvec-types (%collect-dvec-types declared-sig aliases))
                        (*hoist-current-kernel-name* kernel-name)
                        (*hoist-current-signature* (list declared-sig full-sig aliases (metacrisp-records data)))
                        (*hoist-current-dispatch-info* dispatch-info)
                        (text (with-output-to-string (stream)
                                (emit-preamble stream metacrisp-path kernel-name output-name)
                                (emit-includes stream)
                                (emit-typedefs stream aliases)
                                (emit-cuda-dvec-ostream-operators stream dvec-types)
                                ;; 225 (BUG 192): the 16-bit helpers (shared with L0) come BEFORE
                                ;; the structs, whose fill constructors and operator<< call them
                                (%hoist-emit-16bit-helpers stream)
                                (emit-structs stream (append (metacrisp-records data) (metacrisp-structs data)))
                                (emit-helpers stream)
                                (emit-main stream kernel-name ptx-path full-sig aliases
                                           (metacrisp-records data) dispatch-info
                                           hw-compute-units))))
                   ;; Endeavour 190: in source mode every argument goes to the API's slot, and the
                   ;; launch is checked against the API's launch object (%cuda-hk-rewrite)
                   (with-open-file (stream output-path :direction :output :if-exists :supersede)
                     (write-string (if *hoist-kernel-source-mode*
                                       (%cuda-hk-rewrite text dispatch-info)
                                       text)
                                   stream)))
                 (format t "  Done: ~a~%" (namestring output-path))))))))))


;;; -----------------------------------------------------------------------
;;; Code emission — preamble, includes, typedefs, structs, helpers
;;; -----------------------------------------------------------------------

(defun emit-preamble (stream metacrisp-path kernel-name output-name)
  "Generate C++ file preamble comment."
  (format stream "/*~%")
  (format stream " * Generated by crisp-hoist-cuda~%")
  (format stream " * Source: ~a~%" (namestring metacrisp-path))
  (format stream " * Kernel: ~a~%" kernel-name)
  (format stream " *~%")
  (format stream " * Compilation:~%")
  (format stream " *   nvcc -o launcher ~a -lcuda~%" output-name)
  (format stream " *~%")
  (format stream " * CUDA Driver API — links -lcuda (NOT -lcudart).~%")
  (format stream " */~%~%"))

(defun emit-includes (stream)
  "Generate C++ includes for CUDA Driver API."
  (format stream "#include <cuda.h>~%")
  (format stream "#include <iostream>~%")
  (format stream "#include <fstream>~%")
  (format stream "#include <vector>~%")
  (format stream "#include <cstring>~%")
  (format stream "#include <cstdint>~%~%")
  ;; Endeavour 190: --hoist-kernel=source (src/hoist/source-mode.lisp)
  (when *hoist-kernel-source-mode*
    (%hk-emit-embedded-sources stream)))

(defun emit-typedefs (stream aliases)
  "Generate C++ typedef declarations from type aliases."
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

(defun emit-structs-base (stream structs)
  "Generate C++ struct definitions from metadata (mirrors L0 hoist).

   Endeavour 208: emit-structs (below) wraps this; it skips records with tensor members."
  (when structs
    (format stream "// Struct Definitions~%")
    (dolist (struct-def structs)
      (let* ((struct-name     (second struct-def))
             (struct-name-str (substitute #\_ #\- (string-downcase (symbol-name struct-name))))
             (members         (cddr struct-def)))

        (unless (or (search "TENSOR_" (symbol-name struct-name) :test #'char-equal)
                    (search "STORAGE_" (symbol-name struct-name) :test #'char-equal))

          (format stream "struct ~a {~%" struct-name-str)
          (dolist (member members)
            (let* ((member-name     (first member))
                   (member-type     (second member))
                   (member-name-str (substitute #\_ #\- (string-downcase (symbol-name member-name)))))
              (if (%array-type-p member-type)
                  (let* ((elem-type (%array-element-type member-type))
                         (arr-size  (%array-size member-type))
                         (elem-str  (crisp-type-to-cpp-type elem-type)))
                    (format stream "    ~a ~a[~a];~%" elem-str member-name-str arr-size))
                  (let ((member-type-str
                          (cond
                            ;; 225 (BUG 192): a 16-bit float is uint16_t, not `half`
                            ((symbolp member-type)
                             (%hoist-scalar-member-cpp-type member-type))
                            ;; Endeavour 224: a template struct instance member, e.g. (COMPLEX FLOAT)
                            ((%hoist-instance-struct-name member-type)
                             (crisp-type-to-cpp-type member-type))
                            (t (substitute #\_ #\- (string-downcase (symbol-name (first member-type))))))))
                    (format stream "    ~a ~a;~%" member-type-str member-name-str)))))

          ;; Endeavour 224: T() = default and explicit T(size_t), so (T)_i fills a struct element.
          (%hoist-emit-struct-fill-constructors stream struct-def struct-name-str)

          (format stream "    friend std::ostream& operator<<(std::ostream& os, const ~a& obj) {~%" struct-name-str)
          (let ((first-member t))
            (dolist (member members)
              (let* ((member-name     (first member))
                     (member-type     (second member))
                     (member-name-str (substitute #\_ #\- (string-downcase (symbol-name member-name)))))
                (if (%array-type-p member-type)
                    (let ((arr-size (%array-size member-type)))
                      (unless first-member (format stream "        os << \" \";~%"))
                      (format stream "        for (int _i = 0; _i < ~a; _i++) {~%" arr-size)
                      (format stream "            if (_i > 0) os << \" \";~%")
                      ;; 225 (BUG 192): a 16-bit element prints decoded
                      (format stream "            os << ~a;~%"
                              (%hoist-member-print-expr (%array-element-type member-type)
                                                        (format nil "obj.~a[_i]" member-name-str)))
                      (format stream "        }~%"))
                    (progn
                      (unless first-member (format stream "        os << \" \";~%"))
                      ;; 225 (BUG 192): a 16-bit member prints decoded
                      (format stream "        os << ~a;~%"
                              (%hoist-member-print-expr member-type
                                                        (format nil "obj.~a" member-name-str)))))
                (setf first-member nil))))
          (format stream "        return os;~%")
          (format stream "    }~%")
          (format stream "};~%~%"))))))

(defun emit-structs (stream structs)
  "Endeavour 208 phase 4 wrapper: a record with a TENSOR member (a def-microfloat-block's codes and
   scales, or any record of handles) has no C spelling, and D-206-1 keeps it out of kernel
   signatures, so the host never needs it: it is skipped.  The rest go to the original."
  (emit-structs-base stream
           (remove-if (lambda (s)
                        (some (lambda (m) (and (consp m) (consp (second m)) (symbolp (first (second m)))
                                               (string-equal (symbol-name (first (second m))) "TENSOR")))
                              (cddr s)))
                      structs)))

(defun emit-helpers (stream)
  "Generate C++ helper: read PTX file and CUDA error checking."
  (format stream "#define CUDA_CHECK(call) do { \\~%")
  (format stream "    CUresult _r = (call); \\~%")
  (format stream "    if (_r != CUDA_SUCCESS) { \\~%")
  (format stream "        const char* _e; cuGetErrorString(_r, &_e); \\~%")
  (format stream "        std::cerr << \"CUDA error at \" << __FILE__ << \":\" << __LINE__ \\~%")
  (format stream "                  << \" — \" << _e << std::endl; \\~%")
  (format stream "        return 1; \\~%")
  (format stream "    } \\~%")
  (format stream "} while(0)~%~%")

  (format stream "// Helper: Read PTX text from file~%")
  (format stream "std::string read_ptx_file(const char* filename) {~%")
  (format stream "    std::ifstream file(filename);~%")
  (format stream "    if (!file) {~%")
  (format stream "        throw std::runtime_error(std::string(\"Failed to open PTX file: \") + filename);~%")
  (format stream "    }~%")
  (format stream "    return std::string((std::istreambuf_iterator<char>(file)),~%")
  (format stream "                        std::istreambuf_iterator<char>());~%")
  (format stream "}~%~%"))


;;; -----------------------------------------------------------------------
;;; Main function emission — init, module load, arg setup, launch, readback
;;; -----------------------------------------------------------------------


;;;; ===========================================================================
;;;; Endeavour 175 — SYMBOLIC scratch sizes on the CUDA side.
;;;; ===========================================================================
;;;;
;;;; A scratch tensor may be sized with a KEYWORD rather than an integer --
;;;; (make-scratch-vector float :match-num-warps-per-workgroup).  The compiler passes that through
;;;; into the metacrisp as :size-expr, and the two resolution points below turn it into a number.
;;;;
;;;; WHY CUDA RESOLVES TO AN INTEGER WHILE L0 EMITS A C++ EXPRESSION.  The asymmetry is deliberate
;;;; and was chosen with eyes open.
;;;;
;;;; On L0 each workgroup-local tensor gets its OWN allocation --
;;;; zeKernelSetArgumentValue(kernel, i, bytes, nullptr) -- so one buffer's size is independent of
;;;; every other, and phrasing it as a C++ expression over named geometry constants costs nothing
;;;; and lets the launcher re-size itself when retuned.
;;;;
;;;; CUDA carves ALL local scratch out of ONE dynamic-shared blob: compute-total-shared-bytes sums
;;;; every local param into a single number, that number becomes the sharedMemBytes launch
;;;; argument, and each param is handed a running byte OFFSET into the blob (the BUG 046 fix).
;;;; Making one size an expression makes the blob total an expression, and then this decision in
;;;; %emit-launch-base can no longer be made at generation time:
;;;;
;;;;     (when (and shared-bytes (> shared-bytes 32768))
;;;;       ... cuFuncSetAttribute(..., CU_FUNC_ATTRIBUTE_MAX_DYNAMIC_SHARED_SIZE_BYTES, N))
;;;;
;;;; Whether to request the >48KB opt-in is a HOIST-TIME choice about a value that would only exist
;;;; at launch.  Plumbing that properly means expression-valued offsets, an expression-valued blob
;;;; total, and a runtime-conditional attribute call -- reworking the shared-memory path that BUG
;;;; 046 only just stabilised.
;;;;
;;;; THE PRACTICAL LIMITATION, stated plainly: retuning a CUDA launcher's block size means
;;;; REGENERATING it, because its scratch sizes were fixed when it was generated.  The L0 launcher
;;;; re-sizes itself.

(defvar *cuda-wg-size* nil
  "Endeavour 175: the DECLARED workgroup size (total threads) for the kernel currently being
   emitted, or NIL when no (local-size :set-to ...) was declared.  Bound per kernel by EMIT-MAIN.")

(defun %cuda-scratch-warp-size ()
  "Lanes per warp for scratch sizing on NVIDIA: always 32.

   DELIBERATELY NOT the active profile's :simd-width, and this is a correctness point rather than a
   simplification.  The compiler's %173-warp-size -- the value the KERNEL computes its warp count
   from -- short-circuits to 32 whenever the target is :ptx, on the grounds that NVIDIA's warp has
   been 32 lanes on every part ever shipped; :simd-width describes the SPIR-V subgroup width a
   driver would otherwise choose.

   So reading :simd-width here would desync the host from the kernel in exactly the case 173 calls
   out: --hardware-profile=bmg with --ir-target=ptx, which a dual-backend spec produces.  The
   kernel would compute ceil(wg/32) warps while the host sized the buffer for ceil(wg/16) -- twice
   as many slots, and a reduction reading the tail would find garbage.  Mirroring the PTX branch
   keeps the two in step by construction.

   If a future NVIDIA part ever ships a warp that is not 32, this and %173-warp-size's PTX branch
   must change TOGETHER."
  32)

(defun %cuda-scratch-symbolic-size-p (size-expr)
  "T when SIZE-EXPR is a symbolic (keyword) scratch size rather than a concrete extent."
  (keywordp size-expr))

(defun %cuda-resolve-symbolic-size (size-expr param-name)
  "The integer element count for a symbolic rank-1 scratch size, from the DECLARED geometry.
   Errors with an explanation rather than guessing when the geometry is not declared."
  (let ((name (symbol-name size-expr))
        (wg   *cuda-wg-size*)
        (warp (%cuda-scratch-warp-size)))
    (flet ((need-wg ()
             (or wg
                 (error "Scratch tensor ~a: :size-expr ~a needs the workgroup size, but this~%kernel declares no compile-time (local-size :set-to N).~%The CUDA hoister resolves a symbolic scratch size to a NUMBER at~%generation time, because all workgroup-local scratch shares one~%dynamic-shared blob whose total must be known to size the launch.~%Either declare a local-size, or give this buffer an explicit integer extent."
                        param-name size-expr))))
      (cond
        ((string-equal name "MATCH-WORKGROUP-SIZE")
         (need-wg))
        ((string-equal name "MATCH-NUM-WARPS-PER-WORKGROUP")
         ;; CEILING, matching the design doc's (ceil (get-local-work-size) (get-warp-size)) and the
         ;; L0 resolver.  A workgroup that is not a whole multiple of the warp still has a final
         ;; PARTIAL warp whose leader writes a slot; floor would size the buffer one element short
         ;; and that write would land past the end.
         (ceiling (need-wg) warp))
        ((string-equal name "MATCH-NUM-WORKGROUPS")
         ;; Endeavour 181: GLOBAL scratch of this size never reaches here -- it is filled at the
         ;; launch anchor (%cuda-emit-global-scratch-tensor-arg / emit-launch).  Workgroup-LOCAL memory
         ;; sized by the number of workgroups has no meaning.  (No ~<newline> continuation: CRLF file.)
         (error "Scratch tensor ~a: :size-expr :match-num-workgroups (one element per workgroup in the grid) sizes GLOBAL scratch.  Workgroup-local scratch cannot be sized by the grid; give it a workgroup-relative or explicit size."
                param-name))
        ((string-equal name "MATCH-GLOBAL-SIZE")
         ;; Endeavour 201: likewise filled at the launch anchor for GLOBAL scratch.
         (error "Scratch tensor ~a: :size-expr :match-global-size (one element per thread in the grid) sizes GLOBAL scratch.  Workgroup-local scratch cannot be sized by the grid; give it a workgroup-relative or explicit size."
                param-name))
        (t
         (error "Scratch tensor ~a: unknown symbolic :size-expr ~a.~%The sizes this hoister can resolve are :match-workgroup-size and~%:match-num-warps-per-workgroup.  (:match-warp-tile is recorded in the metacrisp~%for tooling but has no host-side meaning, so it cannot size a buffer here.)"
                param-name size-expr))))))

(defun %cuda-declared-wg-size (dispatch-info)
  "Total declared threads per workgroup from DISPATCH-INFO, or NIL when no compile-time local-size
   was declared.  Reads (local-size :set-to ...) exactly as %emit-launch-base does, so the scratch
   size and the block size cannot disagree about what the workgroup is."
  (let* ((local-decl (and dispatch-info (getf dispatch-info :local-size)))
         (ls-rest    (when local-decl (cdr local-decl)))
         (ls-set-to  (when ls-rest (getf ls-rest :set-to))))
    (cond
      ((integerp ls-set-to) ls-set-to)
      ((consp ls-set-to)
       ;; Product of the declared dims, defaulting each missing one to 1.
       (let ((x (or (first ls-set-to) 1))
             (y (or (second ls-set-to) 1))
             (z (or (third ls-set-to) 1)))
         (and (integerp x) (integerp y) (integerp z) (* x y z))))
      (t nil))))

;;; NO generate-cuda-launcher HOOK IS NEEDED.  An earlier draft latched the profile's :simd-width
;;; into a special, which meant re-parsing the metacrisp a second time just to reach the plist,
;;; since emit-main receives only :compute-units.  Pinning the warp at 32 (see
;;; %cuda-scratch-warp-size) makes the profile irrelevant here, so the extra parse went away.  The
;;; workgroup size is the only geometry this needs, and emit-main already has it.

(defun emit-kernel-resource-report (stream)
  "Endeavour 186 (BUG 124): emit C++ that prints the loaded kernel's registers per thread and local
   memory per thread, as the CUDA driver reports them (cuFuncGetAttribute NUM_REGS /
   LOCAL_SIZE_BYTES) -- the same numbers as `ptxas -v`, but measured where the kernel actually runs,
   so it needs no ptxas on the build machine and reflects the target GPU.

   A non-zero local size is flagged.  It is a register SPILL or a stack-resident local array, and it
   is invisible from Crisp: measured on an H100, (occupancy-target 2048) capped a vector add at 32
   registers, ptxas spilled 72 B, and the kernel ran 25% slower.  Crisp cannot know the count before
   ptxas runs, so the launcher reports it on every run."
  (format stream "    {~%")
  (format stream "        int crisp_num_regs = 0, crisp_local_bytes = 0;~%")
  (format stream "        CUDA_CHECK(cuFuncGetAttribute(&crisp_num_regs, CU_FUNC_ATTRIBUTE_NUM_REGS, kernel));~%")
  (format stream "        CUDA_CHECK(cuFuncGetAttribute(&crisp_local_bytes, CU_FUNC_ATTRIBUTE_LOCAL_SIZE_BYTES, kernel));~%")
  (format stream "        std::cout << \"Kernel resources: registers=\" << crisp_num_regs~%")
  (format stream "                  << \" local_bytes=\" << crisp_local_bytes << std::endl;~%")
  (format stream "        if (crisp_local_bytes > 0)~%")
  (format stream "            std::cout << \"WARNING: \" << crisp_local_bytes << \" bytes of local memory per thread\"~%")
  (format stream "                      << \" (register spill or stack array) -- check (occupancy-target ...)\" << std::endl;~%")
  (format stream "    }~%~%"))

(defun %emit-main-base (stream kernel-name ptx-path declared-sig aliases records &optional dispatch-info compute-units)
  "Generate C++ main function for CUDA Driver API launcher.
COMPUTE-UNITS, when non-NIL, is the active hardware profile's :compute-units and
overrides the runtime SM-count query in the grid-size heuristic."
  (format stream "int main() {~%")
  (format stream "    std::cout << \"CUDA Driver API Launcher for kernel: ~a\" << std::endl;~%~%" kernel-name)

  ;; CUDA init
  (emit-cuda-init stream)

  ;; PTX module loading
  (emit-module-loading stream ptx-path)

  ;; Kernel function handle
  (format stream "    CUfunction kernel;~%")
  (format stream "    CUDA_CHECK(cuModuleGetFunction(&kernel, module, \"~a\"));~%" kernel-name)
  (format stream "    std::cout << \"Kernel function loaded\" << std::endl;~%~%")

  ;; Endeavour 186 (BUG 124): report what ptxas gave the kernel.
  (emit-kernel-resource-report stream)

  ;; Allocate and set up args; returns list of allocations for readback
  (let ((allocations (emit-kernel-args stream declared-sig aliases records dispatch-info)))

    ;; Compute shared memory total for local tiles
    (let ((shared-bytes (compute-total-shared-bytes declared-sig aliases)))

      ;; Launch.  (The --mma-bench output-tile grid override, Endeavor 137, was retired 2026-10-16.)
      (emit-launch stream dispatch-info shared-bytes compute-units kernel-name)

      ;; Synchronize
      (format stream "    CUDA_CHECK(cuCtxSynchronize());~%")
      (format stream "    std::cout << \"Kernel executed successfully\" << std::endl;~%~%")

      ;; Readback and print
      (emit-readback stream allocations))

    (format stream "    std::cout << \"Success!\" << std::endl;~%")
    (format stream "    return 0;~%")
    (format stream "}~%")))

(defun emit-main (stream kernel-name ptx-path declared-sig aliases records
                  &optional dispatch-info compute-units)
  "Binds the declared workgroup size for the symbolic scratch resolvers, then emits via
   %EMIT-MAIN-BASE.

   Bound HERE because both resolution points run inside that call -- emit-kernel-args for the
   extents, compute-total-shared-bytes for the dynamic-shared blob total -- so one binding covers
   both and they cannot disagree about what the workgroup is.

   Split base-plus-wrapper rather than wrapping the 40-line body in a LET, which is the same shape
   EMIT-LAUNCH / %EMIT-LAUNCH-BASE already use a few hundred lines down."
  (let ((*cuda-wg-size* (%cuda-declared-wg-size dispatch-info)))
    (%emit-main-base stream kernel-name ptx-path declared-sig aliases records
                     dispatch-info compute-units)))


(defun emit-cuda-init (stream)
  "Emit CUDA Driver API initialization.  The context is the device's PRIMARY context
   (cuDevicePrimaryCtxRetain + cuCtxSetCurrent), not cuCtxCreate: CUDA 13's cuda.h maps cuCtxCreate
   to cuCtxCreate_v4, which takes a CUctxCreateParams* as well, so the 12.x three-argument call no
   longer compiles (Colab, 2026-11-15).  The primary-context calls are the same in every CUDA since 7,
   and it is the context the CUDA runtime and PyTorch use."
  (format stream "    // Initialize CUDA Driver API~%")
  (format stream "    CUDA_CHECK(cuInit(0));~%~%")

  (format stream "    CUdevice device;~%")
  (format stream "    CUDA_CHECK(cuDeviceGet(&device, 0));~%")
  (format stream "    char devName[256];~%")
  (format stream "    cuDeviceGetName(devName, sizeof(devName), device);~%")
  (format stream "    std::cout << \"Device: \" << devName << std::endl;~%~%")

  (format stream "    CUcontext context;~%")
  (format stream "    CUDA_CHECK(cuDevicePrimaryCtxRetain(&context, device));~%")
  (format stream "    CUDA_CHECK(cuCtxSetCurrent(context));~%~%"))

;;; ------------------------------------------------------------------------------------------------
;;; Endeavour 190: --hoist-kernel=source, the CUDA parts.  (Shared parts: src/hoist/source-mode.lisp.)
;;; The launcher is generated as usual, then rewritten (%cuda-hk-rewrite): kernelParams[] -- built in
;;; the hoist's baked order -- is permuted into crisp_params[] at the slots the API names, and just
;;; before the launch lambda (so AFTER the cluster grid fix-up and any late-bound scratch sizes) a
;;; launch object is fed the values actually passed and its grid, block, shared bytes, scratch sizes
;;; and shared offsets are CHECKED against this launcher's own; the launch then uses the API's grid.
;;; ------------------------------------------------------------------------------------------------

(defun %cuda-hk-block-dims (dispatch-info)
  "(X Y): the block size %emit-launch-base launches with (local-size :set-to, else 1)."
  (let* ((local-decl (getf dispatch-info :local-size))
         (ls (and local-decl (getf (cdr local-decl) :set-to))))
    (list (cond ((integerp ls) ls) ((and (consp ls) (integerp (first ls))) (first ls)) (t 1))
          (cond ((and (consp ls) (integerp (second ls))) (second ls)) (t 1)))))

(defun %cuda-hk-launch-check-block (n-params block shared-bytes)
  "main()-scope C++ inserted just before the launch lambda (see the header above)."
  (with-output-to-string (s)
    (format s "    // ---- Endeavour 190: grid, block, shared memory + scratch from the compile API ------~%")
    (format s "    {~%")
    (format s "        static uint64_t crisp_arg_value[1024];   // what each slot receives, read back NOW~%")
    (format s "        for (size_t i = 0; i < ~d; i++) {~%" n-params)
    (format s "            size_t sl = crisp_slot[i];~%")
    (format s "            size_t sz = crisp_slot_size(crisp_ctx, 0, crisp_k, sl);~%")
    (format s "            if (sl < 1024) { crisp_arg_value[sl] = 0; memcpy(&crisp_arg_value[sl], kernelParams[i], sz < 8 ? sz : 8); }~%")
    (format s "        }~%")
    (format s "        crisp_launch* crisp_L = nullptr;~%")
    (format s "        if (crisp_launch_create(crisp_ctx, 0, crisp_k, &crisp_L) != CRISP_OK) {~%")
    (format s "            std::cerr << \"ERROR: crisp_launch_create failed\" << std::endl;~%")
    (format s "            return 1;~%")
    (format s "        }~%")
    (%hk-emit-launch-inputs s "crisp_arg_value")
    (when (%hk-strided-occupancy-p)
      (format s "        // :strided -- the resident capacity this launcher measured (blocks per SM x SMs)~%")
      (format s "        crisp_launch_set_resident_groups(crisp_L, (uint64_t)_blocksPerSM * (uint64_t)_numSMs);~%"))
    (format s "        if (crisp_launch_compute(crisp_L) != CRISP_OK) {~%")
    (format s "            std::cerr << \"ERROR: crisp_launch_compute: \" << crisp_launch_message(crisp_L) << std::endl;~%")
    (format s "            return 1;~%")
    (format s "        }~%")
    (format s "        int crisp_bad = 0;~%")
    (format s "        const uint32_t crisp_b[2] = { ~du, ~du };~%" (first block) (second block))
    (format s "        for (uint32_t a = 0; a < 2; a++)~%")
    (format s "            if (crisp_launch_local_size(crisp_L, a) != crisp_b[a]) {~%")
    (format s "                std::cerr << \"MISMATCH: block axis \" << a << \": API \" << crisp_launch_local_size(crisp_L, a)~%")
    (format s "                          << \", launcher \" << crisp_b[a] << std::endl;~%")
    (format s "                crisp_bad = 1;~%")
    (format s "            }~%")
    (format s "        const uint32_t crisp_g[3] = { gridX, gridY, gridZ };~%")
    (format s "        for (uint32_t a = 0; a < 3; a++)~%")
    (format s "            if (crisp_launch_group_count(crisp_L, a) != crisp_g[a]) {~%")
    (format s "                std::cerr << \"MISMATCH: grid axis \" << a << \": API \" << crisp_launch_group_count(crisp_L, a)~%")
    (format s "                          << \", launcher \" << crisp_g[a] << std::endl;~%")
    (format s "                crisp_bad = 1;~%")
    (format s "            }~%")
    (format s "        if (crisp_launch_shared_bytes(crisp_L) != ~dull) {~%" shared-bytes)
    (format s "            std::cerr << \"MISMATCH: shared bytes: API \" << crisp_launch_shared_bytes(crisp_L) << \", launcher ~d\" << std::endl;~%" shared-bytes)
    (format s "            crisp_bad = 1;~%")
    (format s "        }~%")
    (%hk-emit-scratch-checks s "crisp_arg_value" :shared-offsets t)
    (format s "        if (crisp_bad) return 1;~%")
    (format s "        gridX = crisp_launch_group_count(crisp_L, 0);   // launch with the API's grid~%")
    (format s "        gridY = crisp_launch_group_count(crisp_L, 1);~%")
    (format s "        gridZ = crisp_launch_group_count(crisp_L, 2);~%")
    (format s "        std::cout << \"Launch geometry from the compile API: groups \" << gridX << \"x\" << gridY << \"x\" << gridZ~%")
    (format s "                  << \", local \" << crisp_launch_local_size(crisp_L, 0) << \"x\" << crisp_launch_local_size(crisp_L, 1)~%")
    (format s "                  << \", shared \" << crisp_launch_shared_bytes(crisp_L) << \", scratch sizes checked: \" << crisp_scratch << std::endl;~%")
    (format s "        crisp_launch_destroy(crisp_L);~%")
    (format s "    }~%")))

(defun %cuda-hk-rewrite (text dispatch-info)
  "The source-mode rewrite of a generated CUDA launcher's TEXT (see the header above).  The shared
   byte count is read from the launch lambda the hoist emitted (`          <N>, 0,` before
   `kernelParams, nullptr);`), so the check compares against exactly what it would launch with."
  (let* ((params-at (search "    void* kernelParams[" text))
         (n-params (if params-at
                       (parse-integer text :start (+ params-at (length "    void* kernelParams[")) :junk-allowed t)
                       0))
         (params-end (and params-at (search (format nil "~%    };~%") text :start2 params-at)))
         (call-at (search "          kernelParams, nullptr);" text))
         (shared-line-end (and call-at (position #\Newline text :end call-at :from-end t)))
         (shared-line-start (and shared-line-end (position #\Newline text :end shared-line-end :from-end t)))
         (shared-bytes (or (and shared-line-start
                                (parse-integer text :start (1+ shared-line-start) :end shared-line-end :junk-allowed t))
                           0))
         (lambda-at (search "    auto _crisp_launch = [&]() {" text)))
    (unless (and params-at params-end call-at lambda-at (< params-end lambda-at))
      ;; No arguments (or an unexpected shape): leave the launcher alone except for the parameters,
      ;; and say so -- the launch check is then skipped, which the run's output makes visible.
      (format t "  NOTE: source mode could not place the launch check in this launcher~%")
      (return-from %cuda-hk-rewrite text))
    ;; BUG 133: the launcher's own argument count must match the metacrisp's slot count
    (%hk-check-argument-count n-params "CUDA")
    (let* ((perm-end (+ params-end (length (format nil "~%    };~%"))))
           (perm (with-output-to-string (s)
                   (format s "    void* crisp_params[~d];   // Endeavour 190: each argument at the slot the compile API names~%" n-params)
                   (format s "    for (size_t i = 0; i < ~d; i++) crisp_params[crisp_slot[i]] = kernelParams[i];~%" n-params)))
           (with-perm (concatenate 'string (subseq text 0 perm-end) perm (subseq text perm-end)))
           (lambda-at2 (search "    auto _crisp_launch = [&]() {" with-perm))
           (checked (concatenate 'string (subseq with-perm 0 lambda-at2)
                                 (%cuda-hk-launch-check-block n-params (%cuda-hk-block-dims dispatch-info) shared-bytes)
                                 (subseq with-perm lambda-at2))))
      (%hk-replace-all checked "          kernelParams, nullptr);" "          crisp_params, nullptr);"))))

(defun emit-module-loading (stream ptx-path)
  "Emit PTX module loading via cuModuleLoadData (JIT).
   Endeavour 190: under --hoist-kernel=source the PTX comes from the compile API at run time."
  (if *hoist-kernel-source-mode*
      (progn
        (%hk-emit-compile-and-slot-map stream "ptx" "    const char* crisp_ptx = (const char*)crisp_bin;   // NUL-terminated PTX")
        (format stream "    CUmodule module;~%")
        (format stream "    CUDA_CHECK(cuModuleLoadData(&module, crisp_ptx));~%")
        (format stream "    std::cout << \"PTX module loaded successfully\" << std::endl;~%~%"))
      (%cuda-emit-ptx-file-load stream ptx-path)))

(defun %cuda-emit-ptx-file-load (stream ptx-path)
  "The ordinary (--hoist-kernel=file) launcher: read the .ptx from PTX-PATH and cuModuleLoadData it."
  (format stream "    // Load PTX module~%")
  (format stream "    const char* ptx_path = \"~a\";~%" (namestring ptx-path))
  (format stream "    std::string ptx_text;~%")
  (format stream "    try {~%")
  (format stream "        ptx_text = read_ptx_file(ptx_path);~%")
  (format stream "    } catch (const std::exception& e) {~%")
  (format stream "        std::cerr << \"ERROR: \" << e.what() << std::endl;~%")
  (format stream "        return 1;~%")
  (format stream "    }~%~%")

  (format stream "    CUmodule module;~%")
  (format stream "    CUDA_CHECK(cuModuleLoadData(&module, ptx_text.c_str()));~%")
  (format stream "    std::cout << \"PTX module loaded successfully\" << std::endl;~%~%"))


;;; -----------------------------------------------------------------------
;;; Argument emission — builds the kernelParams[] array
;;;
;;; CUDA Driver API passes arguments as void* kernelParams[].  Each element
;;; points to the memory holding the argument value.  We declare host
;;; variables, then build the array at the end.
;;; -----------------------------------------------------------------------




(defun %hoist-elem-type-bytes (elem-str)
  "Bytes occupied by one element of the C++ type named ELEM-STR.

   The canonical width table for the CUDA hoist's sizer AND emitters, which must agree:
   %cuda-shared-layout computes the launch request and the per-tile offsets from the same
   numbers, and BUG 046 was exactly the divergence that results when they do not.
   Unknown types keep the historical 4, so a type this table has not met is sized as before.
   Endeavour 208: unsigned char -- what crisp-type-to-cpp-type gives for uchar -- was missing, so every
   uchar scratch tile was sized 4 bytes per element (found when a block-scaled ring asked for 648 KB).
   Endeavour 224: a host struct (a vector / tensor of structs) is sized from its members."
  (cond
    ((%hoist-struct-def-by-cpp-name elem-str)
     (or (%hoist-struct-layout (%hoist-struct-def-by-cpp-name elem-str) #'%hoist-elem-type-bytes) 4))
    ((or (string-equal elem-str "double")
         (string-equal elem-str "int64_t")
         (string-equal elem-str "uint64_t")) 8)
    ((or (string-equal elem-str "bfloat16")
         (string-equal elem-str "half")
         (string-equal elem-str "__half")
         (string-equal elem-str "__nv_bfloat16")
         (string-equal elem-str "uint16_t")
         (string-equal elem-str "int16_t")
         (string-equal elem-str "short")
         (string-equal elem-str "ushort")) 2)
    ((or (string-equal elem-str "char")
         (string-equal elem-str "uchar")
         (string-equal elem-str "unsigned char")   ; Endeavour 208: crisp-type-to-cpp-type's spelling of uchar
         (string-equal elem-str "signed char")
         (string-equal elem-str "uint8_t")
         (string-equal elem-str "int8_t")
         (string-equal elem-str "bool")) 1)
    (t 4)))

(defun %cuda-local-param-bytes (param param-type)
  "Bytes of dynamic shared memory one LOCAL param occupies, or NIL if it occupies none.
   Returns a second value, :tensor or :cell, naming which region it belongs to.

   The element-size rule mirrors the one the emitters use, deliberately: this function
   exists so the sizer and the emitters cannot disagree, which is only true if it computes
   what they compute.  Endeavour 162: both now call %hoist-elem-type-bytes, so a 16-bit
   element is sized at 2 bytes instead of 4."
  (let* ((is-tensor (tensor-type-p param-type))
         (elem-type (if is-tensor (second param-type) (cell-base-type param-type)))
         (elem-str  (crisp-type-to-cpp-type elem-type))
         (elem-bytes (%hoist-elem-type-bytes elem-str)))
    (if is-tensor
        (let* ((rank (let ((n3 (third param-type))) (if (integerp n3) n3 1)))
               (size-expr (getf param :size-expr))
               (count (cond ((integerp size-expr) (expt size-expr rank))
                            ((and (listp size-expr) (every (function integerp) size-expr))
                             (reduce (function *) size-expr))
                            ;; 175: a rank-1 SYMBOLIC size resolves to a count from the declared
                            ;; geometry.  It belongs in THIS cond rather than in a wrapper, because
                            ;; this function exists so the sizer and the emitters cannot disagree --
                            ;; and %cuda-scratch-dims resolves the same size the same way.  Teaching
                            ;; one and not the other would give a kernel correct extents inside a
                            ;; blob too small to hold them.
                            ((and (%cuda-scratch-symbolic-size-p size-expr) (= rank 1))
                             (%cuda-resolve-symbolic-size size-expr (getf param :name)))
                            ;; %cuda-scratch-dims hard-errors on anything still here (a symbolic
                            ;; size at rank > 1, or a malformed one), so such a tensor never
                            ;; reaches an emitter and contributes nothing.
                            (t nil))))
          (when count (values (* count elem-bytes) :tensor)))
        (let ((count (if (%array-type-p (cell-base-type param-type))
                         (%array-size (cell-base-type param-type))
                         1)))
          (values (* count elem-bytes) :cell)))))

(defconstant +cuda-shared-tensor-align+ 16
  "Endeavour 226: the byte boundary every LOCAL scratch TENSOR starts on in the dynamic shared window.
   The PTX kernel entry ASSUMES it (crisp.compiler::*226-shared-tensor-align*, which must not exceed it),
   so LLVM may merge a (complex float)'s two halves into one 64-bit access; the C API's crisp_launch lays
   tensors out by the same rule.")

(defun %cuda-shared-tensor-offset (running)
  "Endeavour 226: the offset of the next LOCAL scratch tensor when the tensors before it end at RUNNING
   bytes: RUNNING rounded up to +cuda-shared-tensor-align+."
  (* +cuda-shared-tensor-align+ (ceiling running +cuda-shared-tensor-align+)))

(defun %cuda-shared-layout (declared-sig aliases)
  "THE single source of truth for the CUDA hoister's dynamic-shared layout.

   Returns (values TENSOR-BYTES CELL-BASE TOTAL-BYTES).  Scratch tensors are packed from
   offset 0 exactly as BUG 034 laid them out; cells follow, starting at CELL-BASE.
   Endeavour 226: each tensor starts on a 16-byte boundary (%cuda-shared-tensor-offset); TENSOR-BYTES is
   where the last one ends.

   CELL-BASE is rounded up to 8 so a double or int64 cell lands naturally aligned even
   when the tensors ahead of it total an odd multiple of 4.  TOTAL-BYTES includes that
   padding -- the launch must request every byte the kernel can address, and it is exactly
   this kind of quiet divergence between size and offsets that BUG 046 was."
  (let ((tensor-bytes 0)
        (cell-bytes 0))
    (dolist (param declared-sig)
      (let* ((param-type (resolve-type-alias (getf param :type) aliases))
             (param-as   (getf param :address-space))
             (is-local   (member param-as (list :local "LOCAL" (quote local))
                                 :test (function string-equal))))
        (when (and is-local (or (tensor-type-p param-type) (cell-type-p param-type)))
          (multiple-value-bind (bytes region) (%cuda-local-param-bytes param param-type)
            (when bytes
              (if (eq region :tensor)
                  ;; Endeavour 226: each tensor starts on a +cuda-shared-tensor-align+ boundary (the PTX
                  ;; kernel entry ASSUMES it), exactly as %cuda-emit-local-scratch-tensor-arg places it.
                  (setf tensor-bytes (+ (%cuda-shared-tensor-offset tensor-bytes) bytes))
                  (incf cell-bytes bytes)))))))
    (let ((cell-base (* 8 (ceiling tensor-bytes 8))))
      (values tensor-bytes
              cell-base
              (if (zerop cell-bytes) tensor-bytes (+ cell-base cell-bytes))))))

(defun compute-total-shared-bytes (declared-sig aliases)
  "Sum up all local-memory tensor byte-sizes for the sharedMemBytes launch param.

   BUG 046: now delegates to %cuda-shared-layout so the number requested at launch and the
   offsets handed to the kernel are computed ONCE, by the same code."
  (nth-value 2 (%cuda-shared-layout declared-sig aliases)))


(defvar *cuda-shared-cell-offset* 0
  "Running byte offset for LOCAL scratch CELLS, which live above the scratch tensors.
   Set per kernel by the emit-kernel-args wrapper from %cuda-shared-layout; bumped by
   %cuda-emit-cell-arg.  BUG 046 -- before this existed every cell sat at offset 0 and
   silently overwrote the first tile.")
   



(defun %cuda-emit-cell-arg (stream param param-name param-type param-dir is-local aliases arg-index)
  "BUG 046: a LOCAL cell now draws a DISTINCT shared-memory offset from
   *cuda-shared-cell-offset* instead of hard-coding 0 on top of the first scratch tile.
   The GLOBAL branch is untouched.

   Endeavour 162: the LOCAL branch's offset advance uses the element's TRUE width.  It had a
   live divergence -- BYTESIZE advanced the offset by count*4 while the very next line handed the
   kernel `count * sizeof(uint16_t)` = count*2.  Those agreed only for 4-byte types."
  (declare (ignore param aliases))
  (let* ((base-type      (cell-base-type param-type))
         (is-array-cell  (%array-type-p base-type))
         (base-type-str  (if is-array-cell
                             (crisp-type-to-cpp-type (%array-element-type base-type))
                             (crisp-type-to-cpp-type base-type)))
         (elem-count     (if is-array-cell (%array-size base-type) 1))
         (param-name-cpp (substitute #\_ #\- param-name))
         (size-var       (format nil "~a_size" param-name-cpp))
         (ptr-var        (format nil "~a_ptr"  param-name-cpp))
         (arg-names      '())
         (alloc          nil))
    (if is-local
        ;; LOCAL MEMORY — a distinct slice of the shared blob, above the scratch tensors
        (let* ((elem-bytes (%hoist-elem-type-bytes base-type-str))
               (bytesize (* elem-count elem-bytes))
               (offset   *cuda-shared-cell-offset*))
          (setf *cuda-shared-cell-offset* (+ *cuda-shared-cell-offset* bytesize))
          (format stream "~%    // LOCAL cell: ~a (~d bytes, shared offset ~d)~%"
                  param-name bytesize offset)
          (format stream "    uint64_t ~a_local_ptr = ~dULL;  // shared offset~%"
                  param-name-cpp offset)
          (format stream "    uint64_t ~a_bytes = ~a * sizeof(~a);~%" size-var elem-count base-type-str)
          (format stream "    uint64_t ~a_offset = 0;~%" param-name-cpp)
          (push (format nil "~a_local_ptr" param-name-cpp) arg-names)
          (push (format nil "~a_bytes" size-var) arg-names)
          (push (format nil "~a_offset" param-name-cpp) arg-names))

        ;; GLOBAL MEMORY — cuMemAlloc + cuMemcpyHtoD
        (progn
          (format stream "~%    // Cell: ~a (~a)~%" param-name base-type-str)
          (format stream "    size_t ~a = ~a;~%" size-var elem-count)
          (format stream "    CUdeviceptr ~a;~%" ptr-var)
          (format stream "    CUDA_CHECK(cuMemAlloc(&~a, ~a * sizeof(~a)));~%"
                  ptr-var size-var base-type-str)
          (format stream "    {~%")
          (format stream "        ~a* h = new ~a[~a];~%" base-type-str base-type-str size-var)
          (if is-array-cell
              (format stream "        for (size_t _i = 0; _i < ~a; _i++) h[_i] = (~a)_i;~%"
                      size-var base-type-str)
              (format stream "        memset(h, 0, ~a * sizeof(~a));~%" size-var base-type-str))
          (format stream "        CUDA_CHECK(cuMemcpyHtoD(~a, h, ~a * sizeof(~a)));~%"
                  ptr-var size-var base-type-str)
          (format stream "        delete[] h;~%")
          (format stream "    }~%")
          (format stream "    uint64_t ~a_bytes = ~a * sizeof(~a);~%" size-var size-var base-type-str)
          (format stream "    uint64_t ~a_offset = 0;~%" param-name-cpp)
          (push (format nil "~a" ptr-var) arg-names)
          (push (format nil "~a_bytes" size-var) arg-names)
          (push (format nil "~a_offset" param-name-cpp) arg-names)
          (setf alloc (list :name      param-name
                            :ptr       ptr-var
                            :size-var  (format nil "~a" size-var)
                            :elem-type base-type-str
                            :direction param-dir))))
    (values (+ arg-index 3) (nreverse arg-names) alloc)))

(defun %cuda-scratch-dims (size-expr rank param-name)
  "Per-dimension extents for a scratch tensor.  :size-expr may be a scalar (a SQUARE
   tensor: all RANK dims equal it — e.g. make-scratch-matrix float 4 -> 4x4), a LIST
   of RANK integers (a non-square tensor — e.g. make-scratch-matrix float (16 8)), or —
   at rank 1 only — a SYMBOLIC keyword size resolved from the declared geometry.

   175: rank > 1 is refused for a symbolic size.  It names ONE length, and the scalar rule below
   would make a SQUARE tensor of that size in every dimension — for a workgroup-derived size that
   is wg^rank elements of shared memory (64^3 = 262144 for a 64-thread group), which is never what
   anyone meant.  The existing rank-3 uses in 074/01 and 074/03 never reached a hoist run to find
   this out."
  (cond
    ((%cuda-scratch-symbolic-size-p size-expr)
     (if (= rank 1)
         (list (%cuda-resolve-symbolic-size size-expr param-name))
         (error "Scratch tensor ~a: a symbolic :size-expr (~a) names ONE length, so it is only~%meaningful for a rank-1 scratch vector; this tensor has rank ~d.~%Give explicit per-dimension extents instead, e.g. (make-scratch-matrix float (8 16))."
                param-name size-expr rank)))
    ((integerp size-expr) (make-list rank :initial-element size-expr))
    ((and (listp size-expr) (= (length size-expr) rank) (every #'integerp size-expr))
     size-expr)
    (t (error "Scratch tensor ~a: :size-expr ~a is neither an integer nor a list of ~d integers."
              param-name size-expr rank))))



(defvar *cuda-shared-scratch-offset* 0
  "Running byte offset into the kernel's dynamic shared memory, assigned to each
   LOCAL scratch tile in turn so multiple tiles do not alias.  Reset per kernel in
   emit-kernel-args.")


(defun %cuda-emit-local-scratch-tensor-arg (stream param param-name param-type arg-index)
  "Endeavour 162: BYTESIZE and the running shared offset now use the element's TRUE width, so a
   16-bit scratch tile occupies half what it did.  Every other line is unchanged."
  (let* ((rank        (let ((n3 (third param-type))) (if (integerp n3) n3 1)))
         (size-expr   (getf param :size-expr))
         (elem-type   (second param-type))
         (elem-str    (crisp-type-to-cpp-type elem-type))
         (elem-bytes  (%hoist-elem-type-bytes elem-str))
         (param-name-cpp (substitute #\_ #\- param-name))
         (arg-names   '())
         (current-idx arg-index))
    (multiple-value-bind (extents strides)
        (%tensor-compact-extents-strides rank (%cuda-scratch-dims size-expr rank param-name))
      (let* ((length   (reduce #'* (%cuda-scratch-dims size-expr rank param-name)))
             (bytesize (* length elem-bytes))
             ;; Bug 034: this tile's slice of the shared blob starts at the running
             ;; offset; advance it past this tile for the next one.
             ;; Endeavour 226: rounded up to a 16-byte boundary, as %cuda-shared-layout sizes it.
             (offset   (%cuda-shared-tensor-offset *cuda-shared-scratch-offset*)))
        (setf *cuda-shared-scratch-offset* (+ offset bytesize))
        (format stream "~%    // LOCAL scratch tensor: ~a (rank=~d, ~a, ~d elems, ~d bytes, shared offset ~d)~%"
                param-name rank elem-str length bytesize offset)
        ;; Arg: ptr (distinct shared-mem byte offset - bug 034)
        (format stream "    uint64_t ~a_ptr = ~dULL;  // shared mem offset~%" param-name-cpp offset)
        (push (format nil "~a_ptr" param-name-cpp) arg-names)
        (incf current-idx)
        ;; byte-size
        (format stream "    uint64_t ~a_byte_size = ~dULL;~%" param-name-cpp bytesize)
        (push (format nil "~a_byte_size" param-name-cpp) arg-names)
        (incf current-idx)
        ;; offsets
        (loop for k from 0 below rank do
          (format stream "    uint64_t ~a_off~d = 0ULL;~%" param-name-cpp k)
          (push (format nil "~a_off~d" param-name-cpp k) arg-names)
          (incf current-idx))
        ;; strides
        (loop for k from 0 below rank do
          (format stream "    uint64_t ~a_str~d = ~dULL;~%" param-name-cpp k (nth k strides))
          (push (format nil "~a_str~d" param-name-cpp k) arg-names)
          (incf current-idx))
        ;; extents
        (loop for k from 0 below rank do
          (format stream "    uint64_t ~a_ext~d = ~dULL;~%" param-name-cpp k (nth k extents))
          (push (format nil "~a_ext~d" param-name-cpp k) arg-names)
          (incf current-idx))
        ;; length
        (format stream "    uint64_t ~a_length = ~dULL;~%" param-name-cpp length)
        (push (format nil "~a_length" param-name-cpp) arg-names)
        (incf current-idx)
        (values current-idx (nreverse arg-names))))))

;;; Endeavour 181 -- :match-num-workgroups global scratch, filled at the launch anchor.
(defvar *cuda-deferred-scratch* '()
  "Endeavour 181.  C++ blocks (strings, newest first) that size and allocate :match-num-workgroups global
   scratch, held back by the argument walk and injected by emit-launch once the grid is final.")

(defun %cuda-global-size-size-p (size-expr)
  "Endeavour 201.  T when SIZE-EXPR is the symbolic :match-global-size (one element per thread in the
   grid -- a look-back-scan's status words)."
  (and (keywordp size-expr) (string-equal (symbol-name size-expr) "MATCH-GLOBAL-SIZE")))

(defun %cuda-num-workgroups-size-p (size-expr)
  "T when SIZE-EXPR is sized by the grid: the symbolic :match-num-workgroups (181) or :match-global-size
   (201, the grid times the declared workgroup size).  Both are deferred to the launch anchor."
  (and (keywordp size-expr)
       (or (string-equal (symbol-name size-expr) "MATCH-NUM-WORKGROUPS")
           (%cuda-global-size-size-p size-expr))))

(defun %cuda-emit-num-workgroups-scratch-arg (stream param-name param-type arg-index size-expr)
  "Endeavour 181.  A rank-1 GLOBAL scratch vector of :size-expr :match-num-workgroups -- one element per
   workgroup -- is sized by the GRID, which the launcher may compute at run time.  kernelParams[] holds
   ADDRESSES and cuLaunchKernel reads them at launch, so the six host variables are only DECLARED here and
   *cuda-deferred-scratch* gets the block that sizes, allocates and zeroes the buffer; emit-launch injects
   it before the launch lambda.  Returns (values next-index arg-names) like the concrete path.

   Endeavour 201: under :match-global-size (SIZE-EXPR) the length is the grid times the DECLARED workgroup
   size, baked in as a number -- the launch's block dimensions are baked the same way."
  (let* ((elem-str   (crisp-type-to-cpp-type (second param-type)))
         (elem-bytes (%hoist-elem-type-bytes elem-str))
         (cpp        (substitute #\_ #\- param-name))
         (per-thread (%cuda-global-size-size-p size-expr))
         (wg         (when per-thread
                       (or *cuda-wg-size*
                           (error "Scratch tensor ~a: :size-expr :match-global-size (one element per thread in the grid) needs the workgroup size, but this kernel declares no compile-time (local-size :set-to N)."
                                  param-name))))
         (what       (if per-thread "thread" "workgroup"))
         (size-kw    (if per-thread ":match-global-size" ":match-num-workgroups"))
         (names      (list (format nil "~a_ptr" cpp)
                           (format nil "~a_byte_size" cpp)
                           (format nil "~a_off0" cpp)
                           (format nil "~a_str0" cpp)
                           (format nil "~a_ext0" cpp)
                           (format nil "~a_length" cpp))))
    (format stream "~%    // GLOBAL scratch tensor: ~a (rank=1, ~a, one element per ~a)~%" param-name elem-str what)
    (format stream "    //   :size-expr ~a -- sized and allocated just before the launch,~%" size-kw)
    (format stream "    //   once the grid is known; kernelParams[] reads these variables at launch time.~%")
    (format stream "    CUdeviceptr ~a_ptr = 0;~%" cpp)
    (format stream "    uint64_t ~a_byte_size = 0ULL;~%" cpp)
    (format stream "    uint64_t ~a_off0 = 0ULL;~%" cpp)
    (format stream "    uint64_t ~a_str0 = 1ULL;~%" cpp)
    (format stream "    uint64_t ~a_ext0 = 0ULL;~%" cpp)
    (format stream "    uint64_t ~a_length = 0ULL;~%" cpp)
    (push (with-output-to-string (s)
            (format s "    // GLOBAL scratch ~a: one element per ~a (~a), zeroed once~%" param-name what size-kw)
            (if per-thread
                (format s "    ~a_length = (uint64_t)gridX * gridY * gridZ * ~dULL;~%" cpp wg)
                (format s "    ~a_length = (uint64_t)gridX * gridY * gridZ;~%" cpp))
            (format s "    ~a_ext0 = ~a_length;~%" cpp cpp)
            (format s "    ~a_byte_size = ~a_length * ~dULL;~%" cpp cpp elem-bytes)
            (format s "    CUDA_CHECK(cuMemAlloc(&~a_ptr, ~a_byte_size));~%" cpp cpp)
            (format s "    CUDA_CHECK(cuMemsetD8(~a_ptr, 0, ~a_byte_size));~%" cpp cpp))
          *cuda-deferred-scratch*)
    (values (+ arg-index 6) names)))

(defun %cuda-emit-global-scratch-tensor-arg (stream param param-name param-type arg-index)
  ;; Endeavour 181: one element per WORKGROUP -- deferred to the launch (see the helper).
  (when (and (%cuda-num-workgroups-size-p (getf param :size-expr))
             (= (let ((n3 (third param-type))) (if (integerp n3) n3 1)) 1))
    (return-from %cuda-emit-global-scratch-tensor-arg
      (%cuda-emit-num-workgroups-scratch-arg stream param-name param-type arg-index (getf param :size-expr))))
  (let* ((rank        (let ((n3 (third param-type))) (if (integerp n3) n3 1)))
         (size-expr   (getf param :size-expr))
         (elem-type   (second param-type))
         (elem-str    (crisp-type-to-cpp-type elem-type))
         (elem-bytes  (%hoist-elem-type-bytes elem-str))
         (param-name-cpp (substitute #\_ #\- param-name))
         (ptr-var     (format nil "~a_ptr" param-name-cpp))
         (arg-names   '())
         (current-idx arg-index))

    (multiple-value-bind (extents strides)
        (%tensor-compact-extents-strides rank (%cuda-scratch-dims size-expr rank param-name))
      (let* ((length   (reduce #'* (%cuda-scratch-dims size-expr rank param-name)))
             (bytesize (* length elem-bytes)))
        (format stream "~%    // GLOBAL scratch tensor: ~a (rank=~d, ~a, ~d elems)~%"
                param-name rank elem-str length)
        (format stream "    CUdeviceptr ~a;~%" ptr-var)
        (format stream "    CUDA_CHECK(cuMemAlloc(&~a, ~dULL * sizeof(~a)));~%"
                ptr-var length elem-str)
        (format stream "    CUDA_CHECK(cuMemsetD8(~a, 0, ~dULL * sizeof(~a)));~%"
                ptr-var length elem-str)

        ;; ptr
        (push (format nil "~a" ptr-var) arg-names)
        (incf current-idx)

        ;; byte-size
        (format stream "    uint64_t ~a_byte_size = ~dULL;~%" param-name-cpp bytesize)
        (push (format nil "~a_byte_size" param-name-cpp) arg-names)
        (incf current-idx)

        ;; offsets
        (loop for k from 0 below rank do
          (format stream "    uint64_t ~a_off~d = 0ULL;~%" param-name-cpp k)
          (push (format nil "~a_off~d" param-name-cpp k) arg-names)
          (incf current-idx))

        ;; strides
        (loop for k from 0 below rank do
          (format stream "    uint64_t ~a_str~d = ~dULL;~%" param-name-cpp k (nth k strides))
          (push (format nil "~a_str~d" param-name-cpp k) arg-names)
          (incf current-idx))

        ;; extents
        (loop for k from 0 below rank do
          (format stream "    uint64_t ~a_ext~d = ~dULL;~%" param-name-cpp k (nth k extents))
          (push (format nil "~a_ext~d" param-name-cpp k) arg-names)
          (incf current-idx))

        ;; length
        (format stream "    uint64_t ~a_length = ~dULL;~%" param-name-cpp length)
        (push (format nil "~a_length" param-name-cpp) arg-names)
        (incf current-idx)
        (values current-idx (nreverse arg-names))))))

;;; Endeavour 208: the block-operand state, bound by emit-kernel-args (below).  These defvars must
;;; precede every function that binds them.
(defvar *208-mf-roles* nil
  "Endeavour 208 phase 4.  While a kernel's args are emitted under --mma-test: alist of parameter name
   (string) -> :a / :b, the rank-2 inputs in signature order (the harness's role rule), so a scales
   vector knows its matrix's role wherever it sits in the signature.")

(defvar *208-mf-params* nil
  "Endeavour 208 phase 4.  Alist of block-matrix parameter name (C spelling) -> plist (:epb ..), filled
   as their args are emitted; the tensor-map encoder uses the byte-space variables of these.")

(defun %cuda-emit-tensor-arg-base (stream param param-name param-type param-dir arg-index dispatch-info)
  "Endeavour 208: %cuda-emit-tensor-arg (below) wraps this; block codes and scales get their own allocations."
  (let* ((rank        (or (getf param :rank)
                          (let ((n3 (third param-type))) (if (integerp n3) n3 1))))
         (elem-type   (second param-type))
         (elem-str    (crisp-type-to-cpp-type elem-type))
         (param-name-cpp (substitute #\_ #\- param-name))
         (ptr-var     (format nil "~a_ptr" param-name-cpp))
         (arg-names   '())
         (current-idx arg-index)
         (alloc       nil)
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
                   (when (and tile-shape
                              derive-from
                              (member param-name (if (listp derive-from) derive-from (list derive-from))
                                      :test (lambda (a b) (string-equal (string a) (string b)))))

                     (loop for k from 0 below (min rank (length tile-shape)) do
                       (let* ((tx (nth k tile-shape))
                              (base (nth k lst))
                              (padded (* (ceiling base tx) tx)))
                         (setf (nth k lst) padded)))))
                 lst))))

    (multiple-value-bind (extents strides)
        (%tensor-compact-extents-strides rank extents-list)

      (let* ((total-elems (* (first strides) (first extents)))   ; row-major sizing FIRST
             (elem-bytes  (%hoist-elem-type-bytes elem-str))
             (byte-size   (* total-elems elem-bytes)))
        ;; Endeavor 140 (wgmma B): swap to col-major (K-contiguous) strides AFTER row-major
        ;; sizing, so the buffer stays full-size while addressing becomes K-contiguous (the
        ;; wgmma descriptor reads SMEM directly).  Gated on *mma-swizzle-describes* (swizzle-fed
        ;; col-major tensors) so 137/138's row-major SMEM path is untouched.  (Swapping BEFORE
        ;; sizing was the earlier bug: total-elems = 1*ext0 undersized B's buffer -> MMA_WRONG.)

        (when (and (= rank 2)
                   (member param-name *mma-swizzle-describes* :test #'string-equal))
          (setf strides (list 1 (first extents))))
        (format stream "~%    // Tensor: ~a (rank=~d, ~a, ~d elements)~%"
                param-name rank elem-str total-elems)
        (format stream "    CUdeviceptr ~a;~%" ptr-var)
        (format stream "    CUDA_CHECK(cuMemAlloc(&~a, ~d * sizeof(~a)));~%"
                ptr-var total-elems elem-str)

        ;; Init: iota, or (MMA) role-based fill.
        (format stream "    {~%")
        (format stream "        ~a* h = new ~a[~d];~%" elem-str elem-str total-elems)
        (cond
          ;; Endeavour 208: a 16-bit operand is filled with ENCODED small integers.
          ((and (member mma-role '(:a :b)) (%208-mma-16bit-kind elem-type))
           (%208-emit-16bit-fill stream total-elems (%208-mma-16bit-kind elem-type) (if (eq mma-role :a) 5 3)))
          ((member mma-role '(:a :b))
           (format stream "        for (size_t _i = 0; _i < ~d; _i++) h[_i] = (~a)((int)(_i % ~d) + (~d));~%"
                   total-elems elem-str (if (eq mma-role :a) 5 3) (%cuda-mma-int-offset mma-role elem-str)))
          ((eq mma-role :c)
           (format stream "        for (size_t _i = 0; _i < ~d; _i++) h[_i] = (~a)0;~%"
                   total-elems elem-str))
          (t
           (format stream "        for (size_t _i = 0; _i < ~d; _i++) h[_i] = (~a)_i;~%"
                   total-elems elem-str)))
        (format stream "        CUDA_CHECK(cuMemcpyHtoD(~a, h, ~d * sizeof(~a)));~%"
                ptr-var total-elems elem-str)
        (format stream "        delete[] h;~%")
        (format stream "    }~%")

        ;; ptr
        (push (format nil "~a" ptr-var) arg-names)
        (incf current-idx)

        ;; byte-size
        (format stream "    uint64_t ~a_byte_size = ~dULL;~%" param-name-cpp byte-size)
        (push (format nil "~a_byte_size" param-name-cpp) arg-names)
        (incf current-idx)
        ;; offsets (all zero)

        (loop for k from 0 below rank do
          (format stream "    uint64_t ~a_off~d = 0ULL;~%" param-name-cpp k)
          (push (format nil "~a_off~d" param-name-cpp k) arg-names)
          (incf current-idx))

        ;; strides
        (loop for k from 0 below rank do
          (format stream "    uint64_t ~a_str~d = ~dULL;~%" param-name-cpp k (nth k strides))
          (push (format nil "~a_str~d" param-name-cpp k) arg-names)
          (incf current-idx))

        ;; extents
        (loop for k from 0 below rank do
          (format stream "    uint64_t ~a_ext~d = ~dULL;~%" param-name-cpp k (nth k extents))
          (push (format nil "~a_ext~d" param-name-cpp k) arg-names)
          (incf current-idx))

        ;; length
        (format stream "    uint64_t ~a_length = ~dULL;~%" param-name-cpp total-elems)
        (push (format nil "~a_length" param-name-cpp) arg-names)
        (incf current-idx)
        (setf alloc (list :name      param-name
                          :ptr       ptr-var
                          :count     total-elems
                          :elem-type elem-str
                          :direction param-dir
                          :mma-role  mma-role
                          :mma-16bit (%208-mma-16bit-kind elem-type)   ; endeavour 208
                          :base      param-name-cpp))
        (values current-idx (nreverse arg-names) alloc)))))

(defun %cuda-emit-tensor-arg (stream param param-name param-type param-dir arg-index dispatch-info)
  "Endeavour 208 phase 4 wrapper: under --mma-test, a block matrix or its scales vector (:microfloat in
   the metadata) is emitted by %208-emit-mf-codes-arg / %208-emit-mf-scales-arg; anything else by the
   original."
  (let ((mf (getf param :microfloat)))
    (cond ((and mf *mma-test-dims* (getf mf :scales))
           (%208-emit-mf-codes-arg stream param-name mf arg-index))
          ((and mf *mma-test-dims* (getf mf :scales-of))
           (%208-emit-mf-scales-arg stream param-name mf arg-index))
          (t (%cuda-emit-tensor-arg-base stream param param-name param-type param-dir
                      arg-index dispatch-info)))))

(defun %cuda-emit-soa-arg (stream param param-name arg-index)
  "Endeavour 222: emit the 7 kernel arguments of a soa-vector parameter -- PTR, BYTE_SIZE,
   OFFSET (bytes), START, LENGTH, PITCH, STRIDE -- over ONE device buffer of footprint bytes.
   The harness view is compact (offset 0, start 0, pitch = length = 4, stride 1), also for a
   :strided parameter, as for a tensor.  Every member's field array is filled with 0 .. 3.
   The layout comes from the declared entry's :soa-layout, through the C++ lambda
   NAME_field_start (src/hoist/common.lisp).  Returns (values next-arg-index arg-names alloc)."
  (let* ((plan (soa-param-layout param))
         (n 4)
         (base (substitute #\_ #\- param-name))
         (ptr-var (format nil "~a_ptr" base))
         (fp-var (format nil "~a_footprint" base))
         (arg-names '())
         (idx arg-index))
    (format stream "~%    // soa-vector: ~a (~d members, ~d elements, compact)~%" param-name (length plan) n)
    (%soa-emit-layout-lambda stream base plan)
    (format stream "    const uint64_t ~a = ~a_field_start(~d, ~d);~%" fp-var base (length plan) n)
    (format stream "    CUdeviceptr ~a;~%" ptr-var)
    (format stream "    CUDA_CHECK(cuMemAlloc(&~a, ~a));~%" ptr-var fp-var)
    (format stream "    {~%")
    (format stream "        uint8_t* h = new uint8_t[~a]();~%" fp-var)
    (%soa-emit-fill stream base "h" plan n
                    (lambda (ty) (let ((c (%soa-member-cpp-type (list :type ty))))
                                   (cond ((string-equal c "__half") "__float2half")
                                         ((string-equal c "__nv_bfloat16") "__float2bfloat16")
                                         ;; 225 (BUG 192): a 16-bit member arrives as uint16_t, so
                                         ;; the two cases above never fired and the fill wrote
                                         ;; (uint16_t)_i bit patterns.  Encode it like L0 does.
                                         (t (nth-value 0 (%hoist-16bit-float-codec ty)))))))
    (format stream "        CUDA_CHECK(cuMemcpyHtoD(~a, h, ~a));~%" ptr-var fp-var)
    (format stream "        delete[] h;~%")
    (format stream "    }~%")
    (push ptr-var arg-names) (incf idx)
    (loop for (label value) in `(("byte_size" ,fp-var) ("offset" "0ULL") ("start" "0ULL")
                                 ("length" ,(format nil "~dULL" n)) ("pitch" ,(format nil "~dULL" n))
                                 ("stride" "1ULL"))
          do (format stream "    uint64_t ~a_~a = ~a;~%" base label value)
             (push (format nil "~a_~a" base label) arg-names)
             (incf idx))
    (values idx (nreverse arg-names)
            (list :name param-name :ptr ptr-var :size-var fp-var :elem-type "uint8_t"
                  :direction (getf param :direction) :base base :soa-plan plan :soa-n n))))

(defun %cuda-emit-struct-arg (stream param-name param-type aliases arg-index)
  (let* ((base-type      (%struct-base-type param-type))
         (resolved-base  (resolve-type-alias base-type aliases))
         (struct-def     (%find-struct-def resolved-base))
         (struct-members (cddr struct-def))
         (param-name-cpp (format-cpp-identifier param-name))
         (var-name       (format nil "~a_val" param-name-cpp))
         (struct-type-str (format-cpp-identifier resolved-base)))
    (format stream "~%    // Struct: ~a (~a)~%" param-name struct-type-str)
    (format stream "    ~a ~a;~%" struct-type-str var-name)
    (%struct-emit-fields stream var-name struct-members aliases)
    (values (+ arg-index 1) (list var-name))))

(defun %cuda-emit-record-arg (stream param-name param-type records aliases arg-index)
  (let* ((base-type       (record-base-type param-type))
         (record-def     (find-record-def param-type records))
         (record-members (cddr record-def))
         (param-name-cpp (format-cpp-identifier param-name))
         (var-name       (format nil "~a_val" param-name-cpp))
         (struct-type-str (format-cpp-identifier base-type)))
    (format stream "~%    // Record: ~a (~a, exploded)~%" param-name struct-type-str)
    (format stream "    ~a ~a;~%" struct-type-str var-name)
    (multiple-value-bind (new-idx new-names)
        (%record-field-args stream record-members var-name arg-index records aliases)
      (values new-idx new-names))))

(defun %cuda-emit-scalar-arg (stream param-name param-type arg-index)
  (let* ((type-str (crisp-type-to-cpp-type param-type))
         (param-name-cpp (substitute #\_ #\- param-name)))
    (multiple-value-bind (dvec-base dvec-width) (%dvec-parse param-type)
      (if dvec-base
          (let ((init-str (format nil "{~{~a~^, ~}}"
                                  (loop for i from 0 below dvec-width
                                        collect (+ arg-index 42 i)))))
            (format stream "    ~a ~a_arg = ~a;~%" type-str param-name-cpp init-str))
          (format stream "    ~a ~a_arg = ~d;~%" type-str param-name-cpp (+ arg-index 42))))
    (values (+ arg-index 1) (list (format nil "~a_arg" param-name-cpp)))))




(declaim (ftype (function (t) simple-string) %cuda-tensor-map-data-type))

(defun %cuda-tensor-map-data-type (elem-type)
  "Maps a Crisp element type to the CU_TENSOR_MAP_DATA_TYPE_* enum for cuTensorMapEncodeTiled.
   Endeavour 159: 16-bit operands included -- TMA is descriptor-driven and encodes f16/bf16
   directly."
  (let ((n (string-downcase (string elem-type))))
    (cond ((string= n "float")    "CU_TENSOR_MAP_DATA_TYPE_FLOAT32")
          ((string= n "double")   "CU_TENSOR_MAP_DATA_TYPE_FLOAT64")
          ((string= n "half")     "CU_TENSOR_MAP_DATA_TYPE_FLOAT16")
          ((string= n "bfloat16") "CU_TENSOR_MAP_DATA_TYPE_BFLOAT16")
          ((string= n "char")     "CU_TENSOR_MAP_DATA_TYPE_UINT8")   ; TMA moves bytes; cuda.h has no INT8
          ((member n (quote ("uchar" "unsigned char")) :test (function string=)) "CU_TENSOR_MAP_DATA_TYPE_UINT8")
          (t (error "cuTensorMapEncodeTiled: unsupported element type ~a (need float/double/half/bfloat16)"
                    elem-type)))))

(defun %cuda-emit-tensor-map-encode-base (stream param)
  "Endeavor 137 Phase 2b.3 + 140 Step 3: emit the host cuTensorMapEncodeTiled for a :kind :tensor-map
   descriptor STRAIGHT INTO <name>, the CUtensorMap forward-declared at the descriptor's ABI slot.
   Endeavour 210 (option B): the kernel takes it BY VALUE as a __grid_constant__ parameter, so
   kernelParams[i] = &<name> and there is no device copy (option A's cuMemAlloc + cuMemcpyHtoD).  References the DESCRIBED tensor's
   already-emitted host variables (<d>_ptr, <d>_ext<k>, <d>_str<k>).
     - Swizzle from (getf param :swizzle): :128b -> CU_TENSOR_MAP_SWIZZLE_128B (wgmma), else NONE.
     - Layout: a 128B-swizzle col-major describes (wgmma's B) has K contiguous, so gdim = extents
       in-order and gstride = the outer (N) stride.  Otherwise the row-major reversal (extents reversed,
       gstride = dim-0 stride), matching the nvcc-verified H100 reference.  Gated on :128b so the
       battle-tested 137/138 :none col-major path (symmetric tiles) is untouched.

   Endeavour 208: %cuda-emit-tensor-map-encode (below) wraps this; a block operand's map uses its byte extents."
  (let* ((name      (substitute #\_ #\- (getf param :name)))
         (describes (substitute #\_ #\- (getf param :describes)))
         (rank      (getf param :rank))
         (box       (getf param :box-dims))
         (elem      (getf param :element-type))
         (elem-str  (crisp-type-to-cpp-type elem))
         (dtype     (%cuda-tensor-map-data-type elem))
         (swz-p     (eq (getf param :swizzle) :128b))
         (col-p     (and swz-p (eq (getf param :layout) :col-major)))
         (swz       (if swz-p "CU_TENSOR_MAP_SWIZZLE_128B" "CU_TENSOR_MAP_SWIZZLE_NONE")))
    (format stream "~%    // CUtensorMap descriptor for '~a' (box ~a, swizzle ~a, ~a) — Endeavor 137/140~%"
            describes box swz (if col-p "col-major K-contiguous" "row-major"))
    ;; gdim: col-major swizzle -> in-order (K innermost); else reversed (row-major, last dim innermost).
    (format stream "    uint64_t ~a_gdim[~d] = { ~{~a~^, ~} };~%" name rank
            (if col-p
                (loop for k from 0 below rank collect (format nil "~a_ext~d" describes k))
                (loop for k from (1- rank) downto 0 collect (format nil "~a_ext~d" describes k))))
    ;; gstride: tensorRank-1 entries, in BYTES, of the non-innermost dims.  col-major -> dims
    ;; 1..rank-1 (outer=N=str1); row-major -> dims 0..rank-2 (outer=M=str0).
    (when (> rank 1)
      (format stream "    uint64_t ~a_gstr[~d] = { ~{~a~^, ~} };~%" name (1- rank)
              (if col-p
                  (loop for k from (1- rank) downto 1
                        collect (format nil "~a_str~d * sizeof(~a)" describes k elem-str))
                  (loop for k from (- rank 2) downto 0
                        collect (format nil "~a_str~d * sizeof(~a)" describes k elem-str)))))
    ;; boxDim: tile dims innermost-first (reversed) — correct for both layouts.
    (format stream "    uint32_t ~a_box[~d] = { ~{~a~^, ~} };~%" name rank
            (loop for k from (1- rank) downto 0 collect (nth k box)))
    (format stream "    uint32_t ~a_elstr[~d] = { ~{~a~^, ~} };~%" name rank
            (make-list rank :initial-element 1))
    (format stream "    CUDA_CHECK(cuTensorMapEncodeTiled(&~a, ~a, ~d,~%" name dtype rank)
    (format stream "        (void*)~a_ptr, ~a_gdim, ~a, ~a_box, ~a_elstr,~%"
            describes name (if (> rank 1) (format nil "~a_gstr" name) "nullptr") name name)
    (format stream "        CU_TENSOR_MAP_INTERLEAVE_NONE, ~a,~%" swz)
    (format stream "        CU_TENSOR_MAP_L2_PROMOTION_NONE, CU_TENSOR_MAP_FLOAT_OOB_FILL_NONE));~%")))

(defun %cuda-emit-tensor-map-encode (stream param)
  "Endeavour 208 phase 4 wrapper: a descriptor of a block matrix is encoded over BYTES -- UINT8, the
   K-contiguous extent divided by codes-per-byte (<d>_bext / <d>_bstr) -- so the codes tile's 128-byte
   box is 256 fp4 or 128 fp8 codes.  The original emits it, with the byte variables in place of the
   element ones."
  (let* ((describes (substitute #\_ #\- (or (getf param :describes) "")))
         (blk (assoc describes *208-mf-params* :test #'string=)))
    (if (null blk)
        (%cuda-emit-tensor-map-encode-base stream param)
        (let ((text (with-output-to-string (s)
                      (%cuda-emit-tensor-map-encode-base s param))))
          (format stream "~%    // Endeavour 208: ~a is block codes -- the descriptor is in bytes~a"
                  describes
                  (reduce (lambda (acc pair) (%208-replace-all acc (car pair) (cdr pair)))
                          (list (cons (format nil "~a_ext" describes) (format nil "~a_bext" describes))
                                (cons (format nil "~a_str" describes) (format nil "~a_bstr" describes)))
                          :initial-value text))))))



(defun %emit-kernel-args-base (stream declared-sig aliases records dispatch-info)
  "Emit host-side variable declarations and fill the kernelParams[] array.
   Returns a list of allocation plists for readback.
   Bug 034: resets *cuda-shared-scratch-offset* so each kernel's LOCAL tiles get
   distinct, non-overlapping shared-memory offsets.
   Endeavor 140 (col-major B): pre-scans the sig for swizzle-fed col-major tensors into
   *mma-swizzle-describes* so %cuda-emit-tensor-arg emits K-contiguous strides for wgmma's B."
  ;; Endeavor 140: which tensors feed a :128b + :col-major swizzle descriptor (wgmma's B)?
  ;; Those must be K-contiguous in global memory (the wgmma descriptor reads SMEM directly).
  (setf *mma-swizzle-describes*
        (loop for p in declared-sig
              when (and (eq (getf p :kind) :tensor-map)
                        (eq (getf p :swizzle) :128b)
                        (eq (getf p :layout) :col-major)
                        (getf p :describes))
                collect (string (getf p :describes))))
  (format stream "    // Set up kernel arguments~%")
  (setf *cuda-shared-scratch-offset* 0)
  (let ((arg-index 0)
        (allocations '())
        (arg-names '())
        (deferred-tensor-maps '()))

    (dolist (param declared-sig)
      (let* ((param-name  (getf param :name))
             (raw-type    (getf param :type))
             (param-type  (resolve-type-alias raw-type aliases))
             (param-dir   (getf param :direction))
             (param-as    (getf param :address-space))
             (is-local    (member param-as '(:local "LOCAL" local) :test #'string-equal)))

        (cond
         ;; Endeavor 137: CUtensorMap descriptor -- Endeavour 210: option B, the descriptor ITSELF
         ;; (by value, __grid_constant__), not a device pointer.  Forward-declare it and
         ;; reserve its ABI slot now (it sorts first); the encode is emitted AFTER the loop, once
         ;; the DESCRIBED tensor's host vars (<d>_ptr / <d>_ext / <d>_str) have been emitted.
         ((eq (getf param :kind) :tensor-map)
          (let ((nm (substitute #\_ #\- (getf param :name))))
            (format stream "    CUtensorMap ~a;  // CUtensorMap descriptor, passed BY VALUE (__grid_constant__), encoded below~%" nm)
            (push nm arg-names)
            (incf arg-index)
            (push param deferred-tensor-maps)))

         ;; Endeavour 222: a soa-vector -- before the record branch (see %cuda-emit-soa-arg).
         ((soa-param-layout param)
          (multiple-value-bind (new-idx names alloc)
              (%cuda-emit-soa-arg stream param param-name arg-index)
            (setf arg-index new-idx)
            (setf arg-names (append (reverse names) arg-names))
            (push alloc allocations)))

         ((cell-type-p param-type)
          (multiple-value-bind (new-idx names alloc)
              (%cuda-emit-cell-arg stream param param-name param-type param-dir is-local aliases arg-index)
            (setf arg-index new-idx)
            (setf arg-names (append (reverse names) arg-names))
            (when alloc (push alloc allocations))))

         ((and (tensor-type-p param-type) is-local)
          (multiple-value-bind (new-idx names)
              (%cuda-emit-local-scratch-tensor-arg stream param param-name param-type arg-index)
            (setf arg-index new-idx)
            (setf arg-names (append (reverse names) arg-names))))

         ((and (tensor-type-p param-type) (not is-local) (getf param :size-expr))
          (multiple-value-bind (new-idx names)
              (%cuda-emit-global-scratch-tensor-arg stream param param-name param-type arg-index)
            (setf arg-index new-idx)
            (setf arg-names (append (reverse names) arg-names))))

         ((tensor-type-p param-type)
          (multiple-value-bind (new-idx names alloc)
              (%cuda-emit-tensor-arg stream param param-name param-type param-dir arg-index dispatch-info)
            (setf arg-index new-idx)
            (setf arg-names (append (reverse names) arg-names))
            (when alloc (push alloc allocations))))

         ((struct-type-p param-type)
          (multiple-value-bind (new-idx names)
              (%cuda-emit-struct-arg stream param-name param-type aliases arg-index)
            (setf arg-index new-idx)
            (setf arg-names (append (reverse names) arg-names))))

         ((record-type-p param-type records)
          (multiple-value-bind (new-idx names)
              (%cuda-emit-record-arg stream param-name param-type records aliases arg-index)
            (setf arg-index new-idx)
            (setf arg-names (append (reverse names) arg-names))))

         ((symbolp param-type)
          (multiple-value-bind (new-idx names)
              (%cuda-emit-scalar-arg stream param-name param-type arg-index)
            (setf arg-index new-idx)
            (setf arg-names (append (reverse names) arg-names)))))))

    ;; Endeavor 137: now that every described tensor is allocated, emit the CUtensorMap encodes
    ;; (assigning into the device pointers forward-declared at their ABI slots above).
    (dolist (tm-param (nreverse deferred-tensor-maps))
      (%cuda-emit-tensor-map-encode stream tm-param))

    ;; Build kernelParams[] array
    (let ((ordered-names (nreverse arg-names)))
      (format stream "~%    // Build kernelParams array (~d args)~%" (length ordered-names))
      (format stream "    void* kernelParams[~d] = {~%" (length ordered-names))
      (loop for name in ordered-names
            for i from 0
            do (format stream "        &~a~a~%" name
                       (if (< i (1- (length ordered-names))) "," "")))
      (format stream "    };~%~%"))

    (nreverse allocations)))

;; SPLIT rather than edited in place: emit-kernel-args is ~120 lines with one job to add --
;; seed the cell offset for this kernel.  Threading that into the middle of the base would
;; bury it; a two-line wrapper says exactly what is added and when.  Same shape as the
;; emit-launch wrapper above.  %emit-kernel-args-base still resets
;; *cuda-shared-scratch-offset* itself.
(defun emit-kernel-args-base (stream declared-sig aliases records dispatch-info)
  "BUG 046: seeds *cuda-shared-cell-offset* from %cuda-shared-layout so LOCAL
   cells are laid out ABOVE the scratch tensors rather than on top of the first one.

   Endeavour 208: emit-kernel-args (below) wraps this; it records the block operands first."
  ;; NOTE: no log4cl here on purpose -- the hoister is built as its own application and
  ;; does not depend on log4cl (src/hoist-cuda/main.lisp contains zero log: calls).  The
  ;; layout it chose is visible in the emitted .cu as a `shared offset` comment per param.
  (setf *cuda-shared-cell-offset* (nth-value 1 (%cuda-shared-layout declared-sig aliases)))
  (%emit-kernel-args-base stream declared-sig aliases records dispatch-info))

(defun emit-kernel-args (stream declared-sig aliases records dispatch-info)
  "Endeavour 208 phase 4 wrapper: binds *208-mf-roles* (rank-2 inputs in order -> :a, :b) and
   *208-mf-params*, then the original."
  (let ((*208-mf-roles* (let ((n 0))
                          (loop for p in declared-sig
                                when (and (eql (getf p :rank) 2) (eq (getf p :direction) :in)
                                          (not (eq (getf p :kind) :tensor-map)))
                                  collect (cons (getf p :name) (if (zerop (prog1 n (incf n))) :a :b)))))
        (*208-mf-params* nil))
    (emit-kernel-args-base stream declared-sig aliases records dispatch-info)))



(defun %record-field-args (stream members var-path arg-index records aliases)
  "Recursively emit field initialization for record args.
   Returns (values new-arg-index list-of-arg-names)."
  (let ((idx arg-index)
        (names '()))
    (dolist (member members)
      (let* ((field-sym       (first member))
             (field-type-raw  (second member))
             (field-type      (resolve-type-alias field-type-raw aliases))
             (field-name-cpp  (format-cpp-identifier field-sym))
             (field-path      (format nil "~a.~a" var-path field-name-cpp)))
        (cond
         ((%array-type-p field-type)
          (let* ((elem-type (%array-element-type field-type))
                 (arr-size  (%array-size field-type))
                 (elem-str  (crisp-type-to-cpp-type elem-type)))
            (format stream "    for (int _i = 0; _i < ~a; _i++) ~a[_i] = (~a)_i;~%"
                    arr-size field-path elem-str)
            (loop for i from 0 below arr-size do
              (push (format nil "~a[~d]" field-path i) names)
              (incf idx))))
         ((record-type-p field-type records)
          (let* ((nested-def     (find-record-def field-type records))
                 (nested-members (cddr nested-def)))
            (multiple-value-bind (new-idx new-names)
                (%record-field-args stream nested-members field-path idx records aliases)
              (setf idx new-idx)
              (dolist (n new-names) (push n names)))))
         (t
          (let* ((cpp-type (crisp-type-to-cpp-type field-type))
                 (init-val (cond ((string= cpp-type "float")  "1.0f")
                                 ((string= cpp-type "double") "1.0")
                                 (t "1"))))
            (format stream "    ~a = ~a;~%" field-path init-val)
            (push field-path names)
            (incf idx))))))
    (values idx (nreverse names))))


;;; -----------------------------------------------------------------------
;;; Launch emission
;;; -----------------------------------------------------------------------





;; ======================================================================
;; :derive-from <tensor> + :strategy expansion
;; ======================================================================
;;
;; Design:
;;   :derive-from <SYMBOL>   — single symbol = tensor parameter name.
;;                             Hoist references <symbol>_length at launch.
;;   :derive-from (a b ...)  — list of scalar parameter names.
;;                             Hoist references <a>_arg, etc.
;;
;;   :strategy :strided      — max occupancy via
;;                             cuOccupancyMaxActiveBlocksPerMultiprocessor.
;;                             Ignores tensor length (loop-vector-stride knows
;;                             where to stop via length~).
;;   :strategy :one-thread-per — gridX = ceil(length / block_x)
;;   :strategy :exact        — gridX = ceil(length / block_x) or ceil(length / tile-shape[0]) if present
;;
;; The block size used for occupancy comes from :local-size :set-to N.
;; If :local-size is missing, defaults to 256.

(defun %tensor-length-cpp-var (sym)
  "Convert a tensor parameter symbol to its C++ length variable.
   The CUDA hoist emits 'uint64_t <name>_length = N;' for each tensor param,
   which we reference at dispatch time."
  (format nil "~a_length" (substitute #\_ #\- (string-downcase (symbol-name sym)))))

(defun %normalize-derive-from (raw)
  "Normalize :derive-from value into a list:
     <symbol>           -> (<symbol>)  ;; tensor case
     (sym1 sym2 ...)    -> (sym1 sym2 ...)
     nil                -> nil"
  (cond
    ((null raw) nil)
    ((symbolp raw) (list raw))
    ((consp raw) raw)
    (t nil)))

(defun %derive-from-is-tensor-p (raw)
  "Returns T if :derive-from was supplied as a bare symbol (tensor name)."
  (and raw (symbolp raw)))



(defun %cuda-tensor-extent-cpp-var (sym k)
  "C++ per-dimension extent variable for a tensor parameter: <name>_ext<k>.
   The flat <name>_length that %tensor-length-cpp-var yields carries no shape and so cannot
   size a rank-N grid — dividing it by a tile width is what the old :exact tensor branch did."
  (format nil "~a_ext~d" (substitute #\_ #\- (string-downcase (symbol-name sym))) k))

;; src/hoist-cuda/main.lisp
(defun %cuda-emit-tile-grid (stream derive-from derive-from-is-tensor tile-shape can-stride)
  "Emit gridX/gridY/gridZ covering the output tile grid: ceil(extent[k] / tile[k]) per axis,
   axis k drawn from dimension k of the :derive-from source, then guard against the device's
   maxGridDim.  CAN-STRIDE (i.e. :strided) decides clamp-vs-error; see the header comment."
  (let* ((axis-vars '("gridX" "gridY" "gridZ"))
         (axis-attrs '("CU_DEVICE_ATTRIBUTE_MAX_GRID_DIM_X"
                       "CU_DEVICE_ATTRIBUTE_MAX_GRID_DIM_Y"
                       "CU_DEVICE_ATTRIBUTE_MAX_GRID_DIM_Z"))
         (rank (min (length tile-shape) 3))
         (declared '()))
    (format stream "    // :tile-shape ~a — one block per output tile; axis k <- dimension k.~%"
            tile-shape)
    (dotimes (k 3)
      (let* ((var (nth k axis-vars))
             (tk  (when (< k rank) (or (nth k tile-shape) 1)))
             (src (when (< k rank)
                    (if derive-from-is-tensor
                        (when (first derive-from)
                          (%cuda-tensor-extent-cpp-var (first derive-from) k))
                        (when (nth k derive-from)
                          (%dispatch-sym-to-cpp-var (nth k derive-from)))))))
        (if (and src tk (> tk 0))
            (progn
              (format stream "    unsigned int ~a = (unsigned int)(((unsigned long long)~a + ~d) / ~d);~%"
                      var src (1- tk) tk)
              (format stream "    if (~a < 1) ~a = 1;~%" var var)
              (push (list var (nth k axis-attrs)) declared))
            ;; Axes past the tile-shape rank are a literal 1 — still declared, because
            ;; cuLaunchKernel below references all three unconditionally.
            (format stream "    unsigned int ~a = 1;~%" var))))
    (when declared
      (format stream "    // Device grid limits.  H100: X=2^31-1 but Y/Z=65535, so a tile grid~%")
      (format stream "    // (which scales with the PROBLEM, not the hardware) can genuinely exceed them.~%")
      (dolist (axis (nreverse declared))
        (destructuring-bind (var attr) axis
          (format stream "    { int _lim = 0; cuDeviceGetAttribute(&_lim, ~a, device);~%" attr)
          (format stream "      if (_lim > 0 && ~a > (unsigned int)_lim) {~%" var)
          (if can-stride
              (progn
                (format stream "        std::cerr << \"NOTE: ~a \" << ~a << \" exceeds device limit \" << _lim~%" var var)
                (format stream "                  << \"; clamping — the tile-stride loop covers the rest.\" << std::endl;~%")
                (format stream "        ~a = (unsigned int)_lim;~%" var))
              (progn
                (format stream "        std::cerr << \"ERROR: ~a \" << ~a << \" exceeds device limit \" << _lim~%" var var)
                (format stream "                  << \". :strategy :exact has no stride loop, so clamping would skip\"~%")
                (format stream "                  << \" tiles.  Use :strategy :strided for a problem this large.\" << std::endl;~%")
                (format stream "        return;~%")))
          (format stream "      } }~%"))))))

(defun %cuda-emit-strided-grid (stream block-x block-y occupancy derive-from derive-from-is-tensor
                                shared-bytes compute-units &optional (block-z 1))
  ":strategy :strided -- a grid of max occupancy (cuOccupancyMaxActiveBlocksPerMultiprocessor x SMs),
   optionally derated by :occupancy.  COMPUTE-UNITS, from the hardware profile, replaces the device
   SM query when set.  BLOCK-Z (227, BUG 173) counts in the block size."
  (let ((block-size (* block-x (max 1 block-y) (max 1 block-z)))
        (ratio (cond ((null occupancy) 1.0)
                     ((numberp occupancy) (float occupancy))
                     (t 1.0))))
    (format stream "    // Strategy: :strided — max occupancy via cuOccupancyMaxActiveBlocksPerMultiprocessor~%")
    (when derive-from-is-tensor
      (format stream "    // derive-from tensor '~a' (length=~a) used for check-thread-bounds; grid uses occupancy~%"
              (first derive-from) (%tensor-length-cpp-var (first derive-from))))
    (format stream "    int _blocksPerSM;~%")
    (format stream "    CUDA_CHECK(cuOccupancyMaxActiveBlocksPerMultiprocessor(&_blocksPerSM, kernel, ~d, ~a));~%"
            block-size shared-bytes)
    (if compute-units
        (progn
          (format stream "    // Hardware profile active: :compute-units overrides the device SM query~%")
          (format stream "    int _numSMs = ~d;~%" compute-units))
        (progn
          (format stream "    int _numSMs;~%")
          (format stream "    CUDA_CHECK(cuDeviceGetAttribute(&_numSMs, CU_DEVICE_ATTRIBUTE_MULTIPROCESSOR_COUNT, device));~%")))
    (if (= ratio 1.0)
        (format stream "    unsigned int gridX = (unsigned int)(_blocksPerSM * _numSMs);~%")
        (progn
          (format stream "    // :occupancy ~a — user-requested derate from max~%" occupancy)
          (format stream "    unsigned int gridX = (unsigned int)((_blocksPerSM * _numSMs) * ~f);~%" ratio)
          (format stream "    if (gridX < 1) gridX = 1;~%")))
    (format stream "    unsigned int gridY = 1, gridZ = 1;~%")))

(defun %cuda-emit-fixed-grid (stream set-to block-x)
  ":set-to INTEGER -- a fixed 1-D grid of SET-TO threads, in blocks of BLOCK-X."
  (let ((grid-x (if (> block-x 1)
                    (format nil "(~a + ~a) / ~a" set-to (1- block-x) block-x)
                    (format nil "~a" set-to))))
    (format stream "    unsigned int gridX = ~a, gridY = 1, gridZ = 1;~%" grid-x)))

(defun %cuda-emit-exact-grid (stream derive-from derive-from-is-tensor tile-shape block-x block-y
                              &optional (block-z 1))
  ":strategy :exact with :derive-from -- ceil(extent / tile) per axis: from a tensor's length, or from up
   to three scalar parameters.  The tile is :tile-shape when declared, else the block.
   227 (BUG 173): the third axis used to be dropped (gridZ = 1)."
  (if derive-from-is-tensor
      ;; Tensor-derived exact: gridX = ceil(<tensor>_length / tx)
      (let ((tx (if tile-shape (or (first tile-shape) 1) block-x))
            (tensor-var (%tensor-length-cpp-var (first derive-from))))
        (format stream "    unsigned int gridX = ((unsigned int)~a + ~d) / ~d;~%"
                tensor-var (1- tx) tx)
        (format stream "    unsigned int gridY = 1, gridZ = 1;~%"))
      ;; Scalar list exact
      (let ((d0 (first derive-from))
            (d1 (second derive-from))
            (d2 (third derive-from))
            (tx (if tile-shape (or (first tile-shape) 1) block-x))
            (ty (if tile-shape (or (second tile-shape) 1) (if (> block-y 1) block-y 1)))
            (tz (if tile-shape (or (third tile-shape) 1) (max 1 block-z))))
        (when d0
          (format stream "    unsigned int gridX = ((unsigned int)~a + ~a) / ~a;~%"
                  (%dispatch-sym-to-cpp-var d0) (1- tx) tx))
        (when d1
          (format stream "    unsigned int gridY = ((unsigned int)~a + ~a) / ~a;~%"
                  (%dispatch-sym-to-cpp-var d1) (1- ty) ty))
        (unless d0 (format stream "    unsigned int gridX = 1;~%"))
        (unless d1 (format stream "    unsigned int gridY = 1;~%"))
        (if d2
            (format stream "    unsigned int gridZ = ((unsigned int)~a + ~a) / ~a;~%"
                    (%dispatch-sym-to-cpp-var d2) (1- tz) tz)
            (format stream "    unsigned int gridZ = 1;~%")))))

(defun %cuda-emit-one-thread-per-grid (stream derive-from block-x)
  ":strategy :one-thread-per (or the unstated default) with :derive-from TENSOR -- one thread per element
   of the tensor, in blocks of BLOCK-X."
  (let ((tensor-var (%tensor-length-cpp-var (first derive-from))))
    (format stream "    // Strategy: :one-thread-per from tensor ~a~%" (first derive-from))
    (if (> block-x 1)
        (format stream "    unsigned int gridX = ((unsigned int)~a + ~d) / ~d;~%"
                tensor-var (1- block-x) block-x)
        (format stream "    unsigned int gridX = (unsigned int)~a;~%" tensor-var))
    (format stream "    unsigned int gridY = 1, gridZ = 1;~%")))

(defun %cuda-emit-dims-grid (stream set-to derive-from block-x block-y &optional (block-z 1))
  ":set-to LIST, or :derive-from a list of SCALAR parameters -- a 1-3-D grid, each axis ceil(dim / block)
   where a dim is an integer or a parameter.  227 (BUG 173): the z axis used to be dropped (gridZ = 1)."
  (let* ((dims (cond ((consp set-to) set-to)
                     (derive-from derive-from)
                     (t nil)))
         (d0 (first dims))
         (d1 (second dims))
         (d2 (third dims)))
    (flet ((dim-gc (dim local-val)
             (cond
               ((null dim) "1")
               ((integerp dim)
                (if (> local-val 1)
                    (format nil "(~a + ~a) / ~a" dim (1- local-val) local-val)
                    (format nil "~a" dim)))
               ((symbolp dim)
                (let ((v (%dispatch-sym-to-cpp-var dim)))
                  (if (> local-val 1)
                      (format nil "((unsigned int)~a + ~a) / ~a" v (1- local-val) local-val)
                      (format nil "(unsigned int)~a" v))))
               (t "1"))))
      (format stream "    unsigned int gridX = ~a, gridY = ~a, gridZ = ~a;~%"
              (dim-gc d0 block-x)
              (dim-gc d1 (if (> block-y 1) block-y 1))
              (dim-gc d2 (max 1 block-z))))))

(defun %cuda-emit-launch-lambda (stream block-x block-y shared-bytes &optional (block-z 1))
  "The launch itself: an `_crisp_launch` lambda over the final gridX/gridY/gridZ, called once for the
   correctness readback that follows.  emit-launch anchors its cluster-grid fix-up on this lambda's
   first line, so it must stay the first thing after ALL grid computation.  (The lambda also served
   the --mma-bench timed relaunch loop, retired 2026-10-16.)

   BUG 135: a failed launch is fatal.  The lambda returns the result and CUDA_CHECK ends the program.
   It used to print to stderr and carry on, so the harness reported success and compared buffers
   nothing had written.  cuCtxSynchronize does not report a launch that never happened."
  (format stream "    auto _crisp_launch = [&]() {~%")
  (format stream "      return cuLaunchKernel(kernel,~%")
  (format stream "          gridX, gridY, gridZ,~%")
  (format stream "          ~a, ~a, ~a,~%" block-x block-y block-z)
  (format stream "          ~a, 0,~%" shared-bytes)
  (format stream "          kernelParams, nullptr);~%")
  (format stream "    };~%")
  (format stream "    CUresult _crisp_launch_result = _crisp_launch();~%")
  (format stream "    if (_crisp_launch_result == CUDA_ERROR_LAUNCH_OUT_OF_RESOURCES) {~%")
  (format stream "        std::cerr << \"This kernel needs more registers per thread than one workgroup can have.  \"~%")
  (format stream "                  << \"Fix its workgroup size with (local-size :set-to N), or set (declare (max-registers N)).\" << std::endl;~%")
  (format stream "    }~%")
  (format stream "    CUDA_CHECK(_crisp_launch_result);~%~%"))

(defun %emit-launch-base (stream dispatch-info shared-bytes &optional compute-units)
  "Emit cuLaunchKernel call with grid/block dims from dispatch-info.
   Supports:
     :strategy :strided        — max occupancy (cuOccupancyMaxActiveBlocksPerMultiprocessor)
     :strategy :one-thread-per — grid sized to derive-from source
     :strategy :exact          — grid sized via derive-from / local-size (or tile-shape if present)
     :set-to integer/list      — fixed grid
   And :derive-from can be a single tensor symbol (uses <name>_length) or a list
   of scalar parameter names (uses <name>_arg).
   COMPUTE-UNITS, when non-NIL, is the active hardware profile's :compute-units;
   the :strided strategy then uses that fixed SM count instead of querying the
   device (CU_DEVICE_ATTRIBUTE_MULTIPROCESSOR_COUNT), so a shrunken profile takes
   effect host-side.
   Endeavor 140 (dynamic-SMEM opt-in): a kernel needing >48KB SMEM (n128-pipe, n256, wgmma
   big-tile, ...) must cuFuncSetAttribute MAX_DYNAMIC_SHARED_SIZE_BYTES or the launch silently
   fails (CUDA_ERROR_INVALID_VALUE).
   Each strategy's grid is emitted by its own %CUDA-EMIT-*-GRID (refactor-oct, 2026-10-16)."
  ;; sm_90 reserves ~1KB of the 48KB default, so even exactly-48KB (49152) dynamic SMEM needs the
  ;; opt-in; n64-pipe (32768) launches fine without it, so 32768 is the safe cutoff.  Emitted
  ;; before the grid/launch code so the attribute is set prior to cuLaunchKernel.
  (when (and shared-bytes (> shared-bytes 32768))
    (format stream "    CUDA_CHECK(cuFuncSetAttribute(kernel, CU_FUNC_ATTRIBUTE_MAX_DYNAMIC_SHARED_SIZE_BYTES, ~d));~%"
            shared-bytes))
  (let* ((global-decl     (when dispatch-info (getf dispatch-info :global-size)))
         (local-decl      (when dispatch-info (getf dispatch-info :local-size)))
         (num-groups-decl (when dispatch-info (getf dispatch-info :num-groups)))

         (ls-rest    (when local-decl (cdr local-decl)))
         (ls-set-to  (when ls-rest (getf ls-rest :set-to)))
         (block-x    (cond ((integerp ls-set-to) ls-set-to)
                           ((and (consp ls-set-to) (first ls-set-to)) (first ls-set-to))
                           (t 1)))
         (block-y    (cond ((and (consp ls-set-to) (second ls-set-to)) (second ls-set-to))
                           (t 1)))
         ;; 227 (BUG 173): the block's z extent -- the launch hard-coded 1.
         (block-z    (cond ((and (consp ls-set-to) (third ls-set-to)) (third ls-set-to))
                           (t 1)))

         (dispatch-decl (or global-decl num-groups-decl))
         (disp-rest  (when dispatch-decl (cdr dispatch-decl)))
         (set-to     (when disp-rest (getf disp-rest :set-to)))
         (raw-derive-from (when disp-rest (getf disp-rest :derive-from)))
         (derive-from-is-tensor (%derive-from-is-tensor-p raw-derive-from))
         (derive-from (%normalize-derive-from raw-derive-from))
         (strategy    (when disp-rest (getf disp-rest :strategy)))
         (strat-name  (when strategy (symbol-name strategy)))
         (is-strided  (and strat-name (string-equal strat-name "STRIDED")))
         (is-exact    (and strat-name (string-equal strat-name "EXACT")))
         (is-one-thread-per (or (and strat-name (string-equal strat-name "ONE-THREAD-PER"))
                                ;; default when :derive-from is present without explicit strategy
                                (and (null strat-name) derive-from)))
         (tile-shape  (when disp-rest (getf disp-rest :tile-shape)))
         ;; :occupancy <ratio> — manual derating for :strided (default 1.0)
         (occupancy   (when disp-rest (getf disp-rest :occupancy))))

    (format stream "    // Launch kernel~%")

    (cond
      ;; --- :tile-shape — rank-N tile grid (Endeavor 143; ported from the L0 hoist) ---
      ;; Must precede :strided.  A 1-D grid under an N-D tile-stride loop does not merely
      ;; under-dispatch, it SERIALIZES the missing axes (measured 7.6x on Intel BMG).
      ((and tile-shape derive-from (or is-strided is-exact))
       (%cuda-emit-tile-grid stream derive-from derive-from-is-tensor tile-shape is-strided))
      (is-strided
       (%cuda-emit-strided-grid stream block-x block-y occupancy derive-from derive-from-is-tensor
                                shared-bytes compute-units block-z))
      ((and (not is-exact) (integerp set-to))
       (%cuda-emit-fixed-grid stream set-to block-x))
      (is-exact
       (%cuda-emit-exact-grid stream derive-from derive-from-is-tensor tile-shape block-x block-y
                              block-z))
      ((and is-one-thread-per derive-from-is-tensor)
       (%cuda-emit-one-thread-per-grid stream derive-from block-x))
      ((or (consp set-to) derive-from)
       (%cuda-emit-dims-grid stream set-to derive-from block-x block-y block-z))
      ;; --- Default fallback ---
      (t
       (format stream "    unsigned int gridX = 1, gridY = 1, gridZ = 1;~%")))

    (%cuda-emit-launch-lambda stream block-x block-y shared-bytes block-z)))

;; ---------------------------------------------------------------------------------------------------------
;;; Endeavor 152 rung 04 — clustered launch in the CUDA hoist
;;;
;;; WHAT THIS DOES *NOT* DO, and why.  It does not switch to cuLaunchKernelEx.
;;; Crisp bakes the cluster shape into the PTX (.reqnctapercluster, emitted by
;;; %apply-cluster-dims-attribute), so the size is COMPILE-TIME FIXED -- which is
;;; precisely the case a plain launch handles, and the reason CUDA C++ offers
;;; __cluster_dims__ alongside the ordinary <<<>>> syntax.  cuLaunchKernelEx with
;;; CU_LAUNCH_ATTRIBUTE_CLUSTER_DIMENSION is for setting the shape DYNAMICALLY at
;;; launch, which we deliberately do not support (there is no :derive-from).
;;;
;;;   *** ASSUMPTION TO VERIFY ON THE POD (rung 04). ***  If a .reqnctapercluster
;;;   kernel in fact requires cuLaunchKernelEx, the launch fails LOUDLY with
;;;   CUDA_ERROR_INVALID_CLUSTER_SIZE rather than silently mis-running, so this is a
;;;   safe thing to be wrong about -- but it is an assumption, not a measurement.
;;;
;;; WHAT IT DOES DO: enforce grid divisibility, which IS measured.  The driver
;;; rejects a non-divisible grid per axis with CUDA_ERROR_INVALID_CLUSTER_SIZE
;;; (H100 PCIe, CUDA 12.4 -- see 00-verification-findings.md).  So something must
;;; happen, and the two strategies must differ:
;;;   :strided -- PAD up.  The tile-stride loop covers every tile, so the surplus
;;;               blocks simply find nothing to claim and exit.
;;;   :exact   -- ERROR.  No stride loop: padding would launch blocks with no tile,
;;;               truncating would skip tiles.  Neither is acceptable.
;;;
;;; The grid fix-up is INJECTED into emit-launch's output rather than emit-launch
;;; being copied.  emit-launch is 208 lines with one caller; transcribing it into an
;;; overlay to add ten lines in the middle is a worse risk than a documented,
;;; single-anchor text insertion in what is already a C++ *text generator*.  The
;;; anchor is the sole `unsigned int gridX = ` line every strategy branch emits.

;;; Endeavor 152 rung 04/11 (fix) — inject AFTER the grid is final, not after gridX
;;;
;;; FOUND ON METAL.  The first cut anchored on `unsigned int gridX = `, which is wrong
;;; twice over and each way was invisible locally:
;;;
;;;  1. The TILE-SHAPE dispatch path declares the axes on SEPARATE lines --
;;;         unsigned int gridX = ...;   <- anchor matched here
;;;         unsigned int gridY = ...;   <- declared AFTER the injected block
;;;         unsigned int gridZ = 1;
;;;     so the emitted C++ referenced gridY/gridZ before they existed:
;;;         error: identifier "gridY" is undefined
;;;     The :set-to path declares all three on ONE line, which is why rung 04 passed on
;;;     the H100 and rung 11 did not.
;;;
;;;  2. Even where all three existed, the injection preceded the DEVICE GRID LIMIT
;;;     clamping, which lowers gridX toward maxGridDimX -- and a clamp applied after a
;;;     divisibility pad can BREAK the divisibility again.  That one would not have been a
;;;     compile error; it would have been an intermittent CUDA_ERROR_INVALID_CLUSTER_SIZE
;;;     on large problems only.
;;;
;;; Both fixed by moving the anchor to `auto _crisp_launch`, the lambda every strategy
;;; emits once, immediately after ALL grid computation and immediately before the launch
;;; that consumes it.  Injecting BEFORE that line means the reconciliation always sees the
;;; final values of all three axes.
;;;
;;; WHY LOCAL TESTING MISSED IT: there is no nvcc on the dev box, so every TEST-HOIST[CUDA]
;;; spec SKIPs.  The broken .cu WAS generated locally and I read it -- but I checked only
;;; that the block appeared, not that the identifiers it referenced were in scope yet.
;;; Generating C++ and reading it is not the same as compiling it.
;;; =====================================================================

;; the wrapper: injects the cluster grid reconciliation into the base's output.
(defun emit-launch (stream dispatch-info shared-bytes &optional compute-units kernel-name)
  "Endeavor 152: renders %emit-launch-base to a string and injects the
   cluster grid reconciliation immediately BEFORE the launch lambda -- i.e. after every strategy
   has finished computing gridX/gridY/gridZ and after the device-limit clamping, so the
   reconciliation is the last word on the grid.

   Endeavour 181: the :match-num-workgroups scratch blocks (*cuda-deferred-scratch*) are injected at the
   same anchor, AFTER the fix-up, so they size from the grid that is actually launched."
  (let* ((body (with-output-to-string (s)
                 (%emit-launch-base s dispatch-info shared-bytes compute-units)))
         (fixup (%cuda-cluster-grid-fixup-string dispatch-info))
         (scratch (format nil "~{~a~}" (reverse *cuda-deferred-scratch*)))
         (inject (concatenate 'string fixup scratch)))
    (setf *cuda-deferred-scratch* '())
    (if (string= inject "")
        (write-string body stream)
        ;; Anchor: the launch lambda, emitted exactly once by every path.  If it ever moves we
        ;; must NOT silently drop the injection -- a clustered kernel would launch with an
        ;; unreconciled grid, and a :match-num-workgroups buffer would never be allocated.
        (let ((pos (search "auto _crisp_launch" body)))
          (cond
            ((and (null pos) (string/= scratch ""))
             ;; An unallocated buffer is a crash on the device, not a degraded launch -- refuse.
             (error "Endeavour 181: could not find the _crisp_launch anchor in emit-launch output for kernel ~a, so its :match-num-workgroups scratch cannot be allocated."
                    kernel-name))
            ((null pos)
             (warn "Endeavor 152: could not find the _crisp_launch anchor in emit-launch output for kernel ~a; cluster grid reconciliation NOT emitted."
                   kernel-name)
             (write-string body stream))
            (t
             ;; Back up to the start of that line so the injected block is not spliced into it.
             (let ((line-start (let ((nl (position #\Newline body :end pos :from-end t)))
                                 (if nl (1+ nl) 0))))
               (write-string body stream :end line-start)
               (write-string inject stream)
               (write-string body stream :start line-start))))))))


;;; -----------------------------------------------------------------------
;;; Readback and output printing
;;; -----------------------------------------------------------------------


;;;; ----------------------------------------------------------------------
;;;; Endeavour 204 -- integer MMA reference
;;;; See tests/spec/204-integer-mma/integer-mma.md.
;;;; ----------------------------------------------------------------------

(defun %cuda-mma-int-offset (role elem-str)
  "Added to an integer operand's fill, so the values can expose a wrong sign.  CHAR straddles zero and
   UCHAR sits above 127.  The same values as the L0 harness's %l0-mma-int-offset."
  (cond ((string-equal elem-str "char") (if (eq role :a) -2 -1))
        ((string-equal elem-str "unsigned char") 200)
        (t 0)))

(defun %cuda-emit-mma-reference-base (stream allocations)
  "Emit a stride-agnostic host reference C = A.B (copy A/B/C back to host, compare).

   Endeavour 165: the reference follows the kernel's ELEMENT TYPE instead of being emitted in
   float throughout.  Against an fp64 kernel the old form read 8-byte buffers as 4-byte floats,
   so MMA_WRONG would have been a statement about the HARNESS, not the kernel -- and would have
   burned a GPU rental to say nothing.

   :elem-type is already on every allocation as a C++ type string; emit-readback beside this
   function has always used it.  Only this reference hardcoded float.

   THE TOLERANCE FOLLOWS THE TYPE, which is the whole point at 64 bits.  tf32 keeps 1e-2 relative
   because tf32 carries ~10 mantissa bits.  fp64 gets 1e-10 -- tight enough that a path which
   silently computed in single precision FAILS, the same discriminating property the endeavour's
   benchmark oracle has.  Run at tf32's tolerance an fp64 check would pass on an fp32 result and
   tell us nothing.

   Float emission is byte-identical to before.

   Endeavour 208: %cuda-emit-mma-reference (below) wraps this; a block-scaled kernel gets its own reference."
  (destructuring-bind (m n k) *mma-test-dims*
    (let ((a (find :a allocations :key (lambda (x) (getf x :mma-role))))
          (b (find :b allocations :key (lambda (x) (getf x :mma-role))))
          (c (find :c allocations :key (lambda (x) (getf x :mma-role)))))
      (when (and a b c)
        (let* ((ab (getf a :base)) (ac (getf a :count)) (at (or (getf a :elem-type) "float"))
               (bb (getf b :base)) (bc (getf b :count)) (bt (or (getf b :elem-type) "float"))
               (cb (getf c :base)) (cc (getf c :count)) (ct (or (getf c :elem-type) "float"))
               (doublep (string= ct "double"))
               (narrowp (and (member ct (quote ("char" "unsigned char")) :test (function string-equal)) t))
               (intp (and (or narrowp (member ct (quote ("int" "unsigned int")) :test (function string-equal))) t))
               ;; The accumulator is the OUTPUT's type: that is what the kernel actually
               ;; produced and what we are checking.
               ;; Endeavour 208: a 16-bit C is decoded and compared in float.
               (acct    (cond (narrowp "int") ((getf c :mma-16bit) "float") (t ct)))
               (zero    (cond (intp "0") (doublep "0.0") (t "0.0f")))
               (rel     (cond (intp "0") (doublep "1e-10") (t "1e-2f")))
               (abs     (cond (intp "0") (doublep "1e-12") (t "1e-3f")))
               (scale-suffix (if doublep "" "f")))
          (format stream "~%    // Endeavor 134: MMA host reference C = A.B (stride-agnostic)~%")
          (format stream "    // Endeavour 165: element type ~a, tolerance ~a rel / ~a abs~%" ct rel abs)
          (format stream "    {~%")
          (format stream "      ~a* ~a_h = new ~a[~d]; CUDA_CHECK(cuMemcpyDtoH(~a_h, ~a_ptr, ~d * sizeof(~a)));~%" at ab at ac ab ab ac at)
          (format stream "      ~a* ~a_h = new ~a[~d]; CUDA_CHECK(cuMemcpyDtoH(~a_h, ~a_ptr, ~d * sizeof(~a)));~%" bt bb bt bc bb bb bc bt)
          (format stream "      ~a* ~a_h = new ~a[~d]; CUDA_CHECK(cuMemcpyDtoH(~a_h, ~a_ptr, ~d * sizeof(~a)));~%" ct cb ct cc cb cb cc ct)
          ;; OpenMP-parallel: this O(N^3) host C=A.B check dominated the large-size sweep (68
          ;; GFLOP at 4096 = minutes single-threaded).  reduction(+:mma_bad) avoids data races;
          ;; the pragma is a harmless no-op if the harness is built without -fopenmp.
          ;; Endeavour 208: a 16-bit A / B is decoded before it is multiplied.
          (when (getf a :mma-16bit)
            (%208-emit-16bit-decoder stream (getf a :mma-16bit)))
          (when (getf c :mma-16bit)
            (%208-emit-16bit-decoder-named stream (getf c :mma-16bit) "crisp_dec_c"))
          (format stream "      uint64_t mma_bad = 0;~%")
          (format stream "      #pragma omp parallel for schedule(static) reduction(+:mma_bad)~%")
          (format stream "      for (uint64_t i = 0; i < ~dULL; i++) for (uint64_t j = 0; j < ~dULL; j++) {~%" m n)
          (format stream "        ~a acc = ~a;~%" acct zero)
          (format stream "        for (uint64_t kk = 0; kk < ~dULL; kk++)~%" k)
          (if (getf a :mma-16bit)
              (format stream "            acc += crisp_dec(~a_h[i*~a_str0 + kk*~a_str1]) * crisp_dec(~a_h[kk*~a_str0 + j*~a_str1]);~%" ab ab ab bb bb bb)
              (format stream "            acc += ~a_h[i*~a_str0 + kk*~a_str1] * ~a_h[kk*~a_str0 + j*~a_str1];~%" ab ab ab bb bb bb))
          (when (/= *mma-scale* 1)
            (format stream "        acc = acc * ~d.0~a;   // --mma-scale (MMA fired ~d times per fragment)~%"
                    *mma-scale* scale-suffix *mma-scale*))
          (when narrowp
            (multiple-value-bind (lo hi) (if (string-equal ct "char") (values -128 127) (values 0 255))
              (format stream "        if (acc < ~d) acc = ~d; if (acc > ~d) acc = ~d;~%" lo lo hi hi)))
          (if (getf c :mma-16bit)
              (format stream "        float got = crisp_dec_c(~a_h[i*~a_str0 + j*~a_str1]);~%" cb cb cb)
              (format stream "        ~a got = ~a_h[i*~a_str0 + j*~a_str1];~%" acct cb cb cb))
          (format stream "        ~a d = got - acc; if (d < 0) d = -d;~%" acct)
          (format stream "        if (d > ~a * (acc < 0 ? -acc : acc) + ~a) mma_bad++;~%" rel abs)
          (format stream "      }~%")
          (format stream "      std::cout << (mma_bad == 0 ? \"MMA_CORRECT\" : \"MMA_WRONG\");~%")
          (format stream "      if (mma_bad) std::cout << \" (\" << mma_bad << \" mismatches)\";~%")
          (format stream "      std::cout << std::endl;~%")
          (format stream "      delete[] ~a_h; delete[] ~a_h; delete[] ~a_h;~%" ab bb cb)
          (format stream "    }~%"))))))

(defun %cuda-emit-mma-reference (stream allocations)
  "Endeavour 208 phase 4 wrapper: with block-matrix operands, the reference is
     C[i][j] = sum_k (dec(A[i][k]) * sA(i, k/vec)) * (dec(B[k][j]) * sB(j, k/vec))
   with the scales read through the :blocked-128x4 layout, compared in float with a tolerance of 1e-3
   of the sum of |terms| (the products are exact; only the summation order may differ).  Anything
   else goes to the original."
  (let ((a (find :a allocations :key (lambda (x) (getf x :mma-role))))
        (b (find :b allocations :key (lambda (x) (getf x :mma-role))))
        (c (find :c allocations :key (lambda (x) (getf x :mma-role)))))
    (if (not (and a b c (getf a :microfloat) (getf b :microfloat)))
        (%cuda-emit-mma-reference-base stream allocations)
        (let* ((sa (find (getf a :name) allocations :key (lambda (x) (getf x :mf-scales-of)) :test #'equal))
               (sb (find (getf b :name) allocations :key (lambda (x) (getf x :mf-scales-of)) :test #'equal))
               (mf (getf a :microfloat))
               (vec (getf mf :vec))
               (sdec (if (string-equal (getf mf :scale) "fp8-e8m0") "mf_e8m0" "mf_e4m3")))
          (unless (and sa sb)
            (error "208 harness: block operands ~a / ~a need their scales vectors (scale-layout declares)" (getf a :name) (getf b :name)))
          (destructuring-bind (m n k) *mma-test-dims*
            (format stream "~%    // Endeavour 208: block-scaled host reference (~a, scales per ~a, :blocked-128x4)~%" (getf mf :block) vec)
            (format stream "    {~%")
            (dolist (x (list a sa b sb c))
              (let ((ty (if (eq x c) (or (getf c :elem-type) "float") "unsigned char")))
                (format stream "      ~a* ~a_h = new ~a[~d]; CUDA_CHECK(cuMemcpyDtoH(~a_h, ~a_ptr, ~d * sizeof(~a)));~%"
                        ty (getf x :base) ty (getf x :count) (getf x :base) (getf x :base) (getf x :count) ty)))
            (%208-emit-mf-decoders stream)
            (format stream "      uint64_t mma_bad = 0;~%")
            (format stream "      #pragma omp parallel for schedule(static) reduction(+:mma_bad)~%")
            (format stream "      for (uint64_t i = 0; i < ~dULL; i++) for (uint64_t j = 0; j < ~dULL; j++) {~%" m n)
            (format stream "        double acc = 0.0, mag = 0.0;~%")
            (format stream "        for (uint64_t kk = 0; kk < ~dULL; kk++) {~%" k)
            (format stream "          double t = (double)~a * ~a(~a_h[mf_blk(i, kk / ~d, ~dULL)]) * (double)~a * ~a(~a_h[mf_blk(j, kk / ~d, ~dULL)]);~%"
                    (%208-mf-elem-expr a "i" "kk") sdec (getf sa :base) vec (getf sa :mf-katoms)
                    (%208-mf-elem-expr b "kk" "j") sdec (getf sb :base) vec (getf sb :mf-katoms))
            (format stream "          acc += t; mag += t < 0 ? -t : t;~%        }~%")
            (format stream "        double got = ~a_h[i*~a_str0 + j*~a_str1];~%" (getf c :base) (getf c :base) (getf c :base))
            (format stream "        double d = got - acc; if (d < 0) d = -d;~%")
            (format stream "        if (d > 1e-3 * mag + 1e-6) { if (mma_bad < 4) printf(\"  C[%llu][%llu] = %g, expected %g\\n\", (unsigned long long)i, (unsigned long long)j, got, acc); mma_bad++; }~%")
            (format stream "      }~%")
            (format stream "      std::cout << (mma_bad == 0 ? \"MMA_CORRECT\" : \"MMA_WRONG\");~%")
            (format stream "      if (mma_bad) std::cout << \" (\" << mma_bad << \" mismatches)\";~%")
            (format stream "      std::cout << std::endl;~%")
            (format stream "      printf(\"  C[0][0] = %g, C[~d][~d] = %g\\n\", (double)~a_h[0], (double)~a_h[(~dULL)*~a_str0 + (~dULL)*~a_str1]);~%"
                    (1- m) (1- n) (getf c :base) (getf c :base) (1- m) (getf c :base) (1- n) (getf c :base))
            (format stream "      delete[] ~a_h; delete[] ~a_h; delete[] ~a_h; delete[] ~a_h; delete[] ~a_h;~%"
                    (getf a :base) (getf sa :base) (getf b :base) (getf sb :base) (getf c :base))
            (format stream "    }~%"))))))


;;;; ----------------------------------------------------------------------
;;;; Endeavour 205 -- printing quantized buffers
;;;; See tests/spec/205-quantized-integers/quantized-integers-205.md.
;;;; ----------------------------------------------------------------------

(defun %cuda-print-prefix (elem-type)
  "Unary + for an 8-bit element, so C++ prints a number rather than a raw byte.  Empty otherwise."
  (if (member (string elem-type) (quote ("char" "unsigned char" "uchar" "CHAR" "UCHAR")) :test (function string-equal))
      "+"
      ""))

(defun emit-readback (stream allocations)
  "Emit cuMemcpyDtoH and print buffer contents.  Endeavor 134: appends host-reference C=A·B.
   Endeavour 193: first the log (if the module logs) and the die report (if it can die) -- the kernel
   has synchronised."
  (when *193-log-sites*
    (%193-cuda-emit-log-report stream))
  (when *193-die-sites*
    (%193-cuda-emit-die-report stream))
  (format stream "    // Read back and print output buffers~%")
  (dolist (alloc allocations)
    (let ((name      (getf alloc :name))
          (ptr       (getf alloc :ptr))
          (count     (getf alloc :count))
          (size-var  (getf alloc :size-var))
          (elem-type (getf alloc :elem-type)))
      (if (getf alloc :soa-plan)
       ;; Endeavour 222: a soa-vector prints one line per member, BUFFER name.member: ...
       (progn
        (format stream "    {~%")
        (format stream "        uint8_t* h = new uint8_t[~a];~%" size-var)
        (format stream "        CUDA_CHECK(cuMemcpyDtoH(h, ~a, ~a));~%" ptr size-var)
        (%soa-emit-print stream (getf alloc :base) "h" (getf alloc :soa-plan) (getf alloc :soa-n)
                         ;; 225 (BUG 192): a 16-bit member prints through its decoder
                         name (lambda (ty) (or (nth-value 1 (%hoist-16bit-float-codec ty))
                                               (%cuda-print-prefix (%soa-member-cpp-type (list :type ty))))))
        (format stream "        delete[] h;~%")
        (format stream "    }~%"))
      (let ((n (or count size-var)))
        (format stream "    {~%")
        (format stream "        ~a* h = new ~a[~a];~%" elem-type elem-type n)
        (format stream "        CUDA_CHECK(cuMemcpyDtoH(h, ~a, ~a * sizeof(~a)));~%" ptr n elem-type)
        (format stream "        std::cout << \"BUFFER ~a: \";~%" name)
        (format stream "        for (size_t i = 0; i < (size_t)~a; i++) {~%" n)
        (format stream "            std::cout << ~ah[i] << (i == (size_t)~a - 1 ? \"\" : \" \");~%" (%cuda-print-prefix elem-type) n)
        (format stream "        }~%")
        (format stream "        std::cout << std::endl;~%")
        (format stream "        delete[] h;~%")
        (format stream "    }~%")))))
  (when *mma-test-dims*
    (%cuda-emit-mma-reference stream allocations))
  (format stream "~%"))

(defun %193-cuda-emit-die-report (stream)
  "Endeavour 193.  C++ that reads the die record and prints the DIE line from the site table."
  (let ((record (getf *193-die-sites* :record))
        (sites (getf *193-die-sites* :sites)))
    (format stream "    {   // Endeavour 193: the die record (~d site~:p)~%" (length sites))
    (format stream "        CUdeviceptr _dieRecDev = 0; size_t _dieRecSize = 0;~%")
    (format stream "        if (cuModuleGetGlobal(&_dieRecDev, &_dieRecSize, module, \"~a\") == CUDA_SUCCESS && _dieRecSize >= 16) {~%" record)
    (format stream "            uint32_t _dieRec[4] = {0, 0, 0, 0};~%")
    (format stream "            CUDA_CHECK(cuMemcpyDtoH(_dieRec, _dieRecDev, 16));~%")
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
    (format stream "        } else {~%")
    (format stream "            std::cerr << \"WARNING: die record ~a not found in the module\" << std::endl;~%" record)
    (format stream "        }~%")
    (format stream "    }~%~%")))

(defun %193-cuda-emit-log-report (stream)
  "Endeavour 193.  C++ that reads __crisp_log by name (cuModuleGetGlobal) and prints it."
  (let ((record (getf *193-log-sites* :record)))
    (format stream "    {   // Endeavour 193: the log (~d site~:p)~%" (length (getf *193-log-sites* :sites)))
    (format stream "        CUdeviceptr _logDev = 0; size_t _logSize = 0;~%")
    (format stream "        if (cuModuleGetGlobal(&_logDev, &_logSize, module, \"~a\") == CUDA_SUCCESS && _logSize >= 16) {~%" record)
    (format stream "            std::vector<uint32_t> _logHost(_logSize / 4);~%")
    (format stream "            CUDA_CHECK(cuMemcpyDtoH(_logHost.data(), _logDev, _logSize));~%")
    (format stream "            const uint32_t* _log = _logHost.data();~%")
    (%193-emit-log-decode stream)
    (format stream "        } else {~%")
    (format stream "            std::cerr << \"WARNING: log ~a not found in the module\" << std::endl;~%" record)
    (format stream "        }~%")
    (format stream "    }~%~%")))

;;;; ----------------------------------------------------------------------
;;;; Endeavour 208 -- the --mma-test harness: 16-bit fills / decoders, block-scaled operands (codes + blocked scales) and their reference
;;;; See tests/spec/208-tcgen05/tcgen05.md.
;;;; ----------------------------------------------------------------------

(defun %208-mma-16bit-kind (elem-type)
  "Endeavour 208.  :bf16 / :f16 for a bfloat16 / half Crisp element type, else NIL."
  (let ((n (and elem-type (symbolp elem-type) (symbol-name elem-type))))
    (cond ((null n) nil)
          ((string= n "BFLOAT16") :bf16)
          ((string= n "HALF") :f16)
          (t nil))))

(defun %208-emit-16bit-fill (stream total-elems kind modulus)
  "Endeavour 208.  Fill a 16-bit MMA operand with (_i % MODULUS) ENCODED as KIND.  Small integers are
   exact in both formats, so the reference is exact too."
  (format stream "        auto crisp_enc = [](float f) -> uint16_t { uint32_t x; std::memcpy(&x, &f, 4); ~a };~%"
          (if (eq kind :bf16)
              "return (uint16_t)(x >> 16);"
              "uint32_t s = (x >> 16) & 0x8000u; int e = (int)((x >> 23) & 0xffu) - 112; uint32_t m = x & 0x7fffffu; if (((x >> 23) & 0xffu) == 0u || e <= 0) return (uint16_t)s; if (e >= 31) return (uint16_t)(s | 0x7c00u); return (uint16_t)(s | ((uint32_t)e << 10) | (m >> 13));"))
  (format stream "        for (size_t _i = 0; _i < ~d; _i++) h[_i] = crisp_enc((float)((int)(_i % ~d)));   // endeavour 208: ~(~a~) bits~%"
          total-elems modulus kind))

(defun %208-emit-16bit-decoder (stream kind)
  "Endeavour 208.  The reference's decoder for a 16-bit operand of KIND."
  (format stream "      auto crisp_dec = [](uint16_t h) -> float { ~a };   // endeavour 208: ~(~a~)~%"
          (if (eq kind :bf16)
              "uint32_t x = (uint32_t)h << 16; float f; std::memcpy(&f, &x, 4); return f;"
              "uint32_t s = ((uint32_t)h & 0x8000u) << 16, e = ((uint32_t)h >> 10) & 0x1fu, m = (uint32_t)h & 0x3ffu, x; if (e == 0u) x = s; else if (e == 31u) x = s | 0x7f800000u | (m << 13); else x = s | ((e + 112u) << 23) | (m << 13); float f; std::memcpy(&f, &x, 4); return f;")
          kind))

(defun %208-emit-16bit-decoder-named (stream kind name)
  "Endeavour 208.  A decoder lambda NAME for a 16-bit value of KIND (:bf16 / :f16)."
  (format stream "      auto ~a = [](uint16_t h) -> float { ~a };   // endeavour 208: ~(~a~)~%"
          name
          (if (eq kind :bf16)
              "uint32_t x = (uint32_t)h << 16; float f; std::memcpy(&f, &x, 4); return f;"
              "uint32_t s = ((uint32_t)h & 0x8000u) << 16, e = ((uint32_t)h >> 10) & 0x1fu, m = (uint32_t)h & 0x3ffu, x; if (e == 0u) x = s; else if (e == 31u) x = s | 0x7f800000u | (m << 13); else x = s | ((e + 112u) << 23) | (m << 13); float f; std::memcpy(&f, &x, 4); return f;")
          kind))

(defun %208-mf-epb (mf)
  "Endeavour 208.  Codes per byte of the block described by the :microfloat plist MF."
  (if (string-equal (getf mf :base) "fp4") 2 1))

(defun %208-emit-args-tail (stream nm ptr bytes rank strides extents length)
  "Endeavour 208.  The tensor ABI after the allocation, as %cuda-emit-tensor-arg emits it: ptr,
   byte_size, offsets, strides, extents, length.  Returns the arg names in order."
  (let ((args (list ptr)))
    (format stream "    uint64_t ~a_byte_size = ~dULL;~%" nm bytes)
    (push (format nil "~a_byte_size" nm) args)
    (dotimes (k rank)
      (format stream "    uint64_t ~a_off~d = 0ULL;~%" nm k) (push (format nil "~a_off~d" nm k) args))
    (dotimes (k rank)
      (format stream "    uint64_t ~a_str~d = ~dULL;~%" nm k (nth k strides)) (push (format nil "~a_str~d" nm k) args))
    (dotimes (k rank)
      (format stream "    uint64_t ~a_ext~d = ~dULL;~%" nm k (nth k extents)) (push (format nil "~a_ext~d" nm k) args))
    (format stream "    uint64_t ~a_length = ~dULL;~%" nm length)
    (push (format nil "~a_length" nm) args)
    (nreverse args)))

(defun %208-emit-mf-codes-arg (stream param-name mf arg-index)
  "Endeavour 208 phase 4.  A block matrix (role :a = (M K), :b = (K N) K-contiguous): allocated and
   filled as bytes -- fp4 two distinct codes per byte, every code reachable; fp8 finite codes with both
   signs -- with element extents and strides for the kernel and byte-space <nm>_bext<k> / <nm>_bstr<k>
   for its TMA descriptor."
  (let* ((nm   (substitute #\_ #\- param-name))
         (ptr  (format nil "~a_ptr" nm))
         (role (or (cdr (assoc param-name *208-mf-roles* :test #'string-equal)) :a))
         (epb  (%208-mf-epb mf))
         (base (string-downcase (getf mf :base))))
    (incf *mma-input-counter*)
    (destructuring-bind (m n k) *mma-test-dims*
      (let* ((extents (if (eq role :a) (list m k) (list k n)))
             (ci      (if (eq role :a) 1 0))                 ; the K-contiguous dimension
             (strides (if (eq role :a) (list k 1) (list 1 k)))
             (bext    (loop for e in extents for i from 0 collect (if (= i ci) (floor e epb) e)))
             (bstr    (loop for s in strides collect (if (= s 1) 1 (floor s epb))))
             (elems   (* (first extents) (second extents)))
             (bytes   (floor elems epb)))
        (format stream "~%    // Endeavour 208: ~a holds ~a codes (~a ~a block ~a): (~a ~a) elements, ~d bytes~%"
                param-name base (getf mf :block) (getf mf :scale) (getf mf :vec) (first extents) (second extents) bytes)
        (format stream "    CUdeviceptr ~a;~%    CUDA_CHECK(cuMemAlloc(&~a, ~d));~%" ptr ptr bytes)
        (format stream "    {~%        unsigned char* h = new unsigned char[~d];~%" bytes)
        (format stream "        for (size_t _i = 0; _i < ~d; _i++) h[_i] = ~a;~%" bytes
                (cond ((= epb 2) (if (eq role :a)
                                     "(unsigned char)((((_i * 3 + 1) % 16)) | (((_i * 5 + 2) % 16) << 4))"
                                     "(unsigned char)((((_i * 7 + 3) % 16)) | (((_i * 11 + 5) % 16) << 4))"))
                      ((string= base "fp8-e4m3") "(unsigned char)(((_i * 37) % 0x70) | (((_i >> 3) & 1) << 7))")
                      (t "(unsigned char)(((_i * 29) % 0x78) | (((_i >> 3) & 1) << 7))")))
        (format stream "        CUDA_CHECK(cuMemcpyHtoD(~a, h, ~d));~%        delete[] h;~%    }~%" ptr bytes)
        (dotimes (i 2)
          (format stream "    uint64_t ~a_bext~d = ~dULL;  uint64_t ~a_bstr~d = ~dULL;~%" nm i (nth i bext) nm i (nth i bstr)))
        (push (cons nm (list :epb epb)) *208-mf-params*)
        (let ((args (%208-emit-args-tail stream nm ptr bytes 2 strides extents elems)))
          (values (+ arg-index (length args)) args
                  (list :name param-name :ptr ptr :count bytes :elem-type "unsigned char" :direction :in
                        :mma-role role :base nm :microfloat mf :ci ci :bstr bstr)))))))

(defun %208-emit-mf-scales-arg (stream param-name mf arg-index)
  "Endeavour 208 phase 4.  The scales of block matrix (:scales-of) in :blocked-128x4: rows R (M for A,
   N for B) padded to 128, K/vec scales per row padded to 4; R/128 x K/(4 vec) atoms of 512 bytes.
   Filled with finite positive scales near 1 (ue8m0 2^-2..2^2, ue4m3 0.5..1.9)."
  (let* ((nm   (substitute #\_ #\- param-name))
         (ptr  (format nil "~a_ptr" nm))
         (of   (getf mf :scales-of))
         (role (or (cdr (assoc of *208-mf-roles* :test #'string-equal)) :a))
         (vec  (getf mf :vec)))
    (destructuring-bind (m n k) *mma-test-dims*
      (let* ((rows   (if (eq role :a) m n))
             (katoms (ceiling (ceiling k vec) 4))
             (bytes  (* (ceiling rows 128) 128 katoms 4)))
        (format stream "~%    // Endeavour 208: ~a = the ~a scales of ~a, :blocked-128x4 (~a rows, ~a atoms per 128 rows), ~d bytes~%"
                param-name (getf mf :scale) of rows katoms bytes)
        (format stream "    CUdeviceptr ~a;~%    CUDA_CHECK(cuMemAlloc(&~a, ~d));~%" ptr ptr bytes)
        (format stream "    {~%        unsigned char* h = new unsigned char[~d];~%" bytes)
        (format stream "        for (size_t _i = 0; _i < ~d; _i++) h[_i] = ~a;~%" bytes
                (if (string-equal (getf mf :scale) "fp8-e8m0")
                    "(unsigned char)(125 + (_i * 7) % 5)"
                    "(unsigned char)(0x30 + (_i * 3) % 16)"))
        (format stream "        CUDA_CHECK(cuMemcpyHtoD(~a, h, ~d));~%        delete[] h;~%    }~%" ptr bytes)
        (let ((args (%208-emit-args-tail stream nm ptr bytes 1 (list 1) (list bytes) bytes)))
          (values (+ arg-index (length args)) args
                  (list :name param-name :ptr ptr :count bytes :elem-type "unsigned char" :direction :in
                        :mma-role nil :base nm :mf-scales-of of :mf-katoms katoms :microfloat mf)))))))

(defun %208-replace-all (string old new)
  "Endeavour 208.  STRING with every occurrence of OLD replaced by NEW."
  (with-output-to-string (o)
    (loop with start = 0
          for p = (search old string :start2 start)
          do (write-string string o :start start :end (or p (length string)))
             (if p (progn (write-string new o) (setf start (+ p (length old)))) (return)))))

(defun %208-emit-mf-decoders (stream)
  "Endeavour 208 phase 4.  C decoders of the OCP microfloat formats, exact (powers of two)."
  (format stream "      auto mf_fp4  = [](unsigned v) -> float { unsigned m = v & 1, e = (v >> 1) & 3; float g = e == 0 ? 0.5f * m : ldexpf(1.0f + 0.5f * m, (int)e - 1); return (v & 8) ? -g : g; };~%")
  (format stream "      auto mf_e4m3 = [](unsigned v) -> float { unsigned m = v & 7, e = (v >> 3) & 15; float g = e == 0 ? ldexpf((float)m / 8.0f, -6) : ldexpf(1.0f + m / 8.0f, (int)e - 7); return (v & 128) ? -g : g; };~%")
  (format stream "      auto mf_e5m2 = [](unsigned v) -> float { unsigned m = v & 3, e = (v >> 2) & 31; float g = e == 0 ? ldexpf((float)m / 4.0f, -14) : ldexpf(1.0f + m / 4.0f, (int)e - 15); return (v & 128) ? -g : g; };~%")
  (format stream "      auto mf_e8m0 = [](unsigned v) -> float { return ldexpf(1.0f, (int)v - 127); };~%")
  (format stream "      auto mf_blk  = [](uint64_t r, uint64_t j, uint64_t katoms) -> uint64_t { return ((r / 128) * katoms + j / 4) * 512 + (r % 32) * 16 + ((r % 128) / 32) * 4 + (j % 4); };~%"))

(defun %208-mf-elem-expr (alloc row col)
  "Endeavour 208 phase 4.  C expression decoding element (ROW COL) of the block matrix ALLOC (role :a
   is (M K), :b is (K N)); fp4's even element is the low nibble (D-206-3)."
  (let* ((mf (getf alloc :microfloat)) (nm (getf alloc :base)) (epb (%208-mf-epb mf))
         (bstr (getf alloc :bstr)) (ci (getf alloc :ci))
         (kexpr (if (= ci 1) col row))
         (byte (if (= ci 1)
                   (format nil "~a_h[~a * ~dULL + (~a) / ~d]" nm row (first bstr) col epb)
                   (format nil "~a_h[(~a) / ~d + ~a * ~dULL]" nm row epb col (second bstr))))
         (base (string-downcase (getf mf :base))))
    (cond ((= epb 2) (format nil "mf_fp4(((~a) & 1) ? (~a >> 4) : (~a & 15))" kexpr byte byte))
          ((string= base "fp8-e4m3") (format nil "mf_e4m3(~a)" byte))
          (t (format nil "mf_e5m2(~a)" byte)))))

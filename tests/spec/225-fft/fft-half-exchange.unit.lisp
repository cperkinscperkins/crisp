(in-package :cl-user)

(defpackage :crisp.test.fft-half-exchange
  (:use :cl :parachute)
  (:import-from :crisp.compiler
                #:initialize-compiler
                #:compile-module)
  (:import-from :crisp.llvm-bindings
                #:llvm-module-create
                #:llvm-create-builder
                #:llvm-dispose-builder
                #:llvm-dispose-module
                #:llvm-print-module-to-string
                #:llvm-dispose-message))

(in-package :crisp.test.fft-half-exchange)

;;; Endeavour 225, step 4 (decision C9): a (complex half) tile is rounded to 16 bits ONCE, at the end.
;;;
;;; The tile stores binary16, the butterflies compute in fp32, and the exchange between stages goes
;;; through a compiler-owned fp32 buffer -- not through the tile, which would round at every stage.
;;; No exact-value spec can tell the two apart (22's N = 4 values are exact either way), so this test
;;; reads the pre-opt IR of an N = 8 transform: 3 radix-2 stages, so 2 intermediate exchanges.
;;;
;;;   barrier | permute: tile -> buffer, fpext | barrier | stage 1 | barrier | stage 2 | barrier |
;;;   stage 3: buffer -> tile, fptrunc | barrier
;;;
;;; The claims, on the kernel's instructions between fft!'s first and last barrier:
;;;   1. no half store and no fptrunc to half before the last stage -- every intermediate exchange
;;;      store is a float;
;;;   2. the last stage stores half, through fptrunc: one per real and imaginary part it writes;
;;;   3. the permute converts up (fpext half -> float) and the stages store floats.
;;; Stores are counted into workgroup memory (addrspace(3)) only: pre-opt IR also stores every local
;;; to its own alloca.
;;; Compiled at radix 2 (*225-fft-max-radix*), so the stage count is fixed.

(define-test fft-half-exchange)

(defparameter *fixture-source* "
(def-kernel fft_half_n8 (zs &out ws)
  (declare #'((vector (complex half) :address-space :global :align :compact)
              &out (vector (complex half) :address-space :global :align :compact))
           (global-size :set-to 8)
           (local-size :set-to 8))
  (let ((tile (make-scratch-vector (complex half) 8))
        (i (get-local-id 0)))
    (set! (~ tile i) (~ zs i))
    (fft! tile)
    (set! (~ ws i) (~ tile i))))
")

(defun %compile-fixture ()
  "Initializes the compiler and compiles the fixture for SPIR-V at radix 2; returns the pre-opt IR."
  (initialize-compiler :log-level :error)
  (let* ((crisp.compiler:*target-backend* :spirv)
         (crisp.compiler::*225-fft-max-radix* 2)
         (forms (let ((*package* (find-package :crisp-language)))
                  (with-input-from-string (s *fixture-source*)
                    (loop for f = (read s nil :eof) until (eq f :eof) collect f))))
         (module (llvm-module-create "fft-half-exchange"))
         (builder (llvm-create-builder)))
    (unwind-protect
         (progn
           (compile-module forms module builder nil nil nil)
           (let ((p (llvm-print-module-to-string module)))
             (unwind-protect (cffi:foreign-string-to-lisp p)
               (llvm-dispose-message p))))
      (llvm-dispose-builder builder)
      (llvm-dispose-module module))))

(defun %kernel-lines (ir name)
  "The lines of IR's definition of @NAME, from `define` to the closing brace."
  (with-input-from-string (s ir)
    (loop with in = nil
          for line = (read-line s nil nil)
          while line
          when (and (not in) (eql 0 (search "define " line)) (search (format nil "@~a(" name) line))
            do (setf in t)
          when in collect line
          until (and in (string= line "}")))))

(defun %segments (lines)
  "LINES split at each workgroup barrier call: a list of segments (lists of lines), in order."
  (let ((segs '()) (cur '()))
    (dolist (l lines)
      (if (search "@__spirv_ControlBarrier(i32 2" l)
          (progn (push (nreverse cur) segs) (setf cur '()))
          (push l cur)))
    (push (nreverse cur) segs)
    (nreverse segs)))

(defun %count (needle lines &optional (also nil))
  "How many of LINES contain NEEDLE (and ALSO, when given)."
  (count-if (lambda (l) (and (search needle l) (or (null also) (search also l)))) lines))

(define-test (fft-half-exchange rounds-once-at-the-end)
  (let* ((ir (%compile-fixture))
         (lines (%kernel-lines ir "fft_half_n8"))
         (segs (%segments lines)))
    (true lines)
    ;; fft!'s 5 barriers make 6 segments: [user fill] [permute] [stage 1] [stage 2] [stage 3] [user read]
    (is = 6 (length segs))
    (destructuring-bind (fill permute s1 s2 s3 tail) segs
      (declare (ignore fill tail))
      ;; 3. the permute reads the tile up into floats
      (true (plusp (%count "fpext half" permute)))
      (is = 0 (%count "store half" permute "addrspace(3)"))
      ;; 1. the intermediate stages exchange floats only
      (dolist (seg (list s1 s2))
        (true (plusp (%count "store float" seg "addrspace(3)")))
        (is = 0 (%count "store half" seg "addrspace(3)"))
        (is = 0 (%count "to half" seg "fptrunc")))
      ;; 2. the last stage writes the tile, rounding each part once: radix 2 writes 2 elements
      ;;    (re + im each) per butterfly group
      (is = 4 (%count "to half" s3 "fptrunc"))
      (is = 4 (%count "store half" s3 "addrspace(3)"))
      (is = 0 (%count "store float" s3 "addrspace(3)")))))

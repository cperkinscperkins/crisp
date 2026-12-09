(in-package :cl-user)

(defpackage :crisp.test.bool-param-diff
  (:use :cl :parachute))

(in-package :crisp.test.bool-param-diff)

;;; Endeavour 219, D-219-4: a bool kernel argument is an ACTIVE scalar under --differentiate, like an int.
;;; 10-bool-param-diff computes z = x * (to-float m) with m a bool argument, so dz/dm = x.
;;;
;;; The on-metal gradient check cannot test this (its harness passes only float cells and plain ulong
;;; scalars, and does not finite-difference integer inputs), so this reads the backward kernel's IR:
;;;   1. bool_param_diff_grad exists and m is still an i32 parameter (the 4-byte bool ABI, D-219-1);
;;;   2. the forward replay widens m with uitofp -- UNSIGNED, so true is 1.0, never -1.0;
;;;   3. m gets a float adjoint (m_adj), which accumulates the gradient;
;;;   4. m_adj is written out to global memory, i.e. the caller receives dz/dm.
;;; Verified by hand 2026-12-08: m_adj += t2_adj where t2_adj = x * z_adj.

(defun %function-body (ir name)
  "The lines of IR's `define ... @NAME(` function, as a list of strings (NIL if absent)."
  (let ((head (format nil "@~a(" name)) (in nil) (lines '()))
    (with-input-from-string (s ir)
      (loop for line = (read-line s nil) while line
            do (cond ((and (not in) (search "define " line) (search head line))
                      (setf in t) (push line lines))
                     ((and in (> (length line) 0) (char= (char line 0) #\}))
                      (cl:return))
                     (in (push line lines)))))
    (nreverse lines)))

(defun %last-load-name (lines ptr)
  "The SSA name of the LAST `%x = load float, ptr PTR,` in LINES, or NIL."
  (let ((name nil) (needle (format nil "= load float, ptr ~a," ptr)))
    (dolist (l lines name)
      (let ((p (search needle l)))
        (when p
          (setf name (string-trim " " (subseq l 0 p))))))))

(define-test bool-kernel-arg-gets-a-gradient
  (let* ((ir (let ((crisp.spec-runner::*compile-differentiate* t))
               (crisp.spec-runner::compile-crisp-file-to-ir-string
                "tests/spec/219-bool-and-not/10-bool-param-diff.crisp")))
         (body (%function-body ir "bool_param_diff_grad")))
    (true body "The backward kernel bool_param_diff_grad should exist.")
    (when body
      (true (search ", i32 %3," (first body))
            "m (a bool) should be the i32 fourth parameter of the backward kernel (4-byte bool ABI).")
      (true (some (lambda (l) (search "uitofp i32 %m" l)) body)
            "(to-float m) should widen the bool UNSIGNED (uitofp), so true is 1.0.")
      (true (some (lambda (l) (search "%m_adj = alloca float" l)) body)
            "m should get a float adjoint, %m_adj.")
      (let ((final (%last-load-name body "%m_adj")))
        (true final "%m_adj should be loaded for its final write-out.")
        (when final
          (true (some (lambda (l) (search (format nil "store float ~a, ptr addrspace(1)" final) l)) body)
                (format nil "~a (m's final adjoint) should be stored to global memory." final)))))))

;;; A quiet parachute failure does NOT gate the runner -- it only notices a LOAD error (see the
;;; unit-test gating note in 120-uniform).  So run the test here and signal on failure.
(let* ((report (test 'bool-kernel-arg-gets-a-gradient))
       (failures (parachute:tests-with-status :failed report)))
  (when failures
    (error "bool-param-diff: ~d test(s) failed -- a bool kernel argument lost its gradient (D-219-4)."
           (length failures))))

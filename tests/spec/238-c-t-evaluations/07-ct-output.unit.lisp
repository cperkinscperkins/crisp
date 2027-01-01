(in-package :cl-user)

(defpackage :crisp.test.c-t-evaluations
  (:use :cl :parachute))

(in-package :crisp.test.c-t-evaluations)

;;; Endeavour 238.  c-t-output's text, and D8: it prints once per form and instantiation in a compile --
;;; not once per pass, nor again from the _GRAD copy (before 238 a kernel body printed 2 times, 4 under
;;; --differentiate).  A part it cannot evaluate is noted in place.  The .crisp specs cannot see stdout, so
;;; these compile in process and capture it.

(defun compile-capturing (source &key differentiate)
  "Compiles SOURCE (Crisp forms in a string) in process; returns what it printed on *standard-output*."
  (with-output-to-string (*standard-output*)
    (crisp.compiler:initialize-compiler :log-level :off :differentiate differentiate)
    (let* ((forms (with-input-from-string (s source)
                    (let ((*package* (find-package :crisp-language)))
                      (loop for f = (read s nil :eof) until (eq f :eof) collect f))))
           (m (crisp.llvm-bindings:llvm-module-create "ct-output-unit"))
           (b (crisp.llvm-bindings:llvm-create-builder)))
      (unwind-protect (crisp.compiler:compile-module forms m b nil nil nil)
        (crisp.llvm-bindings:llvm-dispose-builder b)
        (crisp.llvm-bindings:llvm-dispose-module m)))))

(defun lines (text)
  "The non-empty lines of TEXT."
  (with-input-from-string (s text)
    (loop for l = (read-line s nil) while l
          for trimmed = (string-trim '(#\Space #\Return) l)
          unless (string= trimmed "") collect trimmed)))

(defun count-line (line text)
  "How many lines of TEXT are exactly LINE."
  (count line (lines text) :test #'string=))

(defparameter *source* "
(c-t-output \"top:\" (sizeof float) (is-scalar? float) 'float :global (+ 1 2))

(with-template-type (T)
  (def-function twice (x)
    (declare #'(T => T))
    (c-t-output \"twice of\" T \"size\" (sizeof T))
    (+ x x)))

(def-kernel ct_out (A &out B)
  (declare #'((in-vec float :compact) &out (out-vec float :compact) => nil)
           (global-size :derive-from A :strategy :strided))
  (c-t-output \"kernel element\" (element-type~ A) \"in\" (address-space~ A))
  (loop-vector-stride A (i)
    (c-t-output \"runtime\" i)
    (set! (~ B i) (twice (~ A i)))))

(def-kernel ct_out_d (A &out B)
  (declare #'((in-vec double :compact) &out (out-vec double :compact) => nil)
           (global-size :derive-from A :strategy :strided))
  (loop-vector-stride A (i)
    (set! (~ B i) (twice (~ A i)))))
")

(define-test c-t-output-text-and-once
  (let ((out (compile-capturing *source*)))
    (is = 1 (count-line "top: 4 true float :global 3" out) "top level: every kind of value, once")
    (is = 1 (count-line "kernel element float in :global" out) "a kernel body's properties, once (was 2)")
    (is = 1 (count-line "runtime <i is not known at compile time>" out) "a runtime value is noted in place")
    (is = 1 (count-line "twice of float size 4" out) "the float instantiation")
    (is = 1 (count-line "twice of double size 8" out) "the double instantiation: one line each")))

;; BUG 229 (a template instantiated at two types gets one _GRAD) stops *source* compiling under
;; --differentiate, so the AD case uses one instantiation.
(defparameter *source-d* "
(c-t-output \"top-d:\" (sizeof double))
(def-kernel ct_out_ad (A &out B)
  (declare #'((in-vec float :compact) &out (out-vec float :compact) => nil)
           (global-size :derive-from A :strategy :strided))
  (c-t-output \"kernel-d element\" (element-type~ A))
  (loop-vector-stride A (i)
    (set! (~ B i) (* 2.0 (~ A i)))))
")

(define-test c-t-output-once-under-differentiate
  (let ((out (compile-capturing *source-d* :differentiate t)))
    (is = 1 (count-line "top-d: 8" out) "top level, once")
    (is = 1 (count-line "kernel-d element float" out) "a kernel body, once -- not from the _GRAD copy (was 4)")))

(test 'c-t-output-text-and-once)
(test 'c-t-output-once-under-differentiate)

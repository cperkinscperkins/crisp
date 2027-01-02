(in-package :cl-user)

(defpackage :crisp.test.def-type-function
  (:use :cl :parachute))

(in-package :crisp.test.def-type-function)

;;; Endeavour 240.  A type function is resolved before anything else sees the type: a program whose types
;;; come from type functions compiles to the IR of the same program spelled with the resolved types, byte
;;; for byte -- the kernel's name, its parameters' metadata, the struct, the scratch.  A type function
;;; emits nothing of its own.  (The gensym counter is reset per compile, so the compare is exact.)

(defun compile-to-ir (source)
  "Compiles SOURCE (Crisp forms in a string) in process; returns the module's LLVM IR as a string."
  (crisp.compiler:initialize-compiler :log-level :off)
  (let* ((forms (with-input-from-string (s source)
                  (let ((*package* (find-package :crisp-language)))
                    (loop for f = (read s nil :eof) until (eq f :eof) collect f))))
         (m (crisp.llvm-bindings:llvm-module-create "def-type-function-unit"))
         (b (crisp.llvm-bindings:llvm-create-builder)))
    (unwind-protect
         (progn (crisp.compiler:compile-module forms m b nil nil nil)
                (cffi:foreign-string-to-lisp (crisp.llvm-bindings:llvm-print-module-to-string m)))
      (crisp.llvm-bindings:llvm-dispose-builder b)
      (crisp.llvm-bindings:llvm-dispose-module m))))

(defparameter *with-type-functions* "
(def-type-function unsigned-of (T)
  (cond ((<= (sizeof T) (sizeof uint)) 'uint)
        (else 'ulong)))

(def-type counts-t (vector (unsigned-of int) :address-space :global :align :compact))
(def-struct tally (n (unsigned-of long)) (weight float))

(def-function widen-it (a)
  (declare #'(int => (unsigned-of long)))
  (to-ulong a))

(def-kernel ct_same (A &out B C)
  (declare #'((in-vec int :compact) &out counts-t (out-vec (unsigned-of long) :compact) => nil)
           (global-size :derive-from A :strategy :strided))
  (let ((one (make-tally :n (widen-it 1) :weight 0.5))
        (seen (make-scratch-vector (unsigned-of int) :match-workgroup-size)))
    (loop-vector-stride A (i)
      (set! (~ seen (get-local-id 0)) (min (to-uint (~ A i)) (type-max (unsigned-of short))))
      (set! (~ B i) (~ seen (get-local-id 0)))
      (set! (~ C i) (+ (widen-it (~ A i)) (n~ one))))))
")

(defparameter *spelled-out* "
(def-type counts-t (vector uint :address-space :global :align :compact))
(def-struct tally (n ulong) (weight float))

(def-function widen-it (a)
  (declare #'(int => ulong))
  (to-ulong a))

(def-kernel ct_same (A &out B C)
  (declare #'((in-vec int :compact) &out counts-t (out-vec ulong :compact) => nil)
           (global-size :derive-from A :strategy :strided))
  (let ((one (make-tally :n (widen-it 1) :weight 0.5))
        (seen (make-scratch-vector uint :match-workgroup-size)))
    (loop-vector-stride A (i)
      (set! (~ seen (get-local-id 0)) (min (to-uint (~ A i)) (type-max uint)))
      (set! (~ B i) (~ seen (get-local-id 0)))
      (set! (~ C i) (+ (widen-it (~ A i)) (n~ one))))))
")

(define-test type-function-ir-is-the-spelled-ir
  "The program with type functions compiles to exactly the IR of the program spelled out.  A warm-up
   compile first: the first compile in an image takes 29 more gensyms (one-time setup, measured
   2027-01-01), which renumbers the kernel's locals -- the compare would then fail on names alone."
  (compile-to-ir *spelled-out*)
  (let ((spelled (compile-to-ir *spelled-out*))
        (with-fns (compile-to-ir *with-type-functions*)))
    (true (search "ct_same" spelled))
    (is string= spelled with-fns)))

(define-test type-function-emits-nothing
  "No function, global or name of the type function reaches the module."
  (let ((ir (string-downcase (compile-to-ir *with-type-functions*))))
    (false (search "unsigned-of" ir))
    (false (search "unsigned_of" ir))))

;;; A type function that returns a whole storage handle, as a kernel's parameter types.  Before the
;;; spelling rule (D8: a call stands as the spelling of its result) the parameter was the handle's record
;;; name, not the canonical list a spelled handle becomes: 5 physical slots instead of 6, a wrong
;;; .metacrisp -- and different IR.

(defparameter *handle-with-type-function* "
(def-type-function global-vector-of (T)
  (vector T :address-space :global :align :compact))

(def-kernel ct_handle (A &out B)
  (declare #'((global-vector-of float) &out (global-vector-of float) => nil)
           (global-size :derive-from A :strategy :strided))
  (loop-vector-stride A (i)
    (set! (~ B i) (* 2.0 (~ A i)))))
")

(defparameter *handle-spelled-out* "
(def-kernel ct_handle (A &out B)
  (declare #'((vector float :address-space :global :align :compact)
              &out (vector float :address-space :global :align :compact) => nil)
           (global-size :derive-from A :strategy :strided))
  (loop-vector-stride A (i)
    (set! (~ B i) (* 2.0 (~ A i)))))
")

(define-test handle-type-function-ir-is-the-spelled-ir
  "A kernel whose parameter types come from a handle-returning type function compiles to the IR of the
   kernel spelled out (warm-up first, as above)."
  (compile-to-ir *handle-spelled-out*)
  (let ((spelled (compile-to-ir *handle-spelled-out*))
        (with-fns (compile-to-ir *handle-with-type-function*)))
    (true (search "ct_handle" spelled))
    (is string= spelled with-fns)))

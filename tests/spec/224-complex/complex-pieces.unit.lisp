(in-package :cl-user)

(defpackage :crisp.test.complex-pieces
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

(in-package :crisp.test.complex-pieces)

;;; Endeavour 224 (complex numbers): the pieces the E2E specs cannot see.
;;;
;;;   1. The prelude (src/prelude/complex.crisp) is registered by initialize-compiler: the
;;;      complex struct template and its functions exist with no user definition.
;;;   2. The struct-operator rule names S-<word>[-scalar] / S-scalar-<word> from the struct's NAME,
;;;      so a hyphenated struct is fine (isoceles-triangle-add).
;;;   3. AoS layout: (complex float) is {real @0, imag @4}, 8 bytes; (complex double) 16.
;;;   4. A :compact vector's member view has LITERAL offset and stride -- no offset~ / strides~
;;;      read (the member-access cost fix); a :strided one still reads both.
;;;   5. BUG 201: on PTX a struct-returning function is DEFINED.  It used to be skipped while its call
;;;      was emitted -- a declaration only, which ptxas refuses (unresolved extern).  No E2E spec
;;;      compiles these kernels for PTX, so this test is the only guard.

(define-test complex-pieces)

;;; --------------------------------------------------------------------------
;;; Fixture
;;; --------------------------------------------------------------------------

(defparameter *fixture-source* "
(def-struct pt (x float) (y float))
(def-function pt-swap (p)
  (declare #'(pt => pt))
  (make-pt :x (y~ p) :y (x~ p)))
(def-kernel swap_k (xs &out out)
  (declare #'((vector float :address-space :global :align :compact)
              &out (vector float :address-space :global :align :compact))
           (global-size :set-to 4))
  (let ((i (get-global-id 0))
        (q (pt-swap (make-pt :x (~ xs i) :y 2.0))))
    (set! (~ out i) (x~ q))))
(def-kernel cmul_k (zs ws ds &out out)
  (declare #'((vector (complex float) :address-space :global :align :compact)
              (vector (complex float) :address-space :global :align :compact)
              (vector (complex double) :address-space :global :align :compact)
              &out (vector (complex float) :address-space :global :align :compact))
           (global-size :set-to 4))
  (let ((i (get-global-id 0)))
    (set! (~ out i) (* (~ zs i) (~ ws i)))))
")

(defun %compile-fixture (&key (backend :spirv))
  "Initializes the compiler and compiles the fixture for BACKEND; returns the pre-opt LLVM IR text."
  (initialize-compiler :log-level :error)
  (let* ((crisp.compiler:*target-backend* backend)
         (forms (let ((*package* (find-package :crisp-language)))
                  (with-input-from-string (s *fixture-source*)
                    (loop for f = (read s nil :eof) until (eq f :eof) collect f))))
         (module (llvm-module-create "complex-pieces"))
         (builder (llvm-create-builder)))
    (unwind-protect
         (progn
           (compile-module forms module builder nil nil nil)
           (let ((p (llvm-print-module-to-string module)))
             (unwind-protect (cffi:foreign-string-to-lisp p)
               (llvm-dispose-message p))))
      (llvm-dispose-builder builder)
      (llvm-dispose-module module))))

(defun %spec (string)
  "Reads STRING in the :crisp-language package (where Crisp source is read)."
  (let ((*package* (find-package :crisp-language)))
    (read-from-string string)))

(defun %names (tree)
  "TREE with every symbol replaced by its name, so comparisons ignore packages."
  (cond ((consp tree) (mapcar #'%names tree))
        ((and tree (symbolp tree)) (symbol-name tree))
        (t tree)))

(defun %mentions-symbol-p (name tree)
  "True when a symbol named NAME occurs anywhere in TREE."
  (cond ((consp tree) (or (%mentions-symbol-p name (car tree)) (%mentions-symbol-p name (cdr tree))))
        ((and tree (symbolp tree)) (string= name (symbol-name tree)))
        (t nil)))

(defun %defines-p (fn-name ir)
  "True when IR has a line `define ... @FN-NAME(`."
  (with-input-from-string (s ir)
    (loop for line = (read-line s nil nil)
          while line
          thereis (and (eql 0 (search "define " line))
                       (search (format nil "@~a(" fn-name) line)))))

(defun %instance (string)
  "The struct instance symbol of the type spec in STRING, e.g. \"(complex float)\" -> COMPLEX_FLOAT."
  (crisp.compiler::%224-struct-instance-symbol (%spec string)))

;;; --------------------------------------------------------------------------
;;; 1. The prelude is built in
;;; --------------------------------------------------------------------------

(define-test (complex-pieces prelude-registered)
  (initialize-compiler :log-level :error)
  (true (crisp.compiler::%224-struct-template-p 'cl:complex))
  (dolist (fn '("COMPLEX-ADD" "COMPLEX-MUL" "COMPLEX-SCALAR-MUL" "CONJUGATE" "MAGNITUDE" "COMPLEX-EXP"))
    (let ((sym (find-symbol fn :crisp-language)))
      (true sym)
      (true (gethash sym crisp.compiler::*template-registry*)))))

;;; --------------------------------------------------------------------------
;;; 2. The operator rule names functions from the struct's name
;;; --------------------------------------------------------------------------

(define-test (complex-pieces operator-names)
  (initialize-compiler :log-level :error)
  (flet ((name (family word kinds)
           (nth-value 1 (crisp.compiler::%224-struct-operator-function family word kinds))))
    (let ((tri (make-symbol "ISOCELES-TRIANGLE")))
      (is string= "ISOCELES-TRIANGLE-ADD" (name tri "ADD" '(:struct :struct)))
      (is string= "ISOCELES-TRIANGLE-MUL-SCALAR" (name tri "MUL" '(:struct :scalar)))
      (is string= "ISOCELES-TRIANGLE-SCALAR-MUL" (name tri "MUL" '(:scalar :struct)))
      (is string= "ISOCELES-TRIANGLE-NEG" (name tri "NEG" '(:struct))))
    ;; complex's own operator resolves to the prelude function
    (is eq (find-symbol "COMPLEX-MUL" :crisp-language)
        (crisp.compiler::%224-struct-operator-function 'cl:complex "MUL" '(:struct :struct)))))

;;; --------------------------------------------------------------------------
;;; 3. AoS layout
;;; --------------------------------------------------------------------------

(define-test (complex-pieces aos-layout)
  (%compile-fixture)
  (multiple-value-bind (rows size) (crisp.compiler::%224-aos-struct-layout (%instance "(complex float)"))
    (is equal '(("REAL" "FLOAT" 4 0) ("IMAG" "FLOAT" 4 4)) (%names rows))
    (is = 8 size))
  (multiple-value-bind (rows size) (crisp.compiler::%224-aos-struct-layout (%instance "(complex double)"))
    (is equal '(("REAL" "DOUBLE" 8 0) ("IMAG" "DOUBLE" 8 8)) (%names rows))
    (is = 16 size)))

;;; --------------------------------------------------------------------------
;;; 4. A :compact vector's member view: literal offset and stride
;;; --------------------------------------------------------------------------

(define-test (complex-pieces compact-member-view-is-literal)
  (%compile-fixture)
  (let* ((s (%instance "(complex float)"))
         (vec "(vector (complex float) :address-space :global :align ~(~a~))")
         (compact-ty (%spec (format nil vec :compact)))
         (strided-ty (%spec (format nil vec :strided))))
    (is eq :compact (crisp.compiler::%224-aos-align compact-ty))
    (is eq :strided (crisp.compiler::%224-aos-align strided-ty))
    (let ((compact (crisp.compiler::%224-aos-member-view-form 'zs s :global (%spec "imag") :compact))
          (strided (crisp.compiler::%224-aos-member-view-form 'zs s :global (%spec "imag") :strided)))
      ;; :compact -- offset 4/4 = 1 and stride 8/4 = 2, no handle reads
      (false (%mentions-symbol-p "OFFSET~" compact))
      (false (%mentions-symbol-p "STRIDES~" compact))
      ;; :strided -- both read from the handle
      (true (%mentions-symbol-p "OFFSET~" strided))
      (true (%mentions-symbol-p "STRIDES~" strided)))))

;;; --------------------------------------------------------------------------
;;; 5. BUG 201: a struct-returning function is defined on PTX
;;; --------------------------------------------------------------------------

(define-test (complex-pieces ptx-defines-struct-returning-functions)
  (let ((ir (%compile-fixture :backend :ptx)))
    (true (%defines-p "pt_swap_pt" ir))
    (true (%defines-p "complex_mul_complex_float_complex_float" ir))))

(define-test (complex-pieces spirv-defines-struct-returning-functions)
  (let ((ir (%compile-fixture :backend :spirv)))
    (true (%defines-p "pt_swap_pt" ir))
    (true (%defines-p "complex_mul_complex_float_complex_float" ir))))

;;; --------------------------------------------------------------------------
;;; Run
;;; --------------------------------------------------------------------------

(test (quote complex-pieces))

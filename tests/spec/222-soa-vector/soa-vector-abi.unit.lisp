(in-package :cl-user)

(defpackage :crisp.test.soa-vector-abi
  (:use :cl :parachute)
  (:import-from :crisp.compiler
                #:initialize-compiler
                #:compile-module)
  (:import-from :crisp.llvm-bindings
                #:llvm-module-create
                #:llvm-create-builder
                #:llvm-print-module-to-string
                #:llvm-dispose-message
                #:llvm-dispose-builder
                #:llvm-dispose-module))

(in-package :crisp.test.soa-vector-abi)

;;; Endeavour 222, step 2: a soa-vector kernel parameter's ABI, read from the kernel's IR.
;;; A soa-vector is a record whose storage parent explodes like a tensor's, so each one is
;;;   ptr addrspace(1)  (address)   i64 (byte size)   i64 offset   i64 start   i64 length
;;;   i64 pitch   i64 stride
;;; -- 7 parameters -- and the next parameter starts right after.  The .metacrisp side of the
;;; same claim is validate-222-soa-param-metadata (specs 01..03).

(define-test soa-vector-abi)

(defun %compile-file-to-ir (path)
  "Compiles the .crisp file at PATH in-process and returns its LLVM IR as a string."
  (initialize-compiler :log-level :error)
  (let* ((forms (let ((*package* (find-package :crisp-language)))
                  (with-open-file (s path)
                    (loop for form = (read s nil :eof)
                          until (eq form :eof)
                          collect form))))
         (module  (llvm-module-create (pathname-name path)))
         (builder (llvm-create-builder)))
    (unwind-protect
         (progn
           (compile-module forms module builder nil nil nil)
           (let ((ir-ptr (llvm-print-module-to-string module)))
             (unwind-protect (cffi:foreign-string-to-lisp ir-ptr)
               (llvm-dispose-message ir-ptr))))
      (llvm-dispose-builder builder)
      (llvm-dispose-module module))))

(defun %kernel-param-types (ir kernel)
  "The parameter types of `define void @KERNEL(...)` in IR, as a list of strings
   (e.g. \"ptr addrspace(1)\" \"i64\"), or NIL if the kernel is absent."
  (let ((head (format nil "define void @~a(" kernel)))
    (with-input-from-string (s ir)
      (loop for line = (read-line s nil) while line
            for at = (search head line)
            when at
              do (let* ((open  (+ at (length head)))
                        (close (position #\) line :start open :from-end nil))
                        ;; the parameter list ends at the ")" followed by " #" or " {"
                        (close (or (search ") #" line :start2 open) (search ") {" line :start2 open) close))
                        (params (subseq line open close)))
                   (return
                     (loop for start = 0 then (1+ comma)
                           for comma = (position #\, params :start start)
                           for piece = (string-trim " " (subseq params start comma))
                           ;; drop the %name: everything up to the last space
                           collect (subseq piece 0 (or (position #\Space piece :from-end t) (length piece)))
                           while comma)))))))

(defparameter *soa-slots*
  '("ptr addrspace(1)" "i64" "i64" "i64" "i64" "i64" "i64"))

(defparameter *vector-slots*
  '("ptr addrspace(1)" "i64" "i64" "i64" "i64" "i64"))

(define-test (soa-vector-abi soa-in-param)
  (let ((types (%kernel-param-types
                (%compile-file-to-ir "tests/spec/222-soa-vector/01-param-metadata.crisp")
                "k_soa_in")))
    (is equal (append *soa-slots* *vector-slots*) types)))

(define-test (soa-vector-abi soa-out-param)
  (let ((types (%kernel-param-types
                (%compile-file-to-ir "tests/spec/222-soa-vector/02-out-param-metadata.crisp")
                "k_soa_out")))
    (is equal (append *vector-slots* *soa-slots* *vector-slots*) types)))

(define-test (soa-vector-abi soa-align-params)
  (let ((types (%kernel-param-types
                (%compile-file-to-ir "tests/spec/222-soa-vector/03-align-params-metadata.crisp")
                "k_soa_aligns")))
    (is equal (append *soa-slots* *soa-slots* *vector-slots*) types)))

(test 'soa-vector-abi)

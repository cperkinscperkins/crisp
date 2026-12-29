(in-package :cl-user)

(defpackage :crisp.test.def-parameter-metacrisp
  (:use :cl :parachute))

(in-package :crisp.test.def-parameter-metacrisp)

;;; Endeavour 230 (TDD).  The value each parameter was compiled with is recorded in the .metacrisp, and the
;;; compile API (which reads its kernel facts from the .metacrisp, D7) hands that record back, so a hoist
;;; launcher, Python and any API caller can see what a module was built with.
;;;
;;; Proposed shape (a module-level key beside :binary and :kernels):
;;;   :parameters ((:name "SCALE" :type :float :value 5.0 :source :flag)
;;;                (:name "OFFSET" :type :float :value 1.0 :source :default) ...)
;;; :type is the parameter's literal type, as the :element-type of a kernel param spells it; :value is the
;;; Lisp value (T / NIL for a bool); :source is :flag when -D set it, :default otherwise.
;;;
;;; Also checked here: -D reaches the compile API at all (today %api-parse-flags rejects it as unknown),
;;; and a -D for an undeclared name is a compile error naming it.
;;;
;;; compile-sources is looked up at run time, so this file loads (and fails) before the feature exists.

(defparameter *source* "
(def-parameter SCALE     3.0)
(def-parameter OFFSET    1.0)
(def-parameter MAX_INDEX 100ul)
(def-parameter use_fast  false)

(def-type f-vec (vector float :address-space :global :align :compact))

(def-kernel recorded (x &out y)
  (declare #'(f-vec &out f-vec => nil)
           (global-size :set-to 4)
           (local-size  :set-to 4))
  (let ((i (get-global-id 0)))
    (set! (~ y i) (+ (* (~ x i) SCALE) (+ OFFSET (to-float MAX_INDEX))))))
")

(defun compile-it (flags)
  "Compile *SOURCE* for spv through crisp.main::compile-sources with FLAGS."
  (funcall (find-symbol "COMPILE-SOURCES" :crisp.main)
           (list (cons *source* "recorded.crisp"))
           :target "spv" :flags flags))

(defun param (result name)
  "The :parameters entry named NAME of RESULT's first module, or NIL."
  (find name (getf (first (getf result :modules)) :parameters)
        :key (lambda (p) (getf p :name)) :test #'string-equal))

(define-test def-parameter-metacrisp
  (let ((r (compile-it '("--hardware-profile=bmg" "-DSCALE=5" "-Duse_fast=true"))))
    (is eq :ok (getf r :status) "the compile with -D succeeds: ~s" (getf r :diagnostics))
    (let ((scale (param r "SCALE")) (offset (param r "OFFSET"))
          (max-index (param r "MAX_INDEX")) (fast (param r "USE_FAST")))
      (true scale "SCALE is recorded")
      (is eq :float (getf scale :type))
      (is = 5.0 (getf scale :value) "SCALE took the -D value, read as a float")
      (is eq :flag (getf scale :source))
      (is = 1.0 (getf offset :value) "OFFSET kept its default")
      (is eq :default (getf offset :source))
      (is eq :ulong (getf max-index :type) "100ul is a ulong")
      (is = 100 (getf max-index :value))
      (is eq :bool (getf fast :type))
      (is eq t (getf fast :value) "-Duse_fast=true"))
    (is = 4 (length (getf (first (getf r :modules)) :parameters)) "exactly the four parameters"))
  (let ((r (compile-it '("--hardware-profile=bmg" "-DNOPE=1"))))
    (is eq :compile-error (getf r :status) "a -D for an undeclared name fails the compile")
    (true (some (lambda (d) (search "NOPE" (getf d :message))) (getf r :diagnostics))
          "and the diagnostic names it")))

(let* ((report (test 'def-parameter-metacrisp))
       (failures (parachute:tests-with-status :failed report)))
  (when failures
    (error "def-parameter-metacrisp: ~d test(s) failed -- the .metacrisp / API record of parameters."
           (length failures))))

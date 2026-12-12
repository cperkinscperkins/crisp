(in-package :cl-user)

(defpackage :crisp.test.soa-vector-types
  (:use :cl :parachute)
  (:import-from :crisp.compiler
                #:initialize-compiler
                #:compile-module)
  (:import-from :crisp.llvm-bindings
                #:llvm-module-create
                #:llvm-create-builder
                #:llvm-dispose-builder
                #:llvm-dispose-module))

(in-package :crisp.test.soa-vector-types)

;;; Endeavour 222, step 1: the soa-vector TYPE.
;;;
;;;   1. (soa-vector S &key address-space align) canonicalizes to the positional 4-tuple
;;;      (soa-vector S addr align) -- the order of the builtin def-record's template
;;;      parameters (D1).  Like vector, :address-space and :align have no default.
;;;   2. The element must be a def-struct (not a scalar, not a def-record).
;;;   3. Every member must be a scalar or a small vector: no bool, no nested struct,
;;;      no array, no branded member (D6).
;;;   4. The field layout (D1): arrays in declaration order, each aligned to its member's
;;;      natural alignment, base 16-byte aligned.  footprint = end of the last array (D5).
;;;      A 3-wide small vector takes 16 bytes (its LLVM alloc size), not 12.
;;;
;;; Not yet in run-ci.lisp: add it there when step 1 is done.

;; BUG 183: the two small-vector tests are skipped until a def-struct can hold a float4 / float3.
(define-test soa-vector-types
  :skip (small-vector-members-accepted layout-small-vectors))

;;; --------------------------------------------------------------------------
;;; Fixture: register the structs by compiling them (no kernels).
;;; --------------------------------------------------------------------------

(defparameter *fixture-source* "
(def-struct pt2      (x float) (y float))
(def-struct mixed    (tag char) (w float))
(def-struct flagged  (x float) (ok bool))
(def-struct holder   (p pt2) (w float))
(def-struct arrayed  (xs (array float 4)) (w float))
(def-struct stamped
  (brand stamp-t ulong :subst :no)
  (s stamp-t)
  (w float))
(def-record rec (x float) (y float))
(def-struct mix      (h half) (f float) (d double))
")

;;; Separate: a def-struct with small-vector members does not register today (get-native-size /
;;; get-native-base-alignment do not know device vectors -- found 2026-12-11, predates 222).
;;; BUG 183 (plan/bugs.md).  The two tests that use it are SKIPPED until it is fixed.
(defparameter *particle-source* "
(def-struct particle (pos float4) (vel float3) (mass half) (id uint))
")

(defun %register-fixture (&optional (source *fixture-source*))
  "Initializes the compiler and compiles SOURCE so its structs are registered."
  (initialize-compiler :log-level :error)
  (let* ((forms (let ((*package* (find-package :crisp-language)))
                  (with-input-from-string (s source)
                    (loop for form = (read s nil :eof)
                          until (eq form :eof)
                          collect form))))
         (module  (llvm-module-create "soa-vector-types"))
         (builder (llvm-create-builder)))
    (unwind-protect (compile-module forms module builder nil nil nil)
      (llvm-dispose-builder builder)
      (llvm-dispose-module module))))

(defun %spec (string)
  "Reads a type spec from STRING in the :crisp-language package."
  (let ((*package* (find-package :crisp-language)))
    (read-from-string string)))

(defun %expand (string)
  (crisp.compiler::expand-storage-handle-type-specifier (%spec string)))

(defun %names (form)
  "FORM with every symbol replaced by its name, so comparisons ignore packages."
  (mapcar (lambda (x) (if (symbolp x) (symbol-name x) x)) form))

(defun %error-text (string)
  "Expands the spec in STRING; returns the printed error, or NIL if it expanded."
  (handler-case (progn (%expand string) nil)
    (error (e) (princ-to-string e))))

(defun %mentions (needle string)
  (and string (search needle string :test #'char-equal)))

;;; --------------------------------------------------------------------------
;;; 1. Canonical form
;;; --------------------------------------------------------------------------

(define-test (soa-vector-types canonical-compact)
  (%register-fixture)
  (is equal '("SOA-VECTOR" "PT2" "GLOBAL" "COMPACT")
      (%names (%expand "(soa-vector pt2 :address-space :global :align :compact)"))))

(define-test (soa-vector-types canonical-key-order)
  (%register-fixture)
  (is equal '("SOA-VECTOR" "PT2" "LOCAL" "STRIDED")
      (%names (%expand "(soa-vector pt2 :align :strided :address-space :local)"))))

(define-test (soa-vector-types canonical-compact-offset)
  (%register-fixture)
  (is equal '("SOA-VECTOR" "PT2" "GLOBAL" "COMPACT-OFFSET")
      (%names (%expand "(soa-vector pt2 :address-space :global :align :compact-offset)"))))

(define-test (soa-vector-types small-vector-members-accepted)
  (%register-fixture *particle-source*)
  (is equal '("SOA-VECTOR" "PARTICLE" "GLOBAL" "COMPACT")
      (%names (%expand "(soa-vector particle :address-space :global :align :compact)"))))

(define-test (soa-vector-types direction-key-dropped)
  "As for vector: :direction (from the in-/out- aliases, 220) is accepted and not canonical."
  (%register-fixture)
  (is equal '("SOA-VECTOR" "PT2" "GLOBAL" "COMPACT")
      (%names (%expand "(soa-vector pt2 :address-space :global :align :compact :direction :in)"))))

(define-test (soa-vector-types canonical-is-a-fixed-point)
  (%register-fixture)
  (let ((once (%expand "(soa-vector pt2 :address-space :global :align :compact)")))
    (is equal (%names once) (%names (crisp.compiler::expand-storage-handle-type-specifier once)))))

;;; --------------------------------------------------------------------------
;;; 2. Malformed specs (vector's rules)
;;; --------------------------------------------------------------------------

(define-test (soa-vector-types bare-is-incomplete)
  (%register-fixture)
  (fail (%expand "(soa-vector)") 'crisp.compiler::crisp-incomplete-type-error))

(define-test (soa-vector-types bad-align-rejected)
  (%register-fixture)
  (true (%error-text "(soa-vector pt2 :address-space :global :align :diagonal)")))

(define-test (soa-vector-types positional-arg-rejected)
  (%register-fixture)
  (true (%error-text "(soa-vector pt2 4 :address-space :global :align :compact)")))

(define-test (soa-vector-types length-key-rejected)
  "Like vector, the type carries no length (the design doc's :length key is a doc fix)."
  (%register-fixture)
  (true (%error-text "(soa-vector pt2 :address-space :global :align :compact :length 20)")))

;;; --------------------------------------------------------------------------
;;; 3. Element and member rules (D6)
;;; --------------------------------------------------------------------------

(define-test (soa-vector-types scalar-element-rejected)
  (%register-fixture)
  (true (%mentions "soa-vector element type must be a def-struct"
                   (%error-text "(soa-vector float :address-space :global :align :compact)"))))

(define-test (soa-vector-types record-element-rejected)
  (%register-fixture)
  (true (%mentions "soa-vector element type must be a def-struct"
                   (%error-text "(soa-vector rec :address-space :global :align :compact)"))))

(define-test (soa-vector-types bool-member-rejected)
  (%register-fixture)
  (let ((text (%error-text "(soa-vector flagged :address-space :global :align :compact)")))
    (true (%mentions "soa-vector members must be scalars or small vectors" text))
    (true (%mentions "a bool member is not supported" text))))

(define-test (soa-vector-types nested-struct-member-rejected)
  (%register-fixture)
  (true (%mentions "soa-vector members must be scalars or small vectors"
                   (%error-text "(soa-vector holder :address-space :global :align :compact)"))))

(define-test (soa-vector-types array-member-rejected)
  (%register-fixture)
  (true (%mentions "soa-vector members must be scalars or small vectors"
                   (%error-text "(soa-vector arrayed :address-space :global :align :compact)"))))

(define-test (soa-vector-types branded-member-rejected)
  (%register-fixture)
  (true (%mentions "branded members are not supported in a soa-vector"
                   (%error-text "(soa-vector stamped :address-space :global :align :compact)"))))

;;; --------------------------------------------------------------------------
;;; 4. Field layout (D1, D5).  (%soa-field-layout struct-name pitch)
;;;    => (values field-starts footprint), all in bytes.
;;; --------------------------------------------------------------------------

(defun %layout (struct-string pitch)
  (multiple-value-list
   (crisp.compiler::%soa-field-layout (%spec struct-string) pitch)))

(define-test (soa-vector-types layout-pt2)
  ;; |x0 x1 x2|y0 y1 y2|  -> x at 0, y at 12, footprint 24
  (%register-fixture)
  (is equal '((0 12) 24) (%layout "pt2" 3)))

(define-test (soa-vector-types layout-padding)
  ;; |t0 t1 t2|pad|w0 w1 w2|  -> char array ends at 3, float array aligned up to 4
  (%register-fixture)
  (is equal '((0 4) 16) (%layout "mixed" 3)))

(define-test (soa-vector-types layout-small-vectors)
  ;; pos float4 (16/16) : 0   .. 80
  ;; vel float3 (16/16) : 80  .. 160   <- 16 bytes per float3, not 12
  ;; mass half  (2/2)   : 160 .. 170
  ;; id  uint   (4/4)   : 172 .. 192   <- aligned up from 170
  (%register-fixture *particle-source*)
  (is equal '((0 80 160 172) 192) (%layout "particle" 5)))

(define-test (soa-vector-types layout-pitch-zero)
  (%register-fixture)
  (is equal '((0 0) 0) (%layout "pt2" 0)))

(define-test (soa-vector-types layout-mix)
  ;; h half (2/2) : 0 .. 6 | pad | f float (4/4) : 8 .. 20 | pad | d double (8/8) : 24 .. 48
  (%register-fixture)
  (is equal '((0 8 24) 48) (%layout "mix" 3)))

;;; --------------------------------------------------------------------------
;;; 5. The layout as a Crisp form (step 3).  (%soa-layout-form struct pitch-form [member]) is what
;;;    footprint~ (and later the (x~ sv) view) compiles; it must agree with the numbers above.
;;;    It is evaluated here with PITCH bound, + * / as ulong arithmetic.
;;; --------------------------------------------------------------------------

(defun %eval-layout-form (form pitch)
  "Evaluates a %soa-layout-form result: NUL literals, the symbol PITCH, and + * / (truncating)."
  (cond ((and (symbolp form) (string= (symbol-name form) "PITCH")) pitch)
        ((symbolp form)
         (let ((name (symbol-name form)))
           (parse-integer name :end (- (length name) 2))))
        (t (let ((args (mapcar (lambda (f) (%eval-layout-form f pitch)) (rest form))))
             (ecase (intern (symbol-name (first form)) :keyword)
               (:+ (apply #'+ args))
               (:* (apply #'* args))
               (:/ (truncate (first args) (second args))))))))

(defun %form-layout (struct-string pitch)
  "Like %layout, but from the Crisp form: (field-starts footprint)."
  (let* ((s (%spec struct-string))
         (def (crisp.compiler::find-struct-definition-by-name s))
         (members (mapcar #'first (crisp.compiler::%soa-runtime-members def))))
    (list (mapcar (lambda (m) (%eval-layout-form (crisp.compiler::%soa-layout-form s 'pitch m) pitch))
                  members)
          (%eval-layout-form (crisp.compiler::%soa-layout-form s 'pitch) pitch))))

(define-test (soa-vector-types layout-form-agrees)
  (%register-fixture)
  (dolist (s '("pt2" "mixed" "mix"))
    (dotimes (pitch 10)
      (is equal (%layout s pitch) (%form-layout s pitch)
          "~a at pitch ~d" s pitch))))

(define-test (soa-vector-types layout-plan-padding)
  ;; Aligning up is emitted only where an earlier member's size can leave the offset misaligned.
  (%register-fixture)
  (flet ((pads (s) (mapcar (lambda (p) (getf p :pad-p))
                           (crisp.compiler::%soa-layout-plan (%spec s)))))
    (is equal '(nil nil) (pads "pt2"))
    (is equal '(nil t)   (pads "mixed"))
    (is equal '(nil t t) (pads "mix"))))

(define-test (soa-vector-types layout-form-unknown-member)
  (%register-fixture)
  (fail (crisp.compiler::%soa-layout-form (%spec "pt2") 'pitch 'z)))

;;; --------------------------------------------------------------------------
;;; Run
;;; --------------------------------------------------------------------------

(test 'soa-vector-types)

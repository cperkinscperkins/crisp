;;;; Crisp - Lisp for Developing GPU Kernels
;;;; Copyright (c) 2025 Christopher Perkins
;;;;
;;;; Licensed under the Apache License v2.0 with LLVM Exceptions. See LICENSE file in the project root.
;;;; SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

;; src/analysis/compile-time.lisp
(in-package :crisp.compiler)

;;;; ----------------------------------------------------------------------
;;;; Endeavour 238 -- compile-time evaluation
;;;; See tests/spec/238-c-t-evaluations/c-t-evaluations.md.
;;;;
;;;; ct-eval is a RESTRICTED INTERPRETER over Crisp forms: a fixed set of forms, no recursion, so every
;;;; evaluation terminates and Crisp stays non-Turing-complete.  It never calls Lisp EVAL.  It reads the
;;;; program where the analyzer knows it: a variable's type (type-of), a storage handle's :c-t properties
;;;; (element-type~, address-space~, ...), a struct's own :c-t members.  c-t-assert and c-t-output run
;;;; on it, at top level (through %c-t-form) and in any body (as analyzers) -- BUG 114.
;;;; Endeavours 240 (def-type-function, def-constraint) and 242 (type-is / value-is) build on it.
;;;;
;;;; Values: integers, floats, booleans (T / NIL), keywords, strings, and types (ct-type).
;;;; ----------------------------------------------------------------------

(defstruct (ct-type (:constructor %ct-type (spec)))
  "A type as a compile-time value.  SPEC is the parsed type specifier (parse-type-specifier's result,
   or a variable's type as the analyzer holds it -- a mangled record name for a storage handle)."
  spec)

(defvar *ct-env* nil
  "The analyzer environment (a list of parameter-def) ct-eval reads variables' types from.  NIL at top
   level.")

(defvar *ct-locals* nil
  "ct-eval's own let bindings: an alist (symbol-name . value), innermost first.")

(defvar *ct-location* nil
  "The source location of the c-t form being evaluated, for error messages.")

(defvar *238-output-seen* (make-hash-table :test 'equal)
  "c-t-output lines already printed in this compile, keyed (location form-text line) for a body form
   (D8: once per form and instantiation -- the two passes and the _GRAD copy print nothing new).
   Reset by initialize-expression-analyzers, i.e. once per compile.  A plain table: clrhash of a weak
   table corrupts it (SBCL 2.5.11).")

(defvar *238-toplevel-seen* (make-hash-table :test 'eq)
  "Top-level c-t-output forms already printed in this compile, keyed by the form itself (the same cons
   is visited by both passes).  Reset with *238-output-seen*.")

(defun %238-reset-output ()
  "Forgets what c-t-output printed: a new compile prints again."
  (clrhash *238-output-seen*)
  (clrhash *238-toplevel-seen*))

;;; ---------------------------------------------------------------- errors and names

(defun %ct-fail (fmt &rest args)
  "Signals a crisp-compiler-error at the current c-t form's location."
  (error 'crisp-compiler-error :message (apply #'format nil fmt args) :source-location *ct-location*))

(defun %ct-head (form)
  "The upper-case name of FORM's head symbol, or NIL."
  (and (consp form) (symbolp (car form)) (symbol-name (car form))))

(defun %ct-text (form)
  "FORM as Crisp source text, lower case, no package prefixes."
  (let ((*print-pretty* nil))
    (format nil "~(~a~)" form)))

(defun %ct-type-name (spec)
  "SPEC spelled the way a Crisp author writes it: a mangled record name is unmangled, (complex half)
   not COMPLEX_HALF."
  (let ((un (and spec (symbolp spec) (ignore-errors (unmangle-template-struct-name spec)))))
    (%ct-text (cl:cond ((and (consp un) (rest un)) un)
                    (t spec)))))

(defun %ct-show-value (v)
  "V as text for a message or c-t-output."
  (cl:cond ((stringp v) v)
        ((eq v t) "true")
        ((null v) "false")
        ((ct-type-p v) (%ct-type-name (ct-type-spec v)))
        ((keywordp v) (format nil "~(~s~)" v))
        (t (format nil "~a" v))))

;;; ---------------------------------------------------------------- types

(defun %ct-type-spec-of (form)
  "The parsed type specifier FORM spells, or NIL if FORM does not spell a type.
   Endeavour 240 (D3): with ct-eval locals bound (a type function's parameters, a let), a list spelling
   has them substituted first, so (complex T) is built at T.  (D8) A list spelling is remembered
   (%240-remember-spelling), for the type positions a type function's result reaches."
  (let ((form (if (and (consp form) *ct-locals*) (%240-substitute-locals form) form)))
    (and (or (symbolp form) (consp form))
         (not (keywordp form))
         (handler-case (let ((spec (parse-type-specifier form)))
                         (when (and spec (valid-type-p spec))
                           (%240-remember-spelling form spec)
                           spec))
           (error () nil)))))

(defparameter *238-handle-heads* '("CELL" "STORAGE" "VECTOR" "MATRIX" "TENSOR" "SOA-VECTOR")
  "Heads of the storage handle type constructors.")

(defun %ct-unmangled-head (spec)
  "The constructor name of SPEC -- its head for a list, its unmangled head for a mangled record name."
  (cl:cond ((consp spec) (and (symbolp (first spec)) (symbol-name (first spec))))
        ((symbolp spec)
         (let ((un (ignore-errors (unmangle-template-struct-name spec))))
           (and (consp un) (rest un) (symbolp (first un)) (symbol-name (first un)))))))

(defun %ct-storage-handle-p (spec)
  "T when SPEC is a storage handle type (cell, vector, matrix, tensor, soa-vector, storage)."
  (and (member (%ct-unmangled-head (resolve-type-alias spec)) *238-handle-heads* :test #'equal) t))

(defun %ct-canonical (spec)
  "SPEC with aliases resolved and a storage handle list form mangled to its record name, so two
   spellings of one type compare equal."
  (let ((r (resolve-type-alias spec)))
    (if (and (consp r) (member (%ct-unmangled-head r) *238-handle-heads* :test #'equal))
        (or (ignore-errors (mangle-template-struct-name (first r) (rest r))) r)
        r)))

(defun %ct-type= (a b)
  "T when type specs A and B name the same type."
  (let ((ca (%ct-canonical a)) (cb (%ct-canonical b)))
    (or (and (symbolp ca) (symbolp cb) (string= (symbol-name ca) (symbol-name cb)))
        (equal ca cb)
        (and (ignore-errors (type-equal-p ca cb)) t))))

(defun %ct-crisp-type (spec)
  "The *crisp-types* entry of SPEC's base type (a scalar, a hardware vector, a struct...), or NIL."
  (let* ((r (resolve-type-alias spec))
         (b (and (symbolp r) (get-type-base r))))
    (and b (symbolp b)
         (or (gethash b *crisp-types*)
             (gethash (intern (symbol-name b) :crisp-language) *crisp-types*)
             (gethash (intern (symbol-name b) :crisp.compiler) *crisp-types*)))))

(defun %ct-category (spec)
  "SPEC's category: :signed-int :unsigned-int :float :device-vector :struct :record ... or NIL.
   bool answers :bool (it is an :unsigned-int in codegen, but no integer at compile time -- D3)."
  (let ((r (resolve-type-alias spec)))
    (cl:cond ((%bool-type-p r) :bool)
          ((let ((ct (%ct-crisp-type r))) (and ct (crisp-type-category ct))))
          ((and (symbolp r) (ignore-errors (lookup-struct-definition r))) :struct))))

(defun %ct-type-arg (form who)
  "Evaluates FORM to a type spec, or signals that WHO wanted a type."
  (let ((v (ct-eval form)))
    (unless (ct-type-p v)
      (%ct-fail "~a expects a type; ~a is ~a" who (%ct-text form) (%ct-show-value v)))
    (ct-type-spec v)))

;;; ---------------------------------------------------------------- built-in predicates

(defparameter *238-type-predicates*
  '(("IS-SCALAR?"          . %ct-scalar-p)
    ("IS-INTEGER?"         . %ct-integer-p)
    ("IS-FLOATING-POINT?"  . %ct-floating-point-p)
    ("IS-SIGNED?"          . %ct-signed-p)
    ("IS-HARDWARE-VECTOR?" . %ct-hardware-vector-p)
    ("IS-ORDERABLE?"       . %ct-orderable-p)
    ("IS-COMPLEX?"         . %ct-complex-p)
    ("IS-STRUCT?"          . %ct-struct-p)
    ("IS-RECORD?"          . %ct-record-p)
    ("IS-ENUMERATION?"     . %ct-enumeration-p)
    ("IS-STORAGE-HANDLE?"  . %ct-storage-handle-p))
  "The built-in type predicates: name -> a function of one type spec.")

(defun %ct-scalar-p (spec)
  "A base numeric type: the integers, the floats, bool, and whatever is built on one (a qint, a
   derived type).  Not a hardware vector, a struct, complex or a handle."
  (and (member (%ct-category spec) '(:signed-int :unsigned-int :float :bool)) t))

(defun %ct-integer-p (spec)
  "The signed and unsigned integers, and a qint (an integer at heart, 205).  Not bool (D3)."
  (and (member (%ct-category spec) '(:signed-int :unsigned-int)) t))

(defun %ct-floating-point-p (spec)
  "half, bfloat16, float, double (and a type derived from one)."
  (eq (%ct-category spec) :float))

(defun %ct-signed-p (spec)
  "The signed integers and the floats."
  (and (member (%ct-category spec) '(:signed-int :float)) t))

(defun %ct-hardware-vector-p (spec)
  "float4, long2, uchar3 ...: the device vector types."
  (eq (%ct-category spec) :device-vector))

(defun %ct-orderable-p (spec)
  "Types with < and >: the scalars but bool."
  (and (member (%ct-category spec) '(:signed-int :unsigned-int :float)) t))

(defun %ct-complex-p (spec)
  "(complex T), endeavour 224."
  (equal (%ct-unmangled-head (resolve-type-alias spec)) "COMPLEX"))

(defun %ct-struct-p (spec)
  "A def-struct type (complex is one)."
  (eq (%ct-category spec) :struct))

(defun %ct-record-p (spec)
  "A def-record type (the storage handles are records)."
  (or (eq (%ct-category spec) :record)
      (and (%ct-storage-handle-p spec) t)))

(defun %ct-enumeration-p (spec)
  "A def-enumeration type."
  (let ((r (resolve-type-alias spec)))
    (and (symbolp r) (%ct-enumeration r) t)))

(defun %ct-enumeration (name)
  "The enumeration-def named NAME (any package), or NIL."
  (or (gethash name *crisp-enums*)
      (let ((found nil))
        (maphash (lambda (k v) (when (and (symbolp k) (string= (symbol-name k) (symbol-name name))) (setf found v)))
                 *crisp-enums*)
        found)))

(defun %ct-generated-predicate-target (name)
  "For NAME spelled IS-XXXX?, the symbol XXXX when it names an enumeration, a struct or a derived type --
   the types whose definitions generate an is-XXXX? predicate -- else NIL."
  (let* ((len (length name))
         (x (and (> len 4) (string= "IS-" (subseq name 0 3)) (char= #\? (cl:char name (1- len)))
                 (subseq name 3 (1- len))))
         (sym (and x (or (find-symbol x :crisp-language) (find-symbol x :crisp.compiler)))))
    (and sym
         (or (%ct-enumeration sym)
             (ignore-errors (lookup-struct-definition sym))
             (gethash sym *type-derivation-graph*))
         sym)))

(defun %ct-generated-predicate (sym arg-form)
  "(is-XXXX? arg) for XXXX = SYM: an enumeration's tests a value (ARG a keyword member), a struct's or
   derived type's tests a type (ARG the type XXXX)."
  (let ((enum (%ct-enumeration sym)))
    (if enum
        (let ((v (ct-eval arg-form)))
          (and (keywordp v) (assoc v (enumeration-def-members enum)) t))
        (%ct-type= (%ct-type-arg arg-form (format nil "is-~(~a~)?" sym)) sym))))

;;; ---------------------------------------------------------------- sizeof

(defun %ct-module ()
  "The module being compiled, or NIL outside a compile."
  (and *compiler-session* (compiler-session-module *compiler-session*)))

(defun %ct-sizeof (form)
  "(sizeof T) at compile time: LLVM's ABI size of the type codegen emits for T, under the module's data
   layout (Crisp's modules carry none, so LLVM's default -- what opt folds the runtime sizeof with; PTX
   and SPV agree, probed 2027-01-01).  A storage handle is refused (D4)."
  (unless (= (length form) 2)
    (%ct-fail "sizeof expects one type: (sizeof T)"))
  (let* ((arg (second form))
         (head (%ct-head arg))
         (expression-p (or (and (symbolp arg) (or (%ct-lookup-var arg) (assoc (symbol-name arg) *ct-locals* :test #'string=)))
                           (member head '("TYPE-OF" "QUOTE" "IF" "COND" "LET") :test #'equal)
                           (and head (plusp (length head)) (char= #\~ (cl:char head (1- (length head)))))))
         (spec (or (and (not expression-p) (%ct-type-spec-of arg))
                   (%ct-type-arg arg "sizeof"))))
    (when (%ct-storage-handle-p spec)
      (%ct-fail "(sizeof ~a): a storage handle has no compile-time size; (sizeof (element-type~~ v)) is its element's"
                (if (ct-type-p (ignore-errors (ct-eval arg))) (%ct-text arg) (%ct-type-name spec))))
    ;; At top level no session is bound (the walk runs before codegen): lower the type under a
    ;; temporary module.  LLVM types belong to the context, not the module, and a struct's type is
    ;; cached on its definition, so codegen later reuses the same type.
    (let* ((own (%ct-module))
           (module (or own (crisp.llvm-bindings::llvm-module-create "crisp-ct-sizeof")))
           (*compiler-session* (if own *compiler-session* (make-compiler-session :module module))))
      (unwind-protect
           (let* ((layout (or (ignore-errors (crisp.llvm-bindings::llvm-get-data-layout-str module)) ""))
                  (td (crisp.llvm-bindings::llvm-create-target-data layout)))
             (unwind-protect
                  (let* ((ty (crisp-type-to-llvm-type spec module))
                         (n (crisp.llvm-bindings::llvm-abi-size-of-type td ty)))
                    (log:debug "238 sizeof ~a = ~d (layout ~s, ~:[temporary~;session~] module)"
                               (%ct-type-name spec) n layout own)
                    n)
               (crisp.llvm-bindings::llvm-dispose-target-data td)))
        (unless own (crisp.llvm-bindings::llvm-dispose-module module))))))

;;; ---------------------------------------------------------------- reading the program

(defun %ct-lookup-var (sym)
  "The parameter-def of variable SYM in *ct-env*, or NIL."
  (and *ct-env* (symbolp sym)
       (or (find-variable-in-env sym *ct-env*)
           (find (symbol-name sym) *ct-env*
                 :key (lambda (p) (let ((n (parameter-def-name p))) (and n (symbol-name n))))
                 :test #'equal))))

(defun %ct-type-of (form)
  "(type-of x): the type of variable x."
  (let ((x (second form)))
    (unless (and (= (length form) 2) (symbolp x))
      (%ct-fail "type-of expects one variable: (type-of x)"))
    (let ((p (%ct-lookup-var x)))
      (unless p
        (%ct-fail "(type-of ~a): ~a is not a variable here" (%ct-text x) (%ct-text x)))
      (%ct-type (parameter-def-type p)))))

(defun %ct-property (form)
  "(prop~ x): a :c-t property of x's type -- a storage handle's element-type~ / address-space~ /
   align~ / num-dims~ ..., or a def-struct's own :c-t member.  x is a variable or a type.  The accessor macro
   is never expanded (it ignores its argument); the value comes from the record definition of x's type."
  (let* ((name (%ct-head form))
         (prop (subseq name 0 (1- (length name))))
         (arg (second form))
         (p (and (symbolp arg) (%ct-lookup-var arg)))
         (spec (if p (parameter-def-type p) (%ct-type-arg arg name)))
         (canon (%ct-canonical spec))
         (sd (and (symbolp canon) (ignore-errors (lookup-struct-definition canon)))))
    (unless sd
      (%ct-fail "~a is not known at compile time: ~a has no compile-time properties" (%ct-text form) (%ct-type-name spec)))
    (let ((m (find-if (lambda (m) (and (consp m) (symbolp (first m)) (string= (symbol-name (first m)) prop)))
                      (crisp-struct-definition-members sd))))
      (cl:cond ((null m)
             (%ct-fail "~a is not known at compile time: ~a has no property ~(~a~)" (%ct-text form) (%ct-type-name spec) prop))
            ((and (eq (third m) :c-t) (fourth m))
             (let ((v (fourth m)))
               (if (and (symbolp (second m)) (string= (symbol-name (second m)) "TYPE-SPEC"))
                   (%ct-type v)
                   (%parse-ct-literal v))))
            (t (%ct-fail "~a is a runtime value, not known at compile time" (%ct-text form)))))))

;;; ---------------------------------------------------------------- the evaluator

(defun %ct-boolean (form)
  "Evaluates FORM, which must be true or false."
  (let ((v (ct-eval form)))
    (unless (member v '(t nil))
      (%ct-fail "~a is ~a, not true or false" (%ct-text form) (%ct-show-value v)))
    v))

(defun %ct-number (form)
  "Evaluates FORM, which must be a number."
  (let ((v (ct-eval form)))
    (unless (numberp v)
      (%ct-fail "~a is ~a, not a number" (%ct-text form) (%ct-show-value v)))
    v))

(defun %ct-equal (a b)
  "Crisp's = on two compile-time values: numbers, keywords, booleans, strings, types."
  (cl:cond ((and (numberp a) (numberp b)) (= a b))
        ((and (ct-type-p a) (ct-type-p b)) (%ct-type= (ct-type-spec a) (ct-type-spec b)))
        ((and (stringp a) (stringp b)) (string= a b))
        ((or (ct-type-p a) (ct-type-p b) (and (numberp a) (not (numberp b))) (and (numberp b) (not (numberp a))))
         (%ct-fail "= cannot compare ~a with ~a" (%ct-show-value a) (%ct-show-value b)))
        (t (eq a b))))

(defun %ct-arith (name args)
  "+ - * / min max over compile-time numbers.  / truncates two integers, as Crisp's does."
  (let ((ns (mapcar #'%ct-number args)))
    (when (null ns) (%ct-fail "(~(~a~)) needs arguments" name))
    (cl:cond ((string= name "+") (reduce #'+ ns))
          ((string= name "*") (reduce #'* ns))
          ((string= name "-") (if (rest ns) (reduce #'- ns) (- (first ns))))
          ((string= name "MIN") (reduce #'min ns))
          ((string= name "MAX") (reduce #'max ns))
          ((string= name "/")
           (reduce (lambda (a b)
                     (when (zerop b) (%ct-fail "compile-time division by zero"))
                     (if (and (integerp a) (integerp b)) (cl:truncate a b) (/ a b)))
                   ns)))))

(defun %ct-compare (name args)
  "< <= > >= over compile-time numbers (chained, as Lisp's)."
  (let ((ns (mapcar #'%ct-number args))
        (fn (cdr (assoc name '(("<" . <) ("<=" . <=) (">" . >) (">=" . >=)) :test #'string=))))
    (when (< (length ns) 2) (%ct-fail "(~(~a~)) needs two arguments" name))
    (and (apply fn ns) t)))

(defun %ct-eval-symbol (sym)
  "A symbol: a ct-eval let binding, true/false, a typed literal, a type -- or an error naming it."
  (let ((name (symbol-name sym)))
    (let ((local (assoc name *ct-locals* :test #'string=)))
      (when local (return-from %ct-eval-symbol (cdr local))))
    (cl:cond ((string= name "TRUE") t)
          ((string= name "FALSE") nil)
          ((%ct-lookup-var sym)
           (%ct-fail "~a is a runtime value; did you mean (type-of ~a)?" (%ct-text sym) (%ct-text sym)))
          ((numberp (%parse-ct-literal sym)) (%parse-ct-literal sym))
          ((%ct-type-spec-of sym) (%ct-type (%ct-type-spec-of sym)))
          (t (%ct-fail "~a is not known at compile time" (%ct-text sym))))))

(defun %ct-eval-let (form)
  "(let ((v e) ...) body...): sequential, as Crisp's let is."
  (let ((*ct-locals* *ct-locals*)
        (result nil))
    (dolist (b (second form))
      (unless (and (consp b) (symbolp (first b)) (= (length b) 2))
        (%ct-fail "let binding ~a is not (name value)" (%ct-text b)))
      (push (cons (symbol-name (first b)) (ct-eval (second b))) *ct-locals*))
    (dolist (f (cddr form) result)
      (setf result (ct-eval f)))))

(defun %ct-eval-cond (form)
  "(cl:cond (test body...) ... (else body...))."
  (dolist (clause (rest form) (%ct-fail "~a: no clause was true and there is no else" (%ct-text form)))
    (unless (consp clause) (%ct-fail "cond clause ~a is not a list" (%ct-text clause)))
    (when (or (equal (and (symbolp (first clause)) (symbol-name (first clause))) "ELSE")
              (%ct-boolean (first clause)))
      (let ((result nil))
        (dolist (f (rest clause)) (setf result (ct-eval f)))
        (cl:return result)))))

(defun %ct-eval-call (form)
  "A list form: a form the evaluator knows, or a type spelled as a list, or an error naming it.
   Endeavour 240: a call of a def-type-function / def-constraint, and the constraint helpers
   type-has-prop? and is-substitutable-for? (their names are refused to definitions)."
  (let ((name (%ct-head form))
        (args (rest form)))
    (cl:cond
      ((null name) (%ct-fail "~a is not known at compile time" (%ct-text form)))
      ((%240-entry name) (%240-call (%240-entry name) form))
      ((string= name "TYPE-HAS-PROP?") (%240-type-has-prop form))
      ((string= name "IS-SUBSTITUTABLE-FOR?") (%240-substitutable form))
      ((string= name "QUOTE")
       (let ((x (second form)))
         (cl:cond ((or (keywordp x) (numberp x) (stringp x)) x)
               ((%ct-type-spec-of x) (%ct-type (%ct-type-spec-of x)))
               (t (%ct-fail "'~a is not a type" (%ct-text x))))))
      ((string= name "AND") (every #'%ct-boolean args))
      ((string= name "OR") (and (some #'%ct-boolean args) t))
      ((string= name "NOT")
       (unless (= (length args) 1) (%ct-fail "not expects one argument"))
       (not (%ct-boolean (first args))))
      ((string= name "IF")
       (unless (= (length args) 3) (%ct-fail "if expects (if test then else) at compile time"))
       (if (%ct-boolean (first args)) (ct-eval (second args)) (ct-eval (third args))))
      ((string= name "COND") (%ct-eval-cond form))
      ((string= name "LET") (%ct-eval-let form))
      ((member name '("+" "-" "*" "/" "MIN" "MAX") :test #'string=) (%ct-arith name args))
      ((member name '("<" "<=" ">" ">=") :test #'string=) (%ct-compare name args))
      ((string= name "=")
       (when (< (length args) 2) (%ct-fail "= needs two arguments"))
       (let ((vs (mapcar #'ct-eval args)))
         (every (lambda (b) (%ct-equal (first vs) b)) (rest vs))))
      ((string= name "!=")
       (unless (= (length args) 2) (%ct-fail "!= needs two arguments"))
       (not (%ct-equal (ct-eval (first args)) (ct-eval (second args)))))
      ((member name '("EQ" "EQL" "EQUAL" "EQUALP" "/=") :test #'string=)
       (%ct-fail "Crisp has no ~a: compare values, including enum keywords and types, with =" name))
      ((string= name "TYPE-EQUAL")
       (unless (= (length args) 2) (%ct-fail "type-equal needs two types"))
       (%ct-type= (%ct-type-arg (first args) "type-equal") (%ct-type-arg (second args) "type-equal")))
      ((string= name "TYPE-OF") (%ct-type-of form))
      ((string= name "SIZEOF") (%ct-sizeof form))
      ((assoc name *238-type-predicates* :test #'string=)
       (unless (= (length args) 1) (%ct-fail "~(~a~) expects one type" name))
       (funcall (cdr (assoc name *238-type-predicates* :test #'string=))
                (%ct-type-arg (first args) (string-downcase name))))
      ((and (= (length args) 1) (%ct-generated-predicate-target name))
       (%ct-generated-predicate (%ct-generated-predicate-target name) (first args)))
      ((and (= (length args) 1) (> (length name) 1) (char= #\~ (cl:char name (1- (length name)))))
       (%ct-property form))
      ((%ct-type-spec-of form) (%ct-type (%ct-type-spec-of form)))
      (t (%ct-fail "~a is not known at compile time" (%ct-text form))))))

(defun ct-eval (form)
  "Evaluates the Crisp FORM at compile time.  Reads variables' types from *ct-env*.  Returns an integer,
   a float, T / NIL (true / false), a keyword, a string or a ct-type; signals a crisp-compiler-error
   naming the sub-form it cannot evaluate."
  (cl:cond ((stringp form) form)
        ((numberp form) form)
        ((keywordp form) form)
        ((symbolp form) (%ct-eval-symbol form))
        ((consp form) (%ct-eval-call form))
        (t (%ct-fail "~a is not known at compile time" (%ct-text form)))))

;;; ---------------------------------------------------------------- c-t-assert / c-t-output

(defun %ct-message (parts)
  "The message parts of a c-t form, each evaluated at compile time, joined by spaces.  A part that
   cannot be evaluated is noted in place (chapter 41)."
  (format nil "~{~a~^ ~}"
          (mapcar (lambda (p)
                    (if (stringp p)
                        p
                        (handler-case (%ct-show-value (ct-eval p))
                          (crisp-compiler-error ()
                            (format nil "<~a is not known at compile time>" (%ct-text p))))))
                  parts)))

(defun %ct-run-assert (form)
  "(c-t-assert test part...): the test must be true; false stops compilation with the message."
  (when (< (length form) 2)
    (%ct-fail "c-t-assert expects (c-t-assert test message...)"))
  (let* ((test (second form))
         (v (ct-eval test)))
    (unless (member v '(t nil))
      (%ct-fail "c-t-assert: the test must be true or false; ~a is ~a" (%ct-text test) (%ct-show-value v)))
    (log:debug "238 c-t-assert ~a -> ~a" (%ct-text test) (%ct-show-value v))
    (unless v
      (error 'crisp-compiler-error
             :message (format nil "Compile-Time Assertion Failed: ~a"
                              (if (cddr form) (%ct-message (cddr form)) (%ct-text test)))
             :source-location *ct-location*))
    t))

(defun %ct-run-output (form toplevel-p)
  "(c-t-output part...): prints the parts, evaluated at compile time, once per form and line (D8)."
  (let ((line (%ct-message (rest form))))
    (unless (if toplevel-p
                (gethash form *238-toplevel-seen*)
                (gethash (list *ct-location* (%ct-text form) line) *238-output-seen*))
      (if toplevel-p
          (setf (gethash form *238-toplevel-seen*) t)
          (setf (gethash (list *ct-location* (%ct-text form) line) *238-output-seen*) t))
      (format *standard-output* "~&~a~%" line))
    t))

(defun %ct-run (form env location &optional toplevel-p)
  "Runs the c-t form FORM (c-t-assert or c-t-output) against analyzer environment ENV."
  (let ((*ct-env* env)
        (*ct-locals* nil)
        (*ct-location* location))
    (if (equal (%ct-head form) "C-T-ASSERT")
        (%ct-run-assert form)
        (%ct-run-output form toplevel-p))))

(defun %c-t-form (form)
  "Top level: what the c-t-assert / c-t-output macros expand to, evaluated by the compile walk (the
   top-level visitor evals what is not a definition).  In a body the analyzer takes the form instead."
  (%ct-run form nil nil t)
  nil)

(defun analyze-c-t-form (expr env context location)
  "Analyzer for c-t-assert / c-t-output in a body (and their expansion, (%c-t-form 'form), should a
   walker have expanded the macro): evaluates with the body's environment, emits no code (BUG 114)."
  (declare (ignore context))
  (let ((form (if (equal (%ct-head expr) "%C-T-FORM")
                  (let ((q (second expr))) (if (equal (%ct-head q) "QUOTE") (second q) q))
                  expr)))
    (%ct-run form env location)
    (make-semantic-literal :value-type 'void :value nil :source-location location)))

(defun register-238-compile-time-analyzers ()
  "Registers the c-t forms' analyzers (endeavour 238), under both packages' symbols.
   Endeavour 240: also clears the compile's type functions and constraints (once per compile, from
   initialize-compiler), their provisional marks and the remembered spellings (%240-reset)."
  (dolist (name '("C-T-ASSERT" "C-T-OUTPUT" "%C-T-FORM"))
    (dolist (pkg '(:crisp.compiler :crisp-language))
      (multiple-value-bind (sym status) (find-symbol name pkg)
        (when status
          (setf (gethash sym *expression-analyzers*) #'analyze-c-t-form)))))
  (%238-reset-output)
  (%240-reset))

(defun %238-c-t-form-p (form)
  "T for a c-t-assert / c-t-output form, or its expansion (%c-t-form 'form)."
  (and (member (%ct-head form) '("C-T-ASSERT" "C-T-OUTPUT" "%C-T-FORM") :test #'equal) t))

(defun %238-strip-c-t-forms (form)
  "FORM with every c-t-assert / c-t-output replaced by (compiler-no-op), for the AD path (D7): the
   gradient has no use for them, and the forward analyzes the original body, so each is evaluated once,
   in the primal.  (Passing them through whole cannot work: the backward walk reads a two-element
   statement such as (%c-t-form 'form) as a (var expr) binding.)  Quoted data is not entered.  Rebuilds
   ONLY what changed -- an untouched form keeps its identity (EQ), which later passes rely on."
  (cl:cond ((atom form) form)
           ((%238-c-t-form-p form) (list 'compiler-no-op))
           ((equal (%ct-head form) "QUOTE") form)
           ((cdr (last form)) form)
           (t (let ((new (mapcar #'%238-strip-c-t-forms form)))
                (if (every #'eq new form) form new)))))

;;;; ======================================================================
;;;; Endeavour 240 -- def-type-function and def-constraint
;;;; See tests/spec/240-def-type-function/def-type-function.md.  The macros are in src/macros.lisp; the type
;;;; positions call in from environment, hierarchy, validation, structs, macros, analysis/{core,ops,structs}
;;;; and metadata.  Folded from the overlay 2027-01-01.
;;;; ======================================================================

(defstruct (ct-function (:constructor %make-ct-function (name kind params body form)))
  "Endeavour 240.  A def-type-function (KIND :type) or def-constraint (KIND :constraint): its NAME (a
   symbol), PARAMS (symbols), BODY (the forms ct-eval runs) and its defining FORM."
  name kind params body form)

(defvar *240-ct-functions* (make-hash-table :test 'equal)
  "Endeavour 240.  This compile's def-type-functions and def-constraints, by symbol name.  Cleared per
   compile, with the analyzers (register-238-compile-time-analyzers -> %240-reset).")

(defvar *240-call-stack* nil
  "Endeavour 240.  The names (strings) of the type functions and constraints being evaluated, innermost
   first.  A call of one already here would recurse (D6).")

(defvar *240-provisional* (make-hash-table :test 'equal)
  "Endeavour 240.  Names registered only by %240-pre-register-forms, ahead of the walk.  The walk's own
   registration clears the mark; until then a def-function of the name is not yet a clash (the source
   order decides which definition is refused, errors/11 and 17).")

(defvar *240-spellings* (make-hash-table :test 'equal)
  "Endeavour 240 (D8).  Parsed type spec -> the list spelling it was parsed from in ct-eval, e.g.
   TENSOR_FLOAT_1_GLOBAL_COMPACT_LAST -> (vector float :address-space :global :align :compact).  A type
   function's result stands in a type position as its SPELLING, so each place treats it exactly as if it
   were written out (a kernel parameter canonicalizes a spelled handle to a list; parsing gives its
   record name).  Cleared per compile.")

(defparameter *240-built-in-names*
  '("ACCUM" "BASE" "SCALE" "SIZEOF" "TYPE-OF" "TYPE-EQUAL" "TYPE-HAS-PROP?" "IS-SUBSTITUTABLE-FOR?"
    "QUOTE" "AND" "OR" "NOT" "IF" "COND" "LET" "ELSE" "TRUE" "FALSE"
    "+" "-" "*" "/" "MIN" "MAX" "<" "<=" ">" ">=" "=" "!="
    "C-T-ASSERT" "C-T-OUTPUT" "DEF-TYPE-FUNCTION" "DEF-CONSTRAINT")
  "Endeavour 240 (D7).  The names ct-eval gives a meaning of its own -- with the predicates of
   *238-type-predicates*.  A type function or constraint cannot take one.")

(defun %240-reset ()
  "Endeavour 240.  Clears the compile's type functions and constraints, their provisional marks, the
   remembered spellings and the call stack."
  (clrhash *240-ct-functions*)
  (clrhash *240-provisional*)
  (clrhash *240-spellings*)
  (setf *240-call-stack* nil))

(defun %240-entry (name)
  "The ct-function (a def-type-function or def-constraint) named NAME, a symbol or a string, or NIL."
  (and name (or (symbolp name) (stringp name))
       (gethash (if (symbolp name) (symbol-name name) name) *240-ct-functions*)))

(defun %240-kind-name (kind)
  "KIND (:type or :constraint) as a message says it."
  (if (eq kind :type) "a type function" "a constraint"))

(defun %240-call-form-p (spec)
  "Endeavour 240.  T when SPEC is a call of a def-type-function or def-constraint."
  (and (consp spec) (first spec) (symbolp (first spec)) (%240-entry (first spec)) t))

(defun %240-mentions-call-p (spec)
  "Endeavour 240.  T when the type SPEC is a type-function call, or a handle whose element is one."
  (or (%240-call-form-p spec)
      (and (consp spec) (consp (cdr spec)) (%240-call-form-p (second spec)))))

(defun %240-names-type-p (name)
  "Endeavour 240 (D7).  T when the symbol NAME is a type's name: a built-in type, a def-type alias
   (templated or not), a struct or record, an enumeration or a derived type.  (%ct-type-spec-of is no
   test: parse-type-specifier accepts any symbol.)"
  (and (or (%ct-crisp-type name)
           (nth-value 1 (gethash name *crisp-type-aliases*))
           (nth-value 1 (gethash name *crisp-template-aliases*))
           (ignore-errors (lookup-struct-definition name))
           (%ct-enumeration name)
           (nth-value 1 (gethash name *type-derivation-graph*)))
       t))

(defun %240-define-ct-function (form)
  "Endeavour 240.  Registers FORM, a (def-type-function name (P ...) body...) or (def-constraint ...),
   after checking its shape (D1) and its name (D7): not a built-in, a generated is-XXXX?, a type, a
   function, nor another definition.  The walk may visit the same form again (in another pass, or after
   %240-pre-register-forms): the same form re-registers quietly, and the name's provisional mark is
   cleared.  The body is not evaluated until a call."
  (let* ((kind (if (equal (%ct-head form) "DEF-CONSTRAINT") :constraint :type))
         (who (if (eq kind :type) "def-type-function" "def-constraint"))
         (name (second form))
         (params (third form))
         (body (cdddr form)))
    (unless (and name (symbolp name) (not (keywordp name)))
      (%ct-fail "~a: the name must be a symbol, as in (~a name (T) body)" who who))
    (unless (and (listp params)
                 (every (lambda (p) (and p (symbolp p) (not (keywordp p))
                                         (not (cl:char= #\& (cl:char (symbol-name p) 0)))))
                        params))
      (%ct-fail "~a ~(~a~): the parameters must be a list of names, as in (~a name (T) body)" who name who))
    (unless body
      (%ct-fail "~a ~(~a~) has no body" who name))
    (let* ((key (symbol-name name))
           (old (gethash key *240-ct-functions*))
           (target (%ct-generated-predicate-target key)))
      (cl:cond
        ((or (member key *240-built-in-names* :test #'string=)
             (assoc key *238-type-predicates* :test #'string=))
         (%ct-fail "~(~a~) is built in: ~a cannot redefine it" name who))
        ((and (> (length key) 1) (cl:char= #\~ (cl:char key (1- (length key)))))
         (%ct-fail "~(~a~) ends in ~~, which reads a property: ~a cannot use it" name who))
        (target
         (%ct-fail "~(~a~) is the predicate Crisp generates for ~(~a~): ~a cannot redefine it" name target who))
        ((%240-names-type-p name)
         (%ct-fail "~(~a~) names a type: ~a cannot redefine it" name who))
        ((gethash name *function-table*)
         (%ct-fail "~(~a~) is already defined as a function" name))
        ((and old (not (equal (ct-function-form old) form)))
         (%ct-fail "~(~a~) is already defined as ~a" name (%240-kind-name (ct-function-kind old)))))
      (setf (gethash key *240-ct-functions*) (%make-ct-function name kind params body form))
      (remhash key *240-provisional*)
      (log:debug "240: ~a ~(~a~) ~(~a~)~:[~; (again)~]" who name params old)
      name)))

(defun %240-pre-register-forms (forms)
  "Endeavour 240.  Registers the def-type-function / def-constraint forms among FORMS (top level, and in a
   progn), in order, ahead of the walk -- for passes that read declared types before the walk reaches the
   definitions (the autodiff pre-registration, %pre-register-differentiable-fns).  Such a registration is
   provisional (*240-provisional*) until the walk reaches the form.  A name already registered is left
   alone; an error is skipped here: the walk registers the same form again, in place, and reports it there."
  (dolist (form forms)
    (when (consp form)
      (let ((head (%ct-head form)))
        (cl:cond
          ((member head '("DEF-TYPE-FUNCTION" "DEF-CONSTRAINT") :test #'equal)
           (let ((name (second form)))
             (unless (and name (symbolp name) (%240-entry name))
               (handler-case
                   (progn (%240-define-ct-function form)
                          (setf (gethash (symbol-name name) *240-provisional*) t))
                 (error (e) (log:debug "240: pre-registration of ~a skipped: ~a" name e))))))
          ((equal head "PROGN") (%240-pre-register-forms (rest form))))))))

(defun %240-refuse-function-name-clash (form location)
  "Endeavour 240 (D7).  Called by register-function-signature: a def-function / def-kernel FORM cannot take
   the name of a type function or constraint the walk has already defined (errors/17; the other order is
   checked by %240-define-ct-function).  A provisional registration, ahead of the walk, is not yet one."
  (let ((entry (and (consp form) (symbolp (car form))
                    (member (symbol-name (car form)) '("DEF-FUNCTION" "DEF-KERNEL" "DEF-KERNEL-EXACT") :test #'string-equal)
                    (symbolp (second form))
                    (not (gethash (symbol-name (second form)) *240-provisional*))
                    (%240-entry (second form)))))
    (when entry
      (error 'crisp-compiler-error
             :message (format nil "~(~a~) is already defined as ~a" (second form) (%240-kind-name (ct-function-kind entry)))
             :source-location location))))

(defun %240-call (entry form)
  "Endeavour 240.  Evaluates FORM, a call of ENTRY (a type function or constraint): the arguments by
   ct-eval where the call is (D2), then the body with the parameters bound to them and no runtime
   variables in scope.  Exact arity; a call that would recurse is refused (D6); an error inside names
   the call; the result must be a type, or true / false (D5)."
  (let* ((name (ct-function-name entry))
         (key (symbol-name name))
         (params (ct-function-params entry))
         (args (rest form)))
    (unless (= (length args) (length params))
      (%ct-fail "~(~a~) takes ~d argument~:p; ~a has ~d" name (length params) (%ct-text form) (length args)))
    (let ((seen (position key *240-call-stack* :test #'string=)))
      (when seen
        (%ct-fail "~(~a~) calls itself~@[ through ~{~(~a~)~^, ~}~]: type functions and constraints cannot recurse"
                  name (reverse (subseq *240-call-stack* 0 seen)))))
    (let* ((values (mapcar #'ct-eval args))
           (result (let ((*ct-locals* (mapcar (lambda (p v) (cons (symbol-name p) v)) params values))
                         (*ct-env* nil)
                         (*240-call-stack* (cons key *240-call-stack*)))
                     (handler-case
                         (let ((r nil))
                           (dolist (f (ct-function-body entry) r)
                             (setf r (ct-eval f))))
                       (crisp-compiler-error (e)
                         (%ct-fail "in ~a: ~a" (%ct-text form) (error-message e)))))))
      (if (eq (ct-function-kind entry) :constraint)
          (unless (or (eq result t) (null result))
            (%ct-fail "~a is ~a: a constraint must return true or false" (%ct-text form) (%ct-show-value result)))
          (unless (ct-type-p result)
            (%ct-fail "~a is ~a, not a type: a type function must return a type" (%ct-text form) (%ct-show-value result))))
      (log:debug "240: ~a -> ~a" (%ct-text form) (%ct-show-value result))
      result)))

(defun %240-resolve-type (entry spec)
  "Endeavour 240.  The type SPEC, a call of ENTRY in a type position, names -- as its spelling (D8): a
   type named by a symbol is that symbol; a list type is the list it was spelled as (*240-spellings*).  A
   constraint there is refused (D5).  Called by resolve-type-accessor."
  (when (eq (ct-function-kind entry) :constraint)
    (%ct-fail "~(~a~) is a constraint: it returns true or false, not a type" (ct-function-name entry)))
  (let ((parsed (ct-type-spec (%240-call entry spec))))
    (multiple-value-bind (spelling found) (gethash parsed *240-spellings*)
      (if found spelling parsed))))

(defun %240-resolve-calls (spec)
  "Endeavour 240 (D8).  SPEC, a type spelled as source, with every type-function call in it replaced by the
   spelling of the type it names, at any depth -- for the places that keep a spelling rather than parse
   it (a templated alias's expansion, its specialization's name, a kernel's declared signature).  A call
   that cannot be resolved here (a template parameter not yet bound) is left as it is; the parse that
   follows reports it."
  (cl:cond
    ((%240-call-form-p spec)
     (handler-case (%240-resolve-calls (resolve-type-accessor spec))
       (crisp-compiler-error (e)
         (log:debug "240: ~s left unresolved here: ~a" spec (error-message e))
         spec)))
    ((consp spec) (mapcar #'%240-resolve-calls spec))
    (t spec)))

(defun %240-resolve-kernel-declares (body)
  "Endeavour 240 (D8).  BODY, a def-kernel's body, with the type-function calls in its leading declare
   forms resolved to their spellings -- so the exploded parameters, the declared signature (.metacrisp) and
   the hoist see the kernel as if it were spelled out.  Called by parse-kernel-signature."
  (let ((leading t))
    (mapcar (lambda (f)
              (if (and leading (consp f) (eq (car f) 'declare))
                  (%240-resolve-calls f)
                  (progn (setf leading nil) f)))
            body)))

(defun %240-resolve-member (member)
  "Endeavour 240.  A parsed struct MEMBER, (name type ...), with a type-function type -- or a handle whose
   element is one -- resolved, so the layout, the constructor and the accessors see the real type.
   Called by parse-struct-member-spec."
  (if (and (consp member) (consp (cdr member)) (%240-mentions-call-p (second member)))
      (let ((resolved (%resolve-handle-element-accessor (second member))))
        (log:debug "240: struct member ~s -> ~s" (second member) resolved)
        (list* (first member) resolved (cddr member)))
      member))

(defun %240-substitute-locals (form)
  "Endeavour 240 (D3).  FORM, a type spelled as a list, with each symbol bound in *ct-locals* replaced by
   its value -- a type by its spec, a number or keyword by itself -- at any depth.  The head is kept."
  (cons (first form)
        (mapcar (lambda (x)
                  (cl:cond
                    ((consp x) (%240-substitute-locals x))
                    ((and x (symbolp x) (not (keywordp x)))
                     (let ((b (assoc (symbol-name x) *ct-locals* :test #'string=)))
                       (cl:cond ((null b) x)
                                ((ct-type-p (cdr b)) (ct-type-spec (cdr b)))
                                ((or (numberp (cdr b)) (keywordp (cdr b))) (cdr b))
                                (t x))))
                    (t x)))
                (rest form))))

(defun %240-remember-spelling (form spec)
  "Endeavour 240 (D8).  Records that the list FORM spelled the parsed type SPEC (*240-spellings*).  A
   type-function call is not a spelling; a symbol needs none."
  (when (and (consp form) (not (%240-call-form-p form)))
    (setf (gethash spec *240-spellings*) form)))

(defun %240-type-has-prop (form)
  "Endeavour 240 (Q2).  (type-has-prop? T 'name): true when a value of type T has a member read as
   (name~ v) -- a struct's or record's member, a storage handle's property.  A scalar has none."
  (unless (= (length form) 3)
    (%ct-fail "type-has-prop? expects a type and a quoted member name, as in (type-has-prop? T 'x)"))
  (let ((spec (%ct-type-arg (second form) "type-has-prop?"))
        (q (third form)))
    (unless (and (equal (%ct-head q) "QUOTE") (second q) (symbolp (second q)) (not (keywordp (second q))))
      (%ct-fail "type-has-prop? expects a quoted member name, as in (type-has-prop? ~a '~a); ~a is not quoted"
                (%ct-text (second form)) (%ct-text q) (%ct-text q)))
    (let* ((prop (symbol-name (second q)))
           (canon (%ct-canonical spec))
           (sd (and (symbolp canon) (ignore-errors (lookup-struct-definition canon)))))
      (log:debug "240: type-has-prop? ~a ~a: ~a" canon prop (and sd (mapcar (lambda (m) (if (consp m) (first m) m)) (crisp-struct-definition-members sd))))
      (and sd
           (find prop (crisp-struct-definition-members sd)
                 :key (lambda (m) (and (consp m) (symbolp (first m)) (symbol-name (first m))))
                 :test #'equal)
           t))))

(defun %240-substitutable (form)
  "Endeavour 240 (Q2).  (is-substitutable-for? S B): true when a value of type S may be passed where B is
   expected -- the compiler's own check (is-substitutable-for?, src/types/hierarchy.lisp): the same type,
   or up the derivation graph by :subst."
  (unless (= (length form) 3)
    (%ct-fail "is-substitutable-for? expects two types: (is-substitutable-for? S B)"))
  (let ((s (%ct-type-arg (second form) "is-substitutable-for?"))
        (b (%ct-type-arg (third form) "is-substitutable-for?")))
    (log:debug "240: is-substitutable-for? ~s ~s" s b)
    (and (or (%ct-type= s b)
             (ignore-errors (is-substitutable-for? (%ct-canonical s) (%ct-canonical b))))
         t)))

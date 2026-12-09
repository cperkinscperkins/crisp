;;; src/type-checker.lisp
(in-package :crisp.compiler)

;;; =========================================================
;;; Semantic Type Checking & Promotion
;;; =========================================================

(defun get-promoted-type (type-a-name type-b-name)
  "Determines result type of binary operation with alias resolution.
   Now uses type derivation hierarchy (DAG) for promotion rules.
   Cross-package same-name fix: device vector types like USHORT2 may be interned in
   :crisp-language or :crisp.compiler depending on the code path; treat same symbol-name
   as the same type after alias resolution."
  (let ((type-a-name (resolve-type-alias type-a-name))
           (type-b-name (resolve-type-alias type-b-name)))
    (cond
      ;; Endeavour 219: C's integer promotion -- arithmetic (or a comparison) on two bools happens
      ;; in int.  (Two bool if-branches never get here: ensure-branch-compatibility returns early on
      ;; equal types, so (if c p q) stays bool.)
      ((and (%bool-type-p type-a-name) (%bool-type-p type-b-name))
       (log:debug "get-promoted-type: bool and bool promote to int")
       'int)
      ;; Fast path: identical symbols
      ((eq type-a-name type-b-name)
       type-a-name)
      ;; Cross-package same-name: CRISP.COMPILER::USHORT2 vs CRISP-LANGUAGE::USHORT2
      ((and (symbolp type-a-name) (symbolp type-b-name)
            (string= (symbol-name type-a-name) (symbol-name type-b-name)))
       (log:debug "get-promoted-type: cross-package same-name match ~a == ~a" type-a-name type-b-name)
       type-a-name)
      ;; Try DAG-based dominance resolution
      (t
       (let ((dominant-type (resolve-dominance type-a-name type-b-name)))
         (log:debug "get-promoted-type: ~a + ~a => dominant=~a" type-a-name type-b-name dominant-type)
         (if dominant-type
             dominant-type
                 (cond
                  ;; Keywords and symbols implicitly promote to the integer/enum type they are compared against
                  ((and (listp type-b-name) (member (first type-b-name) '(keyword symbol))
                        (symbolp type-a-name)
                        (or (gethash type-a-name *crisp-enums*)
                            (let ((ct (gethash type-a-name *crisp-types*)))
                              (and ct (member (crisp-type-category ct) '(:signed-int :unsigned-int))))))
                   type-a-name)
                  ((and (listp type-a-name) (member (first type-a-name) '(keyword symbol))
                        (symbolp type-b-name)
                        (or (gethash type-b-name *crisp-enums*)
                            (let ((ct (gethash type-b-name *crisp-types*)))
                              (and ct (member (crisp-type-category ct) '(:signed-int :unsigned-int))))))
                   type-b-name)
                  (t
                 ;; Fall back to category + size promotion for types not in hierarchy
             (let ((type-a (gethash type-a-name *crisp-types*))
                   (type-b (gethash type-b-name *crisp-types*)))
               (cond
                ((or (null type-a) (null type-b)) nil)
                ((and (eq (crisp-type-category type-a) (crisp-type-category type-b))
                      (> (crisp-type-size type-b) (crisp-type-size type-a)))
                 type-b-name)
                ((and (eq (crisp-type-category type-a) (crisp-type-category type-b))
                      (> (crisp-type-size type-a) (crisp-type-size type-b)))
                 type-a-name)
                ((and (member (crisp-type-category type-a) '(:signed-int :unsigned-int))
                      (eq (crisp-type-category type-b) :float))
                 type-b-name)
                ((and (member (crisp-type-category type-b) '(:signed-int :unsigned-int))
                      (eq (crisp-type-category type-a) :float))
                 type-a-name)
                (t nil)))))))))))

               
(defun types-compatible-p (arg-type param-type)
  "Checks if an argument type is compatible with a parameter type.
   ADV-018: a c-t-qualified struct value (NAME :k v ...) fits a parameter of the bare,
   polymorphic NAME (see %ct-qualified-arg-fits-bare-param-p)."
  (log:debug "COMPAT-CHECK: Arg ~s Param ~s" arg-type param-type)
  (or (types-equivalent-p arg-type param-type)

      ;; ADV-018: c-t-qualified struct value -> bare polymorphic struct parameter.
      (%ct-qualified-arg-fits-bare-param-p arg-type param-type)

      ;; Endeavor 122 (FFI): voidp accepts any pointer argument — voidp, a typed
      ;; (c-pointer ...), or a (c-handle ...) (a void** slot; same addrspace-0 ABI).
      (and (symbolp param-type)
           (string-equal (symbol-name param-type) "VOIDP")
           (or (and (symbolp arg-type)
                    (string-equal (symbol-name arg-type) "VOIDP"))
               (and (consp arg-type) (symbolp (first arg-type))
                    (member (symbol-name (first arg-type)) '("C-POINTER" "C-HANDLE")
                            :test #'string-equal))))

      ;; Derived type substitutability check
      ;; If arg-type can substitute for param-type in the derivation hierarchy
      (and (symbolp arg-type)
           (symbolp param-type)
           (is-substitutable-for? arg-type param-type))

      ;; Keyword Literal -> Keyword Symbol
      ;; Value: (keyword :foo) or (:keyword :foo), Param: keyword
      (and (consp arg-type)
           (or (eq (first arg-type) 'keyword) (eq (first arg-type) :keyword))
           (or (eq param-type 'keyword) (eq param-type :keyword)
               (eq param-type 'common-lisp:keyword)))

      ;; KEYWORD Literal -> Enum Type
      ;; Value: (keyword :red), Param: color (where :red is in color)
      (and (consp arg-type)
           (or (eq (first arg-type) 'keyword) (eq (first arg-type) :keyword))
           (symbolp param-type)
           (let ((enum-def (gethash param-type *crisp-enums*))
                 (key (second arg-type)))
             (and enum-def
                  (assoc key (crisp.compiler::enumeration-def-members enum-def)))))

      ;; Incomplete/Composite Type compatibility:
      ;; 1. (PANTS :COLOR :RED) is compatible with PANTS
      (and (listp arg-type)
           (valid-type-p arg-type)
           (symbolp param-type)
           (eq (first arg-type) param-type))
      ;; 2. PANTS_COLOR_RED (symbol) is compatible with PANTS
      (and (symbolp arg-type)
           (symbolp param-type)
           (let ((unmangled (unmangle-template-struct-name arg-type)))
             (log:info "COMPAT: Unmangling ~s -> ~s. Param: ~s" arg-type unmangled param-type)
             (and (consp unmangled)
                  (eq (first unmangled) param-type))))

      (and (listp arg-type) (eq (first arg-type) :function-literal)
           (listp param-type) (eq (first param-type) :function-type)
           ;; Verify signature match
           (let* ((literal-name (second arg-type))
                  (expected-ret (second param-type))
                  (expected-params (getf (cddr param-type) :params))
                  (sigs (gethash literal-name *function-table*)))
             ;; Find ANY signature of literal-name that matches the expected type
             (some (lambda (sig)
                     (and (equal (function-signature-return-types sig) expected-ret)
                          (equal (mapcar #'parameter-def-type (function-signature-parameters sig)) expected-params)))
                 sigs)))))

(defun types-list-compatible-p (arg-types param-types)
  "Checks if a list of argument types is compatible with a list of parameter types."
  (and (= (length arg-types) (length param-types))
       (every #'types-compatible-p arg-types param-types)))

(defun %219-bool-param-hint (op arg-types)
  "Endeavour 219 (D-219-3): when an overload of OP fails ONLY because an integer argument meets a bool
   parameter, the sentence explaining it (int -> bool is never implicit).  NIL otherwise."
  (dolist (sig (gethash op *function-table*))
    (let ((param-types (mapcar #'parameter-def-type (function-signature-parameters sig))))
      (when (= (length param-types) (length arg-types))
        (let ((bad (loop for a in arg-types for p in param-types for i from 1
                         unless (types-compatible-p a p)
                           collect (list i a p))))
          (when (and bad
                     (every (lambda (b)
                              (destructuring-bind (i a p) b
                                (declare (ignore i))
                                (and (%bool-type-p p)
                                     (let ((ct (and (symbolp a) (gethash (resolve-type-alias a) *crisp-types*))))
                                       (and ct (member (crisp-type-category ct) '(:signed-int :unsigned-int)))))))
                            bad))
            (log:debug "219: overload miss for ~a is int -> bool only: ~s" op bad)
            (cl:return
              (format nil "~{~a~^ ~}"
                      (mapcar (lambda (b)
                                (destructuring-bind (i a p) b
                                  (declare (ignore p))
                                  (format nil "Argument ~d of ~(~a~) expects a bool; a value of type ~(~a~) does not convert implicitly -- pass (to-bool x) or a comparison."
                                          i op a)))
                              bad)))))))))

(defun resolve-best-signature (op explicit-arg-types context)
  "Finds the best matching function signature for the given operator and argument types.
   Attempts template instantiation if no immediate match is found."
  (let ((signatures (gethash op *function-table*))
        (signature nil))

    (unless signatures
      (log:debug "DUMP KEYS: ~s" (loop for k being the hash-keys of *function-table*
                                         when (string-equal (symbol-name k) (symbol-name op))
                                       collect (format nil "~s (~a)" k (package-name (symbol-package k))))))

    ;; Prefer exact match over substitutable match
    ;; First, try to find exact match (all types equivalent)
    (setf signature (find-if (lambda (sig)
                               (let ((param-types (mapcar #'parameter-def-type (function-signature-parameters sig))))
                                 (and (= (length explicit-arg-types) (length param-types))
                                      (every #'types-equivalent-p explicit-arg-types param-types))))
                        signatures))

    ;; If no exact match, find compatible match (including substitutability)
    (unless signature
      (setf signature (find-if (lambda (sig)
                                 (types-list-compatible-p explicit-arg-types
                                                          (mapcar #'parameter-def-type (function-signature-parameters sig))))
                          signatures)))

    (unless signature
      (log:debug "NO SIGNATURE FOUND IMMEDIATELY. TRYING INSTANTIATION.")

      ;; 1. Try Lazy Instantiation for &optional / &key
      (let ((generic-def (gethash op *generic-functions*)))
        (when generic-def
          (log:info "Found generic function ~a, attempting lazy instantiation..." op)
          (let ((new-sig (instantiate-generic-function generic-def explicit-arg-types context nil ; location unavailable here
                                                          )))
            (when new-sig
              (setf signature new-sig)))))

      ;; 2. Try Template Instantiator (C++ Style)
      (when (and (not signature) *template-instantiator-fn*)
        (loop repeat 3 until signature do
                (if (funcall *template-instantiator-fn* op explicit-arg-types
                      (lambda (form location)
                        (compile-toplevel-form form location *current-module* *current-builder* *current-di-builder* *current-di-compile-unit* *current-location-map*)))
                    (progn
                     (setf signatures (gethash op *function-table*))
                     (setf signature (find-if (lambda (sig)
                                                (types-list-compatible-p explicit-arg-types (mapcar #'parameter-def-type (function-signature-parameters sig))))
                                         signatures)))
                    (cl:return)))))

    (unless signature
      (error "No matching function overload found for '~a' with argument types ~a.~@[  ~a~]"
             op explicit-arg-types (%219-bool-param-hint op explicit-arg-types)))

    signature))

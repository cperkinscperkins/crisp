;;;; Crisp - Lisp for Developing GPU Kernels
;;;; Copyright (c) 2025 Christopher Perkins
;;;;
;;;; Licensed under the Apache License v2.0 with LLVM Exceptions. See LICENSE file in the project root.
;;;; SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

;; src/macros.lisp
(in-package :crisp.compiler)

(log:info "Loading macros.lisp in package: ~a. RETURN symbol package: ~a" *package* (symbol-package 'return))

(defmacro let (bindings &body body)
  "A unified 'let' for Crisp that works in both Kernels and Macros.
   - It is SEQUENTIAL (like CL:LET*).
   - It supports Multi-Value-Binding (MVB) destructuring.
   
   Example:
     (let ((a 1)
           (b 2)
           ((q r) (floor 10 3)))
       (+ a b q r))

   This macro expands into a nest of CL:LET* and CL:MULTIPLE-VALUE-BIND
   forms, suitable for execution in the Lisp host (macros/tests).
   
   When compiling Kernels, the Crisp Compiler intercepts the 'let' symbol
   directly and uses its own semantic analyzer, ignoring this macro."

  (cl:cond
    ;; Base Case: No bindings left -> just the body (in a progn)
    ((null bindings)
     `(progn ,@body))

    ;; Recursive Case: Process one binding
    (t
     (cl:let* ((binding (first bindings))
               (rest-bindings (rest bindings)))
       (cl:cond
         ;; Case 1: Explicit Destructuring -> ((a b) (values 1 2))
         ((and (listp binding) (listp (first binding)))
          (cl:let ((vars (first binding))
                   (val-form (second binding)))
            `(multiple-value-bind ,vars ,val-form
               (let ,rest-bindings ,@body))))

         ;; Case 2: Flattened Destructuring -> (a b (values 1 2))
         ((and (listp binding) (> (length binding) 2))
          (cl:let* ((vars (butlast binding))
                    (val-form (first (last binding))))
            `(multiple-value-bind ,vars ,val-form
               (let ,rest-bindings ,@body))))

         ;; Case 3: Standard Binding -> (a 1) or (a) or a
         (t
          ;; Normalize 'a' to '(a nil)' and '(a)' to '(a nil)' if needed, 
          ;; but CL:LET* handles (a) and a natively.
          `(cl:let* (,binding)
             (let ,rest-bindings ,@body))))))))
;; --- Branching Macros ---

(defmacro when (test &body body)
  `(if ,test (progn ,@body)))

(defmacro unless (test &body body)
  `(if (not ,test) (progn ,@body)))

(defmacro cond (&rest clauses)
  (if (null clauses)
      nil
      (let* ((clause (first clauses))
             (rest (rest clauses))
             (test (first clause))
             (forms (rest clause)))
        (if (or (eq test 'else) (eq test t))
            `(progn ,@forms)
            `(if ,test
                 (progn ,@forms)
                 (cond ,@rest))))))

(defmacro return (&optional value)
  "Crisp's special RETURN form. Expands to an explicit-return node."
  ;; This macro is intercepted by the semantic analyzer.
  ;; It should NOT expand to CL:RETURN-FROM.
  ;; It is processed directly by analyze-expression.
  `(explicit-return ,value))

(defmacro if+ (test then &optional else)
  "Compile-time conditional. Evaluates TEST at macro-expansion time.
   Errors if TEST cannot be evaluated (e.g. relies on runtime values)."
  (cl:let ((val (handler-case (eval test)
                  (error (e)
                    (error "IF+ condition failed to evaluate at compile time: ~s.~%Error: ~a" test e)))))
    (if val
        then
        else)))

;; --- Compile-Time Utilities ---

(defun compiler-no-op ()
  "A no-op function that returns no values. 
   Used as the expansion target for compile-time macros when evaluated in the host environment."
  (values))

(defmacro c-t-output (&whole form &rest args)
  "Compile-Time Output: prints ARGS, each evaluated at compile time, joined by spaces.  An argument
   that cannot be evaluated at compile time (e.g. a runtime variable) is noted in place, per chapter
   41, instead of aborting compilation (ADV-006).
   Endeavour 238: evaluated by ct-eval (src/analysis/compile-time.lisp), never Lisp EVAL.  In a body the
   analyzer takes the form (analyze-c-t-form) and prints once per form and instantiation; at top level
   this expansion is evaluated by the compile walk."
  (declare (ignore args))
  `(%c-t-form ',form))


(defmacro with-peek-scratch-counter (&body body)
  "Executes body while insulating the global *scratch-cell-counter* from changes.
   Used for look-ahead scans that shouldn't affect the main codegen counter state.
   This is critical for single-pass compilation where we scan AND then codegen immediately."
  (let ((save-var (gensym "SAVE")))
    `(let ((,save-var *scratch-cell-counter*))
       (unwind-protect
           (progn ,@body)
         (setf *scratch-cell-counter* ,save-var)))))

;; Core Language Macros
;; ====================

(defmacro def-foreign-function (c-name signature &optional backward-name)
  "Endeavor 122 (FFI): declares a foreign (C / device-library) function callable
   from Crisp kernels. C-NAME is the verbatim C symbol; SIGNATURE is a Crisp
   arrow spec. The definition is supplied by linking a .bc at compile time.

   Endeavor 123 (FFI-AD): the optional BACKWARD-NAME names a user-supplied Crisp
   def-function that serves as this foreign function's Vector-Jacobian Product
   (VJP). When present, the foreign function becomes differentiable: a call to it
   inside a --differentiate kernel routes its backward pass through BACKWARD-NAME.
   The VJP's signature is mechanically derived from SIGNATURE (primals ++ seeds
   for active returns ++ shadow pointers for active-memory inputs => one gradient
   per active scalar input).

   Example:
     (def-foreign-function my_add #'(float float => float))
     (def-foreign-function c_cube #'(float => float) c-cube-bwd)  ;; differentiable

   Expands to a registration call (evaluated during the signatures pass), so the
   call resolves and codegen emits an external declaration + call. No body is
   generated here."
  `(register-foreign-function ',c-name ',signature ',backward-name))

(defmacro def-function (name params &rest body-and-location)
  "Defines a new, thread-level Crisp function."
  (when (string-equal (symbol-name name) "~REF~")
        (log:error "Illegal Overload Detected: Name=~s Pkg=~s Body=~s" name (symbol-package name) body-and-location)
        (error 'crisp-illegal-overload-error :name name))
  ;; Find the position of our injected :source-location keyword.
  (let* ((loc-pos (position :source-location body-and-location))
         ;; The source location is the value right after the keyword.
         (source-location (when loc-pos (nth (1+ loc-pos) body-and-location)))
         ;; The "real" body is everything before the keyword.
         (body (if loc-pos (subseq body-and-location 0 loc-pos) body-and-location))
         (declarations (loop for form in body
                             while (and (listp form) (eq (car form) 'declare))
                               append (rest form)))
         (is-system (member '(crisp-system-generated) declarations :test #'equal)))

    (let ((name-str (symbol-name name)))
      (when (and (not is-system)
                 (or (string-equal name-str "~REF~")
                     (and (> (length name-str) 2)
                          (cl:char= (cl:char name-str 0) #\~)
                          (cl:char= (cl:char name-str (1- (length name-str))) #\~))))
            (log:error "Illegal Overload Detected (Pattern): Name=~s Str=~s Pkg=~s IsSystem=~a" name name-str (symbol-package name) is-system)
            (error 'crisp-illegal-overload-error :name name)))

    ;; Check for forward-only in def-function
    (when (find "FORWARD-ONLY" declarations :key (lambda (x) (when (symbolp x) (symbol-name x))) :test #'string-equal)
          (error "The 'forward-only' declaration is only allowed in kernels (def-kernel or def-grid-function), not in def-function."))

    (log:debug "which package?: ~a ~%" *package*)

    ;; Eagerly register the signature for single-pass compilation scenarios.
    ;; This ensures that when loading a file, function signatures are known
    ;; before they are called by subsequent functions in the same file.
    (register-function-signature `(def-function ,name ,params ,@body) source-location)

    (log:debug "name: ~a  params: ~a  body: ~a ~%source-location: ~a~%"
               name params body source-location)
    ;; Handle declarations (this part is tricky, let's simplify)
    (let* ((declare-forms
            (loop for form in body
                  while (and (listp form) (eq (car form) 'declare))
                  collect form))
           (declarations (loop for form in declare-forms append (rest form)))
           (body-forms (nthcdr (length declare-forms) body)))

      `(internal-def-function
        ',name
        ',params
        ',declarations ;  '(((type a b int)) ((return-type int)))
        ',body-forms ;  '((+ a b))
        ,source-location))))

;; Helper for disambiguation (Pass 1 relaxation makes valid-type-p too permissive for symbols)
(defun strict-valid-type-p (spec)
  (cond
   ((symbolp spec)
     (or (gethash spec *crisp-types*)
         (gethash spec *crisp-structs*)
         (gethash spec *crisp-enums*)
         (gethash spec *crisp-type-aliases*)
         (gethash spec *crisp-template-aliases*)
         (and (boundp '*pending-struct-definitions*)
              (find spec *pending-struct-definitions* :key #'first))))
   (t (valid-type-p spec))))

(defmacro def-kernel-exact (name params &rest body)
  "Defines a GPU Kernel with exact ABI control (Raw Scalars).
   - Name must be valid C identifier (no dashes).
   - No implicit arguments or marshalling by the compiler.
   - Return type is implicitly NIL (void)."

  ;; 1. Validate C-Style Name
  (let ((name-str (symbol-name name)))
    (when (find #\- name-str)
          (error "Invalid Kernel Name '~a': def-kernel-exact requires C-style identifiers (no dashes)." name)))

  (when (or (member '&optional params) (member '&key params))
        (error "Kernels (def-kernel/def-kernel-exact) do not support &optional or &key parameters."))

  ;; 2. Validate Parameter Types (No Storage Handles)
  (let* ((declare-forms (loop for f in body while (and (listp f) (eq (car f) 'declare)) collect f))
         (declarations (loop for d in declare-forms append (rest d)))
         (type-map (make-hash-table :test 'eq)))

    ;; 2.1 Parse (type ...) declarations
    (loop for d in declarations
            when (and (consp d) (eq (car d) 'type))
          do (let* ((args (rest d))
                    (first-arg (first args))
                    (last-arg (car (last args))))
               (cond
                ;; Disambiguate using strict check first
                ((strict-valid-type-p first-arg)
                  (dolist (v (rest args)) (setf (gethash v type-map) first-arg)))
                ((strict-valid-type-p last-arg)
                  (dolist (v (butlast args)) (setf (gethash v type-map) last-arg)))
                ;; Fallback to relaxed check if neither is strictly known (e.g. forward ref)
                ((valid-type-p first-arg)
                  (dolist (v (rest args)) (setf (gethash v type-map) first-arg)))
                ((valid-type-p last-arg)
                  (dolist (v (butlast args)) (setf (gethash v type-map) last-arg))))))

    ;; 2.2 Parse (function ...) or #'(...) signatures
    (let ((sig (find-if (lambda (d) (or (eq (car d) 'function) (eq (car d) 'common-lisp:function))) declarations)))
      (when sig
            ;; (function (args...) => ret)
            (let* ((spec (second sig))
                   (arrow-pos (position '=> spec))
                   (arg-types (subseq spec 0 (or arrow-pos (length spec)))))
              (loop for p in params
                    for t-spec in arg-types
                    do (setf (gethash p type-map) t-spec)))))

    ;; 2.3 Check against storage handles
    (dolist (p params)
      (let ((t-spec (gethash p type-map)))
        (when (and t-spec (%storage-handle-type-p t-spec))
              (error "def-kernel-exact parameter '~a' cannot be a storage handle type (~a). Use def-kernel for implicit marshalling or pass raw pointers/sizes." p t-spec)))))

  ;; 3. Expand to def-function with entry-point
  `(progn
    (eval-when (:compile-toplevel :load-toplevel :execute)
      (pushnew ',name crisp.compiler::*compiled-kernels*))
    (def-function ,name ,params
                  (declare (entry-point))
                  ,@body
                  (return))))

(defun %storage-handle-type-p (type-spec)
  "Returns T if the type-spec refers to a storage handle (cell, tensor, etc.)."
  (let ((canonical (canonicalize-type-specifier type-spec)))
    (let ((base (if (consp canonical) (first canonical) canonical)))
      (and (symbolp base)
           (member (symbol-name base) '("CELL" "VECTOR" "MATRIX" "TENSOR") :test #'string-equal)))))

(defun %resolve-alias-strict (spec)
  (%resolve-alias-strict-checked spec nil))

(defun %resolve-alias-strict-checked (spec seen)
  (if (member spec seen :test #'equal)
      (error "Recursive type alias detected during macro expansion: ~a" spec)
      (let ((base (if (consp spec) (first spec) spec))
            (args (if (consp spec) (rest spec) nil))
            (new-seen (cons spec seen)))
        (if (symbolp base)
            (let ((alias-def (gethash base *crisp-template-aliases*)))
              (if alias-def
                  (let ((params (car alias-def))
                        (type-spec (cdr alias-def)))
                    (if params
                        (let* ((arity (length params))
                               (required-args (subseq args 0 (min (length args) arity)))
                               (rest-args (subseq args (length required-args)))
                               (substitutions (pairlis params required-args)))
                          (let ((expanded (sublis substitutions type-spec)))
                            (if (and rest-args (consp expanded))
                                (%resolve-alias-strict-checked (append expanded rest-args) new-seen)
                                (%resolve-alias-strict-checked expanded new-seen))))
                        (if args
                            (%resolve-alias-strict-checked (append (if (consp type-spec) type-spec (list type-spec)) args) new-seen)
                            (%resolve-alias-strict-checked type-spec new-seen))))
                  (let ((simple (gethash base *crisp-type-aliases*)))
                    (if simple
                        (%resolve-alias-strict-checked simple new-seen)
                        spec))))
            spec))))


(defun %incomplete-storage-handle-p (type-spec)
  "Returns T if the type-spec is a storage handle missing a required :c-t property.
   Canonical 6-tuple (tensor elem N addr aln ct) is complete only when addr and aln
   are both non-nil; canonical 3-tuple (cell elem addr) is complete only when addr
   is non-nil.  ct always has a default of :last so it's never the incompleteness
   trigger."
  (let* ((resolved (%resolve-alias-strict type-spec))
         ;; Canonicalize via expand so we always inspect the positional form,
         ;; regardless of whether the alias produced keyword or positional shape.
         (canonical (if (and (consp resolved) (%storage-handle-type-p resolved))
                        (expand-storage-handle-type-specifier resolved)
                        resolved)))
    (when (and (consp canonical) (%storage-handle-type-p canonical))
          (let* ((base (first canonical))
                 (args (rest canonical)))
            (cond
             ;; Tensor: canonical positional 6-tuple (elem N addr aln ct).
             ;; Incomplete if addr or aln is nil (or fewer than 5 args, meaning
             ;; the user's keyword form wasn't fully canonicalized).
             ((and (symbolp base) (string-equal (symbol-name base) "TENSOR"))
               (cond
                ;; 5 positional args: check for nil in addr (3rd) or aln (4th)
                ((= (length args) 5)
                  (or (null (third args)) ; addr
                      (null (fourth args)))) ; aln
                ;; Anything else: not yet canonical — treat as incomplete
                (t t)))
             ;; CELL: canonical positional 3-tuple (elem addr).
             ;; Incomplete if addr is nil or fewer than 2 args.
             (t
               (cond
                ((= (length args) 2) (null (second args))) ; addr
                (t t))))))))

(defun %explode-kernel-args (params signature)
  "Explodes storage handle parameters into raw scalars.
   Returns (VALUES exploded-params exploded-signature-types reassembly-bindings)."
  (let (exploded-params
        exploded-types
        reassembly-bindings
        (current-params params)
        (current-types signature))

    (loop while current-params do
            (let ((p (pop current-params))
                  (type (pop current-types)))

              ;; Sync &out marker
              (when (and (symbolp p) (string-equal (symbol-name p) "&OUT"))
                    (unless (and (symbolp type) (string-equal (symbol-name type) "&OUT"))
                      (error "Signature mismatch for &out: found ~s in type-spec." type))
                    (setf p (pop current-params))
                    (setf type (pop current-types)))

              (if (%storage-handle-type-p type)
                  (let* ((canonical (canonicalize-type-specifier type))
                         (base (if (consp canonical) (first canonical) canonical)))
                    (cond
                     ((and (symbolp base) (string-equal (symbol-name base) "CELL"))
                       (let ((size-sym (intern (format nil "~a_BYTE_SIZE" (symbol-name p)) (symbol-package p)))
                             (ptr-sym (intern (format nil "~a_PTR" (symbol-name p)) (symbol-package p)))
                             (off-sym (intern (format nil "~a_OFFSET" (symbol-name p)) (symbol-package p)))
                             (as (if (consp canonical) (nth 2 canonical) :global)))
                         (push ptr-sym exploded-params)
                         (push size-sym exploded-params)
                         (push off-sym exploded-params)
                         ;; ABI FIX: For PTX/CUDA, pass pointers as ulong (i64) to avoid "invalid address space" on Generic->Global cast.
                         ;; For SPIR-V/OpenCL, we MUST use standard pointers (ptr) as per OpenCL kernel spec.
                         (if (and (boundp '*target-backend*) (member *target-backend* '(:ptx :cuda)))
                             (push 'ulong exploded-types)
                             (push `(c-pointer :address-space ,as) exploded-types))
                         (push 'ulong exploded-types)
                         (push 'ulong exploded-types)
                         (push `(,p (marshall-cell ,type ,size-sym ,ptr-sym ,off-sym)) reassembly-bindings)))
                     ((and (symbolp base) (string-equal (symbol-name base) "TENSOR"))
                       ;; Tensor (also covers vector/matrix after sugar expansion).
                       ;; N-dimensional: explode to (2 + 3N + 1) scalars.
                       ;; Order: p_PTR, p_BYTE_SIZE, p_OFFSET_0..N-1, p_STRIDE_0..N-1, p_EXTENT_0..N-1, p_LENGTH
                       (let* ((n (if (integerp (third canonical)) (third canonical)
                                     (parse-integer (symbol-name (third canonical)))))
                              (as (fourth canonical))
                              (p-name (symbol-name p))
                              (pkg (symbol-package p))
                              (ptr-sym (intern (format nil "~a_PTR" p-name) pkg))
                              (size-sym (intern (format nil "~a_BYTE_SIZE" p-name) pkg))
                              (off-syms (loop for k from 0 below n
                                              collect (intern (format nil "~a_OFFSET_~a" p-name k) pkg)))
                              (str-syms (loop for k from 0 below n
                                              collect (intern (format nil "~a_STRIDE_~a" p-name k) pkg)))
                              (ext-syms (loop for k from 0 below n
                                              collect (intern (format nil "~a_EXTENT_~a" p-name k) pkg)))
                              (len-sym (intern (format nil "~a_LENGTH" p-name) pkg)))
                         ;; Push params in reverse of desired ABI order.
                         ;; Each push prepends; the outer (reverse ...) flips back.
                         ;; Desired final ABI: PTR, BYTE_SIZE, OFF_0..N-1, STR_0..N-1, EXT_0..N-1, LENGTH
                         ;; Push order (reversed by outer reverse):
                         ;;   ptr, size, off_0..N-1, str_0..N-1, ext_0..N-1, len
                         (push ptr-sym exploded-params)
                         (push size-sym exploded-params)
                         (dolist (s off-syms) (push s exploded-params))
                         (dolist (s str-syms) (push s exploded-params))
                         (dolist (s ext-syms) (push s exploded-params))
                         (push len-sym exploded-params)
                         ;; Push types in matching order
                         (if (and (boundp '*target-backend*) (member *target-backend* '(:ptx :cuda)))
                             (push 'ulong exploded-types)
                             (push `(c-pointer :address-space ,as) exploded-types)) ; ptr
                         (push 'ulong exploded-types) ; byte-size
                         (dotimes (_ n) (push 'ulong exploded-types)) ; offsets 0..N-1
                         (dotimes (_ n) (push 'ulong exploded-types)) ; strides 0..N-1
                         (dotimes (_ n) (push 'ulong exploded-types)) ; extents 0..N-1
                         (push 'ulong exploded-types) ; length
                         ;; Reassembly
                         (push `(,p (%marshall-tensor ,type ,size-sym ,ptr-sym
                                                      ,@off-syms ,@str-syms ,@ext-syms ,len-sym))
                               reassembly-bindings)))
                     (t (error "Unsupported storage handle: ~a" base))))
                  (progn
                   (push p exploded-params)
                   (push type exploded-types)))))

    (values (reverse exploded-params) (reverse exploded-types) (reverse reassembly-bindings))))


(defun %parse-kernel-type-declarations (params declarations)
  "Helper: Parses type declarations and builds a hash map of param -> type."
  (let ((type-map (make-hash-table :test 'eq)))

    ;; Parse (type ...) declarations
    (loop for d in declarations
            when (and (consp d) (eq (car d) 'type))
          do (let* ((args (rest d))
                    (first-arg (first args))
                    (last-arg (car (last args))))
               (cond
                ((strict-valid-type-p first-arg)
                  (dolist (v (rest args))
                    (setf (gethash v type-map) first-arg)))
                ((strict-valid-type-p last-arg)
                  (dolist (v (butlast args)) (setf (gethash v type-map) last-arg)))
                ((valid-type-p first-arg)
                  (dolist (v (rest args)) (setf (gethash v type-map) first-arg)))
                ((valid-type-p last-arg)
                  (dolist (v (butlast args)) (setf (gethash v type-map) last-arg))))))

    ;; Parse (function ...) declaration
    (let ((fn-decl (find "FUNCTION" declarations
                     :key (lambda (x) (and (consp x) (symbol-name (car x))))
                     :test #'string-equal)))
      (when fn-decl
            (let* ((sig (second fn-decl))
                   (arrow-pos (position '=> sig))
                   (param-types (subseq sig 0 (or arrow-pos (length sig))))
                   (p-ptr params)
                   (t-ptr param-types))
              (loop while (and p-ptr t-ptr) do
                      (let ((p (pop p-ptr))
                            (ts (pop t-ptr)))
                        (if (and (symbolp p) (string-equal (symbol-name p) "&OUT"))
                            (let ((real-p (pop p-ptr))
                                  (real-ts (if (and (symbolp ts) (string-equal (symbol-name ts) "&OUT"))
                                               (pop t-ptr)
                                               ts)))
                              (setf (gethash real-p type-map) `(&out ,real-ts)))
                            (setf (gethash p type-map) ts)))))))

    type-map))


;;; ADV-014 / ADV-015 / ADV-020 (adversarial, 2026-10-12): kernel-boundary checks on the ELEMENT of
;;; a storage handle -- it must be complete, and it must not itself be a storage handle.
(defun %storage-handle-incomplete-element (type-spec)
  "If TYPE-SPEC (after alias resolution; an (&out T) wrapper is looked through) is a storage
   handle -- cell / vector / matrix / tensor -- whose element type is an incomplete struct or
   record, returns that element type; otherwise NIL.  ADV-014 / ADV-020."
  (let* ((unwrapped (if (and (consp type-spec) (symbolp (car type-spec))
                             (string-equal (symbol-name (car type-spec)) "&OUT"))
                        (second type-spec)
                        type-spec))
         (resolved (if (symbolp unwrapped) (resolve-type-alias unwrapped) unwrapped)))
    (when (and (consp resolved) (symbolp (car resolved))
               (member (symbol-name (car resolved)) '("CELL" "VECTOR" "MATRIX" "TENSOR") :test #'string-equal))
      (let* ((element (second resolved))
             (element-resolved (if (symbolp element) (resolve-type-alias element) element))
             (struct-name (cond ((symbolp element-resolved) element-resolved)
                                ((and (consp element-resolved) (symbolp (car element-resolved)))
                                 (car element-resolved)))))
        (when (and struct-name
                   (lookup-struct-definition struct-name)
                   (incomplete-type-p element-resolved))
          (log:debug "%storage-handle-incomplete-element ~s -> ~s" type-spec element-resolved)
          element-resolved)))))

(defun %alias-resolved-storage-handle-p (type-spec)
  "T if TYPE-SPEC (after alias resolution) is a cell / vector / matrix / tensor spec."
  (let ((resolved (if (symbolp type-spec) (resolve-type-alias type-spec) type-spec)))
    (and (consp resolved) (symbolp (car resolved))
         (member (symbol-name (car resolved)) '("CELL" "VECTOR" "MATRIX" "TENSOR") :test #'string-equal)
         t)))

(defun %storage-handle-nested-element (type-spec)
  "If TYPE-SPEC is a storage handle whose element type is itself a storage handle, returns
   that element type; otherwise NIL.  ADV-015."
  (let* ((unwrapped (if (and (consp type-spec) (symbolp (car type-spec))
                             (string-equal (symbol-name (car type-spec)) "&OUT"))
                        (second type-spec)
                        type-spec))
         (resolved (if (symbolp unwrapped) (resolve-type-alias unwrapped) unwrapped)))
    (when (%alias-resolved-storage-handle-p resolved)
      (let ((element (second resolved)))
        (when (%alias-resolved-storage-handle-p element) element)))))

(defun %refuse-incomplete-marshall-target (macro-name type-alias)
  "ADV-020: signals an error when TYPE-ALIAS -- the type argument of marshall-cell /
   marshall-tensor -- is a storage handle whose element is an incomplete struct or record."
  (let ((element (and type-alias (%storage-handle-incomplete-element type-alias))))
    (when element
      (error "~(~a~): ~(~a~) is a storage handle of the incomplete type ~(~a~); a kernel boundary needs a complete type, so give every :c-t property of the element a value."
             macro-name type-alias element))))

(defun %ensure-storage-struct-instantiated (base params)
  "Instantiates the storage-handle struct template BASE for PARAMS (e.g. CELL (DOUBLE :GLOBAL)
   or STORAGE (:GLOBAL)) unless this compilation has already done so, and returns the mangled
   struct name (CELL_DOUBLE_GLOBAL).  The marshal macros expand once per kernel parameter per
   pass; re-evaluating the def-struct each time redefined its MAKE-* constructor macro and SBCL
   printed a redefinition warning for every one (BUG 022).
   The guard is *crisp-structs*, not MACRO-FUNCTION: initialize-compiler clears the registry
   but never CL macros, so a constructor left over from an earlier compilation in the same
   process must not stop this one from registering the struct."
  (let ((mangled (mangle-template-struct-name base params)))
    (if (gethash mangled *crisp-structs*)
        (log:debug "%ensure-storage-struct-instantiated: ~a already instantiated" mangled)
        (progn
          (log:debug "%ensure-storage-struct-instantiated: instantiating ~a" mangled)
          (eval (instantiate-template base params))))
    mangled))

(defun %validate-kernel-parameters (params type-map name)
  "Helper: Validates that kernel parameters are complete, not voidp,
   and that records do not appear in &out position.
   ADV-015: a storage handle's element may not itself be a storage handle.
   ADV-014: a storage handle's element must be complete (chapter 21, rule 2).
   Endeavour 224 (BUG 196): first instantiates every template struct instance in the declared
   types (TYPE-MAP) -- a def-kernel reaches register-function-signature already exploded."
  (%224-instantiate-signature-structs
   `(def-function ,name () (declare #'(,@(loop for p in params
                                               for ty = (and (symbolp p) (gethash p type-map))
                                               when ty collect ty)
                                        => nil))))
  ;; ADV-015 / ADV-014: checks on the ELEMENT of a storage-handle parameter.
  (dolist (p params)
    (let ((t-spec (and (symbolp p) (gethash p type-map))))
      (when t-spec
        (let ((nested (%storage-handle-nested-element t-spec)))
          (when nested
            (error "def-kernel ~(~a~) parameter '~(~a~)' has type ~(~a~), a storage handle whose element ~(~a~) is itself a storage handle; storage handles cannot be nested.  Pass the inner handle as its own kernel parameter."
                   name p t-spec nested)))
        (let ((element (%storage-handle-incomplete-element t-spec)))
          (when element
            (error "def-kernel ~(~a~) parameter '~(~a~)' has type ~(~a~), whose element type ~(~a~) is incomplete: kernel parameters must be complete, so give every :c-t property of the element a value (e.g. (cell (my-struct :prop :value) ...))."
                   name p t-spec element))))))
  (dolist (p params)
    (let ((t-spec (gethash p type-map)))
      (when (and t-spec (%incomplete-storage-handle-p t-spec))
            (error "def-kernel parameter '~a' has incomplete storage handle type ~a. Kernels require fully specified types (e.g. specify :address-space)."
              p t-spec))))

  ;; Build signature types
  (let ((signature-types nil)
        (p-ptr params))
    (loop while p-ptr do
            (let ((p (pop p-ptr)))
              (if (and (symbolp p) (string-equal (symbol-name p) "&OUT"))
                  (let* ((real-p (pop p-ptr))
                         (type (gethash real-p type-map)))
                    (push '&out signature-types)
                    (push (if (and (consp type) (eq (car type) '&out)) (second type) type) signature-types))
                  (push (gethash p type-map) signature-types))))
    (setf signature-types (nreverse signature-types))

    ;; Check all params have types
    (unless (every #'identity signature-types)
      (error "def-kernel ~a: Missing type declarations for parameters: ~a" name
        (loop for p in params for t-spec in signature-types unless t-spec collect p)))

    ;; Validate each type (completeness and voidp)
    (loop for t-spec in signature-types
          do (when (incomplete-type-p t-spec)
                   (error "Kernel parameters must be COMPLETE types. Found incomplete: ~a" t-spec))
            (let ((canon (canonicalize-type-specifier t-spec)))
              (when (or (eq canon 'voidp)
                        (and (symbolp canon) (string-equal (symbol-name canon) "VOIDP")))
                    (error "Kernel parameters cannot be of type 'voidp'. Use a specific pointer type with address space or a storage handle."))))

    ;; Records must NOT appear in &out position
    (let ((sig-ptr (copy-list signature-types)))
      (loop while sig-ptr do
              (let ((t-spec (pop sig-ptr)))
                (when (and (symbolp t-spec) (string-equal (symbol-name t-spec) "&OUT"))
                      (let ((next-type (first sig-ptr)))
                        (when (and next-type (%user-record-type-p next-type))
                              (error "Record type ~a cannot appear in &out position at the kernel boundary. Only storage handles (cell, vector, matrix) support &out position."
                                next-type)))))))

    signature-types))

(defun %check-differentiate-kernel-signature (name signature-types declarations)
  "Helper: Enforces kernel requirements when Auto-Differentiation is enabled.
   Returns T if the kernel should be differentiated, NIL if it is forward-only."
  (if *differentiate-p*
      (let ((is-forward-only (find "FORWARD-ONLY" declarations 
                                   :key (lambda (x) 
                                          (cond ((symbolp x) (symbol-name x))
                                                ((and (consp x) (symbolp (car x))) (symbol-name (car x)))))
                                   :test #'string-equal)))
        (if is-forward-only
            nil
            (if (member '&out signature-types)
                t
                (error "Kernel ~a has no '&out' parameter and is not differentiable. To compile under --differentiate, either add an '&out' parameter, or declare it 'forward-only' (the latter is appropriate for kernels performing non-differentiable operations like printing or shuffling)." name))))
      nil))


(defun %split-kernel-inputs-outputs (params signature-types)
  (let ((inputs nil) (input-types nil)
                     (outputs nil) (output-types nil)
                     (is-out nil))
    (loop for p in params
          for t-spec in signature-types do
            (if (and (symbolp p) (string-equal (symbol-name p) "&OUT"))
                (setf is-out t)
                (if is-out
                    (progn (push p outputs) (push t-spec output-types))
                    (progn (push p inputs) (push t-spec input-types)))))
    (values (nreverse inputs) (nreverse input-types)
      (nreverse outputs) (nreverse output-types))))


(defun %compute-backward-kernel-params (flat-inputs flat-input-types outputs output-types
                                                    record-subs-ht rec-grad-out-params rec-grad-out-types pkg inputs)
  "Computes the parameter lists and type lists for the backward (gradient) kernel.
085: integer tensor inputs now also receive _GRAD outputs, typed as float tensors
(64-bit integers → double, all others → float). The backward walk still only
processes float inputs — integer tensor inputs contribute zero gradient.
Endeavour 224: a vector of structs (AoS) input is differentiable; its _GRAD is a vector of S_ADJ."
  (let* ((record-exploded-syms
          (loop for orig in inputs
                  append (cl:let ((flds (gethash orig record-subs-ht)))
                           (when flds (mapcar #'cdr flds)))))

         ;; Backward-walk participation: per the 101 endeavor, float AND
         ;; integer scalars, float AND integer tensors, cells (any element
         ;; type).  Integer-scalar inputs used purely as indices end up
         ;; with always-zero adjoints automatically — index operators
         ;; (aref, cell read at index) have no gradient rule for the
         ;; index argument, so the chain rule never reaches them.
         (differentiable-non-rec-p
          (lambda (t-spec)
            (cl:let ((canonical (canonicalize-type-specifier t-spec)))
              (or (%crisp-float-type-p t-spec)
                  ;; Endeavour 223: a soa-vector is differentiable (E1: its gradient is the
                  ;; same view over S_ADJ; int members get float adjoints, never refused).
                  (%soa-vector-parts t-spec)
                  ;; Endeavour 224: a vector of structs (AoS): its gradient is a vector of S_ADJ.
                  (%224-aos-parts t-spec)
                  (%crisp-integer-scalar-type-p t-spec)
                  (%crisp-float-tensor-type-p t-spec)
                  (%crisp-integer-tensor-type-p t-spec)
                  (and (consp canonical)
                       (string-equal (symbol-name (first canonical)) "CELL"))))))

         ;; Gets-grad-output: same set as differentiable-non-rec-p.
         ;; Integer-typed inputs receive float-typed _GRAD slots.  Index
         ;; uses produce always-zero gradients (correct semantics, free).
         (has-grad-output-p
          (lambda (t-spec) (funcall differentiable-non-rec-p t-spec)))

         (non-rec-scalar-in-grad-params
          (loop for p in flat-inputs
                for t-spec in flat-input-types
                  unless (or (%crisp-record-type-p t-spec)
                             (member p record-exploded-syms :test #'eq)
                             (not (funcall has-grad-output-p t-spec)))
                collect (intern (format nil "~a_GRAD" (symbol-name p)) pkg)))

         ;; Promote each input's _GRAD type to a writeable float-adjoint slot.
         ;; - integer/float tensor      → element-promoted tensor (read-write)
         ;; - integer/float cell        → element-promoted cell (keyword form)
         ;; - integer/float bare scalar → wrap in (cell <float-elem> :address-space :global)
         ;;   so the gradient can flow back to the caller via pointer indirection
         ;;   (bare scalar &out can't carry a value back).
         (non-rec-scalar-in-grad-types
          (loop for p in flat-inputs
                for t-spec in flat-input-types
                  unless (or (%crisp-record-type-p t-spec)
                             (member p record-exploded-syms :test #'eq)
                             (not (funcall has-grad-output-p t-spec)))
                collect (cond
                         ;; Endeavour 223 (E1): soa-vector of S -> soa-vector of S_ADJ.
                         ((or (%soa-vector-parts t-spec) (%224-aos-parts t-spec))
                           (%promote-to-float-adjoint t-spec))
                         ((%crisp-integer-tensor-type-p t-spec)
                           (%integer-tensor-elem-to-float t-spec))
                         ((%crisp-narrow-float-tensor-type-p t-spec)
                           (%narrow-float-tensor-elem-to-float t-spec))
                         ((%crisp-float-tensor-type-p t-spec)
                           (%ensure-tensor-read-write t-spec))
                         ((%crisp-integer-cell-type-p t-spec)
                           (%integer-cell-elem-to-float t-spec))
                         ((let ((c (canonicalize-type-specifier t-spec)))
                            (and (consp c) (symbolp (first c))
                                 (string-equal (symbol-name (first c)) "CELL")))
                           ;; Float-element cell: pass through unchanged.
                           t-spec)
                         ((%crisp-integer-scalar-type-p t-spec)
                           (list 'cell (%integer-scalar-to-float-scalar t-spec)
                                 :address-space :global))
                         ((%crisp-float-type-p t-spec)
                           (list 'cell (if (%crisp-narrow-float-scalar-p t-spec) 'float t-spec)
                                 :address-space :global))
                         (t (%ensure-tensor-read-write t-spec)))))

         (all-grad-out-params (append rec-grad-out-params non-rec-scalar-in-grad-params))
         (all-grad-out-types (append rec-grad-out-types non-rec-scalar-in-grad-types))
         (out-grads
          (loop for p in outputs
                collect (intern (format nil "~a_GRAD" (symbol-name p)) pkg)))
         ;; Output _GRAD seeds (passed in by caller, parallel to outputs).
         ;; Promote element type to float adjoint when the output is integer-typed.
         (out-grad-types
          (mapcar (lambda (t-spec) (%promote-to-float-adjoint t-spec)) output-types))
         (bwd-params (append flat-inputs outputs out-grads
                       (when all-grad-out-params (list '&out))
                       all-grad-out-params))
         (bwd-types (append flat-input-types output-types out-grad-types
                      (when all-grad-out-params (list '&out))
                      all-grad-out-types))

         ;; diff-flat-inputs: only float scalars and tensors — integers excluded.
         (diff-flat-inputs
          (loop for p in flat-inputs
                for t-spec in flat-input-types
                  when (if (member p record-exploded-syms :test #'eq)
                           (%crisp-float-type-p t-spec)
                           (funcall differentiable-non-rec-p t-spec))
                collect p))
         (diff-flat-input-types
          (loop for p in flat-inputs
                for t-spec in flat-input-types
                  when (if (member p record-exploded-syms :test #'eq)
                           (%crisp-float-type-p t-spec)
                           (funcall differentiable-non-rec-p t-spec))
                collect t-spec)))
    (log:debug "223: backward kernel params ~s types ~s; differentiable inputs ~s"
               bwd-params bwd-types diff-flat-inputs)
    (values bwd-params bwd-types diff-flat-inputs diff-flat-input-types)))

(defun %has-diff-capable-scalar-input-p (flat-input-types)
  "Returns T if flat-input-types contains at least one integer scalar
   (signed/unsigned), including branded int scalars.  Used by the
   relaxed gate in %generate-backward-kernel-ast."
  (some (lambda (t-spec)
          (or (%crisp-integer-scalar-type-p t-spec)
              ;; Brand types: resolve to base and re-check.
              (let ((brand (is-brand-type-p t-spec)))
                (and brand
                     (%crisp-integer-scalar-type-p
                      (brand-definition-base-type brand))))))
      flat-input-types))


;; --------------------------------------------------------------------------
;; CT resolution helpers — used by both analyzer (env-based) and AD pre-pass
;; (signature-types-based).

(defun %resolve-tensor-form-ct (tensor-form type-resolver-fn)
  "Returns the static :contiguous-term keyword (:last/:first) of TENSOR-FORM,
   or NIL when it can't be determined.  TYPE-RESOLVER-FN: (sym -> static-type-or-nil).
   Only works when TENSOR-FORM is a bare symbol (the common case)."
  (when (and tensor-form (symbolp tensor-form) type-resolver-fn)
        (let ((ty (funcall type-resolver-fn tensor-form)))
          (when ty
                (let* ((canon (%ts-canonicalize-tensor-type ty))
                       (raw (when (listp canon) (%get-tensor-ct canon))))
                  (cond
                   ((keywordp raw) raw)
                   ((symbolp raw) (intern (symbol-name raw) :keyword))
                   (t nil)))))))

(defun %tensor-stride-resolve-ct (expr type-resolver-fn location)
  "Determines the effective CT for expanding a tensor-stride EXPR.
   Handles both safe and strict variants:
     - Safe: returns the tensor's static CT, or :last with log:warn if
       it can't be resolved.
     - Strict: validates LAYOUT-TAG agrees with the tensor's static CT
       (when known) and returns the tag-implied CT."
  (let* ((strict-p (keywordp (third expr)))
         (layout-tag (when strict-p (third expr)))
         (bindings (if strict-p (fourth expr) (third expr)))
         (n (length bindings))
         (tensor-form (second expr))
         (static-ct (%resolve-tensor-form-ct tensor-form type-resolver-fn))
         (tag-ct (when strict-p (%ts-layout-tag-to-ct layout-tag n location))))
    (cond
     ((not strict-p)
       (or static-ct
           (progn
            (log:warn "tensor-stride: cannot statically determine contiguous-term for ~S; defaulting to :last (use the strict variant to make the layout explicit)"
                      tensor-form)
            :last)))
     ((null static-ct) tag-ct)
     ((eq tag-ct static-ct) tag-ct)
     (t (error 'crisp-compiler-error
          :message (format nil "tensor-stride: layout-tag ~S implies contiguous-term ~S but the tensor's static type has contiguous-term ~S"
                     layout-tag tag-ct static-ct)
          :source-location location)))))

;; --------------------------------------------------------------------------
;; Recursive walker — used by the AD pre-pass.

(defun %make-kernel-param-type-resolver (params types)
  "Returns a closure (sym -> static-type-or-nil) built from the kernel's
   PARAMS and their declared TYPES.  Used by the AD pre-pass to resolve
   tensor-stride CT without an env."
  (let ((map (make-hash-table :test 'eq)))
    (loop for p in params for ty in types
            when (symbolp p) do (setf (gethash p map) ty))
    (lambda (sym) (and (symbolp sym) (gethash sym map)))))


(defun %expand-tensor-stride-op (form type-resolver-fn location)
  "Expand TENSOR-STRIDE form."
  (let* ((walked (cons (car form)
                       (mapcar (lambda (sub)
                                 (%expand-stride-macros-in-form sub type-resolver-fn location))
                           (cdr form))))
         (ct (%tensor-stride-resolve-ct walked type-resolver-fn location)))
    (%expand-tensor-stride-form walked ct location)))

(defun %expand-grid-stride-op (form type-resolver-fn location)
  "Expand GRID-STRIDE form."
  (let ((walked (cons (car form)
                      (mapcar (lambda (sub)
                                (%expand-stride-macros-in-form sub type-resolver-fn location))
                          (cdr form)))))
    (%expand-grid-stride-form walked location)))

(defun %expand-loop-vector-stride-op (form type-resolver-fn location)
  "Expand LOOP-VECTOR-STRIDE form."
  (let ((walked (cons (car form)
                      (mapcar (lambda (sub)
                                (%expand-stride-macros-in-form sub type-resolver-fn location))
                          (cdr form)))))
    (%expand-loop-vector-stride-form walked location)))

(defun %expand-tile-stride-op (form type-resolver-fn location)
  "Expand TILE-STRIDE form."
  (let* ((walked (cons (car form)
                       (mapcar (lambda (sub)
                                 (%expand-stride-macros-in-form sub type-resolver-fn location))
                           (cdr form))))
         (cl-pkg (find-package :crisp-language))
         (ts-sym (intern "TENSOR-STRIDE" cl-pkg))
         (strict-p (keywordp (third walked)))
         (tile-pos (if strict-p 3 2))
         (bindings (nth (1+ tile-pos) walked))
         (synth-for-ct (if strict-p
                           (list ts-sym (second walked) (third walked) bindings)
                           (list ts-sym (second walked) bindings)))
         (ct (%tensor-stride-resolve-ct synth-for-ct type-resolver-fn location)))
    (%expand-tile-stride-form walked ct location)))

(defun %expand-hardware-stride-op (form type-resolver-fn location)
  "Expand HARDWARE-STRIDE form."
  (let* ((walked (cons (car form)
                       (mapcar (lambda (sub)
                                 (%expand-stride-macros-in-form sub type-resolver-fn location))
                           (cdr form))))
         (cl-pkg (find-package :crisp-language))
         (ts-sym (intern "TENSOR-STRIDE" cl-pkg))
         ;; Detect strict variant: 3rd is layout-tag, 4th is hw-tag.
         (third (third walked))
         (strict-p (and (keywordp third)
                        (member third '(:row-major :col-major :contiguous-last :contiguous-first))))
         (hw-pos (if strict-p 3 2))
         (bindings (nth (1+ hw-pos) walked))
         (synth-for-ct (if strict-p
                           (list ts-sym (second walked) (third walked) bindings)
                           (list ts-sym (second walked) bindings)))
         (ct (%tensor-stride-resolve-ct synth-for-ct type-resolver-fn location)))
    (%expand-hardware-stride-form walked ct location)))

(defun %expand-workgroup-stride-op (form type-resolver-fn location)
  "Expand WORKGROUP-STRIDE form."
  (let ((walked (cons (car form)
                      (mapcar (lambda (sub)
                                (%expand-stride-macros-in-form sub type-resolver-fn location))
                          (cdr form)))))
    (%expand-workgroup-stride-form walked location)))

(defun %expand-let-stride-op (form type-resolver-fn location)
  "Expand LET form, hoisting tile-load/store binding values out of let-bindings."
  (let* ((bindings (cadr form))
         (body (cddr form))
         (rewritten-bindings
          (mapcar (lambda (b)
                    (if (and (consp b) (= (length b) 2) (symbolp (car b)))
                        ;; Recurse only into the VALUE position so the
                        ;; binding-name isn't accidentally rewritten.
                        (list (car b)
                              (%expand-stride-macros-in-form
                               (cadr b) type-resolver-fn location))
                        (%expand-stride-macros-in-form b type-resolver-fn location)))
              bindings))
         (rewritten-body
          (mapcar (lambda (b) (%expand-stride-macros-in-form b type-resolver-fn location))
              body))
         (hoisted-calls nil)
         (kept-bindings nil))
    (dolist (b rewritten-bindings)
      (let* ((val (and (consp b) (= (length b) 2) (cadr b)))
             (op (and (consp val) (symbolp (car val)) (car val)))
             (op-name (and op (symbol-name op))))
        (cond
         ((and op-name
               (or (string-equal op-name "LOAD-TILE-AT")
                   (string-equal op-name "STORE-TILE-AT")))
           (push val hoisted-calls))
         (t
           (push b kept-bindings)))))
    (setf hoisted-calls (nreverse hoisted-calls)
      kept-bindings (nreverse kept-bindings))
    (cond
     (hoisted-calls
       (let* ((cl-pkg (find-package :crisp-language))
              (progn-sym (intern "PROGN" cl-pkg))
              (let-sym (intern "LET" cl-pkg)))
         (if (null kept-bindings)
             `(,progn-sym ,@hoisted-calls ,@rewritten-body)
             `(,progn-sym ,@hoisted-calls
                (,let-sym ,kept-bindings ,@rewritten-body)))))
     (t
       (cons (car form) (cons rewritten-bindings rewritten-body))))))



;; Endeavour 178: one new clause -- REDUCE-VEC is expanded here (then walked), because its expansion
;; CONTAINS a loop-vector-stride that this pre-pass must rewrite.  Left unexpanded, ANF later macroexpands
;; reduce-vec and meets the raw loop-vector-stride, and AD dies with "Function SET! is not differentiable".
(defun %expand-stride-macros-in-form-base (form type-resolver-fn location)
  "Recursively walks FORM and rewrites tensor-stride / grid-stride /
   loop-vector-stride / tile-stride / hardware-stride / workgroup-stride
   forms into their expansions.  Endeavor 113: also normalises
   request-load-tile-at -> load-tile-at and await-request -> nil
   for the backward pass.

   Endeavour 206: %expand-stride-macros-in-form (below) expands fake-quant first."
  (cond
   ((atom form) form)
   ((not (and (consp form) (symbolp (car form))))
     (mapcar (lambda (sub) (%expand-stride-macros-in-form sub type-resolver-fn location)) form))
   (t
     (let ((op-name (symbol-name (car form))))
       (cond
        ((string-equal op-name "TENSOR-STRIDE")
          (%expand-tensor-stride-op form type-resolver-fn location))
        ((string-equal op-name "GRID-STRIDE")
          (%expand-grid-stride-op form type-resolver-fn location))
        ((string-equal op-name "LOOP-VECTOR-STRIDE")
          (%expand-loop-vector-stride-op form type-resolver-fn location))
        ((string-equal op-name "TILE-STRIDE")
          (%expand-tile-stride-op form type-resolver-fn location))
        ((string-equal op-name "HARDWARE-STRIDE")
          (%expand-hardware-stride-op form type-resolver-fn location))
        ((string-equal op-name "WORKGROUP-STRIDE")
          (%expand-workgroup-stride-op form type-resolver-fn location))
        ;; 178: reduce-vec hides a loop-vector-stride -- expand it, then walk the expansion.
        ((string-equal op-name "REDUCE-VEC")
          (log:debug "178: AD pre-pass expanding ~s" form)
          (%expand-stride-macros-in-form (%reduce-vec-expand form) type-resolver-fn location))
        ((string-equal op-name "LET")
          (%expand-let-stride-op form type-resolver-fn location))
        (t
          (cons (car form)
                (mapcar (lambda (sub)
                          (%expand-stride-macros-in-form sub type-resolver-fn location))
                    (cdr form)))))))))

(defun %expand-stride-macros-in-form (form type-resolver-fn location)
  "Endeavour 206: expands fake-quant first.  The whole form, because this function's calls to itself
   may not come back through this definition."
  (%expand-stride-macros-in-form-base (%expand-fake-quant-forms form) type-resolver-fn location))


;; VERBATIM re-definition of the src/ original, with ONE change: the inline
;; `forward-bindings` LOOP is replaced by a call to %collect-forward-primal-bindings
;; (see above), so multi-value primal bindings are replayed into the backward kernel.
;;; ===========================================================================================
;;; BUG 100 -- in-place scalar writes were invisible to AD.  Endeavour 177 Phase 1.
;;;
;;; A set! of a scalar local, and an in-place reduction, are bare STATEMENTS in the flat ANF.  The
;;; backward's primal replay is a LET of the forward's BINDINGS, so it never ran them: every later read
;;; of the variable saw its first value, and a set! carried no adjoint at all.
;;;
;;; The fix VERSIONS each such write on the AD path (the forward kernel is untouched):
;;;
;;;     (SET! V e)                ->  (V%V1 e)                          later reads use V%V1
;;;     (REDUCE-WARP #'+ V 0.0)   ->  (V%V1 V) (REDUCE-WARP #'+ V%V1 0.0)   later reads use V%V1
;;;
;;; A set! becomes an ordinary binding: the replay runs it, and its adjoint flows through the copy
;;; rule (BUG 099).  A reduction stays a statement, so the replay is SPLIT after the copy's binding and
;;; the statement re-runs there (%ad-assemble-primal-replay); its VJP works on V%V1's adjoint and the
;;; copy passes it back to V.  The reverse walk itself is unchanged.
;;;
;;; Deliberately narrow: top-level straight-line writes only.  A write is NOT versioned (and behaves as
;;; before) when the variable is rebound later, or appears later in a multi-value binding -- those are
;;; recognised by EQ downstream (%collect-forward-primal-bindings), and renaming would lose them.
;;; Grid reductions are not versioned: replaying one would write the outputs and counters again.
;;; ===========================================================================================

(defparameter *ad-versioned-reductions* '("REDUCE-WARP" "REDUCE-WORKGROUP" "SCAN-WARP" "SCAN-WORKGROUP")
  "BUG 100.  The in-place reductions whose result the backward's primal replay re-runs: the
   all-reduces, which touch nothing but the variable and their scratch.  Endeavour 228: and the scans
   (their variable, and any :total, which the replayed statement rewrites).")

(defun %ad-form-head-name (form)
  "The symbol-name of FORM's head, or NIL."
  (and (consp form) (car form) (symbolp (car form)) (symbol-name (car form))))

(defun %ad-tree-has-head-p (sym tree)
  "T if some list inside TREE (or TREE itself) has SYM as its head -- in an ANF body that is a
   binding of SYM, since a variable is never called."
  (and (consp tree)
       (or (eq (car tree) sym)
           (loop for x on tree
                 thereis (and (consp (car x)) (%ad-tree-has-head-p sym (car x)))))))

(defun %ad-tree-mentions-p (sym tree)
  "T if SYM occurs anywhere in TREE."
  (cond ((eq tree sym) t)
        ((consp tree) (or (%ad-tree-mentions-p sym (car tree))
                          (%ad-tree-mentions-p sym (cdr tree))))
        (t nil)))

(defun %ad-multi-value-binding-shape-p (form)
  "T if FORM looks like a flat-ANF multi-value binding (V1 V2 .. expr)."
  (and (consp form) (> (length form) 2)
       (not (equal (%ad-form-head-name form) "SET!"))
       (every #'symbolp (butlast form))
       (consp (car (last form)))))

(defun %ad-versionable-p (v rest)
  "BUG 100.  May V be versioned, given REST (the flat-ANF forms after the write)?  Not if a later form
   rebinds it, nor if it appears in a later multi-value binding (see the section header)."
  (and v (symbolp v) (not (keywordp v))
       (not (%ad-tree-has-head-p v rest))
       (notany (lambda (f) (and (%ad-multi-value-binding-shape-p f) (%ad-tree-mentions-p v f)))
               rest)))

(defun %ad-version-sym (v n)
  "The Nth version of variable V: V%VN."
  (intern (format nil "~A%V~D" (symbol-name v) n)
          (or (symbol-package v) (find-package :crisp.compiler))))

(defun %ad-version-in-place-writes (flat-anf)
  "BUG 100.  Versions the top-level in-place scalar writes of FLAT-ANF (see the section header).
   Returns (values NEW-FLAT-ANF REPLAY-STATEMENTS), the latter an alist (VERSION-SYM . STATEMENT) of
   the reductions the primal replay must re-run, in order."
  (let ((out '()) (stmts '()) (scalars '()) (counter 0) (rest flat-anf))
    (loop while rest
          do (let* ((form (pop rest))
                    (head (%ad-form-head-name form)))
               (cond
                ;; (SET! V e) of a scalar local -> (V%Vn e)
                ((and (equal head "SET!") (= (length form) 3)
                      (symbolp (second form)) (member (second form) scalars)
                      (%ad-versionable-p (second form) rest))
                  (let* ((v (second form))
                         (nv (%ad-version-sym v (incf counter))))
                    (log:debug "BUG 100: set! ~a -> binding ~a" v nv)
                    (push (list nv (third form)) out)
                    (push nv scalars)
                    (setf rest (subst nv v rest))))
                ;; Endeavour 177: a DEPENDENT reduction -> one copy per clause variable, then the
                ;; reduction over the copies.  Keyed for the replay on the LAST copy.
                ((and (member head *ad-versioned-reductions* :test #'equal)
                      (%dependent-reduction-form-p form)
                      (every (lambda (c) (%ad-versionable-p (first c) rest)) (third form)))
                  (let* ((vars (mapcar #'first (third form)))
                         (nvs  (mapcar (lambda (v) (%ad-version-sym v (incf counter))) vars))
                         (stmt (list* (first form) (second form)
                                      (mapcar (lambda (c nv) (cons nv (rest c))) (third form) nvs)
                                      (cdddr form))))
                    (log:debug "177: dependent ~a of ~a -> copies ~a + replayed statement" head vars nvs)
                    (loop for v in vars for nv in nvs do (push (list nv v) out))
                    (push stmt out)
                    (push (cons (car (last nvs)) stmt) stmts)
                    (setf scalars (append nvs scalars))
                    (loop for v in vars for nv in nvs do (setf rest (subst nv v rest)))))
                ;; (REDUCE-xxx f V id ..) -> (V%Vn V) (REDUCE-xxx f V%Vn id ..)
                ((and (member head *ad-versioned-reductions* :test #'equal)
                      (>= (length form) 4)
                      (%ad-versionable-p (third form) rest))
                  (let* ((v (third form))
                         (nv (%ad-version-sym v (incf counter)))
                         (stmt (list* (first form) (second form) nv (cdddr form))))
                    (log:debug "BUG 100: ~a of ~a -> copy ~a + replayed statement" head v nv)
                    (push (list nv v) out)
                    (push stmt out)
                    (push (cons nv stmt) stmts)
                    (push nv scalars)
                    (setf rest (subst nv v rest))))
                (t
                  ;; a scalar local: bound by a two-element binding whose value is not a constructor
                  (when (and (consp form) (= (length form) 2) (car form) (symbolp (car form))
                             (let ((h (%ad-form-head-name (second form))))
                               (not (and h (>= (length h) 5) (string= "MAKE-" h :end2 5)))))
                    (push (car form) scalars))
                  (push form out)))))
    (values (nreverse out) (nreverse stmts))))

;; Endeavour 225 (BUG 209): set by %gbw-assemble-backward (autodiff.lisp), read and
;; cleared by %ad-assemble-primal-replay below.  Defined HERE because macros.lisp
;; loads before autodiff.lisp.
(defvar *225-top-level-replay* nil
  "Endeavour 225 (BUG 209): the top-level fill statements the kernel's primal replay must re-run, an
   alist ((PRECEDING-BINDING-SYM ...) . STATEMENT) in forward order -- the binding symbols nearest
   first.  Set by %gbw-assemble-backward (%225-plan-top-level-replay), consumed by
   %ad-assemble-primal-replay.")

(defun %ad-assemble-primal-replay (bindings stmts body)
  "BUG 100.  The backward's primal replay around BODY: a LET of BINDINGS, SPLIT after each version
   symbol's binding so the reduction in STMTS (VERSION-SYM . STATEMENT) re-runs exactly there --
       (let (b1 .. (V%V1 V)) (reduce-warp #'+ V%V1 0.0) (let (..rest..) BODY))
   A statement whose version binding was dropped from the replay (an unreplayable dependency) cannot
   run and is skipped -- every later binding reading it was dropped with it.
   Endeavour 225 (BUG 209): the top-level tile fills planned in *225-top-level-replay* are merged in,
   each keyed to the nearest preceding binding that IS in the replay, and every statement is placed
   by its key's position (a stable sort keeps forward order).  A fill none of whose preceding
   bindings is replayed is refused: dropping it would bring the silent wrong gradient back."
  (let* ((plan *225-top-level-replay*)
         (keyed (loop for (syms . stmt) in plan
                      for key = (find-if (lambda (s) (find s bindings :key (lambda (b) (and (consp b) (first b)))))
                                         syms)
                      do (unless key
                           (error 'crisp-compiler-error
                                  :message (format nil "cannot differentiate: the backward must re-run ~s to rebuild a scratch tile it reads, but none of the bindings before it is in the primal replay (BUG 209)" stmt)
                                  :source-location nil))
                      collect (cons key stmt)))
         (all (stable-sort (append stmts keyed) #'<
                           :key (lambda (e) (or (position (car e) bindings :key (lambda (b) (and (consp b) (first b))))
                                               ;; a BUG 100 version not in the replay: last, where
                                               ;; the core warns and skips it, as before
                                               most-positive-fixnum)))))
    (setf *225-top-level-replay* nil)
    (when keyed
      (log:debug "225 (BUG 209): splicing ~d top-level fill statement(s) into the primal replay" (length keyed)))
    (%225-assemble-primal-replay-core bindings all body)))

;;; %generate-backward-kernel-ast, decomposed (refactor-oct, 2026-10-16) -- each helper is a piece MOVED
;;; from its body, called where that piece used to run.

(defun %bkg-prepare-body (raw-body record-subs-ht record-type-ht inputs input-types)
  "The kernel body as the AD walk will see it: record accessors substituted, matrix-multiply-tile-stride
   pre-lowered, and stride macros expanded."
  (let* ((subst-body
          (mapcar (lambda (form)
                    (%substitute-record-accessors form record-subs-ht record-type-ht))
              raw-body))
         ;; 107: AD pre-pass — rewrite stride macros into their expansions
         ;; using a kernel-param-based type resolver for tensor-stride CT.
         ;; The resolver is built from the ORIGINAL inputs/input-types
         ;; (not flat-inputs) so tensor-stride forms over a record param
         ;; resolve against the record's type before SROA renaming.  In
         ;; practice the tensor expression is a bare param name; the
         ;; resolver handles that cleanly.
         (kernel-type-resolver (%make-kernel-param-type-resolver inputs input-types))
         ;; 145 P8: lower matrix-multiply-tile-stride FIRST — the 107 pre-pass below
         ;; does not know it, and ANF mangles it if it survives.
         (mmts-lowered-body (mapcar #'%mma-ad-prelower-mmts subst-body)))
    (mapcar (lambda (form)
              (%expand-stride-macros-in-form form kernel-type-resolver nil))
        mmts-lowered-body)))

(defun %bkg-refuse-if-nothing-differentiable (name flat-inputs flat-input-types diff-flat-inputs
                                              struct-shadow-info)
  "Refuses kernel NAME when it has inputs but none that can carry a gradient."
  (when (and flat-inputs
             (null diff-flat-inputs)
             (null struct-shadow-info)
             (not (some #'%crisp-integer-tensor-type-p flat-input-types))
             (not (%has-diff-capable-scalar-input-p flat-input-types)))
        (error 'crisp.compiler:crisp-compiler-error
          :message (format nil "Cannot differentiate kernel ~A: no differentiable parameters (all inputs have non-float types -- add (forward-only) declaration or use float element types)" name))))

(defun %bkg-struct-shadow-table (struct-shadow-info flat-anf)
  "Struct-at-boundary shadows as an EQ table PARAM -> (SHADOW-INFO . LEAVES), with FLAT-ANF's
   intermediates registered against it; NIL when there are no shadows."
  (when struct-shadow-info
        (let ((ht (make-hash-table :test 'eq)))
          (dolist (entry struct-shadow-info)
            (setf (gethash (first entry) ht)
              (cons (second entry)
                    (fourth entry))))
          (%register-shadow-anf-intermediates flat-anf ht)
          ht)))

(defun %bkg-record-param-field-adjs-table (record-subs-ht pkg)
  "Endeavor 103 Phase A: each record parameter -> ((FIELD-NAME . FIELD_ADJ) ...), so record-at-boundary
   accessor calls route adjoints into the SROA'd field's adjoint; NIL when there are no record params."
  (when (> (hash-table-count record-subs-ht) 0)
        (let ((ht (make-hash-table :test 'eq)))
          (maphash
            (lambda (rsym field-alist)
              (let ((adj-alist
                     (loop for entry in field-alist
                           for fname = (car entry)
                           for fsym = (cdr entry)
                             unless (eq fname :%nested-leaf%)
                           collect (cons (symbol-name fname)
                                         (intern (format nil "~A_ADJ" (symbol-name fsym))
                                                 pkg)))))
                (setf (gethash rsym ht) adj-alist)))
            record-subs-ht)
          ht)))

(defun %bkg-fix-up-walk (raw-backward-walk grad-cell-syms struct-shadow-info)
  "The backward walk's three fix-ups, in order: record grad-cell emissions, leaf-adjoint bindings for
   struct shadows, and struct-shadow writes."
  (let* ((backward-walk-1
          (%fix-record-grad-cell-emissions raw-backward-walk grad-cell-syms))
         (backward-walk-2
          (if struct-shadow-info
              (let ((all-leaves
                     (loop for entry in struct-shadow-info
                             append (%collect-all-leaf-adj-syms (fourth entry)))))
                (%ensure-leaf-adj-bindings backward-walk-1 all-leaves))
              backward-walk-1)))
    (%fix-struct-shadow-writes backward-walk-2 struct-shadow-info)))

(defun %bkg-kernel-form (bwd-name bwd-params bwd-types exploded-params exploded-types body-forms)
  "The emitted backward kernel: register BWD-NAME's declared signature, then a def-kernel-exact whose
   body is BODY-FORMS followed by (return)."
  `(progn
    (eval-when (:compile-toplevel :load-toplevel :execute)
      (setf (gethash ',bwd-name crisp.compiler::*kernel-declared-signatures*)
        (loop for p in ',bwd-params
              for t-spec in ',bwd-types
              collect (cons p t-spec))))
    (def-kernel-exact ,bwd-name ,exploded-params
                      (declare #'(,@exploded-types))
                      ,@body-forms
                      (return))))

;; Endeavour 224: bound by %generate-backward-kernel-ast below (the inputs of the kernel whose
;; backward is being built), read by %224-refuse-whole-struct-element-access (autodiff.lisp).
;; Defined HERE because macros.lisp loads before autodiff.lisp: a let of an undeclared
;; variable would compile as a lexical binding.
(defvar *224-backward-inputs* :unknown
  "Endeavour 224: the inputs of the kernel whose backward is being built (bound by the
   %generate-backward-kernel-ast wrapper), or :UNKNOWN outside one.")

(defun %generate-backward-kernel-ast-base (name params signature-types raw-body)
  "Generates the def-kernel-exact AST for the backward (gradient) pass.
   Endeavor 103 Phase A: dyn-binds *record-param-field-adjs* so record-at-
   boundary accessor calls route adj into the SROA'd field's adj sym.
   Endeavor 107: pre-expands stride macros (tensor-stride / grid-stride /
   loop-vector-stride) in the kernel body so AD walks the expansion.
   Endeavor 145 P1: the forward primal replay now collects MULTI-VALUE bindings
   too (via %collect-forward-primal-bindings), so `(M N (outer-dimensions A B))`
   is bound in the backward body instead of dangling as \"Unknown variable M\".
   Endeavour 223: soa member views are canonicalized to member reads/writes before ANF, and
   get-struct copies of a soa-vector input to member reads, and a scratch soa-vector to one
   scratch vector per member.

   BUG 212: the body is versioned by %bug212-version-scalar-writes before ANF (a scalar set! inside a
   loop, a conditional or a nested scope, read after it).

   Endeavour 224: the body before 224; %generate-backward-kernel-ast (below) canonicalizes the
   signature types, inlines AoS member reads and scalarizes struct values, then calls this."
  (multiple-value-bind (inputs input-types outputs output-types)
      (%split-kernel-inputs-outputs params signature-types)
    ;; BUG 187: a <P>_GRAD parameter would BE the generated gradient name of P.
    (%187-refuse-grad-name-collisions name (append inputs outputs))
    (let* ((pkg (symbol-package name))
           (bwd-name (intern (format nil "~a_GRAD" (symbol-name name)) pkg)))
      (multiple-value-bind (flat-inputs flat-input-types record-reassembly-bindings
                                        rec-grad-out-params rec-grad-out-types
                                        record-subs-ht record-type-ht grad-cell-syms
                                        struct-shadow-info)
          (%expand-record-kernel-inputs inputs input-types pkg)
        (let* ((expanded-body
                 ;; Endeavour 223: (~ ws i), ws a soa member VIEW, back to (m~ sv i) -- see
                 ;; %223-canonicalize-soa-member-views.  Needs the OUTPUTS too (views of a soa &out).
                 ;; Endeavour 223: get-struct copies of a soa INPUT -> member reads (inputs only:
                 ;; a copy of an input can never go stale), then member views (inputs and outputs).
                 (%223-canonicalize-soa-member-views
                  (%223-canonicalize-soa-get-struct
                   (%223-canonicalize-scratch-soa-vectors
                    (%bkg-prepare-body (%223-canonicalize-loop-soa-stride
                                       raw-body (append inputs outputs) (append input-types output-types))
                                      record-subs-ht record-type-ht inputs input-types))
                   inputs input-types)
                  (append inputs outputs) (append input-types output-types))))
          (multiple-value-bind (bwd-params bwd-types diff-flat-inputs diff-flat-input-types)
              (%compute-backward-kernel-params flat-inputs flat-input-types outputs output-types
                                               record-subs-ht rec-grad-out-params rec-grad-out-types pkg inputs)
            (%bkg-refuse-if-nothing-differentiable name flat-inputs flat-input-types
                                                   diff-flat-inputs struct-shadow-info)
            (multiple-value-bind (exploded-params exploded-types bwd-cell-reassembly-bindings)
                (%explode-kernel-args bwd-params bwd-types)
              (let* ((augmented-diff-flat-inputs
                      (append diff-flat-inputs
                        (mapcar #'first struct-shadow-info)))
                     (augmented-diff-flat-input-types
                      (append diff-flat-input-types
                        (loop for entry in struct-shadow-info
                              for p = (first entry)
                              collect (nth (position p flat-inputs :test #'eq)
                                           flat-input-types)))))
                (if (and (null augmented-diff-flat-inputs)
                         (null struct-shadow-info))
                    (%bkg-kernel-form bwd-name bwd-params bwd-types exploded-params exploded-types
                                      nil)
                    ;; Endeavor 146 Gap 3: lower with-warp-specialization BEFORE anf-transform.
                    ;; anf-transform knows a fixed set of control forms (IF, DOTIMES,
                    ;; WITH-PRECISION ...) whose bodies it must NOT hoist.  with-warp-
                    ;; specialization is not among them, so its role bodies were lifted out
                    ;; into the flat statement sequence and the warp gating VANISHED:
                    ;;     (%ANF-T-6  (SET! (~ C W L) %ANF-T-5))   ; producer body, unconditional
                    ;;     (%ANF-T-7  (:PRODUCER %ANF-T-6))
                    ;;     (WITH-WARP-SPECIALIZATION %ANF-T-3 %ANF-T-7 %ANF-T-11)
                    ;; A backward built from that would run BOTH role bodies in every warp.
                    ;; The reported symptom was only "Function CONSUMER is not differentiable";
                    ;; the damage underneath it was worse and silent.
                    ;;
                    ;; Lowering here — with the ANALYZER's own %lower-warp-specialization —
                    ;; hands anf-transform an ordinary let/if it already treats as control flow,
                    ;; so nothing downstream needs to know the construct exists.  This is the AD
                    ;; path only; the forward still analyses the original form.
                    (let* ((anf-body (mapcar #'anf-transform
                                             (%bug212-version-scalar-writes
                                              (%ad-canonicalize-warp-specialization expanded-body))))
                           (versioned (multiple-value-list
                                       ;; BUG 100: version in-place scalar writes
                                       (%ad-version-in-place-writes (flatten-anf-body anf-body))))
                           (flat-anf (first versioned))
                           (replay-statements (second versioned))
                           ;; 145 P1: was an inline 2-element-only LOOP here.
                           ;; BUG 037: staged-tile primal reads resolve to their global source.
                           (forward-bindings
                            (let ((*ad-tile-src-map* (%mma-ad-tile-source-map flat-anf)))
                              (%ad-rewrite-primal-bindings
                               (%collect-forward-primal-bindings flat-anf anf-body))))
                           (struct-shadow-ht (%bkg-struct-shadow-table struct-shadow-info flat-anf))
                           (kernel-record-param-field-adjs-ht
                            (%bkg-record-param-field-adjs-table record-subs-ht pkg))
                           (raw-backward-walk
                            (let ((*struct-kernel-param-shadows* struct-shadow-ht)
                                  (*record-param-field-adjs* kernel-record-param-field-adjs-ht))
                              (generate-backward-walk flat-anf
                                                      augmented-diff-flat-inputs outputs
                                                      augmented-diff-flat-input-types output-types
                                                      :kernel-pkg pkg)))
                           (backward-walk
                            (%bkg-fix-up-walk raw-backward-walk grad-cell-syms struct-shadow-info))
                           (all-reassembly (append bwd-cell-reassembly-bindings record-reassembly-bindings)))
                      (%bkg-kernel-form bwd-name bwd-params bwd-types exploded-params exploded-types
                                        `((let (,@all-reassembly)
                                            ,(%ad-assemble-primal-replay forward-bindings replay-statements
                                                                         backward-walk))))))))))))))

(defun %generate-backward-kernel-ast (name params signature-types raw-body)
  "Endeavour 224 wrapper: canonicalizes SIGNATURE-TYPES (%224-canonicalize-instance-types) -- each
   def-struct template instance instantiated on demand, given its shadow, and named by its
   instance symbol -- rewrites (m~ (~ av i)) on a vector of structs AV to (m~ av i)
   (%224-inline-aos-member-reads), scalarizes struct values (%224-scalarize-struct-values), and
   builds the backward kernel as before, with *224-backward-inputs* bound to its inputs."
  (let* ((canon (mapcar #'%224-canonicalize-instance-types signature-types))
         (aos (loop for p in params
                    for ty in canon
                    for parts = (and p (symbolp p) (%224-aos-parts ty))
                    when parts collect (cons p (first parts))))
         (body (if aos
                   (mapcar (lambda (f) (%224-inline-aos-member-reads f aos)) raw-body)
                   raw-body))
         (body (%224-scalarize-struct-values body params canon)))
    (unless (equal canon signature-types)
      (log:info "224: backward kernel ~a: signature types ~s -> ~s" name signature-types canon))
    (when aos
      (log:info "224: backward kernel ~a: vector-of-struct parameters ~s" name aos))
    (let ((*224-backward-inputs* (nth-value 0 (%split-kernel-inputs-outputs params canon))))
      (%generate-backward-kernel-ast-base name params canon body))))



(defun %foreign-c-name (sym)
  "C name to emit for a foreign-function symbol. Verbatim when the symbol was
   written with any lowercase character (i.e. escaped, like |myFunc|), otherwise
   downcased -- the common case, since unescaped Lisp symbols are uppercased on
   read while C library names are typically lowercase."
  (let ((n (symbol-name sym)))
    (if (some #'lower-case-p n) n (string-downcase n))))

(defun parse-kernel-signature (name params body)
  "Parses kernel parameters and body, performing validation and type extraction.
   Returns (values exploded-params exploded-types reassembly-bindings raw-body other-decls).
   Endeavour 240 (D8): the type-function calls in the leading declare forms are resolved to their
   spellings first (%240-resolve-kernel-declares)."
  (setf body (%240-resolve-kernel-declares body))

  ;; Validate C-Style Name
  (let ((name-str (symbol-name name)))
    (when (find #\- name-str)
          (error "Invalid Kernel Name '~a': Kernels requires C-style identifiers (no dashes)." name)))

  (when (or (member '&optional params) (member '&key params))
        (error "Kernels (def-kernel/def-kernel-exact) do not support &optional or &key parameters."))

  ;; Extract declarations
  (let* ((declare-forms (loop for f in body while (and (listp f) (eq (car f) 'declare)) collect f))
         (raw-body (nthcdr (length declare-forms) body))
         (declarations (loop for d in declare-forms append (rest d))))

    ;; Parse type declarations into a map
    (let ((type-map (%parse-kernel-type-declarations params declarations)))

      ;; Validate parameters and build signature types
      (let ((signature-types (%validate-kernel-parameters params type-map name)))

        (log:debug "DEBUG PARSE-KERNEL: ~a Params: ~a Types: ~a" name params signature-types)

        ;; Explode parameters
        (multiple-value-bind (exploded-params exploded-types reassembly-bindings)
            (%explode-kernel-args params signature-types)

          ;; Check AD constraints for kernels
          (let ((is-differentiable (%check-differentiate-kernel-signature name signature-types declarations)))

            ;; Determine other declarations to preserve
            (let ((other-decls (loop for d in declarations
                                       unless (or (and (consp d) (member (car d) '(function type)))
                                                  (and (symbolp d) (string-equal (symbol-name d) "FORWARD-ONLY")))
                                     collect d)))
              (values exploded-params exploded-types reassembly-bindings raw-body other-decls signature-types is-differentiable))))))))


(defmacro def-kernel (name params &rest body)
  "Defines a GPU Kernel (Entry Point).
   
   Constraint: All parameter types MUST be complete.
   Incomplete types (missing compile-time properties) are forbidden at the kernel boundary
   because the host must know the exact layout to marshall arguments."

  ;; Use the helper to parse and validate, avoiding code duplication and monolithic macros
  (multiple-value-bind (exploded-params exploded-types reassembly-bindings raw-body other-decls signature-types is-differentiable)
      (parse-kernel-signature name params body)

    ;; Expand to def-kernel-exact.
    ;; When the kernel is forward-only (not differentiable), add a (non-differentiable)
    ;; declaration so that internal-def-function can suppress the ANF transformation.
    ;; This mirrors the (entry-point) declare pattern -- a list form, safe for
    ;; parse-function-declarations which calls (car x) on each declaration.
    (let ((non-diff-decl (unless is-differentiable '((non-differentiable)))))
      `(progn
        (eval-when (:compile-toplevel :load-toplevel :execute)
          (setf (gethash ',name crisp.compiler::*kernel-declared-signatures*)
            (loop for p in ',params
                  for t-spec in ',signature-types
                  collect (cons p t-spec))))
        (def-kernel-exact ,name ,exploded-params
                          (declare #'(,@exploded-types))
                          ,@(when (or other-decls non-diff-decl)
                                  `((declare ,@other-decls ,@non-diff-decl)))
                          (let (,@reassembly-bindings)
                            ,@raw-body))

        ;; Inject the Backward Kernel AST if differentiation is enabled and allowed
        ,@(when is-differentiable
                (list (%generate-backward-kernel-ast name params signature-types raw-body)))))))


(defmacro def-grid-function (name params &rest body)
  "Defines a grid-level function.
   Grid functions have a dispatch-level context in their body: they can call both
   thread-level (def-function) and grid-level functions.

   Unlike def-function:
   - Cannot return values (void).
   - Cannot be called from def-function (thread-level context).

   Unlike def-kernel:
   - Lisp-style naming allowed (dashes ok, case-insensitive).
   - Supports &optional and &key parameters.
   - Not an entry point; cannot be enqueued by the host directly."
  (let* ((declare-forms (loop for f in body
                              while (and (listp f) (eq (car f) 'declare))
                              collect f))
         (body-forms (nthcdr (length declare-forms) body)))
    `(progn
      (eval-when (:compile-toplevel :load-toplevel :execute)
        (setf (gethash ',name crisp.compiler::*grid-functions*) t))
      (def-function ,name ,params
                    ,@declare-forms
                    (declare (grid-function))
                    ,@body-forms
                    (return)))))


(defmacro with-struct-accessors (struct-type bindings &body body)
  "Iterates over the members of a struct type, binding accessor symbols to the provided variables.
   Bindings: (aos-var [soa-var] [:access type])
   Returns a PROGN containing the expanded body forms."
  (let* ((aos-var (first bindings))
         (rest-bindings (rest bindings))
         ;; Manual parsing of optional SOA-VAR and keys
         (soa-var (if (and rest-bindings (not (keywordp (first rest-bindings))))
                      (pop rest-bindings)
                      nil))
         (access (let ((k (getf rest-bindings :access)))
                   (if k k :public)))
         (struct-def (gethash struct-type *crisp-structs*)))

    (unless struct-def
      (error "Unknown struct type '~a' in with-struct-accessors." struct-type))

    (let ((forms '())
          (pkg (symbol-package struct-type)))
      (dolist (member (crisp-struct-definition-members struct-def))
        (let* ((member-name (first member))
               (aos-accessor-name
                (ecase access
                  (:public (intern (format nil "~a~~" member-name) pkg))
                  (:raw (intern (format nil "~~~a~~" member-name) pkg))))
               (soa-accessor-name (intern (format nil "~a~~" member-name) pkg)))

          (let ((expanded-body
                 (mapcar (lambda (form)
                           (let ((f (subst aos-accessor-name aos-var form)))
                             (if soa-var
                                 (subst soa-accessor-name soa-var f)
                                 f)))
                     body)))
            (setf forms (append forms expanded-body)))))

      `(progn ,@forms))))

;;;; ----------------------------------------------------------------------
;;;; Endeavour 206 -- an alias may name a handle with an accessor element
;;;; See tests/spec/206-microfloat-blocks/microfloat-blocks.md.
;;;; ----------------------------------------------------------------------

(defun %resolve-handle-element-accessor (spec)
  "Endeavour 206.  SPEC with an accessor element resolved, as in (vector (base T) ...), so that the
   compiler and the metadata both see the real type.
   Endeavour 240: a def-type of a type function call, (def-type wide-t (unsigned-of long)), is resolved
   whole, for the same reason."
  (if (%240-call-form-p spec)
      (resolve-type-accessor spec)
      (if (and (consp spec) (consp (cdr spec)) (%type-accessor-form-p (second spec)))
          (list* (first spec) (resolve-type-accessor (second spec)) (cddr spec))
          spec)))

(defmacro def-type (name type-spec)
  "Defines a type alias.
   Example: (def-type T int)"
  (let ((type-spec (%resolve-handle-element-accessor type-spec)))
    `(eval-when (:compile-toplevel :load-toplevel :execute)
       (unless (crisp.compiler::valid-type-p ',type-spec)
         (error "Unknown type '~a'." ',type-spec))
       (setf (gethash ',name crisp.compiler::*crisp-template-aliases*) (cons nil ',type-spec))
       (setf (gethash ',name crisp.compiler::*crisp-type-aliases*) ',type-spec))))

(defmacro def-hardware-profile (name &rest proplist)
  "Endeavor 130: define a named hardware profile — a property list describing a
   target's capabilities and limits (SIMD width, register file, shared memory,
   work-group bounds, MMA shapes, ...) that the compiler uses for validation and,
   later, optimization.  See docs/topology.md.  Keys and values are validated at
   compile-toplevel time; unknown keys and malformed values are compile errors."
  `(eval-when (:compile-toplevel :load-toplevel :execute)
     (crisp.compiler::register-hardware-profile ',name ',proplist)))

(defun %parse-ct-literal (value)
  "If VALUE is a symbol whose name looks like a typed numeric literal (e.g. 2.0F,
   100UC), parse and return the underlying number.  Otherwise return VALUE unchanged."
  (if (not (symbolp value))
      value
      (let* ((name (symbol-name value))
             ;; Longest-first so BF is checked before F, UL before L, etc.
             (suffixes '("BF" "UC" "UL" "US" "U" "S" "L" "C" "H" "F" "D"))
             (suffix (some (lambda (s)
                             (let ((sl (length s)) (nl (length name)))
                               (when (and (> nl sl)
                                          (string= s (subseq name (- nl sl))))
                                     s)))
                         suffixes)))
        (if suffix
            (let* ((num-str (subseq name 0 (- (length name) (length suffix))))
                   (parsed (ignore-errors (read-from-string num-str))))
              (if (numberp parsed) parsed value))
            value))))


(defun %generate-struct-accessor (member-spec name pkg runtime-index)
  "Helper: Generates accessor (and setter) for a single struct member.
   Returns (values accessor-form new-runtime-index).
   Fix: typed-literal symbols in :c-t defaults are resolved to their numeric values."
  (let* ((member-name (first member-spec))
         (is-ct (and (consp member-spec) (eq (third member-spec) :c-t)))
         (raw-value (when is-ct (fourth member-spec)))
         ;; Resolve typed-literal symbols (e.g. 2.0F -> 2.0) for c-t defaults.
         (value (when is-ct (%parse-ct-literal raw-value)))
         (accessor-name (intern (format nil "~a~~" member-name) pkg)))
    (cond
     ;; Compile-time member with value -> constant accessor macro
     ((and is-ct value)
       (values `(defmacro ,accessor-name (obj)
                  (declare (ignore obj))
                  ',value)
         runtime-index))
     ;; Compile-time member without value -> skip (incomplete type)
     (is-ct
       (values nil runtime-index))
     ;; Runtime member -> function accessor
     (t
       (let* ((idx runtime-index)
              ;; ADV-018: when NAME has a c-t member with no default, the bare NAME is an
              ;; incomplete type, so this accessor becomes an implicit template -- and an
              ;; implicit template instantiates with an EMPTY return type unless one is declared
              ;; ("Expected (NIL) but inferred (INT)").  Declare the member's type in that case
              ;; only; every other struct keeps the accessor form it always had.
              (sd (lookup-struct-definition name))
              (incomplete-p (and sd (some (lambda (m) (and (consp m) (eq (third m) :c-t) (null (fourth m))))
                                          (crisp-struct-definition-members sd)))))
         (values (if incomplete-p
                     `(def-function ,accessor-name ((obj ,name))
                                    (declare (function ((,name) => ,(second member-spec))))
                                    (return (%extract-struct-member obj ,idx)))
                     `(def-function ,accessor-name ((obj ,name))
                                    (return (%extract-struct-member obj ,idx))))
           (1+ runtime-index)))))))

(defun %generate-raw-accessor (member-spec name pkg runtime-index)
  "Helper: Generates raw accessor for a runtime struct member.
   Returns (values accessor-form new-runtime-index)."
  (let* ((is-ct (and (consp member-spec) (eq (third member-spec) :c-t))))
    (if is-ct
        (values nil runtime-index)
        (let* ((member-name (first member-spec))
               (raw-accessor-name (intern (format nil "~~~a~~" member-name) pkg))
               (idx runtime-index))
          (values `(def-function ,raw-accessor-name ((obj ,name))
                                 (declare (crisp-system-generated))
                                 (return (%extract-struct-member obj ,idx)))
            (1+ runtime-index))))))


(defmacro def-struct (name &rest members)
  "Defines a new Crisp struct type. Supports brand declarations."
  (let* (;; Separate brand declarations from regular members
         (brand-decls (remove-if-not (lambda (m) (and (consp m) (eq (car m) 'brand))) members))
         (regular-members (remove-if (lambda (m) (and (consp m) (eq (car m) 'brand))) members))
         (parsed-members (mapcar #'parse-struct-member-spec regular-members))
         (constructor-name (intern (format nil "MAKE-~a" name) (symbol-package name))))
    ;; Register brands at macro-expansion time
    (dolist (brand brand-decls)
      (register-brand-definition name brand))
    ;; Register struct at macro-expansion time (for visibility to subsequent code)
    (register-struct-definition name parsed-members)
    ;; Emit code to register using eval-when, AND the constructor MACRO
    `(progn
      (eval-when (:compile-toplevel :load-toplevel :execute)
        ;; Register brands
        ,@(mapcar (lambda (brand)
                    `(register-brand-definition ',name ',brand))
              brand-decls)
        ;; Register struct
        (register-struct-definition ',name ',parsed-members))

      (defmacro ,constructor-name (&rest args)
        (let ((reordered (validate-and-reorder-struct-args ',name ',parsed-members args)))
          `(%construct-struct ,',name ,@reordered)))

      ;; Generate accessors
      ,@(let ((runtime-index 0)
              (pkg (symbol-package name))
              (forms '()))
          (dolist (member-spec parsed-members)
            (multiple-value-bind (accessor-form new-idx)
                (%generate-struct-accessor member-spec name pkg runtime-index)
              (cl:when accessor-form
                (push accessor-form forms))
              (setf runtime-index new-idx)))
          (nreverse forms))

      ;; Generate raw accessors
      ,@(let ((runtime-index 0)
              (pkg (symbol-package name))
              (forms '()))
          (dolist (member-spec parsed-members)
            (multiple-value-bind (raw-form new-idx)
                (%generate-raw-accessor member-spec name pkg runtime-index)
              (cl:when raw-form
                (push raw-form forms))
              (setf runtime-index new-idx)))
          (nreverse forms)))))


(defun %ct-resolve-value (value)
  "Resolve VALUE to a Lisp number if it is a typed-literal symbol (e.g. 2.0F, 100UC).
   SBCL reads suffix-notation literals as symbols; this converts them to the
   underlying number so :c-t default accessors have the right return type.
   Returns VALUE unchanged if it is not a recognisable typed literal."
  (if (and (symbolp value) (not (null value)) (not (eq value t)))
      (let* ((nm (symbol-name value))
             (sfxs '("BF" "UC" "UL" "US" "U" "S" "L" "C" "H" "F" "D"))
             (sfx (some (lambda (s)
                          (let ((sl (length s)) (nl (length nm)))
                            (when (and (> nl sl) (string= s (subseq nm (- nl sl)))) s)))
                      sfxs))
             (num (when sfx (ignore-errors (read-from-string (subseq nm 0 (- (length nm) (length sfx))))))))
        (if (numberp num) num value))
      value))

(defmacro def-record (name &rest members)
  "Defines a new Crisp record type (virtual struct). Supports brand declarations."
  (let* (;; Separate brand declarations from regular members
         (brand-decls (remove-if-not (lambda (m) (and (consp m) (eq (car m) 'brand))) members))
         (regular-members (remove-if (lambda (m) (and (consp m) (eq (car m) 'brand))) members))
         (parsed-members (mapcar #'parse-struct-member-spec regular-members))
         (constructor-name (intern (format nil "MAKE-~a" name) (symbol-package name))))
    ;; Register brands at macro-expansion time
    (dolist (brand brand-decls)
      (register-brand-definition name brand))
    ;; Register at macro-expansion time
    (register-struct-definition name parsed-members :record)
    ;; Emit code
    `(progn
      (eval-when (:compile-toplevel :load-toplevel :execute)
        ;; Register brands
        ,@(mapcar (lambda (brand)
                    `(register-brand-definition ',name ',brand))
              brand-decls)
        ;; Register record
        (register-struct-definition ',name ',parsed-members :record))

      (defmacro ,constructor-name (&rest args)
        (let ((reordered (validate-and-reorder-struct-args ',name ',parsed-members args)))
          `(%construct-struct ,',name ,@reordered)))

      ,@(let ((runtime-index 0)
              (pkg (symbol-package name)))
          (loop for member-spec in parsed-members
                collect
                  (let* ((member-name (first member-spec))
                         (is-ct (and (consp member-spec) (eq (third member-spec) :c-t)))
                         (value (cl:when is-ct (fourth member-spec)))
                         (type (second member-spec))
                         (accessor-name (intern (format nil "~a~~" member-name) pkg)))
                    (if is-ct
                        (if (or (eq type 'type-spec) (eq type 'symbol) (null value))
                            ;; Skip generating accessors for non-runtime types or undefined values (incomplete types)
                            nil
                            `(def-function ,accessor-name ((obj ,name))
                                           (declare (function ((,name) => ,type)))
                                           (declare (crisp-system-generated))
                                           (return ,(cl:let* ((v (%ct-resolve-value value))
                                                              ;; Cast integer literals to numeric c-t types
                                                              ;; to avoid int vs ulong/uint/long etc. mismatch.
                                                              (cast-fn (cl:when (cl:and (cl:integerp v)
                                                                                  (cl:member type '(ulong uint ushort uchar long short char)))
                                                                         (cl:intern (cl:format nil "TO-~a" type) pkg))))
                                                      (cl:if cast-fn
                                                             `(,cast-fn ,v)
                                                             (if (or (numberp v) (stringp v) (eq v t) (eq v nil))
                                                                 v
                                                                 `',v))))))
                        (let ((idx runtime-index))
                          (incf runtime-index)
                          `(def-function ,accessor-name ((obj ,name))
                                         (declare (crisp-system-generated))
                                         (return (%extract-struct-member obj ,idx))))))))
      ,@(let ((runtime-index 0)
              (pkg (symbol-package name)))
          (loop for member-spec in parsed-members
                  unless (and (consp member-spec) (eq (third member-spec) :c-t))
                collect
                  (let* ((member-name (first member-spec))
                         (raw-accessor-name (intern (format nil "~~~a~~" member-name) pkg))
                         (idx runtime-index))
                    (incf runtime-index)
                    `(def-function ,raw-accessor-name ((obj ,name))
                                   (declare (crisp-system-generated))
                                   (return (%extract-struct-member obj ,idx)))))))))

(defmacro def-derived-type (new-name original-type &key (subst nil subst-p))
  "Defines a new derived type from an existing type.

   Parameters:
   - new-name: Symbol for the new type
   - original-type: Type to derive from (must exist)
   - :subst: Substitution mode - :no, :equal, :descendant, :ancestor

   Automatically generates:
   - make-<new-name> constructor (for structural types)
   - as-<new-name> and as-<original> casting functions
   - is-<new-name>? type predicate
   - Property accessors (for struct types) - delegates to base type accessors

   Example:
     (def-derived-type meters float :subst :ancestor)"

  ;; Validate mandatory subst key
  (unless subst-p
    (error "def-derived-type: :subst parameter is mandatory. Please specify :subst (:no, :equal, :descendant, or :ancestor)."))

  ;; Validate at macro-expansion time
  (unless (member subst '(:no :equal :descendant :ancestor))
    (error "def-derived-type: :subst must be :no, :equal, :descendant, or :ancestor, got ~a" subst))

  ;; Note: We do NOT register at macro-expansion time explicitly anymore, because
  ;; doing so + the eval-when below causes double-registration which triggers
  ;; the "type already exists" error for valid code. The eval-when :compile-toplevel
  ;; handles registration during compilation.
  ;; (register-derived-type new-name original-type subst)

  (cl:let* ((pkg (symbol-package new-name))
            (make-name (intern (format nil "MAKE-~a" new-name) (symbol-package new-name)))
            (as-new-name (intern (format nil "AS-~a" new-name) (symbol-package new-name)))
            (as-orig-name (intern (format nil "AS-~a" original-type) (symbol-package new-name)))
            (is-new-name (intern (format nil "IS-~a?" new-name) (symbol-package new-name)))
            ;; Determine base type for struct lookup - try both original-type and computed base
            (base-type (compute-base-type original-type))
            ;; Package-agnostic struct lookup (records and structs both in *crisp-structs*)
            ;; Try: 1) base-type directly, 2) original-type directly,
            ;;      3) base-type in :crisp-language, 4) original-type in :crisp-language
            (struct-def (or (gethash base-type *crisp-structs*)
                            (gethash original-type *crisp-structs*)
                            (when (symbolp base-type)
                                  (gethash (intern (symbol-name base-type)
                                                   (find-package :crisp-language))
                                           *crisp-structs*))
                            (when (and (symbolp original-type)
                                       (not (eq original-type base-type)))
                                  (gethash (intern (symbol-name original-type)
                                                   (find-package :crisp-language))
                                           *crisp-structs*)))))

    `(progn
      ;; Register at load time too
      (eval-when (:compile-toplevel :load-toplevel :execute)
        (register-derived-type ',new-name ',original-type ',subst))

      ;; Generate make-XXXX constructor (only for structural types)
      ;; For scalars, skip this - users will use as-XXXX instead
      ,@(when struct-def
              (cl:let ((orig-make-name (intern (format nil "MAKE-~a" original-type)
                                               (symbol-package original-type))))
                `((defmacro ,make-name (&rest args)
                    "Constructor for derived type - delegates to base type constructor."
                    `(,',as-new-name (,',orig-make-name ,@args))))))

      ;; Generate property accessors for struct types
      ;; Each accessor accepts the derived type and extracts the member directly
      ,@(when struct-def
              (cl:let ((runtime-index 0)
                       (members (crisp-struct-definition-members struct-def))
                       (forms '()))
                (dolist (member-spec members)
                  (cl:let* ((member-name (first member-spec))
                            (is-ct (and (consp member-spec) (eq (third member-spec) :c-t)))
                            (value (when is-ct (fourth member-spec)))
                            (accessor-name (intern (format nil "~a~~" member-name) pkg))
                            (raw-accessor-name (intern (format nil "~~~a~~" member-name) pkg)))
                    (cl:cond
                      ;; Compile-time member with value -> constant accessor macro
                      ((and is-ct value)
                       (push `(defmacro ,accessor-name (obj)
                                (declare (ignore obj))
                                '',value)
                             forms))

                      ;; Compile-time member without value -> skip
                      (is-ct nil)

                      ;; Runtime member -> generate accessor function
                      (t
                       (cl:let ((idx runtime-index))
                         (push `(def-function ,accessor-name ((obj ,new-name))
                                              (return (%extract-struct-member obj ,idx)))
                               forms)
                         (push `(def-function ,raw-accessor-name ((obj ,new-name))
                                              (declare (crisp-system-generated))
                                              (return (%extract-struct-member obj ,idx)))
                               forms)
                         (incf runtime-index))))))
                (nreverse forms)))

      ;; Register as-<new-name> expression analyzer for casting
      ;; This allows (as-coordinate ...) to work like (as-int ...)
      (eval-when (:compile-toplevel :load-toplevel :execute)
        (setf (gethash ',as-new-name *expression-analyzers*)
          #'analyze-cast-expression)
        (log:debug "Registered expression analyzer for ~a" ',as-new-name))

      ;; Also register as-<original> for reverse casting
      (eval-when (:compile-toplevel :load-toplevel :execute)
        (setf (gethash ',as-orig-name *expression-analyzers*)
          #'analyze-cast-expression)
        (log:debug "Registered expression analyzer for ~a" ',as-orig-name))

      ;; Generate is-<new-name>? predicate
      (defun ,is-new-name (type-spec)
        ,(format nil "Returns T if TYPE-SPEC is exactly type ~a (does not accept substitutions)" new-name)
        (or (eq type-spec ',new-name)
            (and (consp type-spec) (eq (first type-spec) ',new-name)))))))

(defmacro def-setter (name args &body body)
  "Defines a setter function (which is just a def-function but semantically intended for use with set!).
   The return type is determined by the body."
  (let ((name-str (symbol-name name)))
    (when (or (string-equal name-str "~REF~")
              (and (> (length name-str) 2)
                   (cl:char= (cl:char name-str 0) #\~)
                   (cl:char= (cl:char name-str (1- (length name-str))) #\~)))
          (error 'crisp-illegal-overload-error :name name)))
  (let ((setter-name (intern (format nil "~a_SET!" (symbol-name name)) (symbol-package name))))
    `(def-function ,setter-name ,args
                   (declare (return-type nil))
                   ,@body)))

(defmacro crisp-language::setf (place value &rest pairs)
  "Custom setf implementation mapping (setf (f x) y) to (f_set! x y)."
  (if pairs
      `(progn
        (setf ,place ,value)
        (setf ,@pairs))
      (cond
       ((symbolp place)
         `(set! ,place ,value))
       ((consp place)
         (let ((op (car place))
               (args (cdr place)))
           (if (and (symbolp op) (eq (symbol-package op) (find-package :common-lisp)))
               `(common-lisp:setf ,place ,value)
               (let ((setter-name (intern (format nil "~a_SET!" (symbol-name op)) (symbol-package op))))
                 `(,setter-name ,@args ,value)))))
       (t (error "Invalid place for setf: ~a" place)))))

(defun %193-assert-message (args)
  "Endeavour 193.  The compile-time strings among an assert's ARGS, joined by spaces, or NIL."
  (let ((strings (remove-if-not #'stringp args)))
    (when strings (format nil "~{~a~^ ~}" strings))))

(defmacro r-t-assert (test &rest args)
  "Asserts that TEST is true at runtime; if not, the thread dies (see die).  Compiled ONLY under
   --runtime-checks (or --logging-output); otherwise it disappears, test and all.  Its compile-time
   string arguments become the die site's message; under --logging-output the whole message,
   runtime values included, is written to the log first."
  (if *runtime-checks-enabled*
      `(unless ,test
         ,@(when (and *logging-output-enabled* args) `((%193-log-message ,@args)))
         (die ,@(let ((m (%193-assert-message args))) (when m (list m)))))
      nil))

(defmacro c-t-assert (&whole form test &rest message-parts)
  "Compile-Time Assertion: (c-t-assert <test> <expr>...).  TEST is evaluated at compile time and must
   be true; if it is false compilation stops with the message parts, each evaluated at compile time
   and joined by spaces.  A TEST that cannot be evaluated at compile time is an error.
   Endeavour 238: evaluated by ct-eval (src/analysis/compile-time.lisp), never Lisp EVAL -- at top level
   through this expansion, in a body by the analyzer (analyze-c-t-form), which BUG 114 said never ran."
  (declare (ignore test message-parts))
  `(%c-t-form ',form))

(defmacro def-type-function (&whole form &rest parts)
  "Endeavour 240.  (def-type-function name (P ...) body...): a function run at compile time only, by
   ct-eval, returning a type.  A call with concrete arguments stands wherever a type does.  Registered
   when the walk evaluates this expansion (%240-define-ct-function checks the form); emits nothing."
  (declare (ignore parts))
  `(eval-when (:compile-toplevel :load-toplevel :execute)
     (%240-define-ct-function ',form)))

(defmacro def-constraint (&whole form &rest parts)
  "Endeavour 240.  (def-constraint name (P ...) body...): like def-type-function, but it returns true
   or false -- usable wherever a built-in predicate is (c-t-assert; type-is in 242)."
  (declare (ignore parts))
  `(eval-when (:compile-toplevel :load-toplevel :execute)
     (%240-define-ct-function ',form)))

(defmacro r-t-assert-0 (test &rest args)
  "r-t-assert evaluated by GLOBAL thread 0 only (when-thread-is 0).  For conditions every thread
   sees the same way -- lengths, dispatch geometry.  Compiled only under --runtime-checks."
  (if *runtime-checks-enabled*
      `(when-thread-is 0 (r-t-assert ,test ,@args))
      nil))

(defmacro r-t-output (&rest args)
  "Writes one message, made of ARGS (compile-time strings and scalar values), into the log.  Only
   under --logging-output; otherwise it disappears along with its arguments.  Engaged by EVERY
   thread -- choose who logs with a guard (when-thread-is, when-thread-in-group-is, ...)."
  (if *logging-output-enabled*
      `(%193-log-message ,@args)
      nil))

(defmacro r-t-output-0 (&rest args)
  "r-t-output from GLOBAL thread 0 only (when-thread-is 0): one message per launch."
  (if *logging-output-enabled*
      `(when-thread-is 0 (r-t-output ,@args))
      nil))

(defmacro is-logging? ()
  "True at compile time when compiling with --logging-output.  Use with if+ / when+."
  (if *logging-output-enabled* '(> 1 0) '(< 1 0)))

(defmacro is-runtime-checking? ()
  "True at compile time when compiling with --runtime-checks (and so also under --logging-output)."
  (if *runtime-checks-enabled* '(> 1 0) '(< 1 0)))

(defmacro marshall-cell (type-alias byte-size ptr offset)
  "Marshals raw kernel arguments into a Cell struct.
   Usage: (marshall-cell out-c byte-size ptr offset)"
  (%refuse-incomplete-marshall-target 'marshall-cell type-alias)   ; ADV-020
  (when (and (consp type-alias)
             (symbolp (first type-alias))
             (string-equal (symbol-name (first type-alias)) "CELL")
             (< (length type-alias) 4))
        (error "marshall-cell argument must be a complete type specification (e.g. (cell int :global :read-write)). Found: ~a" type-alias))

  (let* ((canonical (crisp.compiler::canonicalize-type-specifier type-alias))

         (base (first canonical))
         (params (rest canonical))
         (mangled-symbol (mangle-template-struct-name base params))
         (constructor-name (intern (format nil "MAKE-~a" mangled-symbol) (symbol-package base))))

    ;; Ensure the specific Cell struct is instantiated in the compiler environment
    ;; so that the constructor macro (make-cell_...) is defined.  Once per compilation (BUG 022).
    (%ensure-storage-struct-instantiated base params)

    (let* ((as (if (consp canonical) (nth 2 canonical) :global))
           ;; Instantiate STORAGE template for the specific address space
           (storage-base 'storage)
           (storage-params (list as))
           (storage-mangled (%ensure-storage-struct-instantiated storage-base storage-params))
           (storage-constructor (intern (format nil "MAKE-~a" storage-mangled) (symbol-package base)))

           (result `(,constructor-name
                      :parent (,storage-constructor :address (as (c-pointer :address-space ,as) ,ptr) :byte-size ,byte-size)
                      :offset ,offset)))
      (log:warn "MARSHALL-CELL EXPANSION: ~S. Macro? ~a" result (macro-function constructor-name))
      result)))


(defmacro %marshall-tensor (type-alias byte-size ptr &rest flat-args)
  "Internal workhorse: assembles a tensor struct from flat positional scalar args.
   Form: (%marshall-tensor type byte-size ptr off0..N-1 str0..N-1 ext0..N-1 length)
   flat-args must contain exactly 3N+1 values: N offsets, N strides, N extents, 1 length.
   Used by %explode-kernel-args, marshall-vector, marshall-matrix, and marshall-tensor."
  (let* ((canonical (canonicalize-type-specifier type-alias))
         (base (first canonical))
         (params (rest canonical)))
    (unless (and (symbolp base) (string-equal (symbol-name base) "TENSOR"))
      (error "%marshall-tensor: type must be a tensor type, got ~a" type-alias))
    (let* ((n (if (integerp (third canonical)) (third canonical)
                  (parse-integer (symbol-name (third canonical)))))
           (as (fourth canonical))
           (expected (+ (* 3 n) 1)))
      (unless (= (length flat-args) expected)
        (error "%marshall-tensor: expected ~a flat args (3*N+1 for N=~a) but got ~a" expected n (length flat-args)))
      (let* ((off-args (subseq flat-args 0 n))
             (str-args (subseq flat-args n (* 2 n)))
             (ext-args (subseq flat-args (* 2 n) (* 3 n)))
             (len-arg (nth (* 3 n) flat-args))
             (mangled (mangle-template-struct-name base params))
             (ctor (intern (format nil "MAKE-~a" mangled) (symbol-package base)))
             (storage-base (find-symbol "STORAGE" (symbol-package base)))
             (storage-params (list as))
             (stor-mangled (mangle-template-struct-name storage-base storage-params))
             (stor-ctor (intern (format nil "MAKE-~a" stor-mangled) (symbol-package base))))
        ;; Ensure templates are instantiated so constructors are available (once per compilation, BUG 022)
        (%ensure-storage-struct-instantiated base params)
        (%ensure-storage-struct-instantiated storage-base storage-params)
        (log:debug "%MARSHALL-TENSOR: type=~a mangled=~a ctor=~a N=~a" type-alias mangled ctor n)
        `(,ctor
           :parent (,stor-ctor
                     :address (as (c-pointer :address-space ,as) ,ptr)
                     :byte-size ,byte-size)
           :offset (%make-ct-array ulong ,@off-args)
           :strides (%make-ct-array ulong ,@str-args)
           :extents (%make-ct-array ulong ,@ext-args)
           :length ,len-arg)))))


(defmacro marshall-tensor (type-alias byte-size ptr &rest kwargs)
  "Assembles a tensor struct from keyword-grouped scalar args.

   Form:
     (marshall-tensor type byte-size ptr
       :offsets (o0 o1 ... oN-1)
       :strides (s0 s1 ... sN-1)
       :extents (e0 e1 ... eN-1)
       :length  len)

   type-alias must be a fully-specified tensor (or expanded vector/matrix) type.
   Each sublist must contain exactly N elements matching the tensor arity.
   All four keywords are required."
  (%refuse-incomplete-marshall-target 'marshall-tensor type-alias)   ; ADV-020
  (let* ((canonical (canonicalize-type-specifier type-alias))
         (base (first canonical)))
    (unless (and (symbolp base) (string-equal (symbol-name base) "TENSOR"))
      (error "marshall-tensor: type must be a tensor type, got ~a" type-alias))
    (let ((n (if (integerp (third canonical)) (third canonical)
                 (parse-integer (symbol-name (third canonical))))))
      ;; Parse keyword args
      (let ((offsets nil) (strides nil) (extents nil) (length-val nil)
                          (ptr-kwargs (copy-list kwargs)))
        (loop while ptr-kwargs do
                (let ((key (pop ptr-kwargs)))
                  (unless ptr-kwargs
                    (error "marshall-tensor: keyword ~a has no value" key))
                  (let ((val (pop ptr-kwargs)))
                    (cond
                     ((eq key :offsets) (setf offsets val))
                     ((eq key :strides) (setf strides val))
                     ((eq key :extents) (setf extents val))
                     ((eq key :length) (setf length-val val))
                     (t (error "marshall-tensor: unknown keyword ~a. Expected :offsets, :strides, :extents, :length" key))))))
        ;; Validate all keys present
        (unless offsets (error "marshall-tensor missing required keyword :offsets"))
        (unless strides (error "marshall-tensor missing required keyword :strides"))
        (unless extents (error "marshall-tensor missing required keyword :extents"))
        (unless length-val (error "marshall-tensor missing required keyword :length"))
        ;; Validate sublist lengths
        (unless (= (length offsets) n)
          (error "marshall-tensor :offsets list length ~a does not match tensor arity N=~a" (length offsets) n))
        (unless (= (length strides) n)
          (error "marshall-tensor :strides list length ~a does not match tensor arity N=~a" (length strides) n))
        (unless (= (length extents) n)
          (error "marshall-tensor :extents list length ~a does not match tensor arity N=~a" (length extents) n))
        ;; Delegate to the flat internal workhorse
        `(%marshall-tensor ,type-alias ,byte-size ,ptr
                           ,@offsets ,@strides ,@extents ,length-val)))))


(defmacro marshall-vector (type-alias byte-size ptr off_0 str_0 ext_0 length)
  "Assembles a vector (tensor N=1) from 6 flat scalar args.
   type-alias must be a fully-specified vector or tensor N=1 type.
   Delegates to %marshall-tensor after validating N=1."
  (let* ((canonical (canonicalize-type-specifier type-alias))
         (base (first canonical))
         (n (if (integerp (third canonical)) (third canonical)
                (parse-integer (symbol-name (third canonical))))))
    (unless (and (symbolp base) (string-equal (symbol-name base) "TENSOR"))
      (error "marshall-vector: type must be a vector/tensor type, got ~a" type-alias))
    (unless (= n 1)
      (error "marshall-vector requires a vector (N=1) type, got N=~a. Use marshall-matrix for N=2 or marshall-tensor for general N." n))
    `(%marshall-tensor ,type-alias ,byte-size ,ptr ,off_0 ,str_0 ,ext_0 ,length)))


(defmacro marshall-matrix (type-alias byte-size ptr off_0 off_1 str_0 str_1 ext_0 ext_1 length)
  "Assembles a matrix (tensor N=2) from 9 flat scalar args.
   type-alias must be a fully-specified matrix or tensor N=2 type.
   Delegates to %marshall-tensor after validating N=2."
  (let* ((canonical (canonicalize-type-specifier type-alias))
         (base (first canonical))
         (n (if (integerp (third canonical)) (third canonical)
                (parse-integer (symbol-name (third canonical))))))
    (unless (and (symbolp base) (string-equal (symbol-name base) "TENSOR"))
      (error "marshall-matrix: type must be a matrix/tensor type, got ~a" type-alias))
    (unless (= n 2)
      (error "marshall-matrix requires a matrix (N=2) type, got N=~a. Use marshall-vector for N=1 or marshall-tensor for general N." n))
    `(%marshall-tensor ,type-alias ,byte-size ,ptr ,off_0 ,off_1 ,str_0 ,str_1 ,ext_0 ,ext_1 ,length)))


(defmacro set-derived (ancestor-type descendant-type)
  "Links two existing struct types in a type hierarchy.
   The descendant can implicitly pass where the ancestor is expected.
   Generates as-<ancestor> and as-<descendant> casting functions.

   Syntax: (set-derived ancestor-type descendant-type)

   Requirements:
   - Both types must be structs (or derived from structs)
   - Ancestor size <= Descendant size
   - Shape compatible (flattened data members match in type and byte offset)
   - No cycles in the type DAG"

  (cl:let* ((pkg (cl:symbol-package ancestor-type))
            (as-ancestor-name (cl:intern (format nil "AS-~a" ancestor-type) pkg))
            (as-descendant-name (cl:intern (format nil "AS-~a" descendant-type) pkg)))
    `(progn
      (eval-when (:compile-toplevel :load-toplevel :execute)
        (register-set-derived ',ancestor-type ',descendant-type))

      ;; Register expression analyzers for casting (if not already present)
      (eval-when (:compile-toplevel :load-toplevel :execute)
        (cl:unless (gethash ',as-ancestor-name *expression-analyzers*)
          (setf (gethash ',as-ancestor-name *expression-analyzers*)
            #'analyze-cast-expression)
          (log:debug "set-derived: registered expression analyzer for ~a" ',as-ancestor-name))
        (cl:unless (gethash ',as-descendant-name *expression-analyzers*)
          (setf (gethash ',as-descendant-name *expression-analyzers*)
            #'analyze-cast-expression)
          (log:debug "set-derived: registered expression analyzer for ~a" ',as-descendant-name))))))

(defmacro brand (&rest args)
  "Catches invalid usage of BRAND outside of DEF-STRUCT or DEF-RECORD."
  (declare (ignore args))
  (error "BRAND can only be used within DEF-STRUCT or DEF-RECORD."))


(defmacro make-async-barrier (&key mode)
  "Creates an async global->local data-movement barrier.  :mode (:linear/:block) selects
   the DMA path; omitted => arch-automatic (NVIDIA sm_90+ :block, else :linear; Intel always
   :linear).  (:type was removed with def-topology — Endeavor 137.)  The analyzer
   (analyze-make-async-barrier-expression) handles the real semantics and validation — this
   stub just returns 0 for any CL-level macroexpansion that reaches it."
  (declare (ignore mode))
  0)

;; make-arrival-sync-handle is the keyword constructor generated by the def-struct of
;; arrival-sync-handle in initialize-compiler (src/compiler.lisp).  A positional hand-written
;; copy used to sit here; nothing could call it (make-arrival-sync passes :counter / :count) and
;; initialize-compiler redefined it on every start-up, with a warning (BUG 022).

(defmacro arrival-sync-handle-counter (obj)
  `(progn (declare (crisp-system-generated))
          (%extract-struct-member ,obj 0)))

(defmacro arrival-sync-handle-count (obj)
  `(progn (declare (crisp-system-generated))
          (%extract-struct-member ,obj 1)))

(defmacro make-arrival-sync (count)
  "Creates an arrival sync handle using a global atomic counter."
  `(make-arrival-sync-handle :counter (make-scratch-cell int :address-space :global) :count ,count))

(defmacro sync-arrive (handle)
  "Puts one unit into the sync bucket."
  `(atomic-add! (~ (arrival-sync-handle-counter ,handle)) 1))

(defmacro sync-wait (handle)
  "Blocks until count units have been put into the sync bucket.  The spin is the compiler-internal
   %while (endeavour 200); under --differentiate sync-wait is opaque to ANF and has its own VJP."
  `(progn
    (%while (< (crisp.compiler::%volatile-read (~ (arrival-sync-handle-counter ,handle))) (arrival-sync-handle-count ,handle))
            (mem-fence))
    (sync-workgroup)))

;; Endeavour 201: the decoupled look-back as two forms.  look-back-scan hides a %while (the wait on an
;; earlier tile, which ends only because ordered-workgroup-id's order guarantees that tile has started);
;; ANF keeps both unexpanded and each owns a VJP (src/autodiff.lisp).  Each expansion's LET owns its
;; scratch, so Pass 1 names it <binding>_FROM_<fn>_<n>, unique per occurrence -- and the hoists print that
;; binding name as a C++ identifier, so it must be one.

(defmacro ordered-workgroup-id ()
  "(ordered-workgroup-id) -> ulong in [0, NT), NT the launch's workgroup count.  An in-order ticket: the
   first workgroup to reach the call gets 0, so every workgroup with a smaller ticket has already
   STARTED -- what makes a decoupled look-back deadlock-free.  Thread 0 takes the ticket from a global
   counter and broadcasts it through a workgroup-local cell, so the form holds a barrier and is refused
   under divergent control.  The workgroup that takes the LAST ticket puts the counter back to 0 (every
   other workgroup has taken its ticket by then), so the next launch in the program starts at 0 again
   even though global scratch is zeroed only once."
  `(let ((ticket-counter (make-scratch-cell ulong :address-space :global))
         (ticket-broadcast  (make-scratch-cell ulong)))
     (when (= (get-local-linear-id) 0ul)
       (let ((%owg-tk (atomic-add! (~ ticket-counter) 1ul)))
         (set! (~ ticket-broadcast) %owg-tk)
         (when (= %owg-tk (- (* (get-num-groups 0) (get-num-groups 1) (get-num-groups 2)) 1ul))
           (atomic-store! (~ ticket-counter) 0ul))))
     (sync-workgroup)
     (~ ticket-broadcast)))

(defmacro look-back-scan (value tile)
  "(look-back-scan VALUE TILE) -> the EXCLUSIVE prefix of VALUE over the earlier tiles, per thread: thread i
   of tile t gets sum over u < t of thread i's VALUE in tile u.  VALUE is a 32-bit uint, int or float;
   TILE is the workgroup's (ordered-workgroup-id).  Every thread of the workgroup must call it -- a lane
   left unpublished stalls every later tile -- so it starts with a sync-workgroup, which makes the
   barrier checks refuse a divergent call site.

   Decoupled look-back over one status word per thread in the grid (:match-global-size, global, zeroed
   once): word = (tag << 32) | bits(value), tag = epoch*4+1 for a tile's own AGGREGATE, epoch*4+2 for its
   INCLUSIVE prefix.  Tile 0 publishes inclusive at once; tile t publishes its aggregate, walks back
   adding aggregates until it meets an inclusive word, then publishes its inclusive.  The wait for a
   predecessor's word is the %while -- it ends only because every predecessor has started (the ticket's
   order), which is why an author cannot write it and the compiler hides it here.

   Relaunch: the epoch cell starts at 0.  The LAST tile, after every one of its lanes has published its
   inclusive word (the second barrier), adds 1 -- by then every tile has read the epoch, since each
   inclusive word in the chain was published after its tile read it.  The next launch's words carry new
   tags, so the old words never match and nothing is re-zeroed.  One call per launch per occurrence:
   inside a loop a fast tile would overwrite a slot a slow tile is still reading."
  `(let ((%lbs-v   ,value)
         (%lbs-t   ,tile)
         (look-back-status  (make-scratch-vector ulong :match-global-size :address-space :global))
         (look-back-epoch  (make-scratch-cell uint :address-space :global))
         (%lbs-nt  (* (get-num-groups 0) (get-num-groups 1) (get-num-groups 2)))
         (%lbs-ls  (* (get-local-work-size 0) (get-local-work-size 1) (get-local-work-size 2)))
         (%lbs-lid (get-local-linear-id)))
     (sync-workgroup)
     (let ((%lbs-epoch (atomic-load (~ look-back-epoch)))
           (%lbs-tag-a (to-ulong (+ (* %lbs-epoch 4u) 1u)))
           (%lbs-tag-i (to-ulong (+ (* %lbs-epoch 4u) 2u)))
           (%lbs-slot  (+ (* %lbs-t %lbs-ls) %lbs-lid))
           (%lbs-excl  (%lbs-from-bits %lbs-v 0u)))
       (if (= %lbs-t 0ul)
           (atomic-store! (~ look-back-status %lbs-slot)
                          (logior (ash %lbs-tag-i 32) (to-ulong (%lbs-to-bits %lbs-v))))
           (let ((%lbs-pt   (- %lbs-t 1ul))
                 (%lbs-done 0u))
             (atomic-store! (~ look-back-status %lbs-slot)
                            (logior (ash %lbs-tag-a 32) (to-ulong (%lbs-to-bits %lbs-v))))
             (%while (= %lbs-done 0u)
               (let ((%lbs-w   (atomic-load (~ look-back-status (+ (* %lbs-pt %lbs-ls) %lbs-lid))))
                     (%lbs-tag (ash %lbs-w -32))
                     (%lbs-c   (%lbs-from-bits %lbs-v (to-uint (logand %lbs-w 4294967295ul)))))
                 (when (= %lbs-tag %lbs-tag-i)
                   (set! %lbs-excl (+ %lbs-excl %lbs-c))
                   (set! %lbs-done 1u))
                 (when (= %lbs-tag %lbs-tag-a)
                   (set! %lbs-excl (+ %lbs-excl %lbs-c))
                   (set! %lbs-pt (- %lbs-pt 1ul)))))
             (atomic-store! (~ look-back-status %lbs-slot)
                            (logior (ash %lbs-tag-i 32)
                                    (to-ulong (%lbs-to-bits (+ %lbs-excl %lbs-v)))))))
       (sync-workgroup)
       (when (and (= %lbs-t (- %lbs-nt 1ul)) (= %lbs-lid 0ul))
         (atomic-add! (~ look-back-epoch) 1u))
       %lbs-excl)))

(defmacro await (barrier)
  "Awaits an async barrier."
  (declare (ignore barrier))
  nil)

;;; ------------------------------------------------------------------------------------------
;;; Endeavor 138 (Chapter 2) — storage-handle RINGS for pipelining.
;;;
;;; A ring of RING-COUNT slots is ONE scratch tensor with the ring as a PREPENDED dimension:
;;;   (make-scratch-matrix-ring float (64 8) :ring-count 3)  ==  (make-scratch-tensor float 3 (3 64 8))
;;; Dim 0 IS the ring slot; `ring-get` slices it.  This buys the whole scratch path for free
;;; (allocation, implicit-arg registration, size-expr, metacrisp, hoist) and costs exactly ONE
;;; implicit arg regardless of ring depth — plus the slots are contiguous in SLM.
;;; ------------------------------------------------------------------------------------------

(defun %ring-count-from-keys (op key-args)
  "Extract + validate :ring-count from a make-scratch-*-ring key list.  Must be a positive
   compile-time integer (it becomes a scratch dimension, which cannot be a runtime value)."
  (let ((n (getf key-args :ring-count)))
    (unless (and (integerp n) (plusp n))
      (error "~a: :ring-count must be a positive compile-time integer, got ~S" op n))
    n))

(defmacro make-scratch-vector-ring (elem dim &rest key-args)
  "A ring of :ring-count vectors of length DIM — one rank-2 scratch tensor (ring-count DIM).
   Dim 0 is the ring slot; use (ring-get ring i) to get slot i as a vector."
  (let ((n (%ring-count-from-keys 'make-scratch-vector-ring key-args)))
    `(make-scratch-tensor ,elem 2 ,(list n dim))))

(defmacro make-scratch-matrix-ring (elem dims &rest key-args)
  "A ring of :ring-count matrices of shape DIMS — one rank-3 scratch tensor (ring-count . DIMS).
   Dim 0 is the ring slot; use (ring-get ring i) to get slot i as a matrix."
  (let ((n (%ring-count-from-keys 'make-scratch-matrix-ring key-args)))
    (unless (and (listp dims) (= (length dims) 2))
      (error "make-scratch-matrix-ring: expected 2 dimensions, got ~S" dims))
    `(make-scratch-tensor ,elem 3 ,(cons n dims))))

(defmacro make-scratch-tensor-ring (elem dims &rest key-args)
  "A ring of :ring-count tensors of shape DIMS — one rank-(1+N) scratch tensor (ring-count . DIMS).
   Dim 0 is the ring slot; use (ring-get ring i) to get slot i as a rank-N tensor."
  (let ((n (%ring-count-from-keys 'make-scratch-tensor-ring key-args)))
    (unless (and (listp dims) (plusp (length dims)))
      (error "make-scratch-tensor-ring: expected a non-empty dimension list, got ~S" dims))
    `(make-scratch-tensor ,elem ,(1+ (length dims)) ,(cons n dims))))

;; NOTE: load-tile-at / store-tile-at are the
;; PRIMITIVE element-coordinate forms — consumed DIRECTLY by their expression analyzers
;; (analyze-load-tile-at-expression / analyze-store-tile-at-expression in
;; src/analysis/control.lisp), which already reject :barrier + :transformF together.
;; They must NOT be macros: a wrapper macro forwarding (load-tile-at ...) -> (load-tile-at ...)
;; macroexpands to itself and hangs ANF.  The load-tile / store-tile sugar macros below scale
;; tile-IDs by the tile extents and expand to these primitives.

(defmacro load-tile (src tile grid-list &rest key-args)
  "Helper macro to automatically compute grid index offsets dynamically
   by scaling the incoming grid-coords by the extents of the tile."
  (let ((pixel-coords
         (loop for g in grid-list
               for i from 0
               collect `(* (to-ulong ,g) (~ (extents~ ,tile) ,i)))))
    `(load-tile-at ,src ,tile ,pixel-coords ,@key-args)))

(defmacro store-tile (tile dest grid-list &rest key-args)
  "Helper macro to automatically compute grid index offsets dynamically
   by scaling the incoming grid-coords by the extents of the tile."
  (let ((pixel-coords
         (loop for g in grid-list
               for i from 0
               collect `(* (to-ulong ,g) (~ (extents~ ,tile) ,i)))))
    `(store-tile-at ,tile ,dest ,pixel-coords ,@key-args)))


(defmacro position-tile-at (tile parent grid-list)
  "Sets the tile to view a sub-region of the parent tensor at the specified coordinates.
   Updates the tile's parent and offset metadata in place without transferring data."
  (let* ((ndim (length grid-list))
         (sets (loop for i from 0 below ndim
                     for coord in grid-list
                     collect `(set! (~ (offset~ ,tile) ,i)
                                    (+ (~ (offset~ ,parent) ,i)
                                       (* (as ulong ,coord) (~ (strides~ ,parent) ,i)))))))
    `(progn
       (set! (parent~ ,tile) (parent~ ,parent))
       ,@sets)))

(defmacro position-tile (tile parent grid-list)
  "Sets the tile to view a sub-region of the parent tensor at the specified grid coordinates.
   Updates the tile's parent and offset metadata in place without transferring data."
  (let* ((ndim (length grid-list))
         (sets (loop for i from 0 below ndim
                     for coord in grid-list
                     collect `(set! (~ (offset~ ,tile) ,i)
                                    (+ (~ (offset~ ,parent) ,i)
                                       (* (* (as ulong ,coord) (~ (extents~ ,tile) ,i))
                                          (~ (strides~ ,parent) ,i)))))))
    `(progn
       (set! (parent~ ,tile) (parent~ ,parent))
       ,@sets)))

(defun %collect-multi-value-anf-bindings (anf-body)
  "The genuine MULTI-VALUE LET bindings in ANF-BODY, as the very cons cells that
   flatten-anf-body will go on to push into flat-anf.

   Endeavor 145 P1.  A multi-value binding CANNOT be recognized by shape once the body
   is flattened: flatten-anf-body (src/anf-transform.lisp:369) pushes real LET bindings
   and bare statement forms into the same flat list, and they are structurally
   identical.  `(M N (outer-dimensions A B))` is a binding; `(load-tile-at A tile (0))`
   and `(set! acc (+ acc x))` are statements — yet all three are \"symbols then a cons\".
   Matching on shape misreads the statements as bindings and splices them into a LET,
   which is how the first cut of this broke 111/14 and 111/15.

   So identify bindings where the distinction still EXISTS — walking the pre-flatten
   ANF, where a binding is by construction an element of a LET's binding list — and let
   the caller match by EQ.  This mirrors flatten-anf-body's own walk exactly."
  (let ((found nil))
    (labels ((walk (expr)
               (cond
                ((and (consp expr) (eq (car expr) 'let))
                  (dolist (b (cadr expr))
                    (when (and (consp b) (>= (length b) 3))
                      (push b found)))
                  (dolist (f (cddr expr))
                    (unless (and (consp f) (eq (car f) 'declare))
                      (walk f))))
                ((and (consp expr) (eq (car expr) 'progn))
                  (dolist (f (cdr expr)) (walk f)))
                ((and (consp expr) (eq (car expr) 'declare)) nil)
                (t nil))))
      (dolist (form anf-body) (walk form)))
    found))

(defun %vjp-form-mentions-any-p (form syms)
  "T when FORM references any symbol in SYMS."
  (cond ((symbolp form) (and form (member form syms) t))
        ((consp form) (some (lambda (x) (%vjp-form-mentions-any-p x syms)) form))
        (t nil)))

(defun %collect-forward-primal-bindings (flat-anf anf-body)
  "The forward primal bindings replayed at the head of a backward kernel.

   Endeavor 145 P1.  This was an inline LOOP inside %generate-backward-kernel-ast that
   collected only TWO-element ANF forms `(sym expr)`.  A Crisp MULTI-VALUE binding
   flattens to a THREE-or-more element form — `(M N (outer-dimensions A B))` — so it
   was silently dropped and every var it bound was unbound in the backward body
   (\"Unknown variable M\").  Both shapes are valid Crisp LET bindings (Crisp's LET
   supports multiple-value binding directly), so both belong in the replay LET.

   The two-element rule is preserved VERBATIM from the original so existing kernels
   replay byte-identically; multi-value bindings are added by EQ against
   %collect-multi-value-anf-bindings (never by shape — see its docstring).

   Filtering FLAT-ANF rather than appending the multi-value bindings keeps them in
   SOURCE ORDER, so a later binding may still reference an earlier one."
  (log:debug "145: flat-anf handed to the backward walk:~%~{  ~s~%~}" flat-anf)
  (let* ((mv-bindings (%collect-multi-value-anf-bindings anf-body))
         (candidates (loop for form in flat-anf
                             when (or (and (consp form) (= (length form) 2) (symbolp (car form)))
                                      (member form mv-bindings :test #'eq))
                           collect form))
         ;; A binding whose VALUE is a cons with a NON-SYMBOL head is not a call — it is a bare
         ;; list that anf-normalize bound as if it were one.  Coordinate lists do exactly this:
         ;; (load-fragment-a A (0 0)) yields `(%ANF-T-1 (0 0))`, and replaying that makes the
         ;; backward try to analyze `(0 0)` as an expression.  Such a binding cannot be
         ;; replayed, and TRANSITIVELY neither can anything that references it.  Nothing in a
         ;; backward needs them: the VJPs that want those coordinates resolve them straight
         ;; out of flat-anf.
         (dropped (loop for b in candidates
                          for v = (car (last b))
                          when (and (consp v) (not (symbolp (car v))))
                        collect (car b)))
         (kept candidates))
    (loop for changed = nil
          do (setf kept
                   (loop for b in kept
                           if (or (member (car b) dropped)
                                  (%vjp-form-mentions-any-p (car (last b)) dropped))
                         do (progn (pushnew (car b) dropped) (setf changed t))
                         else collect b))
          while changed)
    kept))


;;;; ===========================================================================
;;;; Endeavour 175 — thread-selection sugar.
;;;; ===========================================================================
;;;; One defmacro each, serving BOTH packages: the symbols are exported from
;;;; :crisp.compiler and imported into :crisp-language in src/package.lisp, so there is one
;;;; symbol and one macro-function rather than two of each.

;;;; Endeavour 227 -- ONE spelling for the family's ids (tests/spec/227-when-thread-is/when-thread-is.md):
;;;;   an ATOM, or a ONE-element list, is ONE id -- the LINEAR id:    0   n   ((- n 1))
;;;;   a list of 2 or 3 is one id PER DIMENSION, x first:            (9 5)   (x y z)
;;;; An id is any expression (no longer literal-only, as 193 had it).  The ids are parsed by
;;;; %227-election-ids (below), which also owns the
;;;; refusals: a bare call (- n 1) read as three ids, the pre-227 flat (when-thread-is 3 2 ...), and
;;;; more than three ids.  There is no global offset (SPIR-V only; see docs/future-directions.md), so
;;;; there is no abs-when-thread-is.

(defun %227-fail (control &rest args)
  "Endeavour 227.  Signals an error whose message is CONTROL formatted with ARGS, printing the user's
   forms as they wrote them: in :crisp-language and lower case, so (- n 1) rather than
   (- CRISP-LANGUAGE::N 1)."
  (let ((*package* (or (find-package :crisp-language) *package*))
        (*print-case* :downcase))
    (error "~a" (apply #'format nil control args))))

(defun %227-names-a-call-p (x)
  "Endeavour 227.  True when X, the FIRST element of a list of ids, names something callable -- a Lisp
   function or macro, a special operator, a Crisp analyzed form or builtin, or a def-function -- rather
   than a value.  It is how (when-thread-is (- n 1) ...) is told from per-dimension ids (x 5): the
   former is a computed one-id that needs a list of its own, ((- n 1))."
  (and (symbolp x) x (not (keywordp x))
       (or (fboundp x)
           (special-operator-p x)
           (nth-value 1 (gethash x *expression-analyzers*))
           (nth-value 1 (gethash x *function-table*)))
       t))

(defun %227-election-ids (form-name ids body)
  "Endeavour 227.  Parses the id argument IDS of the election FORM-NAME (a string, for messages), whose
   body is BODY.  Returns (VALUES :ONE id) for one id -- an atom, or a one-element list ((- n 1)) --
   or (VALUES :PER-DIM ids) for a list of 2 or 3 per-dimension ids.  Refuses: no ids or more than three;
   a list headed by a function name (a bare computed id, which would read as several ids); and the
   pre-227 flat spelling (when-thread-is 3 2 ...), spotted as a body that starts with an integer."
  (cond
    ((null ids)
     (%227-fail "~a takes 1 to 3 ids: an id (or a computed id in a list of its own, ((- n 1))) for one id, or a list of 2 or 3 for one id per dimension, (x y) or (x y z).  Got ()."
                form-name))
    ((atom ids)
     (when (and (consp body) (integerp (first body)))
       (let ((all (cons ids (loop for b in body while (integerp b) collect b))))
         (%227-fail "~a takes several ids as one list: write (~a (~{~s~^ ~}) ...), not (~a ~{~s~^ ~} ...).  One id per dimension goes in a list; a single id (the linear id) is written bare."
                    form-name form-name all form-name all)))
     (log:debug "227: ~a one id ~s" form-name ids)
     (values :one ids))
    ((%227-names-a-call-p (first ids))
     (%227-fail "~a: ~s would read as ~d per-dimension ids, because a list of ids gives one id per dimension, and ~s names a function.  A computed id goes in a list of its own: (~a (~s) ...)."
                form-name ids (length ids) (first ids) form-name ids))
    ((= (length ids) 1)
     (log:debug "227: ~a one id ~s (listed)" form-name (first ids))
     (values :one (first ids)))
    ((<= 2 (length ids) 3)
     (log:debug "227: ~a per-dimension ids ~s" form-name ids)
     (values :per-dim ids))
    (t
     (%227-fail "~a takes 1 to 3 ids (a launch has at most three dimensions), got ~d: ~s."
                form-name (length ids) ids))))

(defun %227-warp-lane-id (lane)
  "Endeavour 227.  The lane expression of (when-thread-in-warp-is LANE ...): an atom, or the one element
   of a one-element list (a computed lane in a list of its own, ((- n 1))).  Lanes are numbered in one
   dimension, so a longer list is refused."
  (cond ((atom lane) lane)
        ((= (length lane) 1) (first lane))
        (t (%227-fail "when-thread-in-warp-is: a warp lane is a single id, got ~s.  Lanes are numbered in one dimension, so there are no per-dimension ids; a computed lane goes in a list of its own, ((- n 1))."
                      lane))))

(defun %227-local-coordinates-test (ids)
  "Endeavour 227.  The condition for (when-thread-in-group-is (x y [z]) ...): the LINEAR local id equals
   the coordinates' linear index x + lsx*(y + lsy*z), with x and y range-checked so an out-of-range
   coordinate cannot alias another thread.  Never a comparison against (get-local-id d): BUG 079."
  (destructuring-bind (x y &optional z) ids
    `(and (< (to-ulong ,x) (get-local-work-size 0))
          (< (to-ulong ,y) (get-local-work-size 1))
          (= (get-local-linear-id)
             (+ (to-ulong ,x)
                (* (get-local-work-size 0)
                   ,(if z
                        `(+ (to-ulong ,y) (* (get-local-work-size 1) (to-ulong ,z)))
                        `(to-ulong ,y))))))))

(defun %227-linear-group-id-form ()
  "Endeavour 227.  The linear workgroup id, wg0 + ng0*(wg1 + ng1*wg2), as a ulong form.  Shared by
   when-group-is (one id) and when-is-last-workgroup ((wg) binding)."
  '(+ (get-workgroup-id 0)
      (* (get-num-groups 0)
         (+ (get-workgroup-id 1)
            (* (get-num-groups 1) (get-workgroup-id 2))))))

(defun %227-check-last-workgroup-bindings (bindings)
  "Endeavour 227.  Refuses a when-is-last-workgroup BINDINGS that is not () or a list of 1 to 3 names."
  (unless (listp bindings)
    (%227-fail "when-is-last-workgroup names its bindings in a list: write (when-is-last-workgroup (~s) ...) to bind the elected workgroup's linear id, or () to bind nothing."
               bindings))
  (unless (and (<= (length bindings) 3)
               (every (lambda (b) (and (symbolp b) b (not (keywordp b)))) bindings))
    (%227-fail "when-is-last-workgroup takes () or a list of 1 to 3 names -- (wg) for the elected workgroup's linear id, (gx gy) or (gx gy gz) for its per-dimension ids -- got ~s."
               bindings))
  t)

(defun %227-last-workgroup-body (bindings body)
  "Endeavour 227.  BODY of when-is-last-workgroup with BINDINGS bound to the elected group's ids: none,
   (wg) its linear id, or (gx gy [gz]) its (get-workgroup-id d)."
  (cond ((null bindings) `(progn ,@body))
        ((= (length bindings) 1)
         `(let ((,(first bindings) ,(%227-linear-group-id-form))) ,@body))
        (t
         `(let ,(loop for b in bindings for d from 0 collect `(,b (get-workgroup-id ,d)))
            ,@body))))

(defmacro when-thread-in-warp-is (lane &body body)
  "Runs BODY only in lane LANE of EVERY warp -- a per-WARP election.  LANE is one id (lanes are
   numbered in one dimension): an atom, or a computed lane in a list of its own, ((- n 1)).
   A warp collective in BODY is refused: only one lane arrives.  See 175 spec 06, errors/04."
  (let ((lane (%227-warp-lane-id lane)))
    `(when (= (to-int (warp-lane)) ,lane)
       ,@body)))

(defmacro when-thread-in-group-is (ids &body body)
  "Runs BODY only in the given thread of EVERY workgroup -- a per-WORKGROUP election.
   (when-thread-in-group-is id ...) compares the LINEAR local id (get-local-linear-id);
   (when-thread-in-group-is (x y) ...) and (x y z) name the thread's local coordinates.
   sync-workgroup in BODY is refused: only one thread arrives.  See 175 spec 07, errors/03."
  ;; get-local-LINEAR-id, NOT (get-local-id d), in BOTH forms.  A comparison against
  ;; (get-local-id 0) is unreliable on the SPIR-V path: the LLVM IR is structurally identical to the
  ;; linear-id form -- same global, same extractelement 0, same icmp -- yet at run time the branch is
  ;; never taken, and whether it misbehaves depends on what else in the kernel reads the builtin.
  ;; Measured on BMG; see plan/bugs.md BUG 079.  So the per-dimension form compares the linear id
  ;; with the coordinates' linear index, x + lsx*(y + lsy*z), and range-checks x and y so an
  ;; out-of-range coordinate cannot alias another thread (x = lsx would otherwise be (0, y+1)).
  (multiple-value-bind (kind id) (%227-election-ids "when-thread-in-group-is" ids body)
    (if (eq kind :one)
        `(when (= (to-int (get-local-linear-id)) ,id)
           ,@body)
        `(when ,(%227-local-coordinates-test id)
           ,@body))))

(defmacro when-group-is (ids &body body)
  "Runs BODY in EVERY thread of the given workgroup -- a per-LAUNCH election of a whole workgroup.
   (when-group-is id ...) compares the LINEAR group id, wg0 + ng0*(wg1 + ng1*wg2);
   (when-group-is (x y) ...) and (x y z) name the group's coordinates (get-workgroup-id d).
   Every thread of the elected group enters, so a sync-workgroup in BODY is legal -- as long as the
   ids are workgroup-uniform (literals, or values the compiler can prove uniform).  227 specs 03, 04, 09."
  (multiple-value-bind (kind id) (%227-election-ids "when-group-is" ids body)
    (if (eq kind :one)
        `(when (= ,(%227-linear-group-id-form) (to-ulong ,id))
           ,@body)
        `(when (and ,@(loop for e in id
                            for d from 0
                            collect `(= (get-workgroup-id ,d) (to-ulong ,e))))
           ,@body))))

;; Endeavour 193, respelled in 227: the per-LAUNCH election (ideal_001 "when-thread-is").
(defmacro when-thread-is (ids &body body)
  "Runs BODY only in the given thread of the whole launch -- a per-LAUNCH election.
   (when-thread-is id ...) compares the LINEAR global id (get-global-linear-id: workgroup-major,
   flat_wg * lws_total + flat_lid, so it equals the row-major index only in 1-D);
   (when-thread-is (x y) ...) and (x y z) compare each dimension's (get-global-id d).
   Ids are any expressions; a computed one-id goes in a list of its own, ((- n 1)).
   sync-workgroup in BODY is refused (divergent).  See 193 specs 50-52, 227 specs 05-07."
  (multiple-value-bind (kind id) (%227-election-ids "when-thread-is" ids body)
    (if (eq kind :one)
        `(when (= (get-global-linear-id) (to-ulong ,id))
           ,@body)
        `(when (and ,@(loop for e in id
                            for d from 0
                            collect `(= (get-global-id ,d) (to-ulong ,e))))
           ,@body))))

(defmacro when-is-last-workgroup (bindings &body body)
  "Runs BODY in every thread of the ONE workgroup that reaches this point LAST; every other workgroup
   falls through and retires (ideal_001 \"when-is-last-workgroup\").  BINDINGS names the elected
   group's ids: () for none, (wg) for its linear id, (gx gy) / (gx gy gz) per dimension.
   Every thread's earlier writes are visible to the elected group (each thread fences, the group
   barriers, thread 0 draws a ticket, the elected group fences again), so BODY can read what every
   workgroup wrote.  A collective in BODY is legal: the whole elected group enters.  It is itself a
   collective (it holds barriers), so it cannot sit under a thread-divergent condition.
   The ticket is grid-reduce!'s last-man election (%last-workgroup-ticket-form); each call site
   holds its own counter, which the elected group puts back to 0 for the next launch.  227 specs 20-23."
  (%227-check-last-workgroup-bindings bindings)
  (let ((ctr 'last-workgroup-counter)
        (flag 'last-workgroup-flag))
    `(let ((,ctr (make-scratch-cell uint :address-space :global))
           (,flag (make-scratch-cell uint)))
       ;; RELEASE: every thread fences its own earlier writes, then the barrier, then thread 0's
       ;; ticket.  (grid-reduce!'s partial is written by thread 0 itself, so only it fences there.)
       (mem-fence)
       (sync-workgroup)
       (when-thread-in-group-is 0
         ;; ...and thread 0 fences again before its ticket, so the release does not lean on the
         ;; barrier being cumulative across scopes (cf. F-209-4: an elected lane's release needs a fence).
         (mem-fence)
         ,(%last-workgroup-ticket-form ctr flag '(to-uint (get-total-groups))))
       ;; Publish the verdict to the rest of the workgroup.
       (sync-workgroup)
       ;; Uniform by construction -- every thread reads the same cell after a barrier -- so when+.
       ;; THE LOSERS FALL STRAIGHT THROUGH HERE AND RETIRE.
       (when+ (= (~ ,flag) 1u)
         ;; ACQUIRE: every thread of the elected group fences before reading what others published.
         (mem-fence)
         ;; Put the ticket counter back for the next launch.  Safe here: every workgroup has drawn
         ;; its ticket -- that is how this one knows it is last.
         (when-thread-in-group-is 0
           (set! (~ ,ctr) 0u))
         ,(%227-last-workgroup-body bindings body))
       (compiler-no-op))))

;;;; ----------------------------------------------------------------------
;;;; Endeavours 203 / 205 -- set-accum, def-qint, def-qint-product
;;;; See tests/spec/203-accum-types/accum-types.md, tests/spec/205-quantized-integers/quantized-integers-205.md.
;;;; ----------------------------------------------------------------------

(defmacro crisp-language::set-accum (operands accum)
  "Declares ACCUM the accumulator type of OPERANDS, a type or a list of two types.
   Syntax: (set-accum q-a q-a-accum) or (set-accum (q-act q-wt) q-dot).
   Requirements:
   - All types are numeric.
   - ACCUM holds a full product: at least the sum of the operand widths.
   - ACCUM is signed if either operand is."
  `(eval-when (:compile-toplevel :load-toplevel :execute)
     (register-accum-type ',operands ',accum)))

(defmacro crisp-language::def-qint (name &key base accum)
  "Defines the quantized integer type NAME and its accumulator NAME-ACCUM, with (to-NAME ..).
   real = scale * q, and the scale is a runtime value the author passes where it is needed.
   Syntax: (def-qint q-a :base char :accum int)
   Requirements:
   - :base and :accum are integer types.
   - :accum holds a full product of two base values.
   Two def-qints never mix, even with identical parameters: the scale belongs to the data."
  (let ((accum-name (intern (format nil "~a-ACCUM" (symbol-name name)) (symbol-package name))))
    `(progn
       (def-derived-type ,name ,base :subst :no)
       (def-derived-type ,accum-name ,accum :subst :no)
       (crisp-language::set-accum ,name ,accum-name)
       (eval-when (:compile-toplevel :load-toplevel :execute)
         (register-qint ',name ',accum-name)))))

(defmacro crisp-language::def-qint-product (name operands &key accum)
  "Declares NAME the accumulator of the product of two def-qint types, which is what lets them be
   multiplied.  Argument order matters.
   Syntax: (def-qint-product q-dot (q-act q-wt) :accum int)"
  `(progn
     (def-derived-type ,name ,accum :subst :no)
     (crisp-language::set-accum ,operands ,name)
     (eval-when (:compile-toplevel :load-toplevel :execute)
       (register-qint-product ',name ',operands))))

;;;; ----------------------------------------------------------------------
;;;; Endeavour 206 -- microfloat blocks: def-microfloat-block and fake-quant
;;;; See tests/spec/206-microfloat-blocks/microfloat-blocks.md.
;;;; ----------------------------------------------------------------------

(defun register-microfloat-block (name base scale accum &optional shape)
  "Endeavour 206.  Records NAME as a microfloat block, which is what (to-float w i), (~ w i), (accum T),
   (base T) and (scale T) dispatch on.
   Endeavour 208: SHAPE, the block size in elements, is recorded as :shape (the block-scaled
   tcgen05 kinds dispatch on it)."
  (setf (gethash (symbol-name name) *microfloat-blocks*) (append (list :base base :scale scale :accum accum) (and shape (list :shape shape)))))

(defun microfloat-block-p (type)
  "Endeavour 206.  The block's plist when TYPE names a microfloat block, else NIL."
  (and (symbolp type) type (gethash (symbol-name type) *microfloat-blocks*)))

(defparameter *microfloat-formats*
  '(("FP4"      :bits 4 :max "6.0")
    ("FP8-E4M3" :bits 8 :max "448.0")
    ("FP8-E5M2" :bits 8 :max "57344.0")
    ("FP8-E8M0" :bits 8 :max nil))
  "Endeavour 206.  The microfloat formats.  :max is the largest finite value, and NIL means the format
   cannot hold block elements (E8M0 has no zero and no sign, so it is a scale only).")

(defun %mf-format-type-p (type)
  "Endeavour 206.  T when TYPE is a microfloat format, such as fp4."
  (and (symbolp type) type
       (assoc (symbol-name type) *microfloat-formats* :test #'string=)
       t))

(defun %mf-decode-body (fmt)
  "Endeavour 206.  Crisp source decoding the code U (an int) in format FMT to a float.  Exact: every
   step is an integer shift or a multiply by a power of two."
  (cond
    ((string= fmt "FP4")
     "(let ((m (logand u 1))
            (e (logand (ash u -1) 3))
            (mag (if (= e 0) (* 0.5 (to-float m)) (* 0.5 (to-float (ash (+ 2 m) (- e 1)))))))
        (if (!= 0 (logand u 8)) (- mag) mag))")
    ((string= fmt "FP8-E4M3")
     "(let ((m (logand u 7))
            (e (logand (ash u -3) 15))
            (mag (cond ((= e 0) (* 0.001953125 (to-float m)))
                       ((and (= e 15) (= m 7)) (* 0.0 (type-infinity float)))
                       (else (* 0.0009765625 (to-float (ash (+ 8 m) e)))))))
        (if (!= 0 (logand u 128)) (- mag) mag))")
    ((string= fmt "FP8-E5M2")
     "(let ((m (logand u 3))
            (e (logand (ash u -2) 31))
            (mag (cond ((= e 0) (* 0.0000152587890625 (to-float m)))
                       ((and (= e 31) (= m 0)) (type-infinity float))
                       ((= e 31) (* 0.0 (type-infinity float)))
                       (else (* 0.00000762939453125
                                (* (to-float (+ 4 m)) (to-float (ash 1 e))))))))
        (if (!= 0 (logand u 128)) (- mag) mag))")
    (t ;; FP8-E8M0: 2^(u - 127), and 255 is NaN
     "(let ((k (- u 127))
            (n (abs k))
            (r 1.0))
        (when (!= 0 (logand n 1)) (set! r (* r 2.0)))
        (when (!= 0 (logand n 2)) (set! r (* r 4.0)))
        (when (!= 0 (logand n 4)) (set! r (* r 16.0)))
        (when (!= 0 (logand n 8)) (set! r (* r 256.0)))
        (when (!= 0 (logand n 16)) (set! r (* r 65536.0)))
        (when (!= 0 (logand n 32)) (set! r (* r 4294967296.0)))
        (when (!= 0 (logand n 64)) (set! r (* r 18446744073709551616.0)))
        (cond ((= u 255) (* 0.0 (type-infinity float)))
              ((< k 0) (/ 1.0 r))
              (else r)))")))

(defun %mf-fp8-encode-body (op first-threshold steps mantissa-bits shift-up denorm-scale
                            sign-bit top-code max-text extra-clause nan-code)
  "Endeavour 206.  Crisp source encoding the float X in an E?M? format, by OP (round or ceil).  It finds
   the exponent E, scales the magnitude by an exact power of two, and adds the rounded mantissa to E's
   code, so a mantissa that rounds up carries into the exponent by itself.  NaN is tested with (= a a)
   because (!= a a) is false in Crisp (BUG 153)."
  (let ((implicit (ash 1 mantissa-bits)))
    (format nil
     "(let ((a (abs x))
            (e 0)
            (th ~a))
        (dotimes (k ~a)
          (when (>= a th) (set! e (+ (to-int k) 1)))
          (set! th (* th 2.0)))
        (let ((p (if (<= e ~a)
                     (to-float (ash 1 (- ~a e)))
                     (/ 1.0 (to-float (ash 1 (- e ~a))))))
              (q (if (= a a)
                     (cond ~a
                           ((>= a ~a) ~a)
                           ((= e 0) (~a (* a ~a)))
                           (else (+ (* e ~a) (- (~a (* a p)) ~a))))
                     ~a)))
          (if (< x 0.0) (logior q ~a) q)))"
     first-threshold steps shift-up shift-up shift-up extra-clause max-text top-code
     op denorm-scale implicit op implicit nan-code sign-bit)))

(defun %mf-encode-body (fmt op decode-name)
  "Endeavour 206.  Crisp source encoding the float X in format FMT.  OP is round for a code, and ceil
   for a scale, which must not fall below the block's largest element.  Saturates, and NaN encodes as
   the format's NaN, or as zero where there is none."
  (cond
    ((string= fmt "FP4")
     "(let ((a (abs x))
            (c (if (= a a)
                   (cond ((<= a 0.25) 0)
                         ((< a 0.75) 1)
                         ((<= a 1.25) 2)
                         ((< a 1.75) 3)
                         ((<= a 2.5) 4)
                         ((< a 3.5) 5)
                         ((<= a 5.0) 6)
                         (else 7))
                   0)))
        (if (< x 0.0) (logior c 8) c))")
    ((string= fmt "FP8-E4M3")
     (%mf-fp8-encode-body op "0.015625" 15 3 10 "512.0" 128 126 "448.0" "" 127))
    ((string= fmt "FP8-E5M2")
     (%mf-fp8-encode-body op "0.00006103515625" 30 2 17 "65536.0" 128 123 "57344.0"
                          "((= a (type-infinity float)) 124)" 127))
    (t ;; FP8-E8M0 always rounds up: the smallest code whose value is at least X, by binary search
     (format nil
      "(let ((c 0))
         (dotimes (k 8)
           (let ((bit (ash 128 (- 0 (to-int k))))
                 (probe (+ c (- bit 1))))
             (when (and (<= probe 254) (< (~a (to-uchar probe)) x))
               (set! c (+ c bit)))))
         (min c 254))"
      decode-name))))

(defun %mf-fake-quant-form (nm n x y)
  "Endeavour 206.  The expansion of (fake-quant-NAME x y): each element through the block's format,
   and straight through going backward.  A macro, not a grid function, because the autodiff pass cannot
   differentiate a stride inside a grid function (BUG 154)."
  (let ((*package* (find-package :crisp-language)))
    (read-from-string
     (format nil "(loop-vector-stride ~s (%mf-i)
                    (let ((%mf-first (* (/ %mf-i ~dul) ~dul))
                          (%mf-sv (%mf-block-scale ~(~a~) ~s %mf-first)))
                      (set! (~~ ~s %mf-i) (%mf-ste ~(~a~) (~~ ~s %mf-i) %mf-sv))))"
             y n n nm x y nm x))))

(defun %expand-fake-quant-forms (form)
  "Endeavour 206.  FORM with every (fake-quant-NAME x y) expanded.  The expansion holds a stride, and
   a stride has to be seen by %expand-stride-macros-in-form, as with reduce-vec."
  (cond ((atom form) form)
        ((and (symbolp (car form)) (car form)
              (alexandria:starts-with-subseq "FAKE-QUANT-" (symbol-name (car form)))
              (macro-function (car form)))
         (%expand-fake-quant-forms (macroexpand-1 form)))
        (t (cons (%expand-fake-quant-forms (car form)) (%expand-fake-quant-forms (cdr form))))))

(defmacro crisp-language::def-microfloat-block (name &key base scale accum shape)
  "Defines the block-scaled type NAME: a record over two handles, packed codes and one scale per block.
   real = scale * decode(code).
   Syntax: (def-microfloat-block mf-w :base fp4 :scale fp8-e4m3 :accum float :shape (16))
   Defines the handle types NAME-CODES, NAME-SCALES and NAME-FLOATS, make-NAME, quantize-to-NAME,
   dequantize-from-NAME and fake-quant-NAME.  (to-float w i) and (~ w i) work on a NAME, and (accum T),
   (base T) and (scale T) name its types.
   Requirements:
   - :base is fp4, fp8-e4m3 or fp8-e5m2.  :scale is any microfloat format.  :accum is float.
   - :shape is one positive size in elements, and even for fp4, whose codes share bytes.
   Every handle holds whole blocks.  fp4 packs the even element in the low nibble.  A scale rounds up,
   so the block's largest element always fits.  Each generated function is ordinary Crisp."
  (let* ((nm (symbol-name name))
         (bname (symbol-name base))
         (sname (symbol-name scale))
         (bfmt (assoc bname *microfloat-formats* :test #'string=))
         (sfmt (assoc sname *microfloat-formats* :test #'string=))
         (n (and (consp shape) (first shape)))
         (fail (lambda (fmt &rest args)
                 (error 'crisp-compiler-error
                        :message (format nil "def-microfloat-block ~(~a~): ~?" nm fmt args)))))
    (unless (and bfmt (getf (cdr bfmt) :max))
      (funcall fail ":base must be fp4, fp8-e4m3 or fp8-e5m2, got ~(~a~)." bname))
    (unless sfmt
      (funcall fail ":scale must be a microfloat format, got ~(~a~)." sname))
    (unless (string= (symbol-name accum) "FLOAT")
      (funcall fail ":accum must be float for now, got ~(~a~)." (symbol-name accum)))
    (unless (and (consp shape) (null (cdr shape)) (integerp n) (plusp n))
      (funcall fail ":shape must be one positive block size in elements, as in (16), got ~s." shape))
    (when (and (= (getf (cdr bfmt) :bits) 4) (oddp n))
      (funcall fail "an fp4 block must have an even size, because two codes share a byte; got ~a." n))
    (register-microfloat-block name base scale accum n)
    (setf (macro-function (intern (format nil "FAKE-QUANT-~a" nm) :crisp-language))
          (lambda (form env)
            (declare (ignore env))
            (%mf-fake-quant-form nm n (second form) (third form))))
    (let* ((packed (= (getf (cdr bfmt) :bits) 4))
           (top (getf (cdr bfmt) :max))
           (src
             (with-output-to-string (o)
               (flet ((emit (fmt &rest args) (apply #'format o fmt args) (terpri o)))
                 (emit "(cl:progn")
                 (dolist (f (list bname sname))
                   (emit "(def-derived-type ~(~a~) uchar :subst :no)" f))
                 (emit "(def-type ~(~a~)-codes (vector uchar :address-space :global :align :compact))" nm)
                 (emit "(def-type ~(~a~)-scales (vector ~(~a~) :address-space :global :align :compact))" nm sname)
                 (emit "(def-type ~(~a~)-floats (vector float :address-space :global :align :compact))" nm)
                 (emit "(def-record ~(~a~) (codes ~:*~(~a~)-codes) (scales ~:*~(~a~)-scales))" nm)
                 (emit "(def-function ~(~a~)-decode-code (c) (declare #'(uchar => float)) (let ((u (to-int c))) ~a))"
                       nm (%mf-decode-body bname))
                 (emit "(def-function ~(~a~)-decode-scale (c) (declare #'(uchar => float)) (let ((u (to-int c))) ~a))"
                       nm (%mf-decode-body sname))
                 (emit "(def-function ~(~a~)-encode-code (x) (declare #'(float => uchar)) (to-uchar ~a))"
                       nm (%mf-encode-body bname "round" nil))
                 (emit "(def-function ~(~a~)-encode-scale (x) (declare #'(float => uchar)) (to-uchar ~a))"
                       nm (%mf-encode-body sname "ceil" (format nil "~(~a~)-decode-scale" nm)))
                 ;; raw code and decoded element
                 (emit "(def-function ~(~a~)-code (w i) (declare #'(~(~a~) ulong => uchar))" nm nm)
                 (if packed
                     (emit "(let ((byte (to-int (~~ (codes~~ w) (/ i 2ul))))) (to-uchar (logand 15 (if (= 0ul (logand i 1ul)) byte (ash byte -4))))))")
                     (emit "(~~ (codes~~ w) i))"))
                 (emit "(def-function ~(~a~)-at (w i) (declare #'(~(~a~) ulong => float))" nm nm)
                 (emit "(* (~(~a~)-decode-code (~(~a~)-code w i)) (~(~a~)-decode-scale (to uchar (~~ (scales~~ w) (/ i ~dul))))))"
                       nm nm nm n)
                 ;; a scale below the float range can flush to zero, and an all-zero block has one
                 (emit "(def-function ~(~a~)-unscale (x sv) (declare #'(float float => float)) (if (> sv 0.0) (/ x sv) 0.0))" nm)
                 ;; a block's scale, as a code, from its largest element
                 (emit "(def-function ~(~a~)-block-scale (x first) (declare #'(~(~a~)-floats ulong => uchar))" nm nm)
                 (emit "(let ((top 0.0))")
                 (emit "(dotimes (k ~d) (set! top (max top (abs (~~ x (+ first (to-ulong k)))))))" n)
                 (emit "(~(~a~)-encode-scale (/ top ~a))))" nm top)
                 ;; one block
                 (emit "(def-function ~(~a~)-quantize-block (x b &out w) (declare #'(~(~a~)-floats ulong &out ~(~a~) => nil))" nm nm nm)
                 (emit "(let ((first (* b ~dul)) (sc (~(~a~)-block-scale x first)) (sv (~(~a~)-decode-scale sc)))" n nm nm)
                 (emit "(set! (~~ (scales~~ w) b) (to ~(~a~) sc))" sname)
                 (if packed
                     (progn
                       (emit "(dotimes (k ~d)" (/ n 2))
                       (emit "(let ((i (+ first (* 2ul (to-ulong k))))")
                       (emit "(lo (to-int (~(~a~)-encode-code (~:*~(~a~)-unscale (~~ x i) sv))))" nm)
                       (emit "(hi (to-int (~(~a~)-encode-code (~:*~(~a~)-unscale (~~ x (+ i 1ul)) sv)))))" nm)
                       (emit "(set! (~~ (codes~~ w) (/ i 2ul)) (to-uchar (logior lo (ash hi 4))))))))"))
                     (progn
                       (emit "(dotimes (k ~d)" n)
                       (emit "(let ((i (+ first (to-ulong k))))")
                       (emit "(set! (~~ (codes~~ w) i) (~(~a~)-encode-code (~:*~(~a~)-unscale (~~ x i) sv)))))))" nm)))
                 ;; whole handles
                 (emit "(def-grid-function quantize-to-~(~a~) (x &out w) (declare #'(~(~a~)-floats &out ~(~a~) => nil))" nm nm nm)
                 (emit "(let ((s (scales~~ w))) (loop-vector-stride s (b) (~(~a~)-quantize-block x b w))))" nm)
                 (emit "(def-grid-function dequantize-from-~(~a~) (w &out x) (declare #'(~(~a~) &out ~(~a~)-floats => nil))" nm nm nm)
                 (emit "(loop-vector-stride x (i) (set! (~~ x i) (~(~a~)-at w i))))" nm)
                 ;; training: forward through the format, backward straight through
                 (emit "(def-function ~(~a~)-fake-element (x sv) (declare #'(float float => float))" nm)
                 (emit "(* sv (~(~a~)-decode-code (~(~a~)-encode-code (~(~a~)-unscale x sv)))))" nm nm nm)
                 (emit ")")))))
      (log:debug "def-microfloat-block ~a expands to:~%~a" nm src)
      (let ((*package* (find-package :crisp-language)))
        (read-from-string src)))))


;;;; ===========================================================================================
;;;; Endeavour 222 -- make-scratch-soa-vector.  tests/spec/222-soa-vector/soa-vector.md
;;;; A macro, so pass 1 (scan-form macroexpands) registers the implicit scratch buffer exactly as
;;;; for make-scratch-vector, under the let binding's name.
;;;; ===========================================================================================

(defmacro make-scratch-soa-vector (struct-type n &key (address-space :local))
  "Endeavour 222: a scratch soa-vector of N elements of the def-struct STRUCT-TYPE, workgroup
   :local by default (:global allowed, as for make-scratch-vector).  It is :compact: offset 0,
   start 0, pitch = length = N, stride 1.  Its storage is an implicit scratch buffer of
   footprint(N) bytes, 8-byte aligned.  N must be a compile-time integer."
  (let ((nn (%fold-scratch-size-expr n)))
    (unless (and (integerp nn) (plusp nn))
      (error 'crisp-compiler-error
             :message (format nil "make-scratch-soa-vector: the length must be a positive compile-time integer, got ~s" n)))
    (unless (member address-space '(:local :global))
      (error 'crisp-compiler-error
             :message (format nil "make-scratch-soa-vector: :address-space must be :local or :global, got ~s" address-space)))
    (%check-soa-vector-element struct-type (list 'soa-vector struct-type))
    (let* ((footprint (nth-value 1 (%soa-field-layout struct-type nn)))
           (words     (max 1 (ceiling footprint 8)))
           (mvs       (find-symbol "MAKE-SCRATCH-VECTOR" :crisp.compiler))
           (ulong-sym (find-symbol "ULONG" :crisp.compiler)))
      (log:debug "222: make-scratch-soa-vector ~s ~d ~s -> footprint ~d bytes, ~d ulong words"
                 struct-type nn address-space footprint words)
      `(%soa-over-scratch ,struct-type ,address-space ,nn
                          (,mvs ,ulong-sym ,words :address-space ,address-space)))))

;;;; ----------------------------------------------------------------------
;;;; Endeavour 225 -- in-kernel FFT (folded from the overlay, 2026-12-19)
;;;; See tests/spec/225-fft/fft.md.
;;;; ----------------------------------------------------------------------

(defun %225-assemble-primal-replay-core (bindings stmts body)
  "BUG 100's %ad-assemble-primal-replay, with one change (endeavour 225): the statements keyed to ONE
   binding are a GROUP, all emitted right after it -- a tile fill is several statements in a row,
   and the original looked each later one up among the bindings AFTER the split, found nothing and
   dropped it.  One statement per binding gives exactly the original shape:
       (let (b1 .. bK) STMT .. (let (..rest..) BODY))"
  (if (null stmts)
      `(let (,@bindings) ,body)
      (let* ((key (car (first stmts)))
             (group (loop for s in stmts while (eq (car s) key) collect (cdr s)))
             (rest (nthcdr (length group) stmts))
             (pos (position key bindings :key (lambda (b) (and (consp b) (first b))))))
        (if pos
            (progn
              (log:debug "BUG 100 / 225: replaying ~d statement(s) after binding ~a" (length group) key)
              `(let (,@(subseq bindings 0 (1+ pos)))
                 ,@group
                 ,(%225-assemble-primal-replay-core (nthcdr (1+ pos) bindings) rest body)))
            (progn
              (log:warn "BUG 100: version ~a is not in the primal replay; its reduction is not replayed" key)
              (%225-assemble-primal-replay-core bindings rest body))))))

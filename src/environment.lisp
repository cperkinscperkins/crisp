;;; src/environment.lisp
(in-package :crisp.compiler)

;;; =========================================================
;;; Environment & Declaration Parsing
;;; =========================================================

(defun parse-function-declarations (params declarations)
  "Parses a function's declarations and returns its environment and return type.
   Supports interleaved type syntax: ((p type)).
   Post-processes return types to resolve parameterized brand applications."
  (log:debug "PARSE PARAMS: ~s Type: ~a Length: ~a" params (type-of params) (length params))

  ;; Defensive patch: unwrap double nested params (bug in def-record)
  (when (and (= (length params) 1) (listp (first params)) (listp (first (first params))) (symbolp (first (first (first params)))))
        (log:warn "Deeply nested params detected! Unwrapping.")
        (setf params (first params)))

  (let* ((fn-decl (find "FUNCTION" declarations :key (lambda (x) (symbol-name (car x))) :test #'string-equal))

         (return-types (if fn-decl
                           (analyze-return-type-from-spec (second fn-decl))
                           (analyze-return-type-from-list declarations)))

         (env nil)
         (optional-idx nil)
         (defaults nil)
         (key-idx nil))

    ;; Analyze Environment (and Optional Index)
    (cond
     ;; Case 1: #'(...) signature
     (fn-decl
       (log:debug "PARSE CASE 1: Function decl found: ~s" fn-decl)
       (multiple-value-setq (env optional-idx defaults key-idx)
                            (analyze-environment-from-spec params (second fn-decl))))

     ;; Case 2: Interleaved syntax ((a int) (b float))
     ((some #'listp params)
       (log:debug "PARSE CASE 2: Interleaved syntax detected. Params: ~s" params)
       (setf env (loop for p in params
                       collect (if (listp p)
                                   (progn
                                    (unless (>= (length p) 2)
                                      (error "Invalid parameter spec: ~a" p))
                                    (let ((name (first p)) (type (second p)))
                                      (unless (valid-type-p type)
                                        (error 'crisp-unknown-type-error :type-name type))
                                      (let ((parsed (parse-type-specifier type)))
                                        (make-parameter-def :name name :type parsed :kind :in))))
                                   (error "Mixed bare and typed parameters not allowed.")))))

     ;; Case 3: Standard declarations
     (t
       (log:debug "PARSE CASE 3: Standard declarations. Params: ~s" params)
       (setf env (analyze-environment-from-list params declarations))))

    ;; Apply uniformity declarations
    (when env
      (let ((is-entry-point (find "ENTRY-POINT" declarations :key (lambda (x) (and (consp x) (symbol-name (car x)))) :test #'string-equal))
            (uniform-vars (loop for d in declarations
                                when (and (consp d) (symbolp (first d)) (string-equal (symbol-name (first d)) "UNIFORM"))
                                append (rest d))))
        (if is-entry-point
            ;; All params in entry-point are uniform by definition
            (dolist (p env)
              (setf (parameter-def-uniformity p) :uniform))
            ;; Only explicitly declared uniform parameters
            (dolist (uvar uniform-vars)
              (let ((p (find uvar env :key #'parameter-def-name)))
                (if p
                    (setf (parameter-def-uniformity p) :uniform)
                    (log:warn "Declared uniform parameter ~s not found in parameter list." uvar)))))))

    ;; Post-process: resolve parameterized brand applications in return types.
    ;; environment to find the variable's owner type and the per-owner base type.
    (when env
      (setf return-types
            (mapcar (lambda (rt)
                      (if (and (listp rt) (= (length rt) 2)
                               (symbolp (first rt)) (symbolp (second rt))
                               (gethash (first rt) *parameterized-brand-names*))
                          (resolve-parameterized-brand-in-env rt env)
                          rt))
                    return-types)))

    (values env return-types optional-idx defaults key-idx)))

(defun bind-keyword-args (full-env explicit-args key-idx name)
  "Helper for resolve-argument-bindings. Handles &key argument parsing.
   Returns (values active-env remainder-env error-message)"
  (let ((arg-count (length explicit-args)))
    (when (< arg-count key-idx)
          (return-from bind-keyword-args
                       (values nil nil (format nil "Keyword Instantiation: Not enough positional arguments. Expected at least ~a, got ~a" key-idx arg-count))))

    (let ((pos-env (subseq full-env 0 key-idx))
          (key-args (subseq explicit-args key-idx))
          (key-active-env '())
          (provided-params '()))

      (unless (evenp (length key-args))
        (return-from bind-keyword-args
                     (values nil nil (format nil "Keyword Instantiation: Odd number of keyword arguments: ~a" (length key-args)))))

      ;; Parse (Key Val) pairs
      (loop for (k-type v-type) on key-args by #'cddr
            for i from 0
            do (progn
                ;; k-type must be (keyword :val)
                (unless (and (listp k-type) (eq (first k-type) 'keyword) (= (length k-type) 2))
                  (return-from bind-keyword-args
                               (values nil nil (format nil "Keyword Instantiation: Expected keyword literal, got ~a" k-type))))

                (let* ((key-kw (second k-type))
                       (param-name (intern (string-upcase (symbol-name key-kw)) (symbol-package name)))
                       ;; Verify this param exists in the key section of full-env
                       (param-entry (find param-name (subseq full-env key-idx) :key #'parameter-def-name)))

                  (unless param-entry
                    (return-from bind-keyword-args
                                 (values nil nil (format nil "Keyword Instantiation: Unknown keyword argument ~s for function ~s" key-kw name))))

                  (push param-name provided-params)
                  ;; Add to active-env: Key (ignored) + Value (bound to param-name)
                  ;; Key param name: _k_i
                  (push (make-parameter-def :name (intern (format nil "_K~d" i) (symbol-package name)) :type 'keyword :kind :in) key-active-env)
                  (push (make-parameter-def :name param-name :type v-type :kind (parameter-def-kind param-entry)
                                            :is-key t :default-value (parameter-def-default-value param-entry)) key-active-env))))

      (let* ((active-env (append pos-env (nreverse key-active-env)))
             ;; Remainder = All keys declared - Provided (Preserve Order!)
             (all-keys (subseq full-env key-idx))
             (remainder-env (remove-if (lambda (p) (member (parameter-def-name p) provided-params)) all-keys)))
        (values active-env remainder-env nil)))))

(defun inject-defaults (remainder-env defaults)
  "Helper for resolve-argument-bindings. Generates bindings for missing parameters."
  (let ((bindings-list '()))
    (loop for p in remainder-env
          for pname = (parameter-def-name p)
          do (let ((def-entry (assoc pname defaults)))
               (when def-entry
                     (log:info "Type-Checking Default Value Injection: ~a = ~a" pname (cdr def-entry))
                     (push (list pname (cdr def-entry)) bindings-list))))
    ;; Use nreverse to keep binding order consistent with definition order
    (nreverse bindings-list)))

(defun resolve-argument-bindings (generic-def explicit-arg-types)
  "Resolves the active environment and default bindings for a generic instantiation.
   Returns (values active-env injected-bindings error-message)."
  (let* ((name (generic-function-def-name generic-def))
         (full-env (generic-function-def-env generic-def))
         (arg-count (length explicit-arg-types))
         (key-idx (generic-function-def-keys generic-def))
         (defaults (generic-function-def-defaults generic-def))
         (active-env nil)
         (remainder-env nil)
         (error-msg nil))

    ;; 1. Determine Active & Remainder Environment
    (if key-idx
        ;; Keyword Logic
        (multiple-value-setq (active-env remainder-env error-msg)
                             (bind-keyword-args full-env explicit-arg-types key-idx name))
        ;; Optional Logic
        (progn
         (setf active-env (subseq full-env 0 arg-count))
         (setf remainder-env (subseq full-env arg-count))))

    (when error-msg
          (return-from resolve-argument-bindings (values nil nil error-msg)))

    ;; 2. Validation
    (let ((active-param-types (mapcar #'parameter-def-type active-env)))
      (unless (types-list-compatible-p explicit-arg-types active-param-types)
        (return-from resolve-argument-bindings
                     (values nil nil (format nil "Lazy Instantiation Mismatch: ~a called with ~a, expected prefix of ~a" name explicit-arg-types active-param-types)))))

    ;; 3. Inject Defaults
    (let ((injected-bindings (inject-defaults remainder-env defaults)))
      (values active-env injected-bindings nil))))

;;;; BUG 090 / endeavour 176 -- lazily instantiated &optional / &key variants: naming, reuse, scratch defaults.

(defun %lazy-variant-llvm-name (variant-name param-types)
  "The LLVM function name generate-function-prototype (codegen.lisp) gives a non-entry function
   named VARIANT-NAME with PARAM-TYPES: lower-cased, types appended with mangle-type-spec, and
   - and ~ replaced by _.  Kept in step with that function by hand -- if the two ever disagree, the
   memo below simply misses and the variant is generated again, which then collides loudly."
  (%171-llvm-symbol-name (format nil "~a~{_~a~}" variant-name
                                 (mapcar #'mangle-type-spec param-types))))

(defun %lazy-variant-already-generated (variant-name param-types &optional (llvm-param-types param-types))
  "BUG 090 (a).  The registered signature of VARIANT-NAME with (explicit) PARAM-TYPES if, and only if,
   the CURRENT module already holds a DEFINED function for it; otherwise NIL.  Keyed on the module
   itself rather than on compiler state, because the spec runner creates and disposes a module per
   compile and a fresh compiler session per top-level form.

   LLVM-PARAM-TYPES (176) are the types the LLVM name is mangled from: a variant that inherits implicit
   scratch parameters is named with those types FIRST, exactly as any carrier function is."
  (let ((module (and *compiler-session* (compiler-session-module *compiler-session*))))
    (when module
      (let ((fn (llvm-get-named-function module (%lazy-variant-llvm-name variant-name llvm-param-types))))
        (when (and fn (not (cffi:null-pointer-p fn))
                   (plusp (llvm-count-basic-blocks fn)))
          (find-if (lambda (sig)
                     (equal (mapcar #'parameter-def-type (function-signature-parameters sig))
                            param-types))
                   (gethash variant-name *function-table*)))))))

(defun %bind-defaults-to-default-scratch (fn-name injected-bindings)
  "Endeavour 176.  INJECTED-BINDINGS ((param default-form) ...) with each make-scratch-* default that
   Pass 1 registered for FN-NAME replaced by the implicit parameter itself, so the variant binds
   the parameter to the scratch the caller passes instead of allocating its own."
  (let ((implicits (gethash fn-name *implicit-arg-map*)))
    (loop for (param form) in injected-bindings
          collect (let ((uname (and (%scratch-allocation-form-p form)
                                    (%default-scratch-implicit-name fn-name param))))
                    (if (and uname (find uname implicits :key #'car))
                        (progn
                          (log:debug "176: default ~a of ~a bound to implicit ~a" param fn-name uname)
                          (list param uname))
                        (list param form))))))

(defun instantiate-generic-function (generic-def explicit-arg-types context location)
  "Instantiates a lazy generic function variant for the given argument types."
  (multiple-value-bind (active-env injected-bindings error-message)
      (resolve-argument-bindings generic-def explicit-arg-types)

    (when error-message
          (log:warn "~a" error-message)
          (return-from instantiate-generic-function nil))

    (let* ((name (generic-function-def-name generic-def))
           (declarations (generic-function-def-declarations generic-def))
           ;; Robustly filter declarations from body
           (body (loop for f in (generic-function-def-body generic-def)
                         unless (and (listp f) (eq (car f) 'declare))
                       collect f)))

      ;; 176: a scratch DEFAULT is bound to the implicit parameter Pass 1 registered for it.
      (setf injected-bindings (%bind-defaults-to-default-scratch name injected-bindings))

      ;; Apply injected bindings (Defaults)
      (when injected-bindings
            (setf body (list `(let* ,injected-bindings ,@body))))

      (let* ((active-param-names (mapcar #'parameter-def-name active-env))
             (active-param-types (mapcar #'parameter-def-type active-env))
             (mangled-name (%lazy-variant-name name active-env)))

        ;; BUG 090 (a): one variant per call shape PER MODULE.  The signature is registered under the
        ;; MANGLED name, but calls look up the BASE name, so without this every call site re-analyzed
        ;; -- and, now that variants are generated, would re-define -- the same variant.
        ;; 176: the variant inherits the BASE name's implicit arguments (scratch defaults, and anything
        ;; propagated to the base), so its definition accepts what the call site passes -- calls look up
        ;; the base name.  Its LLVM name is then mangled with those types first, like any carrier.
        (let ((base-implicits (gethash name *implicit-arg-map*)))
          (when base-implicits
            (setf (gethash mangled-name *implicit-arg-map*) base-implicits)))

        (let ((reused (%lazy-variant-already-generated
                       mangled-name active-param-types
                       (append (mapcar #'cdr (gethash mangled-name *implicit-arg-map*)) active-param-types))))
          (when reused
            (log:debug "BUG 090: reusing lazy variant ~s, already generated in this module" mangled-name)
            (return-from instantiate-generic-function reused)))

        (log:info "Lazy Instantiating ~s (Arity ~a) with types ~s" mangled-name (length explicit-arg-types) active-param-types)

        ;; Compile the specific variant
        (let ((ast-node (internal-compile-function mangled-name
                                                   active-env
                                                   (generic-function-def-return-types generic-def)
                                                   active-param-names
                                                   body
                                                   declarations
                                                   (or (generic-function-def-source-location generic-def) location)
                                                   context)))

          ;; BUG 090: GENERATE the variant.  It used to be analyzed and then dropped, so the call site
          ;; emitted a bare `declare` and the module carried an unresolved import.
          (%generate-lazy-variant-ir ast-node mangled-name name)

          ;; Register the signature now that compilation succeeded (and return types might differ/be inferred?)
          ;; Note: Generic def return types are authoritative if present, but AST might have inferred them.
          (let* ((final-ret-types (or (generic-function-def-return-types generic-def)
                                      (semantic-function-return-type ast-node))) ;; If list mismatch, might need validation.
                                                                                (sig (make-function-signature
                                                                                      :name mangled-name
                                                                                      :parameters active-env
                                                                                      :return-types final-ret-types
                                                                                      :source-location (or (generic-function-def-source-location generic-def) location))))

            (log:info "Registering Lazy Signature: ~s -> ~s" mangled-name final-ret-types)
            ;; Append to existing signatures (thread safety? single threaded)
            (setf (gethash mangled-name *function-table*)
              (append (gethash mangled-name *function-table*) (list sig)))

            sig))))))


(defun %find-entry-point-declaration (declare-forms)
  "Helper: Returns T if any declare form contains an entry-point declaration."
  (loop for f in declare-forms
          thereis (loop for decl-spec in (rest f)
                          thereis (and (consp decl-spec)
                                       (string-equal (first decl-spec) "ENTRY-POINT")))))

(defun %validate-kernel-return-type (return-types)
  "Helper: Validates that kernel return types are void. Signals error if non-void."
  (when return-types
        (let ((non-void-types (remove-if (lambda (x)
                                           (or (null x)
                                               (and (symbolp x)
                                                    (string-equal x "VOID"))))
                                  return-types)))
          (when non-void-types
                (error "Kernels cannot declare they return values. Found: ~a. Kernels must return void (nil)."
                  return-types)))))

(defun %register-generic-function (name params env return-types declare-forms extracted-defaults key-idx body location)
  "Helper: Registers a generic function (with &optional or &key parameters) for lazy instantiation."
  (log:info "Registering GENERIC function template: ~s (Lazy Instantiation Mode)" name)
  (setf (gethash name *generic-functions*)
    (make-generic-function-def
     :name name
     :params params
     :env env
     :return-types return-types
     :declarations (loop for f in declare-forms append (rest f))
     :defaults extracted-defaults
     :keys key-idx
     :body (nthcdr (length declare-forms) body)
     :source-location location)))

(defun %register-standard-function (name env return-types declare-forms location)
  "Helper: Registers a standard function signature (eager registration)."
  (let* ((is-entry-point (%find-entry-point-declaration declare-forms)))

    ;; Validate kernel return type
    (when is-entry-point
          (%validate-kernel-return-type return-types))

    ;; Create and register signature
    (let ((sig (make-function-signature
                :name name
                :parameters env ;; STORE FULL PARAMETER-DEF STRUCTS (Name + Type)
                :return-types return-types
                :source-location location)))

      (finish-output *error-output*)
      (setf (gethash name *function-table*)
        (append (gethash name *function-table*) (list sig))))))



;;; Redefine register-function-signature to inject validation
;;;; ----------------------------------------------------------------------
;;;; Endeavour 202 -- operator definitions are refused
;;;; See tests/spec/202-derived-through-handles/derived-through-handles.md.
;;;; ----------------------------------------------------------------------

(defparameter *unoverloadable-operators* '("+" "-" "*" "/" "*!" "<" "<=" ">" ">=" "=" "MAX" "MIN")
  "Operators with an *expression-analyzers* entry that never consults *function-table*.  analyze-expression
   tries analyzers first, so a user def-function of one of these compiled and was then silently never
   called.  Measured per operator in endeavour 202.  Accessors (~, X~) are absent on purpose: their
   analyzers do look for overloads, and that is a feature.")

(defun %refuse-operator-definition (form location)
  "Signals if FORM is a def-function of an operator the compiler lowers directly (endeavour 202)."
  (when (and (consp form) (symbolp (car form)) (string-equal (symbol-name (car form)) "DEF-FUNCTION")
             (symbolp (second form))
             (member (symbol-name (second form)) *unoverloadable-operators* :test #'string=))
    (error 'crisp-compiler-error
           :message (format nil "~(~a~) cannot be overloaded: the compiler lowers it directly, so this definition would never be called.  Use a named function instead."
                            (second form))
           :source-location location)))

(defun register-function-signature (form location)
  "Registers the signature of a def-function / def-kernel FORM in the environment.
   Endeavour 177: also records a def-function's (declare (reduction-vjp f)) in *REDUCTION-VJPS* -- or clears
   a stale entry, so in-process runs that redefine a function without it never see an old one.
   Endeavour 224 (BUG 196): first instantiates the template struct instances FORM's declared types
   name (%224-instantiate-signature-structs).
   Endeavour 240 (D7): a def-function / def-kernel cannot take the name of a type function or constraint
   (%240-refuse-function-name-clash)."
  (%240-refuse-function-name-clash form location)
  (when (and (consp form) (symbolp (car form))
             (member (symbol-name (car form)) '("DEF-FUNCTION" "DEF-KERNEL" "DEF-KERNEL-EXACT") :test #'string-equal))
    (%224-instantiate-signature-structs form))
  (%refuse-operator-definition form location)
  (when (and (consp form) (symbolp (car form)) (string-equal (symbol-name (car form)) "DEF-FUNCTION")
             (second form) (symbolp (second form)))
    (let ((vjp (%declared-reduction-vjp form))
          (key (symbol-name (second form))))
      (if vjp
          (progn (log:debug "177: ~a declares reduction-vjp ~a" (second form) vjp)
                 (setf (gethash key *reduction-vjps*) vjp))
          (remhash key *reduction-vjps*))))
  (let* ((name (second form))
         (params (third form))
         (body (cdddr form))
         (declare-forms (loop for f in body
                              while (and (listp f) (eq (car f) 'declare))
                              collect f)))

    (finish-output *error-output*)
    ;; Debug logging
    ;; (log:info "REGISTER-FUNC (Overlay): ~s" name)

    (multiple-value-bind (env return-types optional-idx extracted-defaults key-idx)
        (parse-function-declarations params (loop for f in declare-forms append (rest f)))

      ;; --- NEW VALIDATION ---
      (validate-dependent-brand-types declare-forms env)
      ;; ----------------------

      (cond
       ((or optional-idx key-idx)
         (%register-generic-function name params env return-types declare-forms
                                     extracted-defaults key-idx body location))
       (t
         (%register-standard-function name env return-types declare-forms location))))))

;; *TEMPLATE-REGISTRY* lives in src/types/registry.lisp, which crisp.asd loads 9 files EARLIER.
;; A second (defvar *template-registry* (make-hash-table :test 'eq) ...) stood here and was a
;; SILENT NO-OP -- defvar only initialises an unbound symbol, so the :test 'eq never took effect
;; and the live table has always been registry.lisp's EQL one.  Removing it changes no behaviour
;; and stops this file documenting a default the system does not have.

(defvar *kernel-declared-signatures* (make-hash-table :test 'eq)
        "Maps kernel names to their declared (high-level) parameter types, before explosion.")
(defun register-overload (alias real-name)
  "Registers the signature(s) of `real-name` under `alias` to generic overloading/aliasing."
  (let ((real-sigs (gethash real-name *function-table*))
        (alias-sigs (gethash alias *function-table*)))
    (unless real-sigs
      (error "Cannot register overload: function ~a not found." real-name))
    (setf (gethash alias *function-table*)
      (append alias-sigs real-sigs))))





(defun inject-implicit-arguments (name explicit-env)
  "Injects implicit arguments into the environment for carrier functions.
   Types in *implicit-arg-map* are already in the correct form:
   mangled symbols for tensors (no integers to mangle-type-spec),
   canonical lists for cells (preserved for hoist metadata).

   Endeavor 120: also stamps interprocedurally-inferred :uniform onto the
   returned parameter-defs. Upgrade-only — it never downgrades a parameter
   already marked :uniform by an explicit (declare (uniform ...)) or by
   entry-point status, and it does not touch the stored function signature, so
   call-site uniformity constraints are unaffected."
  (let* ((implicit-info (gethash name *implicit-arg-map*))
         (implicit-env
          (when implicit-info
            (loop for (param-name . param-type) in implicit-info
                  collect (make-parameter-def
                           :name param-name
                           :type param-type
                           :kind :in))))
         (env (append implicit-env explicit-env))
         (inferred (gethash name *inferred-param-uniformity*)))
    (when inferred
      (dolist (p env)
        (let ((cell (assoc (parameter-def-name p) inferred)))
          (when (and cell (eq (cdr cell) :uniform)
                     (not (eq (parameter-def-uniformity p) :uniform)))
            (log:debug "Endeavor 120: inferred ~a.~a as :uniform" name (parameter-def-name p))
            (setf (parameter-def-uniformity p) :uniform)))))
    env))               

;;;; ----------------------------------------------------------------------
;;;; Endeavour 234 -- templates' scratch: Pass 1 scans each reachable template's body (%234-scan-reachable-templates,
;;;; analysis/core); single-pass scans a body's callee templates before its carrier look-ahead (here)
;;;; See tests/spec/234-sort/sort.md.
;;;; ----------------------------------------------------------------------

(defvar *234-template-scratch-range* (make-hash-table :test 'eq)
  "Endeavour 234.  TEMPLATE-DATA -> (START . COUNT): the scratch counter before Pass 1 scanned that
   template's body, and how far the scan advanced it.  Cleared per module by %234-scan-reachable-templates.")

(defun %234-callable-template-body-p (body)
  "T when template BODY is a (def-function NAME PARAMS ...) -- a callable template whose body Pass 1 can
   scan (def-grid-function bodies are def-functions too, BUG 168)."
  (and (consp body) (symbolp (first body)) (string-equal (symbol-name (first body)) "DEF-FUNCTION")))

(defun %234-sp-template-scanned-p (name)
  "Endeavour 234.  T when template NAME already has implicit arguments registered in this module (it was
   scanned, or a callee's were copied into it).  A template with no scratch anywhere below it never gets an
   entry and is simply scanned again -- harmless: its scan registers nothing and moves no counter."
  (nth-value 1 (gethash name *implicit-arg-map*)))

(defun %234-peek-callees (name forms)
  "Endeavour 234.  The callees of FORMS, scanned under NAME without moving the scratch counter and without
   registering anything: the scan runs against a copy of *implicit-arg-map*, which is dropped."
  (let ((*compiler-context* (make-compiler-context))
        (*implicit-arg-map* (alexandria:copy-hash-table *implicit-arg-map*)))
    (setf (compiler-context-scanning-function-name *compiler-context*) name)
    (with-peek-scratch-counter
      (nth-value 1 (shallow-analyze-body forms)))))

(defun %234-sp-prescan-templates (callees)
  "Endeavour 234, single-pass.  Scans every callable template among CALLEES (and, first, the templates
   THEY call) once per module: records its scratch counter range and copies its callees' implicit
   arguments into its own entry of *implicit-arg-map*, so a carrier's look-ahead sees them."
  (dolist (c callees)
    (when (and (symbolp c) (gethash c *template-registry*) (not (%234-sp-template-scanned-p c)))
      (dolist (tmpl (reverse (gethash c *template-registry*)))
        (let ((body (template-data-body tmpl)))
          (when (%234-callable-template-body-p body)
            (%234-sp-prescan-templates (%234-peek-callees c (cdddr body)))
            (let ((*compiler-context* (make-compiler-context))
                  (before *scratch-cell-counter*))
              (setf (compiler-context-scanning-function-name *compiler-context*) c)
              (let ((sub (nth-value 1 (shallow-analyze-body (cdddr body)))))
                (setf (gethash tmpl *234-template-scratch-range*)
                      (cons before (- *scratch-cell-counter* before)))
                (dolist (s sub)
                  (let ((imps (gethash s *implicit-arg-map*)))
                    (when imps
                      (setf (gethash c *implicit-arg-map*)
                            (union (gethash c *implicit-arg-map*) imps :test #'equal)))))
                (log:debug "234: single-pass scan of template ~a: scratch ~d..~d, implicit ~s"
                           c before *scratch-cell-counter* (mapcar #'car (gethash c *implicit-arg-map*)))))))))))

(defun scan-for-carriers (name body)
  "Performs a single-pass look-ahead to detect if the function is a carrier.

   This logic is ONLY executed in single-pass mode. It serves two purposes:
   1. Early originator detection - finds make-scratch-cell BEFORE env is built
   2. Upward carrier propagation - copies implicit args from callees to callers

   In multi-pass mode, this analysis is handled by analyze-signatures-pass.
   Endeavour 234: in single-pass mode, BODY's callee templates are scanned first (%234-sp-prescan-templates),
   so their scratch reaches this function's implicit arguments."
  ;; Endeavour 234: the callee templates first, so their scratch reaches this function's implicit arguments
  (when (single-pass-mode-p)
    (%234-sp-prescan-templates (%234-peek-callees name body)))
  (when (single-pass-mode-p)
        (with-peek-scratch-counter
         (let ((*scanning-function-name* name)
               (prev-scanning-name (compiler-context-scanning-function-name *compiler-context*)))
           (unwind-protect
               (progn
                 (setf (compiler-context-scanning-function-name *compiler-context*) name)
                 (multiple-value-bind (is-originator callees) (shallow-analyze-body body)
                   (when (or is-originator (some (lambda (callee)
                                                   (or (gethash callee *implicit-arg-map*)
                                                       (member callee *side-channel-originators*)))
                                             callees))
                         (log:debug "Single-pass: Pre-scan of ~s found call to a carrier/originator. Marking as carrier." name)
                         ;; Union all implicit args from ALL callees
                         (let ((all-implicits nil))
                           (dolist (callee callees)
                             (let ((callee-imps (gethash callee *implicit-arg-map*)))
                               (when callee-imps
                                     (setf all-implicits (union all-implicits callee-imps :test #'equal)))))

                           (when all-implicits
                                 (setf (gethash name *implicit-arg-map*)
                                       (union (gethash name *implicit-arg-map*) all-implicits :test #'equal)))))))
             (setf (compiler-context-scanning-function-name *compiler-context*) prev-scanning-name))))))


(defun detect-and-register-implicit-template (name explicit-env return-type params body declarations)
  "Detects if a function is an implicit template (e.g. has function-type args
   or incomplete-type parameters), and if so registers it as a template and
   returns T.  Otherwise returns NIL.

   A type is treated as incomplete only if incomplete-type-p says so AND the
   type is NOT a mangled/instantiated concrete struct (i.e. its name contains
   an underscore AND has a registered struct definition).  Bare base names such
   as PANTS and SHIRT have no underscore and remain eligible as implicit
   template parameters even though they are in *crisp-structs*.

   Endeavour 234: the registered def-function keeps the function's other DECLARATIONS (it used to keep
   only the new signature), so a grid function with a function parameter -- the bitonic sort -- is still
   a grid function when it is instantiated."
  (when (or (find 'crisp-system-generated body
                  :key (lambda (x) (if (listp x) (car x) x)) :test #'eq)
            (find 'crisp-system-generated declarations
                  :key (lambda (x) (if (listp x) (car x) x)) :test #'eq))
        (return-from detect-and-register-implicit-template nil))

  (let ((implicit-args
          (loop for p in explicit-env
                for pname = (parameter-def-name p)
                for ptype = (parameter-def-type p)
                  when (or (and (listp ptype) (eq (first ptype) :function-type))
                           ;; Only exclude as complete if it is a MANGLED concrete type.
                           ;; Mangled instantiated types (FAKE-CELL_INT, SHIRT_INT_...) have '_'
                           ;; in their name.  Bare template/base names (PANTS, SHIRT) do not,
                           ;; so they remain incomplete and eligible as implicit template params.
                           (and (incomplete-type-p ptype)
                                (not (and (symbolp ptype)
                                          (find #\_ (symbol-name ptype))
                                          (find-struct-definition-by-name ptype)))))
                collect p)))
    (when implicit-args
          (log:info "Detected implicit template candidates in function ~a: ~a" name implicit-args)
          ;; REMOVE from function table because register-function-signature already put it there!
          (remhash name *function-table*)

          ;; Convert to template
          (let* ((template-params
                   (loop for i from 0 repeat (length implicit-args)
                         collect (intern (format nil "<IMPLICIT-F-~a>" i))))
                 (subst-map
                   (loop for p in implicit-args
                         for tparam in template-params
                         collect (cons (parameter-def-name p) tparam)))
                 ;; Reconstruct environment with template params substituted in
                 (new-env
                   (loop for p in explicit-env
                         collect (let ((match (assoc (parameter-def-name p) subst-map)))
                                   (if match
                                       (make-parameter-def
                                        :name (parameter-def-name p)
                                        :type (cdr match)
                                        :kind (parameter-def-kind p)
                                        :is-optional (parameter-def-is-optional p)
                                        :is-key (parameter-def-is-key p)
                                        :default-value (parameter-def-default-value p)
                                        :source-location (parameter-def-source-location p))
                                       p))))
                 ;; Construct signature for inference
                 (signature-list
                   (append (mapcar #'parameter-def-type new-env) '(=>) return-type))
                 ;; Reconstruct the def-function form for the template registry
                 (new-def-form
                   `(def-function ,name ,params
                      (declare (function ,signature-list)
                               ;; 234: keep every OTHER declaration -- (grid-function) above all, or
                               ;; an instantiated grid function loses its dispatch context
                               ,@(remove-if (lambda (d) (and (consp d) (eq (car d) 'function)))
                                            declarations))
                      ,@body)))

            (log:info "Registering implicit template ~a with params ~a" name template-params)
            (register-template name template-params nil new-def-form signature-list)
            t))))

;;;; ----------------------------------------------------------------------
;;;; Endeavour 220 -- expanding an application of a templated def-type alias
;;;; See tests/spec/220-in-out-xxxx/in-out-xxxx.md.
;;;; ----------------------------------------------------------------------

(defun %220-expand-template-alias-application (spec)
  "Endeavour 220.  The expansion of SPEC, an application of a (templated) def-type such as
   (in-vec float :compact): the alias body with its template parameters replaced by the leading
   arguments, and any further arguments (extra keys, e.g. :cache :streaming) appended.  The same
   expansion parse-type-specifier performs, kept unparsed so it can be written to the .metacrisp.
   Endeavour 240: with the type-function calls in it resolved, (out-vec (unsigned-of long) :compact) =>
   (vector ulong ...), so the .metacrisp and the hoist see the real type."
  (%240-resolve-calls
   (let* ((alias-def     (gethash (first spec) *crisp-template-aliases*))
          (params        (car alias-def))
          (body-spec     (cdr alias-def))
          (args          (rest spec))
          (required-args (subseq args 0 (min (length args) (length params))))
          (rest-args     (subseq args (length required-args)))
          (expanded      (sublis (pairlis params required-args) body-spec)))
     (cond ((and rest-args (consp expanded)) (append expanded rest-args))
           (rest-args (cons expanded rest-args))
           (t expanded)))))

(defun %220-template-alias-application-p (spec)
  "Endeavour 220.  T if SPEC is an application of a def-type alias, e.g. (in-vec float :compact) or
   (my-cell :address-space :local): a list headed by a non-keyword symbol registered in
   *crisp-template-aliases*.  Storage-handle constructors (vector, cell ..) and struct types are not
   aliases, so they never match."
  (and (consp spec)
       (symbolp (first spec))
       (first spec)
       (not (keywordp (first spec)))
       (nth-value 1 (gethash (first spec) *crisp-template-aliases*))
       t))


;; --- #'(...) Syntax Parsers ---


(defun parse-type-specifier (spec)
  "Parses a single type specifier, handling basic types, parameterized types,
   function types like #'(int => int), and brand type applications like (token-t s).
   Extended: (array T N) is returned as-is (not mangled) before the generic path.
   Endeavour 240: a type-function call parses as the spelling of its result."
  (cond
   ;; Endeavour 240: a def-type-function call
   ((%240-call-form-p spec) (parse-type-specifier (resolve-type-accessor spec)))
   ;; (accum T), (accum A B), (base T) -- endeavour 203
   ((%type-accessor-form-p spec) (resolve-type-accessor spec))
   ;; (array T N) — return as a list spec unchanged, not mangled
   ((%array-type-p spec)
    spec)

   ;; 0. Type Aliases
   ((and (symbolp spec) (gethash spec *crisp-type-aliases*))
     (let ((resolved (resolve-type-alias spec)))
       (valid-type-p resolved)
       (if (and (consp resolved) (eq (first resolved) 'common-lisp:function))
           (let* ((sig (if (listp (second resolved)) (second resolved) (rest resolved)))
                     (arrow-pos (position-if (lambda (x) (and (symbolp x)
                                                              (string-equal (symbol-name x) "=>")))
                                             sig))
                     (param-types (if arrow-pos (subseq sig 0 arrow-pos) sig))
                     (return-types (if arrow-pos (nthcdr (1+ arrow-pos) sig) nil)))
             `(:function-type ,return-types :params ,(mapcar #'parse-type-specifier param-types)))
           spec)))

   ;; 0.1 Template Aliases (e.g. (in-cell int))
   ((and (listp spec) (symbolp (first spec)) (gethash (first spec) *crisp-template-aliases*))
     ;; Endeavour 220: the expansion lives in %220-expand-template-alias-application (the .metacrisp
     ;; writer needs it unparsed); this branch used to carry its own copy.
     (parse-type-specifier (%220-expand-template-alias-application spec)))

   ;; 0.15 Brand Type Application: (brand-name var-ref)
   ((and (listp spec)
         (= (length spec) 2)
         (symbolp (first spec))
         (symbolp (second spec))
         (is-brand-type-p (first spec)))
     (let* ((brand-name (first spec))
               (var-ref (second spec))
               (brand-def (is-brand-type-p brand-name)))
       (if (gethash brand-name *parameterized-brand-names*)
           (progn
             (log:info "PARSE: Parameterized brand application (~a ~a) - deferring resolution"
                       brand-name var-ref)
             spec)
           (progn
             (log:info "PARSE: Brand type application (~a ~a) -> ~a [~a]"
                       brand-name var-ref brand-name
                       (if (brand-active-p brand-def) "active" "inactive"))
             brand-name))))

   ;; 0.2 Simple Alias as List Head (e.g. (int-cell :access :read-only))
   ((and (listp spec) (symbolp (first spec)) (gethash (first spec) *crisp-type-aliases*))
     (let* ((alias-name (first spec))
               (args (rest spec))
               (expanded-base (gethash alias-name *crisp-type-aliases*)))
       (let ((final-spec (if (listp expanded-base)
                                (append expanded-base args)
                                (cons expanded-base args))))
         (log:info "EXPAND-ALIAS-HEAD: ~a -> ~a" spec final-spec)
         (parse-type-specifier final-spec))))

   ;; Standard symbol: e.g. 'int'
   ((and (symbolp spec) (valid-type-p spec)) spec)

   ;; Storage Handle Symbols (e.g. CELL, VECTOR...)
   ((and (symbolp spec) (member (symbol-name spec) '("CELL" "VECTOR" "MATRIX" "TENSOR") :test #'string-equal))
     (log:info "PARSE: Promoting symbol ~a to list (~a)" spec spec)
     (parse-type-specifier (list spec)))

   ;; Function Type: #'(int => int) — raw (function ...) form from reader
   ((and (listp spec) (member (first spec) '(function common-lisp:function)))
     (let* ((sig (if (listp (second spec)) (second spec) (rest spec))))
       `(:function-type ,(analyze-return-type-from-spec sig)
                        :params ,(mapcar #'parse-type-specifier
                                    (subseq sig 0 (position-if (lambda (x) (and (symbolp x) (string-equal (symbol-name x) "=>"))) sig))))))

   ;; Storage Handle Constructor Rules
   ((and (listp spec) (member (symbol-name (first spec)) '("CELL" "VECTOR" "MATRIX" "TENSOR") :test #'string-equal))
     (log:info "PARSE: Calling expand for ~s" spec)
     (let ((canonical (expand-storage-handle-type-specifier spec)))
       (cond
         ;; Incomplete: any positional slot is nil (e.g. (cell elem nil) or
         ;; (tensor elem N nil nil ct)).  Don't mangle — return as a list
         ;; so downstream incomplete-type-p / implicit-template detection
         ;; can recognize it as polymorphic.
         ((and (listp canonical) (some #'null (rest canonical)))
          canonical)
         ((valid-type-p canonical)
           (let ((base (first canonical))
                    (params (rest canonical)))
             (let ((resolved-params (mapcar (lambda (p) (if (valid-type-p p) (parse-type-specifier p) p)) params)))
               (mangle-template-struct-name base resolved-params))))
         (t (error 'crisp-unknown-type-error :type-name spec)))))

   ;; Function Type/Literal (already parsed to :function-type or :function-literal)
   ((and (listp spec) (valid-function-type-p spec)) spec)

   ;; Generic Parameterized Type: e.g. '(point float)
   ((and (listp spec) (valid-type-p spec))
     (log:info "PARSE: Generic path for ~s" spec)
     (let* ((base (first spec))
               (raw-params (rest spec))
               (arity (get-template-arity base))
               (params (if (and arity (> (length raw-params) arity))
                           (extract-positional-from-keyword-args raw-params arity)
                           raw-params)))
       (let ((resolved-params (mapcar (lambda (p) (if (valid-type-p p) (parse-type-specifier p) p)) params)))
         (if (and arity (> arity 0))
             (mangle-template-struct-name base resolved-params)
             (if resolved-params
                 (cons base resolved-params)
                 base)))))

   ;; Unknown?
   (t
     (log:error "PARSE: Unknown type spec: ~s" spec)
     (error 'crisp-unknown-type-error :type-name spec))))

(defun analyze-return-type-from-spec (fn-spec)
  "Parses '(int int => int int)' and returns a list of types."
  (let ((arrow-pos (position-if (lambda (x) (and (symbolp x) (string-equal (symbol-name x) "=>"))) fn-spec)))
    (if arrow-pos
        (let ((return-types-list (nthcdr (1+ arrow-pos) fn-spec)))
          (if (null return-types-list)
              '(nil)
              (loop for type-spec in return-types-list
                    collect (cond
                             ((null type-spec) 'nil)
                             (t (parse-type-specifier type-spec))))))
        '(nil))))

(defun analyze-environment-from-spec (params fn-spec)
  "Builds the environment from the signature. Returns (values env optional-start-index defaults-alist)."
  (let ((arrow-pos (position-if (lambda (x) (and (symbolp x) (string-equal (symbol-name x) "=>"))) fn-spec)))
    (let ((param-type-specs (subseq fn-spec 0 (or arrow-pos (length fn-spec))))
          (env '())
          (defaults '())
          (optional-start nil)
          (key-start nil)
          (out-start nil)
          (idx 0))
      (log:debug "Analyzing spec params: ~s, specs: ~s" params param-type-specs)

      (loop while (and params param-type-specs)
            do (let ((p (first params))
                     (ts (first param-type-specs)))

                 ;; (format *error-output* "DEBUG ANALYZE-ENV: Param ~s TS ~s~%" p ts)
                 (finish-output *error-output*)

                 (cond
                  ;; Handle &optional in params
                  ((and (symbolp p) (string-equal (symbol-name p) "&OPTIONAL"))
                    ;; If type spec also has &optional, skip it.
                    (when (and (symbolp ts) (string-equal (symbol-name ts) "&OPTIONAL"))
                          (pop param-type-specs))
                    (when optional-start (error "Multiple &optional keywords found."))
                    (when key-start (error "&optional cannot appear after &key."))
                    (setf optional-start idx)
                    (pop params))

                  ;; Handle &key in params
                  ((and (symbolp p) (string-equal (symbol-name p) "&KEY"))
                    (unless (and (symbolp ts) (string-equal (symbol-name ts) "&KEY"))
                      (error "Signature Mismatch: &key present in parameter list but found ~s in type declaration." ts))
                    (when key-start (error "Multiple &key keywords found."))
                    (setf key-start idx)
                    (setf params (cdr params))
                    (setf param-type-specs (cdr param-type-specs)))

                  ;; Handle &out in params
                  ((and (symbolp p) (string-equal (symbol-name p) "&OUT"))
                    (unless (and (symbolp ts) (string-equal (symbol-name ts) "&OUT"))
                      (error "Signature Mismatch: &out present in parameter list but found ~s in type declaration." ts))
                    (when out-start (error "Multiple &out keywords found."))
                    (when optional-start (error "&out cannot appear after &optional."))
                    (when key-start (error "&out cannot appear after &key."))
                    (setf out-start idx)
                    (pop params)
                    (pop param-type-specs))

                  ;; Handle markers in types (Error)
                  ((and (symbolp ts)
                        (or (string-equal (symbol-name ts) "&OPTIONAL")
                            (string-equal (symbol-name ts) "&KEY")
                            (string-equal (symbol-name ts) "&OUT")))
                    (error "Signature Mismatch: ~s present in type declaration but missing in parameter list." ts))

                  ;; Handle &key specialized syntax (:key type)
                  ((and key-start (keywordp ts))
                    (let ((name p) (def-val nil)
                                   (val-type (second param-type-specs)))
                      ;; Extract (name default) from params
                      (when (listp p)
                            (setf name (first p))
                            (setf def-val (second p))
                            (push (cons name def-val) defaults))

                      ;; Validate param-type-specs has enough elements
                      (unless val-type
                        (error "Signature Mismatch: &key keyword ~s missing type." ts))

                      ;; Validate name match (optional strictness, but good for sanity)
                      (unless (string-equal (symbol-name name) (symbol-name ts))
                        (log:warn "Signature key name mismatch: Param ~s vs Keyword spec ~s" name ts))

                      (push (make-parameter-def :name name
                                                :type (parse-type-specifier val-type)
                                                :kind :in
                                                :is-key t
                                                :default-value def-val) env)
                      (incf idx)
                      (pop params)
                      (pop param-type-specs) ;; Pop keyword
                      (pop param-type-specs))) ;; Pop value type

                  ;; Normal parameter (symbol or (name default))
                  (t
                    (let ((name p) (def-val nil))
                      ;; Extract (name default)
                      (when (listp p)
                            (setf name (first p))
                            (setf def-val (second p))
                            ;; Store default
                            (push (cons name def-val) defaults))

                      (push (make-parameter-def
                             :name name
                             :type (parse-type-specifier ts)
                             :kind (cond ((and out-start (not optional-start) (not key-start)) :out) ; BUG 091
                                         (t :in))
                             :is-optional (not (null optional-start))
                             :is-key (not (null key-start))
                             :default-value def-val)
                            env)
                      (incf idx)
                      (pop params)
                      (pop param-type-specs))))))

      (when (or params param-type-specs)
            (error 'crisp-signature-arity-error :expected (length fn-spec) :inferred (length env) :source-location nil))

      (values (nreverse env) optional-start (nreverse defaults) key-start))))

(defun analyze-return-type-from-list (declarations)
  "Finds and returns the return-type(s) from a (return-type ...) decl."
  (let ((found (assoc 'return-type declarations)))
    (when found
          (let ((type-names (rest found)))
            ;; Special case for `(function ...)` syntax which is handled elsewhere
            (when (eq (first type-names) 'function)
                  (return-from analyze-return-type-from-list nil))
            (loop for type-name in type-names
                  collect (cond ((null type-name) 'nil)
                                ((valid-type-p type-name) type-name)
                                (t (error 'crisp-unknown-type-error :type-name type-name))))))))

(defun analyze-environment-from-list (params declarations)
  "Builds the environment from standard CL (type type-spec vars...) declarations."
  (let ((env (make-hash-table))
        (type-decls (loop for d in declarations
                            when (and (consp d) (eq (first d) 'type))
                          collect d)))

    ;; Check for missing declarations if no function signature
    (when (and params (null type-decls) (not (assoc 'function declarations)))
          (warn "Missing type declarations for parameters: ~a" params)
          ;; Return environment of (param nil)?? Or error?
          ;; Original code errored. Let's error.
          (error "Missing type declarations for parameters: ~a" params))

    ;; Parse declarations
    (dolist (decl type-decls)
      (let* ((args (rest decl))
             (first-arg (first args))
             (last-arg (car (last args)))
             (type-spec nil)
             (vars nil))

        ;; Heuristic: Check if first arg is a valid type (Standard  type TYPE VARS...)
        (if (valid-type-p first-arg)
            (setf type-spec first-arg
              vars (rest args))
            ;; Heuristic: Check if last arg is a valid type (Crisp Style: type VARS... TYPE)
            (if (valid-type-p last-arg)
                (setf type-spec last-arg
                  vars (butlast args))
                ;; Fallback/Error
                (error 'crisp-unknown-type-error :type-name first-arg)))

        ;; Validation: Type must be valid (Redundant if we just checked, but good for safety)
        (unless (valid-type-p type-spec)
          (error 'crisp-unknown-type-error :type-name type-spec))

        (dolist (var vars)
          (when (gethash var env)
                (error "Duplicate type declaration for variable ~a" var))
          (setf (gethash var env) (parse-type-specifier type-spec)))))

    ;; Convert hash table to list of parameter-defs, preserving order from params
    (loop for p in params
          collect (make-parameter-def
                   :name p
                   :type (or (gethash p env) t) ;; Default to T if not declared
                   :kind :in))))



(defun %validate-grid-function-return-type (return-types)
  "Validates that a grid function has a void return type.
   Grid functions are void by definition; declaring a return type is an error."
  (when return-types
    (let ((non-void-types (remove-if (lambda (x)
                                       (or (null x)
                                           (and (symbolp x)
                                                (string-equal x "VOID"))))
                             return-types)))
      (when non-void-types
        (error "Grid functions cannot declare a return type. Found: ~a. Grid functions must return void (nil)."
          return-types)))))

;;;; ----------------------------------------------------------------------
;;;; Endeavour 224 -- complex numbers (folded from the overlay, 2026-12-16)
;;;; See tests/spec/224-complex/complex.md.
;;;; ----------------------------------------------------------------------

(defun %224-signature-type-forms (form)
  "Endeavour 224: the declared parameter and return types of a def-function / def-kernel FORM, from
   its (declare #'(types.. => ret)) or (declare (function (..))); NIL when it declares none."
  (let* ((body (cdddr form))
         (decls (loop for f in body while (and (consp f) (symbolp (car f)) (string-equal (symbol-name (car f)) "DECLARE"))
                      append (rest f))))
    (loop for d in decls
          when (and (consp d) (member (car d) '(function cl:function)) (listp (second d)))
            append (remove-if (lambda (x) (and (symbolp x) (or (string= (symbol-name x) "=>")
                                                                 (cl:char= (cl:char (symbol-name x) 0) #\&))))
                              (second d)))))

(defun %224-instantiate-signature-structs (form)
  "Endeavour 224 (BUG 196): instantiates every def-struct template instance (complex float) that
   appears anywhere in FORM's declared types -- a parameter itself, or the element of a vector,
   tensor, cell or soa-vector -- so its accessors exist when the body uses them.  An instance whose
   parameters are not all known types (a template's own T) is left alone."
  (labels ((walk (ty)
             (when (consp ty)
               (when (and (symbolp (first ty)) (%224-struct-template-p (first ty)) (rest ty)
                          (every (lambda (p) (or (integerp p) (consp p)
                                                 (and (symbolp p) (not (keywordp p))
                                                      (or (gethash p *crisp-types*) (ignore-errors (valid-basic-type-p p))))))
                                 (rest ty)))
                 (handler-case (%224-ensure-struct-instance ty)
                   (error (e) (log:debug "224 (BUG 196): ~s not instantiated: ~a" ty e))))
               (dolist (x (rest ty)) (walk x)))))
    (dolist (ty (%224-signature-type-forms form))
      (walk ty))))

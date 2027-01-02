;;; src/analysis/ops.lisp
(in-package :crisp.compiler)

;; --- #'(...) Syntax Parsers ---

;; Redefine the macro with :device-vector added to the category whitelist,
;; then re-expand all four binary ops so the new check takes effect.
;;; BUG 127 (endeavour 190): these analyzers once built their node from (second expr) (third expr)
;;; and SILENTLY DROPPED any further operand -- (* x x w) compiled as (* x x).  Found by the
;;; compile-API PyTorch example on the H100.  Now, as in Common Lisp, the CALL FORM folds and chains;
;;; the function VALUE (#'+ passed to a reduction) is untouched -- %175-apply-binop always calls it
;;; with exactly two arguments.  Anything that neither folds nor chains refuses extra operands.

(defun %nary-fold-left (expr)
  "(op a b c d) as ((op (op (op a b) c) d)): a LEFT fold, Common Lisp's order -- ((a*b)*c) -- and the
   only one an IEEE compiler may use.  Each step is an ordinary two-operand form, so typing,
   promotion and AD are exactly those of the nested form written by hand."
  (let ((op (first expr)))
    (reduce (lambda (acc x) (list op acc x)) (cdddr expr)
            :initial-value (list op (second expr) (third expr)))))

(defun %nary-chain-comparison (expr)
  "(< a b c) as (and (< a b) (< b c)), Common Lisp's meaning.  Every operand is evaluated once and in
   order: a non-atomic one is bound to a temporary first (a symbol or a literal is used directly)."
  (let* ((op (first expr))
         (cl-pkg (find-package :crisp-language))
         (bindings nil)
         (vals (loop for a in (rest expr)
                     collect (if (or (symbolp a) (numberp a))
                                 a
                                 (let ((g (gensym "CMP")))
                                   (push (list g a) bindings)
                                   g))))
         (chain (cons (intern "AND" cl-pkg)
                      (loop for (x y) on vals while y collect (list op x y)))))
    (if bindings
        (list (intern "LET" cl-pkg) (nreverse bindings) chain)
        chain)))

(defun %nary-arith-prologue (expr op-string location)
  "For (OP ...) with other than two operands: the form to analyze INSTEAD (a left fold, or the lone
   operand of (+ x) / (* x)), or an error.  NIL for exactly two operands."
  (let ((n (length (rest expr))))
    (cond
      ((= n 2) nil)
      ((> n 2) (%nary-fold-left expr))
      ((and (= n 1) (member op-string '("+" "*") :test #'string=)) (second expr))
      ((= n 1)
       (error 'crisp-compiler-error
              :message (format nil "(~a x) with one operand is not supported~:[~;: Common Lisp's (/ x) is a reciprocal -- write (/ 1.0 x)~]."
                               op-string (string= op-string "/"))
              :source-location location))
      (t
       (error 'crisp-compiler-error
              :message (format nil "(~a) needs at least one operand: an empty ~a has no type to take." op-string
                               (if (string= op-string "*") "product" "sum"))
              :source-location location)))))

(defmacro def-binary-op-analyzer (name node-constructor op-string)
  `(defun ,name (expr env context location)
     ,(format nil "Analyzes a `(~a ...)` expression -- two operands; more fold left (BUG 127)." op-string)
     (let ((instead (%nary-arith-prologue expr ,op-string location)))
       (when instead
         (return-from ,name (analyze-expression instead env context location))))
     (let* ((left-node (analyze-expression (second expr) env context (append location '(1))))
            (right-node (analyze-expression (third expr) env context (append location '(2))))
            (left-type (get-single-value-type left-node))
            (right-type (get-single-value-type right-node))
            (promoted-type (progn (%check-qint-arith ,op-string left-type right-type location)
                                  (get-promoted-type left-type right-type))))

       (if promoted-type
           (let ((result-crisp-type (gethash promoted-type *crisp-types*)))
             ;; Ensure the resulting type is numeric and supports the op.
             (unless (and result-crisp-type (member (crisp-type-category result-crisp-type)
                                                    '(:signed-int :unsigned-int :float :device-vector)))
               (error 'crisp-type-error
                 :message (format nil "Type mismatch for operator '~a'. Cannot operate on ~a and ~a." ,op-string left-type right-type)
                 :source-location location))
             (,node-constructor :type promoted-type :left-arg left-node :right-arg right-node :source-location location))
           (error 'crisp-type-error
             :message (format nil "Type mismatch for operator '~a'. Cannot operate on ~a and ~a." ,op-string left-type right-type)
             :source-location location)))))

(def-binary-op-analyzer analyze-add-expression make-semantic-add "+")
(def-binary-op-analyzer %analyze-sub-binary make-semantic-sub "-")

;; BUG 095: one-argument minus.
(defun analyze-sub-expression (expr env context location)
  "Analyzes a `(- ...)` expression.  With two arguments, subtraction.  With ONE, negation -- analyzed as
   (* x -1), exact IEEE negation including -0.0 and infinities (BUG 095)."
  (if (= (length expr) 2)
      (progn
        (log:debug "BUG 095: unary minus ~s analyzed as (* x -1)" expr)
        (analyze-expression (list '* (second expr) -1) env context location))
      (%analyze-sub-binary expr env context location)))
(def-binary-op-analyzer analyze-mul-expression make-semantic-mul "*")
(def-binary-op-analyzer analyze-div-expression make-semantic-div "/")

(defun %require-arity (expr want op-string location)
  "Errors unless (OP ...) EXPR has exactly WANT operands (BUG 127: never drop one silently)."
  (unless (= (length (rest expr)) want)
    (error 'crisp-compiler-error
           :message (format nil "~a takes exactly ~r operand~:p; got ~d." op-string want (length (rest expr)))
           :source-location location)))

(defmacro def-unary-math-analyzer (name node-constructor op-string)
  `(defun ,name (expr env context location)
     ,(format nil "Analyzes a `(~a ...)` expression." op-string)
     (%require-arity expr 1 ,op-string location)
     (let* ((arg-node (analyze-expression (second expr) env context (append location '(1))))
            (arg-type (get-single-value-type arg-node))
            (crisp-type (gethash arg-type *crisp-types*)))
       (unless (and crisp-type (eq (crisp-type-category crisp-type) :float))
         (error 'crisp-type-error
           :message (format nil "Type mismatch for operator '~a'. Expected float, got ~a." ,op-string arg-type)
           :source-location location))
       (,node-constructor :type arg-type :arg arg-node :source-location location))))

(def-unary-math-analyzer analyze-sin-expression make-semantic-sin "sin")
(def-unary-math-analyzer analyze-cos-expression make-semantic-cos "cos")
;; Endeavor 128: transcendentals (unary).
(def-unary-math-analyzer analyze-exp-expression  make-semantic-exp  "exp")
(def-unary-math-analyzer analyze-log-expression  make-semantic-log  "log")
(def-unary-math-analyzer analyze-log2-expression make-semantic-log2 "log2")
(def-unary-math-analyzer analyze-tan-expression  make-semantic-tan  "tan")
(def-unary-math-analyzer analyze-asin-expression make-semantic-asin "asin")
(def-unary-math-analyzer analyze-acos-expression make-semantic-acos "acos")
(def-unary-math-analyzer analyze-atan-expression make-semantic-atan "atan")

(defmacro def-binary-math-analyzer (name node-constructor op-string)
  "Endeavor 128: analyzer for a binary FP math intrinsic (pow, atan2). Both args
   must be float; the result type is the (promoted) argument type."
  `(defun ,name (expr env context location)
     ,(format nil "Analyzes a `(~a ...)` expression." op-string)
     (%require-arity expr 2 ,op-string location)
     (let* ((left-node  (analyze-expression (second expr) env context (append location '(1))))
            (right-node (analyze-expression (third expr)  env context (append location '(2))))
            (left-type  (get-single-value-type left-node))
            (right-type (get-single-value-type right-node))
            (left-crisp (gethash left-type *crisp-types*)))
       (unless (and left-crisp (eq (crisp-type-category left-crisp) :float))
         (error 'crisp-type-error
           :message (format nil "Type mismatch for operator '~a'. Expected float, got ~a." ,op-string left-type)
           :source-location location))
       (let ((right-crisp (gethash right-type *crisp-types*)))
         (unless (and right-crisp (eq (crisp-type-category right-crisp) :float))
           (error 'crisp-type-error
             :message (format nil "Type mismatch for operator '~a'. Expected float, got ~a." ,op-string right-type)
             :source-location location)))
       (,node-constructor :type left-type :left-arg left-node :right-arg right-node
                          :source-location location))))

(def-binary-math-analyzer analyze-pow-expression   make-semantic-pow   "pow")
(def-binary-math-analyzer analyze-atan2-expression make-semantic-atan2 "atan2")

(defmacro def-comparison-analyzer (name node-constructor op-string)
  `(defun ,name (expr env context location)
     ,(format nil "Analyzes a `(~a ...)` expression -- two operands; more CHAIN, (and (~a a b) (~a b c)) (BUG 127)."
              op-string op-string op-string)
     (let ((n (length (rest expr))))
       (cond
         ((and (> n 2) (string= ,op-string "!="))
          (error 'crisp-compiler-error
                 :message "!= takes exactly two operands.  (Common Lisp's n-ary /= means ALL pairwise different -- n^2 comparisons, and easy to misread -- so Crisp does not offer it; spell out the pairs.)"
                 :source-location location))
         ((> n 2)
          (return-from ,name (analyze-expression (%nary-chain-comparison expr) env context location)))
         ((< n 2)
          (error 'crisp-compiler-error
                 :message (format nil "~a needs two operands; got ~d." ,op-string n)
                 :source-location location))))
     (let* ((left-node (analyze-expression (second expr) env context (append location '(1))))
            (right-node (analyze-expression (third expr) env context (append location '(2))))
            (left-type (get-single-value-type left-node))
            (right-type (get-single-value-type right-node))
            (promoted-type (get-promoted-type left-type right-type)))
       (unless promoted-type
         (error 'crisp-type-error
           :message (format nil "Type mismatch for comparison '~a'. Cannot compare ~a and ~a." ,op-string left-type right-type)
           :source-location location))
       (let ((promoted-left (if (equal left-type promoted-type) left-node (create-implicit-cast left-node promoted-type location)))
             (promoted-right (if (equal right-type promoted-type) right-node (create-implicit-cast right-node promoted-type location))))
         ;; Endeavour 219: a comparison is a bool (still i32 0/1 in codegen; bool widens to int).
         (,node-constructor :type 'bool :left-arg promoted-left :right-arg promoted-right :source-location location)))))

(defun try-constant-fold (node)
  "Attempts to reduce a semantic node to a semantic-literal if possible."
  (typecase node
    (semantic-lt
     (let ((l (try-constant-fold (semantic-lt-left-arg node)))
           (r (try-constant-fold (semantic-lt-right-arg node))))
       (if (and (typep l 'semantic-literal) (typep r 'semantic-literal))
           (make-semantic-literal :value-type 'bool
                                  :value (if (< (semantic-literal-value l) (semantic-literal-value r)) 1 0)
                                  :source-location (semantic-lt-source-location node))
           node)))
    (semantic-gt
     (let ((l (try-constant-fold (semantic-gt-left-arg node)))
           (r (try-constant-fold (semantic-gt-right-arg node))))
       (if (and (typep l 'semantic-literal) (typep r 'semantic-literal))
           (make-semantic-literal :value-type 'bool
                                  :value (if (> (semantic-literal-value l) (semantic-literal-value r)) 1 0)
                                  :source-location (semantic-gt-source-location node))
           node)))
    (semantic-le
     (let ((l (try-constant-fold (semantic-le-left-arg node)))
           (r (try-constant-fold (semantic-le-right-arg node))))
       (if (and (typep l 'semantic-literal) (typep r 'semantic-literal))
           (make-semantic-literal :value-type 'bool
                                  :value (if (<= (semantic-literal-value l) (semantic-literal-value r)) 1 0)
                                  :source-location (semantic-le-source-location node))
           node)))
    (semantic-ge
     (let ((l (try-constant-fold (semantic-ge-left-arg node)))
           (r (try-constant-fold (semantic-ge-right-arg node))))
       (if (and (typep l 'semantic-literal) (typep r 'semantic-literal))
           (make-semantic-literal :value-type 'bool
                                  :value (if (>= (semantic-literal-value l) (semantic-literal-value r)) 1 0)
                                  :source-location (semantic-ge-source-location node))
           node)))
    (semantic-eq
     (let ((l (try-constant-fold (semantic-eq-left-arg node)))
           (r (try-constant-fold (semantic-eq-right-arg node))))
       (if (and (typep l 'semantic-literal) (typep r 'semantic-literal))
           (make-semantic-literal :value-type 'bool
                                  :value (if (= (semantic-literal-value l) (semantic-literal-value r)) 1 0)
                                  :source-location (semantic-eq-source-location node))
           node)))
    (semantic-neq
     (let ((l (try-constant-fold (semantic-neq-left-arg node)))
           (r (try-constant-fold (semantic-neq-right-arg node))))
       (if (and (typep l 'semantic-literal) (typep r 'semantic-literal))
           (make-semantic-literal :value-type 'bool
                                  :value (if (/= (semantic-literal-value l) (semantic-literal-value r)) 1 0)
                                  :source-location (semantic-neq-source-location node))
           node)))
    (t node)))

(def-comparison-analyzer analyze-lt-expression make-semantic-lt "<")
(def-comparison-analyzer analyze-gt-expression make-semantic-gt ">")
(def-comparison-analyzer analyze-le-expression make-semantic-le "<=")
(def-comparison-analyzer analyze-ge-expression make-semantic-ge ">=")
(def-comparison-analyzer analyze-eq-expression make-semantic-eq "=")
(def-comparison-analyzer analyze-neq-expression make-semantic-neq "!=")

(defun analyze-inc!-expression (expr env context location)
  (declare (ignore expr env context location))
  (error "inc! not implemented"))
(defun analyze-dec!-expression (expr env context location)
  (declare (ignore expr env context location))
  (error "dec! not implemented"))

(defun analyze-cast-expression (expr env context location)
  "Analyzes a to-XXXX or as-XXXX cast expression."
  (let* ((op (first expr))
         (op-name (symbol-name op))
         (arg-form (second expr))
         (target-type-name
          (cond
           ((alexandria:starts-with-subseq "TO-" op-name) (intern (subseq op-name 3) (symbol-package op)))
           ((alexandria:starts-with-subseq "AS-" op-name) (intern (subseq op-name 3) (symbol-package op)))
           ;; For floor, ceil, etc., the target is always 'int' for now.
           ((member op '(floor ceil round)) 'int)
           (t (error "Internal compiler error: analyze-cast-expression called with invalid operator ~a" op))))
         (target-crisp-type (gethash target-type-name *crisp-types*))
         (arg-node (analyze-expression arg-form env context (append location '(1)))))

    (unless target-crisp-type
      (error 'crisp-unknown-type-error :type-name target-type-name :source-location location))

    (let* ((source-type-name (get-single-value-type arg-node))
           (source-crisp-type (gethash source-type-name *crisp-types*)))

      (when (and (alexandria:starts-with-subseq "TO-" op-name)
                 (eq (crisp-type-category source-crisp-type) :float)
                 (member (crisp-type-category target-crisp-type) '(:signed-int :unsigned-int)))
            (error 'crisp-type-error :message "Invalid cast: Cannot use 'to-...' for float-to-integer conversion. Use 'truncate', 'floor', 'ceil', or 'round' instead."
              :source-location location))

      (let ((is-value-cast (or (alexandria:starts-with-subseq "TO-" op-name)
                               ;; An 'as-' cast between two integer types or two float types is a value cast (sext/zext/fpext), not a bitcast.
                               (and (alexandria:starts-with-subseq "AS-" op-name)
                                    (eq (crisp-type-category source-crisp-type)
                                        (crisp-type-category target-crisp-type))))))

        (cond
         ;; Handle `to-` casts and safe `as-` casts (like int->long)
         (is-value-cast
           (make-semantic-value-cast :type target-type-name :arg arg-node :source-location location))
         ((eq op 'truncate)
           (make-semantic-fp-truncate-cast :type target-type-name :arg arg-node :source-location location))
         ;; Handle unsafe `as-` bit reinterpretations
         (t ; Default for "AS-" and other currently unhandled float-to-int ops
           (make-semantic-bitcast :type target-type-name :arg arg-node :source-location location)))))))

(defun analyze-truncate-expression (expr env context location)
  "Analyzes (truncate val) -> (values int rem)."
  (let* ((arg-form (second expr))
         (arg-node (analyze-expression arg-form env context (append location '(1))))
         (arg-type (get-single-value-type arg-node))) ;; e.g. 'float
    (make-semantic-truncate :type (list 'int arg-type) ;; Returns (int float)
                            :arg arg-node
                            :source-location location)))

(defun analyze-value-cast-expression (expr env context location)
  "Analyzes the generic (to type value) form."
  (let* ((type-form (second expr))
         (value-form (third expr))
         (orig-type-name (if (symbolp type-form) type-form (error "Generic TO expects a type symbol, got ~a" type-form)))
         ;; Generic 'TO' Resolution
         (type-name (loop for name = orig-type-name then (gethash name *crisp-type-aliases*)
                          while (and (symbolp name) (gethash name *crisp-type-aliases*))
                          finally (cl:return name)))
         (target-type (gethash type-name *crisp-types*)))

    (unless target-type
      (error 'crisp-unknown-type-error :type-name type-name :source-location location))

    (let ((arg-node (analyze-expression value-form env context (append location '(2)))))
      (%refuse-float-into-qint type-name (get-single-value-type arg-node) location)
      (make-semantic-value-cast :type type-name :arg arg-node :source-location location))))


(defun analyze-generic-as-expression (expr env context location)
  "Analyzes the generic (as type value) form.
   Extended to handle brand application forms like (index-t fc) where
   index-t is a brand, resolving to the concrete target type before validation."
  (let* ((raw-type-form (second expr))
         (value-form (third expr))

         ;; Pre-resolution: detect brand application (brand-name var-ref).
         ;; e.g. (as (index-t fc) delta) with active brand index-t resolves to
         ;; (as index-t delta), and with inactive brand resolves to (as ulong delta).
         (type-form
          (if (and (listp raw-type-form)
                   (= (length raw-type-form) 2)
                   (symbolp (first raw-type-form))
                   (symbolp (second raw-type-form))
                   (is-brand-type-p (first raw-type-form)))
              (let* ((brand-name (first raw-type-form))
                     (var-ref (second raw-type-form))
                     (brand-def (is-brand-type-p brand-name))
                     ;; Try to find per-owner brand def using var's type from env
                     (param (find var-ref env :key #'parameter-def-name))
                     (owner-type (and param (parameter-def-type param)))
                     (per-owner-def (and owner-type
                                         (find-brand-for-owner brand-name owner-type)))
                     (effective-brand-def (or per-owner-def brand-def)))
                (cond
                 ;; Active brand, globally registered in *crisp-types* (non-parameterized):
                 ;; cast to the brand type name directly.
                 ((and effective-brand-def
                       (brand-active-p effective-brand-def)
                       (gethash brand-name *crisp-types*))
                   (log:info "AS: resolved brand application (~a ~a) -> active brand ~a"
                             brand-name var-ref brand-name)
                   brand-name)
                 ;; Active brand, parameterized (not globally registered):
                 ;; use the per-owner base type.
                 ((and effective-brand-def
                       (brand-active-p effective-brand-def))
                   (let ((base (brand-definition-base-type effective-brand-def)))
                     (log:info "AS: resolved brand application (~a ~a) -> parameterized active base ~a"
                               brand-name var-ref base)
                     base))
                 ;; Inactive brand: resolve to the alias or base type.
                 ((and effective-brand-def
                       (not (brand-active-p effective-brand-def)))
                   (let ((base (or (gethash brand-name *crisp-type-aliases*)
                                   (brand-definition-base-type effective-brand-def))))
                     (log:info "AS: resolved brand application (~a ~a) -> inactive base ~a"
                               brand-name var-ref base)
                     base))
                 ;; No brand def found: leave as-is (will fail the valid-type-p check later)
                 (t
                   (log:warn "AS: brand application (~a ~a) - no brand def found, leaving as-is"
                             (first raw-type-form) (second raw-type-form))
                   raw-type-form)))
              raw-type-form))

         (orig-type-name (if (or (symbolp type-form) (listp type-form))
                             type-form
                             (error "Generic AS expects a type specifier, got ~a" type-form)))
         ;; Generic 'AS' alias resolution
         (type-name (loop for name = orig-type-name then (gethash name *crisp-type-aliases*)
                          while (and (symbolp name) (gethash name *crisp-type-aliases*))
                          finally (cl:return name)))
         (target-type (if (symbolp type-name) (gethash type-name *crisp-types*) nil))
         (arg-node (analyze-expression value-form env context (append location '(2)))))

    (unless (or target-type (valid-type-p type-name))
      (error 'crisp-unknown-type-error :type-name type-name :source-location location))

    ;; No casting of voidp
    (when (or (eq type-name 'voidp)
              (and target-type (eq (crisp-type-category target-type) :void)))
          (error 'crisp-compiler-error :message "Cannot cast to 'voidp'. Use a specific pointer type or handle." :source-location location))

    (make-semantic-value-cast :type type-name :arg arg-node :source-location location)))

(defun create-implicit-cast (node target-type location)
  "Wraps node in an implicit cast to target-type."
  (make-semantic-value-cast :type target-type
                            :arg node
                            :source-location location))

(defun analyze-bitcast-expression (expr env context location)
  "Handler for explicit (as-bits type val) or aliased calls."
  ;; Re-use logic or define simple wrapper.
  ;; The original file had a def-expression-analyzer for this but no distinct function body
  ;; other than what analyze-cast-expression does.
  ;; But wait, analyze-cast-expression expects "AS-..." or "TO-..." name.
  ;; If we call it for `as-bits`, the name doesn't match.
  ;; Let's implement specific logic here or delegate.
  (let* ((type-form (second expr))
         (val-form (third expr))
         (target-type (if (symbolp type-form) type-form (error "Invalid type")))
         (arg-node (analyze-expression val-form env context (append location '(2)))))
    (make-semantic-bitcast :type target-type :arg arg-node :source-location location)))




(defun %analyze-atomic-rmw-expression (op expr env context location &key no-delta)
  "Shared helper for all atomic RMW analyzers.
OP is a keyword (:add :sub :min :max :xchg).
Target (second element of EXPR) must be an aref expression like (~ vec idx).
When NO-DELTA is T (for atomic-inc!/atomic-dec!), synthesizes a literal-1 delta.

Target analysis runs with *analysis-access-mode* = :write so &out params can
serve as atomic-RMW targets — the read is part of the write.  Matches the
set!  analyzer's behavior in analysis/structs.lisp."
  ;; Validate argument count: inc!/dec! take 1 arg (target only); others take 2 (target + delta).
  (let ((expected-args (if no-delta 1 2))
        (actual-args   (1- (length expr))))
    (unless (= actual-args expected-args)
      (error 'crisp-type-error
        :message (format nil "~a: expected ~a argument~:p, got ~a"
                         (first expr) expected-args actual-args)
        :source-location location)))
  (let* ((target-form (second expr))
         (target-node (let ((*analysis-access-mode* :write))
                        (analyze-expression target-form env context (append location '(1))))))
    (unless (semantic-aref-p target-node)
      (error 'crisp-type-error
        :message (format nil "~a: target must be a memory location like (~~ vec idx), got ~a"
                         (first expr) target-form)
        :source-location location))
    (let* ((elem-type  (semantic-aref-type target-node))
           (delta-node (if no-delta
                           ;; inc!/dec! synthesize a literal 1 of the appropriate type
                           (let* ((ct  (gethash elem-type *crisp-types*))
                                  (one (if (and ct (eq (crisp-type-category ct) :float))
                                           1.0d0 1)))
                             (make-semantic-literal :value-type elem-type
                                                    :value one
                                                    :source-location location))
                           ;; regular: analyze the delta argument
                           (analyze-expression (third expr) env context
                                               (append location '(2))))))
      (make-semantic-atomic-rmw :type elem-type
                                :op op
                                :target-node target-node
                                :delta-node delta-node
                                :source-location location))))

(defun analyze-atomic-add!-expression (expr env context location)
  "Analyzes (atomic-add! target delta) — atomic fetch-and-add."
  (%analyze-atomic-rmw-expression :add expr env context location))

(defun analyze-atomic-sub!-expression (expr env context location)
  "Analyzes (atomic-sub! target delta) — atomic fetch-and-subtract."
  (%analyze-atomic-rmw-expression :sub expr env context location))

(defun analyze-atomic-inc!-expression (expr env context location)
  "Analyzes (atomic-inc! target) — atomic increment by 1."
  (%analyze-atomic-rmw-expression :add expr env context location :no-delta t))

(defun analyze-atomic-dec!-expression (expr env context location)
  "Analyzes (atomic-dec! target) — atomic decrement by 1."
  (%analyze-atomic-rmw-expression :sub expr env context location :no-delta t))

(defun analyze-atomic-min!-expression (expr env context location)
  "Analyzes (atomic-min! target val) — atomic fetch-and-min."
  (%analyze-atomic-rmw-expression :min expr env context location))

(defun analyze-atomic-max!-expression (expr env context location)
  "Analyzes (atomic-max! target val) — atomic fetch-and-max."
  (%analyze-atomic-rmw-expression :max expr env context location))

(defun analyze-atomic-xchg!-expression (expr env context location)
  "Analyzes (atomic-xchg! target new-val) — atomic exchange."
  (%analyze-atomic-rmw-expression :xchg expr env context location))

(defun analyze-atomic-set!-expression (expr env context location)
  "Analyzes (atomic-set! target new-val) — alias for atomic-xchg!."
  (%analyze-atomic-rmw-expression :xchg expr env context location))

;;; Endeavour 195 -- atomic-load / atomic-store!.  Decisions D-195-1..9 in
;;; tests/spec/195-atomic-load/atomic-load.md.  Registered by register-ops-analyzers.

(defun %195-check-atomic-access-elem (op-name elem-type location)
  "Endeavour 195 D-195-4.  Refuse an atomic-load / atomic-store! whose element is not a 32- or 64-bit
   scalar -- int, uint, long, ulong, float or double.  An atomic load or store is one machine word."
  (multiple-value-bind (category bits lanes) (%hw-type-parts elem-type)
    (log:debug "195 ~a: element ~s -> category ~s, ~s bits, lanes ~s" op-name elem-type category bits lanes)
    (unless (and category (null lanes) (member bits '(32 64)))
      (error 'crisp-type-error
             :message (format nil "~a: the element type ~(~a~) is not a 32- or 64-bit scalar.  An atomic load or store moves one indivisible machine word: int, uint, long, ulong, float or double.  8- and 16-bit types are refused because the SPIR-V lowering would need 16-bit atomic extensions the PTX one does not, and a device vector or a struct is more than one word"
                              op-name elem-type)
             :source-location location))))

(defun %195-check-arity (op-name expr expected location)
  "Endeavour 195.  EXPR must have exactly EXPECTED arguments."
  (let ((actual (1- (length expr))))
    (unless (= actual expected)
      (error 'crisp-type-error
             :message (format nil "~a: expected ~a argument~:p, got ~a" op-name expected actual)
             :source-location location))))

(defun %195-analyze-atomic-place (op-name expr env context location)
  "Endeavour 195.  Analyse the PLACE of an atomic-load / atomic-store! (EXPR's second element) and
   return its semantic-aref.

   The place is analysed in WRITE access mode for BOTH operators (D-195-9).  A plain read of an &out
   parameter is refused, and every atomic RMW is exempt from that because it analyses its place in
   write mode.  The arrays a kernel publishes into and polls are its &outs, so atomic-load needs the
   same exemption or it could not replace an (atomic-add! place 0) poll."
  (let* ((target-form (second expr))
         (target-node (let ((*analysis-access-mode* :write))
                        (analyze-expression target-form env context (append location '(1))))))
    (unless (semantic-aref-p target-node)
      (error 'crisp-type-error
             :message (format nil "~a: target must be a memory location like (~~ vec idx), got ~a"
                              op-name target-form)
             :source-location location))
    (%195-check-atomic-access-elem op-name (semantic-aref-type target-node) location)
    target-node))

(defun %195-check-store-value-type (target-node value-node location)
  "Endeavour 195.  atomic-store! obeys set!'s element rule (186, BUG 059): an element holds exactly its
   own type.  Reuses %check-element-store-type and renames the operator in its message."
  (handler-case (%check-element-store-type target-node value-node location)
    (crisp-type-error (e)
      (let ((msg (type-error-message e)))
        (error 'crisp-type-error
               :message (if (and (stringp msg) (eql 0 (search "set!:" msg)))
                            (concatenate 'string "atomic-store!:" (subseq msg 5))
                            msg)
               :source-location location)))))

(defun analyze-atomic-load-expression (expr env context location)
  "Analyzes (atomic-load place) -- endeavour 195.  A RELAXED, DEVICE-scope atomic read of PLACE that
   returns its value.  Not a read-modify-write: PTX ld.relaxed.gpu, SPIR-V OpAtomicLoad.  Represented
   as a semantic-atomic-rmw with op :load and no delta (D-195-5)."
  (%195-check-arity "atomic-load" expr 1 location)
  (let ((target (%195-analyze-atomic-place "atomic-load" expr env context location)))
    (log:debug "195 atomic-load of a ~s element" (semantic-aref-type target))
    (make-semantic-atomic-rmw :type (semantic-aref-type target)
                              :op :load
                              :target-node target
                              :delta-node nil
                              :source-location location)))

(defun analyze-atomic-store!-expression (expr env context location)
  "Analyzes (atomic-store! place value) -- endeavour 195.  A RELAXED, DEVICE-scope atomic write of
   VALUE to PLACE.  Not an exchange (that is atomic-xchg!): its type is void, like set! (D-195-3).
   PTX st.relaxed.gpu, SPIR-V OpAtomicStore.  A semantic-atomic-rmw with op :store; the value rides
   in the delta slot."
  (%195-check-arity "atomic-store!" expr 2 location)
  (let* ((target     (%195-analyze-atomic-place "atomic-store!" expr env context location))
         (value-node (analyze-expression (third expr) env context (append location '(2)))))
    (%195-check-store-value-type target value-node location)
    (log:debug "195 atomic-store! into a ~s element" (semantic-aref-type target))
    (make-semantic-atomic-rmw :type 'void
                              :op :store
                              :target-node target
                              :delta-node value-node
                              :source-location location)))

(defun register-195-atomic-access-analyzers ()
  "Endeavour 195.  Registers atomic-load / atomic-store! under both packages, like the 082 atomics."
  (def-expression-analyzer atomic-load   analyze-atomic-load-expression)
  (def-expression-analyzer atomic-store! analyze-atomic-store!-expression)
  (let ((lang (find-package :crisp-language)))
    (when lang
      (dolist (pair '(("ATOMIC-LOAD"   analyze-atomic-load-expression)
                      ("ATOMIC-STORE!" analyze-atomic-store!-expression)))
        (setf (gethash (intern (first pair) lang) *expression-analyzers*)
              (second pair))))))



  
;; ============================================================================
;; Endeavor 109 — mod / rem operators.
;;
;; Crisp had `/` for integer/float division but no companion modulo operator.
;; Added here as expansion-based analyzers: (mod x y) and (rem x y) both
;; rewrite to (- x (* (/ x y) y)) via gensym'd let bindings (so x and y are
;; evaluated once even if they're side-effecting expressions).  LLVM's
;; peephole optimisation folds this idiom back to a native srem / urem / frem
;; instruction, so there is no runtime cost.
;;
;; Currently mod and rem have identical semantics — both match C's % and
;; LLVM's srem (sign of result follows the dividend).  This is the variant
;; that matters for GPU coordinate work where operands are non-negative.
;; The two names can be split later if a use case demands the Common-Lisp
;; mod-vs-rem distinction.

;; src/analysis/ops.lisp
(defun analyze-mod-expression (expr env context location)
  "Analyzes (mod x y): the remainder of FLOOR division -- its sign follows the divisor, so
   (mod -1 4) is 3 (Common Lisp mod; endeavour 185).  Integers and floats."
  (%185-rem-or-mod expr env context location :mod))

;; src/analysis/ops.lisp
(defun analyze-rem-expression (expr env context location)
  "Analyzes (rem x y): the remainder of TRUNCATING division -- its sign follows the dividend,
   like C++ % (Common Lisp rem; endeavour 185).  Integers and floats."
  (%185-rem-or-mod expr env context location :rem))


;;; ---------------------------------------------------------------------------------------------
;;; Endeavour 170: hardware-supported math ops (op-fma, op-saturate, op-imad, ... ).
;;;
;;; One analyzer for all of them; the per-op TYPE RULES are in %hw-op-result-type.  They are strict
;;; on purpose (see docs/ideal_001.md "Hardware Supported Math Operations" and the endeavour doc
;;; tests/spec/170-hardware-supported-math-ops/hardware-supported-math-ops.md):
;;;   - a and b must be exactly the same type; c (the accumulator) decides the result type;
;;;   - c must be the same family, same lane count, and at least as wide;
;;;   - integer multiply-adds also require c to have the SAME SIGNEDNESS as a and b.
;;; Everything else -- narrowing, mixed families, 64-bit op-imad-sat multipliers -- is a compile
;;; error with its own message, each covered by a spec in 170-.../errors.
;;; ---------------------------------------------------------------------------------------------

;; NB: *hw-op-symbols* / *hw-internal-op-symbols* live in src/semantic.lisp, which loads BEFORE
;; src/analysis/core.lisp -- core's %uni-analyze reads the list, and this file loads after core.

(defun %hw-type-parts (type-name)
  "Decompose TYPE-NAME for the endeavour-170 type rules. Returns
   (values ELEMENT-CATEGORY ELEMENT-BITS LANES BASE-NAME): LANES is NIL for a scalar, the lane count
   for a device vector; BASE-NAME is the element type's name string (\"HALF\", \"BFLOAT16\", ...).
   Returns NIL for anything that is not a known scalar or device vector."
  (let ((ct (and (symbolp type-name) type-name (gethash type-name *crisp-types*))))
    (cond
      ((null ct) nil)
      ((member (crisp-type-category ct) '(:float :signed-int :unsigned-int))
       (values (crisp-type-category ct) (crisp-type-size ct) nil (symbol-name type-name)))
      ((eq (crisp-type-category ct) :device-vector)
       (let* ((name (symbol-name type-name))
              (end (or (position-if-not #'digit-char-p name :from-end t) -1))
              (base-name (subseq name 0 (1+ end)))
              (lanes (parse-integer name :start (1+ end)))
              (base-sym (or (find-symbol base-name :crisp-language) (find-symbol base-name :crisp.compiler)))
              (base-ct (and base-sym (gethash base-sym *crisp-types*))))
         (when base-ct
           (values (crisp-type-category base-ct) (crisp-type-size base-ct) lanes base-name))))
      (t nil))))

(defun %hw-type-named (base-name lanes)
  "The registered type symbol for element BASE-NAME with LANES lanes (NIL = scalar), or NIL."
  (let* ((name (if lanes (format nil "~a~a" base-name lanes) base-name))
         (sym (or (find-symbol name :crisp-language) (find-symbol name :crisp.compiler))))
    (and sym (gethash sym *crisp-types*) sym)))

(defun %hw-unsigned-counterpart (type-name)
  "Unsigned type with the same width and lane count as integer TYPE-NAME (char4 -> uchar4).
   An unsigned TYPE-NAME is returned as-is."
  (multiple-value-bind (cat bits lanes base) (%hw-type-parts type-name)
    (declare (ignore bits))
    (if (eq cat :unsigned-int)
        type-name
        (%hw-type-named (cdr (assoc base '(("CHAR" . "UCHAR") ("SHORT" . "USHORT")
                                           ("INT" . "UINT") ("LONG" . "ULONG"))
                                    :test #'string=))
                        lanes))))

(defun %hw-fail (location fmt &rest args)
  "Signal the endeavour-170 type error: a crisp-type-error whose message is FMT applied to ARGS."
  (error 'crisp-type-error :message (apply #'format nil fmt args) :source-location location))

(defun %hw-check-multiplier-accumulator (op a-type b-type c-type location family)
  "Shared rules for the accumulator ops (op-fma: FAMILY :float; op-imad / op-imad-sat: :int).
   a and b must be the same type of FAMILY; c must be the same family, the same lane count, and at
   least as wide. For :int, c must also have the same signedness. For 16-bit floats, a c of
   equal width must be the SAME format (half and bfloat16 are not interchangeable)."
  (multiple-value-bind (a-cat a-bits a-lanes a-base) (%hw-type-parts a-type)
    (multiple-value-bind (c-cat c-bits c-lanes c-base) (%hw-type-parts c-type)
      (let ((family-ok (lambda (cat) (if (eq family :float)
                                         (eq cat :float)
                                         (member cat '(:signed-int :unsigned-int)))))
            (family-words (if (eq family :float)
                              "floating point (half, bfloat16, float, double, or their vectors)"
                              "integer (signed or unsigned, or their vectors)")))
        (unless (funcall family-ok a-cat)
          (%hw-fail location "~(~a~): operands must be ~a; got ~a" op family-words a-type))
        (unless (eq a-type b-type)
          (%hw-fail location "~(~a~): a and b must have the same type; got ~a and ~a" op a-type b-type))
        (unless (funcall family-ok c-cat)
          (%hw-fail location "~(~a~): accumulator c (~a) must be the same family as a and b (~a)" op c-type a-type))
        (unless (eql a-lanes c-lanes)
          (%hw-fail location "~(~a~): accumulator c (~a) must have the same lane count as a and b (~a)" op c-type a-type))
        (when (< c-bits a-bits)
          (%hw-fail location "~(~a~): accumulator c (~a) is narrower than a and b (~a); the accumulator must be at least as wide" op c-type a-type))
        (when (and (= c-bits a-bits) (string/= a-base c-base) (eq family :float))
          (%hw-fail location "~(~a~): accumulator c (~a) and a and b (~a) are different floating point formats" op c-type a-type))
        (when (and (eq family :int) (not (eq a-cat c-cat)))
          (%hw-fail location "~(~a~): accumulator c (~a) must have the same signedness as a and b (~a)" op c-type a-type))
        c-type))))

(defun %hw-op-result-type (op arg-types location)
  "The result type of endeavour-170 OP applied to ARG-TYPES, or a crisp-type-error."
  (let ((n (length arg-types))
        (want (case op
                ((op-saturate op-rsqrt-approx op-rcp-approx op-log2-approx op-exp2-approx
                  op-sin-approx op-cos-approx op-sincos-approx) 1)
                (op-abs-diff 2)
                (t 3))))
    (unless (= n want)
      (%hw-fail location "~(~a~) takes ~a argument~:p; got ~a" op want n))
    (destructuring-bind (a &optional b c) arg-types
      (multiple-value-bind (a-cat a-bits a-lanes) (%hw-type-parts a)
        (ecase op
          (op-fma (%hw-check-multiplier-accumulator op a b c location :float))
          ((op-imad op-imad-sat)
           (%hw-check-multiplier-accumulator op a b c location :int)
           (when (and (eq op 'op-imad-sat) (> (* 2 a-bits) 64))
             (%hw-fail location "op-imad-sat: 64-bit multipliers (~a) are not supported; the exact intermediate product would need 128 bits" a))
           c)
          (op-saturate
           (unless (eq a-cat :float)
             (%hw-fail location "op-saturate: operand must be floating point (half, bfloat16, float, double, or their vectors); got ~a" a))
           a)
          ((op-rsqrt-approx op-rcp-approx op-log2-approx op-exp2-approx op-sin-approx op-cos-approx op-sincos-approx)
           (unless (and (eq a-cat :float) (null a-lanes))
             (%hw-fail location "~(~a~): operand must be a floating point scalar (half, bfloat16, float or double); got ~a" op a))
           (if (eq op 'op-sincos-approx) (list a a) a))
          ((op-abs-diff op-abs-diff-add op-sad)
           (unless (member a-cat '(:signed-int :unsigned-int))
             (%hw-fail location "~(~a~): operands must be integer (signed or unsigned, or their vectors); got ~a" op a))
           (unless (eq a b)
             (%hw-fail location "~(~a~): a and b must have the same type; got ~a and ~a" op a b))
           (case op
             (op-abs-diff (%hw-unsigned-counterpart a))
             (op-abs-diff-add
              (multiple-value-bind (c-cat c-bits c-lanes) (%hw-type-parts c)
                (unless (member c-cat '(:signed-int :unsigned-int))
                  (%hw-fail location "op-abs-diff-add: accumulator c (~a) must be an integer type" c))
                (unless (eql c-lanes a-lanes)
                  (%hw-fail location "op-abs-diff-add: accumulator c (~a) must have the same lane count as a and b (~a)" c a))
                (when (or (< c-bits a-bits) (and (eq c-cat :signed-int) (= c-bits a-bits)))
                  (%hw-fail location "op-abs-diff-add: accumulator c (~a) is too narrow for |a-b| of ~a; use an unsigned accumulator at least as wide, or a strictly wider signed one" c a))
                c))
             (op-sad
              (multiple-value-bind (c-cat c-bits c-lanes) (%hw-type-parts c)
                (unless a-lanes
                  (%hw-fail location "op-sad: a and b must be integer device vectors (e.g. uchar4); got ~a" a))
                (unless (and (member c-cat '(:signed-int :unsigned-int)) (null c-lanes))
                  (%hw-fail location "op-sad: accumulator c (~a) must be an integer scalar" c))
                (unless (> c-bits a-bits)
                  (%hw-fail location "op-sad: accumulator c (~a) must be wider than the ~a-bit elements of ~a" c a-bits a))
                c))))
          ((op-min3 op-max3)
           (unless (member a-cat '(:float :signed-int :unsigned-int))
             (%hw-fail location "~(~a~): operands must be floating point or integer; got ~a" op a))
           (unless (and (eq a b) (eq b c))
             (%hw-fail location "~(~a~): all three operands must have the same type; got ~a, ~a and ~a" op a b c))
           a))))))

(defun %hw-sat-interior-result-type (arg-types location)
  "Result type of the internal (%hw-sat-interior R): float for an integer scalar R, floatN for an
   integer device vector with N lanes."
  (multiple-value-bind (cat bits lanes) (%hw-type-parts (first arg-types))
    (declare (ignore bits))
    (unless (and (= (length arg-types) 1) (member cat '(:signed-int :unsigned-int)))
      (%hw-fail location "%hw-sat-interior: expects one integer operand; got ~a" arg-types))
    (%hw-type-named "FLOAT" lanes)))

(defun analyze-hw-op-expression (expr env context location)
  "Analyzes an endeavour-170 hardware math op form, e.g. (op-fma a b c), or an internal
   AD helper form such as (%hw-sat-interior r)."
  (let* ((name (symbol-name (first expr)))
         (op (or (find name *hw-op-symbols* :key #'symbol-name :test #'string=)
                 (find name *hw-internal-op-symbols* :key #'symbol-name :test #'string=)))
         (arg-nodes (loop for arg in (rest expr)
                          for i from 1
                          collect (analyze-expression arg env context (append location (list i)))))
         (arg-types (mapcar #'get-single-value-type arg-nodes))
         (result-type (if (eq op '%hw-sat-interior)
                          (%hw-sat-interior-result-type arg-types location)
                          (%hw-op-result-type op arg-types location))))
    (log:debug "analyze-hw-op-expression: ~a ~a -> ~a" op arg-types result-type)
    (make-semantic-hw-op :op op :type result-type :args arg-nodes :source-location location)))


;;; ---------------------------------------------------------------------------
;;; Endeavour 173 — the four warp shuffles.
;;; ---------------------------------------------------------------------------
;;; The node itself is semantic-shuffle (src/semantic.lisp), which explains why these are not
;;; semantic-hw-ops.  Codegen is in src/codegen.lisp, the backward rules in src/autodiff.lisp.

(defparameter *shuffle-op-names*
  '(("SHUFFLE" . :idx) ("SHUFFLE-UP" . :up) ("SHUFFLE-DOWN" . :down) ("SHUFFLE-XOR" . :xor))
  "Crisp operator name -> shuffle op keyword.")

(defparameter *shuffle-value-types*
  '(int uint float long ulong double)
  "Scalar types a shuffle may move.  The 32-bit ones are one hardware instruction; the
   64-bit ones are decomposed into hi/lo halves by codegen (D9).")

(defun %shuffle-literal-integer (node)
  "The integer value of NODE if it is a compile-time integer literal, else NIL.
   (warp-size) folds to such a literal, so (shuffle v n (warp-size)) is accepted."
  (when (and (semantic-literal-p node)
             (integerp (semantic-literal-value node)))
    (semantic-literal-value node)))

(defun %shuffle-resolve-width (width-node op-name location)
  "Validates and returns the segment width for a shuffle (D4).  WIDTH-NODE may be NIL, in
   which case the width is the whole warp."
  (let ((warp (%173-warp-size)))
    (if (null width-node)
        warp
        (let ((w (%shuffle-literal-integer width-node)))
          (cond
            ((null w)
             (error 'crisp-compiler-error
                    :message (format nil "~a: the segment width must be a constant known at compile time. A lane-varying width is meaningless -- every lane has to agree which lanes it exchanges with -- and the power-of-two and not-wider-than-the-warp rules can only be checked statically"
                                     op-name)
                    :source-location location))
            ((or (<= w 0) (/= 0 (logand w (1- w))))
             (error 'crisp-compiler-error
                    :message (format nil "~a: the segment width must be a power of two, got ~a. The hardware divides the warp into ALIGNED blocks, so ~a has no lowering at all"
                                     op-name w w)
                    :source-location location))
            ((> w warp)
             (error 'crisp-compiler-error
                    :message (format nil "~a: a segment width of ~a is wider than the warp it segments (~a lanes under the active hardware profile). A segment cannot exceed the warp that contains it"
                                     op-name w warp)
                    :source-location location))
            (t w))))))

(defun %analyze-shuffle (expr env context location)
  "Analyzes (shuffle|shuffle-up|shuffle-down|shuffle-xor VALUE INDEX [WIDTH])."
  (let* ((op-name (symbol-name (first expr)))
         (op (cdr (assoc op-name *shuffle-op-names* :test #'string=)))
         (args (rest expr)))
    (unless (member (length args) '(2 3))
      (error 'crisp-compiler-error
             :message (format nil "~a expects <value> and <~a>, with an optional trailing width -- 2 or 3 arguments, got ~a"
                              op-name
                              (case op (:idx "target-lane") (:xor "lane-mask") (t "delta"))
                              (length args))
             :source-location location))
    (let* ((value-node (analyze-expression (first args) env context (append location '(1))))
           (index-node (analyze-expression (second args) env context (append location '(2))))
           (width-node (when (third args)
                         (analyze-expression (third args) env context (append location '(3)))))
           (value-type (get-single-value-type value-node))
           (width (%shuffle-resolve-width width-node op-name location)))
      (unless (member value-type *shuffle-value-types*)
        (error 'crisp-compiler-error
               :message (format nil "~a cannot move a value of type ~a. A shuffle exchanges a scalar register between lanes; the supported types are ~{~a~^, ~}"
                                op-name value-type *shuffle-value-types*)
               :source-location location))
      ;; D5 -- an xor mask that cannot stay inside its segment.  Checkable only when the mask
      ;; is a literal; a RUNTIME mask is the reduction idiom (it comes from dec-times-by-half+)
      ;; and is accepted.
      (when (eq op :xor)
        (let ((m (%shuffle-literal-integer index-node)))
          (when (and m (>= m width))
            (error 'crisp-compiler-error
                   :message (format nil "shuffle-xor: a lane-mask of ~a reaches outside its segment of ~a lanes. XOR by a mask SMALLER than the segment can never leave it, which is the only case with a meaning; ~a >= ~a asks to read a lane the segmentation forbids"
                                    m width m width)
                   :source-location location))))
      ;; D6 -- every lane must reach a warp collective.
      (%shuffle-check-not-divergent op-name location)
      (log:debug "173: ~a op=~a type=~a width=~a" op-name op value-type width)
      (make-semantic-shuffle :type value-type :op op :value value-node
                             :index index-node :width width
                             :source-location location))))


;; src/analysis/ops.lisp -- whole-function replacement of register-ops-analyzers
;; adding mod and rem registrations.
;;;; Endeavour 176 -- (type-min T), (type-max T), (type-infinity T): typed constants.  For floating-point
;;;; T, type-min / type-max are the FINITE extremes in every precision context (not C's FLT_MIN).

(defun %type-extreme-scalar-info (expr location)
  "Validate (type-min|type-max|type-infinity T) and return (values T category bits) for T's scalar
   type, where category is :signed-int, :unsigned-int or :float and bits its width.  Refuses, naming
   what the argument must be, when T is missing or not a numeric scalar type.
   Endeavour 240: T may be a type-function call, (type-max (unsigned-of int)); it is resolved first."
  (when (and (= (length expr) 2) (%240-call-form-p (second expr)))
    (setf expr (list (first expr) (resolve-type-accessor (second expr)))))
  (let* ((op-name (string-downcase (symbol-name (car expr))))
         (type-arg (second expr))
         (resolved (and (= (length expr) 2) (symbolp type-arg) (resolve-type-alias type-arg)))
         (ct (and (symbolp resolved) (gethash resolved *crisp-types*)))
         (category (and ct (crisp-type-category ct))))
    (unless (member category '(:signed-int :unsigned-int :float))
      (error 'crisp-compiler-error
             :message (format nil "~a: ~s is not a numeric scalar type.  (~a T) takes one integer or floating-point type -- int, uint, long, ulong, float, double and the like -- and gives a constant of that type."
                              op-name (if (= (length expr) 2) type-arg (rest expr)) op-name)
             :source-location location))
    (values resolved category (crisp-type-size ct))))

(defun %float-type-extreme (type-sym bits)
  "The largest FINITE value of floating-point type TYPE-SYM (BITS wide), as a Lisp float."
  (cond
    ((= bits 64) most-positive-double-float)
    ((= bits 32) most-positive-single-float)
    ;; 16-bit: the two formats differ, so tell them apart by name.
    ((string-equal (symbol-name type-sym) "BFLOAT16") 3.3895314e38) ; 0x7F7F
    (t 65504.0)))                                                    ; half, 0x7BFF

(defun %analyze-type-min (expr env context location)
  "Analyzer for (type-min T): the most negative value of numeric scalar type T, as a constant of type
   T.  For a floating-point T that is the most negative FINITE value (see the section header)."
  (declare (ignore env context))
  (multiple-value-bind (type-sym category bits) (%type-extreme-scalar-info expr location)
    (make-semantic-literal :value-type type-sym
                           :value (ecase category
                                    (:signed-int   (- (expt 2 (1- bits))))
                                    (:unsigned-int 0)
                                    (:float        (- (%float-type-extreme type-sym bits))))
                           :source-location location)))

(defun %analyze-type-max (expr env context location)
  "Analyzer for (type-max T): the most positive value of numeric scalar type T, as a constant of type
   T.  For a floating-point T that is the most positive FINITE value (see the section header)."
  (declare (ignore env context))
  (multiple-value-bind (type-sym category bits) (%type-extreme-scalar-info expr location)
    (make-semantic-literal :value-type type-sym
                           :value (ecase category
                                    (:signed-int   (1- (expt 2 (1- bits))))
                                    (:unsigned-int (1- (expt 2 bits)))
                                    (:float        (%float-type-extreme type-sym bits)))
                           :source-location location)))

(defun %analyze-type-infinity (expr env context location)
  "Analyzer for (type-infinity T): positive infinity, as a constant of floating-point type T.  Negate it
   for negative infinity.  Meaningful under :ieee precision; an integer T has no infinity and is
   refused."
  (declare (ignore env context))
  (multiple-value-bind (type-sym category bits) (%type-extreme-scalar-info expr location)
    (unless (eq category :float)
      (error 'crisp-compiler-error
             :message (format nil "type-infinity: ~(~a~) has no infinity -- only floating-point types do.  The largest ~(~a~) is (type-max ~(~a~))."
                              type-sym type-sym type-sym)
             :source-location location))
    (make-semantic-literal :value-type type-sym
                           :value (if (= bits 64)
                                      sb-ext:double-float-positive-infinity
                                      sb-ext:single-float-positive-infinity)
                           :source-location location)))

;;; ---------------------------------------------------------------------------------------------
;;; Endeavour 185 (math-ops): chapter 32 made real -- integer division (floor / ceil / round with
;;; quotient AND remainder in a multiple-value binding, D1; one-argument float -> int, D2), mod / rem as
;;; the Common Lisp pair, sqrt rsqrt abs clamp *!, the bit operations (ash with defined CL semantics, D3),
;;; tanh erf exp2.  Each is one semantic-hw-op (the endeavour-170 node), registered BY NAME under both
;;; packages from register-ops-analyzers.  See tests/spec/185-math-ops/math-ops.md.
;;; ---------------------------------------------------------------------------------------------

(defparameter *185-divmod-ops*
  '(("/" . :trunc) ("FLOOR" . :floor) ("CEIL" . :ceil) ("ROUND" . :round))
  "Crisp operator name -> integer division rounding mode (endeavour 185).")

(defun %185-int-category-p (type-name)
  "T when TYPE-NAME is a signed or unsigned integer SCALAR type."
  (multiple-value-bind (cat bits lanes) (%hw-type-parts type-name)
    (declare (ignore bits))
    (and (member cat '(:signed-int :unsigned-int)) (null lanes) t)))

(defun %185-float-category-p (type-name)
  "T when TYPE-NAME is a floating-point SCALAR type."
  (multiple-value-bind (cat bits lanes) (%hw-type-parts type-name)
    (declare (ignore bits))
    (and (eq cat :float) (null lanes) t)))

(defun %185-analyze-int-operands (op-name a-form b-form env context location)
  "Analyzes the two operands of integer division OP-NAME and returns (values a-node b-node type).
   Both must be the same integer scalar type; an integer LITERAL operand is coerced to the other
   operand's type (as mod does), since a literal is INT only because of how the reader spells it.
   Float operands are an error: two-argument floor / ceil / round are integer division."
  (let* ((cl-pkg (find-package :crisp-language))
         (a-node (analyze-expression a-form env context (append location '(1))))
         (b-node (analyze-expression b-form env context (append location '(2))))
         (a-type (get-single-value-type a-node))
         (b-type (get-single-value-type b-node)))
    (when (or (%185-float-category-p a-type) (%185-float-category-p b-type))
      (error 'crisp-compiler-error
             :message (format nil "Two-argument ~(~a~) is integer division (chapter 32/06), but got ~(~a~) and ~(~a~).  For a float quotient rounded to an integer, write (~(~a~) (/ a b))"
                              op-name a-type b-type (if (string= op-name "/") "truncate" op-name))
             :source-location location))
    (flet ((coerce-literal (form node to-type pos)
             (let ((fn (find-symbol (format nil "TO-~a" (symbol-name to-type)) cl-pkg)))
               (if (and (integerp form) fn)
                   (analyze-expression (list fn form) env context (append location (list pos)))
                   node))))
      (unless (eq a-type b-type)
        (cond ((integerp b-form) (setf b-node (coerce-literal b-form b-node a-type 2) b-type a-type))
              ((integerp a-form) (setf a-node (coerce-literal a-form a-node b-type 1) a-type b-type)))))
    (unless (and (%185-int-category-p a-type) (eq a-type b-type))
      (error 'crisp-compiler-error
             :message (format nil "~(~a~): both operands must be the same integer type; got ~(~a~) and ~(~a~)"
                              op-name a-type b-type)
             :source-location location))
    (values a-node b-node a-type)))

(defun analyze-rounding-division-expression (expr env context location)
  "Analyzes floor / ceil / round (endeavour 185, decision D2):
     (floor x)    float x -> int, rounded toward -infinity (ceil: +infinity; round: nearest, ties even);
                  an integer x is returned unchanged
     (floor a b)  integer division, chapter 32/06 -- the QUOTIENT here; the remainder is available
                  through a multiple-value binding (see %185-maybe-divmod-node)."
  (let* ((op-name (symbol-name (first expr)))
         (mode (cdr (assoc op-name *185-divmod-ops* :test #'string=)))
         (args (rest expr)))
    (case (length args)
      (1 (let* ((x-node (analyze-expression (first args) env context (append location '(1))))
                (x-type (get-single-value-type x-node)))
           (cond ((%185-int-category-p x-type) x-node)
                 ((%185-float-category-p x-type)
                  (make-semantic-hw-op :op (ecase mode (:floor '%185-fp-floor-int) (:ceil '%185-fp-ceil-int)
                                                  (:round '%185-fp-round-int))
                                       :type 'int :args (list x-node) :source-location location))
                 (t (error 'crisp-compiler-error
                           :message (format nil "(~(~a~) x): x must be a float or integer scalar; got ~(~a~)" op-name x-type)
                           :source-location location)))))
      (2 (multiple-value-bind (a-node b-node type)
             (%185-analyze-int-operands op-name (first args) (second args) env context location)
           (make-semantic-hw-op :op (ecase mode (:floor '%185-idiv-floor) (:ceil '%185-idiv-ceil)
                                           (:round '%185-idiv-round))
                                :type type :args (list a-node b-node) :source-location location)))
      (t (error 'crisp-compiler-error
                :message (format nil "~(~a~) takes one argument (float -> int) or two (integer division); got ~a"
                                 op-name (length args))
                :source-location location)))))

(defun %185-maybe-divmod-node (init-form binding-vars env context location)
  "D1: when a let binds TWO OR MORE variables to (/ a b), (floor a b), (ceil a b) or (round a b),
   returns the two-value quotient / remainder node; otherwise NIL (the caller analyzes INIT-FORM
   normally).  Float operands of / are refused here: float division has no second value."
  (when (and (> (length binding-vars) 1)
             (consp init-form) (symbolp (first init-form)) (= (length init-form) 3))
    (let ((mode (cdr (assoc (symbol-name (first init-form)) *185-divmod-ops* :test #'string=))))
      (when mode
        (multiple-value-bind (a-node b-node type)
            (%185-analyze-int-operands (symbol-name (first init-form)) (second init-form) (third init-form)
                                       env context location)
          (log:debug "%185-maybe-divmod-node: ~a ~a -> (~a ~a)" (first init-form) mode type type)
          (make-semantic-hw-op :op (ecase mode (:trunc '%185-idivmod-trunc) (:floor '%185-idivmod-floor)
                                          (:ceil '%185-idivmod-ceil) (:round '%185-idivmod-round))
                               :type (list type type) :args (list a-node b-node) :source-location location))))))

(defparameter *185-math-op-names* '("SQRT" "RSQRT" "ABS" "CLAMP" "*!" "TANH" "ERF" "EXP2")
  "Endeavour 185 P1: the math operator names analyzed by analyze-185-math-op.")

(defun %185-op-named-p (sym name)
  "T when SYM is a symbol whose name is NAME (any package)."
  (and (symbolp sym) (string= (symbol-name sym) name)))

(defun %185-crisp-sym (name)
  "The :crisp-language symbol NAME -- what the AD walk must emit so the backward source reads
   like user source."
  (intern name (find-package :crisp-language)))

(defun %185-coerce-literal-node (form node to-type env context location pos)
  "If FORM is a numeric literal whose node type is not TO-TYPE, re-analyze it as (TO-<TO-TYPE> FORM);
   otherwise return NODE.  A literal has no independent type worth defending."
  (let ((fn (and (numberp form) (symbolp to-type)
                 (find-symbol (format nil "TO-~a" (symbol-name to-type)) (find-package :crisp-language)))))
    (if (and fn (not (eq (get-single-value-type node) to-type)))
        (analyze-expression (list fn form) env context (append location (list pos)))
        node)))

(defun analyze-185-math-op (expr env context location)
  "Analyzes sqrt / rsqrt / abs / clamp / *! (endeavour 185 P1)."
  (let* ((name (symbol-name (first expr)))
         (args (rest expr))
         (want (cond ((member name '("SQRT" "RSQRT" "ABS" "TANH" "ERF" "EXP2") :test #'string=) 1)
                     ((string= name "CLAMP") 3)
                     (t 2))))
    (unless (= (length args) want)
      (error 'crisp-compiler-error
             :message (format nil "~(~a~) takes ~a argument~:p; got ~a" name want (length args))
             :source-location location))
    (if (string= name "*!")
        ;; D6: for the basic types (accum T) is T, so *! is *.
        (analyze-expression (list (%185-crisp-sym "*") (first args) (second args)) env context location)
        (let* ((nodes (loop for a in args for i from 1
                            collect (analyze-expression a env context (append location (list i)))))
               (x-type (get-single-value-type (first nodes))))
          (multiple-value-bind (cat bits lanes) (%hw-type-parts x-type)
            (cond
              ((member name '("SQRT" "RSQRT" "TANH" "ERF" "EXP2") :test #'string=)
               (unless (and (eq cat :float) (member bits '(32 64)) (null lanes))
                 (error 'crisp-compiler-error
                        :message (format nil "~(~a~): operand must be float or double; got ~(~a~).  Write (~(~a~) (to-float x)) for an integer."
                                         name x-type name)
                        :source-location location))
               (make-semantic-hw-op :op (cond ((string= name "SQRT") '%185-sqrt) ((string= name "RSQRT") '%185-rsqrt)
                                              ((string= name "TANH") '%185-tanh) ((string= name "ERF") '%185-erf)
                                              (t '%185-exp2))
                                    :type x-type :args nodes :source-location location))
              ((string= name "ABS")
               (unless (member cat '(:float :signed-int :unsigned-int))
                 (error 'crisp-compiler-error
                        :message (format nil "abs: operand must be numeric; got ~(~a~)" x-type)
                        :source-location location))
               (make-semantic-hw-op :op '%185-abs :type x-type :args nodes :source-location location))
              (t ; CLAMP
               (unless (member cat '(:float :signed-int :unsigned-int))
                 (error 'crisp-compiler-error
                        :message (format nil "clamp: x must be numeric; got ~(~a~)" x-type)
                        :source-location location))
               (let ((nodes (list (first nodes)
                                  (%185-coerce-literal-node (second args) (second nodes) x-type env context location 2)
                                  (%185-coerce-literal-node (third args) (third nodes) x-type env context location 3))))
                 (unless (every (lambda (n) (eq (get-single-value-type n) x-type)) (rest nodes))
                   (error 'crisp-compiler-error
                          :message (format nil "clamp: x, min-val and max-val must have the same type; got ~(~{~a~^, ~}~)"
                                           (mapcar #'get-single-value-type nodes))
                          :source-location location))
                 (make-semantic-hw-op :op '%185-clamp :type x-type :args nodes :source-location location)))))))))

(defparameter *185-bit-op-names* '("ASH" "LOGAND" "LOGIOR" "LOGXOR" "LOGNOT" "POPCOUNT")
  "Endeavour 185 P2: the integer bit operator names analyzed by analyze-185-bit-op.")

;;;; ----------------------------------------------------------------------
;;;; Endeavour 211 -- shift-left / shift-right / rotate-left / rotate-right
;;;; See tests/spec/211-shift-rotate/shift-rotate.md.
;;;; ----------------------------------------------------------------------

(defparameter *211-shift-op-names* '("SHIFT-LEFT" "SHIFT-RIGHT" "ROTATE-LEFT" "ROTATE-RIGHT")
  "Endeavour 211: the shift / rotate operators analyzed by analyze-211-shift-op.  Each takes (x count);
   the count is taken modulo x's width.")

(defun analyze-211-shift-op (expr env context location)
  "Analyzes (shift-left x n) / (shift-right x n) / (rotate-left x n) / (rotate-right x n) (endeavour 211).
   X is a scalar integer and fixes the result type; N may be any integer type (codegen converts it to X's
   type, which cannot change its low bits, so 'N mod width' is the same either way).  shift-right is
   logical for an unsigned X, arithmetic for a signed one."
  (let* ((name (symbol-name (first expr)))
         (args (rest expr)))
    (unless (= (length args) 2)
      (error 'crisp-compiler-error
             :message (format nil "~(~a~) takes 2 arguments (x count); got ~a" name (length args))
             :source-location location))
    (let* ((nodes (loop for a in args for i from 1
                        collect (analyze-expression a env context (append location (list i)))))
           (x-type (get-single-value-type (first nodes)))
           (n-type (get-single-value-type (second nodes))))
      (unless (%185-int-category-p x-type)
        (error 'crisp-compiler-error
               :message (format nil "~(~a~): operands must be integers (chapter 32/05); got ~(~a~)" name x-type)
               :source-location location))
      (unless (%185-int-category-p n-type)
        (error 'crisp-compiler-error
               :message (format nil "~(~a~): the count must be an integer; got ~(~a~)" name n-type)
               :source-location location))
      (log:debug "analyze-211-shift-op: ~a x=~a count=~a" name x-type n-type)
      (make-semantic-hw-op :op (cond ((string= name "SHIFT-LEFT") '%211-shift-left)
                                     ((string= name "SHIFT-RIGHT") '%211-shift-right)
                                     ((string= name "ROTATE-LEFT") '%211-rotate-left)
                                     (t '%211-rotate-right))
                           :type x-type :args nodes :source-location location))))

;;;; ----------------------------------------------------------------------
;;;; Endeavour 212 -- warp-ballot / warp-any / warp-all
;;;; See tests/spec/212-warp-vote/warp-vote.md.
;;;; ----------------------------------------------------------------------

(defparameter *212-vote-op-names*
  '(("WARP-BALLOT" . %212-warp-ballot) ("WARP-ANY?" . %212-warp-any) ("WARP-ALL?" . %212-warp-all))
  "Endeavour 212: the warp vote operators and the semantic-hw-op op each analyzes to.  Each takes one
   predicate (a condition, as for if: nonzero is true).  warp-ballot gives a uint mask, bit L set iff lane
   L's predicate holds; warp-any? / warp-all? give a 0 / 1 int, like a comparison.")

(defun analyze-212-vote-op (expr env context location)
  "Analyzes (warp-ballot pred) / (warp-any? pred) / (warp-all? pred) (endeavour 212).
   PRED is a condition under if's rule: a comparison, or any integer scalar read as nonzero-is-true (Crisp's
   comparisons are 0 / 1 ints).  A float is refused.  The vote is a warp collective, checked exactly as a
   shuffle is (%shuffle-check-not-divergent: every lane must reach it, and it is recorded for loop exits
   and call sites).  warp-ballot's uint holds 32 lanes, so a profile whose warp is wider is refused
   (Chris, 2026-11-10); on PTX the warp is 32 by architecture."
  (let* ((name (symbol-name (first expr)))
         (lname (string-downcase name))
         (op (cdr (assoc name *212-vote-op-names* :test #'string=)))
         (args (rest expr)))
    (unless (= (length args) 1)
      (error 'crisp-compiler-error
             :message (format nil "~a takes one argument, the predicate; got ~a.  There is no member-mask argument: a vote may only run where every lane of the warp reaches it, so the mask is always the whole warp."
                              lname (length args))
             :source-location location))
    (let* ((pred (analyze-expression (first args) env context (append location '(1))))
           (ptype (get-single-value-type pred)))
      (unless (or (%185-int-category-p ptype)
                  (and (symbolp ptype) (string-equal (symbol-name ptype) "BOOL")))
        (error 'crisp-compiler-error
               :message (format nil "~a: the predicate must be a condition -- a comparison, or an integer read as nonzero-is-true, as for if; got ~(~a~).  Write the comparison you mean, e.g. (> x 0.0)."
                                lname ptype)
               :source-location location))
      (when (and (eq op '%212-warp-ballot) (> (%173-warp-size) 32))
        (error 'crisp-compiler-error
               :message (format nil "warp-ballot: a warp of ~a lanes (the active hardware profile's :simd-width) does not fit the 32-bit mask warp-ballot returns -- a uint, bit L for lane L.  Crisp has no wider ballot until a target with such warps exists; warp-any? and warp-all? work at any width."
                                (%173-warp-size))
               :source-location location))
      (%shuffle-check-not-divergent lname location)
      (log:debug "analyze-212-vote-op: ~a pred-type=~a warp=~a" lname ptype (%173-warp-size))
      (make-semantic-hw-op :op op
                           :type (if (eq op '%212-warp-ballot) 'uint 'int)
                           :args (list pred)
                           :source-location location))))

(defun %185-register-math-op-analyzers ()
  "Registers analyze-185-math-op under every *185-math-op-names* name, in both :crisp-language
   and :crisp.compiler.  Called from register-ops-analyzers.
   Endeavour 211: also analyze-211-shift-op under every *211-shift-op-names* name.
   Endeavour 212: also analyze-212-vote-op under every *212-vote-op-names* name.
   Endeavour 225: also analyze-225-bit-reverse under OP-BIT-REVERSE, and analyze-225-const-table-ref
   under %225-CONST-TABLE-REF, and analyze-225-fft under FFT! / IFFT!."
  (let ((cl-pkg (find-package :crisp-language))
        (cc-pkg (find-package :crisp.compiler)))
    (dolist (name *185-math-op-names*)
      (setf (gethash (intern name cl-pkg) *expression-analyzers*) 'analyze-185-math-op)
      (setf (gethash (intern name cc-pkg) *expression-analyzers*) 'analyze-185-math-op))
    ;; P2: the integer bit operations
    (dolist (name *185-bit-op-names*)
      (setf (gethash (intern name cl-pkg) *expression-analyzers*) 'analyze-185-bit-op)
      (setf (gethash (intern name cc-pkg) *expression-analyzers*) 'analyze-185-bit-op))
    ;; Endeavour 211: shifts and rotates, count modulo the width
    (dolist (name *211-shift-op-names*)
      (setf (gethash (intern name cl-pkg) *expression-analyzers*) 'analyze-211-shift-op)
      (setf (gethash (intern name cc-pkg) *expression-analyzers*) 'analyze-211-shift-op))
    ;; Endeavour 212: the warp votes
    (dolist (entry *212-vote-op-names*)
      (setf (gethash (intern (car entry) cl-pkg) *expression-analyzers*) 'analyze-212-vote-op)
      (setf (gethash (intern (car entry) cc-pkg) *expression-analyzers*) 'analyze-212-vote-op))
    ;; Endeavour 225: op-bit-reverse
    (setf (gethash (intern "OP-BIT-REVERSE" cl-pkg) *expression-analyzers*) 'analyze-225-bit-reverse)
    (setf (gethash (intern "OP-BIT-REVERSE" cc-pkg) *expression-analyzers*) 'analyze-225-bit-reverse)
    ;; Endeavour 225: the internal compile-time constant table (fft!'s twiddles)
    (setf (gethash (intern "%225-CONST-TABLE-REF" cl-pkg) *expression-analyzers*) 'analyze-225-const-table-ref)
    (setf (gethash (intern "%225-CONST-TABLE-REF" cc-pkg) *expression-analyzers*) 'analyze-225-const-table-ref)
    ;; Endeavour 225 step 3: fft! / ifft!
    (dolist (nm '("FFT!" "IFFT!"))
      (setf (gethash (intern nm cl-pkg) *expression-analyzers*) 'analyze-225-fft)
      (setf (gethash (intern nm cc-pkg) *expression-analyzers*) 'analyze-225-fft))
    (setf (gethash (intern "%225-FFT-PLANAR!" cl-pkg) *expression-analyzers*) 'analyze-225-fft-planar)
    (setf (gethash (intern "%225-FFT-PLANAR!" cc-pkg) *expression-analyzers*) 'analyze-225-fft-planar))
  (%register-accum-analyzers))

(defun analyze-185-bit-op (expr env context location)
  "Analyzes ash / logand / logior / logxor / lognot / popcount (endeavour 185 P2)."
  (let* ((name (symbol-name (first expr)))
         (args (rest expr))
         (want (if (member name '("LOGNOT" "POPCOUNT") :test #'string=) 1 2)))
    (unless (= (length args) want)
      (error 'crisp-compiler-error
             :message (format nil "~(~a~) takes ~a argument~:p; got ~a" name want (length args))
             :source-location location))
    (let* ((nodes (loop for a in args for i from 1
                        collect (analyze-expression a env context (append location (list i)))))
           (x-type (get-single-value-type (first nodes))))
      (unless (%185-int-category-p x-type)
        (error 'crisp-compiler-error
               :message (format nil "~(~a~): operands must be integers (chapter 32/05); got ~(~a~)" name x-type)
               :source-location location))
      (cond
        ((string= name "ASH")
         ;; the count may be any integer type; codegen converts it to x's type
         (unless (%185-int-category-p (get-single-value-type (second nodes)))
           (error 'crisp-compiler-error
                  :message (format nil "ash: the count must be an integer; got ~(~a~)" (get-single-value-type (second nodes)))
                  :source-location location))
         (make-semantic-hw-op :op '%185-ash :type x-type :args nodes :source-location location))
        ((= want 1)
         (make-semantic-hw-op :op (if (string= name "LOGNOT") '%185-lognot '%185-popcount)
                              :type x-type :args nodes :source-location location))
        (t
         (let ((b (%185-coerce-literal-node (second args) (second nodes) x-type env context location 2)))
           (unless (eq (get-single-value-type b) x-type)
             (error 'crisp-compiler-error
                    :message (format nil "~(~a~): both operands must be the same integer type; got ~(~a~) and ~(~a~)"
                                     name x-type (get-single-value-type b))
                    :source-location location))
           (make-semantic-hw-op :op (cond ((string= name "LOGAND") '%185-logand)
                                          ((string= name "LOGIOR") '%185-logior)
                                          (t '%185-logxor))
                                :type x-type :args (list (first nodes) b) :source-location location)))))))

(defun %185-trunc-rem-expansion (expr env context location)
  "Endeavour 185: the pre-185 analyze-mod-expression body, kept for INTEGER rem.
   Analyzes (rem x y) as  Expands to (- x (* (/ x y) y)) with x and y bound
   to gensyms first, then delegates to analyze-expression.  Works for any
   numeric type via the standard +/-/*/ analyzers."
  (unless (= (length expr) 3)
    (error 'crisp-compiler-error
           :message (format nil "mod: expected (mod x y), got ~A arg(s)" (1- (length expr)))
           :source-location location))
  (let* ((x-form (second expr))
         (y-form (third expr))
         (cl-pkg (find-package :crisp-language))
         (let-sym (intern "LET" cl-pkg))
         (sub-sym (intern "-" cl-pkg))
         (mul-sym (intern "*" cl-pkg))
         (div-sym (intern "/" cl-pkg))
         (x-tmp (gensym "MOD-X"))
         (y-tmp (gensym "MOD-Y")))
    ;; Endeavor 146: make the docstring's promise true for a LITERAL divisor.
    ;;
    ;; The expansion below runs through the ordinary +/-/*/ analyzers, and those refuse an
    ;; unpromotable pair — get-promoted-type returns NIL for ULONG vs INT, deliberately, since
    ;; mixing signedness silently is worse than refusing.  A Lisp integer literal reads as INT,
    ;; so `(mod <ulong> 2)` died with
    ;;     Type mismatch for operator '/'. Cannot operate on ULONG and INT.
    ;; even though every operand the user wrote was consistent.  This is a FORWARD bug, not an
    ;; AD one: it reproduces in a plain kernel with no --differentiate (endeavour 146 found it
    ;; via 142/12, whose forward escapes it only because the ring index is unrolled at compile
    ;; time so the mod never reaches this analyzer).
    ;;
    ;; Coercing only a LITERAL keeps the language's strictness where it earns its keep: two
    ;; mismatched VARIABLES still error, because that is where a silent signedness change would
    ;; actually surprise someone.  A literal has no independent type worth defending — it is
    ;; INT only because that is how the reader spells it.
    (let* ((x-node (when (integerp y-form)
                     (analyze-expression x-form env context (append location '(1)))))
           (x-type (when x-node (get-single-value-type x-node)))
           ;; NB: `to-ulong` and friends are ANALYZER-handled forms, not Lisp functions, so
           ;; find-symbol is the right existence check here — an fboundp guard silently never
           ;; fires and the coercion does nothing.
           (coerce-fn (when (and x-type (symbolp x-type)
                                 (not (string= (symbol-name x-type) "INT")))
                        (find-symbol (format nil "TO-~A" (symbol-name x-type)) cl-pkg)))
           (y-form (if coerce-fn (list coerce-fn y-form) y-form))
           (expansion (list let-sym
                            (list (list x-tmp x-form)
                                  (list y-tmp y-form))
                            (list sub-sym x-tmp
                                  (list mul-sym (list div-sym x-tmp y-tmp) y-tmp)))))
      (analyze-expression expansion env context location))))

(defun %185-rem-or-mod (expr env context location mode)
  "Shared analyzer for (rem x y) / (mod x y), MODE :rem or :mod (endeavour 185)."
  (let ((name (if (eq mode :mod) "mod" "rem")))
    (unless (= (length expr) 3)
      (error 'crisp-compiler-error
             :message (format nil "~a: expected (~a x y), got ~a arg(s)" name name (1- (length expr)))
             :source-location location))
    (let* ((x-form (second expr)) (y-form (third expr))
           (x-node (analyze-expression x-form env context (append location '(1))))
           (x-type (get-single-value-type x-node)))
      (cond
        ((%185-float-category-p x-type)
         (let* ((y-node (%185-coerce-literal-node y-form (analyze-expression y-form env context (append location '(2)))
                                                  x-type env context location 2)))
           (unless (eq (get-single-value-type y-node) x-type)
             (error 'crisp-compiler-error
                    :message (format nil "~a: x and y must have the same type; got ~(~a~) and ~(~a~)"
                                     name x-type (get-single-value-type y-node))
                    :source-location location))
           (make-semantic-hw-op :op (if (eq mode :mod) '%185-fmod '%185-frem)
                                :type x-type :args (list x-node y-node) :source-location location)))
        ((eq mode :rem)
         (%185-trunc-rem-expansion expr env context location))
        (t
         ;; integer mod: the remainder of floor division (D1's binding gives both values)
         (let* ((cl-pkg (find-package :crisp-language))
                (q (gensym "MOD-Q")) (r (gensym "MOD-R")))
           (analyze-expression (list (intern "LET" cl-pkg)
                                     (list (list q r (list (intern "FLOOR" cl-pkg) x-form y-form)))
                                     r)
                               env context location)))))))

;;;; Endeavour 193: die and the log message.

(defparameter +193-die-id-forms+
  '((to-int (+ (get-workgroup-id 0)
               (* (get-num-groups 0)
                  (+ (get-workgroup-id 1)
                     (* (get-num-groups 1) (get-workgroup-id 2))))))
    (to-int (get-local-linear-id)))
  "Endeavour 193.  What the CAS winner writes into words 1 and 2 of the die record: the linear
   workgroup id and the linear local id.")

(defun analyze-die-expression (expr env context location)
  "Endeavour 193.  (die) or (die \"message\").  The message must be a compile-time string: the
   die record carries only a site id, which the metadata maps back to file, line and message.
   Marks the function being compiled as may-die (this is what --single-pass relies on, and what
   catches a die produced by a user macro).  Phase B: records the site's file and line, and
   carries the group/local id expressions as the call's argument nodes."
  (let ((args (rest expr)))
    (when (> (length args) 1)
      (error 'crisp-compiler-error
        :message (format nil "die takes at most one argument, a message, but was given ~d." (length args))
        :source-location location))
    (when (and args (not (stringp (first args))))
      (error 'crisp-compiler-error
        :message (format nil "die's message must be a compile-time string, not ~s.  The die record carries only a site id; the message is looked up in the metadata." (first args))
        :source-location location))
    (let ((fn (%193-current-function context))
          (site (%193-site-of expr)))
      (log:debug "193: analyzing die ~s in ~a at ~s (source ~s)" (first args) fn location site)
      (if fn
          (setf (gethash fn *may-die-functions*) t)
          (log:warn "193: die at ~s analysed outside any function" location))
      (setf (gethash location *die-messages*) (list (first args) (car site) (cdr site))))
    (make-semantic-call :name 'die
                        :type '(nil)
                        :args (let ((*in-dispatch-context* t))
                                (loop for f in +193-die-id-forms+
                                      for i from 1
                                      collect (analyze-expression f env context (append location (list i)))))
                        :signature (first (gethash 'die *function-table*))
                        :source-location location)))

(defun %193-log-kind (type)
  "Endeavour 193.  The log's decoding kind for a scalar Crisp TYPE, or NIL (not loggable)."
  (when (and type (symbolp type))
    (let ((n (symbol-name type)))
      (cond ((member n '("INT" "SHORT" "CHAR") :test #'string-equal) :int)
            ((member n '("UINT" "USHORT" "UCHAR" "BOOL" "BOOLEAN") :test #'string-equal) :uint)
            ((string-equal n "LONG") :long)
            ((string-equal n "ULONG") :ulong)
            ((string-equal n "FLOAT") :float)
            ((string-equal n "DOUBLE") :double)))))

(defun analyze-log-message-expression (expr env context location)
  "Endeavour 193.  (%193-log-message arg ...) -- what r-t-output expands to under --logging-output.
   Compile-time strings stay in the site table; every other argument must be a scalar, and is
   carried as an argument node after the two id nodes (the writer's group and local ids)."
  (let ((pieces '()) (value-nodes '())
        (site (%193-site-of expr)))
    (loop for a in (rest expr)
          for i from 1
          do (if (stringp a)
                 (push a pieces)
                 (let* ((node (analyze-expression a env context (append location (list i))))
                        (type (get-single-value-type node))
                        (kind (%193-log-kind type)))
                   (unless kind
                     (error 'crisp-compiler-error
                       :message (format nil "r-t-output: ~s has type ~s.  Each argument must be a scalar or a compile-time string." a type)
                       :source-location location))
                   (push kind pieces)
                   (push node value-nodes))))
    (setf (gethash location *193-log-messages*) (list (nreverse pieces) (car site) (cdr site)))
    (log:debug "193: log message at ~s (~a): ~s" location site (gethash location *193-log-messages*))
    (make-semantic-call :name '%193-log-message
                        :type '(nil)
                        :args (append (let ((*in-dispatch-context* t))
                                        (loop for f in +193-die-id-forms+
                                              for i from 1
                                              collect (analyze-expression f env context (append location (list :id i)))))
                                      (nreverse value-nodes))
                        :signature (first (gethash '%193-log-message *function-table*))
                        :source-location location)))

;;;; ----------------------------------------------------------------------
;;;; Endeavour 219 -- bool, true / false, not and to-bool
;;;; See tests/spec/219-bool-and-not/bool-and-not.md.
;;;; ----------------------------------------------------------------------

(defun %219-refuse-float-condition (node what location)
  "Endeavour 219 (D-219-2, BUG 164): a float is not a condition.  Errors when NODE's type is a float
   category; WHAT names the form for the message (\"if\", \"not\", ...)."
  (let* ((ty (get-single-value-type node))
         (ct (and (symbolp ty) (gethash (resolve-type-alias ty) *crisp-types*))))
    (when (and ct (eq (crisp-type-category ct) :float))
      (log:debug "219: refusing float ~a as the condition of ~a" ty what)
      (error 'crisp-compiler-error
             :message (format nil "A ~(~a~) is not a condition (in ~a).  Crisp reads only a bool or an integer as true/false; write the comparison you mean, e.g. (> x 0.0) or (!= x 0.0)."
                              ty what)
             :source-location location))))

(defun %219-truth-operand (expr env context location what)
  "Endeavour 219: analyzes the single operand of (WHAT x) -- not / to-bool -- as a truth value: a bool
   or an integer.  A literal NIL is false.  Returns (values node type)."
  (%require-arity expr 1 what location)
  (let* ((form (if (null (second expr)) 'false (second expr)))
         (node (analyze-expression form env context (append location '(1))))
         (ty (get-single-value-type node)))
    (%219-refuse-float-condition node what location)
    (let ((ct (and (symbolp ty) (gethash (resolve-type-alias ty) *crisp-types*))))
      (unless (and ct (member (crisp-type-category ct) '(:signed-int :unsigned-int)))
        (error 'crisp-type-error
               :message (format nil "~a takes a bool or an integer; got ~a." what ty)
               :source-location location)))
    (values node ty)))

(defun analyze-not-expression (expr env context location)
  "Endeavour 219: (not x) -- x is a bool or an integer read as nonzero-is-true; the result is a bool.
   It IS (= x 0) (D-219-4), reusing the comparison's node, codegen and zero gradient."
  (multiple-value-bind (node ty) (%219-truth-operand expr env context location "not")
    (log:debug "219: (not ~s) of type ~a analyzed as (= x 0)" (second expr) ty)
    (make-semantic-eq :type 'bool :left-arg node
                      :right-arg (make-semantic-literal :value-type ty :value 0 :source-location location)
                      :source-location location)))

(defun analyze-to-bool-expression (expr env context location)
  "Endeavour 219 (D-219-3): (to-bool x) -- the explicit int -> bool conversion, (!= x 0) typed bool.
   A float is refused like a float condition: write the comparison."
  (multiple-value-bind (node ty) (%219-truth-operand expr env context location "to-bool")
    (if (%bool-type-p ty)
        node
        (progn
          (log:debug "219: (to-bool ~s) of type ~a analyzed as (!= x 0)" (second expr) ty)
          (make-semantic-neq :type 'bool :left-arg node
                             :right-arg (make-semantic-literal :value-type ty :value 0 :source-location location)
                             :source-location location)))))

(defun register-bool-analyzers ()
  "Endeavour 219: registers NOT (CL:NOT -- :crisp-language imports it from CL) and TO-BOOL.
   Called at the end of register-ops-analyzers."
  (setf (gethash 'not *expression-analyzers*) 'analyze-not-expression)
  (setf (gethash 'to-bool *expression-analyzers*) 'analyze-to-bool-expression)
  (log:debug "219: registered not / to-bool analyzers"))

(defun register-ops-analyzers ()
  "Registers all expression analyzer functions.
Redefined for 082-atomics to add atomic RMW op analyzers.
Endeavor 109: adds mod / rem under both :crisp-language and :crisp.compiler.
Endeavour 228: the scans, scan-vec and the segmented reductions (register-228-scan-analyzers)."
  (def-expression-analyzer + analyze-add-expression)
  (def-expression-analyzer - analyze-sub-expression)
  (def-expression-analyzer * analyze-mul-expression)
  (def-expression-analyzer / analyze-div-expression)
  (def-expression-analyzer sin analyze-sin-expression)
  (def-expression-analyzer cos analyze-cos-expression)
  ;; Endeavor 128: transcendentals
  (def-expression-analyzer exp   analyze-exp-expression)
  (def-expression-analyzer log   analyze-log-expression)
  (def-expression-analyzer log2  analyze-log2-expression)
  (def-expression-analyzer tan   analyze-tan-expression)
  (def-expression-analyzer asin  analyze-asin-expression)
  (def-expression-analyzer acos  analyze-acos-expression)
  (def-expression-analyzer atan  analyze-atan-expression)
  (def-expression-analyzer pow   analyze-pow-expression)
  (def-expression-analyzer atan2 analyze-atan2-expression)
  ;; Endeavour 170: the hardware math ops (and the internal AD helper ops) all share one analyzer.
  (dolist (sym (append *hw-op-symbols* *hw-internal-op-symbols*))
    (setf (gethash sym *expression-analyzers*) 'analyze-hw-op-expression))
  ;; Endeavour 173: the four warp shuffles, under both :crisp-language and :crisp.compiler.
  ;; Not def-expression-analyzer, which quotes one literal operator symbol -- these must be
  ;; interned into both packages at run time (user source reads in :crisp-language, where an
  ;; unregistered spelling is silently minted as a fresh symbol rather than reported).
  (let ((cl-pkg (find-package :crisp-language))
        (cc-pkg (find-package :crisp.compiler)))
    (dolist (entry *shuffle-op-names*)
      (let ((sym-cl (intern (car entry) cl-pkg))
            (sym-cc (intern (car entry) cc-pkg)))
        (setf (gethash sym-cl *expression-analyzers*) '%analyze-shuffle)
        (unless (eq sym-cl sym-cc)
          (setf (gethash sym-cc *expression-analyzers*) '%analyze-shuffle)))))
  (def-expression-analyzer < analyze-lt-expression)
  (def-expression-analyzer > analyze-gt-expression)
  (def-expression-analyzer <= analyze-le-expression)
  (def-expression-analyzer >= analyze-ge-expression)
  (def-expression-analyzer = analyze-eq-expression)
  (def-expression-analyzer != analyze-neq-expression)

  ;; 082-atomics: register under crisp.compiler package symbols
  (def-expression-analyzer atomic-add!  analyze-atomic-add!-expression)
  (def-expression-analyzer atomic-sub!  analyze-atomic-sub!-expression)
  (def-expression-analyzer atomic-inc!  analyze-atomic-inc!-expression)
  (def-expression-analyzer atomic-dec!  analyze-atomic-dec!-expression)
  (def-expression-analyzer atomic-min!  analyze-atomic-min!-expression)
  (def-expression-analyzer atomic-max!  analyze-atomic-max!-expression)
  (def-expression-analyzer atomic-xchg! analyze-atomic-xchg!-expression)
  (def-expression-analyzer atomic-set!  analyze-atomic-set!-expression)

  ;; 082-atomics: also register under crisp-language package symbols.
  (let ((lang (find-package :crisp-language)))
    (when lang
      (dolist (pair '(("ATOMIC-ADD!"  analyze-atomic-add!-expression)
                      ("ATOMIC-SUB!"  analyze-atomic-sub!-expression)
                      ("ATOMIC-INC!"  analyze-atomic-inc!-expression)
                      ("ATOMIC-DEC!"  analyze-atomic-dec!-expression)
                      ("ATOMIC-MIN!"  analyze-atomic-min!-expression)
                      ("ATOMIC-MAX!"  analyze-atomic-max!-expression)
                      ("ATOMIC-XCHG!" analyze-atomic-xchg!-expression)
                      ("ATOMIC-SET!"  analyze-atomic-set!-expression)))
        (setf (gethash (intern (first pair) lang) *expression-analyzers*)
              (second pair)))))

  ;; 109: mod / rem.  Register under both packages.  In :crisp-language
  ;; these names are fresh symbols (the package :uses nothing).  In
  ;; :crisp.compiler they shadow cl:mod / cl:rem.
  (let ((cl-pkg (find-package :crisp-language))
        (cc-pkg (find-package :crisp.compiler)))
    (dolist (entry '(("MOD" . analyze-mod-expression)
                     ("REM" . analyze-rem-expression)))
      (let* ((name (car entry))
             (fn-name (cdr entry))
             (sym-cl (intern name cl-pkg))
             (sym-cc (intern name cc-pkg)))
        (setf (gethash sym-cl *expression-analyzers*) fn-name)
        (unless (eq sym-cl sym-cc)
          (setf (gethash sym-cc *expression-analyzers*) fn-name)))))

  (def-expression-analyzer to  analyze-value-cast-expression)
  (def-expression-analyzer as  analyze-generic-as-expression)
  (def-expression-analyzer as-bits analyze-bitcast-expression)
  (def-expression-analyzer inc! analyze-inc!-expression)
  (def-expression-analyzer dec! analyze-dec!-expression)

  ;; Register cast operators dynamically
  (log:info "Registering cast operators. *crisp-types* count: ~a" (hash-table-count *crisp-types*))
  (dolist (type-name (alexandria:hash-table-keys *crisp-types*))
    (when (symbolp type-name)
          (let* ((type-str (symbol-name type-name))
                 (pkg (symbol-package type-name))
                 (to-name (intern (concatenate 'string "TO-" type-str) pkg))
                 (as-name (intern (concatenate 'string "AS-" type-str) pkg)))
            (log:debug "Registering cast/bitcast: ~s / ~s" to-name as-name)
            (setf (gethash to-name *expression-analyzers*) #'analyze-cast-expression)
            (setf (gethash as-name *expression-analyzers*) #'analyze-cast-expression))))

  ;; Float-to-int
  (setf (gethash 'truncate *expression-analyzers*) #'analyze-truncate-expression)
  ;; Endeavour 185: floor / ceil / round are float -> int rounding (one argument) AND integer
  ;; division (two arguments); they were the cast analyzer, which ignored a second argument.
  (setf (gethash 'floor *expression-analyzers*) 'analyze-rounding-division-expression)
  (setf (gethash 'ceil *expression-analyzers*) 'analyze-rounding-division-expression)
  (setf (gethash 'round *expression-analyzers*) 'analyze-rounding-division-expression)
  ;; Endeavour 185 P1: sqrt / rsqrt / abs / clamp / *!, by name in both packages.
  (%185-register-math-op-analyzers)

  ;; ---- Endeavour 175: reductions, atomics, and the warp-collective check ----
  ;; Registered under BOTH packages by name, which is why none of these needed a
  ;; package.lisp change -- an analyzer is found by symbol name, not by an exported
  ;; symbol.  (The two WHEN-THREAD-IN-* macros DID need one: MACRO-FUNCTION is per
  ;; symbol, so those are exported from :crisp.compiler and imported into
  ;; :crisp-language rather than registered here.)
  ;;
  ;; MIN and MAX are in this list because Crisp had no scalar min/max at all; they are
  ;; not reductions, but they arrived with them.
  (let ((cc (find-package :crisp.compiler))
        (cl (find-package :crisp-language)))
    (dolist (pkg (list cc cl))
      (when pkg
        (dolist (pair '(
                        ("%WARP-COLLECTIVE-CHECK"    %analyze-warp-collective-check)
                        ("REDUCE-WARP"               %analyze-reduce-warp)
                        ("REDUCE-WORKGROUP"          %analyze-reduce-workgroup)
                        ("GRID-REDUCE-ATOMIC!"       %analyze-grid-reduce-atomic)
                        ("GRID-REDUCE-LAST-MAN!"     %analyze-grid-reduce-last-man)
                        ("GRID-REDUCE-SECOND-STAGE!" %analyze-grid-reduce-second-stage)
                        ("GRID-REDUCE-CAS!"          %analyze-grid-reduce-cas)
                        ("ATOMIC-CAS!"               analyze-atomic-cas!-expression)
                        ("%ATOMIC-CAS-OK!"           %analyze-atomic-cas-ok!-expression)
                        ("ATOMIC-BINOP!"             %analyze-atomic-binop!)
                        ("ATOMIC-OP!"                %analyze-atomic-op!)
                        ("MIN"                       %analyze-min-expression)
                        ("MAX"                       %analyze-max-expression)
                        ;; 176: typed constants for reduction identities (and anything else).
                        ("TYPE-MIN"                  %analyze-type-min)
                        ("TYPE-MAX"                  %analyze-type-max)
                        ("TYPE-INFINITY"             %analyze-type-infinity)
                        ;; 176 Phase 2b: the identity check a fused grid-reduce! expansion carries.
                        ("%CHECK-REDUCTION-IDENTITY" %analyze-check-reduction-identity)
                        ;; 178: the rank / element-type check a reduce-vec expansion carries.
                        ("%CHECK-REDUCE-VEC-ELEMENT" %analyze-check-reduce-vec-element)))
          (setf (gethash (intern (first pair) pkg) *expression-analyzers*)
                (second pair))))))
  ;; Endeavour 193: die and the log message (what r-t-output expands to under --logging-output).
  (setf (gethash 'die *expression-analyzers*) #'analyze-die-expression)
  (setf (gethash '%193-log-message *expression-analyzers*) #'analyze-log-message-expression)
  ;; Endeavour 195: atomic-load / atomic-store!.
  (register-195-atomic-access-analyzers)
  ;; Endeavour 219: not / to-bool.
  (register-bool-analyzers)
  ;; Endeavour 228: scan-warp, scan-workgroup, scan-vec, reduce-segments and the flags forms.
  (register-228-scan-analyzers))


;;;; ===========================================================================
;;;; Endeavour 175 — reductions and atomics: analyzers and expanders.
;;;; ===========================================================================

(defparameter *grid-atomic-operator-map*
  '(("+" . "ATOMIC-ADD!") ("MIN" . "ATOMIC-MIN!") ("MAX" . "ATOMIC-MAX!"))
  "Operators grid-reduce-atomic! accepts, and the native atomic each lowers to.  The hardware
   provides exactly these three; anything else has no single-instruction form.")

(defun %reduce-warp-check-active-threads (active-threads)
  "Refuses a LITERAL active-threads wider than the warp it reduces.  A runtime value is left
   alone -- same split as 173's D5 xor-mask rule, where a literal mask is checked and a runtime
   one is the reduction idiom.  The design doc calls this case undefined behaviour; there is no
   reason to leave it undefined when the value is right there at compile time, and a silently
   wrong sum is the worst of the available outcomes."
  (let ((warp (%173-warp-size)))
    (when (and (integerp active-threads) (> active-threads warp))
      (error 'crisp-compiler-error
             :message (format nil "reduce-warp: ~a active threads is wider than the warp it reduces (~a lanes under the active hardware profile). A warp reduction cannot reach beyond its own warp; to combine more threads than that, reduce within each warp and then across warps (reduce-workgroup)."
                              active-threads warp)
             :source-location nil))))

(defun %analyze-warp-collective-check (expr env context location)
  "Analyzer for (%warp-collective-check \"name\") -- runs D6 and emits nothing."
  (declare (ignore env context))
  (%shuffle-check-not-divergent (or (second expr) :|this warp collective|) location)
  (make-semantic-literal :value-type 'int :value 0 :source-location location))

(defun %175-apply-binop (fn a b)
  "The form applying binop FN to A and B.  A LITERAL #'op is inlined as a DIRECT call rather
   than emitted as (funcall #'op a b) -- two reasons, the second decisive:

     * a direct call is simply better code than an indirect one through a function value;
     * FUNCALL IS NOT DIFFERENTIABLE.  The AD walk refuses it (\"Function FUNCALL is not
       differentiable\"), so a reduction emitting funcall cannot be differentiated at all --
       whereas (+ a b) is differentiated by the ordinary arithmetic rules.

   A non-literal FN (a variable holding a function value) still goes through funcall and is
   still not differentiable; that is a genuine AD gap, not something this can paper over."
  (if (and (consp fn) (symbolp (car fn)) (string-equal (symbol-name (car fn)) "FUNCTION"))
      (list (second fn) a b)
      (list 'funcall fn a b)))

(defun %175-apply-unop (fn a)
  "The form applying unary FN to A.  A LITERAL #'op becomes a DIRECT call, for the same two
   reasons %175-apply-binop does it: a direct call is better code, and FUNCALL IS NOT
   DIFFERENTIABLE -- the AD walk refuses it outright."
  (if (and (consp fn) (symbolp (car fn)) (string-equal (symbol-name (car fn)) "FUNCTION"))
      (list (second fn) a)
      (list 'funcall fn a)))

(defun %reduce-warp-expand (expr)
  "Forward lowering of (reduce-warp FN VAR IDENTITY &optional ACTIVE-THREADS).
   A plain function rather than a macro: keeping the construct unexpanded is what lets the VJP
   registry see it (BUG 081)."
  (let* ((fn (second expr))
         (var (third expr))
         (identity (fourth expr))
         (active-threads (fifth expr))
         (s (gensym "RW-S")))
    (%reduce-warp-check-active-threads active-threads)
    `(progn
       (%warp-collective-check :reduce-warp)
       ,@(when active-threads
           (list `(set! ,var (if (< (to-int (warp-lane)) ,active-threads) ,var ,identity))))
       ;; Butterfly stride warp/2, resolved at ANALYSIS time to a literal: (warp-size) folds to a
       ;; UINT so `/` would reject the INT 2, and dec-times-by-half+ wants a provably uniform
       ;; limit, which a literal is by construction.
       (dec-times-by-half+ (,s ,(floor (%173-warp-size) 2))
         (set! ,var ,(%175-apply-binop fn `(shuffle-xor ,var ,s) var)))
       (compiler-no-op))))

;;;; Endeavour 176 Phases 1-3 -- grid-reduce! and the MULTI-VARIABLE reductions.
;;;;   grid-reduce! (a macro) rewrites into grid-reduce-atomic! / -cas! / -last-man! by :strategy.
;;;;   Shape decides the form: a clause list first is INDEPENDENT; #'f then a clause list is DEPENDENT.
;;;;   The FORWARD (analyzers + Pass-1 scanner, which see the same form) lowers both FUSED -- one sweep,
;;;;   one barrier sequence, one last-man election.  The AD path (ANF) SPLITS an independent call per
;;;;   clause so the existing VJPs apply; a dependent call is refused there (BUG 098).
;;;;   Design: tests/spec/176-reduce-multi/reduce-multi.md and the reductions excerpt.

(defparameter *176-grid-reduce-strategies*
  '((:atomic            "GRID-REDUCE-ATOMIC!"   (:local-scratch-vec :message))
    (:cas               "GRID-REDUCE-CAS!"      (:local-scratch-vec :message))
    (:last-man-standing "GRID-REDUCE-LAST-MAN!" (:local-scratch-vec :global-scratch-vec :atomic-counter
                                                 :election-flag-cell :message)))
  "Endeavour 176.  grid-reduce!'s strategies: the :strategy keyword, the construct it becomes, and the
   keys that construct accepts (:strategy itself is consumed by grid-reduce!).")

(defmacro grid-reduce! (&whole form &rest args)
  "(grid-reduce! fn var identity return-cell &key strategy message ...): a grid-wide reduction of VAR with
   binop FN and IDENTITY into RETURN-CELL.  Phase 1 is reduce-workgroup; Phase 2 is :strategy -- :atomic,
   :cas or :last-man-standing (the default).  Scratch is implicit unless passed.  See %grid-reduce!-expand."
  (declare (ignore args))
  (%grid-reduce!-expand form))

;;;; ===========================================================================
;;;; Endeavour 178 -- reduce-vec: a whole-vector grid reduction.
;;;;
;;;;   (reduce-vec fn vec identity out-cell &key strategy message
;;;;               local-scratch-vec global-scratch-vec atomic-counter election-flag-cell)
;;;;
;;;; Sugar over grid-reduce!: each thread folds its grid-stride share of VEC into a private
;;;; partial (seeded with IDENTITY, so a thread that owns no element contributes the identity),
;;;; and the partials go through grid-reduce! with the same :strategy and scratch keys.
;;;; ===========================================================================

(defun %reduce-vec-partial-name (vec out pkg)
  "Endeavour 178.  The DETERMINISTIC name of reduce-vec's per-thread partial, e.g. DATA-INTO-OUT.
   Deterministic, never a gensym, because the implicit scratch grid-reduce! allocates is named after
   the variable it reduces (%implicit-scratch-binding-name), and Pass 1 and Pass 2 must agree on that
   name.  Naming it after the vector AND the result cell keeps two reduce-vec calls in one kernel --
   a sum and a max of the same vector, say -- from sharing scratch, and names the buffers readably in
   the generated host code."
  (flet ((part (x default)
           (if (and x (symbolp x)) (symbol-name x) default)))
    (intern (format nil "~a-INTO-~a" (part vec "REDUCE-VEC") (part out "OUT")) pkg)))

(defun %reduce-vec-expand (form)
  "Endeavour 178.  The expansion of (reduce-vec FN VEC IDENTITY OUT-CELL &key STRATEGY ...):

     (let ((P IDENTITY))
       (%check-reduce-vec-element :reduce-vec VEC P)
       (loop-vector-stride VEC (I) (set! P (FN P (~ VEC I))))
       (grid-reduce! FN P IDENTITY OUT-CELL :strategy STRATEGY ...scratch keys...))

   A literal #'op is applied directly (%175-apply-binop), so the fold is differentiable.  Refuses a
   multi-variable call (out of scope), a missing argument, a non-literal or unknown strategy (there is
   no second stage: it needs a second kernel launch) and a key the strategy does not use -- naming
   reduce-vec rather than leaving grid-reduce! to name itself.  The default strategy is
   :last-man-standing, as for grid-reduce!.
   Endeavour 180: :unroll V is the loop's, not grid-reduce!'s -- it becomes (declare (unroll V)) at
   the head of the loop-vector-stride body, which validates V.  Without it the loop gets the
   loop-vector-stride stream default."
  (flet ((fail (fmt &rest args)
           (error 'crisp-compiler-error :message (apply #'format nil fmt args) :source-location nil)))
    (unless (eq (%reduction-call-shape form) :single)
      (fail "reduce-vec: reduces ONE vector with one function, (reduce-vec fn vec identity out-cell &key strategy).  To reduce several variables at once, fold them yourself in a loop-vector-stride and pass them to grid-reduce! with clauses."))
    (unless (>= (length form) 5)
      (fail "reduce-vec: expected (reduce-vec fn vec identity out-cell &key strategy message), got ~s." form))
    (destructuring-bind (fn vec identity out &rest all-keys) (rest form)
      (unless (evenp (length all-keys))
        (fail "reduce-vec: the keyword arguments ~s are not key/value pairs." all-keys))
      (let* ((unroll-given (loop for (k v) on all-keys by #'cddr thereis (and (eq k :unroll) (list v))))
             ;; Endeavour 180: :unroll belongs to the loop-vector-stride, never to grid-reduce!.
             (keys (loop for (k v) on all-keys by #'cddr unless (eq k :unroll) append (list k v)))
             (op (car form))
             (pkg (or (and (symbolp op) (symbol-package op)) (find-package :crisp-language)))
             (strategy-given (loop for (k v) on keys by #'cddr thereis (and (eq k :strategy) (list v))))
             (strategy (if strategy-given (first strategy-given) :last-man-standing))
             (entry nil))
        (unless (keywordp strategy)
          (fail "reduce-vec: :strategy ~s must be known at compile time -- write one of :atomic, :cas or :last-man-standing.  The strategy decides which construct the call becomes, so a value computed at run time cannot choose it." strategy))
        (setf entry (assoc strategy *176-grid-reduce-strategies*))
        (unless entry
          (fail "reduce-vec: unknown :strategy ~s.  The strategy must be one of :atomic, :cas or :last-man-standing (the default).  There is no second-stage strategy: it needs a second kernel launch, which one call cannot arrange." strategy))
        (loop for (k nil) on keys by #'cddr
              unless (or (eq k :strategy) (member k (third entry)))
                do (fail "reduce-vec: ~s is not used by :strategy ~s, which takes ~{~s~^, ~}." k strategy (third entry)))
        (let* ((p (%reduce-vec-partial-name vec out pkg))
               (i (intern (format nil "~a-I" (symbol-name p)) pkg))
               (expansion
                 `(let ((,p ,identity))
                    (%check-reduce-vec-element :reduce-vec ,vec ,p)
                    (loop-vector-stride ,vec (,i)
                      ,@(when unroll-given
                          `((,(intern "DECLARE" pkg) (,(intern "UNROLL" pkg) ,(first unroll-given)))))
                      (set! ,p ,(%175-apply-binop fn p `(~ ,vec ,i))))
                    (,(intern "GRID-REDUCE!" pkg) ,fn ,p ,identity ,out ,@keys))))
          (log:debug "178: ~s -> ~s" form expansion)
          expansion)))))


(defmacro reduce-vec (&whole form &rest args)
  "(reduce-vec fn vec identity out-cell &key strategy message ...): reduce every element of the rank-1
   VEC with binop FN and IDENTITY into OUT-CELL.  Each thread grid-strides VEC into a private partial;
   the partials go through grid-reduce! with :strategy (:atomic, :cas or :last-man-standing, the
   default) and the same optional scratch keys.  See %reduce-vec-expand."
  (declare (ignore args))
  (%reduce-vec-expand form))


(defun %analyze-check-reduce-vec-element (expr env context location)
  "Analyzer for (%check-reduce-vec-element OP-NAME VEC PARTIAL), which reduce-vec's expansion carries.
   VEC must be rank 1 (reduce-vec does not flatten matrices or tensors), and its element type must be
   the identity's -- the partial is seeded with the identity and folded with the elements, and the
   implicit scratch is typed from the identity, so a mismatch would reduce through mistyped memory.
   Emits nothing."
  (destructuring-bind (op-name vec partial) (rest expr)
    (let* ((vec-type (semantic-node-type (analyze-expression vec env context location)))
           (rank (%get-tensor-arity vec-type)))
      (log:debug "178: ~a over ~s : ~s (rank ~s)" op-name vec vec-type rank)
      (unless (eql rank 1)
        (error 'crisp-compiler-error
               :message (format nil "~(~a~): ~s must be a vector (a rank-1 tensor), but its type ~s ~a.  reduce-vec does not flatten matrices or tensors."
                                op-name vec vec-type
                                (if rank (format nil "has rank ~d" rank) "is not a tensor"))
               :source-location location))
      (let ((elem (resolve-type-alias (semantic-node-type
                                       (analyze-expression `(~ ,vec 0) env context location))))
            (ptype (resolve-type-alias (semantic-node-type
                                        (analyze-expression partial env context location)))))
        (unless (if (and (symbolp elem) (symbolp ptype))
                    (string-equal (symbol-name elem) (symbol-name ptype))
                    (equal elem ptype))
          (error 'crisp-compiler-error
                 :message (format nil "~(~a~): the elements of ~s are ~(~a~) but the identity is ~(~a~).  The identity must have the vector's element type -- write it as a ~(~a~)."
                                  op-name vec elem ptype elem)
                 :source-location location)))))
  (make-semantic-literal :value-type 'int :value 0 :source-location location))


(defun %function-form-p (x)
  "T when X is #'f, i.e. (function f)."
  (and (consp x) (symbolp (car x)) (string-equal (symbol-name (car x)) "FUNCTION")))

(defun %reduction-call-shape (form)
  "Endeavour 176.  :independent when FORM's first argument is a list of clauses; :dependent when it is
   #'f followed by a list of clauses; :single otherwise.  Decided by shape alone, so it works in every
   pass, before anything is analyzed."
  (let ((a1 (second form)) (a2 (third form)))
    (cond ((and (consp a1) (consp (car a1))) :independent)
          ((and (%function-form-p a1) (consp a2) (consp (car a2))) :dependent)
          (t :single))))

(defun %independent-reduction-form-p (form)
  "T when FORM is an independent reduce-warp / reduce-workgroup / grid-reduce! call."
  (and (consp form) (symbolp (car form))
       (assoc (symbol-name (car form)) *176-independent-forms* :test #'string-equal)
       (eq (%reduction-call-shape form) :independent)))

(defun %independent-reduction-expand (form)
  "Endeavour 176 Phase 2a.  An independent reduction FORM as a PROGN of single-variable calls of the same
   operator (same symbol, so same package), one per clause.  Validates first: each clause's shape and
   keys, the call's keys, and that no variable appears in two clauses.  The per-reduction arguments --
   reduce-warp's ACTIVE-THREADS, the call's :strategy / :message -- go to every single call."
  (let* ((op (car form))
         (name (symbol-name op))
         (spec (assoc name *176-independent-forms* :test #'string-equal))
         (min-len (second spec))
         (clause-keys (third spec))
         (call-keys (fourth spec))
         (op-name (string-downcase name))
         (clauses (second form))
         (rest (cddr form))
         (seen '()))
    (flet ((fail (fmt &rest args)
             (error 'crisp-compiler-error :message (apply #'format nil fmt args) :source-location nil)))
      ;; the call's own arguments after the clause list
      (if (string-equal name "REDUCE-WARP")
          (when (> (length rest) 1)
            (fail "~a: an independent call is (reduce-warp (clause ...) &optional active-threads); got extra arguments ~s." op-name (rest rest)))
          (progn
            (unless (evenp (length rest))
              (fail "~a: the call's keyword arguments ~s are not key/value pairs." op-name rest))
            (loop for (k nil) on rest by #'cddr
                  unless (member k call-keys)
                    do (fail "~a: ~s is not a key of an independent call, which takes ~{~s~^, ~}.~@[  (A shared :atomic-counter / :election-flag-cell comes with the fused lowering.)~]"
                             op-name k call-keys (member k '(:atomic-counter :election-flag-cell))))))
      (let ((singles
              (loop for clause in clauses
                    collect
                    (progn
                      (unless (and (consp clause) (>= (length clause) min-len)
                                   (evenp (- (length clause) min-len))
                                   (%function-form-p (first clause))
                                   (symbolp (second clause)) (second clause))
                        (fail "~a: malformed clause ~s.  An independent clause is (fn var identity~a~@[ &key ~{~(~s~)~^ ~}~])."
                              op-name clause (if (= min-len 4) " return-cell" "") clause-keys))
                      (let ((var (second clause)))
                        (when (member var seen)
                          (fail "~a: the variable ~a appears in more than one clause.  Each clause overwrites its variable with its own result, so a variable may be reduced by only one clause." op-name var))
                        (push var seen))
                      (loop for (k nil) on (nthcdr min-len clause) by #'cddr
                            unless (member k clause-keys)
                              do (fail "~a: unknown clause key ~s in ~s.  A clause takes ~:[no keys~;~:*~{~s~^, ~}~]." op-name k clause clause-keys))
                      `(,op ,@clause ,@rest)))))
        (log:debug "176: independent ~a -> ~d single calls" op-name (length singles))
        `(progn ,@singles)))))

(defparameter *176-independent-forms*
  '(("REDUCE-WARP"      3 ()                                       ())
    ("REDUCE-WORKGROUP" 3 (:return-vec :local-scratch-vec)          (:message))
    ("GRID-REDUCE!"     4 (:local-scratch-vec :global-scratch-vec)
                          (:strategy :message :atomic-counter :election-flag-cell)))
  "Endeavour 176.  For each construct with an independent form: the clause's positional length, the keys a
   clause may carry (per-variable resources), and the keys the call may carry (per-reduction).")

(defun %clause-key (clause min-len key)
  "The value of KEY among CLAUSE's keywords (after its MIN-LEN positional elements), or NIL."
  (loop for (k v) on (nthcdr min-len clause) by #'cddr when (eq k key) return v))

(defun %fused-reduce-warp-form (expr)
  "Endeavour 176 Phase 2b.  An independent reduce-warp as ONE butterfly: per iteration, every clause's
   variable is combined with its shuffle partner.  Same steps as %reduce-warp-expand, k variables at once;
   ACTIVE-THREADS applies to every clause (its lanes past the count take that clause's identity)."
  (%independent-reduction-expand expr)            ; validation only
  (let* ((clauses (second expr))
         (active-threads (third expr))
         (s (gensym "RW-S")))
    (%reduce-warp-check-active-threads active-threads)
    `(progn
       (%warp-collective-check :reduce-warp)
       ,@(when active-threads
           (loop for (nil var identity) in clauses
                 collect `(set! ,var (if (< (to-int (warp-lane)) ,active-threads) ,var ,identity))))
       (dec-times-by-half+ (,s ,(floor (%173-warp-size) 2))
         ,@(loop for (fn var) in clauses
                 collect `(set! ,var ,(%175-apply-binop fn `(shuffle-xor ,var ,s) var))))
       (compiler-no-op))))

(defun %fused-reduce-workgroup-form (expr &optional env context location)
  "Endeavour 176 Phase 2b.  An independent reduce-workgroup as ONE sweep: a fused warp reduction of every
   clause, one barrier, one halving loop that combines every clause's per-warp partials, one read-back,
   and one leader block for every :return-vec -- %reduce-workgroup-expand's steps, k variables at once.
   A clause without :local-scratch-vec gets implicit scratch typed from ITS identity (a LET around the
   whole form, deterministic names, so the Pass-1 scan and the analyzer see the same buffers).  With ENV
   (the analyzer) each implicitly-scratched clause's identity is also checked against its variable."
  (%independent-reduction-expand expr)            ; validation only
  (let* ((op (car expr))
         (clauses (second expr))
         (implicit '())
         (scratch
           (loop for clause in clauses
                 collect (destructuring-bind (fn var identity &rest keys) clause
                           (declare (ignore fn keys))
                           (or (%clause-key clause 3 :local-scratch-vec)
                               (let ((elem-type (%identity-scan-type identity)))
                                 (unless elem-type
                                   (error 'crisp-compiler-error
                                          :message (format nil "reduce-workgroup: cannot tell the type of the identity ~s before analysis, so Crisp cannot allocate the scratch memory for you.  Write the identity with a visible type -- 0.0, 0ul, (type-max int), (to-ulong x) -- or pass :local-scratch-vec in that clause yourself." identity)
                                          :source-location location))
                                 (when env
                                   (%check-identity-matches-variable "reduce-workgroup" var identity elem-type
                                                                     env context location))
                                 (let ((name (%implicit-scratch-binding-name var :local-scratch-vec)))
                                   (push (list name (%implicit-scratch-alloc-form :local-scratch-vec elem-type))
                                         implicit)
                                   name))))))
         (return-vecs (loop for clause in clauses collect (%clause-key clause 3 :return-vec)))
         (s (gensym "RWG-S")) (nw (gensym "RWG-NW")) (lid (gensym "RWG-LID"))
         (warp-op (intern "REDUCE-WARP" (or (symbol-package op) (find-package :crisp-language))))
         (body
           `(progn
              (,warp-op ,(loop for (fn var identity) in clauses collect (list fn var identity)))
              (when-thread-in-warp-is 0
                ,@(loop for (nil var) in clauses for sc in scratch
                        collect `(set! (~ ,sc (to-int (warp-id))) ,var)))
              (sync-workgroup)
              (let ((,nw (/ (get-local-linear-size) (to-ulong (warp-size))))
                    (,lid (to-int (get-local-linear-id))))
                (dec-times-by-half+ (,s (/ ,nw 2ul))
                  (when (< ,lid (to-int ,s))
                    ,@(loop for (fn) in clauses for sc in scratch
                            collect `(set! (~ ,sc ,lid)
                                           ,(%175-apply-binop fn `(~ ,sc ,lid) `(~ ,sc (+ ,lid (to-int ,s)))))))
                  (sync-workgroup))
                ,@(loop for (nil var) in clauses for sc in scratch
                        collect `(set! ,var (~ ,sc 0))))
              ,@(when (some #'identity return-vecs)
                  `((when-thread-in-group-is 0
                      ,@(loop for (nil var) in clauses for rv in return-vecs
                              when rv collect `(set! (~ ,rv (to-int (get-workgroup-id 0))) ,var)))))
              (compiler-no-op))))
    (if implicit `(let ,(nreverse implicit) ,body) body)))

(defun %analyze-check-reduction-identity (expr env context location)
  "Analyzer for (%check-reduction-identity OP-NAME VAR IDENTITY TYPE): the identity-vs-variable type check
   for a fused grid-reduce!, whose macro expansion has no environment to do it in.  Emits nothing."
  (destructuring-bind (op-name var identity type) (rest expr)
    (%check-identity-matches-variable op-name var identity type env context location))
  (make-semantic-literal :value-type 'int :value 0 :source-location location))

;; Endeavour 181 -- last-man's strided final sweep (tests/spec/181-last-man-sweep/).
(defun %181-strided-sweep-form (lid ng ls fold-at)
  "Endeavour 181.  Last-man's final sweep, run by every thread of the elected workgroup: thread LID folds
   partials LID, LID+LS, LID+2*LS, ... below NG into accumulator(s) the caller has bound to the IDENTITY,
   so one workgroup of LS threads covers any number of workgroups.  LID, NG and LS are symbols bound to
   ints.  FOLD-AT is called with the symbol holding the partial index P and returns a LIST of the forms
   that fold partial P in (spliced into the guarding WHEN).

   A COUNTED loop over ceil(NG/LS) strides with a closed-form index -- not a loop-carried P -- keeps the
   AD pass out of it (compare BUG 103/105), and the trip count is uniform (NG and LS are the same in
   every thread), hence dotimes+.  The fold order is fixed by (NG, LS) alone, so last-man stays
   reproducible.

   The first partial is folded by the loop like every other, NOT read into the accumulator before it as
   the pre-181 one-pass sweep did.  Seeding with (if (< lid ng) (~ gv lid) identity) and then looping
   compiled to correct LLVM IR (checked at -O3) that BMG executed wrongly: the seed was dropped, in some
   specs and not others depending on unrelated code shape, while the loop's own folds were never wrong.
   Same signature as BUG 030 (IGC).  See tests/spec/181-last-man-sweep/last-man-sweep.md, D2."
  (let ((k (gensym "LM-K"))
        (p (gensym "LM-P")))
    `(dotimes+ (,k (/ (+ ,ng (- ,ls 1)) ,ls))
       (let ((,p (+ ,lid (* ,k ,ls))))
         (when (< ,p ,ng)
           ,@(funcall fold-at p))))))

(defun %grid-reduce-refuse (fmt &rest args)
  "Signals a grid-reduce! compile error whose message is FMT applied to ARGS."
  (error 'crisp-compiler-error :message (apply #'format nil fmt args) :source-location nil))

(defun %fused-grid-reduce-check-keys (strategy rest clauses)
  "Refuses a :strategy that is not a compile-time keyword or not one of :atomic / :cas /
   :last-man-standing, then any call-level key in REST or clause-level key in CLAUSES that STRATEGY
   does not use."
  (unless (keywordp strategy)
    (%grid-reduce-refuse "grid-reduce!: :strategy ~s must be known at compile time -- write one of :atomic, :cas or :last-man-standing.  The strategy decides which construct the call becomes, so a value computed at run time cannot choose it." strategy))
  (unless (member strategy '(:atomic :cas :last-man-standing))
    (%grid-reduce-refuse "grid-reduce!: unknown :strategy ~s.  The strategy must be one of :atomic, :cas or :last-man-standing (the default).  For a two-kernel reduction use grid-reduce-second-stage! in the second kernel." strategy))
  ;; keys the strategy does not use -- call level, then clause level
  (let ((call-ok (if (eq strategy :last-man-standing)
                     '(:strategy :message :atomic-counter :election-flag-cell)
                     '(:strategy :message)))
        (clause-ok (if (eq strategy :last-man-standing)
                       '(:local-scratch-vec :global-scratch-vec)
                       '(:local-scratch-vec))))
    (loop for (k nil) on rest by #'cddr
          unless (member k call-ok)
            do (%grid-reduce-refuse "grid-reduce!: ~s is not used by :strategy ~s, which takes ~{~s~^, ~}." k strategy call-ok))
    (dolist (clause clauses)
      (loop for (k nil) on (nthcdr 4 clause) by #'cddr
            unless (member k clause-ok)
              do (%grid-reduce-refuse "grid-reduce!: ~s is not used by :strategy ~s, which takes ~{~s~^, ~} per clause." k strategy clause-ok)))))

(defun %fused-grid-reduce-atomic-form (strategy clauses rwg)
  ":atomic / :cas -- ONE fused workgroup reduction of every clause, then one leader thread applying each
   clause's hardware atomic (:atomic) or CAS loop (:cas) to its return cell.  :atomic refuses an operator
   with no native atomic."
  (when (eq strategy :atomic)
    (dolist (clause clauses)
      (unless (%grid-atomic-op-name (first clause))
        (%grid-reduce-refuse "grid-reduce-atomic!: ~s has no native hardware atomic, so there is no instruction for phase 2 to emit.  Only +, min and max qualify -- the hardware provides exactly those.  For an arbitrary commutative operator use grid-reduce-cas! (a CAS loop; no extra memory, high contention) or grid-reduce-last-man! (a global scratch buffer; no contention)." (first clause)))))
  ;; 179: :atomic / :cas combine INTO each clause's return cell -- record that it needs
  ;; the identity before every launch.
  (dolist (clause clauses)
    (%note-reduction-launch-init "grid-reduce!" (fourth clause) (third clause)))
  `(progn
     (,rwg ,(loop for clause in clauses
                  collect (destructuring-bind (fn var identity out &rest keys) clause
                            (declare (ignore out))
                            `(,fn ,var ,identity ,@keys))))
     (when-thread-in-group-is 0
       ,@(loop for (fn var nil out) in clauses
               collect (if (eq strategy :atomic)
                           `(,(intern (%grid-atomic-op-name fn) (find-package :crisp.compiler)) (~ ,out 0) ,var)
                           `(atomic-binop! (~ ,out 0) ,fn ,var))))
     (compiler-no-op)))

(defun %last-workgroup-ticket-form (counter flag total-groups)
  "Endeavour 227.  The 'last workgroup standing' ticket, run by thread 0 of each workgroup: draw a ticket
   from the global COUNTER cell and set the local FLAG cell to 1u when it is the last one, TOTAL-GROUPS
   minus 1 (a uint form), else 0u.  atomic-add! yields the value BEFORE the addition, so exactly one
   workgroup in the grid draws TOTAL-GROUPS - 1 (verified on hardware, not assumed).  Shared by
   grid-reduce!'s three last-man lowerings and when-is-last-workgroup -- one copy of the subtle part."
  `(set! (~ ,flag)
         (if (= (atomic-add! (~ ,counter) 1u)
                (- ,total-groups 1u))
             1u 0u)))

(defun %fused-grid-reduce-last-man-form (clauses rest rwg)
  ":last-man-standing -- every workgroup's partial written, ONE ticket from ONE counter, ONE election
   flag, and the last workgroup's ONE fused strided sweep writing every return cell.  Scratch the call
   leaves out is allocated implicitly (see SUPPLY)."
  (let ((lets '()) (checks '())
        (v1 (second (first clauses))))
    (labels ((supply (given var identity key)
               ;; GIVEN scratch, or an implicit LET binding with a deterministic name, typed from
               ;; IDENTITY (the counter and flag are always uint)
               (or given
                   (let ((elem-type (if (member key '(:atomic-counter :election-flag-cell))
                                        'uint
                                        (%identity-scan-type identity))))
                     (unless elem-type
                       (%grid-reduce-refuse "grid-reduce!: cannot tell the type of the identity ~s before analysis, so Crisp cannot allocate the scratch memory for you.  Write the identity with a visible type -- 0.0, 0ul, (type-max int), (to-ulong x) -- or pass that clause's scratch yourself." identity))
                     (let ((name (%implicit-scratch-binding-name var key)))
                       (push (list name (%implicit-scratch-alloc-form key elem-type)) lets)
                       (unless (member key '(:atomic-counter :election-flag-cell))
                         (pushnew `(%check-reduction-identity "grid-reduce!" ,var ,identity ,elem-type)
                                  checks :test #'equal))
                       name)))))
      (let* ((svs (loop for c in clauses
                        collect (supply (%clause-key c 4 :local-scratch-vec) (second c) (third c) :local-scratch-vec)))
             (gvs (loop for c in clauses
                        collect (supply (%clause-key c 4 :global-scratch-vec) (second c) (third c) :global-scratch-vec)))
             (ctr (supply (getf rest :atomic-counter) v1 nil :atomic-counter))
             (flag (supply (getf rest :election-flag-cell) v1 nil :election-flag-cell))
             (lid (gensym "LM-LID"))
             (ng (gensym "LM-NG"))
             (ls (gensym "LM-LS"))
             (vals (loop repeat (length clauses) collect (gensym "LM-VAL")))
             (body
               `(progn
                  ,@(reverse checks)
                  ;; 181: one partial per workgroup in EVERY clause's buffer (the sweep is strided,
                  ;; so the local size no longer caps the group count)
                  ,@(loop for gv in (remove-duplicates gvs)
                          collect `(r-t-assert-0 (<= (get-num-groups 0) (length~ ,gv))
                                                 "grid-reduce!: a last-man :global-scratch-vec has fewer elements than there are workgroups; it needs one per workgroup (:match-num-workgroups)."))
                  ;; Phase 1 -- ONE fused workgroup reduction of every clause
                  (,rwg ,(loop for c in clauses for sv in svs
                               collect `(,(first c) ,(second c) ,(third c) :local-scratch-vec ,sv)))
                  ;; every partial written, then ONE ticket, ONE election
                  ;; 183: thread 0's program order is the RELEASE -- every partial stored, ONE fence, ONE ticket
                  (when-thread-in-group-is 0
                    ,@(loop for c in clauses for gv in gvs
                            collect `(set! (~ ,gv (to-int (get-workgroup-id 0))) ,(second c)))
                    (mem-fence)
                    ,(%last-workgroup-ticket-form ctr flag '(to-uint (get-num-groups 0))))
                  (sync-workgroup)
                  ;; the LAST workgroup sweeps every clause's partials in ONE fused reduction
                  (when+ (= (~ ,flag) 1u)
                    ;; 183: the ACQUIRE half of publish-then-signal -- every thread of the elected workgroup
                    ;; fences once before reading the partials other workgroups published.
                    (mem-fence)
                    (let ((,lid (to-int (get-local-linear-id)))
                          (,ng  (to-int (get-num-groups 0)))
                          (,ls  (to-int (get-local-linear-size))))
                      (let ,(loop for c in clauses for val in vals
                                  collect `(,val ,(third c)))
                        ;; 181: fold every partial, strided, every clause in one loop
                        ,(%181-strided-sweep-form
                          lid ng ls
                          (lambda (p)
                            (loop for c in clauses for gv in gvs for val in vals
                                  collect `(set! ,val ,(%175-apply-binop (first c) val `(~ ,gv ,p))))))
                        (,rwg ,(loop for c in clauses for sv in svs for val in vals
                                     collect `(,(first c) ,val ,(third c) :local-scratch-vec ,sv)))
                        (when-thread-in-group-is 0
                          ,@(loop for c in clauses for val in vals
                                  collect `(set! (~ ,(fourth c) 0) ,val))
                          ;; 179: put the ticket counter back for the next launch.  Safe here: every workgroup
                          ;; has already drawn its ticket -- that is how this one knows it is last.
                          (set! (~ ,ctr) 0u)))))
                  (compiler-no-op))))
        (if lets `(let ,(nreverse lets) ,body) body)))))

(defun %fused-grid-reduce-form (form)
  "Endeavour 176 Phase 2b.  An independent grid-reduce!, lowered with its work done once for all clauses.
   Phase 1 is ONE independent reduce-workgroup (itself fused).  Phase 2 by :strategy --
     :atomic / :cas          one leader block applying each clause's atomic / CAS to its return cell;
     :last-man-standing      every partial written, ONE ticket from ONE counter, ONE election flag, and
                             the last workgroup's ONE fused sweep writing every return cell.
   Scratch a clause or the call leaves out is implicit (typed from each identity; the shared counter and
   flag are uint and named after the first clause's variable).  Refuses an unknown strategy, a key the
   strategy does not use, and (for :atomic) an operator with no hardware atomic -- each with the message
   the single-variable form gives."
  (%independent-reduction-expand form)            ; clause shape, clause keys, duplicates, call keys
  (let* ((op (car form))
         (pkg (or (symbol-package op) (find-package :crisp-language)))
         (clauses (second form))
         (rest (cddr form))
         (strategy-given (loop for (k v) on rest by #'cddr thereis (and (eq k :strategy) (list v))))
         (strategy (if strategy-given (first strategy-given) :last-man-standing))
         (rwg (intern "REDUCE-WORKGROUP" pkg)))
    (%fused-grid-reduce-check-keys strategy rest clauses)
    (ecase strategy
      ((:atomic :cas) (%fused-grid-reduce-atomic-form strategy clauses rwg))
      (:last-man-standing (%fused-grid-reduce-last-man-form clauses rest rwg)))))

(defun %independent-reduction-split-for-ad (form)
  "Endeavour 176 Phase 2b.  The AD path's view of an independent call: the Phase-2a per-clause SPLIT, so the
   backward walk meets only single forms with their own VJPs.  A shared :atomic-counter /
   :election-flag-cell is DROPPED here -- the split runs one election per clause, and elections must not
   share a counter; each single then gets its own implicit one."
  (let ((rest (loop for (k v) on (cddr form) by #'cddr
                    unless (member k '(:atomic-counter :election-flag-cell)) append (list k v))))
    (%independent-reduction-expand (list* (car form) (second form)
                                          (if (string-equal (symbol-name (car form)) "REDUCE-WARP")
                                              (cddr form)
                                              rest)))))

(defparameter *176-dependent-forms*
  ;; name           min-clause-length  clause keys                               call keys
  '(("REDUCE-WARP"      2 ()                                       ())
    ("REDUCE-WORKGROUP" 2 (:return-vec :local-scratch-vec)          (:message))
    ("GRID-REDUCE!"     3 (:local-scratch-vec :global-scratch-vec)
                          (:strategy :message :atomic-counter :election-flag-cell)))
  "Endeavour 176.  For each construct with a dependent form: the clause's positional length (var identity,
   plus return-cell at grid level), the keys a clause may carry, and the keys the call may carry.")

(defun %dependent-reduction-form-p (form)
  "T when FORM is a dependent reduce-warp / reduce-workgroup / grid-reduce! call."
  (and (consp form) (symbolp (car form))
       (assoc (symbol-name (car form)) *176-dependent-forms* :test #'string-equal)
       (eq (%reduction-call-shape form) :dependent)))

(defun %dependent-reduction-validate (form)
  "Endeavour 176 Phase 3.  Validate a dependent call FORM: the call's own arguments, each clause's shape and
   keys, and that no variable appears in two clauses.  Returns the clause list."
  (let* ((op (car form))
         (name (symbol-name op))
         (spec (assoc name *176-dependent-forms* :test #'string-equal))
         (min-len (second spec))
         (clause-keys (third spec))
         (call-keys (fourth spec))
         (op-name (string-downcase name))
         (clauses (third form))
         (rest (cdddr form))
         (seen '()))
    (flet ((fail (fmt &rest args)
             (error 'crisp-compiler-error :message (apply #'format nil fmt args) :source-location nil)))
      (if (string-equal name "REDUCE-WARP")
          (when (> (length rest) 1)
            (fail "~a: a dependent call is (reduce-warp combiner (clause ...) &optional active-threads); got extra arguments ~s." op-name (rest rest)))
          (progn
            (unless (evenp (length rest))
              (fail "~a: the call's keyword arguments ~s are not key/value pairs." op-name rest))
            (loop for (k nil) on rest by #'cddr
                  unless (member k call-keys)
                    do (fail "~a: ~s is not a key of a dependent call, which takes ~{~s~^, ~}." op-name k call-keys))))
      (dolist (clause clauses)
        (unless (and (consp clause) (>= (length clause) min-len)
                     (evenp (- (length clause) min-len))
                     (symbolp (first clause)) (first clause))
          (fail "~a: malformed clause ~s.  A dependent clause is (var identity~a~@[ &key ~{~(~s~)~^ ~}~])."
                op-name clause (if (= min-len 3) " return-cell" "") clause-keys))
        (let ((var (first clause)))
          (when (member var seen)
            (fail "~a: the variable ~a appears in more than one clause.  Each clause names one value of the state, so a variable may appear only once." op-name var))
          (push var seen))
        (loop for (k nil) on (nthcdr min-len clause) by #'cddr
              unless (member k clause-keys)
                do (fail "~a: unknown clause key ~s in ~s.  A clause takes ~:[no keys~;~:*~{~s~^, ~}~]." op-name k clause clause-keys)))
      clauses)))

(defun %combiner-call (combiner args)
  "The form calling COMBINER on ARGS: a direct call for a literal #'f (better code, and FUNCALL is not
   differentiable), else FUNCALL -- as %175-apply-binop does for the two-argument case."
  (if (%function-form-p combiner)
      (cons (second combiner) args)
      (list* 'funcall combiner args)))

(defun %check-dependent-combiner (op-name combiner clauses env context location)
  "Endeavour 176 Phase 3.  A literal #'COMBINER must have a signature #'(T1..Tk T1..Tk => T1..Tk) where Ti is
   the type of clause i's variable -- state A then state B, each in clause order.  Refused otherwise,
   showing the signature the clauses need and the one(s) the combiner has.  An unknown function is left
   for the ordinary call analysis to report."
  (when (%function-form-p combiner)
    (let* ((fname (second combiner))
           (sigs (gethash fname *function-table*))
           (norm (lambda (ty) (let ((r (resolve-type-alias ty))) (if (symbolp r) (symbol-name r) r))))
           (var-types (mapcar (lambda (c)
                                (resolve-type-alias
                                 (semantic-node-type (analyze-expression (first c) env context location))))
                              clauses))
           (want-params (append var-types var-types)))
      (when sigs
        (unless (find-if (lambda (sig)
                           (let ((ps (mapcar #'parameter-def-type (function-signature-parameters sig)))
                                 (rs (remove nil (function-signature-return-types sig))))
                             (and (= (length ps) (length want-params))
                                  (= (length rs) (length var-types))
                                  (every (lambda (a b) (equal (funcall norm a) (funcall norm b))) ps want-params)
                                  (every (lambda (a b) (equal (funcall norm a) (funcall norm b))) rs var-types))))
                         sigs)
          (error 'crisp-compiler-error
                 :message (format nil "~a: the combiner must be #'(~{~(~a~)~^ ~} ~{~(~a~)~^ ~} => ~{~(~a~)~^ ~}) to reduce these clauses -- two states, A then B, each in clause order -- but ~(~a~) is ~{#'(~{~(~a~)~^ ~} => ~{~(~a~)~^ ~})~^ or ~}."
                                  op-name var-types var-types var-types fname
                                  (mapcar (lambda (sig)
                                            (list (mapcar #'parameter-def-type (function-signature-parameters sig))
                                                  (remove nil (function-signature-return-types sig))))
                                          sigs))
                 :source-location location)))))
  ;; Endeavour 177: then the combiner's reduction-vjp, if it declares one -- on the FORWARD pass.
  (%check-reduction-vjp op-name combiner clauses env context location))

(defun %fused-reduce-warp-dependent-form (expr)
  "Endeavour 176 Phase 3.  A dependent reduce-warp as one butterfly: per iteration, every variable is
   shuffled, then the combiner is called ONCE with (partner's state, own state) and its k results replace
   the state.  ACTIVE-THREADS gives lanes past the count the IDENTITY STATE."
  (let* ((combiner (second expr))
         (clauses (%dependent-reduction-validate expr))
         (active-threads (fourth expr))
         (s (gensym "RWD-S"))
         (others (loop repeat (length clauses) collect (gensym "RWD-OTHER")))
         (news (loop repeat (length clauses) collect (gensym "RWD-NEW"))))
    (%reduce-warp-check-active-threads active-threads)
    `(progn
       (%warp-collective-check :reduce-warp)
       ,@(when active-threads
           (loop for (var identity) in clauses
                 collect `(set! ,var (if (< (to-int (warp-lane)) ,active-threads) ,var ,identity))))
       (dec-times-by-half+ (,s ,(floor (%173-warp-size) 2))
         (let ,(loop for (var) in clauses for o in others collect `(,o (shuffle-xor ,var ,s)))
           (let ((,@news ,(%combiner-call combiner (append others (mapcar #'first clauses)))))
             ,@(loop for (var) in clauses for n in news collect `(set! ,var ,n)))))
       (compiler-no-op))))

(defun %fused-reduce-workgroup-dependent-form (expr &optional env context location)
  "Endeavour 176 Phase 3.  A dependent reduce-workgroup: a dependent reduce-warp, every variable's per-warp
   partial written to its own scratch, one barrier, one halving loop whose step calls the combiner ONCE on
   (own partials, partner partials), one read-back, one leader block for every :return-vec.  Implicit
   scratch per clause is typed from its identity (with ENV, also checked against the variable)."
  (let* ((op (car expr))
         (combiner (second expr))
         (clauses (%dependent-reduction-validate expr))
         (implicit '())
         (scratch
           (loop for clause in clauses
                 collect (destructuring-bind (var identity &rest keys) clause
                           (declare (ignore keys))
                           (or (%clause-key clause 2 :local-scratch-vec)
                               (let ((elem-type (%identity-scan-type identity)))
                                 (unless elem-type
                                   (error 'crisp-compiler-error
                                          :message (format nil "reduce-workgroup: cannot tell the type of the identity ~s before analysis, so Crisp cannot allocate the scratch memory for you.  Write the identity with a visible type -- 0.0, 0ul, (type-max int), (to-ulong x) -- or pass :local-scratch-vec in that clause yourself." identity)
                                          :source-location location))
                                 (when env
                                   (%check-identity-matches-variable "reduce-workgroup" var identity elem-type
                                                                     env context location))
                                 (let ((name (%implicit-scratch-binding-name var :local-scratch-vec)))
                                   (push (list name (%implicit-scratch-alloc-form :local-scratch-vec elem-type))
                                         implicit)
                                   name))))))
         (return-vecs (loop for clause in clauses collect (%clause-key clause 2 :return-vec)))
         (s (gensym "RWGD-S")) (nw (gensym "RWGD-NW")) (lid (gensym "RWGD-LID"))
         (news (loop repeat (length clauses) collect (gensym "RWGD-NEW")))
         (warp-op (intern "REDUCE-WARP" (or (symbol-package op) (find-package :crisp-language))))
         (body
           `(progn
              (,warp-op ,combiner ,(loop for (var identity) in clauses collect (list var identity)))
              (when-thread-in-warp-is 0
                ,@(loop for (var) in clauses for sc in scratch
                        collect `(set! (~ ,sc (to-int (warp-id))) ,var)))
              (sync-workgroup)
              (let ((,nw (/ (get-local-linear-size) (to-ulong (warp-size))))
                    (,lid (to-int (get-local-linear-id))))
                (dec-times-by-half+ (,s (/ ,nw 2ul))
                  (when (< ,lid (to-int ,s))
                    (let ((,@news ,(%combiner-call combiner
                                                   (append (loop for sc in scratch collect `(~ ,sc ,lid))
                                                           (loop for sc in scratch
                                                                 collect `(~ ,sc (+ ,lid (to-int ,s))))))))
                      ,@(loop for sc in scratch for n in news collect `(set! (~ ,sc ,lid) ,n))))
                  (sync-workgroup))
                ,@(loop for (var) in clauses for sc in scratch
                        collect `(set! ,var (~ ,sc 0))))
              ,@(when (some #'identity return-vecs)
                  `((when-thread-in-group-is 0
                      ,@(loop for (var) in clauses for rv in return-vecs
                              when rv collect `(set! (~ ,rv (to-int (get-workgroup-id 0))) ,var)))))
              (compiler-no-op))))
    (if implicit `(let ,(nreverse implicit) ,body) body)))

(defun %fused-grid-reduce-dependent-form (form)
  "Endeavour 176 Phase 3.  A dependent grid-reduce!: :last-man-standing only (:atomic and :cas commit one
   word at a time, so they cannot keep a state together -- a Crisp limitation; packing a small state into
   one 64-bit CAS is possible in principle).  Phase 1 is a dependent reduce-workgroup; every variable's
   partial is written, ONE ticket from ONE counter decides the last workgroup, which runs a dependent
   reduce-workgroup over the partials and writes every return cell.  Scratch left out is implicit."
  (let* ((op (car form))
         (pkg (or (symbol-package op) (find-package :crisp-language)))
         (combiner (second form))
         (clauses (%dependent-reduction-validate form))
         (rest (cdddr form))
         (strategy-given (loop for (k v) on rest by #'cddr thereis (and (eq k :strategy) (list v))))
         (strategy (if strategy-given (first strategy-given) :last-man-standing))
         (rwg (intern "REDUCE-WORKGROUP" pkg))
         (lets '()) (checks '())
         (v1 (first (first clauses))))
    (flet ((fail (fmt &rest args)
             (error 'crisp-compiler-error :message (apply #'format nil fmt args) :source-location nil)))
      (unless (keywordp strategy)
        (fail "grid-reduce!: :strategy ~s must be known at compile time -- write :last-man-standing (the only strategy a dependent reduction allows)." strategy))
      (unless (eq strategy :last-man-standing)
        (fail "grid-reduce!: a dependent reduction works only with :last-man-standing, not ~s.  :atomic and :cas commit one word at a time, so they cannot keep a state's values together (a Crisp limitation: packing a small state into one 64-bit CAS is possible in principle, but Crisp does not do it)." strategy))
      (labels ((supply (given var identity key)
                 (or given
                     (let ((elem-type (if (member key '(:atomic-counter :election-flag-cell))
                                          'uint
                                          (%identity-scan-type identity))))
                       (unless elem-type
                         (fail "grid-reduce!: cannot tell the type of the identity ~s before analysis, so Crisp cannot allocate the scratch memory for you.  Write the identity with a visible type -- 0.0, 0ul, (type-max int), (to-ulong x) -- or pass that clause's scratch yourself." identity))
                       (let ((name (%implicit-scratch-binding-name var key)))
                         (push (list name (%implicit-scratch-alloc-form key elem-type)) lets)
                         (unless (member key '(:atomic-counter :election-flag-cell))
                           (pushnew `(%check-reduction-identity "grid-reduce!" ,var ,identity ,elem-type)
                                    checks :test #'equal))
                         name)))))
        (let* ((svs (loop for c in clauses
                          collect (supply (%clause-key c 3 :local-scratch-vec) (first c) (second c) :local-scratch-vec)))
               (gvs (loop for c in clauses
                          collect (supply (%clause-key c 3 :global-scratch-vec) (first c) (second c) :global-scratch-vec)))
               (ctr (supply (getf rest :atomic-counter) v1 nil :atomic-counter))
               (flag (supply (getf rest :election-flag-cell) v1 nil :election-flag-cell))
               (lid (gensym "LMD-LID"))
               (ng (gensym "LMD-NG"))
               (ls (gensym "LMD-LS"))
               (vals (loop repeat (length clauses) collect (gensym "LMD-VAL")))
               (news (loop repeat (length clauses) collect (gensym "LMD-NEW")))
               (body
                 `(progn
                    ,@(reverse checks)
                    ;; 181: one partial per workgroup in EVERY clause's buffer (the sweep is strided,
                    ;; so the local size no longer caps the group count)
                    ,@(loop for gv in (remove-duplicates gvs)
                            collect `(r-t-assert-0 (<= (get-num-groups 0) (length~ ,gv))
                                                   "grid-reduce!: a last-man :global-scratch-vec has fewer elements than there are workgroups; it needs one per workgroup (:match-num-workgroups)."))
                    (,rwg ,combiner ,(loop for c in clauses for sv in svs
                                           collect `(,(first c) ,(second c) :local-scratch-vec ,sv)))
                    ;; 183: thread 0's program order is the RELEASE -- every partial stored, ONE fence, ONE ticket
                    (when-thread-in-group-is 0
                      ,@(loop for c in clauses for gv in gvs
                              collect `(set! (~ ,gv (to-int (get-workgroup-id 0))) ,(first c)))
                      (mem-fence)
                      ,(%last-workgroup-ticket-form ctr flag '(to-uint (get-num-groups 0))))
                    (sync-workgroup)
                    (when+ (= (~ ,flag) 1u)
                      ;; 183: the ACQUIRE half of publish-then-signal -- every thread of the elected workgroup
                      ;; fences once before reading the partials other workgroups published.
                      (mem-fence)
                      (let ((,lid (to-int (get-local-linear-id)))
                            (,ng  (to-int (get-num-groups 0)))
                            (,ls  (to-int (get-local-linear-size))))
                        (let ,(loop for c in clauses for val in vals
                                    collect `(,val ,(second c)))
                          ;; 181: fold every partial, strided -- ONE combiner call per partial index,
                          ;; carrying every variable of the state together
                          ,(%181-strided-sweep-form
                            lid ng ls
                            (lambda (p)
                              (list
                               `(let ((,@news ,(%combiner-call combiner
                                                              (append vals
                                                                      (loop for gv in gvs collect `(~ ,gv ,p))))))
                                  ,@(loop for val in vals for n in news collect `(set! ,val ,n))))))
                          (,rwg ,combiner ,(loop for c in clauses for sv in svs for val in vals
                                                 collect `(,val ,(second c) :local-scratch-vec ,sv)))
                          (when-thread-in-group-is 0
                            ,@(loop for c in clauses for val in vals
                                    collect `(set! (~ ,(third c) 0) ,val))
                            ;; 179: put the ticket counter back for the next launch.  Safe here: every workgroup
                            ;; has already drawn its ticket -- that is how this one knows it is last.
                            (set! (~ ,ctr) 0u)))))
                    (compiler-no-op))))
          (if lets `(let ,(nreverse lets) ,body) body))))))

(defvar *reduction-vjps* (make-hash-table :test 'equal)
  "Endeavour 177.  Combiner name (a string) -> the function symbol its (declare (reduction-vjp f))
   names.  Kept current by REGISTER-FUNCTION-SIGNATURE, which every def-function passes through: a
   redefinition WITHOUT the declaration removes the entry, so in-process runs never see a stale one.")

(defun %declared-reduction-vjp (form)
  "Endeavour 177.  The function symbol a (def-function name params . body) FORM declares as its
   (reduction-vjp f), or NIL.  Declarations are matched by symbol NAME (either package)."
  (loop for f in (cdddr form)
        while (and (consp f) (symbolp (car f)) (string-equal (symbol-name (car f)) "DECLARE"))
        do (loop for d in (rest f)
                 when (and (consp d) (symbolp (car d))
                           (string-equal (symbol-name (car d)) "REDUCTION-VJP"))
                   do (return-from %declared-reduction-vjp (second d)))))

(defun %dependent-reduction-vjp (form)
  "Endeavour 177.  The reduction-vjp declared on the combiner of the dependent reduction FORM, or NIL --
   also NIL when the combiner is not a literal #'f (a function VALUE has no declaration to find)."
  (let ((comb (second form)))
    (and (consp comb) (symbolp (car comb)) (string-equal (symbol-name (car comb)) "FUNCTION")
         (symbolp (second comb))
         (gethash (symbol-name (second comb)) *reduction-vjps*))))

(defparameter *177-differentiable-dependent-forms* '("REDUCE-WARP" "REDUCE-WORKGROUP")
  "Endeavour 177.  The dependent reductions whose backward is implemented.")

(defun %reduction-vjp-adjoint-type (ty)
  "Endeavour 177.  The adjoint type of a clause variable of type TY, as the AD walk gives it: DOUBLE for a
   double, FLOAT for every other scalar -- integers included (endeavour 177 Phase 0: a local's adjoint is
   float whatever its type).  The double case follows the rule but has no measured spec yet."
  (let ((r (resolve-type-alias ty)))
    (if (and (symbolp r) (string-equal (symbol-name r) "DOUBLE"))
        r
        (intern "FLOAT" (find-package :crisp.compiler)))))

(defun %check-reduction-vjp (op-name combiner clauses env context location)
  "Endeavour 177.  If the literal #'COMBINER declares (reduction-vjp F), F must exist with the signature
   #'(T1..Tk T1..Tk A1..Ak => A1..Ak) -- own state, result state, result adjoint => own adjoint -- where Ti
   is clause i's variable type and Ai its adjoint type (%reduction-vjp-adjoint-type).  Refused otherwise,
   showing the signature it must have."
  (when (%function-form-p combiner)
    (let* ((fname (second combiner))
           (vjp (gethash (symbol-name fname) *reduction-vjps*)))
      (when vjp
        (let* ((sigs (gethash vjp *function-table*))
               (norm (lambda (ty) (let ((r (resolve-type-alias ty))) (if (symbolp r) (symbol-name r) r))))
               (var-types (mapcar (lambda (c)
                                    (resolve-type-alias
                                     (semantic-node-type (analyze-expression (first c) env context location))))
                                  clauses))
               (adj-types (mapcar #'%reduction-vjp-adjoint-type var-types))
               (want-params (append var-types var-types adj-types)))
          (log:debug "177: checking reduction-vjp ~a of ~a against ~a => ~a" vjp fname want-params adj-types)
          (unless sigs
            (error 'crisp-compiler-error
                   :message (format nil "~a: the combiner ~(~a~) declares (reduction-vjp ~(~a~)), but ~(~a~) is not a defined function"
                                    op-name fname vjp vjp)
                   :source-location location))
          (unless (find-if (lambda (sig)
                             (let ((ps (mapcar #'parameter-def-type (function-signature-parameters sig)))
                                   (rs (remove nil (function-signature-return-types sig))))
                               (and (= (length ps) (length want-params))
                                    (= (length rs) (length adj-types))
                                    (every (lambda (a b) (equal (funcall norm a) (funcall norm b))) ps want-params)
                                    (every (lambda (a b) (equal (funcall norm a) (funcall norm b))) rs adj-types))))
                           sigs)
            (error 'crisp-compiler-error
                   :message (format nil "~a: the reduction-vjp must be #'(~{~(~a~)~^ ~}  ~{~(~a~)~^ ~}  ~{~(~a~)~^ ~} => ~{~(~a~)~^ ~}) for these clauses -- own state, result state, result adjoint => own adjoint (an integer component's adjoint is float).  ~(~a~) is declared ~{~(~s~)~^ or ~}"
                                    op-name var-types var-types adj-types adj-types vjp
                                    (mapcar (lambda (sig)
                                              (list (mapcar #'parameter-def-type (function-signature-parameters sig))
                                                    (remove nil (function-signature-return-types sig))))
                                            sigs))
                   :source-location location)))))))

(defun %refuse-dependent-autodiff (form)
  "BUG 098 / endeavour 177.  The AD path meets a dependent reduction it cannot differentiate: refuse
   LOUDLY, naming what would make it differentiable.  (KEEP \"not differentiable yet\": 176/errors/11
   and 177/errors/02 match on it.)"
  (let ((comb (second form))
        (implemented (member (symbol-name (car form)) *177-differentiable-dependent-forms*
                             :test #'string-equal)))
    (error 'crisp-compiler-error
           :message
           (cond
            ((not implemented)
              (format nil "~(~a~): a dependent reduction is not differentiable yet at this level (BUG 102) -- ~{~(~a~)~^ and ~} are, through the combiner's reduction-vjp.  Reduce within the workgroup first, or use an independent form"
                      (car form) *177-differentiable-dependent-forms*))
            (t
              (format nil "~(~a~): this dependent reduction is not differentiable yet -- its variables interact inside the combiner ~s, which declares no local VJP.  Add (declare (reduction-vjp f)) to the combiner, where f takes (own state, result state, result adjoint) and returns this thread's adjoint"
                      (car form) comb)))
           :source-location nil)))

(macrolet ((def-warp-scanners ()
             `(progn
                ,@(loop for pkg in '(:crisp.compiler :crisp-language)
                        collect `(defmethod scan-operator ((op (eql (intern "REDUCE-WARP" (find-package ,pkg)))) args)
                                   (let ((expr (cons op args)))
                                     (cond
                                       ((%independent-reduction-form-p expr)
                                        (scan-form (ignore-errors (%fused-reduce-warp-form expr))))
                                       ((%dependent-reduction-form-p expr)
                                        (scan-form (ignore-errors (%fused-reduce-warp-dependent-form expr))))
                                       (t (call-next-method)))))))))
  (def-warp-scanners))

(defun %grid-reduce!-expand (form)
  "Endeavour 176.  The expansion of grid-reduce!.  An INDEPENDENT call (a clause list) becomes a PROGN of
   single grid-reduce! calls (%independent-reduction-expand); the dependent form is refused until Phase 3.
   A single call (grid-reduce! FN VAR IDENTITY RETURN-CELL &key STRATEGY ...) becomes the construct STRATEGY
   names, minus :strategy -- refusing a missing argument, a non-literal or unknown strategy, and a key the
   chosen construct does not take.  The target is interned in the CALL's package, because the reductions
   are distinct symbols in :crisp-language and :crisp.compiler (each registered in both)."
  (case (%reduction-call-shape form)
    (:independent (return-from %grid-reduce!-expand (%fused-grid-reduce-form form)))      ; 176 Phase 2b
    (:dependent   (return-from %grid-reduce!-expand (%fused-grid-reduce-dependent-form form))))   ; 176 Phase 3
  (let ((op (first form)))
    (unless (>= (length form) 5)
      (error 'crisp-compiler-error
             :message (format nil "grid-reduce!: expected (grid-reduce! fn var identity return-cell &key strategy message), got ~s." form)
             :source-location nil))
    (destructuring-bind (fn var identity out &rest keys) (rest form)
      (unless (evenp (length keys))
        (error 'crisp-compiler-error
               :message (format nil "grid-reduce!: the keyword arguments ~s are not key/value pairs." keys)
               :source-location nil))
      (let* ((strategy-given (loop for (k v) on keys by #'cddr thereis (and (eq k :strategy) (list v))))
             (strategy (if strategy-given (first strategy-given) :last-man-standing))
             (entry nil))
        (unless (keywordp strategy)
          (error 'crisp-compiler-error
                 :message (format nil "grid-reduce!: :strategy ~s must be known at compile time -- write one of :atomic, :cas or :last-man-standing.  The strategy decides which construct the call becomes, so a value computed at run time cannot choose it." strategy)
                 :source-location nil))
        (setf entry (assoc strategy *176-grid-reduce-strategies*))
        (unless entry
          (error 'crisp-compiler-error
                 :message (format nil "grid-reduce!: unknown :strategy ~s.  The strategy must be one of :atomic, :cas or :last-man-standing (the default).  For a two-kernel reduction use grid-reduce-second-stage! in the second kernel." strategy)
                 :source-location nil))
        (let ((pass-through '()))
          (loop for (k v) on keys by #'cddr
                unless (eq k :strategy)
                  do (unless (member k (third entry))
                       (error 'crisp-compiler-error
                              :message (format nil "grid-reduce!: ~s is not used by :strategy ~s, which takes ~{~s~^, ~}." k strategy (third entry))
                              :source-location nil))
                     (push v pass-through) (push k pass-through))
          (let ((target (intern (second entry) (or (and (symbolp op) (symbol-package op))
                                                   (find-package :crisp-language)))))
            (log:debug "176: ~s -> ~s" form (list* target fn var identity out pass-through))
            `(,target ,fn ,var ,identity ,out ,@pass-through)))))))

(defun %194-reduced-variables (expr)
  "Endeavour 194: the variables a reduce-warp form EXPR leaves reduced -- VAR for a single call, the
   second element of each clause for an independent one.  A dependent call returns NIL (not inferred)."
  (cl:case (%reduction-call-shape expr)
    (:single (and (symbolp (third expr)) (list (third expr))))
    (:independent (loop for clause in (second expr)
                        when (and (consp clause) (symbolp (second clause)))
                          collect (second clause)))
    (t nil)))

(defun %analyze-reduce-warp (expr env context location)
  "Analyzer for reduce-warp -- expands and delegates.  176: an independent call is lowered fused
   (%fused-reduce-warp-form); a dependent call has its combiner checked against the clauses and is lowered
   fused (%fused-reduce-warp-dependent-form).  Every dependent form reaches this analyzer, so the
   combiner check covers reduce-workgroup and grid-reduce! too.
   Endeavour 194 (D3): after the butterfly every lane of the warp holds the same value, so each reduced
   variable is :warp-uniform afterwards -- :uniform stays :uniform.  reduce-warp is itself refused in
   lane-divergent code, so the butterfly always completes."
  (let ((%194-node
         (progn
             (case (%reduction-call-shape expr)
               (:independent (analyze-expression (%fused-reduce-warp-form expr) env context location))
               (:dependent
                (%check-dependent-combiner "reduce-warp" (second expr) (%dependent-reduction-validate expr)
                                           env context location)
                (analyze-expression (%fused-reduce-warp-dependent-form expr) env context location))
               (t (analyze-expression (%reduce-warp-expand expr) env context location))))))
    (dolist (v (%194-reduced-variables expr))
      (let ((pd (find-variable-in-env v env)))
        (when (and pd (not (eq (parameter-def-uniformity pd) :uniform)))
          (log:debug "194: ~a is :warp-uniform after reduce-warp" v)
          (setf (parameter-def-uniformity pd) :warp-uniform))))
    %194-node))

(defun %reduce-workgroup-expand (expr)
  "The forward lowering of (reduce-workgroup FN VAR IDENTITY &key ...).  A plain function, not a
   macro: as a macro this expanded inside anf-transform and the backward walk never saw the
   construct.  The analyzer below calls it; the VJP registry sees the unexpanded form."
  (let* ((fn        (second expr))
         (var       (third expr))
         (identity  (fourth expr))
         (keys      (cddddr expr))
         (scratch   (getf keys :local-scratch-vec))
         (return-vec (getf keys :return-vec))
         (s   (gensym "RWG-S"))
         (nw  (gensym "RWG-NW"))
         (lid (gensym "RWG-LID")))
    (unless scratch
      (error 'crisp-compiler-error
             :message "reduce-workgroup: :local-scratch-vec is required in this build.  Auto-generating it needs VAR's element type at analysis time, which Crisp cannot yet supply.  Pass e.g. (make-scratch-vector float :match-num-warps-per-workgroup)."
             :source-location nil))
    `(progn
       ;; Phase 1 -- each warp reduces itself; every lane then holds its warp's partial.
       (reduce-warp ,fn ,var ,identity)
       (when-thread-in-warp-is 0
         (set! (~ ,scratch (to-int (warp-id))) ,var))
       (sync-workgroup)
       ;; Phase 2 -- halving sweep over the per-warp partials.  The barrier is INSIDE the loop
       ;; and OUTSIDE the guard: reductions-excerpt.md has it the other way round, which Crisp
       ;; refuses (a workgroup collective in divergent control flow) and which would also leave
       ;; successive passes unseparated.  The loop is the + variant so every thread runs the
       ;; same iteration count and meets the same barriers.
       (let ((,nw (/ (get-local-linear-size) (to-ulong (warp-size))))
             (,lid (to-int (get-local-linear-id))))
         (dec-times-by-half+ (,s (/ ,nw 2ul))
           (when (< ,lid (to-int ,s))
             (set! (~ ,scratch ,lid)
                   ,(%175-apply-binop fn
                                      `(~ ,scratch ,lid)
                                      `(~ ,scratch (+ ,lid (to-int ,s))))))
           (sync-workgroup))
         ;; Slot 0 holds the workgroup total; every thread reads it.  With one warp the sweep
         ;; runs zero iterations (BUG 065's gate) and slot 0 already holds that warp's partial,
         ;; separated from these reads by the barrier above.
         (set! ,var (~ ,scratch 0)))
       ,@(when return-vec
           (list `(when-thread-in-group-is 0
                    (set! (~ ,return-vec (to-int (get-workgroup-id 0))) ,var))))
       (compiler-no-op))))

;;;; Endeavour 176 -- IMPLICIT SCRATCH.  When a reduction's scratch keys are omitted, the reduction is
;;;; rewritten -- in BOTH passes, by %implicit-scratch-form -- into a LET of make-scratch-* around the
;;;; reduction with the keys supplied.  Pass 1 scans that let (scan-operator methods below), so the
;;;; existing implicit-parameter plumbing carries the scratch to the kernel; Pass 2 analyzes the same
;;;; let.  The element type comes from the IDENTITY, read at scan time.  Last-man's global partials are
;;;; sized :match-num-workgroups, one slot per workgroup (endeavour 181: the final sweep is strided,
;;;; so the group count is no longer capped at local_work_size).
;;;; Design: tests/spec/176-reduce-multi/reduce-multi.md.

(defparameter *176-implicit-scratch-specs*
  '(("REDUCE-WORKGROUP"          4 (:local-scratch-vec))
    ("GRID-REDUCE-ATOMIC!"       5 (:local-scratch-vec))
    ("GRID-REDUCE-CAS!"          5 (:local-scratch-vec))
    ("GRID-REDUCE-LAST-MAN!"     5 (:local-scratch-vec :global-scratch-vec :atomic-counter :election-flag-cell))
    ("GRID-REDUCE-SECOND-STAGE!" 6 (:local-scratch-vec))
    ;; Endeavour 228: a scan-workgroup's per-warp totals (the form normalized first, so no bare mode word).
    ("SCAN-WORKGROUP"            4 (:local-scratch-vec)))
  "Endeavour 176.  For each reduction Crisp can supply scratch for: the operator's name, how many
   leading elements of the form (operator included) are positional, and the scratch keys Crisp
   allocates when the caller leaves them out, in the order they are bound.  228: scan-workgroup.")

(defun %implicit-scratch-spec (op)
  "The *176-implicit-scratch-specs* entry for operator symbol OP, or NIL.  Matched by name, since the
   reductions are interned in both :crisp.compiler and :crisp-language."
  (and (symbolp op)
       (assoc (symbol-name op) *176-implicit-scratch-specs* :test #'string-equal)))

(defun %implicit-scratch-missing-keys (expr)
  "The scratch keys of reduction form EXPR that Crisp can supply and the caller left out (or passed as
   NIL), in table order; NIL when EXPR is not such a reduction or supplies them all.  Walks the keyword
   tail as pairs rather than with GETF, so a malformed tail is left for the expander to report."
  (let ((spec (%implicit-scratch-spec (car expr))))
    (when spec
      (let ((tail (nthcdr (second spec) expr)))
        (remove-if (lambda (key)
                     (loop for (k v) on tail by #'cddr thereis (and (eq k key) v)))
                   (third spec))))))

(defun %scan-type-by-name (name)
  "The Crisp type symbol whose name is NAME (a string), or NIL.  Looked up in *crisp-types* so the
   answer is the symbol the rest of the compiler uses."
  (loop for k being the hash-keys of *crisp-types*
        when (and (symbolp k) (string-equal (symbol-name k) name))
          return k))

(defun %identity-scan-type (form)
  "Endeavour 176.  The Crisp type of identity FORM, read from the form ALONE -- no environment, since
   this runs in the Pass-1 scan, before any variable has a type.  NIL when the type is not visible.

   Recognised, mirroring the analyzer's own literal typing (analyze-expression Case 1/1.1/2):
     integer literal                      -> int
     float literal                        -> float   (all float literals are float)
     suffixed literal (0ul, 1.5f, 255uc)  -> its suffix type (%try-parse-typed-literal)
     (type-min T) (type-max T) (type-infinity T) -> T
     (- X)                                -> the type of X
     (to-T x)                             -> T, when T names a Crisp type"
  (cond
    ((integerp form) 'int)
    ((floatp form) 'float)
    ((and (symbolp form) form (not (keywordp form)))
     (let ((lit (ignore-errors (%try-parse-typed-literal form nil))))
       (and lit (semantic-node-type lit))))
    ((and (consp form) (symbolp (car form)))
     (let ((head (symbol-name (car form))))
       (cond
         ((and (member head '("TYPE-MIN" "TYPE-MAX" "TYPE-INFINITY") :test #'string-equal)
               (symbolp (second form)))
          (%scan-type-by-name (symbol-name (second form))))
         ((and (string= head "-") (= (length form) 2))
          (%identity-scan-type (second form)))
         ((and (> (length head) 3) (string-equal "TO-" head :end2 3))
          (%scan-type-by-name (subseq head 3)))
         (t nil))))
    (t nil)))

(defun %implicit-scratch-binding-name (var key)
  "The DETERMINISTIC let-binding name for the scratch Crisp allocates for KEY of a reduction over VAR,
   e.g. CONTRIB-LOCAL-SCRATCH.  Deterministic because Pass 2 finds the implicit parameter by
   rebuilding <binding>_FROM_<fn>_<n>, so Pass 1 and Pass 2 must see the same name (a gensym would
   differ).  It also names the buffer readably in the generated host code."
  (intern (format nil "~a-~a" (symbol-name var)
                  (ecase key
                    (:local-scratch-vec  "LOCAL-SCRATCH")
                    (:global-scratch-vec "GLOBAL-SCRATCH")
                    (:atomic-counter     "COUNTER")
                    (:election-flag-cell "ELECTION-FLAG")))
          (or (symbol-package var) (find-package :crisp-language))))

(defun %implicit-scratch-alloc-form (key elem-type)
  "The allocation form for scratch KEY: the same forms a caller writes by hand (see 175/25).  The
   global partials are sized :match-num-workgroups, one slot per workgroup -- last-man's workgroup g
   writes slot g, and since 181 its final sweep is strided, so the group count is no longer capped at
   the local size (which is what made the pre-181 :match-workgroup-size enough)."
  (ecase key
    (:local-scratch-vec  `(make-scratch-vector ,elem-type :match-num-warps-per-workgroup))
    (:global-scratch-vec `(make-scratch-vector ,elem-type :match-num-workgroups :address-space :global))
    (:atomic-counter     '(make-scratch-cell uint :address-space :global))
    (:election-flag-cell '(make-scratch-cell uint))))

(defun %implicit-scratch-form (expr elem-type)
  "Endeavour 176.  Reduction form EXPR with its missing scratch supplied: a LET binding each missing
   buffer, around EXPR with the corresponding keys appended (any NIL-valued copy of such a key removed).
   Used by BOTH the Pass-1 scan-operator methods and the analyzers, so the two passes see the same form
   (and the same scratch order)."
  (let* ((spec (%implicit-scratch-spec (car expr)))
         (var (third expr))
         (missing (%implicit-scratch-missing-keys expr))
         (names (mapcar (lambda (k) (%implicit-scratch-binding-name var k)) missing))
         (tail (loop for (k v) on (nthcdr (second spec) expr) by #'cddr
                     unless (and (member k missing) (null v)) append (list k v))))
    `(let ,(mapcar (lambda (name key) (list name (%implicit-scratch-alloc-form key elem-type))) names missing)
       (,@(subseq expr 0 (second spec))
        ,@tail
        ,@(loop for key in missing for name in names append (list key name))))))

(defun %scan-reduction-maybe-implicit (op args next)
  "Pass 1.  An independent or dependent reduce-workgroup is scanned as its fused form (the same form the
   analyzer sees).  Otherwise scan the implicit-scratch form of reduction (OP . ARGS) when Crisp will
   supply its scratch, or call NEXT (the default scan)."
  (let ((expr (cons op args)))
    (cond
      ((%independent-reduction-form-p expr)
       (scan-form (ignore-errors (%fused-reduce-workgroup-form expr))))
      ((%dependent-reduction-form-p expr)
       (scan-form (ignore-errors (%fused-reduce-workgroup-dependent-form expr))))
      (t
       (let* ((missing (%implicit-scratch-missing-keys expr))
              (elem-type (and missing (symbolp (third expr)) (%identity-scan-type (fourth expr)))))
         (if elem-type
             (progn
               (log:debug "176: Pass 1 implicit scratch ~s for ~s (element type ~s)" missing op elem-type)
               (scan-form (%implicit-scratch-form expr elem-type)))
             (funcall next)))))))

(macrolet ((def-implicit-scratch-scanners (&rest names)
             `(progn
                ,@(loop for name in names
                        append (loop for pkg in '(:crisp.compiler :crisp-language)
                                     collect `(defmethod scan-operator ((op (eql (intern ,name (find-package ,pkg)))) args)
                                                (%scan-reduction-maybe-implicit op args (lambda () (call-next-method)))))))))
  (def-implicit-scratch-scanners "REDUCE-WORKGROUP" "GRID-REDUCE-ATOMIC!" "GRID-REDUCE-CAS!"
                                 "GRID-REDUCE-LAST-MAN!" "GRID-REDUCE-SECOND-STAGE!"))

(defun %check-identity-matches-variable (op-name var identity elem-type env context location)
  "Endeavour 176.  With implicit scratch the scratch is typed from the IDENTITY, so a variable of a
   different type would be reduced through mistyped scratch.  Refuse it, naming the fix."
  (let* ((var-type (semantic-node-type (analyze-expression var env context location)))
         (a (resolve-type-alias var-type))
         (b (resolve-type-alias elem-type)))
    (unless (if (and (symbolp a) (symbolp b))
                (string-equal (symbol-name a) (symbol-name b))
                (equal a b))
      (error 'crisp-compiler-error
             :message (format nil "~a: the identity ~s is ~(~a~) but ~a is ~(~a~).  The identity must have the variable's type when Crisp allocates the scratch for you, because the scratch is typed from it -- write the identity as a ~(~a~), e.g. (to-~(~a~) ~s)."
                              op-name identity b var a a a identity)
             :source-location location))))

(defun %analyze-reduction-maybe-implicit (expr env context location expander)
  "Endeavour 176.  Analyze reduction EXPR: an independent or dependent reduce-workgroup FUSED (with its
   identity checks); otherwise supply its scratch when the caller left it out, else analyze
   (EXPANDER EXPR) as before."
  (case (%reduction-call-shape expr)
    (:independent
     (return-from %analyze-reduction-maybe-implicit
       (analyze-expression (%fused-reduce-workgroup-form expr env context location) env context location)))
    (:dependent
     (return-from %analyze-reduction-maybe-implicit
       (analyze-expression (%fused-reduce-workgroup-dependent-form expr env context location) env context location))))
  (let ((missing (%implicit-scratch-missing-keys expr))
        (var (third expr)))
    (if (or (null missing) (not (symbolp var)))
        (analyze-expression (funcall expander expr) env context location)
        (let* ((op-name (string-downcase (symbol-name (car expr))))
               (identity (fourth expr))
               (elem-type (%identity-scan-type identity)))
          (unless elem-type
            (error 'crisp-compiler-error
                   :message (format nil "~a: cannot tell the type of the identity ~s before analysis, so Crisp cannot allocate the scratch memory for you.  Write the identity with a visible type -- 0.0, 0ul, (type-max int), (to-ulong x) -- or pass ~{~s~^ ~} yourself."
                                    op-name identity missing)
                   :source-location location))
          (%check-identity-matches-variable op-name var identity elem-type env context location)
          (log:debug "176: implicit scratch ~s for ~a over ~s (element type ~s)" missing op-name var elem-type)
          (analyze-expression (%implicit-scratch-form expr elem-type) env context location)))))

(defun %analyze-reduce-workgroup (expr env context location)
  "Analyzer for reduce-workgroup -- expands and delegates, supplying implicit scratch (176).  Being an
   ANALYZED form rather than a macro is what keeps the construct visible to the autodiff walk."
  (%analyze-reduction-maybe-implicit expr env context location #'%reduce-workgroup-expand))

(defun %reduction-identity-value (form)
  "Endeavour 179.  The compile-time value of reduction identity FORM, for the metacrisp: a number,
   :infinity / :-infinity, or NIL when Crisp cannot see a constant.  Recognises a numeric literal,
   a suffixed literal (0ul, 1.5f), (type-min T), (type-max T), (type-infinity T) and (- X).
   Infinity is a keyword because SBCL cannot print it readably."
  (cond
    ((realp form) form)
    ((and (symbolp form) form (not (keywordp form)))
     (let ((lit (ignore-errors (%try-parse-typed-literal form nil))))
       (and lit (semantic-literal-p lit) (realp (semantic-literal-value lit))
            (semantic-literal-value lit))))
    ((and (consp form) (symbolp (car form)))
     (let ((head (symbol-name (car form))))
       (cond
         ((and (string= head "-") (= (length form) 2))
          (let ((v (%reduction-identity-value (second form))))
            (cond ((realp v) (- v))
                  ((eq v :infinity) :-infinity)
                  ((eq v :-infinity) :infinity))))
         ((string-equal head "TYPE-MIN")
          (let ((lit (ignore-errors (%analyze-type-min form nil nil nil))))
            (and lit (semantic-literal-value lit))))
         ((string-equal head "TYPE-MAX")
          (let ((lit (ignore-errors (%analyze-type-max form nil nil nil))))
            (and lit (semantic-literal-value lit))))
         ((string-equal head "TYPE-INFINITY")
          (and (ignore-errors (%type-extreme-scalar-info form nil)) :infinity)))))))

(defun %note-reduction-launch-init (op return-cell identity)
  "Endeavour 179.  Records that RETURN-CELL, a reduction's return cell, must hold IDENTITY before every
   launch -- true of :atomic and :cas, which combine INTO it, and which cannot initialise it themselves
   (knowing who is first would need a grid-wide sync).  Recorded against the kernel being compiled,
   for generate-declared-signature to emit as :launch-init.  Only a kernel's own parameter can be
   described in the metacrisp; anything else is logged as a warning, because a host that launches the
   kernel twice must then reset that cell without being told."
  (let* ((cc *compiler-context*)
         (fn (and cc (compiler-context-current-compiling-function cc))))
    (cond
      ((null fn)
       (log:debug "179: ~a outside a compiling function; nothing recorded" op))
      ((not (symbolp return-cell))
       (log:warn "~a in ~(~a~): the return cell ~s is not a plain kernel parameter, so the metacrisp cannot say it must hold the identity before each launch.  A host that launches this kernel twice must reset it itself."
                 op fn return-cell))
      ((not (gethash fn *kernel-declared-signatures*))
       (log:warn "~a in ~(~a~): ~(~a~) is not a kernel, so the metacrisp cannot say that ~(~a~) must hold the identity before each launch."
                 op fn fn return-cell))
      (t
       (let ((value (%reduction-identity-value identity))
             (key (cons (string-upcase (symbol-name fn)) (string-downcase (symbol-name return-cell)))))
         (setf (gethash key *reduction-launch-init*)
               (if value
                   (list :identity value)
                   (list :identity-form (let ((*package* (find-package :crisp-language)))
                                          (prin1-to-string identity)))))
         (log:debug "179: ~a in ~a: ~a must hold ~s before each launch"
                    op fn return-cell (gethash key *reduction-launch-init*)))))))

(defun %grid-atomic-op-name (fn)
  "The atomic operator name for a literal #'op, or NIL if OP has no hardware atomic."
  (when (and (consp fn) (symbolp (car fn))
             (string-equal (symbol-name (car fn)) "FUNCTION")
             (symbolp (second fn)))
    (cdr (assoc (symbol-name (second fn)) *grid-atomic-operator-map* :test #'string-equal))))

(defun %grid-reduce-atomic-parts (expr)
  "Destructures (grid-reduce-atomic! FN VAR IDENTITY RETURN-VEC &key ...).
   Returns (values fn var identity return-vec scratch)."
  (let ((keys (cdr (cdddr (cdr expr)))))   ; everything after the four positional arguments
    (values (second expr) (third expr) (fourth expr) (fifth expr)
            (getf keys :local-scratch-vec))))

(defun %grid-reduce-atomic-expand (expr)
  "The forward lowering.  A plain function, not a macro: keeping the construct unexpanded is what
   lets the VJP registry see it (see the section header)."
  (multiple-value-bind (fn var identity return-vec scratch) (%grid-reduce-atomic-parts expr)
    (let ((atomic (%grid-atomic-op-name fn)))
      (unless return-vec
        (error 'crisp-compiler-error
               :message "grid-reduce-atomic!: a return-vec is required -- it is the single global element the grid accumulates into.  Call it as (grid-reduce-atomic! #'+ var identity return-vec :local-scratch-vec sv)."
               :source-location nil))
      (unless scratch
        (error 'crisp-compiler-error
               :message "grid-reduce-atomic!: :local-scratch-vec is required in this build.  Auto-generating it needs VAR's element type at analysis time, which Crisp cannot yet supply.  Pass e.g. (make-scratch-vector float :match-num-warps-per-workgroup)."
               :source-location nil))
      (unless atomic
        (error 'crisp-compiler-error
               :message (format nil "grid-reduce-atomic!: ~s has no native hardware atomic, so there is no instruction for phase 2 to emit.  Only +, min and max qualify -- the hardware provides exactly those.  For an arbitrary commutative operator use grid-reduce-cas! (a CAS loop; no extra memory, high contention) or grid-reduce-last-man! (a global scratch buffer; no contention)."
                                fn)
               :source-location nil))
      ;; 179: the atomic combines INTO return-vec, which must hold the identity before every launch.
      (%note-reduction-launch-init "grid-reduce-atomic!" return-vec identity)
      `(progn
         ;; Phase 1 -- every thread of the workgroup ends up holding the workgroup's total.
         (reduce-workgroup ,fn ,var ,identity :local-scratch-vec ,scratch)
         ;; Phase 2 -- ONE leader per workgroup contributes that total to the grid cell.  Electing
         ;; a single thread is what makes the atomic correct: without it all 64 would add the same
         ;; workgroup total and the result would be scaled by the workgroup size.
         (when-thread-in-group-is 0
           (,(intern atomic (find-package :crisp.compiler)) (~ ,return-vec 0) ,var))
         (compiler-no-op)))))

(defun %analyze-grid-reduce-atomic (expr env context location)
  "Analyzer for grid-reduce-atomic! -- expands and delegates, supplying implicit scratch (176)."
  (%analyze-reduction-maybe-implicit expr env context location #'%grid-reduce-atomic-expand))

(defun %175-minmax-expand (expr which location)
  "Expands (min a b) / (max a b) into a single-evaluation comparison.
   WHICH is :min or :max.  More operands fold left, (max (max a b) c) (BUG 127) -- the CALL form only:
   #'max passed to a reduction is applied by %175-apply-binop with exactly two arguments."
  (when (> (length (rest expr)) 2)
    (return-from %175-minmax-expand (%nary-fold-left expr)))
  (unless (= (length (rest expr)) 2)
    (error 'crisp-compiler-error
           :message (format nil "~(~a~) needs at least two operands, got ~a. (~(~a~) a b c ...) folds left; #'~(~a~) passed to the reduction family is always applied to exactly two."
                            which (length (rest expr)) which which)
           :source-location location))
  (let ((a (gensym "MM-A"))
        (b (gensym "MM-B")))
    `(let ((,a ,(second expr))
           (,b ,(third expr)))
       ;; Bound first so each argument is evaluated exactly once -- see the section header.
       (if (,(if (eq which :max) '> '<) ,a ,b) ,a ,b))))

(defun %analyze-min-expression (expr env context location)
  "Analyzer for (min a b) -- expands to a comparison and delegates.
   Endeavour 206: refuses microfloat codes first."
  (%mf-refuse-code-compare expr env context location)
  (analyze-expression (%175-minmax-expand expr :min location) env context location))

(defun %analyze-max-expression (expr env context location)
  "Analyzer for (max a b) -- expands to a comparison and delegates.
   Endeavour 206: refuses microfloat codes first."
  (%mf-refuse-code-compare expr env context location)
  (analyze-expression (%175-minmax-expand expr :max location) env context location))

(defun %grid-reduce-last-man-parts (expr)
  "Destructures (grid-reduce-last-man! FN VAR IDENTITY RETURN-VEC &key ...).
   Returns (values fn var identity return-vec local global counter flag)."
  (let ((keys (cdr (cdddr (cdr expr)))))
    (values (second expr) (third expr) (fourth expr) (fifth expr)
            (getf keys :local-scratch-vec)
            (getf keys :global-scratch-vec)
            (getf keys :atomic-counter)
            (getf keys :election-flag-cell))))

(defun %grid-reduce-last-man-expand (expr)
  "The forward lowering.  A plain function, not a macro: keeping the construct unexpanded is what
   lets the VJP registry see it (BUG 073/077/081)."
  (multiple-value-bind (fn var identity return-vec sv gv ctr flag)
      (%grid-reduce-last-man-parts expr)
    (dolist (pair (list (list return-vec "a return-vec" "the single global element the grid reduces into")
                        (list sv ":local-scratch-vec" "one element per warp, for the per-workgroup reduction")
                        (list gv ":global-scratch-vec" "one element per WORKGROUP, holding the partials")
                        (list ctr ":atomic-counter"   "a zero-initialised GLOBAL uint cell, used to draw tickets")
                        (list flag ":election-flag-cell" "a LOCAL uint cell, broadcasting the ticket result from thread 0 to its workgroup")))
      (unless (first pair)
        (error 'crisp-compiler-error
               :message (format nil "grid-reduce-last-man!: ~a is required -- ~a.  It must be allocated in the CALLER's scope: scratch created inside an analyzer's expansion is invisible to the Pass-1 scanner that builds implicit parameters."
                                (second pair) (third pair))
               :source-location nil)))
    (let ((lid (gensym "LM-LID"))
          (ng  (gensym "LM-NG"))
          (ls  (gensym "LM-LS"))
          (val (gensym "LM-VAL")))
      `(progn
         ;; 181: workgroup g writes partial g, so the partials buffer must have a slot per workgroup.
         ;; (The final sweep is strided, so the local size no longer caps the group count.)
         (r-t-assert-0 (<= (get-num-groups 0) (length~ ,gv))
                       "grid-reduce-last-man!: the :global-scratch-vec has fewer elements than there are workgroups; it needs one per workgroup (:match-num-workgroups)")
         ;; Phase 1 -- every thread of this workgroup ends up holding the workgroup's total.
         (reduce-workgroup ,fn ,var ,identity :local-scratch-vec ,sv)
         ;; Phase 2 -- thread 0 publishes this workgroup's partial and draws its ticket.  183: the
         ;; RELEASE half of publish-then-signal is thread 0's own program order -- store, fence,
         ;; ticket -- so only thread 0 fences.  (BUG 082 used to refuse a fence in this block, which
         ;; made every thread fence; a fence is not a collective.)
         (when-thread-in-group-is 0
           (set! (~ ,gv (to-int (get-workgroup-id 0))) ,var)
           (mem-fence)
           ;; atomic-add! yields the value BEFORE the addition, so exactly one workgroup in the
           ;; grid draws num_groups-1.  Verified on hardware, not assumed.
           ,(%last-workgroup-ticket-form ctr flag '(to-uint (get-num-groups 0))))
         ;; Publish the verdict to the rest of the workgroup.
         (sync-workgroup)
         ;; Uniform by construction -- every thread reads the same cell after a barrier.  It has
         ;; to be when+ rather than when: the body contains a reduce-workgroup, and a workgroup
         ;; collective inside a merely thread-divergent conditional is refused.
         ;; THE LOSERS FALL STRAIGHT THROUGH HERE AND RETIRE.
         (when+ (= (~ ,flag) 1u)
           ;; 183: the ACQUIRE half of publish-then-signal -- every thread of the elected workgroup
           ;; fences once before reading the partials other workgroups published.
           (mem-fence)
           (let ((,lid (to-int (get-local-linear-id)))
                 (,ng  (to-int (get-num-groups 0)))
                 (,ls  (to-int (get-local-linear-size))))
             (let ((,val ,identity))
               ,(%181-strided-sweep-form lid ng ls
                                         (lambda (p)
                                           (list `(set! ,val ,(%175-apply-binop fn val `(~ ,gv ,p))))))
               (reduce-workgroup ,fn ,val ,identity :local-scratch-vec ,sv)
               (when-thread-in-group-is 0
                 (set! (~ ,return-vec 0) ,val)
                 ;; 179: put the ticket counter back for the next launch.  Safe here: every workgroup
                 ;; has already drawn its ticket -- that is how this one knows it is last.
                 (set! (~ ,ctr) 0u)))))
         (compiler-no-op)))))

(defun %analyze-grid-reduce-last-man (expr env context location)
  "Analyzer for grid-reduce-last-man! -- expands and delegates, supplying implicit scratch (176)."
  (%analyze-reduction-maybe-implicit expr env context location #'%grid-reduce-last-man-expand))

(defun %grid-reduce-second-stage-parts (expr)
  "Destructures (grid-reduce-second-stage! FN VAR IDENTITY IN-VEC RETURN-VEC &key ...).
   Returns (values fn var identity in-vec return-vec local-scratch-vec)."
  (let ((keys (nthcdr 6 expr)))
    (values (second expr) (third expr) (fourth expr) (fifth expr) (sixth expr)
            (getf keys :local-scratch-vec))))

(defun %grid-reduce-second-stage-expand (expr)
  "The forward lowering.  A plain function, not a macro -- see the header."
  (multiple-value-bind (fn var identity in-vec return-vec sv)
      (%grid-reduce-second-stage-parts expr)
    (dolist (pair (list (list fn "a binop") (list var "a var to reduce through")
                        (list identity "an identity") (list in-vec "an in-scratch-vec")
                        (list return-vec "a return-vec")))
      (unless (first pair)
        (error 'crisp-compiler-error
               :message (format nil "grid-reduce-second-stage!: ~a is required.  The form is (grid-reduce-second-stage! fn var identity in-scratch-vec return-vec :local-scratch-vec sv)."
                                (second pair))
               :source-location nil)))
    (unless sv
      (error 'crisp-compiler-error
             :message "grid-reduce-second-stage!: :local-scratch-vec is required -- one element per warp, for the final workgroup reduction.  It must be allocated in the CALLER's scope: scratch created inside an analyzer's expansion is invisible to the Pass-1 scanner that builds implicit parameters, so Crisp cannot generate it for you here."
             :source-location nil))
    (let ((lid (gensym "SS-LID"))
          (n   (gensym "SS-N")))
      `(progn
         ;; The construct sweeps in a SINGLE workgroup by definition -- it is the continuation
         ;; kernel of a dual pass.  Launched with more, every workgroup would store its own
         ;; partial answer over the others and the result would be a race, so this is refused
         ;; rather than silently producing one of several possible numbers.
         (r-t-assert-0 (= (get-num-groups 0) 1)
                       "grid-reduce-second-stage! must be launched with exactly one workgroup")
         ;; One thread reads one partial, so the workgroup must be at least as wide as the vector.
         (r-t-assert-0 (<= (length~ ,in-vec) (get-local-linear-size))
                       "grid-reduce-second-stage!: local_work_size must be >= the length of in-scratch-vec, or some partials would never be read")
         (let ((,lid (to-int (get-local-linear-id)))
               (,n   (to-int (length~ ,in-vec))))
           ;; Lanes past the end of the partials take the IDENTITY.  Reading past the end instead
           ;; would be undefined, and defaulting to a hardwired zero would be wrong for every
           ;; operator but +.
           (set! ,var (if (< ,lid ,n) (~ ,in-vec ,lid) ,identity))
           (reduce-workgroup ,fn ,var ,identity :local-scratch-vec ,sv)
           (when-thread-in-group-is 0
             (set! (~ ,return-vec 0) ,var)))
         (compiler-no-op)))))

(defun %analyze-grid-reduce-second-stage (expr env context location)
  "Analyzer for grid-reduce-second-stage! -- expands and delegates, supplying implicit scratch (176)."
  (%analyze-reduction-maybe-implicit expr env context location #'%grid-reduce-second-stage-expand))

(defun %grid-reduce-cas-parts (expr)
  "Destructures (grid-reduce-cas! FN VAR IDENTITY RETURN-VEC &key ...).
   Returns (values fn var identity return-vec local-scratch-vec)."
  (let ((keys (nthcdr 5 expr)))
    (values (second expr) (third expr) (fourth expr) (fifth expr)
            (getf keys :local-scratch-vec))))

(defun %grid-reduce-cas-expand (expr)
  "The forward lowering.  A plain function, not a macro: keeping the construct unexpanded is what
   lets the VJP registry see it (BUG 073/077/081)."
  (multiple-value-bind (fn var identity return-vec sv) (%grid-reduce-cas-parts expr)
    (dolist (pair (list (list fn "a binop") (list var "a var to reduce")
                        (list identity "an identity") (list return-vec "a return-vec")))
      (unless (first pair)
        (error 'crisp-compiler-error
               :message (format nil "grid-reduce-cas!: ~a is required.  The form is (grid-reduce-cas! fn var identity return-vec :local-scratch-vec sv)."
                                (second pair))
               :source-location nil)))
    (unless sv
      (error 'crisp-compiler-error
             :message "grid-reduce-cas!: :local-scratch-vec is required -- one element per warp, for the per-workgroup reduction.  It must be allocated in the CALLER's scope: scratch created inside an analyzer's expansion is invisible to the Pass-1 scanner that builds implicit parameters, so Crisp cannot generate it for you here."
             :source-location nil))
    ;; 179: the CAS loop combines INTO return-vec, which must hold the identity before every launch.
    (%note-reduction-launch-init "grid-reduce-cas!" return-vec identity)
    `(progn
       ;; Phase 1 -- every thread of the workgroup ends up holding the workgroup's total.
       (reduce-workgroup ,fn ,var ,identity :local-scratch-vec ,sv)
       ;; Phase 2 -- one leader per workgroup folds that total into the single result cell.
       ;; The CAS loop, its derived bound and its exhaustion assert all live in atomic-binop!.
       (when-thread-in-group-is 0
         (atomic-binop! (~ ,return-vec 0) ,fn ,var))
       (compiler-no-op))))

(defun %analyze-grid-reduce-cas (expr env context location)
  "Analyzer for grid-reduce-cas! -- expands and delegates, supplying implicit scratch (176)."
  (%analyze-reduction-maybe-implicit expr env context location #'%grid-reduce-cas-expand))

(defun analyze-atomic-cas!-expression (expr env context location)
  "Analyzes (atomic-cas! target expected desired).
   The target is analysed in :write mode so an &out parameter can be a CAS target -- the read is
   part of the write, exactly as for the other atomics and for set!."
  (unless (= (length expr) 4)
    (error 'crisp-type-error
           :message (format nil "atomic-cas!: expected 3 arguments (location expected desired), got ~a"
                            (1- (length expr)))
           :source-location location))
  (let* ((target-form (second expr))
         (target-node (let ((*analysis-access-mode* :write))
                        (analyze-expression target-form env context (append location (list 1))))))
    (unless (semantic-aref-p target-node)
      (error 'crisp-type-error
             :message (format nil "atomic-cas!: target must be a memory location like (~~ vec idx), got ~a"
                              target-form)
             :source-location location))
    (let ((elem-type (semantic-aref-type target-node)))
      (make-semantic-atomic-cas
       :type elem-type
       :target-node target-node
       :expected-node (analyze-expression (third expr) env context (append location (list 2)))
       :desired-node  (analyze-expression (fourth expr) env context (append location (list 3)))
       :source-location location))))

(defun %analyze-atomic-cas-ok!-expression (expr env context location)
  "Analyzes (%atomic-cas-ok! target expected desired) -- a CAS yielding the SUCCESS FLAG as an int.

   COMPILER-INTERNAL, and named with a leading % to say so.  It exists because a bounded retry
   loop cannot correctly derive success from the returned old value: that test is numeric where
   CAS is bitwise, so a +0.0/-0.0 transition reads as success and loses the update.  Exposing the
   flag LLVM already computed is cheaper and exactly right."
  (let ((node (analyze-atomic-cas!-expression expr env context location)))
    (setf (semantic-atomic-cas-result-mode node) :success
          (semantic-atomic-cas-type node) 'int)
    node))

(defun %atomic-binop-parts (expr)
  "Destructures (atomic-binop! LOCATION BINOP-F ARG).  Returns (values location fn arg)."
  (values (second expr) (third expr) (fourth expr)))

(defun %atomic-binop-expand (expr)
  "The forward lowering: a bounded CAS retry loop that returns the prior value.
   Endeavour 184: the loop LEAVES on success with (return-from-loop).  Before 184 it was a dotimes+
   guarded by (when (= done 0) ...), so every contender ran all global-size + 1 iterations even when it
   won on the first try.  It is a plain dotimes now: a + loop promises a uniform trip count, which an
   early exit breaks (184 D2) -- and it always runs inside per-thread code anyway."
  (unless (= (length expr) 4)
    (error 'crisp-compiler-error
           :message (format nil "atomic-binop!: expected 3 arguments (location binop-f arg), got ~a.  The form is (atomic-binop! location #'op arg)."
                            (1- (length expr)))
           :source-location nil))
  (multiple-value-bind (loc fn arg) (%atomic-binop-parts expr)
    (let ((a    (gensym "AB-ARG"))
          (prev (gensym "AB-PREV"))
          (done (gensym "AB-DONE"))
          (r    (gensym "AB-R"))
          (old  (gensym "AB-OLD"))
          (new  (gensym "AB-NEW")))
      ;; ARG is bound ONCE outside the loop: it may be an arbitrary expression, and re-evaluating
      ;; it per retry would be both wasteful and wrong if it had side effects.
      `(let ((,a ,arg))
         ;; PREV is seeded from a read so it has the element type without needing a typed zero.
         ;; It is overwritten by the successful iteration; the seed value is never returned,
         ;; because the assert below refuses to let the loop finish unsuccessfully.
         (let ((,prev (~ ,@(cdr loc))))
           (let ((,done 0))
             ;; The bound is the contender count + 1 (175): a CAS fails only because another
             ;; thread's CAS succeeded, and each contender succeeds once.  get-global-LINEAR-size:
             ;; get-global-size has no analyzer.
             (dotimes (,r (+ (to-int (get-global-linear-size)) 1))
               (let ((,old (~ ,@(cdr loc))))
                 (let ((,new ,(%175-apply-binop fn old a)))
                   ;; The success FLAG, not the returned value -- see %atomic-cas-ok!.
                   (when (= (%atomic-cas-ok! ,loc ,old ,new) 1)
                     ;; On success memory held exactly OLD, which is what we read ourselves,
                     ;; so the "value before" needs nothing from the CAS itself.
                     (set! ,prev ,old)
                     (set! ,done 1)
                     (return-from-loop)))))
             (r-t-assert-0 (= ,done 1)
                           "atomic-binop!: the bounded CAS retry loop exhausted without succeeding, so this update was LOST.  The bound is global_size + 1, which is sound when each thread performs the operation once; it can be exceeded if atomic-binop! runs inside a loop, so that total successes on this location exceed the grid size.")
             ,prev))))))

(defun %analyze-atomic-binop! (expr env context location)
  "Analyzer for atomic-binop! -- expands to the bounded CAS loop and delegates."
  (analyze-expression (%atomic-binop-expand expr) env context location))

(defun %atomic-op-parts (expr)
  "Destructures (atomic-op! LOCATION OP-F).  Returns (values location fn)."
  (values (second expr) (third expr)))

(defun %atomic-op-expand (expr)
  "The forward lowering: a bounded CAS retry loop returning the prior value.
   Mirrors %atomic-binop-expand exactly, minus the value argument -- including 184's early exit."
  (unless (= (length expr) 3)
    (error 'crisp-compiler-error
           :message (format nil "atomic-op!: expected 2 arguments (location op-f), got ~a.  The form is (atomic-op! location #'op), and the function is UNARY -- for a two-argument operator use (atomic-binop! location #'op arg)."
                            (1- (length expr)))
           :source-location nil))
  (multiple-value-bind (loc fn) (%atomic-op-parts expr)
    (let ((prev (gensym "AO-PREV"))
          (done (gensym "AO-DONE"))
          (r    (gensym "AO-R"))
          (old  (gensym "AO-OLD"))
          (new  (gensym "AO-NEW")))
      ;; No ARG to bind once here -- that is the whole difference from atomic-binop!.
      `(let ((,prev (~ ,@(cdr loc))))
         (let ((,done 0))
           ;; See %atomic-binop-expand for the bound and for why this is a plain dotimes.
           (dotimes (,r (+ (to-int (get-global-linear-size)) 1))
             (let ((,old (~ ,@(cdr loc))))
               (let ((,new ,(%175-apply-unop fn old)))
                 (when (= (%atomic-cas-ok! ,loc ,old ,new) 1)
                   (set! ,prev ,old)
                   (set! ,done 1)
                   (return-from-loop)))))
           (r-t-assert-0 (= ,done 1)
                         "atomic-op!: the bounded CAS retry loop exhausted without succeeding, so this update was LOST.  The bound is global_size + 1, which is sound when each thread performs the operation once; it can be exceeded if atomic-op! runs inside a loop, so that total successes on this location exceed the grid size.")
           ,prev)))))

(defun %analyze-atomic-op! (expr env context location)
  "Analyzer for atomic-op! -- expands to the bounded CAS loop and delegates."
  (analyze-expression (%atomic-op-expand expr) env context location))

;;; Endeavour 201: look-back-scan's typed helpers.  The macro (src/macros.lisp) cannot see VALUE's type, so
;;; these analyzers do the bit moves; registered in register-control-analyzers.

(defun %lbs-value-type-or-refuse (node what location)
  "Endeavour 201.  NODE's single value type when it is one look-back-scan carries in a status word
   (uint, int, float); otherwise a compiler error naming WHAT."
  (let ((ty (get-single-value-type node)))
    (unless (and (symbolp ty) (member (symbol-name ty) '("UINT" "INT" "FLOAT") :test #'string=))
      (error 'crisp-compiler-error
             :message (format nil "look-back-scan: ~a is ~a; a look-back-scan VALUE must be a 32-bit uint, int or float (it travels with a 32-bit tag in one 64-bit status word).  double is planned (endeavour 201 phase 3)." what ty)
             :source-location location))
    ty))

(defun analyze-lbs-to-bits (expr env context location)
  "Endeavour 201.  (%lbs-to-bits V) -> uint: V's 32 bits.  uint is itself; int and float are bitcast."
  (let* ((node (analyze-expression (second expr) env context (append location '(1))))
         (ty   (%lbs-value-type-or-refuse node "the VALUE" location)))
    (log:debug "201 %lbs-to-bits: ~s of type ~s" (second expr) ty)
    (if (string= (symbol-name ty) "UINT")
        node
        (make-semantic-bitcast :type 'uint :arg node :source-location location))))

(defun analyze-lbs-from-bits (expr env context location)
  "Endeavour 201.  (%lbs-from-bits WITNESS BITS) -> BITS (a uint) reinterpreted as WITNESS's type.  The
   look-back-scan macro cannot see types; WITNESS (the scan's VALUE) supplies one.  WITNESS is analyzed
   only for its type -- it is a variable reference, so nothing is evaluated twice."
  (let* ((witness (analyze-expression (second expr) env context (append location '(1))))
         (ty      (%lbs-value-type-or-refuse witness "the VALUE" location))
         (bits    (analyze-expression (third expr) env context (append location '(2)))))
    (log:debug "201 %lbs-from-bits: ~s as ~s" (third expr) ty)
    (if (string= (symbol-name ty) "UINT")
        bits
        (make-semantic-bitcast :type ty :arg bits :source-location location))))

(defun analyze-lbs-integer-adjoint (expr env context location)
  "Endeavour 201, phase 1.  (%look-back-scan-integer-only V), emitted by look-back-scan's VJP into the
   backward kernel.  An integer scan is gradient-inert and this is a no-op read of V; a FLOAT scan has a
   real adjoint (a scan in the opposite tile order) that phase 1 does not emit, so refuse rather than
   return a silently zero gradient."
  (let* ((node (analyze-expression (second expr) env context (append location '(1))))
         (ty   (%lbs-value-type-or-refuse node "the VALUE" location)))
    (log:debug "201 look-back-scan backward: VALUE ~s is ~s" (second expr) ty)
    (when (string= (symbol-name ty) "FLOAT")
      (error 'crisp-compiler-error
             :message "look-back-scan: a float VALUE is not differentiable yet.  Its adjoint is a look-back-scan in the opposite tile order (endeavour 201 phase 2); until then only an integer look-back-scan -- which carries no gradient -- may appear in a kernel compiled with --differentiate."
             :source-location location))
    node))

;;;; ----------------------------------------------------------------------
;;;; Endeavour 203 -- accumulator ops: *! +! -!, widen, to-sat
;;;; See tests/spec/203-accum-types/accum-types.md.
;;;; ----------------------------------------------------------------------

(defun %cast-node (node to-type location)
  "NODE as a value cast to TO-TYPE, or NODE itself when it already has that type."
  (if (eq (get-single-value-type node) to-type)
      node
      (make-semantic-value-cast :type to-type :arg node :source-location location)))

(defun %widen-node (node accum location)
  "NODE at ACCUM's underlying primitive, extended according to NODE's own signedness."
  (%cast-node node (get-type-base accum) location))

(defun analyze-accum-op (expr env context location)
  "Analyzes (*! a b), (+! a b), (-! a b).  With a declared accumulator both operands widen by their own
   signedness and the op runs at the accumulator's width.  There is no widening add instruction: PTX
   has no add.wide, so sext + add IS the lowering.  Otherwise this is the plain operator (decision D6).
   Endeavour 206: a microfloat block is refused."
  (when (some (lambda (arg) (%mf-block-of arg env context location)) (rest expr))
    (error 'crisp-compiler-error
           :message (format nil "(~(~a~) ..) on a microfloat block: no target multiplies blocks directly yet.  Decode it with dequantize-from-NAME, or (to-float w i), and use the float path."
                            (symbol-name (first expr)))
           :source-location location))
  (let* ((name (symbol-name (first expr)))
         (plain (%185-crisp-sym (subseq name 0 1)))
         (args (rest expr)))
    (unless (= (length args) 2)
      (error 'crisp-compiler-error
             :message (format nil "~(~a~) takes 2 arguments; got ~a" name (length args))
             :source-location location))
    ;; No set-accum in this compile: nothing can widen, so take the plain path without analyzing twice.
    (when (zerop (hash-table-count *accum-registry*))
      (return-from analyze-accum-op
        (analyze-expression (list plain (first args) (second args)) env context location)))
    (let* ((left (analyze-expression (first args) env context (append location '(1))))
           (right (analyze-expression (second args) env context (append location '(2))))
           (left-type (get-single-value-type left))
           (right-type (get-single-value-type right))
           (accum (if (string= name "*!")
                      (and (gethash (%accum-key left-type right-type) *accum-registry*)
                           (accum-type-of left-type right-type))
                      (let ((la (accum-type-of left-type)) (ra (accum-type-of right-type)))
                        (and la ra (eq la ra)
                             (or (not (eq left-type la)) (not (eq right-type la))
                                 (gethash (%accum-key left-type right-type) *accum-registry*))
                             la)))))
      (log:debug "analyze-accum-op: ~a ~a ~a => accum ~a" name left-type right-type accum)
      (when (and (null accum) (string= name "*!") (or (qint-role left-type) (qint-role right-type)))
        (error (quote crisp-type-error)
               :message (format nil "(*! ~(~a~) ~(~a~)): no product is declared.  Use def-qint-product." left-type right-type)
               :source-location location))
      (if (null accum)
          (analyze-expression (list plain (first args) (second args)) env context location)
          (let* ((l (%widen-node left accum location))
                 (r (%widen-node right accum location))
                 (prim (get-type-base accum))
                 (op-node (cond ((string= name "*!")
                                 (make-semantic-mul :type prim :left-arg l :right-arg r :source-location location))
                                ((string= name "+!")
                                 (make-semantic-add :type prim :left-arg l :right-arg r :source-location location))
                                (t
                                 (make-semantic-sub :type prim :left-arg l :right-arg r :source-location location)))))
            (%cast-node op-node accum location))))))

(defun analyze-widen (expr env context location)
  "(widen x): x at its accumulator type, keeping its scale.  The identity on the basic types."
  (let* ((node (analyze-expression (second expr) env context (append location '(1))))
         (type (get-single-value-type node))
         (accum (accum-type-of type)))
    (if (eq accum type)
        node
        (%cast-node (%widen-node node accum location) accum location))))

(defun analyze-to-sat (expr env context location)
  "(to-sat T x): float X rounded to nearest, ties to even, then saturated to integer type T, with NaN
   going to 0."
  (let* ((target (resolve-type-alias (second expr)))
         (node (analyze-expression (third expr) env context (append location '(2))))
         (source (get-single-value-type node)))
    (multiple-value-bind (cat bits) (%accum-numeric-parts target)
      (declare (ignore bits))
      (unless (member cat '(:signed-int :unsigned-int))
        (error 'crisp-compiler-error
               :message (format nil "to-sat needs an integer target; got ~(~a~)." target)
               :source-location location)))
    (multiple-value-bind (cat bits) (%hw-type-parts source)
      (unless (and (eq cat :float) (member bits '(32 64)))
        (error 'crisp-compiler-error
               :message (format nil "to-sat: operand must be float or double; got ~(~a~)." source)
               :source-location location)))
    (make-semantic-hw-op :op '%to-sat :type target :args (list node) :source-location location)))

;;;; ----------------------------------------------------------------------
;;;; Endeavour 205 -- quantized integers: to-qint, to-float with a scale, STE
;;;; See tests/spec/205-quantized-integers/quantized-integers-205.md.
;;;; ----------------------------------------------------------------------

(defun %check-qint-arith (op left-type right-type location)
  "Refuses a plain arithmetic operator on quantized values.  Only accumulators add and subtract, and
   only with themselves.  Internal lowering is unaffected: it works on the underlying primitive.
   Endeavour 206: also refuses plain arithmetic on microfloat codes."
  (when (or (%mf-format-type-p left-type) (%mf-format-type-p right-type))
    (error 'crisp-type-error
           :message (format nil "(~a ~(~a~) ~(~a~)): a microfloat code is not a number until it is decoded.  Use (to-float w i)."
                            op left-type right-type)
           :source-location location))
  (let ((left (qint-role left-type)) (right (qint-role right-type)))
    (when (or left right)
      (flet ((refuse (fmt &rest args)
               (error 'crisp-type-error :message (apply #'format nil fmt args) :source-location location)))
        (unless (eq left-type right-type)
          (refuse "(~a ~(~a~) ~(~a~)): different quantized types.  Go through float, or declare a def-qint-product."
                  op left-type right-type))
        (cond ((string= op "/")
               (refuse "(/ ~(~a~) ~(~a~)): quantized values do not divide; convert to float first." left-type right-type))
              ((eq left :accum)
               (unless (member op '("+" "-") :test #'string=)
                 (refuse "(~a ~(~a~) ~(~a~)): accumulators add and subtract, and nothing else." op left-type right-type)))
              (t
               (refuse "(~a ~(~a~) ~(~a~)): use ~a!, which widens to the accumulator." op left-type right-type op)))))))

(defun %refuse-float-into-qint (target source-type location)
  "A raw cast applies no scale, so a float source would silently truncate."
  (when (and (qint-role target) (eq (%accum-numeric-parts source-type) :float))
    (error 'crisp-type-error
           :message (format nil "(to ~(~a~) x) applies no scale, so x cannot be ~(~a~).  Use (to-~(~a~) x scale)."
                            target source-type target)
           :source-location location)))

(defun %qint-float-operand (node what op location)
  "NODE, which must be float-typed, at a width to-sat takes: half widens to float."
  (let ((type (get-single-value-type node)))
    (multiple-value-bind (cat bits) (%hw-type-parts type)
      (unless (eq cat :float)
        (error 'crisp-type-error
               :message (format nil "~(~a~): ~a must be a float; got ~(~a~)." op what type)
               :source-location location))
      (if (member bits '(32 64)) node (%cast-node node 'float location)))))

(defun %qint-round-node (target value location)
  "VALUE rounded to nearest, ties to even, and saturated to the integer TARGET."
  (make-semantic-hw-op :op '%to-sat :type target :args (list value) :source-location location))

(defun %qint-narrow-node (target acc multiplier op location)
  "round(ACC * MULTIPLIER), saturated to TARGET.  The product is taken in float: an int32 accumulator
   above 2^24 loses low bits there, but saturating to 8 bits leaves far more precision than a code
   needs, so only a value within a few ulps of a tie could round differently."
  (let* ((m (%qint-float-operand multiplier "the multiplier" op location))
         (float-type (get-single-value-type m))
         (wide (%cast-node (%cast-node acc (get-type-base (get-single-value-type acc)) location)
                           float-type location)))
    (%qint-round-node target
                      (make-semantic-mul :type float-type :left-arg wide :right-arg m :source-location location)
                      location)))

(defun analyze-to-qint (expr env context location)
  "(to-q x) is the raw cast, (to q x).  (to-q x scale) is round(x / scale), saturating, for a float x.
   (to-q acc multiplier) is round(acc * multiplier), saturating, for an accumulator of any qint."
  (let* ((op (first expr))
         (target (cdr (gethash (subseq (symbol-name op) 3) *qint-roles*)))
         (args (rest expr)))
    (unless (member (length args) '(1 2))
      (error 'crisp-compiler-error
             :message (format nil "(~(~a~) ..) takes a value and a scale; got ~a arguments." op (length args))
             :source-location location))
    (let* ((x (analyze-expression (first args) env context (append location '(1))))
           (x-type (get-single-value-type x)))
      (if (null (rest args))
          (progn
            (%refuse-float-into-qint target x-type location)
            (%cast-node x target location))
          (let ((y (analyze-expression (second args) env context (append location '(2))))
                (role (qint-role x-type)))
            (log:debug "analyze-to-qint: ~a from ~a role ~a" target x-type role)
            (cond
              ((eq role :accum) (%qint-narrow-node target x y op location))
              ((eq role :base)
               (error 'crisp-type-error
                      :message (format nil "(~(~a~) x m): x is ~(~a~), a base value; widen it first." op x-type)
                      :source-location location))
              ((eq (%accum-numeric-parts x-type) :float)
               (let* ((value (%qint-float-operand x "the value" op location))
                      (scale (%qint-float-operand y "the scale" op location))
                      (float-type (get-promoted-type (get-single-value-type value) (get-single-value-type scale))))
                 (%qint-round-node target
                                   (make-semantic-div :type float-type
                                                      :left-arg (%cast-node value float-type location)
                                                      :right-arg (%cast-node scale float-type location)
                                                      :source-location location)
                                   location)))
              (t
               (error 'crisp-type-error
                      :message (format nil "(~(~a~) x y) takes a float or an accumulator; got ~(~a~)." op x-type)
                      :source-location location))))))))

(defun analyze-scaled-float-cast (expr env context location)
  "(to-float q scale) is scale * q, at the scale's type.  Every other float cast is the ordinary one,
   except that a quantized value is refused: a cast without a scale would silently drop it.
   Endeavour 206: (to-float w i) on a microfloat block is the decoded, scaled element i."
  ;; Endeavour 206: (to-float w i) on a microfloat block.
  (let ((block-type (and (= (length expr) 3) (string= (symbol-name (first expr)) "TO-FLOAT")
                         (%mf-block-of (second expr) env context (append location '(1))))))
    (when block-type
      (return-from analyze-scaled-float-cast
        (analyze-expression (list (%mf-sym "~a-at" block-type) (second expr)
                                  (list (%mf-sym "to-ulong") (third expr)))
                            env context location))))
  (let ((name (symbol-name (first expr))))
    (cond
      ((and (= (length expr) 3) (string= name "TO-FLOAT"))
       (let* ((q (analyze-expression (second expr) env context (append location '(1))))
              (scale (analyze-expression (third expr) env context (append location '(2))))
              (q-type (get-single-value-type q))
              (scale-type (get-single-value-type scale)))
         (unless (qint-role q-type)
           (error 'crisp-type-error
                  :message (format nil "(to-float x scale): only a quantized value takes a scale; x is ~(~a~)." q-type)
                  :source-location location))
         (unless (eq (%hw-type-parts scale-type) :float)
           (error 'crisp-type-error
                  :message (format nil "(to-float x scale): the scale must be a float; got ~(~a~)." scale-type)
                  :source-location location))
         (make-semantic-mul :type scale-type
                            :left-arg (%cast-node (%cast-node q (get-type-base q-type) location) scale-type location)
                            :right-arg scale :source-location location)))
      ((/= (length expr) 2)
       (error 'crisp-compiler-error
              :message (format nil "(~(~a~) ..) takes one argument; got ~a." name (length (rest expr)))
              :source-location location))
      (t
       (let ((node (analyze-cast-expression expr env context location)))
         (when (and (semantic-value-cast-p node)
                    (qint-role (get-single-value-type (semantic-value-cast-arg node))))
           (error 'crisp-type-error
                  :message (format nil "(~(~a~) x): x is ~(~a~), which needs a scale: (to-float x scale)."
                                   name (get-single-value-type (semantic-value-cast-arg node)))
                  :source-location location))
         node)))))

(defun analyze-to-q-narrow (expr env context location)
  "(%to-q-narrow Q X M): compiler-made, from (to-Q D M) as a store source.  X is one element of an
   accumulator.  The accumulator keeps its fields at the primitive, so X is a plain integer here."
  (destructuring-bind (target x multiplier) (rest expr)
    (%qint-narrow-node target
                       (analyze-expression x env context (append location '(2)))
                       (analyze-expression multiplier env context (append location '(3)))
                       target location)))

(defun analyze-q-raw-float (expr env context location)
  "(%q-raw-float X LIKE): compiler-made by the backward rules.  X's value at LIKE's float type, with no
   scale.  A non-scalar X is left alone, so a basic-type (*! vec vec) keeps its old backward."
  (destructuring-bind (x like) (rest expr)
    (let* ((node (analyze-expression x env context (append location '(1))))
           (like-node (analyze-expression like env context (append location '(2))))
           (type (get-single-value-type node)))
      (if (%accum-numeric-parts type)
          (%cast-node (%cast-node node (get-type-base type) location)
                      (get-single-value-type like-node) location)
          node))))

(defun %qint-range (target)
  "(values LO HI), the integers TARGET can hold."
  (multiple-value-bind (cat bits) (%accum-numeric-parts target)
    (if (eq cat :signed-int)
        (values (- (expt 2 (1- bits))) (1- (expt 2 (1- bits))))
        (values 0 (1- (expt 2 bits))))))

(defun analyze-q-ste (expr env context location)
  "(%q-ste KIND Q X Y): the straight-through estimate of d(to-Q X Y) / dX (KIND :value) or / dY (KIND
   :scale).  The backward walk has no types, and which rule applies depends on whether X is an
   accumulator, so it emits this and the choice happens here.  Both operands are ANF atoms, which makes
   analyzing them again safe.  Zero on the rails: a saturated value no longer follows its input."
  (destructuring-bind (kind target x y) (rest expr)
    (let* ((accum-p (eq (qint-role (get-single-value-type
                                    (analyze-expression x env context (append location '(3)))))
                        :accum)))
      (flet ((op (name &rest args) (cons (%185-crisp-sym name) args))
             (raw (form) (list (%185-crisp-sym "%Q-RAW-FLOAT") form y)))
        (multiple-value-bind (lo hi) (%qint-range target)
          (let* ((value (if accum-p (op "*" (raw x) y) (op "/" x y)))
                 (slope (ecase kind
                          (:value (if accum-p y (op "/" (raw 1) y)))
                          (:scale (if accum-p (raw x) (op "-" (raw 0) (op "/" x (op "*" y y)))))))
                 (live (raw (op "IF" (op "AND" (op ">=" value (raw lo)) (op "<=" value (raw hi))) 1 0))))
            (log:debug "analyze-q-ste: ~a ~a accum=~a" kind target accum-p)
            (analyze-expression (op "*" slope live) env context location)))))))

(defun %register-accum-analyzers ()
  "Registers the endeavour 203 and 205 analyzers by name in both packages, and forgets the last
   compile's quantized types.
   Endeavour 206: also the microfloat blocks and their forms."
  (clrhash *microfloat-blocks*)
  (clrhash *qint-roles*)
  (let ((pkgs (list (find-package :crisp-language) (find-package :crisp.compiler))))
    (dolist (entry '(("*!" . analyze-accum-op) ("+!" . analyze-accum-op) ("-!" . analyze-accum-op)
                     ("WIDEN" . analyze-widen) ("TO-SAT" . analyze-to-sat)
                     ("%TO-Q-NARROW" . analyze-to-q-narrow)
                     ("%Q-RAW-FLOAT" . analyze-q-raw-float) ("%Q-STE" . analyze-q-ste)
                     ("TO-FLOAT" . analyze-scaled-float-cast) ("TO-DOUBLE" . analyze-scaled-float-cast)
                     ("TO-HALF" . analyze-scaled-float-cast) ("TO-BFLOAT16" . analyze-scaled-float-cast)))
      (dolist (pkg pkgs)
        (setf (gethash (intern (car entry) pkg) *expression-analyzers*) (cdr entry)))))
  (dolist (pkg (list (find-package :crisp-language) (find-package :crisp.compiler)))
    (setf (gethash (intern "%MF-STE" pkg) *expression-analyzers*) 'analyze-mf-ste
          (gethash (intern "%MF-BLOCK-SCALE" pkg) *expression-analyzers*) 'analyze-mf-block-scale)))

;;;; ----------------------------------------------------------------------
;;;; Endeavour 206 -- microfloat blocks: analysis
;;;; See tests/spec/206-microfloat-blocks/microfloat-blocks.md.
;;;; ----------------------------------------------------------------------

(defun %mf-block-of (form env context location)
  "Endeavour 206.  The type of FORM when it is a microfloat block, else NIL.  Analysis errors mean it is
   not one: the ordinary path reports them."
  (let ((type (handler-case (get-single-value-type (analyze-expression form env context location))
                (error () nil))))
    (and (microfloat-block-p type) type)))

(defun %mf-sym (fmt &rest args)
  "Endeavour 206.  The :crisp-language symbol named by FORMAT of FMT and ARGS."
  (intern (string-upcase (apply #'format nil fmt args)) (find-package :crisp-language)))

(defun %mf-refuse-code-compare (expr env context location)
  "Endeavour 206: min and max refuse microfloat codes.  Codes from different blocks have different
   scales, so comparing them means nothing."
  (dolist (arg (rest expr))
    (let ((type (handler-case (get-single-value-type (analyze-expression arg env context location))
                  (error () nil))))
      (when (%mf-format-type-p type)
        (error 'crisp-type-error
               :message (format nil "(~(~a~) ..) on ~(~a~) codes: codes from different blocks have different scales.  Compare (to-float w i) instead."
                                (symbol-name (first expr)) type)
               :source-location location)))))

(defun analyze-mf-block-scale (expr env context location)
  "(%mf-block-scale NAME X FIRST): the decoded scale of the block starting at FIRST.  A form of its own
   because the backward walk treats it as a constant: a straight-through estimate has no scale term."
  (destructuring-bind (name x first) (rest expr)
    (analyze-expression (list (%mf-sym "~a-decode-scale" name)
                              (list (%mf-sym "~a-block-scale" name) x first))
                        env context location)))

(defun analyze-mf-ste (expr env context location)
  "(%mf-ste NAME X SV): X through the block format at scale SV.  The backward walk passes X's adjoint
   straight through, which is why this is a form and not a plain call."
  (destructuring-bind (name x sv) (rest expr)
    (analyze-expression (list (%mf-sym "~a-fake-element" name) x sv) env context location)))

;;;; ----------------------------------------------------------------------
;;;; Endeavour 224 -- complex numbers (folded from the overlay, 2026-12-16)
;;;; See tests/spec/224-complex/complex.md.
;;;; ----------------------------------------------------------------------

(defparameter *224-struct-operator-words*
  '(("+" . "ADD") ("-" . "SUB") ("*" . "MUL") ("/" . "DIV")
    ("EXP" . "EXP") ("LOG" . "LOG") ("SQRT" . "SQRT") ("SIN" . "SIN") ("COS" . "COS") ("ABS" . "ABS"))
  "Endeavour 224: operator / math function name -> the word in S-<WORD>, the function an operation
   on a struct S calls.  Unary - is S-NEG.")

(defun %224-struct-family (type)
  "Endeavour 224: the family name of a STRUCT value of TYPE -- the template head of an instance
   ((complex float), COMPLEX_FLOAT -> COMPLEX) or the struct's own name (cpl) -- or NIL when TYPE is
   not a struct (a scalar, a record, a storage handle)."
  (let* ((ty (if (and (consp type) (= (length type) 1)) (first type) type))
         (inst (cond ((consp ty) (%224-struct-instance-symbol ty))
                     ((and ty (symbolp ty) (not (keywordp ty))) ty)
                     (t nil))))
    (when (and inst (%crisp-struct-type-p inst))
      (cl:cond
        ((consp ty) (first ty))
        (t (let ((u (ignore-errors (unmangle-template-struct-name inst))))
             (if (and (consp u) (symbolp (first u)) (%224-struct-template-p (first u)))
                 (first u)
                 inst)))))))

(defun %224-struct-operator-function (family word kinds)
  "Endeavour 224: the symbol of the function an operation WORD on FAMILY calls, given the operand
   KINDS (:struct / :scalar per operand): S-WORD, S-WORD-SCALAR (struct, scalar), S-SCALAR-WORD
   (scalar, struct).  Found in crisp-language, where the prelude and user code are read; NIL if no
   such symbol has been read."
  (let* ((fam (symbol-name family))
         (name (cl:cond
                 ((equal kinds '(:struct :scalar)) (format nil "~a-~a-SCALAR" fam word))
                 ((equal kinds '(:scalar :struct)) (format nil "~a-SCALAR-~a" fam word))
                 (t (format nil "~a-~a" fam word)))))
    (values (find-symbol name :crisp-language) name)))

(defun %224-try-struct-operator (op expr env context location)
  "Endeavour 224: when an operand of EXPR = (OP args..) is a struct, the semantic node of the call
   the operation stands for (see *224-struct-operator-words*); NIL otherwise, so OP's own analyzer
   runs.  A longer (+ a b c) folds left into (+ (+ a b) c)."
  (let* ((opname (symbol-name op))
         (word (cdr (assoc opname *224-struct-operator-words* :test #'string=)))
         (args (rest expr)))
    (when (and word args)
      (let* ((types (loop for a in args
                          for i from 1
                          collect (ignore-errors
                                   (semantic-node-type
                                    (analyze-expression a env context (append location (list i)))))))
             (families (mapcar #'%224-struct-family types)))
        (when (some #'identity families)
          (let ((family (find-if #'identity families)))
            (unless (every (lambda (f) (or (null f) (string= (symbol-name f) (symbol-name family)))) families)
              (error 'crisp-compiler-error
                     :message (format nil "(~(~a~) ..) mixes structs of different kinds (~{~(~a~)~^, ~})" op
                                      (remove nil families))
                     :source-location location))
            (cl:cond
              ;; fold (+ a b c ..) into (+ (+ a b) c ..)
              ((> (length args) 2)
               (log:debug "224: (~a ..) on ~a: folding ~d operands" op family (length args))
               (analyze-expression `(,op (,op ,(first args) ,(second args)) ,@(cddr args)) env context location))
              (t
               (let* ((kinds (mapcar (lambda (f) (if f :struct :scalar)) families))
                      (word (if (and (= (length args) 1) (string= opname "-")) "NEG" word)))
                 (multiple-value-bind (fn name) (%224-struct-operator-function family word kinds)
                   (unless (and fn (or (gethash fn *function-table*) (gethash fn *template-registry*)))
                     (error 'crisp-compiler-error
                            :message (format nil "(~(~a~)~{ ~(~a~)~}): an operand is a ~(~a~), so this calls the function ~(~a~), and there is none.  An operation on a struct S calls S-add, S-sub, S-mul, S-div, S-neg (unary -), S-exp, S-log, S-sqrt, S-sin, S-cos, S-abs -- with -scalar / scalar- for a real operand on the right / left (S-mul-scalar, S-scalar-mul)"
                                             op args family name)
                            :source-location location))
                   (log:debug "224: (~a ..) on ~a ~s -> (~a ..)" op family kinds fn)
                   (analyze-expression `(,fn ,@args) env context location)))))))))))

(defvar *224-operator-wrappers* (make-hash-table :test 'eq)
  "Endeavour 224: analyzer key -> the struct-dispatching wrapper installed for it, so a repeated
   initialize-compiler never wraps a wrapper.")

(defun %224-install-struct-operator-dispatch ()
  "Endeavour 224: wraps the *expression-analyzers* entry of every operator and math function in
   *224-struct-operator-words* (each key, any package) so a struct operand dispatches to its
   S-<word> function (%224-try-struct-operator).  The operator's own analyzer runs FIRST and the
   dispatch only when it signals -- analyzing the operands up front would double the work at every
   nesting level of an arithmetic expression."
  (let ((keys nil))
    (maphash (lambda (k v)
               (declare (ignore v))
               (when (and (symbolp k) (assoc (symbol-name k) *224-struct-operator-words* :test #'string=))
                 (push k keys)))
             *expression-analyzers*)
    (dolist (k keys)
      (let ((current (gethash k *expression-analyzers*)))
        (unless (eq current (gethash k *224-operator-wrappers*))
          (let* ((orig current)
                 (wrapper (lambda (expr env context location)
                            ;; The operator's own analyzer first: a primitive operation pays
                            ;; nothing.  Only when it refuses (every one does, for a struct
                            ;; operand) are the operands looked at; with no struct among them the
                            ;; original error stands.
                            (handler-case (funcall orig expr env context location)
                              (error (e)
                                (or (%224-try-struct-operator k expr env context location)
                                    (error e)))))))
            (setf (gethash k *224-operator-wrappers*) wrapper
                  (gethash k *expression-analyzers*) wrapper)))))
    (log:debug "224: struct operator dispatch on ~s" keys)))

;;;; ----------------------------------------------------------------------
;;;; Endeavour 225 -- in-kernel FFT (folded from the overlay, 2026-12-19)
;;;; See tests/spec/225-fft/fft.md.
;;;; ----------------------------------------------------------------------

(defvar *225-scratch-tiles* (make-hash-table :test 'equal)
  "Endeavour 225: (FUNCTION . TILE-SYMBOL) -> plist (:n N :elem ELEM-TYPE :layout :aos|:soa
   :address-space AS) for each scratch tile a function binds, recorded by the scratch analyzers.
   fft! reads its tile's compile-time length here: a scratch tile's TYPE does not carry it.")

(defvar *225-fft-counter* 0 "Endeavour 225: fresh-name counter for fft! expansions.")

(defvar *225-scan-soa-tiles* (make-hash-table :test #'equal)
  "Endeavour 225 step 4: Pass 1's record of the scratch SOA tiles, (fn . binding) -> (STRUCT-TYPE N),
   from (%soa-over-scratch STRUCT-TYPE AS N storage).  *scratch-tile-dims* sees only an soa tile's
   ulong words, not its element type.")

(defparameter *225-fft-max-radix* 8
  "Endeavour 225: the largest radix fft! fuses its radix-2 stages into (8, 4 or 2).  A radix-2^r group
   keeps 2^r elements per thread in registers through r stages with one barrier, where radix 2 takes r
   barriers.  Was 2 while BUG 210 (a non-convergent barrier, duplicated by SimplifyCFG) made fused
   stages miscompute on the BMG.")

(defun analyze-225-bit-reverse (expr env context location)
  "Endeavour 225 (step 2): (op-bit-reverse x) -- the bits of integer X in reverse order (bit 0 swaps
   with the top bit), the result of X's own type.  ONE instruction: llvm.bitreverse, which is PTX
   brev.b32 / brev.b64 and SPIR-V OpBitReverse.  The radix-2 FFT's bit-reversed index of i over
   B bits is (shift-right (op-bit-reverse i) (- width B)) -- the prelude's reverse-index."
  (let ((args (rest expr)))
    (unless (= (length args) 1)
      (error 'crisp-compiler-error
             :message (format nil "op-bit-reverse takes 1 argument; got ~a" (length args))
             :source-location location))
    (let* ((node (analyze-expression (first args) env context (append location (list 1))))
           (ty (get-single-value-type node)))
      (unless (%185-int-category-p ty)
        (error 'crisp-compiler-error
               :message (format nil "op-bit-reverse: the operand must be an integer; got ~(~a~)" ty)
               :source-location location))
      (log:debug "225: op-bit-reverse on a ~(~a~)" ty)
      (make-semantic-hw-op :op '%225-bit-reverse :type ty :args (list node)
                           :source-location location))))

(defun %225-cl (name)
  "Endeavour 225: the crisp-language symbol NAME -- the package user Crisp, and so generated Crisp, is
   read in."
  (intern name :crisp-language))

(defun %225-ul (n)
  "Endeavour 225: the Crisp ulong literal N (the symbol 5UL)."
  (%225-cl (format nil "~DUL" n)))

(defun %225-real-literal (x type)
  "Endeavour 225: the Crisp literal of real X as TYPE: a single-float for float, a D literal (read as
   a full double since BUG 205) for double."
  (if (eq type 'double)
      (%225-cl (let ((*read-default-float-format* 'double-float))
                 (format nil "~AD" (coerce x 'double-float))))
      (coerce x 'single-float)))

(defun %225-twiddle-tables (n inverse)
  "Endeavour 225: two lists of N/2 doubles, the real and imaginary parts of w^k, k = 0 .. N/2-1, where
   w = e^(-2 pi i/N) (or e^(+2 pi i/N) when INVERSE).  Computed in double; EXACT at the quarter turns
   (k = 0 and k = N/4), where the rounded cos / sin would leave a 6e-17 residue."
  (let ((re nil) (im nil) (sign (if inverse 1d0 -1d0)))
    (dotimes (k (floor n 2))
      (cond ((zerop k) (push 1d0 re) (push 0d0 im))
            ((= (* 4 k) n) (push 0d0 re) (push sign im))
            (t (let ((a (/ (* 2 pi k) n)))
                 (push (cos a) re)
                 (push (* sign (sin a)) im)))))
    (values (nreverse re) (nreverse im))))

(defun %225-fft-scale (n norm inverse)
  "Endeavour 225: the scale of the transform (design doc, FFT chapter, \"Conventions\"): for fft!
   :backward 1, :ortho 1/sqrt(N), :forward 1/N, :none 1; ifft! :backward 1/N, :ortho 1/sqrt(N),
   :forward 1, :none 1."
  (ecase norm
    (:backward (if inverse (/ 1d0 n) 1d0))
    (:ortho (/ 1d0 (sqrt (coerce n 'double-float))))
    (:forward (if inverse 1d0 (/ 1d0 n)))
    (:none 1d0)))

(defun analyze-225-const-table-ref (expr env context location)
  "Endeavour 225: (%225-const-table-ref i v0 v1 ...) -- element I (a ulong) of the table of the
   float or double LITERALS v0 v1 ..., stored as an initialized constant in the target's constant
   address space (PTX .const, SPIR-V UniformConstant).  Internal: fft!'s twiddle tables are the user.
   Also (%225-const-table-ref i :float|:double NAME x0 x1 ...): the x are raw Lisp reals made into
   literals of that type here (a double keeps full precision), and NAME (a string) is the global's
   name, so every reference to one table shares one global."
  (destructuring-bind (op idx &rest vals) expr
    (declare (ignore op))
    (let* ((typed (keywordp (first vals)))
           (ty (and typed (if (eq (first vals) :double) 'double 'float)))
           (name (and typed (second vals)))
           (raw (if typed (cddr vals) vals))
           (inode (analyze-expression idx env context (append location (list 1))))
           (vnodes (if typed
                       (loop for x in raw
                             collect (make-semantic-literal :value-type ty
                                                            :value (if (eq ty 'double)
                                                                       (coerce x 'double-float)
                                                                       (coerce x 'single-float))
                                                            :source-location location))
                       (loop for v in raw for k from 2
                             collect (analyze-expression v env context (append location (list k))))))
           (ty (or ty (and vnodes (get-single-value-type (first vnodes))))))
      (unless vnodes
        (error 'crisp-compiler-error :message "%225-const-table-ref needs at least one value"
                                     :source-location location))
      (unless (eq (get-single-value-type inode) 'ulong)
        (error 'crisp-compiler-error
               :message (format nil "%225-const-table-ref: the index must be a ulong; got ~(~a~)"
                                (get-single-value-type inode))
               :source-location location))
      (unless (and (member ty '(float double))
                   (every (lambda (n) (and (semantic-literal-p n) (eq (get-single-value-type n) ty)))
                          vnodes))
        (error 'crisp-compiler-error
               :message "%225-const-table-ref: the values must be float or double literals, all one type"
               :source-location location))
      (log:debug "225: constant table ~a of ~d ~(~a~)" (or name "(anonymous)") (length vnodes) ty)
      (make-semantic-hw-op :op '%225-const-table-ref :type ty :args (cons inode vnodes)
                           :source-location location))))

(defun %225-declared-local-size (context)
  "Endeavour 225: the kernel's literal (local-size :set-to W) thread count, as %208-declared-local-size
   gives it -- or, while a BACKWARD kernel NAME_GRAD is analyzed, its forward kernel NAME's: the
   backward kernel's dispatch declarations are stored only after its body is analyzed, and it
   launches with the forward's geometry (the metacrisp of both says so).  NIL when unknown."
  (or (%208-declared-local-size context)
      (let* ((f (and context (compiler-context-current-compiling-function context)))
             (nm (and f (symbolp f) (symbol-name f)))
             (fwd (and nm (> (length nm) 5) (string-equal "_GRAD" nm :start2 (- (length nm) 5))
                       (find-symbol (subseq nm 0 (- (length nm) 5)) (symbol-package f))))
             (decl (and fwd (getf (gethash fwd *kernel-dispatch-declarations*) :local-size)))
             (pos (and (consp decl)
                       (position-if (lambda (x) (and (symbolp x) (string-equal (symbol-name x) "SET-TO"))) decl)))
             (dims (and pos (nth (1+ pos) decl))))
        (log:debug "225: ~a -> forward ~a's local-size ~s" f fwd decl)
        (cond ((integerp dims) dims)
              ((and (consp dims) (every #'integerp dims)) (reduce #'* dims))
              (t nil)))))

(defun %225-fft-stage-plan (log2n max-r)
  "Endeavour 225: how the LOG2N radix-2 stages are grouped into fused stages, as a list of stage
   counts (each 1 .. MAX-R, MAX-R = log2 of *225-fft-max-radix*).  As many groups of MAX-R as fit; a
   remainder of 1 borrows from the last full group so no fused stage is a lone radix-2 unless N = 2
   or MAX-R is 1: 10 stages at radix 8 are 3 3 2 2, not 3 3 3 1."
  (cond ((<= log2n max-r) (list log2n))
        ((= max-r 1) (make-list log2n :initial-element 1))
        (t (multiple-value-bind (q rem) (floor log2n max-r)
             (cond ((zerop rem) (make-list q :initial-element max-r))
                   ((and (= rem 1) (>= max-r 3))
                    (append (make-list (1- q) :initial-element max-r) (list (1- max-r) 2)))
                   (t (append (make-list q :initial-element max-r) (list rem))))))))

(defun %225-fft-exchange-name (tile)
  "Endeavour 225 step 4: the DETERMINISTIC binding name of TILE's fp32 exchange buffer,
   <TILE>-FFT-EXCHANGE in TILE's package.  Pass 1 and analysis must build the same name: codegen finds
   the implicit parameter by rebuilding <binding>_FROM_<fn>_<n>."
  (intern (format nil "~a-FFT-EXCHANGE" (symbol-name tile))
          (or (symbol-package tile) (find-package :crisp-language))))

(defun %225-16bit-real-p (type)
  "Endeavour 225 step 4: T if TYPE (a symbol, any package) names half or bfloat16."
  (and (symbolp type) type
       (member (symbol-name type) '("HALF" "BFLOAT16") :test #'string-equal)
       t))

(defun %225-scan-16bit-element-p (elem)
  "Endeavour 225 step 4 (Pass 1): T if a scratch tile's element type ELEM is 16-bit -- HALF /
   BFLOAT16 itself (a planar part), (COMPLEX HALF) / (COMPLEX BFLOAT16), or the instance struct
   COMPLEX_HALF / COMPLEX_BFLOAT16."
  (cl:cond
    ((consp elem)
     (and (symbolp (first elem)) (string-equal (symbol-name (first elem)) "COMPLEX")
          (%225-16bit-real-p (second elem))))
    ((and (symbolp elem) elem)
     (or (%225-16bit-real-p elem)
         (member (symbol-name elem) '("COMPLEX_HALF" "COMPLEX_BFLOAT16") :test #'string-equal)))
    (t nil)))

(defun %225-fft-exchange-let (xch n body)
  "Endeavour 225 step 4: (let ((XCH (make-scratch-vector float 2N))) BODY) -- the one form both Pass 1
   (with BODY nil) and analysis use, so they register and find the same scratch."
  `(,(%225-cl "LET") ((,xch (,(%225-cl "MAKE-SCRATCH-VECTOR") ,(%225-cl "FLOAT") ,(* 2 n))))
    ,body))

(defun %225-fft-with-exchange (tile n w type inverse scale re-acc im-acc)
  "Endeavour 225 step 4: the transform of TILE (%225-fft-expansion).  A 16-bit TYPE (half / bfloat16)
   computes in fp32 through the exchange buffer <TILE>-FFT-EXCHANGE bound around it
   (%225-fft-exchange-let); the tile is read once (converted up) and written once (rounded to TYPE)."
  (if (%225-16bit-real-p type)
      (let ((xch (%225-fft-exchange-name tile)))
        (log:debug "225 step 4: ~a holds ~(~a~); fp32 exchange buffer ~a (~d floats)" tile type xch (* 2 n))
        (%225-fft-exchange-let
         xch n
         (%225-fft-expansion tile n w 'float inverse scale re-acc im-acc :xch xch :store-type type)))
      (%225-fft-expansion tile n w type inverse scale re-acc im-acc)))

(defun %225-scan-fft-exchange (op args)
  "Endeavour 225 step 4 (Pass 1): when (OP . ARGS) -- fft!, ifft! or %225-fft-planar! -- transforms a
   16-bit tile, scan the exchange buffer's LET (%225-fft-exchange-let) so Pass 1 registers it as an
   implicit scratch parameter, exactly where analysis will bind it."
  (let* ((tile (first args))
         (fn (compiler-context-scanning-function-name *compiler-context*))
         (key (cons fn tile))
         (soa (and (symbolp tile) (gethash key *225-scan-soa-tiles*)))
         (dims (and (symbolp tile) (not soa) (gethash key *scratch-tile-dims*)))
         (elem (if soa (first soa) (getf dims :element-type)))
         (n (if soa (second soa) (first (getf dims :box-dims)))))
    (log:debug "225 step 4 Pass 1: ~a of ~a in ~a: element ~s, N ~s" op tile fn elem n)
    (when (and (integerp n) (%225-scan-16bit-element-p elem))
      (log:debug "225 step 4 Pass 1: registering ~a" (%225-fft-exchange-name tile))
      (scan-form (%225-fft-exchange-let (%225-fft-exchange-name tile) n nil)))))

(macrolet ((def-225-fft-scanners (&rest names)
             `(progn
                ,@(loop for name in names
                        append (loop for pkg in '(:crisp.compiler :crisp-language)
                                     collect `(defmethod scan-operator :before
                                                  ((op (eql (intern ,name (find-package ,pkg)))) args)
                                                (%225-scan-fft-exchange op args)))))))
  (def-225-fft-scanners "FFT!" "IFFT!" "%225-FFT-PLANAR!"))

(defmethod scan-operator :before ((op (eql '%soa-over-scratch)) args)
  "Endeavour 225 step 4: Pass 1 records an soa scratch tile's element struct and length
   (*225-scan-soa-tiles*) under the binding being scanned, for a later fft! of it."
  (let ((b (compiler-context-current-binding-name *compiler-context*))
        (fn (compiler-context-scanning-function-name *compiler-context*)))
    (when (and b (integerp (third args)))
      (setf (gethash (cons fn b) *225-scan-soa-tiles*) (list (first args) (third args))))))

(defun %225-fft-expansion (tile n w type inverse scale re-acc im-acc &key xch store-type)
  "Endeavour 225: the Crisp code of an in-place DIT FFT of TILE's N points by a workgroup of W threads
   (W a power of two), element type TYPE (float / double).  RE-ACC / IM-ACC are the accessor symbols of
   the real and imaginary parts, (real~ tile i) / (imag~ tile i) -- or functions of i returning the
   place (the planar form's (~ re-tile i)).  Natural-order output.
     sync -> swap (e, reverse(e)) for e < reverse(e) -> sync -> per FUSED stage (radix 2^r, starting at
     radix-2 stage s, half = 2^s): each thread takes groups b = 0 .. N/2^r - 1, W at a time; group b is
     the 2^r elements  base + m half  (m = 0 .. 2^r - 1), base = 2^r half (b >> s) + (b mod half),
     loaded into registers; then for t = 0 .. r-1 the radix-2 stage s+t pairs m with m + 2^t (bit t of
     m clear) with twiddle W_N^k, k = (pos + (m mod 2^t) half) * N / 2^(s+t+1); then written back -> sync.
   The groups of one fused stage are disjoint, so a thread reads and writes its own group with no
   barrier in between.  SCALE multiplies the last fused stage's results (omitted when 1).  The
   twiddles go to %225-const-table-ref as RAW doubles with the type keyword (the table's analyzer
   makes them literals of TYPE).  *225-fft-max-radix* picks the fusion (%225-fft-stage-plan).
   Step 4 (C9): with XCH -- a float scratch vector of 2N, re at i and im at N + i -- the tile holds
   STORE-TYPE (half / bfloat16) and TYPE is float.  The bit reversal is then an out-of-place permute
   into XCH (converting up), every stage works in XCH, and the LAST stage writes the tile through
   (to-<store-type> ...): the only rounding to 16 bits is that final store.
   Endeavour 226 step 4: the working layout is SWIZZLED (%226-fft-swizzle-p): element i lives at
   i XOR ((i >> 4) & m), m = min(15, N/16 - 1), which takes the fused stages' shared-memory accesses from up
   to 16-way bank conflicts to the 2 wavefronts a 64-bit access needs (measured on the H100: 122.6 -> ~55 us
   at N = 1024).  The in-place bit-reversal swap becomes a register-held permute: each thread loads its N/W
   elements (natural order, conflict-free), a barrier, then writes each to swz(reverse(e)).  Without XCH a
   register-held un-swizzle closes the transform (load swz(e), barrier, write e), so the tile the user sees
   is in natural order as before.  With XCH the last stage already writes the tile in natural order.
   Endeavour 226 step 4b: with %226-fft-twiddle-base-p the twiddles come from ONE interleaved table (cos k,
   sin k at 2k, 2k + 1: a single 64-bit read) and each radix-2 layer t of a fused stage reads only W_N^(pos
   stride); its other butterflies multiply that by the exact constant W_(2^(t+1))^j (j = m mod 2^t, a swap
   at the quarter turns).  A radix-8 stage reads 3 twiddles instead of 7 (measured on the H100: the twiddle
   reads were ~11 of fft!'s 57 us at N = 1024)."
  (let* ((id (incf *225-fft-counter*))
         (log2n (1- (integer-length n)))
         (max-r (1- (integer-length (max 2 *225-fft-max-radix*))))
         (plan (%225-fft-stage-plan log2n max-r))
         (lid (%225-cl (format nil "%FFT~D-LID" id)))
         (tname (format nil "~(~a~)_~d~:[~;_inv~]" type n inverse))
         (tkey (if (eq type 'double) :double :float))
         (swizzle-p (%226-fft-swizzle-p n w))
         (tw-base-p (%226-fft-twiddle-base-p))
         (swz-mask (min 15 (1- (floor n 16)))))
    (log:debug "225: fft expansion N = ~d, W = ~d, ~(~a~), fused stages ~s, exchange ~a (~(~a~) storage)"
               n w type plan xch store-type)
    (log:debug "226: fft expansion N = ~d, W = ~d: swizzled working layout ~:[off~;on (mask ~d)~]" n w swizzle-p swz-mask)
    (log:debug "226: fft expansion N = ~d: twiddles ~:[two tables, one read per butterfly~;one interleaved table, one read per layer~]" n tw-base-p)
    (multiple-value-bind (tre tim) (%225-twiddle-tables n inverse)
      (labels ((s (name) (%225-cl (format nil "%FFT~D-~A" id name)))
               (op (name) (%225-cl name))
               (re (i) (if (functionp re-acc) (funcall re-acc i) (list re-acc tile i)))
               (im (i) (if (functionp im-acc) (funcall im-acc i) (list im-acc tile i)))
               ;; the working storage of the stages: XCH when given (step 4), else the tile
               (swz (i)
                 ;; 226: the working index of element I (identity unless swizzle-p)
                 (if swizzle-p
                     (list (op "LOGXOR") i
                           (list (op "LOGAND") (list (op "SHIFT-RIGHT") i (%225-ul 4)) (%225-ul swz-mask)))
                     i))
               (xre (i) (if xch (list (op "~") xch (swz i)) (re (swz i))))
               (xim (i) (if xch (list (op "~") xch (list (op "+") (swz i) (%225-ul n))) (im (swz i))))
               (rev (e)
                 `(,(op "SHIFT-RIGHT") (,(op "OP-BIT-REVERSE") ,e) ,(%225-ul (- 64 log2n))))
               (held-move (tag src-re src-im dst-re dst-im dst-index)
                 ;; 226: every thread loads its N/W elements e = lid + jW into registers (SRC-RE / SRC-IM of
                 ;; e), a barrier, then writes each to (DST-INDEX e) through DST-RE / DST-IM.  Out of place in
                 ;; effect, in one buffer: the barrier separates every read from every write.
                 (let* ((rounds (ceiling n w))
                        (guard (< n w))
                        (es (loop for j below rounds collect (s (format nil "~a-E~D" tag j))))
                        (vrs (loop for j below rounds collect (s (format nil "~a-VR~D" tag j))))
                        (vis (loop for j below rounds collect (s (format nil "~a-VI~D" tag j)))))
                   `(,(op "LET")
                     (,@(loop for j below rounds
                              for e in es for vr in vrs for vi in vis
                              append (list (list e (if guard
                                                       `(,(op "LOGAND") ,lid ,(%225-ul (1- n)))
                                                       `(,(op "+") ,lid ,(%225-ul (* j w)))))
                                           (list vr (funcall src-re e))
                                           (list vi (funcall src-im e)))))
                     (,(op "SYNC-WORKGROUP"))
                     ,@(loop for e in es for vr in vrs for vi in vis
                             append (let ((writes `((,(op "SET!") ,(funcall dst-re (funcall dst-index e)) ,vr)
                                                     (,(op "SET!") ,(funcall dst-im (funcall dst-index e)) ,vi))))
                                       (if guard
                                           (list `(,(op "WHEN") (,(op "<") ,lid ,(%225-ul n)) ,@writes))
                                           writes))))))
               (entry-pass ()
                 ;; 226: natural tile -> swizzled, bit-reversed working layout
                 (held-move "IN" #'re #'im #'xre #'xim #'rev))
               (exit-pass ()
                 ;; 226: swizzled working layout -> the natural tile
                 (held-move "OUT" #'xre #'xim #'re #'im #'identity))
               (lit (x) (%225-real-literal x type))
               (over-threads (count var body-fn)
                 ;; VAR runs over 0 .. COUNT-1, W at a time, with a guard when W does not divide it.
                 (let ((rounds (ceiling count w)))
                   (if (= rounds 1)
                       `(,(op "LET") ((,var ,lid))
                         ,(if (< count w)
                              `(,(op "WHEN") (,(op "<") ,var ,(%225-ul count)) ,(funcall body-fn))
                              (funcall body-fn)))
                       (let ((j (s "J")))
                         `(,(op "DOTIMES") (,j ,rounds)
                           (,(op "LET") ((,var (,(op "+") ,lid
                                                (,(op "*") (,(op "TO-ULONG") ,j) ,(%225-ul w)))))
                            ,(funcall body-fn)))))))
               (table (k name values)
                 `(,(op "%225-CONST-TABLE-REF") ,k ,tkey ,(format nil "__crisp_fft_~a_~a" name tname)
                   ,@values))
               (table-cs (k part)
                 ;; 226: the interleaved table (cos k, sin k) at 2k, 2k + 1 -- one 64-bit read
                 `(,(op "%225-CONST-TABLE-REF")
                   ,(if (zerop part)
                        `(,(op "*") ,k ,(%225-ul 2))
                        `(,(op "+") (,(op "*") ,k ,(%225-ul 2)) ,(%225-ul 1)))
                   ,tkey ,(format nil "__crisp_fft_cs_~a" tname)
                   ,@(loop for a in tre for b in tim append (list a b))))
               (const-times (cr ci xr xi)
                 ;; 226: (cr + i ci)(xr + i xi) for an exact constant; the quarter turns are a swap
                 (cond ((and (= cr 0) (= ci -1)) (values xi `(,(op "*") ,(lit -1d0) ,xr)))
                       ((and (= cr 0) (= ci 1)) (values `(,(op "*") ,(lit -1d0) ,xi) xr))
                       (t (values `(,(op "-") (,(op "*") ,(lit cr) ,xr) (,(op "*") ,(lit ci) ,xi))
                                  `(,(op "+") (,(op "*") ,(lit ci) ,xr) (,(op "*") ,(lit cr) ,xi))))))
               (fused-stage (s0 r last)
                 ;; r radix-2 stages starting at stage s0, fused in registers
                 (let* ((half (expt 2 s0))
                        (m-count (expt 2 r))
                        (b (s (format nil "B~D" s0)))
                        (pos (s (format nil "POS~D" s0)))
                        (base (s (format nil "BASE~D" s0)))
                        (vr (loop for m below m-count collect (s (format nil "S~D-VR~D" s0 m))))
                        (vi (loop for m below m-count collect (s (format nil "S~D-VI~D" s0 m))))
                        (idx (lambda (m) `(,(op "+") ,base ,(%225-ul (* m half))))))
                   (over-threads
                    (floor n m-count) b
                    (lambda ()
                      `(,(op "LET")
                        ((,pos (,(op "LOGAND") ,b ,(%225-ul (1- half))))
                         (,base (,(op "+") (,(op "*") (,(op "SHIFT-RIGHT") ,b ,(%225-ul s0))
                                             ,(%225-ul (* m-count half)))
                                 ,pos))
                         ,@(loop for m below m-count
                                 append (list (list (nth m vr) (xre (funcall idx m)))
                                              (list (nth m vi) (xim (funcall idx m))))))
                        ;; the r radix-2 stages, in registers
                        ,@(loop for tt below r
                                append
                                (loop for m below m-count
                                      when (not (logbitp tt m))
                                        append
                                        (let* ((m2 (+ m (expt 2 tt)))
                                               (stride (floor n (expt 2 (+ s0 tt 1))))
                                               (k (s (format nil "S~D-T~D-K~D" s0 tt m)))
                                               (wr (s (format nil "S~D-T~D-WR~D" s0 tt m)))
                                               (wi (s (format nil "S~D-T~D-WI~D" s0 tt m)))
                                               (tr (s (format nil "S~D-T~D-TR~D" s0 tt m)))
                                               (ti (s (format nil "S~D-T~D-TI~D" s0 tt m)))
                                               (ar (nth m vr)) (ai (nth m vi))
                                               (br (nth m2 vr)) (bi (nth m2 vi)))
                                          (list
                                           `(,(op "LET")
                                             ,(if tw-base-p
                                                  ;; 226: W_N^(pos stride) from the table -- the same read for
                                                  ;; every butterfly of the layer, so it is CSE'd -- times the
                                                  ;; exact W_N^(j half stride) = W_(2^(tt+1))^j, j = m mod 2^tt
                                                  (let* ((j (mod m (expt 2 tt)))
                                                         (cidx (* j (floor n (expt 2 (+ tt 1)))))
                                                         (w0r (s (format nil "S~D-T~D-W0R~D" s0 tt m)))
                                                         (w0i (s (format nil "S~D-T~D-W0I~D" s0 tt m))))
                                                    (multiple-value-bind (er ei)
                                                        (if (zerop j)
                                                            (values w0r w0i)
                                                            (const-times (nth cidx tre) (nth cidx tim) w0r w0i))
                                                      `((,k (,(op "*") ,pos ,(%225-ul stride)))
                                                        (,w0r ,(table-cs k 0))
                                                        (,w0i ,(table-cs k 1))
                                                        (,wr ,er)
                                                        (,wi ,ei)
                                                        (,tr (,(op "-") (,(op "*") ,wr ,br) (,(op "*") ,wi ,bi)))
                                                        (,ti (,(op "+") (,(op "*") ,wr ,bi) (,(op "*") ,wi ,br))))))
                                                  `((,k (,(op "*") (,(op "+") ,pos ,(%225-ul (* (mod m (expt 2 tt)) half)))
                                                         ,(%225-ul stride)))
                                                    (,wr ,(table k "re" tre))
                                                    (,wi ,(table k "im" tim))
                                                    (,tr (,(op "-") (,(op "*") ,wr ,br) (,(op "*") ,wi ,bi)))
                                                    (,ti (,(op "+") (,(op "*") ,wr ,bi) (,(op "*") ,wi ,br)))))
                                             ;; the m2 half first: it needs the OLD a
                                             (,(op "SET!") ,br (,(op "-") ,ar ,tr))
                                             (,(op "SET!") ,bi (,(op "-") ,ai ,ti))
                                             (,(op "SET!") ,ar (,(op "+") ,ar ,tr))
                                             (,(op "SET!") ,ai (,(op "+") ,ai ,ti)))))))
                        ;; write back (scaled after the last fused stage)
                        ,@(loop for m below m-count
                                append (flet ((out (x) (if (and last (/= scale 1d0))
                                                           `(,(op "*") ,(lit scale) ,x)
                                                           x)))
                                         (if (and last xch)
                                             ;; step 4: the one rounding to STORE-TYPE
                                             (let ((to (op (format nil "TO-~A" store-type))))
                                               (list `(,(op "SET!") ,(re (funcall idx m)) (,to ,(out (nth m vr))))
                                                     `(,(op "SET!") ,(im (funcall idx m)) (,to ,(out (nth m vi))))))
                                             (list `(,(op "SET!") ,(xre (funcall idx m)) ,(out (nth m vr)))
                                                   `(,(op "SET!") ,(xim (funcall idx m)) ,(out (nth m vi))))))))))))
               (permute-pass ()
                 ;; step 4: tile[e] -> XCH[reverse(e)], up-converted; out of place, so no swap
                 (let ((e (s "E")) (r (s "R")))
                   (over-threads
                    n e
                    (lambda ()
                      `(,(op "LET")
                        ((,r (,(op "SHIFT-RIGHT") (,(op "OP-BIT-REVERSE") ,e) ,(%225-ul (- 64 log2n)))))
                        (,(op "SET!") ,(xre r) (,(op "TO-FLOAT") ,(re e)))
                        (,(op "SET!") ,(xim r) (,(op "TO-FLOAT") ,(im e))))))))
               (swap-pass ()
                 (let ((e (s "E")) (r (s "R")) (xr (s "XR")) (xi (s "XI")) (yr (s "YR")) (yi (s "YI")))
                   (over-threads
                    n e
                    (lambda ()
                      `(,(op "LET")
                        ((,r (,(op "SHIFT-RIGHT") (,(op "OP-BIT-REVERSE") ,e) ,(%225-ul (- 64 log2n)))))
                        (,(op "WHEN") (,(op "<") ,e ,r)
                         (,(op "LET") ((,xr ,(re e)) (,xi ,(im e)) (,yr ,(re r)) (,yi ,(im r)))
                          (,(op "SET!") ,(re e) ,yr) (,(op "SET!") ,(im e) ,yi)
                          (,(op "SET!") ,(re r) ,xr) (,(op "SET!") ,(im r) ,xi)))))))))
        (let ((sync `(,(op "SYNC-WORKGROUP"))))
          `(,(op "LET") ((,lid (,(op "GET-LOCAL-ID") 0)))
            ,sync
            ,(cond (xch (permute-pass)) (swizzle-p (entry-pass)) (t (swap-pass)))
            ,sync
            ,@(loop with s0 = 0
                    for (r . more) on plan
                    append (list (fused-stage s0 r (null more)) sync)
                    do (incf s0 r))
            ,@(when (and swizzle-p (not xch)) (list (exit-pass) sync))))))))

(defun analyze-225-fft (expr env context location)
  "Endeavour 225 (step 3): (fft! tile &key (norm :backward) (batch 1)) and (ifft! tile ...).  Checks
   the tile and the workgroup (each refusal says what to write -- design doc, FFT chapter, \"Limits
   and refusals\"), then analyzes the generated in-place radix-2 transform (%225-fft-expansion).
   Every thread of the workgroup must reach it: the expansion's barriers enforce that through the
   existing barrier rule.
   Step 4: a (complex half) / (complex bfloat16) tile computes in fp32 through a compiler-owned
   exchange buffer (%225-fft-with-exchange; Pass 1 registers it, %225-scan-fft)."
  (let* ((op (first expr))
         (inverse (string-equal (symbol-name op) "IFFT!"))
         (name (if inverse "ifft!" "fft!"))
         (tile (second expr))
         (keys (cddr expr))
         (norm (getf keys :norm :backward))
         (batch (getf keys :batch 1)))
    (flet ((refuse (fmt &rest args)
             (error 'crisp-compiler-error
                    :message (format nil "~a: ~?" name fmt args)
                    :source-location location)))
      (unless (member norm '(:backward :ortho :forward :none))
        (refuse ":norm must be one of :backward :ortho :forward :none; got ~s" norm))
      (unless (eql batch 1)
        (refuse ":batch greater than 1 is not supported yet; batch over the grid instead (one FFT per workgroup), got ~s" batch))
      (let* ((f (compiler-context-current-compiling-function context))
             (info (and (symbolp tile) (gethash (cons f tile) *225-scratch-tiles*))))
        (unless (and info (eq (getf info :address-space) :local))
          (refuse "the tile must be workgroup scratch (make-scratch-vector or make-scratch-soa-vector of (complex T)); ~(~a~) is not"
                  tile))
        (let* ((elem (getf info :elem))
               (struct (%225-scratch-struct-name elem))
               (parts (and struct (ignore-errors (unmangle-template-struct-name struct))))
               (complex-p (and (consp parts) (symbolp (first parts))
                               (string-equal (symbol-name (first parts)) "COMPLEX")))
               (type (and complex-p (second parts)))
               (type (and type (find (symbol-name type) '(float double half bfloat16)
                                     :key #'symbol-name :test #'string-equal)))
               (n (getf info :n))
               (w (%225-declared-local-size context)))
          (unless complex-p
            (refuse "the tile's elements must be (complex T); they are ~(~a~)" elem))
          (unless (and (integerp n) (<= 2 n 4096) (= n (expt 2 (1- (integer-length n)))))
            (refuse "the tile's N must be a power of two from 2 to 4096; ~(~a~) has ~a" tile n))
          (unless (and (integerp w) (plusp w) (= w (expt 2 (1- (integer-length w)))))
            (refuse "needs a literal (local-size :set-to W), W a power of two -- the transform's butterflies are spread over the workgroup's threads at compile time; got ~s" w))
          (unless (member type '(float double half bfloat16))
            (refuse "the tile's elements must be (complex float), (complex double), (complex half) or (complex bfloat16); they are (complex ~(~a~))" type))
          (log:debug "225: ~a ~a: N = ~d, ~(~a~) ~(~a~), W = ~d, norm ~(~a~)"
                     name tile n type (getf info :layout) w norm)
          (analyze-expression
           (%225-fft-with-exchange tile n w type inverse (%225-fft-scale n norm inverse)
                                   (%225-cl "REAL~") (%225-cl "IMAG~"))
           env context location))))))

(defun analyze-225-fft-planar (expr env context location)
  "Endeavour 225 (step 3, A|D): (%225-fft-planar! RE IM &key inverse (norm :backward)) -- the transform of
   the complex tile held as two scratch VECTORS, RE (real parts) and IM (imaginary parts), in place.
   Internal: --differentiate's per-member split of a complex scratch tile (%223-rewrite-scratch-soa)
   writes it in place of (fft! tile), and its VJP (registered below) is itself one of these on the
   adjoint vectors.  Same expansion as fft!, through (~ RE i) / (~ IM i).
   Step 4: half / bfloat16 vectors go through the fp32 exchange buffer (%225-fft-with-exchange)."
  (destructuring-bind (op re im &key inverse (norm :backward)) expr
    (declare (ignore op))
    (let* ((f (compiler-context-current-compiling-function context))
           (info (gethash (cons f re) *225-scratch-tiles*))
           (info-im (gethash (cons f im) *225-scratch-tiles*))
           (elem (getf info :elem))
           (type (and (symbolp elem)
                      (find (symbol-name elem) '(float double half bfloat16) :key #'symbol-name :test #'string-equal)))
           (n (getf info :n))
           (w (%225-declared-local-size context))
           (tilde (%225-cl "~")))
      (unless (and info info-im type (eql n (getf info-im :n)) (integerp w))
        (error 'crisp-compiler-error
               :message (format nil "%225-fft-planar!: ~(~a~) / ~(~a~) are not two float, double, half or bfloat16 scratch vectors of one length, or the workgroup size is unknown (~s ~s, W ~s)"
                                re im info info-im w)
               :source-location location))
      (log:debug "225: planar ~:[fft~;ifft~] over ~a / ~a: N = ~d, ~(~a~), W = ~d, norm ~(~a~)"
                 inverse re im n type w norm)
      (analyze-expression
       (%225-fft-with-exchange re n w type inverse (%225-fft-scale n norm inverse)
                               (lambda (i) (list tilde re i))
                               (lambda (i) (list tilde im i)))
       env context location))))

;;;; ----------------------------------------------------------------------
;;;; Endeavour 226 -- working FNO (folded from the overlay, 2026-12-20)
;;;; See tests/spec/226-working-FNO/working-FNO.md.
;;;; ----------------------------------------------------------------------

(defparameter *226-fft-swizzle* :ptx
  "Endeavour 226 step 4: where fft! / ifft! work in a swizzled shared-memory layout (%226-fft-swizzle-p,
   %225-fft-expansion): :ptx (the default) when *target-backend* is :ptx, T on every target, NIL nowhere.
   Measured at N = 64 .. 4096: on the H100 it removes the bank conflicts that were most of fft!'s time; on
   the BMG fft! was already at the memory floor and the swizzle's extra passes cost 5-60%.")

(defparameter *226-fft-swizzle-max-held* 16
  "Endeavour 226 step 4: the most elements per thread (N/W) the swizzled layout's register-held permutes
   may keep; above it fft! keeps 225's in-place swap pass and natural layout.")

(defparameter *226-fft-twiddle-base* :ptx
  "Endeavour 226 step 4b: where fft! / ifft! read one twiddle per radix-2 layer from an interleaved (cos, sin)
   table and make the layer's others with exact constants (%226-fft-twiddle-base-p, %225-fft-expansion): :ptx
   (the default) when *target-backend* is :ptx, T on every target, NIL nowhere.")

(defun %226-fft-swizzle-p (n w)
  "Endeavour 226 step 4: T if the fft! of N points by W threads uses the swizzled working layout: the switch
   is on for this target (*226-fft-swizzle*), N >= 32 (below it there is no bit above 4 to XOR in), and each thread holds at most
   *226-fft-swizzle-max-held* elements in the register-held permutes."
  (let ((on (and (if (eq *226-fft-swizzle* :ptx) (eq *target-backend* :ptx) *226-fft-swizzle*)
                 (>= n 32) (<= (ceiling n w) *226-fft-swizzle-max-held*))))
    (log:debug "226: swizzle for N = ~d, W = ~d on ~(~a~) (switch ~s): ~:[no~;yes~]"
               n w *target-backend* *226-fft-swizzle* on)
    (and on t)))

(defun %226-fft-twiddle-base-p ()
  "Endeavour 226 step 4b: T if this fft! expansion reads its twiddles one per layer from the interleaved table
   (*226-fft-twiddle-base* is on for this target)."
  (let ((on (if (eq *226-fft-twiddle-base* :ptx) (eq *target-backend* :ptx) *226-fft-twiddle-base*)))
    (log:debug "226: one twiddle read per layer on ~(~a~) (switch ~s): ~:[no~;yes~]"
               *target-backend* *226-fft-twiddle-base* on)
    (and on t)))

;;;; ===========================================================================================
;;;; Endeavour 228 -- scans, and segmented reduction on top of them.  Design and decision log:
;;;; tests/spec/228-scan/scan.md.
;;;;   scan-warp / scan-workgroup   value-shaped scans (D1), :inclusive / :exclusive (D2), :total (D3)
;;;;   scan-vec                     a whole-vector scan over a decoupled look-back (D4), in warp rounds
;;;;   reduce-segments              CSR offsets (D5): :thread / :warp / :workgroup / :flat / :auto
;;;;   offsets-from-flags,          the flags forms: one segmented pair scan, the elements split evenly
;;;;   reduce-segments-by-flags
;;;; A scan's binop need only be associative; every level combines earlier values on the LEFT (D6).
;;;; All are ANALYZED forms, not macros, so the autodiff walk sees them and their VJPs apply; Pass 1
;;;; scans the same expansions (the scan-operator methods at the end), so their scratch reaches the
;;;; kernel signature.
;;;; ===========================================================================================

(defparameter *228-segment-items-per-lane* 4
  "Endeavour 228, step 4.  K: the consecutive elements one lane folds per round in reduce-segments'
   :warp and :workgroup strategies.  A round covers warp-size * K consecutive elements, so it stays a
   coalesced span while each lane's K stay in order.  Provisional; tuned in step 6.")

(defparameter *228-scan-vec-per-lane* 4
  "Endeavour 228, step 6a.  Elements each lane holds in one round of scan-vec's warp walk: a round is
   warp-size * this many consecutive elements.  The loads of a round are independent, so this is also
   the loads in flight per lane.")

(defparameter *228-flags-per-lane* 8
  "Endeavour 228, step 6a.  Elements each lane holds in one round of the flags forms' warp walk: a
   round is warp-size * this many consecutive elements, its loads all issued before any is used.  8:
   the segmented warp scan per round is the flags forms' cost, so more per lane pays (BMG 2^24, flags
   giant: 4 -> 843 us, 8 -> 647, 16 -> 576, but uniform1 16 -> 854 against 8 -> 735).")

(defparameter *228-flat-per-lane* 8
  "Endeavour 228, step 6b.  Merge items each lane holds in one round of reduce-segments :flat: a round
   is warp-size * this many consecutive items of the merge of elements and segment ends.  8: best on
   the H100 (2^24 giant 162 us, against 195 at 16 and 304 at 2; uniform1 278 against 404), within 10%
   of the BMG's best (giant 1275 against 1146 at 16).")

(defparameter *228-segment-auto-thresholds* '(64 1024)
  "Endeavour 228, step 4 (R3); tuned in step 6c.  reduce-segments :auto, by the AVERAGE segment length
   N/S at run time: :thread up to the first, :warp up to the second, :workgroup above.  64: at 2^24 an
   average of 32 runs fastest on :thread (H100 76 us against :warp's 89; BMG 170 against 485) and 128
   on :warp (H100 33 against 76).  1024: at 1000 :warp still beats :workgroup (H100 35 against 49).
   The average cannot see skew -- one giant segment among short ones -- for which :flat is the answer.")

(defun %228-fail (control &rest args)
  "Endeavour 228.  Signals a crisp-compiler-error whose message is CONTROL formatted with ARGS, printing
   the user's forms as written (in :crisp-language, lower case), like %227-fail."
  (let ((*package* (or (find-package :crisp-language) *package*))
        (*print-case* :downcase))
    (error 'crisp-compiler-error :message (apply #'format nil control args) :source-location nil)))

(defun %228-scan-keys (op)
  "Endeavour 228.  The keys scan form OP accepts after its identity (and the mode word)."
  (if (string-equal (symbol-name op) "SCAN-WORKGROUP")
      '(:mode :total :local-scratch-vec)
      '(:mode :total)))

(defun %228-normalize-scan-form (expr)
  "Endeavour 228.  Scan form EXPR in its canonical shape, (OP FN VAR IDENTITY :mode M . KEYS): the optional
   bare mode word after the identity (:inclusive or :exclusive, D2) becomes a :mode key, inclusive when
   absent.  Idempotent.  Owns the scan's argument refusals: VAR and :total must name variables, the mode
   must be one of the two words, and the keys come in pairs from the form's own set.  Used by the
   analyzers, the Pass-1 scanner and the VJPs, so every pass sees the same form."
  (let* ((op (car expr))
         (name (string-downcase (symbol-name op)))
         (keys (%228-scan-keys op)))
    (when (< (length expr) 4)
      (%228-fail "~a takes a function, a variable and an identity: (~a #'+ v 0.0).  Got ~s."
                 name name expr))
    (destructuring-bind (fn var identity &rest tail) (cdr expr)
      (unless (and var (symbolp var) (not (keywordp var)))
        (%228-fail "~a: ~s is not a variable.  A scan rewrites its variable in place -- each thread's value becomes its prefix -- so it must name one: (let ((v ...)) (~a #'+ v 0.0) ...)."
                   name var name))
      (let ((mode nil))
        (when (and tail (keywordp (first tail)) (not (member (first tail) keys)))
          (if (member (first tail) '(:inclusive :exclusive))
              (setf mode (pop tail))
              (%228-fail "~a: ~s is not a scan mode.  After the identity the mode is :inclusive or :exclusive (inclusive when left out), then the keys ~{~s~^, ~}."
                         name (first tail) keys)))
        (unless (evenp (length tail))
          (%228-fail "~a: the keys after the identity come in pairs (~{~s~^, ~}), got ~s." name keys tail))
        (loop for (k v) on tail by #'cddr
              do (unless (member k keys)
                   (%228-fail "~a: ~s is not one of its keys (~{~s~^, ~})." name k keys))
                 (when (and (eq k :total) (not (and v (symbolp v) (not (keywordp v)))))
                   (%228-fail "~a: :total names a variable that receives the scan's total, in every thread -- (let ((tot 0.0)) (~a #'+ v 0.0 :total tot) ...) -- not ~s."
                              name name v)))
        (let ((m (or mode (getf tail :mode) :inclusive)))
          (unless (member m '(:inclusive :exclusive))
            (%228-fail "~a: the mode is :inclusive or :exclusive, not ~s." name m))
          `(,op ,fn ,var ,identity :mode ,m
                ,@(loop for (k v) on tail by #'cddr unless (eq k :mode) append (list k v))))))))

(defun %228-scan-warp-expand (expr)
  "Endeavour 228.  The forward lowering of a canonical (scan-warp FN VAR IDENTITY :mode M [:total T]).
   An inclusive Kogge-Stone scan in registers: log2(warp) rounds of shuffle-up, a lane at or above the
   distance combining the lower lane's value on the LEFT (so a non-commutative FN is scanned in lane
   order).  The total is the last lane's inclusive value, broadcast.  :exclusive then shifts the
   inclusive values up one lane, lane 0 taking IDENTITY.  A plain function, not a macro: the VJP
   registry must see the unexpanded construct (BUG 081)."
  (destructuring-bind (op fn var identity &key mode total &allow-other-keys) expr
    (declare (ignore op))
    (let ((d (gensym "SW-D"))
          (lane (gensym "SW-LANE"))
          (up (gensym "SW-UP"))
          (prev (gensym "SW-PREV")))
      `(progn
         (%warp-collective-check :scan-warp)
         (let ((,lane (warp-lane)))
           (do-times-by-doubling+ (,d 1u (warp-size))
             (let ((,up (shuffle-up ,var ,d)))
               (set! ,var (if (>= ,lane ,d) ,(%175-apply-binop fn up var) ,var))))
           ,@(when total
               `((set! ,total (shuffle ,var (- (warp-size) 1u)))))
           ,@(when (eq mode :exclusive)
               `((let ((,prev (shuffle-up ,var 1u)))
                   (set! ,var (if (= ,lane 0u) ,identity ,prev))))))
         (compiler-no-op)))))

(defun %228-mark-total-uniformity (norm env level)
  "Endeavour 228.  After a scan, its :total variable holds the same value in every thread of the warp
   (LEVEL :warp-uniform) or the workgroup (:uniform): record that, as reduce-warp does for its variable
   (194), so a collective may be gated on it.  The scanned variable needs nothing: its set! of a
   lane-varying value already marks it divergent."
  (let ((total (getf (nthcdr 4 norm) :total)))
    (when total
      (let ((pd (find-variable-in-env total env)))
        (when pd
          (log:debug "228: :total ~a is ~s after ~a" total level (car norm))
          (setf (parameter-def-uniformity pd) level))))))

(defun %228-analyze-scan-warp (expr env context location)
  "Endeavour 228.  Analyzer for scan-warp: normalizes the form, analyzes its lowering, marks :total
   warp-uniform."
  (let* ((norm (%228-normalize-scan-form expr))
         (node (analyze-expression (%228-scan-warp-expand norm) env context location)))
    (%228-mark-total-uniformity norm env :warp-uniform)
    node))

(defun %228-analyze-scan-workgroup (expr env context location)
  "Endeavour 228.  Analyzer for scan-workgroup: normalizes the form, supplies its shared scratch when the
   caller left it out (the reduce-workgroup machinery, 176: typed from the identity), analyzes the
   lowering, marks :total uniform."
  (let* ((norm (%228-normalize-scan-form expr))
         (node (%analyze-reduction-maybe-implicit norm env context location #'%228-scan-workgroup-expand)))
    (%228-mark-total-uniformity norm env :uniform)
    node))

(defun %228-scan-workgroup-expand (expr)
  "Endeavour 228.  The forward lowering of a canonical (scan-workgroup FN VAR IDENTITY :mode M [:total T]
   :local-scratch-vec S).  Each warp scans itself (scan-warp, same mode) and lane 0 stores the warp's
   total in S[warp]; after a barrier every thread folds the totals of the EARLIER warps, left to right,
   and combines that prefix on the left of its own value -- order kept for a non-commutative FN.  :total
   folds all of S.  The fold is serial over at most (local size / warp) words, read as broadcasts: no
   second-level shuffle scan, so any local size and any FN (a follow-up may scan the totals in a warp).
   A trailing barrier lets the next scan through S (a loop) write it safely.  Its own collective check
   comes first, so a divergent call is refused naming scan-workgroup, not the scan-warp inside."
  (destructuring-bind (op fn var identity &key mode total local-scratch-vec) expr
    (unless local-scratch-vec
      (%228-fail "scan-workgroup: :local-scratch-vec is missing and Crisp could not supply it.  Pass (make-scratch-vector T :match-num-warps-per-workgroup) yourself."))
    (let* ((pkg (or (symbol-package op) (find-package :crisp-language)))
           (sw (intern "SCAN-WARP" pkg))
           (s local-scratch-vec)
           (wt (gensym "SG-WT"))
           (wp (gensym "SG-WP"))
           (acc (gensym "SG-ACC"))
           (j (gensym "SG-J"))
           (k (gensym "SG-K"))
           (wid (gensym "SG-WID"))
           (nw (gensym "SG-NW")))
      `(progn
        (%warp-collective-check :scan-workgroup)
        (let ((,wt ,identity)
             (,wp ,identity)
             (,wid (to-ulong (warp-id)))
             (,nw (/ (get-local-linear-size) (to-ulong (warp-size)))))
         (,sw ,fn ,var ,identity :mode ,mode :total ,wt)
         (when-thread-in-warp-is 0
           (set! (~ ,s ,wid) ,wt))
         (sync-workgroup)
         (dotimes (,j ,wid)
           (set! ,wp ,(%175-apply-binop fn wp `(~ ,s ,j))))
         (set! ,var ,(%175-apply-binop fn wp var))
         ,@(when total
             `((let ((,acc ,identity))
                 (dotimes (,k ,nw)
                   (set! ,acc ,(%175-apply-binop fn acc `(~ ,s ,k))))
                 (set! ,total ,acc))))
         (sync-workgroup)
         (compiler-no-op))))))

(defun %228-scan-vec-bool (v key)
  "Endeavour 228.  The compile-time boolean V given for scan-vec's KEY: T for t / true, NIL for nil /
   false.  Anything else is refused -- the key picks the lowering, so it cannot be a run-time value."
  (cond ((null v) nil)
        ((and (symbolp v) (member (symbol-name v) '("T" "TRUE") :test #'string=)) t)
        ((and (symbolp v) (member (symbol-name v) '("NIL" "FALSE") :test #'string=)) nil)
        (t (%228-fail "scan-vec: ~s ~s must be t or nil, written in the source.  It decides the lowering, so a value computed at run time cannot choose it."
                      key v))))

(defun %228-normalize-scan-vec-form (expr)
  "Endeavour 228, step 3.  scan-vec form EXPR in its canonical shape,
     (SCAN-VEC FN VEC IDENTITY OUT :mode M :reverse R :%accumulate A),
   M :inclusive or :exclusive, R and A T or NIL.  The optional bare mode word after OUT becomes :mode
   (D2).  :%accumulate is internal -- scan-vec's VJP emits it, OUT[i] += the scan, by atomic-add! -- and
   is refused in user source only by not being documented.  Idempotent.  Owns the argument refusals:
   VEC and OUT name vectors, the mode is one of the two words, the keys come in pairs from the set."
  (let ((keys '(:mode :reverse :%accumulate)))
    (when (< (length expr) 5)
      (%228-fail "scan-vec takes a function, a vector, an identity and an output vector: (scan-vec #'+ a 0.0 out), or (scan-vec #'+ a 0.0 a) in place.  Got ~s."
                 expr))
    (destructuring-bind (fn vec identity out &rest tail) (cdr expr)
      (dolist (v (list vec out))
        (unless (and v (symbolp v) (not (keywordp v)))
          (%228-fail "scan-vec: ~s is not a vector.  scan-vec reads a vector and writes the scan into an output vector, each named: (scan-vec #'+ a 0.0 out)."
                     v)))
      (let ((mode nil))
        (when (and tail (keywordp (first tail)) (not (member (first tail) keys)))
          (if (member (first tail) '(:inclusive :exclusive))
              (setf mode (pop tail))
              (%228-fail "scan-vec: ~s is not a scan mode.  After the output vector the mode is :inclusive or :exclusive (inclusive when left out), then the key :reverse."
                         (first tail))))
        (unless (evenp (length tail))
          (%228-fail "scan-vec: the keys after the output vector come in pairs (:reverse t), got ~s." tail))
        (loop for (k nil) on tail by #'cddr
              do (unless (member k keys)
                   (%228-fail "scan-vec: ~s is not one of its keys.  The mode (:inclusive or :exclusive) follows the output vector, then :reverse t for a scan from the end."
                              k)))
        (let ((m (or mode (getf tail :mode) :inclusive)))
          (unless (member m '(:inclusive :exclusive))
            (%228-fail "scan-vec: the mode is :inclusive or :exclusive, not ~s." m))
          `(,(car expr) ,fn ,vec ,identity ,out :mode ,m
            :reverse ,(%228-scan-vec-bool (getf tail :reverse) :reverse)
            :%accumulate ,(%228-scan-vec-bool (getf tail :%accumulate) :%accumulate)))))))

(defun %228-look-back-workgroup-form (fn total identity tile lid)
  "Endeavour 228, step 3.  The per-WORKGROUP decoupled look-back, any binop: a form whose value, in
   every thread, is FN folded over the TOTALs of the workgroups whose ticket is below TILE (IDENTITY for
   tile 0), earlier tiles on the LEFT.  TOTAL is workgroup-uniform; TILE is the workgroup's
   ordered-workgroup-id (so every tile waited on has started); LID the local linear id.
   Endeavour 201's status word and epoch, one word per WORKGROUP (:match-num-workgroups) rather than
   per thread: word = (tag << 32) | bits(value), tag = epoch*4+1 for a tile's AGGREGATE, epoch*4+2 for
   its INCLUSIVE prefix.  Thread 0 publishes, walks back, publishes its inclusive prefix and broadcasts
   the exclusive one through a local cell; the barrier after makes the call site refuse divergence.
   Relaunch: the LAST tile's thread 0 bumps the epoch after publishing.  By then every tile has read it:
   each tile reads the epoch before it publishes anything, and the last tile's walk ended on an
   inclusive word whose own walk ended on an earlier one, down to tile 0 -- every tile in between
   published an aggregate.  32-bit values (uint, int, float), through 201's %lbs-to-bits / -from-bits."
  `(let ((scan-vec-status    (make-scratch-vector ulong :match-num-workgroups :address-space :global))
         (scan-vec-epoch     (make-scratch-cell uint :address-space :global))
         (scan-vec-broadcast (make-scratch-cell uint))
         (%sv-lb-nt (* (get-num-groups 0) (get-num-groups 1) (get-num-groups 2)))
         (%sv-lb-ex ,identity))
     (when (= ,lid 0ul)
       (let ((%sv-lb-epoch (atomic-load (~ scan-vec-epoch)))
             (%sv-lb-tag-a (to-ulong (+ (* %sv-lb-epoch 4u) 1u)))
             (%sv-lb-tag-i (to-ulong (+ (* %sv-lb-epoch 4u) 2u)))
             (%sv-lb-acc   ,identity))
         (if (= ,tile 0ul)
             (atomic-store! (~ scan-vec-status ,tile)
                            (logior (ash %sv-lb-tag-i 32) (to-ulong (%lbs-to-bits ,total))))
             (let ((%sv-lb-pt   (- ,tile 1ul))
                   (%sv-lb-done 0u))
               (atomic-store! (~ scan-vec-status ,tile)
                              (logior (ash %sv-lb-tag-a 32) (to-ulong (%lbs-to-bits ,total))))
               (%while (= %sv-lb-done 0u)
                 (let ((%sv-lb-w   (atomic-load (~ scan-vec-status %sv-lb-pt)))
                       (%sv-lb-tag (ash %sv-lb-w -32))
                       (%sv-lb-c   (%lbs-from-bits ,total (to-uint (logand %sv-lb-w 4294967295ul)))))
                   (when (= %sv-lb-tag %sv-lb-tag-i)
                     (set! %sv-lb-acc ,(%175-apply-binop fn '%sv-lb-c '%sv-lb-acc))
                     (set! %sv-lb-done 1u))
                   (when (= %sv-lb-tag %sv-lb-tag-a)
                     (set! %sv-lb-acc ,(%175-apply-binop fn '%sv-lb-c '%sv-lb-acc))
                     (set! %sv-lb-pt (- %sv-lb-pt 1ul)))))
               (atomic-store! (~ scan-vec-status ,tile)
                              (logior (ash %sv-lb-tag-i 32)
                                      (to-ulong (%lbs-to-bits ,(%175-apply-binop fn '%sv-lb-acc total)))))))
         (set! (~ scan-vec-broadcast) (%lbs-to-bits %sv-lb-acc))
         (when (= ,tile (- %sv-lb-nt 1ul))
           (atomic-add! (~ scan-vec-epoch) 1u))))
     (sync-workgroup)
     (set! %sv-lb-ex (%lbs-from-bits ,total (~ scan-vec-broadcast)))
     %sv-lb-ex))

(defun %228-analyze-scan-vec (expr env context location)
  "Endeavour 228, step 3.  Analyzer for scan-vec: normalizes the form, checks its types, analyzes its
   lowering (%228-scan-vec-expand)."
  (let ((norm (%228-normalize-scan-vec-form expr)))
    (log:debug "228 scan-vec: ~s -> ~s" expr norm)
    (%228-scan-vec-check-types norm env context location)
    (analyze-expression (%228-scan-vec-expand norm) env context location)))

(defun %228-scan-vec-check-types (norm env context location)
  "Endeavour 228, step 3.  Refuses a scan-vec whose VEC or OUT is not a vector, whose elements are not
   32 bits (the look-back carries one value with a 32-bit tag in a 64-bit status word, D4), or whose
   element types differ from the identity's."
  (destructuring-bind (op fn vec identity out &rest keys) norm
    (declare (ignore op fn keys))
    (let ((ity (resolve-type-alias
                (get-single-value-type (analyze-expression identity env context location)))))
      (dolist (v (remove-duplicates (list vec out)))
        (let* ((vt (semantic-node-type (analyze-expression v env context location)))
               (rank (%get-tensor-arity vt)))
          (unless (eql rank 1)
            (%228-fail "scan-vec: ~s must be a vector (a rank-1 tensor), but its type ~s ~a."
                       v vt (if rank (format nil "has rank ~d" rank) "is not a tensor")))
          (let ((et (resolve-type-alias (semantic-node-type
                                         (analyze-expression `(~ ,v 0) env context location)))))
            (log:debug "228 scan-vec: ~s is ~s, elements ~s; identity ~s" v vt et ity)
            (unless (and (symbolp et) (member (symbol-name et) '("UINT" "INT" "FLOAT") :test #'string=))
              (%228-fail "scan-vec: the elements of ~s are ~a.  scan-vec scans 32-bit uint, int or float elements -- the look-back carries each workgroup's total with a 32-bit tag in one 64-bit status word.  64-bit elements are a follow-up."
                         v et))
            (unless (and (symbolp ity) (string-equal (symbol-name et) (symbol-name ity)))
              (%228-fail "scan-vec: the elements of ~s are ~a but the identity ~s is ~a.  The identity must have the element type -- write it as a ~a."
                         v et identity ity et))))))))

(defun %228-int-literal (n suffix)
  "Endeavour 228, step 4.  The Crisp integer literal N with SUFFIX (\"u\", \"ul\") as the symbol the reader
   makes of it -- 4ul is a symbol, not a string -- interned in crisp.compiler like the literals written
   in this file's own backquotes."
  (intern (string-upcase (format nil "~d~a" n suffix)) (find-package :crisp.compiler)))

(defun %228-ceil-div-form (a b)
  "Endeavour 228, step 4.  The ulong form ceil(A / B), B > 0."
  `(/ (+ ,a (- ,b 1ul)) ,b))

(defun %228-segment-bounds-bindings (offsets s warp-broadcast-p)
  "Endeavour 228, step 4.  Let bindings of %rs-b and %rs-e, segment S's [begin, end) from OFFSETS as
   ulong, the end clamped to at least the begin (a decreasing pair is an empty segment rather than a
   ~2^64-trip loop).  WARP-BROADCAST-P wraps the two reads in to-warp-uniform: a read at a warp-uniform
   index is only :unknown to the uniformity analysis (semantic-aref), so the :warp path's round loop
   would otherwise be refused around its scan-warp.  One ulong shuffle pair per segment."
  (let ((rb `(to-ulong (~ ,offsets ,s)))
        (re `(to-ulong (~ ,offsets (+ ,s 1ul)))))
    `((%rs-b  ,(if warp-broadcast-p `(to-warp-uniform ,rb) rb))
      (%rs-e0 ,(if warp-broadcast-p `(to-warp-uniform ,re) re))
      (%rs-e  (if (> %rs-e0 %rs-b) %rs-e0 %rs-b)))))

(defun %228-segment-round-form (fn vals identity base-form end acc)
  "Endeavour 228, step 4.  One round of a warp folding a run: lane l folds its K consecutive elements
   from BASE-FORM (its own start, below END only), then scan-warp's :total combines the lanes IN LANE
   ORDER and the round's total is folded into ACC on the right.  Every lane runs the scan-warp (the
   element guard is around the loads only)."
  `(let ((%rs-base ,base-form)
         (%rs-x ,identity)
         (%rs-t ,identity))
     (dotimes (%rs-q ,*228-segment-items-per-lane*)
       (let ((%rs-j (+ %rs-base (to-ulong %rs-q))))
         (when (< %rs-j ,end)
           (set! %rs-x ,(%175-apply-binop fn '%rs-x `(~ ,vals %rs-j))))))
     (scan-warp ,fn %rs-x ,identity :inclusive :total %rs-t)
     (set! ,acc ,(%175-apply-binop fn acc '%rs-t))))

(defun %228-segments-thread-form (fn vals offsets identity out)
  "Endeavour 228, step 4.  reduce-segments :thread: global thread T reduces segments T, T + NT*L, ...
   serially, left to right.  No collectives.  Uses the %rs- bindings of %228-reduce-segments-expand."
  `(let ((%rs-nthr (* %rs-nt %rs-l))
         (%rs-me   (+ (* %rs-wg %rs-l) %rs-lid)))
     (dotimes (%rs-k ,(%228-ceil-div-form '%rs-ns '%rs-nthr))
       (let ((%rs-s (+ %rs-me (* (to-ulong %rs-k) %rs-nthr))))
         (when (< %rs-s %rs-ns)
           (let (,@(%228-segment-bounds-bindings offsets '%rs-s nil)
                 (%rs-acc ,identity))
             (dotimes (%rs-i (- %rs-e %rs-b))
               (set! %rs-acc ,(%175-apply-binop fn '%rs-acc `(~ ,vals (+ %rs-b (to-ulong %rs-i))))))
             (set! (~ ,out %rs-s) %rs-acc)))))))

(defun %228-segments-warp-form (fn vals offsets identity out)
  "Endeavour 228, step 4.  reduce-segments :warp: global warp G (workgroup-linear-id * warps + warp-id)
   reduces segments G, G + total warps, ...  Each segment in rounds of warp-size*K consecutive
   elements (%228-segment-round-form); lane 0 writes the result.  The bounds are broadcast with
   to-warp-uniform so the round loop is warp-uniform."
  (let ((k *228-segment-items-per-lane*))
    `(let ((%rs-nwt  (* %rs-nt %rs-nw))
           (%rs-gw   (+ (* %rs-wg %rs-nw) (to-ulong (warp-id))))
           (%rs-lane (to-ulong (warp-lane)))
           (%rs-span (* %rs-w ,(%228-int-literal k "ul"))))
       (dotimes (%rs-k ,(%228-ceil-div-form '%rs-ns '%rs-nwt))
         (let ((%rs-s (+ %rs-gw (* (to-ulong %rs-k) %rs-nwt))))
           (when (< %rs-s %rs-ns)
             (let (,@(%228-segment-bounds-bindings offsets '%rs-s t)
                   (%rs-acc ,identity))
               (dotimes (%rs-r ,(%228-ceil-div-form '(- %rs-e %rs-b) '%rs-span))
                 ,(%228-segment-round-form
                   fn vals identity
                   `(+ %rs-b (* (to-ulong %rs-r) %rs-span) (* %rs-lane ,(%228-int-literal k "ul")))
                   '%rs-e '%rs-acc))
               (when (= %rs-lane 0ul)
                 (set! (~ ,out %rs-s) %rs-acc)))))))))

(defun %228-segments-workgroup-form (fn vals offsets identity out)
  "Endeavour 228, step 4.  reduce-segments :workgroup: workgroup W reduces segments W, W + NT, ...
   Warp w takes the contiguous slice [b + w*PW, b + (w+1)*PW) of the segment (PW = ceil(len / warps)),
   in rounds as :warp does; then ONE scan-workgroup :total over the warp aggregates (lane 0 holds its
   warp's, the other lanes the identity) combines the warps in order, and local thread 0 writes it.
   The scanned variable is reduce-segments-agg: scan-workgroup's implicit scratch is named after it and
   the hoists print that name as a C++ identifier."
  (let ((k *228-segment-items-per-lane*))
    `(let ((%rs-wid  (to-ulong (warp-id)))
           (%rs-lane (to-ulong (warp-lane)))
           (%rs-span (* %rs-w ,(%228-int-literal k "ul"))))
       (dotimes (%rs-k ,(%228-ceil-div-form '%rs-ns '%rs-nt))
         (let ((%rs-s (+ %rs-wg (* (to-ulong %rs-k) %rs-nt))))
           (when (< %rs-s %rs-ns)
             (let (,@(%228-segment-bounds-bindings offsets '%rs-s nil)
                   (%rs-pw  ,(%228-ceil-div-form '(- %rs-e %rs-b) '%rs-nw))
                   (%rs-wb  (+ %rs-b (* %rs-wid %rs-pw)))
                   (%rs-we0 (+ %rs-wb %rs-pw))
                   (%rs-we  (if (< %rs-we0 %rs-e) %rs-we0 %rs-e))
                   (%rs-acc ,identity)
                   (reduce-segments-agg ,identity)
                   (%rs-tot ,identity))
               (dotimes (%rs-r ,(%228-ceil-div-form '%rs-pw '%rs-span))
                 ,(%228-segment-round-form
                   fn vals identity
                   `(+ %rs-wb (* (to-ulong %rs-r) %rs-span) (* %rs-lane ,(%228-int-literal k "ul")))
                   '%rs-we '%rs-acc))
               (set! reduce-segments-agg (if (= %rs-lane 0ul) %rs-acc ,identity))
               (scan-workgroup ,fn reduce-segments-agg ,identity :inclusive :total %rs-tot)
               (when (= %rs-lid 0ul)
                 (set! (~ ,out %rs-s) %rs-tot)))))))))

(defun %228-segments-broadcast-form (src offsets dst)
  "Endeavour 228, step 4 (R5).  The VJP's body: dst[j] += src[s] for every j of segment s, by
   atomic-add!.  The worker (thread, warp or workgroup) is picked by %rs-st, the run-time strategy code
   (0 / 1 / 2), so the backward partitions as the forward did; its WIDTH threads stride over the
   segment.  No collectives (order does not matter: each element receives one value)."
  `(let ((%rs-nwk  (if (= %rs-st 0u) (* %rs-nt %rs-l) (if (= %rs-st 1u) (* %rs-nt %rs-nw) %rs-nt)))
         (%rs-me   (if (= %rs-st 0u) (+ (* %rs-wg %rs-l) %rs-lid)
                       (if (= %rs-st 1u) (+ (* %rs-wg %rs-nw) (to-ulong (warp-id))) %rs-wg)))
         (%rs-wd   (if (= %rs-st 0u) 1ul (if (= %rs-st 1u) %rs-w %rs-l)))
         (%rs-ln   (if (= %rs-st 0u) 0ul (if (= %rs-st 1u) (to-ulong (warp-lane)) %rs-lid))))
     (dotimes (%rs-k ,(%228-ceil-div-form '%rs-ns '%rs-nwk))
       (let ((%rs-s (+ %rs-me (* (to-ulong %rs-k) %rs-nwk))))
         (when (< %rs-s %rs-ns)
           (let (,@(%228-segment-bounds-bindings offsets '%rs-s nil)
                 (%rs-g (~ ,src %rs-s)))
             (dotimes (%rs-i ,(%228-ceil-div-form '(- %rs-e %rs-b) '%rs-wd))
               (let ((%rs-j (+ %rs-b (* (to-ulong %rs-i) %rs-wd) %rs-ln)))
                 (when (< %rs-j %rs-e)
                   (atomic-add! (~ ,dst %rs-j) %rs-g))))))))))

(defun %228-analyze-reduce-segments (expr env context location)
  "Endeavour 228, steps 4-5.  Analyzer for reduce-segments: normalizes the form, checks its types,
   analyzes its lowering (%228-reduce-segments-expand).  Step 5: a :segments value must be an integer,
   and -- for a strategy that runs warp or workgroup collectives in a loop over the segments (:warp,
   :workgroup, :auto) -- the same in every thread of the workgroup, since it bounds that loop."
  (let ((norm (%228-normalize-reduce-segments-form expr)))
    (log:debug "228 reduce-segments: ~s -> ~s" expr norm)
    (%228-reduce-segments-check-types norm env context location)
    (let ((segments (getf (nthcdr 6 norm) :segments))
          (strategy (getf (nthcdr 6 norm) :strategy)))
      (when segments
        (let* ((node (analyze-expression segments env context location))
               (ty (resolve-type-alias (get-single-value-type node)))
               (u (calculate-uniformity-state node env)))
          (log:debug "228 reduce-segments :segments ~s: type ~s, uniformity ~s" segments ty u)
          (unless (and (symbolp ty)
                       (member (symbol-name ty) '("UINT" "INT" "ULONG" "LONG") :test #'string=))
            (%228-fail "reduce-segments: :segments ~s is ~a.  It is the number of segments: a uint, int, ulong or long."
                       segments ty))
          (unless (or (eq strategy :thread) (eq u :uniform))
            (%228-fail "reduce-segments: :segments ~s is not known to be the same in every thread of the workgroup (its uniformity is ~(~a~)).  The ~(~s~) strategy loops over the segments with warp and workgroup collectives inside, so every thread must see the same count: pass a kernel argument, a cell read such as (~~ count), or a value computed from them.  :strategy :thread has no collectives and takes any count."
                       segments u strategy)))))
    (analyze-expression (%228-reduce-segments-expand norm) env context location)))

(defun %228-seg-combine (fn lc lv rc rv)
  "Endeavour 228, step 5.  The value form of the segmented combine (LC,LV) . (RC,RV): RV when the right
   part holds a head (RC > 0), else FN(LV, RV).  The count is (+ LC RC); callers form it themselves,
   AFTER the value, which reads the right part's old count."
  (declare (ignore lc))
  `(if (= ,rc 0u) ,(%175-apply-binop fn lv rv) ,rv))

(defun %228-flags-head-form (flags j)
  "Endeavour 228, step 5.  The uint form, 1u when element J starts a segment and 0u otherwise: element 0
   always does, any other when its flag is nonzero (read through to-ulong, so any integer flag type)."
  `(if (= ,j 0ul) 1u (if (= (to-ulong (~ ,flags ,j)) 0ul) 0u 1u)))

(defun %228-flags-warp-and-workgroup-scan (fn identity valuep)
  "Endeavour 228, step 5.  Forms, inside %228-flags-expand's bindings, for the EXCLUSIVE segmented scan
   of the runs' pairs (%sf-hc, %sf-v) over the workgroup, into (%sf-ec, %sf-ev), and the workgroup's
   total into (%sf-wc, %sf-wv).  A Kogge-Stone scan in registers per warp (two shuffle-ups a round,
   the lower lane on the LEFT), shifted up one lane for exclusive; lane 0 stores the warp's total in
   local scratch; after a barrier each thread folds the earlier warps' totals, left to right (serial,
   as scan-workgroup does: at most local-size / warp words, read as broadcasts).  VALUEP NIL: the count
   alone (F1, the VJP).  Values cross memory as 32 bits (%lbs-to-bits)."
  (let ((comb (lambda (lc lv rc rv) (%228-seg-combine fn lc lv rc rv))))
    `((do-times-by-doubling+ (%sf-d 1u (warp-size))
        (let ((%sf-uc (shuffle-up %sf-xc %sf-d))
              ,@(when valuep `((%sf-uv (shuffle-up %sf-xv %sf-d)))))
          ,@(when valuep
              `((set! %sf-xv (if (>= %sf-lane %sf-d) ,(funcall comb '%sf-uc '%sf-uv '%sf-xc '%sf-xv) %sf-xv))))
          (set! %sf-xc (if (>= %sf-lane %sf-d) (+ %sf-uc %sf-xc) %sf-xc))))
      (let ((%sf-tc (shuffle %sf-xc (- (warp-size) 1u)))
            ,@(when valuep `((%sf-tv (shuffle %sf-xv (- (warp-size) 1u)))))
            (%sf-pc (shuffle-up %sf-xc 1u))
            ,@(when valuep `((%sf-pv (shuffle-up %sf-xv 1u)))))
        (set! %sf-ec (if (= %sf-lane 0u) 0u %sf-pc))
        ,@(when valuep `((set! %sf-ev (if (= %sf-lane 0u) ,identity %sf-pv))))
        (when-thread-in-warp-is 0
          (set! (~ seg-flags-warp-c %sf-wid) %sf-tc)
          ,@(when valuep `((set! (~ seg-flags-warp-v %sf-wid) (%lbs-to-bits %sf-tv))))))
      (sync-workgroup)
      (let ((%sf-qc 0u)
            ,@(when valuep `((%sf-qv ,identity))))
        (dotimes (%sf-j %sf-nw)
          (let ((%sf-jc (~ seg-flags-warp-c %sf-j))
                ,@(when valuep `((%sf-jv (%lbs-from-bits ,identity (~ seg-flags-warp-v %sf-j))))))
            (when (= (to-ulong %sf-j) %sf-wid)
              ;; the warps before this one are folded: this thread's exclusive pair in the workgroup
              ,@(when valuep `((set! %sf-ev ,(funcall comb '%sf-qc '%sf-qv '%sf-ec '%sf-ev))))
              (set! %sf-ec (+ %sf-qc %sf-ec)))
            ,@(when valuep `((set! %sf-qv ,(funcall comb '%sf-qc '%sf-qv '%sf-jc '%sf-jv))))
            (set! %sf-qc (+ %sf-qc %sf-jc))))
        (set! %sf-wc %sf-qc)
        ,@(when valuep `((set! %sf-wv %sf-qv))))
      (sync-workgroup))))

(defun %228-flags-look-back (fn identity valuep)
  "Endeavour 228, step 5.  Forms, inside %228-flags-expand's bindings, for the decoupled look-back over
   the workgroups' pairs: (%sf-gc, %sf-gv) becomes the segmented fold of the pairs of every workgroup
   whose ticket is below %sf-tk.  scan-vec's protocol (%228-look-back-workgroup-form: thread 0
   publishes an AGGREGATE, walks back folding aggregates until an INCLUSIVE word, publishes its own
   inclusive pair, broadcasts the exclusive one; the last ticket bumps the epoch), but the pair needs
   TWO status words per workgroup, seg-flags-status-c and -v, each (tag << 32) | 32 bits, written in
   that order.  A reader accepts a workgroup only when BOTH words carry the same tag of this epoch --
   one tag per kind per epoch, so matching tags are one publication -- and otherwise reads both again;
   no ordering between the two stores is needed.  VALUEP NIL: the count word alone."
  (let ((comb (lambda (lc lv rc rv) (%228-seg-combine fn lc lv rc rv))))
    (flet ((publish (tag c v)
             `((atomic-store! (~ seg-flags-status-c %sf-tk) (logior (ash ,tag 32) (to-ulong ,c)))
               ,@(when valuep
                   `((atomic-store! (~ seg-flags-status-v %sf-tk)
                                    (logior (ash ,tag 32) (to-ulong (%lbs-to-bits ,v))))))))
           (matched (tag body)
             (if valuep
                 `(when (= %sf-t1 ,tag) (when (= %sf-t2 ,tag) ,@body))
                 `(when (= %sf-t1 ,tag) ,@body)))
           (fold-in ()
             ;; (%sf-ac, %sf-av) := (pc, pv) . (ac, av) -- the earlier workgroup on the LEFT
             `(,@(when valuep `((set! %sf-av ,(funcall comb '%sf-pc '%sf-pv '%sf-ac '%sf-av))))
               (set! %sf-ac (+ %sf-pc %sf-ac)))))
      `((when (= %sf-lid 0ul)
          (let ((%sf-ep (atomic-load (~ seg-flags-epoch)))
                (%sf-ta (to-ulong (+ (* %sf-ep 4u) 1u)))
                (%sf-ti (to-ulong (+ (* %sf-ep 4u) 2u)))
                (%sf-ac 0u)
                ,@(when valuep `((%sf-av ,identity))))
            (when (= %sf-tk 0ul)
              ,@(publish '%sf-ti '%sf-wc '%sf-wv))
            (when (> %sf-tk 0ul)
              (let ((%sf-pt (- %sf-tk 1ul))
                    (%sf-done 0u))
                ,@(publish '%sf-ta '%sf-wc '%sf-wv)
                (%while (= %sf-done 0u)
                  (let ((%sf-w1 (atomic-load (~ seg-flags-status-c %sf-pt)))
                        ,@(when valuep `((%sf-w2 (atomic-load (~ seg-flags-status-v %sf-pt)))))
                        (%sf-t1 (ash %sf-w1 -32))
                        ,@(when valuep `((%sf-t2 (ash %sf-w2 -32))))
                        (%sf-pc (to-uint (logand %sf-w1 4294967295ul)))
                        ,@(when valuep
                            `((%sf-pv (%lbs-from-bits ,identity (to-uint (logand %sf-w2 4294967295ul)))))))
                    ,(matched '%sf-ti `(,@(fold-in) (set! %sf-done 1u)))
                    ,(matched '%sf-ta `(,@(fold-in) (set! %sf-pt (- %sf-pt 1ul))))))
                (let ((%sf-ic (+ %sf-ac %sf-wc))
                      ,@(when valuep `((%sf-iv ,(funcall comb '%sf-ac '%sf-av '%sf-wc '%sf-wv)))))
                  ,@(publish '%sf-ti '%sf-ic '%sf-iv))))
            (set! (~ seg-flags-bcast-c) %sf-ac)
            ,@(when valuep `((set! (~ seg-flags-bcast-v) (%lbs-to-bits %sf-av))))
            (when (= %sf-tk (- %sf-nt 1ul))
              (atomic-add! (~ seg-flags-epoch) 1u))))
        (sync-workgroup)
        (set! %sf-gc (~ seg-flags-bcast-c))
        ,@(when valuep `((set! %sf-gv (%lbs-from-bits ,identity (~ seg-flags-bcast-v)))))))))

(defun %228-normalize-offsets-from-flags-form (expr)
  "Endeavour 228, step 5 (F1).  offsets-from-flags form EXPR checked and returned as is,
     (OFFSETS-FROM-FLAGS FLAGS OFFSETS COUNT).
   Owns the argument refusals: three names, the offsets not the flags."
  (unless (= (length expr) 4)
    (%228-fail "offsets-from-flags takes a flags vector, an offsets vector and a count cell: (offsets-from-flags flags offsets count).  Got ~s."
               expr))
  (destructuring-bind (flags offsets count) (cdr expr)
    (dolist (v (list flags offsets count))
      (unless (and v (symbolp v) (not (keywordp v)))
        (%228-fail "offsets-from-flags: ~s is not a name.  It reads a flags vector and writes an offsets vector and a count cell, each named: (offsets-from-flags flags offsets count)."
                   v)))
    (when (eq offsets flags)
      (%228-fail "offsets-from-flags: the offsets ~s are also the flags.  Another thread may still be reading the flag an offset is written over -- write the offsets into a separate vector (of N + 1 elements)."
                 offsets))
    expr))

(defun %228-normalize-reduce-segments-by-flags-form (expr)
  "Endeavour 228, step 5 (F2).  reduce-segments-by-flags form EXPR in its canonical shape,
     (REDUCE-SEGMENTS-BY-FLAGS FN VALS FLAGS IDENTITY OUT :count C :%broadcast B),
   C a cell name or NIL, B T or NIL.  :%broadcast is internal -- the VJP emits it: OUT[j] += VALS[k]
   for every element j of segment k, by atomic-add! (VALS then holds one value per SEGMENT, OUT one
   per element).  Idempotent.  Owns the argument refusals."
  (let ((keys '(:count :%broadcast)))
    (when (< (length expr) 6)
      (%228-fail "reduce-segments-by-flags takes a function, a values vector, a flags vector, an identity and an output vector: (reduce-segments-by-flags #'+ vals flags 0.0 out).  Got ~s."
                 expr))
    (destructuring-bind (fn vals flags identity out &rest tail) (cdr expr)
      (dolist (v (list vals flags out))
        (unless (and v (symbolp v) (not (keywordp v)))
          (%228-fail "reduce-segments-by-flags: ~s is not a vector.  It reads a values vector and a flags vector and writes one result per segment into an output vector, each named: (reduce-segments-by-flags #'+ vals flags 0.0 out)."
                     v)))
      (unless (evenp (length tail))
        (%228-fail "reduce-segments-by-flags: the keys after the output vector come in pairs (:count n), got ~s." tail))
      (loop for (k nil) on tail by #'cddr
            do (unless (member k keys)
                 (%228-fail "reduce-segments-by-flags: ~s is not one of its keys.  Its one key is :count, a uint cell that receives the number of segments."
                            k)))
      (let ((c (getf tail :count))
            (b (%228-scan-vec-bool (getf tail :%broadcast) :%broadcast)))
        (when c
          (unless (and (symbolp c) (not (keywordp c)))
            (%228-fail "reduce-segments-by-flags: :count ~s is not a name.  It names a uint cell that receives the number of segments." c)))
        (unless b
          (when (eq out vals)
            (%228-fail "reduce-segments-by-flags: the output ~s is also the values vector.  Another thread may still be reading the element a result is written over -- write the results into a separate vector of one element per segment."
                       out)))
        (when (eq out flags)
          (%228-fail "reduce-segments-by-flags: the output ~s is also the flags vector.  Write the results into a separate vector of one element per segment."
                     out))
        `(,(car expr) ,fn ,vals ,flags ,identity ,out :count ,c :%broadcast ,b)))))

(defun %228-flags-check-vector (who v what env context location)
  "Endeavour 228, step 5.  Refuses V unless it is a vector; returns its element type."
  (let* ((vt (semantic-node-type (analyze-expression v env context location)))
         (rank (%get-tensor-arity vt)))
    (unless (eql rank 1)
      (%228-fail "~a: the ~a ~s must be a vector (a rank-1 tensor), but its type ~s ~a."
                 who what v vt (if rank (format nil "has rank ~d" rank) "is not a tensor")))
    (resolve-type-alias (semantic-node-type (analyze-expression `(~ ,v 0) env context location)))))

(defun %228-flags-check-flags-and-count (who flags count env context location)
  "Endeavour 228, step 5.  Refuses FLAGS unless an integer vector, and COUNT (when given) unless a uint
   cell."
  (let ((ft (%228-flags-check-vector who flags "flags" env context location)))
    (log:debug "228 ~a: flags ~s elements ~s" who flags ft)
    (unless (and (symbolp ft)
                 (member (symbol-name ft) '("UINT" "INT" "ULONG" "LONG" "USHORT" "SHORT" "UCHAR" "CHAR")
                         :test #'string=))
      (%228-fail "~a: the flags ~s are ~a.  A flag is an integer, nonzero where a segment starts: uint, int, ulong, long, ushort, short, uchar or char."
                 who flags ft)))
  (when count
    (let* ((ct (semantic-node-type (analyze-expression count env context location)))
           (cellp (%crisp-cell-param-type-p ct))
           (et (and cellp (resolve-type-alias
                           (semantic-node-type (analyze-expression `(~ ,count) env context location))))))
      (log:debug "228 ~a: count ~s type ~s cell ~s elements ~s" who count ct cellp et)
      (unless (and cellp (symbolp et) (string= (symbol-name et) "UINT"))
        (%228-fail "~a: the count ~s must be a uint cell -- it receives the number of segments -- but its type is ~s."
                   who count ct)))))

(defun %228-offsets-from-flags-check-types (norm env context location)
  "Endeavour 228, step 5 (F1).  Refuses offsets-from-flags unless FLAGS is an integer vector, OFFSETS a
   uint vector and COUNT a uint cell.  The offsets are uint: the counts the scan carries are 32 bits."
  (destructuring-bind (op flags offsets count) norm
    (declare (ignore op))
    (%228-flags-check-flags-and-count "offsets-from-flags" flags count env context location)
    (let ((ot (%228-flags-check-vector "offsets-from-flags" offsets "offsets" env context location)))
      (unless (and (symbolp ot) (string= (symbol-name ot) "UINT"))
        (%228-fail "offsets-from-flags: the offsets ~s are ~a.  offsets-from-flags writes uint offsets (the segment counts it scans are 32 bits); declare the offsets vector of uint."
                   offsets ot)))))

(defun %228-reduce-segments-by-flags-check-types (norm env context location)
  "Endeavour 228, step 5 (F2).  Refuses reduce-segments-by-flags unless FLAGS is an integer vector,
   COUNT a uint cell, and VALS / OUT vectors of the identity's type, 32-bit (uint, int or float: the
   look-back carries each workgroup's fold in a 32-bit half of a status word, as scan-vec's does)."
  (destructuring-bind (op fn vals flags identity out &key count %broadcast) norm
    (declare (ignore op fn %broadcast))
    (%228-flags-check-flags-and-count "reduce-segments-by-flags" flags count env context location)
    (let ((ity (resolve-type-alias
                (get-single-value-type (analyze-expression identity env context location)))))
      (dolist (v (remove-duplicates (list vals out)))
        (let ((et (%228-flags-check-vector "reduce-segments-by-flags" v
                                           (if (eq v out) "output" "values") env context location)))
          (log:debug "228 reduce-segments-by-flags: ~s elements ~s; identity ~s" v et ity)
          (unless (and (symbolp et) (member (symbol-name et) '("UINT" "INT" "FLOAT") :test #'string=))
            (%228-fail "reduce-segments-by-flags: the elements of ~s are ~a.  It reduces 32-bit uint, int or float elements -- the look-back carries each workgroup's fold in 32 bits of a status word, as scan-vec's does.  64-bit elements are a follow-up."
                       v et))
          (unless (and (symbolp ity) (string-equal (symbol-name et) (symbol-name ity)))
            (%228-fail "reduce-segments-by-flags: the elements of ~s are ~a but the identity ~s is ~a.  The identity must have the element type -- write it as a ~a."
                       v et identity ity et)))))))

(defun %228-analyze-offsets-from-flags (expr env context location)
  "Endeavour 228, step 5 (F1).  Analyzer for offsets-from-flags: checks the form and its types,
   analyzes its lowering (%228-flags-expand :offsets)."
  (let ((norm (%228-normalize-offsets-from-flags-form expr)))
    (log:debug "228 offsets-from-flags: ~s" norm)
    (%228-offsets-from-flags-check-types norm env context location)
    (destructuring-bind (op flags offsets count) norm
      (declare (ignore op))
      (analyze-expression (%228-flags-expand :offsets nil nil flags nil offsets count)
                          env context location))))

(defun %228-reduce-segments-by-flags-expand (norm)
  "Endeavour 228, step 5 (F2).  The lowering of normalized reduce-segments-by-flags form NORM:
   %228-flags-expand, :reduce or (:%broadcast, the VJP's) :broadcast."
  (destructuring-bind (op fn vals flags identity out &key count %broadcast) norm
    (declare (ignore op))
    (%228-flags-expand (if %broadcast :broadcast :reduce) fn vals flags identity out count)))

(defun %228-analyze-reduce-segments-by-flags (expr env context location)
  "Endeavour 228, step 5 (F2).  Analyzer for reduce-segments-by-flags: normalizes the form, checks its
   types, analyzes its lowering."
  (let ((norm (%228-normalize-reduce-segments-by-flags-form expr)))
    (log:debug "228 reduce-segments-by-flags: ~s -> ~s" expr norm)
    (%228-reduce-segments-by-flags-check-types norm env context location)
    (analyze-expression (%228-reduce-segments-by-flags-expand norm) env context location)))

(defun register-228-scan-analyzers ()
  "Endeavour 228.  Registers scan-warp, scan-workgroup, scan-vec, reduce-segments, offsets-from-flags
   and reduce-segments-by-flags under both packages, by name (as the 175 reductions are).  Called at
   the end of register-ops-analyzers."
  (dolist (pkg (list (find-package :crisp.compiler) (find-package :crisp-language)))
    (when pkg
      (setf (gethash (intern "SCAN-WARP" pkg) *expression-analyzers*) '%228-analyze-scan-warp
            (gethash (intern "SCAN-WORKGROUP" pkg) *expression-analyzers*) '%228-analyze-scan-workgroup
            (gethash (intern "SCAN-VEC" pkg) *expression-analyzers*) '%228-analyze-scan-vec
            (gethash (intern "REDUCE-SEGMENTS" pkg) *expression-analyzers*) '%228-analyze-reduce-segments
            (gethash (intern "OFFSETS-FROM-FLAGS" pkg) *expression-analyzers*) '%228-analyze-offsets-from-flags
            (gethash (intern "REDUCE-SEGMENTS-BY-FLAGS" pkg) *expression-analyzers*) '%228-analyze-reduce-segments-by-flags))))

(defun %228-scan-vec-expand (norm)
  "Endeavour 228, step 3; step 6a's coalesced split.  The lowering of normalized scan-vec form NORM.  N
   elements, NT workgroups of NW warps of W lanes, V = *228-scan-vec-per-lane*.  Global warp
   G = TK*NW + warp-id (TK the ordered-workgroup-id, so warp order is scan order) owns the sub-chunk
   [G*SC, min((G+1)*SC, N)), SC = ceil(N / (NT*NW)) -- not rounded to a round, so a short vector still
   spreads over the workgroups and the look-back is exercised (specs 40-48); it walks it in
   rounds of W*V consecutive positions, lane l holding the V at round + l*V.  Then:
     1. per round: the lane folds its V in order; scan-warp gives the round's total; the warp's
        aggregate is the totals folded in round order;
     2. scan-workgroup over the warps' aggregates (each warp's LAST lane carries it, the others
        IDENTITY, so an exclusive scan gives every lane of warp w the fold of warps 0..w-1) :exclusive
        with :total -> the warp's prefix in the workgroup, and the workgroup's total;
     3. look back over earlier workgroups' totals -> the workgroup's prefix P;
     4. the rounds again from fn(P, the warp's prefix): per round the lane loads its V, folds them,
        scan-warp :exclusive gives its start within the round; it walks its V writing OUT; the carry
        takes the round's total.
   Each round's loads come before any use, so V loads per lane are in flight.  Positions are in SCAN
   order; :reverse maps position j to element N-1-j.  Each element is read and written by one thread,
   so OUT may be VEC.  :%accumulate (the VJP's) adds into OUT with atomic-add!.  Every scan-warp is
   reached by whole warps: the round count is uniform in a warp, the guards are inside.  Deterministic
   names -- never gensyms -- so Pass 1 and Pass 2 see the same scratch bindings; the variable the inner
   scan-workgroup scans stays scan-vec-agg (its scratch is named after it)."
  (destructuring-bind (op fn vec identity out &key mode reverse %accumulate) norm
    (declare (ignore op))
    (let* ((v *228-scan-vec-per-lane*)
           (idx (loop for i below v collect i))
           (pkg (symbol-package '%sv-b))
           (ul  (lambda (i) (intern (format nil "~dUL" i) pkg)))
           (pos (mapcar (lambda (i) (intern (format nil "%SV-P~d" i) pkg)) idx))
           (xs  (mapcar (lambda (i) (intern (format nil "%SV-X~d" i) pkg)) idx)))
      (flet ((elem (j) (if reverse `(- (- %sv-n 1ul) ,j) j))
             (apply-fn (a b) (%175-apply-binop fn a b)))
        (let* ((store (lambda (j val)
                        (if %accumulate
                            `(atomic-add! (~ ,out ,(elem j)) ,val)
                            `(set! (~ ,out ,(elem j)) ,val))))
               ;; the round's V positions, lane-major: p_i = b + q*W*V + lane*V + i
               (pos-bindings
                 (cons `(,(first pos) (+ %sv-b (+ (* (to-ulong %sv-q) %sv-rw) (* %sv-lane ,(funcall ul v)))))
                       (mapcar (lambda (p i) `(,p (+ ,(first pos) ,(funcall ul i))))
                               (rest pos) (rest idx))))
               (x-bindings (mapcar (lambda (x) `(,x ,identity)) xs))
               (loads (mapcar (lambda (p x)
                                `(when (< ,p %sv-e)
                                   (set! ,x (~ ,vec ,(elem p)))))
                              pos xs))
               ;; the lane's V folded in order (an out-of-range one is IDENTITY)
               (lane-fold (reduce (lambda (acc x) (apply-fn acc x)) (rest xs) :initial-value (first xs)))
               (walk (mapcan (lambda (p x)
                               (if (eq mode :exclusive)
                                   `((when (< ,p %sv-e) ,(funcall store p '%sv-y))
                                     (set! %sv-y ,(apply-fn '%sv-y x)))
                                   `((set! %sv-y ,(apply-fn '%sv-y x))
                                     (when (< ,p %sv-e) ,(funcall store p '%sv-y)))))
                             pos xs)))
          (log:debug "228 scan-vec expand (warp rounds, ~d per lane): ~s -> ~s ~s~@[ reverse~]~@[ accumulate~]"
                     v vec out mode reverse %accumulate)
          `(progn
             (%warp-collective-check :scan-vec)
             (let ((%sv-tk   (ordered-workgroup-id))
                   (%sv-n    (length~ ,vec))
                   (%sv-nt   (* (get-num-groups 0) (get-num-groups 1) (get-num-groups 2)))
                   (%sv-lid  (get-local-linear-id))
                   (%sv-lane (to-ulong (warp-lane)))
                   (%sv-w    (to-ulong (warp-size)))
                   (%sv-wid  (to-ulong (warp-id)))
                   (%sv-nw   (/ (get-local-linear-size) (to-ulong (warp-size))))
                   (%sv-rw   (* %sv-w ,(funcall ul v)))
                   (%sv-g    (+ (* %sv-tk %sv-nw) %sv-wid))
                   (%sv-tw   (* %sv-nt %sv-nw))
                   (%sv-sc   (/ (+ %sv-n (- %sv-tw 1ul)) %sv-tw))
                   (%sv-b    (* %sv-g %sv-sc))
                   (%sv-e    (if (< (+ %sv-b %sv-sc) %sv-n) (+ %sv-b %sv-sc) %sv-n))
                   (%sv-nr   (if (< %sv-b %sv-e) (/ (+ (- %sv-e %sv-b) (- %sv-rw 1ul)) %sv-rw) 0ul))
                   (%sv-wa   ,identity)
                   (scan-vec-agg ,identity)
                   (%sv-wt   ,identity))
               ;; 1. the warp's aggregate, round by round
               (dotimes (%sv-q %sv-nr)
                 (let (,@pos-bindings ,@x-bindings (%sv-a ,identity) (%sv-rt ,identity))
                   ,@loads
                   (set! %sv-a ,lane-fold)
                   (scan-warp ,fn %sv-a ,identity :inclusive :total %sv-rt)
                   (set! %sv-wa ,(apply-fn '%sv-wa '%sv-rt))))
               ;; 2. the warp's prefix within the workgroup (its last lane carries the aggregate), and the
               ;;    workgroup's total
               (set! scan-vec-agg (if (= %sv-lane (- %sv-w 1ul)) %sv-wa ,identity))
               (scan-workgroup ,fn scan-vec-agg ,identity :exclusive :total %sv-wt)
               ;; 3. the workgroup's prefix over the earlier workgroups; 4. the rounds, written
               (let ((%sv-p ,(%228-look-back-workgroup-form fn '%sv-wt identity '%sv-tk '%sv-lid)))
                 (let ((%sv-run ,(apply-fn '%sv-p 'scan-vec-agg)))
                   (dotimes (%sv-q %sv-nr)
                     (let (,@pos-bindings ,@x-bindings (%sv-a ,identity) (%sv-rt ,identity))
                       ,@loads
                       (set! %sv-a ,lane-fold)
                       (scan-warp ,fn %sv-a ,identity :exclusive :total %sv-rt)
                       (let ((%sv-y ,(apply-fn '%sv-run '%sv-a)))
                         ,@walk)
                       (set! %sv-run ,(apply-fn '%sv-run '%sv-rt)))))))
             (compiler-no-op)))))))

(defun %228-flags-round-scan (fn identity valuep exclusivep)
  "Endeavour 228, step 6a.  Forms, inside one round of %228-flags-expand's walk, for the segmented scan
   of the lanes' pairs (%sf-rc, %sf-rv) across the WARP: a Kogge-Stone scan in registers (two
   shuffle-ups a round, the lower lane on the LEFT); the round's total, the last lane's inclusive pair,
   broadcast into (%sf-rtc, %sf-rtv); with EXCLUSIVEP the lane's exclusive pair into (%sf-rec, %sf-rev),
   lane 0 taking (0, IDENTITY).  VALUEP NIL: the count alone.  Whole warps only: the round count is
   warp-uniform."
  (let ((comb (lambda (lc lv rc rv) (%228-seg-combine fn lc lv rc rv))))
    `((do-times-by-doubling+ (%sf-rd 1u (warp-size))
        (let ((%sf-ruc (shuffle-up %sf-rc %sf-rd))
              ,@(when valuep `((%sf-ruv (shuffle-up %sf-rv %sf-rd)))))
          ,@(when valuep
              `((set! %sf-rv (if (>= %sf-lane %sf-rd) ,(funcall comb '%sf-ruc '%sf-ruv '%sf-rc '%sf-rv) %sf-rv))))
          (set! %sf-rc (if (>= %sf-lane %sf-rd) (+ %sf-ruc %sf-rc) %sf-rc))))
      (set! %sf-rtc (shuffle %sf-rc (- (warp-size) 1u)))
      ,@(when valuep `((set! %sf-rtv (shuffle %sf-rv (- (warp-size) 1u)))))
      ,@(when exclusivep
          `((let ((%sf-rpc (shuffle-up %sf-rc 1u))
                  ,@(when valuep `((%sf-rpv (shuffle-up %sf-rv 1u)))))
              (set! %sf-rec (if (= %sf-lane 0u) 0u %sf-rpc))
              ,@(when valuep `((set! %sf-rev (if (= %sf-lane 0u) ,identity %sf-rpv))))))))))

(defun %228-flags-expand (kind fn vals flags identity out count)
  "Endeavour 228, step 5; step 6a's coalesced split.  The one-pass lowering behind the flags forms, KIND
   one of
     :offsets   -- offsets-from-flags: OUT (the offsets) gets each head's position, OUT[S] = N, and
                   the cell COUNT gets S, the number of segments (F1);
     :reduce    -- reduce-segments-by-flags: OUT[k] = FN folded over segment k of VALS, and COUNT (if
                   given) gets S (F2);
     :broadcast -- F2's VJP: OUT (per element) += VALS[k], k the element's segment (VALS per segment),
                   by atomic-add!.
   N is the length of FLAGS (:offsets), VALS (:reduce) or OUT (:broadcast).  scan-vec's split
   (%228-scan-vec-expand): global warp G = TK*NW + warp-id owns [G*SC, min((G+1)*SC, N)),
   SC = ceil(N / (NT*NW)), walked in rounds of W*V consecutive elements (V = *228-flags-per-lane*), lane
   l holding the V at round + l*V.  The pair is (heads, the fold since the last head).  Then:
     1. per round: the lane's pair over its V; the warp's segmented scan gives the round's total; the
        warp's aggregate folds the totals in round order;
     2. the workgroup's exclusive segmented scan (%228-flags-warp-and-workgroup-scan) of the warps'
        aggregates, each carried by its warp's LAST lane (the others (0, IDENTITY)) -> every lane of
        warp w gets the fold of warps 0..w-1; and the workgroup's total;
     3. look back over earlier workgroups -> the workgroup's pair; joined, the warp's start pair;
     4. the rounds again: per round the lane's exclusive pair in the warp joined to the carry gives its
        state (cnt = heads before it, run = the fold from the last of them); it walks its V: a head at
        j > 0 ENDS segment cnt-1 at j-1 -- this thread writes it, and only this one -- then starts
        segment cnt; the lane holding element N-1 writes the last segment, OUT[S] = N (:offsets) and
        COUNT; the carry takes the round's total.
   A write past the end of OUT (fewer than S + 1 offsets, or S results) is dropped, not made; so
   :broadcast skips a segment past the end of VALS (its forward result was dropped: no gradient).  N = 0:
   ticket 0's thread 0 writes COUNT = 0 (and OUT[0] = 0 for :offsets).  Deterministic names -- never
   gensyms -- so Pass 1 and Pass 2 see the same scratch bindings."
  (let* ((valuep (eq kind :reduce))
         (v *228-flags-per-lane*)
         (pkg (symbol-package '%sf-b))
         (ul (lambda (i) (intern (format nil "~dUL" i) pkg)))
         (idx (loop for i below v collect i))
         (ps (mapcar (lambda (i) (intern (format nil "%SF-P~d" i) pkg)) idx))
         (hs (mapcar (lambda (i) (intern (format nil "%SF-H~d" i) pkg)) idx))
         (xs (mapcar (lambda (i) (intern (format nil "%SF-X~d" i) pkg)) idx))
         (nvec (ecase kind (:offsets flags) (:reduce vals) (:broadcast out)))
         (comb (lambda (lc lv rc rv) (%228-seg-combine fn lc lv rc rv)))
         (write-out (lambda (k val)
                      `(when (< ,k (length~ ,out))
                         (set! (~ ,out ,k) ,val))))
         ;; one element of the second walk: head H at position J, value X (:reduce)
         (step-body
           (lambda (h j x)
             (ecase kind
               (:offsets
                `((when (= ,h 1u)
                    ,(funcall write-out '(to-ulong %sf-cnt) `(to-uint ,j))
                    (set! %sf-cnt (+ %sf-cnt 1u)))))
               (:reduce
                `((when (= ,h 1u)
                    (when (> ,j 0ul)
                      ,(funcall write-out '(to-ulong (- %sf-cnt 1u)) '%sf-run))
                    (set! %sf-cnt (+ %sf-cnt 1u))
                    (set! %sf-run ,x))
                  (when (= ,h 0u)
                    (set! %sf-run ,(%175-apply-binop fn '%sf-run x)))))
               (:broadcast
                `((when (= ,h 1u)
                    (set! %sf-cnt (+ %sf-cnt 1u)))
                  (when (< (to-ulong (- %sf-cnt 1u)) (length~ ,vals))
                    (atomic-add! (~ ,out ,j) (~ ,vals (to-ulong (- %sf-cnt 1u))))))))))
         (tail
           (ecase kind
             (:offsets `(,(funcall write-out '(to-ulong %sf-cnt) '(to-uint %sf-n))
                         (set! (~ ,count) %sf-cnt)))
             (:reduce `(,(funcall write-out '(to-ulong (- %sf-cnt 1u)) '%sf-run)
                        ,@(when count `((set! (~ ,count) %sf-cnt)))))
             (:broadcast nil)))
         (empty
           (ecase kind
             (:offsets `(,(funcall write-out '0ul '0u) (set! (~ ,count) 0u)))
             (:reduce (when count `((set! (~ ,count) 0u))))
             (:broadcast nil)))
         ;; a round's bindings, loads and the lane's pair over its V
         (round-bindings
           `((,(first ps) (+ %sf-b (+ (* (to-ulong %sf-q) %sf-rw) (* (to-ulong %sf-lane) ,(funcall ul v)))))
             ,@(mapcar (lambda (p i) `(,p (+ ,(first ps) ,(funcall ul i)))) (rest ps) (rest idx))
             ,@(mapcar (lambda (h) `(,h 0u)) hs)
             ,@(when valuep (mapcar (lambda (x) `(,x ,identity)) xs))
             (%sf-rc 0u) ,@(when valuep `((%sf-rv ,identity)))
             (%sf-rtc 0u) ,@(when valuep `((%sf-rtv ,identity)))
             (%sf-rec 0u) ,@(when valuep `((%sf-rev ,identity)))))
         (round-loads
           (mapcar (lambda (p h x)
                     `(when (< ,p %sf-e)
                        (set! ,h ,(%228-flags-head-form flags p))
                        ,@(when valuep `((set! ,x (~ ,vals ,p))))))
                   ps hs xs))
         (lane-pair
           (loop for h in hs for x in xs
                 append `(,@(when valuep
                              `((set! %sf-rv (if (= ,h 1u) ,x ,(%175-apply-binop fn '%sf-rv x)))))
                          (set! %sf-rc (+ %sf-rc ,h))))))
    (log:debug "228 flags expand ~s (warp rounds, ~d per lane): vals ~s flags ~s out ~s count ~s"
               kind v vals flags out count)
    `(progn
       (%warp-collective-check ,(if (eq kind :offsets) :offsets-from-flags :reduce-segments-by-flags))
       (let ((%sf-tk   (ordered-workgroup-id))
             (%sf-n    (length~ ,nvec))
             (%sf-nt   (* (get-num-groups 0) (get-num-groups 1) (get-num-groups 2)))
             (%sf-l    (get-local-linear-size))
             (%sf-lid  (get-local-linear-id))
             (%sf-lane (warp-lane))
             (%sf-wid  (to-ulong (warp-id)))
             (%sf-nw   (/ %sf-l (to-ulong (warp-size))))
             (%sf-rw   (* (to-ulong (warp-size)) ,(funcall ul v)))
             (%sf-tw   (* %sf-nt %sf-nw))
             (%sf-sc   (/ (+ %sf-n (- %sf-tw 1ul)) %sf-tw))
             (%sf-b    (* (+ (* %sf-tk %sf-nw) %sf-wid) %sf-sc))
             (%sf-e    (if (< (+ %sf-b %sf-sc) %sf-n) (+ %sf-b %sf-sc) %sf-n))
             (%sf-nr   (if (< %sf-b %sf-e) (/ (+ (- %sf-e %sf-b) (- %sf-rw 1ul)) %sf-rw) 0ul))
             (seg-flags-warp-c   (make-scratch-vector uint :match-num-warps-per-workgroup))
             ,@(when valuep `((seg-flags-warp-v (make-scratch-vector uint :match-num-warps-per-workgroup))))
             (seg-flags-status-c (make-scratch-vector ulong :match-num-workgroups :address-space :global))
             ,@(when valuep `((seg-flags-status-v (make-scratch-vector ulong :match-num-workgroups :address-space :global))))
             (seg-flags-epoch    (make-scratch-cell uint :address-space :global))
             (seg-flags-bcast-c  (make-scratch-cell uint))
             ,@(when valuep `((seg-flags-bcast-v (make-scratch-cell uint))))
             (%sf-wac 0u)
             ,@(when valuep `((%sf-wav ,identity)))
             (%sf-xc 0u)
             ,@(when valuep `((%sf-xv ,identity)))
             (%sf-ec 0u)
             ,@(when valuep `((%sf-ev ,identity)))
             (%sf-wc 0u)
             ,@(when valuep `((%sf-wv ,identity)))
             (%sf-gc 0u)
             ,@(when valuep `((%sf-gv ,identity))))
         ;; 1. the warp's aggregate pair, round by round
         (dotimes (%sf-q %sf-nr)
           (let (,@round-bindings)
             ,@round-loads
             ,@lane-pair
             ,@(%228-flags-round-scan fn identity valuep nil)
             ,@(when valuep `((set! %sf-wav ,(funcall comb '%sf-wac '%sf-wav '%sf-rtc '%sf-rtv))))
             (set! %sf-wac (+ %sf-wac %sf-rtc))))
         ;; 2. the warp's exclusive pair in the workgroup (its last lane carries the aggregate); the
         ;;    workgroup's total
         (set! %sf-xc (if (= %sf-lane (- (warp-size) 1u)) %sf-wac 0u))
         ,@(when valuep `((set! %sf-xv (if (= %sf-lane (- (warp-size) 1u)) %sf-wav ,identity))))
         ,@(%228-flags-warp-and-workgroup-scan fn identity valuep)
         ;; 3. the workgroup's pair over the earlier workgroups
         ,@(%228-flags-look-back fn identity valuep)
         ;; 4. the rounds again, from the warp's global pair
         (let ((%sf-cc (+ %sf-gc %sf-ec))
               ,@(when valuep `((%sf-cv ,(funcall comb '%sf-gc '%sf-gv '%sf-ec '%sf-ev)))))
           (dotimes (%sf-q %sf-nr)
             (let (,@round-bindings)
               ,@round-loads
               ,@lane-pair
               ,@(%228-flags-round-scan fn identity valuep t)
               (let ((%sf-cnt (+ %sf-cc %sf-rec))
                     ,@(when valuep `((%sf-run ,(funcall comb '%sf-cc '%sf-cv '%sf-rec '%sf-rev)))))
                 ,@(loop for p in ps for h in hs for x in xs
                         collect `(when (< ,p %sf-e)
                                    ,@(funcall step-body h p x)))
                 ,@(when tail
                     ;; this lane holds element N-1: it is in the last warp's range and in this lane's V
                     `((when (= %sf-e %sf-n)
                         (when (< ,(first ps) %sf-e)
                           (when (>= (+ ,(first ps) ,(funcall ul v)) %sf-n)
                             ,@tail))))))
               ,@(when valuep `((set! %sf-cv ,(funcall comb '%sf-cc '%sf-cv '%sf-rtc '%sf-rtv))))
               (set! %sf-cc (+ %sf-cc %sf-rtc))))
           ,@(when empty
               `((when (= %sf-n 0ul)
                   (when (= %sf-tk 0ul)
                     (when (= %sf-lid 0ul)
                       ,@empty)))))))
       (compiler-no-op))))

(defun %228-flat-search-form (offsets lo hi d result)
  "Endeavour 228, step 6b.  Forms setting RESULT to the number of segments s in [LO, HI) whose END item
   lies before merge diagonal D -- the end of segment s is merge item (offsets[s+1] - %fl-o0) + s, an
   increasing function of s -- by binary search; LO, HI and D ulong forms (HI <= the segment count).
   %while, so lanes may take different trip counts: no collective inside."
  `((let ((%fl-lo ,lo)
          (%fl-hi ,hi))
      (%while (< %fl-lo %fl-hi)
        (let ((%fl-mid (/ (+ %fl-lo %fl-hi) 2ul)))
          (if (< (+ (- (to-ulong (~ ,offsets (+ %fl-mid 1ul))) %fl-o0) %fl-mid) ,d)
              (set! %fl-lo (+ %fl-mid 1ul))
              (set! %fl-hi %fl-mid))))
      (set! ,result %fl-lo))))

(defun %228-segments-flat-form (fn vals offsets identity out)
  "Endeavour 228, step 6b.  reduce-segments :strategy :flat, inside %228-reduce-segments-expand's
   bindings (%rs-ns the segment count S, %rs-n = (length~ vals)).  The MERGE of the elements
   [o0, oS) (o0 = offsets[0], oS = offsets[S]) with the S segment ends has M = (oS - o0) + S items, the
   end of segment s at item (offsets[s+1] - o0) + s, after its last element.  scan-vec's split over
   the items: global warp G = TK*NW + warp-id (TK the ordered-workgroup-id) owns [G*SC, min((G+1)*SC, M)),
   SC = ceil(M / (NT*NW)), in rounds of W*V items (V = *228-flat-per-lane*), lane l the V at
   round + l*V.  A lane finds its position (s = the ends before it, j = o0 + d - s) by binary search:
   once per warp over all segments, then per round in the window [s_round, s_round + l*V] (each item
   is at most one end).  It loads its V candidate elements vals[j..j+V) and V candidate ends
   offsets[s+1..s+V] before walking: item i is the end of segment s when j = offsets[s+1], else element
   j.  The pair (ends, the fold since the last end) is the flags forms' segmented pair, so:
     1. per round the lane's pair, the warp's segmented scan (%228-flags-round-scan), the warp's
        aggregate; 2. the workgroup's exclusive scan of the aggregates (each warp's last lane carries
        it); 3. the look-back over workgroups (%228-flags-look-back); 4. the rounds again, ONE walk each:
        an element folds into the lane's run, an end of s writes OUT[s] (dropped past the end of OUT)
        and resets the run to IDENTITY -- except the lane's FIRST end, whose segment began before the
        lane: its run waits in %fl-first until the round scan gives the fold before the lane, then
        OUT[s] = fn(that, first).
   Each segment's end is one item, so each OUT[s] is written once, by one lane; an empty segment's run
   is IDENTITY.  Elements outside [o0, oS) are in no segment and never read.  Values cross memory as
   32 bits (the look-back's words): 32-bit elements only, checked in the type check.  Deterministic
   names -- never gensyms -- so Pass 1 and Pass 2 see the same scratch bindings."
  (let* ((v *228-flat-per-lane*)
         (pkg (symbol-package '%fl-o0))
         (ul (lambda (i) (intern (format nil "~dUL" i) pkg)))
         (u (lambda (i) (intern (format nil "~dU" i) pkg)))
         (idx (loop for i below v collect i))
         (xs (mapcar (lambda (i) (intern (format nil "%FL-X~d" i) pkg)) idx))
         (ys (mapcar (lambda (i) (intern (format nil "%FL-Y~d" i) pkg)) idx))
         (comb (lambda (lc lv rc rv) (%228-seg-combine fn lc lv rc rv)))
         ;; (sel k regs default): the register k names, k a uint form 0..V-1
         (sel (lambda (k regs default)
                (let ((form default))
                  (loop for i from (1- v) downto 0
                        do (setf form `(if (= ,k ,(funcall u i)) ,(nth i regs) ,form)))
                  form)))
         ;; a round's bindings: the lane's diagonal, its position, its candidates, its pair
         (round-bindings
           `((%fl-d (+ %fl-b (+ (* (to-ulong %sf-q) %fl-rw) (* (to-ulong %sf-lane) ,(funcall ul v)))))
             (%fl-s 0ul)
             (%fl-j 0ul)
             (%fl-k 0u)
             (%fl-m 0u)
             (%fl-run ,identity)
             (%fl-first ,identity)
             ,@(mapcar (lambda (x) `(,x ,identity)) xs)
             ,@(mapcar (lambda (y) `(,y (+ %fl-os 1ul))) ys)
             (%sf-rc 0u) (%sf-rv ,identity)
             (%sf-rtc 0u) (%sf-rtv ,identity)
             (%sf-rec 0u) (%sf-rev ,identity)))
         ;; find the lane's position, load its candidates (guards: inside the warp's items, the
         ;; segments' elements, the vector)
         (round-prologue
           `((when (< %fl-d %fl-e)
               ,@(%228-flat-search-form
                  offsets '%fl-sr
                  `(if (< (+ %fl-sr (* (to-ulong %sf-lane) ,(funcall ul v))) %rs-ns)
                       (+ (+ %fl-sr (* (to-ulong %sf-lane) ,(funcall ul v))) 1ul)
                       %rs-ns)
                  '%fl-d '%fl-s)
               (set! %fl-j (- (+ %fl-o0 %fl-d) %fl-s))
               ,@(loop for x in xs for i in idx
                       collect `(when (< (+ %fl-j ,(funcall ul i)) %fl-os)
                                  (when (< (+ %fl-j ,(funcall ul i)) %rs-n)
                                    (set! ,x (~ ,vals (+ %fl-j ,(funcall ul i)))))))
               ,@(loop for y in ys for i in idx
                       collect `(when (< (+ %fl-s ,(funcall ul i)) %rs-ns)
                                  (set! ,y (to-ulong (~ ,offsets (+ (+ %fl-s ,(funcall ul i)) 1ul)))))))))
         ;; walk the lane's V items.  WRITEP: an end writes OUT[s] -- but the lane's FIRST end keeps its
         ;; run in %fl-first instead, since that segment began before the lane (the round scan's exclusive
         ;; pair supplies the rest of it)
         (walk
           (lambda (writep)
             (loop for i in idx
                   collect `(when (< (+ %fl-d ,(funcall ul i)) %fl-e)
                              (if (= (+ %fl-j (to-ulong %fl-m)) ,(funcall sel '%fl-k ys '(+ %fl-os 1ul)))
                                  (progn
                                    ,@(when writep
                                        `((if (= %fl-k 0u)
                                              (set! %fl-first %fl-run)
                                              (when (< (+ %fl-s (to-ulong %fl-k)) (length~ ,out))
                                                (set! (~ ,out (+ %fl-s (to-ulong %fl-k))) %fl-run)))))
                                    (set! %fl-run ,identity)
                                    (set! %fl-k (+ %fl-k 1u)))
                                  (progn
                                    (set! %fl-run ,(%175-apply-binop fn '%fl-run (funcall sel '%fl-m xs identity)))
                                    (set! %fl-m (+ %fl-m 1u))))))))
         ;; the next round's first position: the last lane's, after its walk
         (advance
           `((set! %fl-sr (shuffle (+ %fl-s (to-ulong %fl-k)) (- (warp-size) 1u))))))
    `(when (> %rs-ns 0ul)
       (let ((%sf-tk   (ordered-workgroup-id))
             (%sf-nt   %rs-nt)
             (%sf-lid  %rs-lid)
             (%sf-lane (warp-lane))
             (%sf-wid  (to-ulong (warp-id)))
             (%sf-nw   %rs-nw)
             (%fl-o0   (to-ulong (~ ,offsets 0ul)))
             (%fl-os   (to-ulong (~ ,offsets %rs-ns)))
             (%fl-mm   (+ (- %fl-os %fl-o0) %rs-ns))
             (%fl-rw   (* %rs-w ,(funcall ul v)))
             (%fl-tw   (* %rs-nt %rs-nw))
             (%fl-sc   (/ (+ %fl-mm (- %fl-tw 1ul)) %fl-tw))
             (%fl-b    (* (+ (* %sf-tk %rs-nw) %sf-wid) %fl-sc))
             (%fl-e    (if (< (+ %fl-b %fl-sc) %fl-mm) (+ %fl-b %fl-sc) %fl-mm))
             (%fl-nr   (if (< %fl-b %fl-e) (/ (+ (- %fl-e %fl-b) (- %fl-rw 1ul)) %fl-rw) 0ul))
             (%fl-sb   0ul)
             (%fl-sr   0ul)
             (seg-flags-warp-c   (make-scratch-vector uint :match-num-warps-per-workgroup))
             (seg-flags-warp-v   (make-scratch-vector uint :match-num-warps-per-workgroup))
             (seg-flags-status-c (make-scratch-vector ulong :match-num-workgroups :address-space :global))
             (seg-flags-status-v (make-scratch-vector ulong :match-num-workgroups :address-space :global))
             (seg-flags-epoch    (make-scratch-cell uint :address-space :global))
             (seg-flags-bcast-c  (make-scratch-cell uint))
             (seg-flags-bcast-v  (make-scratch-cell uint))
             (%sf-wac 0u) (%sf-wav ,identity)
             (%sf-xc 0u)  (%sf-xv ,identity)
             (%sf-ec 0u)  (%sf-ev ,identity)
             (%sf-wc 0u)  (%sf-wv ,identity)
             (%sf-gc 0u)  (%sf-gv ,identity))
         ;; the warp's first position, by a search over every segment (all lanes alike)
         (when (< %fl-b %fl-e)
           ,@(%228-flat-search-form offsets '0ul '%rs-ns '%fl-b '%fl-sb))
         ;; 1. the warp's aggregate pair, round by round
         (set! %fl-sr %fl-sb)
         (dotimes (%sf-q %fl-nr)
           (let (,@round-bindings)
             ,@round-prologue
             ,@(funcall walk nil)
             (set! %sf-rc %fl-k)
             (set! %sf-rv %fl-run)
             ,@(%228-flags-round-scan fn identity t nil)
             (set! %sf-wav ,(funcall comb '%sf-wac '%sf-wav '%sf-rtc '%sf-rtv))
             (set! %sf-wac (+ %sf-wac %sf-rtc))
             ,@advance))
         ;; 2. the warp's exclusive pair in the workgroup; the workgroup's total
         (set! %sf-xc (if (= %sf-lane (- (warp-size) 1u)) %sf-wac 0u))
         (set! %sf-xv (if (= %sf-lane (- (warp-size) 1u)) %sf-wav ,identity))
         ,@(%228-flags-warp-and-workgroup-scan fn identity t)
         ;; 3. the workgroup's pair over the earlier workgroups
         ,@(%228-flags-look-back fn identity t)
         ;; 4. the rounds again, each lane's run from the fold since the last end before it
         (let ((%fl-cc (+ %sf-gc %sf-ec))
               (%fl-cv ,(funcall comb '%sf-gc '%sf-gv '%sf-ec '%sf-ev)))
           (set! %fl-sr %fl-sb)
           (dotimes (%sf-q %fl-nr)
             (let (,@round-bindings)
               ,@round-prologue
               ,@(funcall walk t)
               (set! %sf-rc %fl-k)
               (set! %sf-rv %fl-run)
               ,@(%228-flags-round-scan fn identity t t)
               ;; the lane's first end: its segment's fold before the lane, on the LEFT of the lane's part
               (when (> %fl-k 0u)
                 (when (< %fl-s (length~ ,out))
                   (set! (~ ,out %fl-s)
                         ,(%175-apply-binop fn (funcall comb '%fl-cc '%fl-cv '%sf-rec '%sf-rev) '%fl-first))))
               (set! %fl-cv ,(funcall comb '%fl-cc '%fl-cv '%sf-rtc '%sf-rtv))
               (set! %fl-cc (+ %fl-cc %sf-rtc))
               ,@advance)))))))

(defun %228-normalize-reduce-segments-form (expr)
  "Endeavour 228, step 4.  reduce-segments form EXPR in its canonical shape,
     (REDUCE-SEGMENTS FN VALS OFFSETS IDENTITY OUT :strategy S :segments K :%broadcast B),
   S one of :auto :thread :warp :workgroup :flat (default :auto), K the segment count or NIL (step 5:
   NIL means (length~ offsets) - 1), B T or NIL.  :%broadcast is internal --
   the VJP emits it: OUT[j] += VALS[s] for every j of segment s, by atomic-add! (VALS then holds one
   value per SEGMENT, OUT one per element).  Idempotent.  Owns the argument refusals: VALS, OFFSETS and
   OUT name vectors, the keys come in pairs from the set, the strategy is a literal one of the four, OUT
   is neither VALS nor OFFSETS."
  (let ((keys '(:strategy :segments :%broadcast)))
    (when (< (length expr) 6)
      (%228-fail "reduce-segments takes a function, a values vector, an offsets vector, an identity and an output vector: (reduce-segments #'+ vals offsets 0.0 out).  Got ~s."
                 expr))
    (destructuring-bind (fn vals offsets identity out &rest tail) (cdr expr)
      (dolist (v (list vals offsets out))
        (unless (and v (symbolp v) (not (keywordp v)))
          (%228-fail "reduce-segments: ~s is not a vector.  reduce-segments reads a values vector and an offsets vector and writes one result per segment into an output vector, each named: (reduce-segments #'+ vals offsets 0.0 out)."
                     v)))
      (unless (evenp (length tail))
        (%228-fail "reduce-segments: the keys after the output vector come in pairs (:strategy :warp), got ~s." tail))
      (loop for (k nil) on tail by #'cddr
            do (unless (member k keys)
                 (%228-fail "reduce-segments: ~s is not one of its keys.  Its keys are :strategy -- :auto (the default), :thread, :warp, :workgroup or :flat -- and :segments, the number of segments when OFFSETS is longer than it needs to be (as offsets-from-flags leaves it)."
                            k)))
      (let ((s (or (getf tail :strategy) :auto))
            (b (%228-scan-vec-bool (getf tail :%broadcast) :%broadcast)))
        (unless (member s '(:auto :thread :warp :workgroup :flat))
          (%228-fail "reduce-segments: the strategy is :auto, :thread, :warp, :workgroup or :flat, written in the source (it picks the lowering), not ~s."
                     s))
        (unless b
          (when (eq out vals)
            (%228-fail "reduce-segments: the output ~s is also the values vector.  Another worker may still be reading the element a result is written over -- write the results into a separate vector of one element per segment."
                       out)))
        (when (eq out offsets)
          (%228-fail "reduce-segments: the output ~s is also the offsets vector.  Write the results into a separate vector of one element per segment."
                     out))
        `(,(car expr) ,fn ,vals ,offsets ,identity ,out :strategy ,s :segments ,(getf tail :segments) :%broadcast ,b)))))

(defun %228-reduce-segments-expand (norm)
  "Endeavour 228, step 4.  The lowering of normalized reduce-segments form NORM (R2-R3, R5 of scan.md).
   Shared bindings (%rs-ns segments -- the :segments value when given
   (step 5), else (length~ offsets) - 1; %rs-nt workgroups of %rs-l threads, %rs-wg the workgroup's
   linear id, %rs-nw warps of %rs-w lanes), then the strategy's body.  :auto computes the strategy code
   %rs-st at run time from N = (length~ vals) -- of OUT when broadcasting, whose OUT is per element --
   against *228-segment-auto-thresholds* and runs one of the three bodies under a uniform condition.
   Step 6b: :flat (%228-segments-flat-form), a merge-path walk balanced over elements AND segment
   ends; :auto does not pick it yet.  Deterministic names -- never gensyms -- so Pass 1 and Pass 2 see the same scratch bindings."
  (destructuring-bind (op fn vals offsets identity out &key strategy segments %broadcast) norm
    (declare (ignore op))
    (destructuring-bind (t1 t2) *228-segment-auto-thresholds*
      (let ((code (ecase strategy (:thread 0) (:warp 1) (:workgroup 2) (:flat 3) (:auto nil))))
        `(progn
           (%warp-collective-check :reduce-segments)
           (let ((%rs-no  (length~ ,offsets))
                 (%rs-ns  ,(if segments
                             `(to-ulong ,segments)
                             '(if (> %rs-no 0ul) (- %rs-no 1ul) 0ul)))
                 (%rs-n   (length~ ,(if %broadcast out vals)))
                 (%rs-nt  (* (get-num-groups 0) (get-num-groups 1) (get-num-groups 2)))
                 (%rs-wg  (+ (get-workgroup-id 0)
                             (* (get-num-groups 0) (+ (get-workgroup-id 1)
                                                      (* (get-num-groups 1) (get-workgroup-id 2))))))
                 (%rs-l   (get-local-linear-size))
                 (%rs-lid (get-local-linear-id))
                 (%rs-w   (to-ulong (warp-size)))
                 (%rs-nw  (/ %rs-l %rs-w))
                 (%rs-st  ,(if code
                               (%228-int-literal code "u")
                               `(if (<= %rs-n (* %rs-ns ,(%228-int-literal t1 "ul"))) 0u
                                    (if (<= %rs-n (* %rs-ns ,(%228-int-literal t2 "ul"))) 1u 2u)))))
             ,@(cond
                 (%broadcast
                  (list (%228-segments-broadcast-form vals offsets out)))
                 (code
                  (list (ecase strategy
                          (:thread    (%228-segments-thread-form fn vals offsets identity out))
                          (:warp      (%228-segments-warp-form fn vals offsets identity out))
                          (:workgroup (%228-segments-workgroup-form fn vals offsets identity out))
                          (:flat      (%228-segments-flat-form fn vals offsets identity out)))))
                 (t
                  `((when (= %rs-st 0u) ,(%228-segments-thread-form fn vals offsets identity out))
                    (when (= %rs-st 1u) ,(%228-segments-warp-form fn vals offsets identity out))
                    (when (= %rs-st 2u) ,(%228-segments-workgroup-form fn vals offsets identity out))))))
           (compiler-no-op))))))

(defun %228-reduce-segments-check-types (norm env context location)
  "Endeavour 228, step 4.  Refuses a reduce-segments whose VALS, OFFSETS or OUT is not a vector, whose
   offsets are not integers, whose VALS / OUT elements differ from the identity's type, or -- for a
   strategy that combines lanes (:warp, :workgroup, :auto) -- whose elements a shuffle cannot move; for :flat (step 6b), whose elements are not 32 bits."
  (destructuring-bind (op fn vals offsets identity out &key strategy segments %broadcast) norm
    (declare (ignore op fn segments %broadcast))
    (let ((ity (resolve-type-alias
                (get-single-value-type (analyze-expression identity env context location)))))
      (flet ((rank-1 (v what)
               (let* ((vt (semantic-node-type (analyze-expression v env context location)))
                      (rank (%get-tensor-arity vt)))
                 (unless (eql rank 1)
                   (%228-fail "reduce-segments: the ~a ~s must be a vector (a rank-1 tensor), but its type ~s ~a."
                              what v vt (if rank (format nil "has rank ~d" rank) "is not a tensor")))
                 (resolve-type-alias (semantic-node-type
                                      (analyze-expression `(~ ,v 0) env context location))))))
        (let ((ot (rank-1 offsets "offsets")))
          (log:debug "228 reduce-segments: offsets ~s elements ~s" offsets ot)
          (unless (and (symbolp ot) (member (symbol-name ot) '("UINT" "INT" "ULONG" "LONG") :test #'string=))
            (%228-fail "reduce-segments: the offsets ~s are ~a.  Offsets are segment start positions (CSR row pointers): uint, int, ulong or long."
                       offsets ot)))
        (dolist (v (remove-duplicates (list vals out)))
          (let ((et (rank-1 v (if (eq v out) "output" "values"))))
            (log:debug "228 reduce-segments: ~s elements ~s; identity ~s; strategy ~s" v et ity strategy)
            (unless (and (symbolp ity) (symbolp et) (string-equal (symbol-name et) (symbol-name ity)))
              (%228-fail "reduce-segments: the elements of ~s are ~a but the identity ~s is ~a.  The identity must have the element type -- write it as a ~a."
                         v et identity ity et))
            (unless (or (eq strategy :thread)
                        (member (symbol-name et) (mapcar #'symbol-name *shuffle-value-types*) :test #'string=))
              (%228-fail "reduce-segments: the elements of ~s are ~a.  The ~(~s~) strategy combines lanes with shuffles, which move ~{~(~a~)~^, ~} -- use :strategy :thread for other element types."
                         v et strategy *shuffle-value-types*))
            (when (and (eq strategy :flat)
                       (not (member (symbol-name et) '("UINT" "INT" "FLOAT") :test #'string=)))
              (%228-fail "reduce-segments: the elements of ~s are ~a.  :strategy :flat carries each workgroup's partial fold to the next through a 32-bit word of its look-back, so it reduces 32-bit uint, int or float elements -- use :thread, :warp or :workgroup for ~a."
                         v et et))))))))

(macrolet ((def-228-scan-scanners ()
             `(progn
                ,@(loop for pkg in '(:crisp.compiler :crisp-language)
                        collect `(defmethod scan-operator ((op (eql (intern "SCAN-WORKGROUP" (find-package ,pkg)))) args)
                                   (let ((norm (ignore-errors (%228-normalize-scan-form (cons op args)))))
                                     (if norm
                                         (%scan-reduction-maybe-implicit (car norm) (cdr norm)
                                                                         (lambda () (call-next-method)))
                                         (call-next-method))))))))
  (def-228-scan-scanners))

(macrolet ((def-228-scan-vec-scanners ()
             `(progn
                ,@(loop for pkg in '(:crisp.compiler :crisp-language)
                        collect `(defmethod scan-operator ((op (eql (intern "SCAN-VEC" (find-package ,pkg)))) args)
                                   (let ((norm (ignore-errors (%228-normalize-scan-vec-form (cons op args)))))
                                     (if norm
                                         (scan-form (%228-scan-vec-expand norm))
                                         (call-next-method))))))))
  (def-228-scan-vec-scanners))

(macrolet ((def-228-reduce-segments-scanners ()
             `(progn
                ,@(loop for pkg in '(:crisp.compiler :crisp-language)
                        collect `(defmethod scan-operator ((op (eql (intern "REDUCE-SEGMENTS" (find-package ,pkg)))) args)
                                   (let ((norm (ignore-errors (%228-normalize-reduce-segments-form (cons op args)))))
                                     (if norm
                                         (scan-form (%228-reduce-segments-expand norm))
                                         (call-next-method))))))))
  (def-228-reduce-segments-scanners))

(macrolet ((def-228-flags-scanners ()
             `(progn
                ,@(loop for pkg in '(:crisp.compiler :crisp-language)
                        collect `(defmethod scan-operator ((op (eql (intern "OFFSETS-FROM-FLAGS" (find-package ,pkg)))) args)
                                   (let ((norm (ignore-errors (%228-normalize-offsets-from-flags-form (cons op args)))))
                                     (if norm
                                         (destructuring-bind (o flags offsets count) norm
                                           (declare (ignore o))
                                           (scan-form (%228-flags-expand :offsets nil nil flags nil offsets count)))
                                         (call-next-method))))
                        collect `(defmethod scan-operator ((op (eql (intern "REDUCE-SEGMENTS-BY-FLAGS" (find-package ,pkg)))) args)
                                   (let ((norm (ignore-errors (%228-normalize-reduce-segments-by-flags-form (cons op args)))))
                                     (if norm
                                         (scan-form (%228-reduce-segments-by-flags-expand norm))
                                         (call-next-method))))))))
  (def-228-flags-scanners))

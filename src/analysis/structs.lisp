;;; src/analysis/structs.lisp
(in-package :crisp.compiler)
 

(defun get-array-element-type (type)
  "Determines the element type of an array, pointer, cell, or tensor type.
   Returns NIL if unknown.
   Handles single-element list wrapping, e.g. ((array float 4)) → (array float 4)."
  (let* ((type (if (and (listp type) (= (length type) 1) (listp (first type)))
                   (first type)
                   type))
         (type (resolve-type-alias type)))
    (cond
     ((listp type)
      (let ((base (first type)))
        (if (and (symbolp base)
                 (member (symbol-name base)
                         '("CELL" "VECTOR" "MATRIX" "TENSOR" "PTR" "ARRAY" "POINTER")
                         :test #'string-equal))
            (second type)
            nil)))
     ((symbolp type)
      (let ((unmangled (unmangle-template-struct-name type)))
        (if (and (consp unmangled)
                 (symbolp (first unmangled))
                 (member (symbol-name (first unmangled))
                         '("CELL" "TENSOR" "VECTOR" "MATRIX")
                         :test #'string-equal))
            (second unmangled)
            nil)))
     (t nil))))

(defun get-struct-member-index (struct-type-name member-name)
  "Helper to find the physical index of a struct member, accounting for padding.
   ADV-018: a def-type alias of a c-t-qualified struct, (def-type fast-cfg (my-cfg :exec :fast)),
   is resolved to the qualified type first, so set! through an accessor works on it."
  ;; ADV-018: resolve a def-type alias first (it may resolve to a symbol or a (NAME :k v) list).
  (when (and (symbolp struct-type-name)
             (not (lookup-struct-definition struct-type-name)))
    (let ((resolved (resolve-type-alias struct-type-name)))
      (unless (eq resolved struct-type-name)
        (log:debug "get-struct-member-index: alias ~a -> ~s" struct-type-name resolved)
        (setf struct-type-name resolved))))
  ;; Resolve derived types to their base type first
  (let ((original-type struct-type-name)
        (struct-type-name (if (symbolp struct-type-name)
                              (get-type-base struct-type-name)
                              struct-type-name)))
    (when (and (symbolp original-type) (not (eq original-type struct-type-name)))
      (log:debug "Resolved derived type ~a to base type ~a" original-type struct-type-name))
    (let ((search-key (if (and (consp struct-type-name) (valid-type-p struct-type-name))
                          (mangle-template-struct-name (first struct-type-name) (rest struct-type-name))
                          struct-type-name)))
    (log:info "Looking up struct member ~a in type ~a (key: ~a params?: ~a)" member-name struct-type-name search-key (valid-type-p struct-type-name))
    (let ((struct-def (or (find-struct-definition-by-name search-key)
                          ;; Fallback: If mangled name not found, try base type (for incomplete types with props)
                          (when (and (consp struct-type-name) (valid-type-p struct-type-name))
                                (find-struct-definition-by-name (first struct-type-name))))))
      ;; Robust Lookup: If not found by symbol, try by name (ignoring package)
      (unless struct-def
        (error "Unknown struct type '~a' during member lookup." struct-type-name))

      (let* ((indices (crisp-struct-definition-field-indices struct-def))
             (index (gethash member-name indices)))
        ;; Robust Member Lookup: If not found by symbol, try by name
        (unless index
          (maphash (lambda (k v)
                     (when (string-equal (symbol-name k) (symbol-name member-name))
                           (setf index v)))
                   indices))

        (unless index
          (error "Struct '~a' has no member named '~a'." struct-type-name member-name))
        index)))))



(defun numeric-type-category (type-name)
  "Returns the category (:signed-int, :unsigned-int, :float) if TYPE-NAME is a numeric
   scalar in *crisp-types*, or NIL otherwise. Resolves aliases and derived types first."
  (let* ((resolved (resolve-type-alias type-name))
            (base (get-type-base resolved))
            (crisp-type (when (symbolp base) (gethash base *crisp-types*))))
    (when (and crisp-type
                  (member (crisp-type-category crisp-type) '(:signed-int :unsigned-int :float)))
      (crisp-type-category crisp-type))))



(defun analyze-struct-construction (expr env context location)
  "Analyzes a (%construct-struct type-name arg1 arg2 ...) form.
   Supports implicit promotion of base-type values to branded member types
   in struct constructors (the birthplace of branded values).
   Uses get-single-value-type to normalize function-call return type lists
   (e.g. ((STORAGE GLOBAL)) -> (STORAGE GLOBAL)) before type comparison."
  (let* ((type-name (second expr))
         (raw-args (cddr expr))
         ;; ADV-018: a trailing :%ct-props :k v ... is not runtime arguments; it makes the
         ;; constructed value's type the complete (NAME :k v ...).
         (ct-tail (nth-value 1 (%split-ct-props-args raw-args)))
         (args (values (%split-ct-props-args raw-args)))
         (result-type (if ct-tail (cons type-name ct-tail) type-name))
         (struct-def (lookup-struct-definition type-name)))
    (log:debug "analyze-struct-construction ~a: ct-tail ~s -> result type ~s" type-name ct-tail result-type)
    (unless struct-def
      (error 'crisp-unknown-type-error :type-name type-name :source-location location))

    ;; Validate argument count against original members (excluding compile-time properties)
    (let* ((all-members (crisp-struct-definition-members struct-def))
           (members (remove-if (lambda (m) (and (consp m) (eq (third m) :c-t))) all-members)))
      (unless (= (length args) (length members))
        (error "Struct constructor for ~a expects ~a arguments, got ~a."
          type-name (length members) (length args)))

      ;; Analyze arguments
      (let ((arg-nodes
             (loop for arg in args
                   for member in members
                   for i from 0
                   collect (let ((node (analyze-expression arg env context (append location (list (+ 2 i)))))
                                 (expected-type (second member)))
                             ;; get-single-value-type unwraps ((STORAGE GLOBAL)) -> (STORAGE GLOBAL)
                             ;; for function-call nodes whose semantic-call-type is a return-types list
                             (let ((arg-type (get-single-value-type node)))
                               (log:debug "STRUCT-CTOR ~a member ~a: arg-type=~a expected=~a"
                                          type-name (first member) arg-type expected-type)
                               ;; Endeavour 219: a bool (e.g. a comparison, which was an int before 219)
                               ;; widens into an int / uint / long / ulong member -- cast it, as the
                               ;; derivation graph allows.  Every other mismatch stays exactly as strict.
                               (when (and (not (type-equal-p arg-type expected-type))
                                          (%bool-type-p arg-type)
                                          (symbolp expected-type)
                                          (types-assignable-p arg-type expected-type))
                                 (log:debug "219: STRUCT-CTOR ~a member ~a: bool widened to ~a"
                                            type-name (first member) expected-type)
                                 (setf node (make-semantic-value-cast
                                             :type expected-type :arg node
                                             :source-location (append location (list (+ 2 i))))
                                       arg-type expected-type))
                               ;; Type check with branded type promotion
                               (unless (type-equal-p arg-type expected-type)
                                 (let ((brand-def (is-brand-type-p expected-type)))
                                   (if brand-def
                                       ;; Branded member: check numeric compatibility with base type
                                       (let* ((base-type (brand-definition-base-type brand-def))
                                                 (arg-cat (numeric-type-category arg-type))
                                                 (base-cat (numeric-type-category base-type)))
                                         (if (and arg-cat base-cat)
                                             ;; Compatible numeric types - wrap in a value cast to the base type
                                             (progn
                                              (log:debug "Constructor promotion: ~a -> ~a (base ~a) for member ~a"
                                                         arg-type expected-type base-type (first member))
                                              (setf node (make-semantic-value-cast
                                                          :type base-type
                                                          :arg node
                                                          :source-location (append location (list (+ 2 i))))))
                                             ;; Not numeric-compatible
                                             (error 'crisp-type-error
                                               :expected expected-type
                                               :inferred arg-type
                                               :source-location location)))
                                       ;; Not a branded member -> real type error
                                       (error 'crisp-type-error
                                         :expected expected-type
                                         :inferred arg-type
                                         :source-location location))))
                               node)))))

        (make-semantic-struct-construction
         :type result-type
         :args arg-nodes
         :source-location location)))))

(defun analyze-extract-struct-member-expression (expr env context location)
  "Analyzes a `%extract-struct-member` expression.
   Form: (%extract-struct-member object-node index-literal)"
  (let* ((obj-node (analyze-expression (second expr) env context (append location '(1))))
         (index (third expr)) ;; Expecting a raw integer literal from the macro expansion
         (obj-type (semantic-node-type obj-node)))

    ;; ADV-018: resolve a def-type alias / c-t-qualified type to the struct NAME first.
    (unless (symbolp (%member-access-struct-name obj-type))
      (error "Cannot extract member from non-struct type ~a" obj-type))

    ;; Lookup struct definition (handles derived types and package issues)
    (let* ((struct-def (lookup-struct-definition (%member-access-struct-name obj-type))))
      (unless struct-def
        (error "Unknown struct type ~a in extraction." obj-type))

      (let* ((padded-members (crisp-struct-definition-padded-members struct-def))
             ;; We need to map the "logical" index i to the "physical" index in the padded struct.
             ;; However, our macro passes the 'logical' index.
             ;; But wait, the macro loop `for i from 0` matches `parsed-members`.
             ;; `padded-members` has EXTRA fields. We need to find the Nth *non-padding* member.
             ;; Let's iterate padded-members to find the Nth logical member's actual index.
             (physical-index -1)
             (logical-count -1)
             (target-member-type nil))

        (loop for m in padded-members
              for idx from 0
              do (unless (alexandria:starts-with-subseq "_PAD" (symbol-name (first m)))
                   (incf logical-count)
                   (when (= logical-count index)
                         (setf physical-index idx)
                         (setf target-member-type (second m))
                         (cl:return))))

        (when (= physical-index -1)
              (error "Invalid member index ~a for struct ~a" index obj-type))

        (make-semantic-extract-value
         :type target-member-type
         :aggregate-node obj-node
         :index physical-index
         :source-location location)))))


(defun analyze-insert-struct-member-expression (expr env context location)
  "Analyzes a `%insert-struct-member` expression.
   Form: (%insert-struct-member object-node index-literal value-node)"
  (let* ((obj-node (analyze-expression (second expr) env context (append location '(1))))
         (index (third expr)) ;; Expecting a raw integer literal from the macro expansion
         (value-node (analyze-expression (fourth expr) env context (append location '(3))))
         (obj-type (semantic-node-type obj-node)))

    ;; ADV-018: resolve a def-type alias / c-t-qualified type to the struct NAME first.
    ;; The node's own :type stays OBJ-TYPE (the qualified type is still the value's type).
    (unless (symbolp (%member-access-struct-name obj-type))
      (error "Cannot insert member into non-struct type ~a" obj-type))

    (let ((struct-def (lookup-struct-definition (%member-access-struct-name obj-type))))
      (unless struct-def
        (error "Unknown struct type ~a in insertion." obj-type))

      (let* ((padded-members (crisp-struct-definition-padded-members struct-def))
             (physical-index -1)
             (logical-count -1)
             (target-member-type nil))

        (loop for m in padded-members
              for idx from 0
              do (unless (alexandria:starts-with-subseq "_PAD" (symbol-name (first m)))
                   (incf logical-count)
                   (when (= logical-count index)
                         (setf physical-index idx)
                         (setf target-member-type (second m))
                         (cl:return))))

        (when (= physical-index -1)
              (error "Invalid member index ~a for struct ~a" index obj-type))

        ;; Type-check the value against the target member type
        (let ((value-type (semantic-node-type value-node)))
          (unless (types-compatible-p value-type target-member-type)
            (error 'crisp-type-error
              :expected target-member-type
              :inferred value-type
              :source-location location)))

        (make-semantic-insert-value
         :type obj-type
         :aggregate-node obj-node
         :index physical-index
         :value-node value-node
         :source-location location)))))



(defun %tensor-type-p (type)
  "Returns T if TYPE denotes a tensor (list or mangled-symbol form)."
  (cond
    ((and (listp type) (symbolp (first type)))
     (string-equal (symbol-name (first type)) "TENSOR"))
    ((symbolp type)
     (let ((name (symbol-name type)))
       (and (>= (length name) 7)
            (string-equal (subseq name 0 7) "TENSOR_"))))
    (t nil)))

;;; ======================================================================
;;; BUG 039 — N-D indexing inside a def-function silently dropped every index past the first.
;;;
;;; `(~ dst i j)` in a sub-function whose parameter type came from a `def-type` ALIAS compiled
;;; to `dst[i]`: a 4x4 fill wrote FOUR cells instead of sixteen, on hardware, with no error.
;;; The identical body in a KERNEL was correct, because kernel parameters are exploded and
;;; reassembled and so carry the mangled `TENSOR_*` type, while a sub-function parameter keeps
;;; whatever the declare said.
;;;
;;; analyze-aref-expression dispatches on (%get-tensor-arity array-type).  That helper knew the
;;; list form `(tensor elem N ...)` and mangled symbols but not aliases, returned NIL, and the
;;; analyzer fell through to the "Cell / array path: single index" — which uses only the first
;;; index and DISCARDS the rest.  %get-tensor-align had the same hole.
;;;
;;; TWO CHANGES, because the fix and the failure MODE are separate problems.
;;;
;;; 1. Resolve aliases in both helpers, via canonicalize-type-specifier — which already resolves
;;;    def-type aliases and re-mangles, and whose output %get-tensor-arity already understands.
;;;
;;;    NOT by canonicalising parameter types once at declaration, which was the other candidate.
;;;    The emitted symbol for the repro is `fill_seven_mat_t_mat_t`: the ALIAS NAME is
;;;    load-bearing for name mangling and overload resolution, so normalising param types at the
;;;    declaration would change mangled names.  The alias must survive; only the QUERIES about
;;;    it need to see through it.
;;;
;;; 2. Make the fall-through LOUD.  Silence here is not incidental — it is the whole reason 039
;;;    reached hardware, and it is the THIRD time this exact path has bitten: endeavor 138 fixed
;;;    it for compound tensor targets (see the comment above `target-form`, "silently DROPPED
;;;    every index past the first"), 039 is the alias case, and each was found only by chasing a
;;;    wrong NUMBER.  The tensor path already errors on a known-but-mismatched arity; the gap is
;;;    that an UNKNOWN arity took the single-index path instead.  A cell or 1-D array is never
;;;    indexed with two subscripts, so multiple indices arriving there now error with the type
;;;    named.  Any future member of this family fails at compile time instead of computing a
;;;    plausible wrong answer.
;;; ======================================================================
(defun %get-tensor-arity (type)
  "Returns the compile-time arity N of TYPE as an integer, or NIL.
   Handles list form (tensor elem N ...), mangled-symbol form, and — BUG 039 — a `def-type`
   ALIAS, resolved through canonicalize-type-specifier."
  (labels ((coerce-n (raw)
             (etypecase raw
               (integer raw)
               (symbol  (ignore-errors (parse-integer (symbol-name raw) :junk-allowed nil)))
               (t nil))))
    (cond
      ((and (listp type) (symbolp (first type))
            (string-equal (symbol-name (first type)) "TENSOR"))
       (coerce-n (third type)))
      ((symbolp type)
       (let ((unmangled (unmangle-template-struct-name type)))
         (if (and (consp unmangled) (symbolp (first unmangled))
                  (string-equal (symbol-name (first unmangled)) "TENSOR"))
             (coerce-n (third unmangled))
             ;; BUG 039: a def-type alias reaches here unrecognised.  Canonicalize and retry
             ;; once.  Guarded and non-recursive: canonicalize-type-specifier can signal on a
             ;; malformed or incomplete spec, and a type we cannot canonicalize is simply one
             ;; whose arity is unknown — same answer as before, now reached deliberately.
             (let ((canon (ignore-errors (canonicalize-type-specifier type))))
               (when (and canon (not (equal canon type)))
                 (%get-tensor-arity canon))))))
      (t nil))))

(defun %build-tensor-flat-index-form (target-sym index-forms)
  "Builds a Crisp expression computing the flat element index for a tensor access.
   flat = Σ_k( (~ (offset~ target) k) + index_k * (~ (strides~ target) k) )
   for k in 0..(N-1).  Returns a Crisp form ready for analyze-expression.
   All arithmetic is ulong: each index is wrapped in (to-ulong ...) to ensure
   consistent types when the caller passes bare integer literals (int by default)."
  (labels ((coerce-index (idx-form)
             ;; Wrap in to-ulong so literal 0/1/... (int) becomes ulong for arithmetic
             `(to-ulong ,idx-form))
           (dim-term (k)
             `(+ (~ (offset~ ,target-sym) ,k)
                 (* ,(coerce-index (nth k index-forms)) (~ (strides~ ,target-sym) ,k)))))
    (if (= (length index-forms) 1)
        (dim-term 0)
        (reduce (lambda (acc k) `(+ ,acc ,(dim-term k)))
                (loop for k from 1 below (length index-forms) collect k)
                :initial-value (dim-term 0)))))

     


(defun %get-tensor-align (type)
  "Extracts the :align keyword from a tensor type specifier.
   New 6-tuple (tensor elem N addr aln ct): align at position 4 = (fifth type).
   Handles list form, mangled symbol, and — BUG 039 — a `def-type` ALIAS.

   This matters as much as the arity: with the arity fixed but the align still unresolved the
   analyzer would take the :strided fallback for a :compact tensor, which reads strides~ that a
   compact type is not obliged to carry."
  (labels ((coerce-aln (raw)
             (cond
               ((eq raw :compact)         :compact)
               ((eq raw :compact-offset)  :compact-offset)
               ((eq raw :strided)         :strided)
               ((and (symbolp raw) (string-equal (symbol-name raw) "COMPACT"))         :compact)
               ((and (symbolp raw) (string-equal (symbol-name raw) "COMPACT-OFFSET"))  :compact-offset)
               ((and (symbolp raw) (string-equal (symbol-name raw) "STRIDED"))         :strided)
               (t nil))))
    (cond
      ((and (listp type) (symbolp (first type))
            (string-equal (symbol-name (first type)) "TENSOR"))
       (coerce-aln (fifth type)))
      ((symbolp type)
       (let ((unmangled (unmangle-template-struct-name type)))
         (if (and (consp unmangled) (symbolp (first unmangled))
                  (string-equal (symbol-name (first unmangled)) "TENSOR"))
             (coerce-aln (fifth unmangled))
             (let ((canon (ignore-errors (canonicalize-type-specifier type))))
               (when (and canon (not (equal canon type)))
                 (%get-tensor-align canon))))))
      (t nil))))


(defun %build-tensor-compact-flat-index-form (target-sym index-forms)
  "Builds the :compact flat-index form — Horner on extents only, NO offset reads.
   :compact guarantees all offsets are zero at the kernel boundary, so we skip them.
   N=1: flat = i_0
   N>=2: flat = Horner(i_0..i_{N-1}, ext_1..ext_{N-1})"
  (let ((n (length index-forms)))
    (if (= n 1)
        ;; Vector: just the index, cast to ulong
        `(to-ulong ,(first index-forms))
        ;; Matrix / tensor: Horner only, no offset
        (let ((acc `(to-ulong ,(first index-forms))))
          (loop for k from 1 below n
                do (setf acc `(+ (* ,acc (~ (extents~ ,target-sym) ,k))
                                 (to-ulong ,(nth k index-forms)))))
          acc))))




(defun %build-tensor-compact-offset-flat-index-form (target-sym index-forms)
  "Builds the :compact-offset flat-index form — Horner on extents plus offset sum.
   Strides are ignored (compact layout), but per-dimension offsets are read.
   N=1: flat = offset[0] + i_0
   N>=2: flat = Horner(i_0..i_{N-1}, ext_1..ext_{N-1}) + sum(offset[k])"
  (let ((n (length index-forms)))
    (if (= n 1)
        `(+ (~ (offset~ ,target-sym) 0)
            (to-ulong ,(first index-forms)))
        (let ((horner `(to-ulong ,(first index-forms)))
                 (offset-sum (reduce (lambda (a b) `(+ ,a ,b))
                                     (loop for k from 0 below n
                                           collect `(~ (offset~ ,target-sym) ,k)))))
          (loop for k from 1 below n
                do (setf horner `(+ (* ,horner (~ (extents~ ,target-sym) ,k))
                                    (to-ulong ,(nth k index-forms)))))
          `(+ ,horner ,offset-sum)))))

(defun analyze-aref-expression-base (expr env context location)
  "Analyzes (~ target [index...]) or (~ref~ ...) expressions.
   Tensor path dispatches on resolved :align:
     :compact        → %build-tensor-compact-flat-index-form  (no offset, no stride)
     :compact-offset → %build-tensor-compact-offset-flat-index-form (offset, no stride)
     :strided / NIL  → %build-tensor-flat-index-form (offset + stride, safe fallback)

   BUG 039: the cell / single-index fall-through now REJECTS multiple indices instead of
   silently discarding all but the first.
   Endeavour 206: (~ w i) on a microfloat block is the raw code at element i.

   Endeavour 217: analyze-aref-expression (below) records a swizzled tile's S on the node."
  ;; Endeavour 206: (~ w i) on a microfloat block.
  (let ((block-type (and (= (length expr) 3)
                         (%mf-block-of (second expr) env context (append location '(1))))))
    (when block-type
      (return-from analyze-aref-expression-base
        (analyze-expression (list (%mf-sym "to") (getf (microfloat-block-p block-type) :base)
                                  (list (%mf-sym "~a-code" block-type) (second expr)
                                        (list (%mf-sym "to-ulong") (third expr))))
                            env context location))))
  (let* ((op          (first expr))
         (target-sym  (if (symbolp (second expr)) (second expr) nil))
         ;; Endeavor 138: the flat-index builders splice the target into (extents~ TARGET k)
         ;; etc.  A SYMBOL is the common case, but a compound tensor expression — notably
         ;; (ring-get ring i) passed straight into mma-accumulate-via-tile / load-tile — must
         ;; work too.  Splicing the whole FORM re-evaluates it once per extents~/strides~ read;
         ;; that is safe because such a target is a pure view constructor (make-view: address
         ;; arithmetic, no side effects, no implicit-arg/descriptor registration).  The element
         ;; POINTER the aref returns comes from ARRAY-NODE (analyzed once, below), NOT from this
         ;; re-evaluated form, so both read and pointer/set! contexts stay correct.  Without
         ;; this, a non-symbol tensor target fell through to the single-index cell path, which
         ;; silently DROPPED every index past the first (a ring slot read with row-stride 1).
         (target-form (second expr))
         (array-node  (analyze-expression (second expr) env context (append location '(1))))
         (index-expr  (third expr))
         (index-node  (if index-expr
                          (analyze-expression index-expr env context (append location '(2)))
                          (make-semantic-literal :value-type 'int :value 0
                                                 :source-location location)))
         (array-type  (semantic-node-type array-node))
         (elem-type   (get-array-element-type array-type)))

    ;; Guard: no read from &out parameters
    (when (and target-sym (not (eq *analysis-access-mode* :write)))
      (let ((binding (find-variable-in-env target-sym env)))
        (when (and binding (eq (parameter-def-kind binding) :out))
          (error 'crisp-illegal-access-error
            :message (format nil "Cannot read from Output Parameter '~a'. Output parameters are write-only."
                             target-sym)
            :source-location location))))

    (if elem-type
        (progn
          ;; Guard: void element type
          (let ((is-void (or (eq elem-type 'void) (eq elem-type 'T)
                             (and (symbolp elem-type)
                                  (string-equal (symbol-name elem-type) "VOID"))
                             (and (symbolp elem-type)
                                  (string-equal (symbol-name elem-type) "T"))
                             (and (consp elem-type)
                                  (let ((head (first elem-type)))
                                    (or (eq head 'void) (eq head 'T)
                                        (and (symbolp head)
                                             (string-equal (symbol-name head) "VOID"))))))))
            (when is-void
              (error "Cannot dereference a Cell of type VOID. Specify an element type (e.g. (cell int)) or avoid using the dereference operator (~~).")))

          (let ((tensor-n (%get-tensor-arity array-type)))
            ;; Endeavor 138: fire the tensor path whenever the target is a tensor, whether it
            ;; is a symbol OR a compound expression (e.g. (ring-get ring i)).  The builders take
            ;; TARGET-FORM — a symbol splices as before; a compound form re-evaluates once per
            ;; extents~/strides~ read (safe: pure view constructor).
            (if tensor-n

                ;; ── Tensor path ──────────────────────────────────────────────
                (let* ((index-forms (cddr expr)))
                  (unless (= (length index-forms) tensor-n)
                    (error "Tensor ~a requires ~a index~:p (arity ~a), got ~a."
                           target-form tensor-n tensor-n (length index-forms)))
                  (let* ((align      (%get-tensor-align array-type))
                         (flat-form  (cond
                                       ((eq align :compact)
                                        (log:debug "AREF compact path (no offset): ~a (N=~a)" target-form tensor-n)
                                        (%build-tensor-compact-flat-index-form target-form index-forms))
                                       ((eq align :compact-offset)
                                        (log:debug "AREF compact-offset path: ~a (N=~a)" target-form tensor-n)
                                        (%build-tensor-compact-offset-flat-index-form target-form index-forms))
                                       (t
                                        (log:debug "AREF strided path: ~a (align=~s)" target-form align)
                                        (%build-tensor-flat-index-form target-form index-forms))))
                         (flat-node  (analyze-expression flat-form env context location)))
                    (make-semantic-aref :type elem-type
                                        :array-node array-node
                                        :index-node flat-node
                                        :source-location location)))

                ;; ── Cell / array path: single index ─────────────────────────
                ;; BUG 039: reaching here with more than one index means the target's ARITY
                ;; could not be determined — the type is not a recognisable tensor.  Previously
                ;; the extra indices were dropped without a word and the kernel computed a
                ;; confident wrong answer on hardware.  A cell or 1-D array genuinely takes at
                ;; most one index, so this is always a real error; naming the type is what makes
                ;; it actionable, since the usual cause is a type the arity query cannot see
                ;; through rather than a mis-written subscript.
                (let ((index-forms (cddr expr)))
                  (when (> (length index-forms) 1)
                    (error "~a index~:p supplied to ~a, but its type ~s is not a tensor of known arity — a cell or 1-D array takes at most one index.  If this IS a multi-dimensional tensor, its arity could not be resolved from the declared type; check the type declaration (a `def-type` alias must resolve to a (tensor|matrix|vector ...) form)."
                           (length index-forms) target-form array-type))
                  (make-semantic-aref :type elem-type
                                      :array-node array-node
                                      :index-node index-node
                                      :source-location location)))))

        ;; Fallback: not a known array/cell/tensor type → try as overloadable call
        (let ((op-name (symbol-name op)))
          (if (or (string= op-name "~") (string= op-name "~REF~"))
              (analyze-function-call op expr env context location)
              (error "Invalid type for aref: ~a" (semantic-node-type array-node)))))))

(defun analyze-aref-expression (expr env context location)
  "Endeavour 217 wrapper: an element access of a swizzled tile records S on its array node, for
   %aref-tensor-ir."
  (let ((node (analyze-aref-expression-base expr env context location))
        (s (and *217-swizzled-names* (%217-form-shift (second expr)))))
    (when s
      (if (semantic-aref-p node)
          (progn (setf (gethash (semantic-aref-array-node node) *217-node-shift*) s)
                 (log:debug "217 aref of ~a: S = ~a" (second expr) s))
          (error 'crisp-compiler-error
                 :message (format nil "Endeavour 217 internal: an access of the swizzled tile ~a did not analyze to an aref (~a)."
                                  (second expr) (type-of node))
                 :source-location location)))
    node))



(defun %analyze-set!-simple-variable (target-form value-node env location)
  "Helper to analyze simple variable assignment (set! target-form value-node).
   Endeavor 120 (gap #5): taints the variable :divergent when mutated inside a
   divergent block, or when assigned a divergent value.
   Endeavour 194: two levels.  Set inside a scope only some WARPS reach, or to a warp-uniform value, a
   :uniform variable becomes :warp-uniform -- the other warps never saw the store.  The variable is also
   recorded for the enclosing loop, whose early exits lower it once more (%194-judge-loop)."
  (let ((var-info (find-variable-in-env target-form env)))
    (unless var-info
      (error 'crisp-unknown-variable :name target-form :source-location location))
    (let ((var-type (parameter-def-type var-info))
          (val-type (semantic-node-type value-node)))
      (unless (types-compatible-p val-type var-type)
        (error 'crisp-type-error :expected var-type :inferred val-type
               :source-location location)))
    ;; Endeavor 120: uniformity taint on mutation.
    (let ((val-uni (calculate-uniformity-state value-node env))
          (scope (%194-current-level)))
      (cl:cond
       ((eq scope :divergent)
        (log:debug "Endeavor 120: set! ~a inside divergent scope -> :divergent" target-form)
        (setf (parameter-def-uniformity var-info) :divergent))
       ((eq val-uni :divergent)
        (log:debug "Endeavor 120: set! ~a := divergent value -> :divergent" target-form)
        (setf (parameter-def-uniformity var-info) :divergent))
       ((and (or (eq scope :warp-uniform) (eq val-uni :warp-uniform))
             (eq (parameter-def-uniformity var-info) :uniform))
        (log:debug "194: set! ~a in a warp-level scope / to a warp-uniform value -> :warp-uniform" target-form)
        (setf (parameter-def-uniformity var-info) :warp-uniform))))
    (when *194-loop*
      (push var-info (%194-loop-record-sets *194-loop*)))
    (when (member target-form *194-lane-index-names*)
      (setf *194-lane-index-names* (remove target-form *194-lane-index-names*)))
    (make-semantic-set!
     :target-node (make-semantic-var-read
                   :name target-form
                   :type (parameter-def-type var-info)
                   :source-location location)
     :value-node value-node
     :source-location location)))

(defun %analyze-set!-struct-accessor (op arg-nodes value-node env context location target-form)
  "Helper to handle struct accessor logic for set!"
  (let* ((op-name (symbol-name op))
         (is-accessor
          (or (alexandria:ends-with #\~ op-name)
              (and (alexandria:starts-with #\~ op-name)
                   (alexandria:ends-with #\~ op-name)))))
    (unless is-accessor
      (error "Invalid set! target: ~a. No matching setter function found and not a struct accessor."
             target-form))
    (unless (= (length arg-nodes) 1)
      (error "Struct accessor ~a expects exactly 1 argument (the struct), got ~a."
             op (length arg-nodes)))
    (let* ((clean-name  (string-trim "~" op-name))
           (member-sym  (intern clean-name (symbol-package op)))
           (struct-node (first arg-nodes))
           (struct-type (semantic-node-type struct-node)))
      (unless (or (semantic-var-read-p struct-node)
                  (semantic-aref-p struct-node))
        (error "Cannot set member of non-variable/non-reference struct form: ~a"
               (second target-form)))
      (%check-struct-boundary-mutation struct-node env context location)
      (let ((update-node
             (make-semantic-struct-member-update
              :type struct-type
              :struct-node struct-node
              :member-index (get-struct-member-index struct-type member-sym)
              :value-node value-node
              :source-location location)))
        (make-semantic-set!
         :target-node struct-node
         :value-node update-node
         :source-location location)))))

(defun %check-element-store-type (target-node value-node location)
  "Endeavour 186 (BUG 059): a set! into a storage ELEMENT must store the element's own type, the rule
   a plain variable's set! already enforces (types-compatible-p: same type, a derived type of it, an
   enum's keyword, ...).  Before 186 an element store was not checked at all and codegen wrote the
   value at ITS width -- a float into a half element wrote 4 bytes into a 2-byte slot, a double into a
   float overran the next element, an int and a float swapped bit patterns -- all silently.  Crisp asks
   for an explicit conversion wherever data can be lost or reinterpreted, so this refuses and names it.

   The value is taken in single-value context (get-single-value-type): (floor x) is (int float) and
   stores its primary int.  A BRANDED value is compared by its base type.  A value whose type does not
   resolve (a brand whose base is still a template parameter, or a brand renamed by --differentiate)
   has no concrete type to compare and is let through.  Stores in an AD-generated _GRAD function are
   not checked (see the scope note in the body)."
  (let* ((elem-type (semantic-node-type target-node))
         (raw-type  (get-single-value-type value-node))
         ;; a dependent brand's INSTANCE type (VALUE-T-10043 for (value-t fc)) names its brand here
         (brand-def (ignore-errors (is-brand-type-p (or (gethash raw-type *brand-instance-types*)
                                                        raw-type))))
         (val-type  (if brand-def (brand-definition-base-type brand-def) raw-type)))
    ;; Scope: code the USER wrote.  A --differentiate backward companion (<name>_GRAD, generated by
    ;; the AD) writes adjoints into grad cells by the AD's own signature conventions -- float into a
    ;; half or int grad, NAME_ADJ into NAME (docs/ideal_001.md, the A|D chapter).  Whether those
    ;; writes match what the host allocates is an open AD question, not this check's to decide, so
    ;; generated code is left exactly as it compiled before 186.  The same user source is checked in
    ;; every non-differentiate compile.
    (when (and *analyzing-function* (symbolp *analyzing-function*)
               (%fn-name-is-grad-p *analyzing-function*))
      (log:debug "186: element store in AD-generated ~a not checked (~s into ~s)"
                 *analyzing-function* raw-type elem-type)
      (return-from %check-element-store-type nil))
    ;; A type that does not resolve -- a brand's template-parameter base, or the uninterned brand
    ;; the --differentiate pass renames (#:VALUE-T-10014) -- has nothing concrete to compare.
    (unless (ignore-errors (valid-type-p val-type))
      (log:debug "186: element store of ~s (as ~s, not a resolvable type) not checked" raw-type val-type)
      (return-from %check-element-store-type nil))
    (unless (types-compatible-p val-type elem-type)
      (let ((elem-name (if (and (consp elem-type) (null (rest elem-type))) (first elem-type) elem-type))
            (val-name  (if (and (consp val-type) (null (rest val-type))) (first val-type) val-type)))
        (log:debug "186: element store refused: ~s into a ~s element" val-type elem-type)
        (error 'crisp-type-error
               :message (format nil "set!: storing a ~(~a~) into an element of type ~(~a~) -- an element holds exactly its own type, so convert it explicitly, e.g. (to-~(~a~) x)."
                                val-name elem-name elem-name)
               :source-location location)))))

(defun %analyze-set!-call-accessor (target-form value-node env context location)
  "Helper to analyze set! when target is a function call or struct accessor.
   Endeavour 224 (BUG 193): sub-case 2b' -- a soa-vector member write (m~ sv i) for any member
   name, not only those that happen to be vector-component accessors (x~ y~ z~ w~ ...)."
  (let* ((op           (first target-form))
         (op-args      (rest target-form))
         (arg-nodes    (loop for arg in op-args
                             for i from 1
                             collect (analyze-expression arg env context
                                                         (append location (list 1 i)))))
         (all-arg-nodes  (append arg-nodes (list value-node)))
         (all-arg-types  (mapcar #'semantic-node-type all-arg-nodes))
         (full-setter-name (intern (format nil "~a_SET!" op) (symbol-package op)))
         (signatures   (append (gethash op *function-table*)
                               (gethash full-setter-name *function-table*)))
         (match        (find-if (lambda (sig)
                                  (types-list-compatible-p
                                   all-arg-types
                                   (mapcar #'parameter-def-type
                                           (function-signature-parameters sig))))
                                signatures)))

    ;; Try template instantiation if no direct match.
    (unless match
      (let ((template-op (if (gethash full-setter-name *template-registry*)
                             full-setter-name op)))
        (when (and (gethash template-op *template-registry*)
                   (not (and (eq template-op op)
                             (gethash op *expression-analyzers*))))
          (ensure-template-instantiation
           template-op all-arg-types
           (lambda (f l) (declare (ignore l)) (eval f)))
          (setf signatures (append (gethash op *function-table*)
                                   (gethash full-setter-name *function-table*)))
          (setf match (find-if
                       (lambda (sig)
                         (types-list-compatible-p
                          all-arg-types
                          (mapcar #'parameter-def-type
                                  (function-signature-parameters sig))))
                       signatures)))))

    (let ((soa-target-node nil))
    (cond
      ;; Sub-case 2a: Found an overloaded setter function -> call it.
      (match
       (make-semantic-call
        :name (function-signature-name match)
        :type (function-signature-return-types match)
        :args all-arg-nodes
        :signature match
        :source-location location))

      ;; Sub-case 2b: Expression analyzer — only if result is an assignable lvalue.
      ((gethash op *expression-analyzers*)
       (let ((target-node
              (let ((*analysis-access-mode* :write))
                (analyze-expression target-form env context (append location '(1))))))
         (if (or (semantic-extract-value-p target-node)
                 (semantic-aref-p target-node))
             (progn
               ;; Array boundary immutability check
               (when (semantic-aref-p target-node)
                 (%check-aref-boundary-mutation target-node location)
                 (%check-element-store-type target-node value-node location))
               (make-semantic-set!
                :target-node target-node
                :value-node value-node
                :source-location location))
             ;; Not an assignable lvalue — fall through to Sub-case 2c (struct accessor).
             (%analyze-set!-struct-accessor op arg-nodes value-node env context location target-form))))

      ;; Sub-case 2b': Endeavour 224 (BUG 193): (set! (m~ sv i) v) where SV is a soa-vector and
      ;; M a member of its element struct -- the target goes through the soa member path in
      ;; :write mode (the path reads take), giving an assignable aref of the member's field view.
      ((setf soa-target-node
             (%224-soa-member-set-target op arg-nodes target-form env context location))
       (log:debug "224: set! of soa-vector member ~a -> ~a" op (type-of soa-target-node))
       (unless (or (semantic-extract-value-p soa-target-node)
                   (semantic-aref-p soa-target-node))
         (error 'crisp-compiler-error
                :message (format nil "set!: (~(~a~) sv i) on a soa-vector is not assignable here" op)
                :source-location location))
       (when (semantic-aref-p soa-target-node)
         (%check-aref-boundary-mutation soa-target-node location)
         (%check-element-store-type soa-target-node value-node location))
       (make-semantic-set!
        :target-node soa-target-node
        :value-node value-node
        :source-location location))

      ;; Sub-case 2c: Struct member update (legacy accessor logic).
      (t
       (%analyze-set!-struct-accessor op arg-nodes value-node env context location target-form))))))

(defun analyze-set!-expression (expr env context location)
  "Analyzes a (set! target value) expression.
   Enforces struct and array immutability at kernel boundary."
  (let* ((target-form (second expr))
         (value-form  (third expr))
         (value-node  (analyze-expression value-form env context (append location '(2)))))

    (cond
      ;; Case 1: Simple variable assignment  (set! x v)
      ((symbolp target-form)
       (%analyze-set!-simple-variable target-form value-node env location))

      ;; Case 2: Function call / struct accessor
      ((and (listp target-form) (>= (length target-form) 1) (symbolp (first target-form)))
       (%analyze-set!-call-accessor target-form value-node env context location))

      (t (error "Invalid set! target structure: ~a" target-form)))))



(defun analyze-incomplete-type-accessor (op expr env context location)
  "Attempts to resolve a call like (color~ obj) where obj is (shirt :color :blue).
   Returns a semantic-node (literal) if resolved, or NIL if not applicable.

   Fix: float values now return value-type 'float instead of 'quote.
   Endeavour 222: (m~ sv [i]) on a soa-vector is a member access (%222-soa-member-access).
   Endeavour 225 (BUG 206): first, a template struct's constructor before any instance of it
   (%225-uninstantiated-template-constructor-p) is analyzed as a template function call."
  ;; Endeavour 225 (BUG 206): (make-complex ...) in a kernel where nothing has instantiated
  ;; (complex T) yet.  make-complex expands to MAKE-COMPLEX%DISPATCH, whose overloads exist only
  ;; once an instance does, so analyze-expression's call cases fell through to "Unsupported form".
  ;; Send it to analyze-function-call, whose type checker instantiates the template from the
  ;; argument types (ensure-template-instantiation maps the %DISPATCH name back to the template).
  (when (%225-uninstantiated-template-constructor-p op)
    (log:debug "225: ~a before any instance of its template -- analyzing as a template call" op)
    (return-from analyze-incomplete-type-accessor
      (analyze-function-call op expr env context location)))
  (let ((op-name (symbol-name op)))
    (when (and (> (length op-name) 1) (alexandria:ends-with #\~ op-name))
          (let* ((member-name (intern (string-trim "~" op-name) (symbol-package op)))
                 (obj-expr (second expr)))
            (when obj-expr
                  (let* ((obj-node (analyze-expression obj-expr env context (append location '(1))))
                         (obj-type (semantic-node-type obj-node)))
                    ;; Endeavour 222: a member of a soa-vector's element struct.
                    (let ((soa (%222-soa-member-access op member-name expr obj-type env context location)))
                      (when soa (return-from analyze-incomplete-type-accessor soa)))
                    (when (and (consp obj-type) (valid-type-p obj-type))
                          (let* ((canon (canonicalize-type-specifier obj-type))
                                 (base (first canon))
                                 (params (rest canon)))
                            (log:info "  ObjType: ~s Canon: ~s Params: ~s" obj-type canon params)
                            (when (or (gethash base *crisp-structs*) (gethash base *crisp-types*))
                                  (let ((kw (intern (symbol-name member-name) "KEYWORD")))
                                    (let ((val (getf params kw)))
                                      (when val
                                            (cond
                                             ((keywordp val) (make-semantic-literal :value-type 'keyword :value val :source-location location))
                                             ((symbolp val)  (make-semantic-literal :value-type 'symbol  :value val :source-location location))
                                             ((integerp val) (make-semantic-literal :value-type 'int     :value val :source-location location))
                                             ((floatp val)   (make-semantic-literal :value-type 'float   :value val :source-location location))
                                             (t (make-semantic-literal :value-type 'quote :value val :source-location location)))))))))))))))
                                             

(defun analyze-scratch-expression (expr env context location)
  "Analyzes a (make-scratch-cell ...) expression.
 This marks the current function as an originator in BOTH analysis modes."
  (declare (ignore env)) ; We don't use env yet.
  (unless (and (>= (length expr) 2) (symbolp (cadr expr)))
    (error "Malformed make-scratch-cell form: ~a. Expected (make-scratch-cell <type> [:address-space <space>])" expr))

  ;; --- Originator Detection (both single-pass and two-pass) ---
  ;; Store the actual cell type and name in *implicit-arg-map*
  (log:debug "Originator: Found make-scratch-cell in ~s" (compiler-context-current-compiling-function context))
  (let* ((inner-type (cadr expr))
         (address-space (if (and (>= (length expr) 4) (eq (caddr expr) :address-space))
                            (cadddr expr)
                            :local))
         (raw-spec (list 'cell inner-type :address-space address-space))
         (canonical-spec (expand-storage-handle-type-specifier raw-spec)))
    ;; Store: (name . type) - use current binding name if available
    (let ((implicit-name (or (compiler-context-current-binding-name context) '__storage))
          (existing (gethash (compiler-context-current-compiling-function context) *implicit-arg-map*)))
      (if existing
          (log:warn "Structs: Implicit implicit-args already exist for ~a: ~a. Keeping existing."
                    (compiler-context-current-compiling-function context) existing)
          (progn
           (log:warn "Structs: Detected make-scratch-cell in ~a (Implicit Name: ~a)"
                     (compiler-context-current-compiling-function context) implicit-name)
           (setf (gethash (compiler-context-current-compiling-function context) *implicit-arg-map*)
             (list (cons implicit-name canonical-spec)))))))

  (let ((inner-type (cadr expr))
        (address-space (if (and (>= (length expr) 4) (eq (caddr expr) :address-space))
                           (cadddr expr)
                           :local)))
    ;; Ensure the inner type is valid
    (unless (gethash inner-type *crisp-types*)
      (error 'crisp-unknown-type-error :type-name inner-type :source-location location))

    ;; Construct raw spec with :local default, then canonicalize.
    (let* ((raw-spec (list 'cell inner-type :address-space address-space))
           (canonical-spec (expand-storage-handle-type-specifier raw-spec)))

      ;; Ensure instantiation
      (unless (valid-parameterized-type-p canonical-spec)
        (error "Failed to instantiate template for ~a (raw: ~a)" canonical-spec raw-spec))

      (make-semantic-literal :value-type canonical-spec
                             :value nil ; No real value yet
                             :source-location location))))

(defun analyze-global-scratch-expression (expr env context location)
  "Analyzes a (%make-global-scratch-cell <type>) expression.
 This marks the current function as an originator in BOTH analysis modes."
  (declare (ignore env)) ; We don't use env yet.
  (unless (and (= (length expr) 2) (symbolp (cadr expr)))
    (error "Malformed %make-global-scratch-cell form: ~a. Expected (%make-global-scratch-cell <type>)" expr))

  ;; --- Originator Detection (both single-pass and two-pass) ---
  ;; Store the actual cell type and name in *implicit-arg-map*
  (log:debug "Originator: Found %make-global-scratch-cell in ~s" (compiler-context-current-compiling-function context))
  (let* ((inner-type (cadr expr))
         (raw-spec (list 'cell inner-type :address-space :global))
         (canonical-spec (expand-storage-handle-type-specifier raw-spec)))
    ;; Store: (name . type) - use current binding name if available
    (let ((implicit-name (or (compiler-context-current-binding-name context) '__storage_global))
          (existing (gethash (compiler-context-current-compiling-function context) *implicit-arg-map*)))
      (if existing
          (log:warn "Structs: Implicit implicit-args already exist for ~a: ~a. Keeping existing."
                    (compiler-context-current-compiling-function context) existing)
          (progn
           (log:warn "Structs: Detected %make-global-scratch-cell in ~a (Implicit Name: ~a)"
                     (compiler-context-current-compiling-function context) implicit-name)
           (setf (gethash (compiler-context-current-compiling-function context) *implicit-arg-map*)
             (list (cons implicit-name canonical-spec)))))))

  (let ((inner-type (cadr expr)))
    ;; Ensure the inner type is valid
    (unless (gethash inner-type *crisp-types*)
      (error 'crisp-unknown-type-error :type-name inner-type :source-location location))

    ;; Construct raw spec with :global default, then canonicalize.
    (let* ((raw-spec (list 'cell inner-type :address-space :global))
           (canonical-spec (expand-storage-handle-type-specifier raw-spec)))

      ;; Ensure instantiation
      (unless (valid-parameterized-type-p canonical-spec)
        (error "Failed to instantiate template for ~a (raw: ~a)" canonical-spec raw-spec))

      (make-semantic-literal :value-type canonical-spec
                             :value nil ; No real value yet
                             :source-location location))))

(defun analyze-%make-ct-array (expr env context location)
  "Analyzes (%make-ct-array elem-type val0 val1 ... valN-1).
   elem-type is taken as a literal type symbol (not evaluated).
   Returns a semantic-ct-array node of type (array elem-type N).
   Used internally by marshall-tensor to assemble offset/strides/extents fields."
  (let* ((elem-type (second expr))
         (val-exprs (cddr expr))
         (n (length val-exprs)))
    (unless (> n 0)
      (error "%make-ct-array requires at least one value argument"))
    (let* ((val-nodes (loop for v in val-exprs
                            for i from 0
                            collect (analyze-expression v env context (append location (list i)))))
           (array-type (list 'array elem-type n)))
      (dolist (vn val-nodes)
        (let ((vt (semantic-node-type vn)))
          (unless (types-equivalent-p vt elem-type)
            (error "%make-ct-array: expected element type ~a but got ~a" elem-type vt))))
      (make-semantic-ct-array
       :type array-type
       :val-nodes val-nodes
       :source-location location))))


(defun %fold-scratch-size-expr (x)
  "Endeavour 212: X, a make-scratch-* size expression, with every foldable part folded to an integer --
   integer literals, (+ - * / ...) of foldable parts, and (warp-size), which is %173-warp-size for the target
   being compiled (32 on PTX, the profile's :simd-width on SPIR-V).  A per-dimension list (8 (warp-size)) is
   folded element by element.  Anything else -- a keyword such as :match-workgroup-size, a runtime name, a
   division by zero -- is returned as it was, so the hoisters see exactly what they saw before.
   Why: the size reaches the metacrisp verbatim and the hoisters can only size a buffer from a number; per-warp
   shared state needs (warps per workgroup) x K words, which differs between NVIDIA and BMG."
  (cl:cond
    ((integerp x) x)
    ((and (consp x) (symbolp (car x)))
     (let ((nm (symbol-name (car x))))
       (cl:cond
         ((and (string= nm "WARP-SIZE") (null (cdr x)))
          (let ((w (%173-warp-size)))
            (log:debug "212: scratch size (warp-size) -> ~a (backend ~a)" w *target-backend*)
            w))
         ((member nm '("+" "-" "*" "/") :test #'string=)
          (let ((args (mapcar #'%fold-scratch-size-expr (cdr x))))
            (cl:cond
              ((not (and args (every #'integerp args))) x)
              ((string= nm "+") (reduce #'+ args))
              ((string= nm "*") (reduce #'* args))
              ((string= nm "-") (if (cdr args) (reduce #'- args) (- (car args))))
              ((some #'zerop (cdr args)) x)
              (t (let ((q (car args)))
                   (dolist (d (cdr args) q)
                     (setf q (cl:truncate q d))))))))
         (t x))))
    ((consp x) (mapcar #'%fold-scratch-size-expr x))
    (t x)))

(defun %extract-scratch-size-expr (op args)
  "Extracts the user-supplied size expression from make-scratch-* args.
   Endeavour 212: folded to an integer where it can be (%fold-scratch-size-expr), so (warp-size) may size a
   per-warp buffer.  Every caller -- the Pass 1 scan, the analyzer and the AD rebuild of a scratch form --
   records or re-emits this value."
  (let ((raw (case op
               ((make-scratch-vector make-scratch-matrix)
                ;; (make-scratch-vector elem-or-alias size-expr &key ...)
                (second args))
               (make-scratch-tensor
                (let* ((arg1 (first args))
                       (arg2 (second args))
                       ;; Form 1 if arg2 is an integer and arg1 is not a tensor alias
                       (is-tensor-alias (and (symbolp arg1)
                                             (let ((resolved (resolve-type-alias arg1)))
                                               (and (consp resolved)
                                                    (member (symbol-name (first resolved))
                                                            '("TENSOR" "VECTOR" "MATRIX")
                                                            :test #'string-equal)))))
                       (form-1-p (and (integerp arg2) (not is-tensor-alias))))
                  (if form-1-p
                      (third args)     ; (make-scratch-tensor elem N size-expr ...)
                      (second args)))) ; (make-scratch-tensor alias size-expr ...)
               (t nil))))
    (%fold-scratch-size-expr raw)))



(defun %175-scratch-address-space (args)
  "The :address-space requested in a make-scratch-* arg list, defaulting to :local.
   Refuses anything but :local or :global -- a scratch buffer in :constant or a private space is
   not a thing the hoisters can allocate, and silently downgrading is what BUG 083 was."
  ;; Located by SEARCHING FOR THE KEY, not by parsing a plist tail.  Two traps rule the
  ;; alternatives out: the keyword tail starts at a different position per form ((elem size
  ;; &rest keys) for vector/matrix, (elem N size &rest keys) for the rank-N tensor), and a
  ;; SYMBOLIC SIZE is itself a keyword -- so scanning for the first keyword picks up
  ;; :match-num-warps-per-workgroup and reports "malformed property list".
  (let* ((pos (position :address-space args))
         (as  (if pos (nth (1+ pos) args) :local)))
    (unless (member as '(:local :global))
      (error 'crisp-compiler-error
             :message (format nil "make-scratch-*: :address-space must be :local or :global, got ~s. A scratch buffer is either workgroup-local (SLM) or grid-global (device memory); there is nothing else the hoisting code can allocate."
                              as)
             :source-location nil))
    as))

(defun %scratch-tensor-canonical-spec-base (op args)
  "Resolves type arguments of a make-scratch-{vector,matrix,tensor} form
   to a canonical (tensor elem N addr align ct) spec."
  (unless args
    (return-from %scratch-tensor-canonical-spec-base nil))
  (let* ((op-name (symbol-name op))
         (implicit-n (cond ((string-equal op-name "MAKE-SCRATCH-VECTOR") 1)
                           ((string-equal op-name "MAKE-SCRATCH-MATRIX") 2)
                           (t nil)))
         (arg1 (first args)))

    (cond
      (implicit-n
       (let* ((is-tensor-alias
               (and (symbolp arg1)
                    (let ((resolved (resolve-type-alias arg1)))
                      (and (consp resolved)
                           (member (symbol-name (first resolved))
                                   '("TENSOR" "VECTOR" "MATRIX")
                                   :test #'string-equal)))))
              (raw-spec
               (if is-tensor-alias
                   (resolve-type-alias arg1)
                   (list 'tensor arg1 implicit-n))))
         (expand-storage-handle-type-specifier
          (if (and (consp raw-spec)
                   (string-equal (symbol-name (first raw-spec)) "TENSOR")
                   (= (length raw-spec) 3))
              (append raw-spec '(:address-space :local :align :compact))
              raw-spec))))

      (t
       (let* ((arg2 (second args))
              (is-tensor-alias
               (and (symbolp arg1)
                    (let ((resolved (resolve-type-alias arg1)))
                      (and (consp resolved)
                           (member (symbol-name (first resolved))
                                   '("TENSOR" "VECTOR" "MATRIX")
                                   :test #'string-equal)))))
              (form-1-p (and (integerp arg2) (not is-tensor-alias)))
              (raw-spec
               (if form-1-p
                   (list 'tensor arg1 arg2)
                   (if is-tensor-alias
                       (resolve-type-alias arg1)
                       (list 'tensor arg1)))))
         (expand-storage-handle-type-specifier
          (if (and (consp raw-spec)
                   (string-equal (symbol-name (first raw-spec)) "TENSOR")
                   (= (length raw-spec) 3))
              (append raw-spec '(:address-space :local :align :compact))
              raw-spec)))))))

;;; Endeavour 175 — honour :address-space instead of hardcoding :local (BUG 083).

(defun %scratch-tensor-canonical-spec (op args)
  "honours :address-space instead of hardcoding :local.

   Implemented as a post-pass over the original's result rather than a reimplementation -- the
   original resolves aliases, implicit ranks and storage-handle expansion, none of which this
   changes.  It rewrites the address-space slot of the canonical
   (tensor elem N addr align ct) tuple only when :global was asked for.
   Endeavour 240: the element type may be a type-function call, (make-scratch-vector (unsigned-of int)
   ...); it is resolved first, so the scratch's type names the real element."
  (when (and args (%240-call-form-p (first args)))
    (setf args (cons (resolve-type-accessor (first args)) (rest args))))
  (let ((spec (%scratch-tensor-canonical-spec-base op args))
        (as   (%175-scratch-address-space args)))
    (if (and (eq as :global)
             (consp spec)
             (symbolp (first spec))
             (string-equal (symbol-name (first spec)) "TENSOR")
             (>= (length spec) 4))
        ;; Canonical shape is (tensor elem N addr align ct); slot 3 is the address space.
        (let ((copy (copy-list spec)))
          (setf (nth 3 copy) :global)
          (log:debug "175: scratch ~a promoted to :global -> ~s" op copy)
          copy)
        spec)))

(defun %register-scratch-tensor-implicit (op args)
  "Shared logic for scan-operator methods on make-scratch-{vector,matrix,tensor}.
   Marks the current function as an originator and records the canonical-list type
   in *implicit-arg-map* and the size-expr in *implicit-scratch-size-expr-map*."
  (setf *scan-is-originator* t)
  (when args
    (let ((canonical-spec (%scratch-tensor-canonical-spec op args)))
      (when canonical-spec
        (let* ((binding-name (or (compiler-context-current-binding-name *compiler-context*)
                                 '__storage))
               (fn-name (compiler-context-scanning-function-name *compiler-context*))
               (counter (incf *scratch-cell-counter*))
               (unique-name-str (format nil "~a_FROM_~a_~d" binding-name fn-name counter))
               (unique-name (intern unique-name-str (symbol-package binding-name)))
               (size-expr (%extract-scratch-size-expr op args)))

          (log:info "Pass 1: ~a ~a -> implicit: ~a (type: ~a, size-expr: ~a)"
                    op binding-name unique-name canonical-spec size-expr)

          (push (cons unique-name canonical-spec) (gethash fn-name *implicit-arg-map*))
          (when size-expr
            (setf (gethash unique-name *implicit-scratch-size-expr-map*) size-expr))
          ;; Endeavor 137: record the tile's box shape keyed by (fn . binding) so a later :block
          ;; load-tile of this tile (possibly in a sub-function it's passed to) can capture the
          ;; CUtensorMap box-dims for its descriptor.  canonical-spec = (tensor ELEM N ...).
          (when (and size-expr (consp canonical-spec))
            (let ((dims (if (listp size-expr) size-expr (list size-expr))))
              (setf (gethash (cons fn-name binding-name) *scratch-tile-dims*)
                    (list :element-type (second canonical-spec)
                          :box-dims dims
                          :rank (length dims))))))))))

(defun analyze-scratch-tensor-expression (expr env context location)
  "Analyzes a (make-scratch-{vector,matrix,tensor} ...) expression.
   Stores canonical-list type in *implicit-arg-map* and size-expr in
   *implicit-scratch-size-expr-map*.
   Endeavour 225 (BUG 206): a template-struct element type is instantiated first.
   Endeavour 225: a rank-1 tile with a literal length is recorded for fft! (%225-record-scratch-tile)."
  (declare (ignore env))
  (let* ((op (first expr))
         (args (rest expr)))

    (unless args
      (error "Malformed ~a form: expected at least a type argument." op))

    (let ((canonical-spec (%scratch-tensor-canonical-spec op args)))
      (unless canonical-spec
        (error "Could not resolve type spec for ~a form: ~a" op expr))
      ;; Endeavour 225 (BUG 206): a tile of a template struct, (complex float), may be the first use
      ;; of that instance in the kernel; instantiate it now, as a parameter's type would be, or a
      ;; member access on the tile (real~ tile i) is not recognized.
      (%225-ensure-template-struct-instantiated (and (consp canonical-spec) (second canonical-spec)))

      ;; Register in *implicit-arg-map* if not already there (single-pass or two-pass pass 2).
      (let* ((fn-name (compiler-context-current-compiling-function context))
             (implicit-name (or (compiler-context-current-binding-name context) '__storage))
             (existing (gethash fn-name *implicit-arg-map*))
             (size-expr (%extract-scratch-size-expr op args)))
        (if existing
            (log:warn "Structs: implicit-arg-map already has entries for ~a: ~a (adding ~a)"
                      fn-name existing implicit-name)
            (progn
              (log:warn "Structs: Detected ~a in ~a (implicit name: ~a, type: ~a, size-expr: ~a)"
                        op fn-name implicit-name canonical-spec size-expr)
              (setf (gethash fn-name *implicit-arg-map*)
                    (list (cons implicit-name canonical-spec)))
              (when size-expr
                (setf (gethash implicit-name *implicit-scratch-size-expr-map*) size-expr))))
        ;; Endeavour 225: remember a rank-1 tile's literal length for fft!.
        (when (and (string-equal (symbol-name op) "MAKE-SCRATCH-VECTOR") (integerp size-expr)
                   (consp canonical-spec))
          (%225-record-scratch-tile context size-expr (second canonical-spec) :aos
                                    (or (find-if #'keywordp (cddr canonical-spec)) :local))))

      (unless (valid-parameterized-type-p canonical-spec)
        (error "Failed to instantiate template for ~a (from ~a)" canonical-spec expr))

      (log:debug "analyze-scratch-tensor-expression: ~a -> ~a" op canonical-spec)

      (make-semantic-literal :value-type canonical-spec
                             :value nil
                             :source-location location))))



;;; ============================================================
;;; 078-storage-handle-reinterpretation
;;; make-cell / make-vector / make-matrix / make-tensor
;;; ============================================================

;;; ── helpers ─────────────────────────────────────────────────


(defun %mv-source-head (canon)
  "Return the head keyword (:cell or :tensor) from a canonical type, or NIL."
  (when (consp canon)
    (let ((h (symbol-name (first canon))))
      (cond ((string-equal h "CELL")   :cell)
            ((string-equal h "TENSOR") :tensor)
            (t nil)))))

(defun %mv-source-elem (canon)
  "Return the element-type symbol from a canonical storage handle type."
  (second canon))

(defun %mv-source-addr (canon)
  "Return the address-space keyword from a canonical storage handle type."
  (cond ((eq (%mv-source-head canon) :cell)   (third canon))
        ((eq (%mv-source-head canon) :tensor)  (fourth canon))
        (t :global)))



(defun %mv-source-align (canon)
  "Return the :align keyword from a canonical storage handle type (tensors only).
   New 6-tuple (tensor elem N addr aln ct): align at position 4 = (fifth canon)."
  (when (eq (%mv-source-head canon) :tensor)
    (fifth canon)))

(defun %mv-is-struct-elem (elem-type)
  "Returns T if ELEM-TYPE is a registered def-struct type."
  (let ((ct (gethash elem-type *crisp-types*)))
    (and ct (eq (crisp-type-category ct) :struct))))

(defun %mv-parse-kwargs (kwarg-list)
  "Parse a flat keyword-arg list like (:offset 2 :length 5 :major :row).
   Returns a plist."
  (let ((result '()))
    (loop for (k v) on kwarg-list by #'cddr
             when (keywordp k) do (setf (getf result k) v))
    result))

(defun %mv-eval-integer (form)
  "Evaluate a compile-time integer form (bare integer or quoted integer).
   Returns an integer or NIL."
  (cond ((integerp form) form)
        ((and (consp form) (eq (first form) 'quote) (integerp (second form)))
         (second form))
        (t nil)))

(defun %mv-eval-list (form)
  "Evaluate a compile-time list form like '(2 3 4) or (2 3 4) for extents/strides.
   Returns a list of integers or NIL."
  (cond ((and (consp form) (eq (first form) 'quote) (listp (second form)))
         (second form))
        ((and (consp form) (every #'integerp form))
         form)
        (t nil)))

;;; ── compile-time restrictions ────────────────────────────────

(defun %mv-check-restrictions (op src-canon new-elem location)
  "Enforce compile-time restrictions for view constructors.
   Signals a compiler-error on violation."
  (let* ((src-elem  (%mv-source-elem src-canon))
             (same-elem (or (eq src-elem new-elem)
                            (string-equal (symbol-name src-elem)
                                          (symbol-name new-elem))))
             (src-align (%mv-source-align src-canon)))
    (unless same-elem
      ;; Restriction 1: source element cannot be a struct type
      (when (%mv-is-struct-elem src-elem)
        (error 'crisp-compiler-error
               :message (format nil "~a: Cannot reinterpret a struct-element storage handle to a different element type ~a (source element type ~a is a struct)" op new-elem src-elem)
               :source-location location))
      ;; Restriction 2: source alignment cannot be :strided
      (when (member src-align '(:strided strided) :test #'string-equal)
        (error 'crisp-compiler-error
               :message (format nil "~a: Cannot reinterpret element type on a :strided storage handle (source is ~a, new type is ~a). Reinterpreting :strided views is mathematically undefined." op src-elem new-elem)
               :source-location location)))))

;;; ── result type computation ──────────────────────────────────

(defun %mv-result-align (src-align explicit-strides-p col-major-p)
  "Determine result alignment given source alignment and constructor options."
  (if (or explicit-strides-p col-major-p)
      :strided
      (or src-align :compact)))



(defun %mv-result-cell-type (new-elem addr)
  "Build canonical cell result type: (cell elem addr)."
  `(cell ,new-elem ,addr))

(defun %mv-result-tensor-type (new-elem rank addr align &optional (ct :last))
  "Build canonical tensor result type: (tensor elem rank addr align ct)."
  `(tensor ,new-elem ,rank ,addr ,align ,ct))

;;; ── compute strides list (compile-time) ──────────────────────

(defun %mv-row-major-strides (extents)
  "Compute row-major strides for given extents list.
   Innermost stride = 1; stride[k] = product(extents[k+1..N-1])."
  (let* ((n (length extents))
             (strides (make-list n :initial-element 1)))
    (loop for k from (- n 2) downto 0
             do (setf (nth k strides)
                      (* (nth (1+ k) strides) (nth (1+ k) extents))))
    strides))

(defun %mv-col-major-strides (extents)
  "Compute col-major strides for a 2D matrix with extents [height width].
   stride_row=1, stride_col=height."
  (let ((height (first extents)))
    (list 1 height)))

;;; ── main analyzer ────────────────────────────────────────────

(defun analyze-ring-get-expression (expr env context location)
  "Endeavor 138 (Chapter 2): (ring-get RING INDEX) -> slot INDEX of RING.

   A ring is ONE rank-(1+N) scratch tensor whose dim 0 IS the ring slot (see the
   make-scratch-*-ring macros), so slot i is simply the ring VIEWED as a rank-N handle bumped by
   i * slot-elems.  That means ring-get is a make-view with a RUNTIME offset — no new codegen,
   and it reuses the view machinery wholesale.

   INDEX may be runtime (the pipelining main loop uses (mod (+ idx 1) stages)); it rides
   semantic-make-view's OFFSET-NODE.  The ring's compile-time dims come from the scan-time
   scratch table keyed (fn . binding) — the same table Endeavor 137 added for TMA box-dims."
  (unless (= (length expr) 3)
    (error 'crisp-compiler-error
      :message (format nil "ring-get: expected (ring-get RING INDEX), got ~S" expr)
      :source-location location))
  (let* ((ring-form  (second expr))
         (index-form (third expr)))
    ;; Endeavor 138: a BARRIER ring slot is not a view — the barrier value IS the mbarrier's
    ;; address as an i64 (137), so slot i is simply (base + i*8).  load-tile/await already
    ;; inttoptr that back to an mbarrier pointer, so the whole 137 path is reused per slot.
    (when (and (symbolp ring-form) (gethash ring-form *async-barrier-ring-counts*))
      (let* ((cl-pkg    (find-package :crisp-language))
             (plus-sym  (intern "+" cl-pkg))
             (times-sym (intern "*" cl-pkg))
             (toul-sym  (intern "TO-ULONG" cl-pkg)))
        (return-from analyze-ring-get-expression
          (analyze-expression
           (list plus-sym ring-form
                 (list times-sym (list toul-sym index-form) (list toul-sym 8)))
           env context location))))
    (%analyze-tile-ring-get expr env context location)))

(defun %analyze-tile-ring-get (expr env context location)
  "The storage-handle (tile) ring case of ring-get — slot i as an offset view."
  (let* ((ring-form  (second expr))
         (index-form (third expr))
         (ring-node  (analyze-expression ring-form env context (append location '(1))))
         (src-canon  (%mv-resolve-src-type (semantic-node-type ring-node)))
         (fn         (and context (compiler-context-current-compiling-function context)))
         (info       (and (symbolp ring-form) fn
                          (gethash (cons fn ring-form) *scratch-tile-dims*)))
         (dims       (getf info :box-dims))
         (elem       (getf info :element-type)))
    (unless src-canon
      (error 'crisp-compiler-error
        :message (format nil "ring-get: ~S is not a storage handle" ring-form)
        :source-location location))
    (unless (and dims (> (length dims) 1))
      (error 'crisp-compiler-error
        :message (format nil "ring-get: ~S is not a ring — expected a handle made by make-scratch-{vector,matrix,tensor}-ring (its dim 0 is the ring slot)"
                         ring-form)
        :source-location location))
    (let* ((slot-dims  (rest dims))               ; drop dim 0 (the ring slot)
           (slot-rank  (length slot-dims))
           (slot-elems (reduce #'* slot-dims))
           (cl-pkg     (find-package :crisp-language))
           (times-sym  (intern "*" cl-pkg))
           (to-ulong-sym (intern "TO-ULONG" cl-pkg))
           ;; slot i starts at element i * slot-elems within the ring's flat storage.
           ;; BOTH operands are coerced to ulong: the index may arrive as an int (a literal, or a
           ;; dotimes variable) or as a ulong (a tile-ID, or (mod grid-k stages)), and slot-elems
           ;; is a raw int — an uncoerced mix is a "Cannot operate on ULONG and INT" type error.
           ;; Offsets are ulong anyway (codegen %coerce-to-i64's this).
           (offset-node (analyze-expression (list times-sym
                                                  (list to-ulong-sym index-form)
                                                  (list to-ulong-sym slot-elems))
                                            env context (append location '(2))))
           (addr       (%mv-source-addr src-canon))
           (align      (%mv-source-align src-canon))
           (slot-type  (%mv-result-tensor-type elem slot-rank addr align :last)))
      ;; The slot's rank-N handle type may not exist yet (only the ring's rank-(1+N) does), so
      ;; force the template instantiation — same guard analyze-scratch-tensor-expression uses.
      (unless (valid-parameterized-type-p slot-type)
        (error 'crisp-compiler-error
          :message (format nil "ring-get: failed to instantiate the slot type ~a for ring ~S"
                           slot-type ring-form)
          :source-location location))
      (make-semantic-make-view
       :type        slot-type
       :source-node ring-node
       :element-type elem
       :rank        slot-rank
       :offset      0
       :offset-node offset-node
       :length      slot-elems
       :extents     slot-dims
       :strides     (%mv-row-major-strides slot-dims)
       :major       :row
       :source-location location))))

(defun analyze-make-view-expression (expr env context location)
  "Analyzes make-cell / make-vector / make-matrix / make-tensor."
  (let* ((op       (first expr))
         (args     (rest expr))
         (src-expr (first args))
         (src-node (analyze-expression src-expr env context (append location '(1))))
         (src-type (semantic-node-type src-node))
         (src-canon (%mv-resolve-src-type src-type)))

    (unless src-canon
      (error "~a: Cannot resolve source type ~a to a storage handle type" op src-type))
    (unless (%mv-source-head src-canon)
      (error "~a: Source type ~a is not a storage handle (cell/vector/matrix/tensor)" op src-type))

    (ecase op

      (make-cell
       (let* ((new-elem  (second args))
              (kwargs    (%mv-parse-kwargs (nthcdr 2 args)))
              (offset    (or (%mv-eval-integer (getf kwargs :offset)) 0))
              (addr      (%mv-source-addr src-canon)))
         (%mv-check-restrictions op src-canon new-elem location)
         (make-semantic-make-view
          :type        (%mv-result-cell-type new-elem addr)
          :source-node src-node
          :element-type new-elem
          :rank        0
          :offset      offset
          :length      1
          :extents     nil
          :strides     nil
          :major       :row
          :source-location location)))

      (make-vector
       (let* ((new-elem  (second args))
              (kwargs    (%mv-parse-kwargs (nthcdr 2 args)))
              (offset    (or (%mv-eval-integer (getf kwargs :offset)) 0))
              (length    (%mv-eval-integer (getf kwargs :length)))
              (addr      (%mv-source-addr src-canon))
              (src-align (%mv-source-align src-canon))
              (align     (%mv-result-align src-align nil nil)))
         (%mv-check-restrictions op src-canon new-elem location)
         (make-semantic-make-view
          :type        (%mv-result-tensor-type new-elem 1 addr align :last)
          :source-node src-node
          :element-type new-elem
          :rank        1
          :offset      offset
          :length      length
          :extents     (when length (list length))
          :strides     nil
          :major       :row
          :source-location location)))

      (make-matrix
       (let* ((new-elem  (second args))
              (width     (%mv-eval-integer (third args)))
              (height    (%mv-eval-integer (fourth args)))
              ;; Checked HERE, before anything below multiplies them: the check used to sit after
              ;; (* width height), so a runtime width died in a raw Lisp type error and SBCL deleted
              ;; the friendly message as unreachable (refactor-oct, 2026-10-16).
              (_dims     (unless (and width height)
                           (error "make-matrix: width and height must be compile-time integer literals")))
              (kwargs    (%mv-parse-kwargs (nthcdr 4 args)))
              (offset    (or (%mv-eval-integer (getf kwargs :offset)) 0))
              (major-kw  (or (getf kwargs :major) :row))
              (strides-form (getf kwargs :strides))
              (strides   (%mv-eval-list strides-form))
              (explicit-strides-p (not (null strides)))
              (col-p     (member major-kw '(:col col) :test #'string-equal))
              (extents   (list height width))
              (result-strides
               (cond (explicit-strides-p strides)
                     (col-p (%mv-col-major-strides extents))
                     (t     (%mv-row-major-strides extents))))
              (length    (* width height))
              (addr      (%mv-source-addr src-canon))
              (src-align (%mv-source-align src-canon))
              (align     (%mv-result-align src-align explicit-strides-p col-p))
              (ct        (if col-p :first :last)))
         (declare (ignore _dims))
         (%mv-check-restrictions op src-canon new-elem location)
         (make-semantic-make-view
          :type        (%mv-result-tensor-type new-elem 2 addr align ct)
          :source-node src-node
          :element-type new-elem
          :rank        2
          :offset      offset
          :length      length
          :extents     extents
          :strides     result-strides
          :major       (if col-p :col :row)
          :source-location location)))

      (make-tensor
       (let* ((new-elem     (second args))
              (extents-form (third args))
              (extents      (%mv-eval-list extents-form))
              (kwargs       (%mv-parse-kwargs (nthcdr 3 args)))
              (offset       (or (%mv-eval-integer (getf kwargs :offset)) 0))
              (strides-form (getf kwargs :strides))
              (strides      (%mv-eval-list strides-form))
              (explicit-strides-p (not (null strides)))
              (rank         (when extents (length extents)))
              (result-strides (if explicit-strides-p strides
                                  (when extents (%mv-row-major-strides extents))))
              (length       (when extents (reduce #'* extents)))
              (addr         (%mv-source-addr src-canon))
              (src-align    (%mv-source-align src-canon))
              (align        (%mv-result-align src-align explicit-strides-p nil)))
         (unless extents
           (error "make-tensor: extents list must be a compile-time literal list like '(2 3 4)"))
         (%mv-check-restrictions op src-canon new-elem location)
         (make-semantic-make-view
          :type        (%mv-result-tensor-type new-elem rank addr align :last)
          :source-node src-node
          :element-type new-elem
          :rank        rank
          :offset      offset
          :length      length
          :extents     extents
          :strides     result-strides
          :major       :row
          :source-location location))))))



(defun register-struct-analyzers ()
  "Registers all struct/storage-handle expression analyzers.
   Extends the original to add make-cell/vector/matrix/tensor view constructors."
  (def-expression-analyzer %construct-struct analyze-struct-construction)
  (def-expression-analyzer %extract-struct-member analyze-extract-struct-member-expression)
  (def-expression-analyzer %insert-struct-member analyze-insert-struct-member-expression)
  (def-expression-analyzer make-scratch-cell analyze-scratch-expression)
  (def-expression-analyzer make-scratch-vector analyze-scratch-tensor-expression)
  (def-expression-analyzer make-scratch-matrix analyze-scratch-tensor-expression)
  (def-expression-analyzer make-scratch-tensor analyze-scratch-tensor-expression)
  (def-expression-analyzer %make-global-scratch-cell analyze-global-scratch-expression)
  (def-expression-analyzer %make-ct-array analyze-%make-ct-array)

  (def-expression-analyzer aref analyze-aref-expression)
  (def-expression-analyzer ~ref~ analyze-aref-expression)
  (def-expression-analyzer ~ analyze-aref-expression)

  (def-expression-analyzer set! analyze-set!-expression)

  ;; view constructors (078)
  (def-expression-analyzer make-cell   analyze-make-view-expression)
  (def-expression-analyzer make-vector analyze-make-view-expression)
  (def-expression-analyzer make-matrix analyze-make-view-expression)
  (def-expression-analyzer make-tensor analyze-make-view-expression)

  ;; storage-handle rings (138 — pipelining)
  (def-expression-analyzer ring-get analyze-ring-get-expression)

  ;; Endeavour 222: the internal %soa-layout / %soa-over-scratch forms, get-struct, loop-soa-stride.
  (setf (gethash '%soa-layout *expression-analyzers*) 'analyze-%soa-layout-expression)
  (setf (gethash '%soa-over-scratch *expression-analyzers*) 'analyze-%soa-over-scratch-expression)
  (dolist (entry '(("GET-STRUCT" . analyze-get-struct-expression)
                   ("LOOP-SOA-STRIDE" . analyze-loop-soa-stride-expression)))
    (let ((sym-cl (find-symbol (car entry) :crisp-language))
          (sym-cc (find-symbol (car entry) :crisp.compiler)))
      (when sym-cl (setf (gethash sym-cl *expression-analyzers*) (cdr entry)))
      (when (and sym-cc (not (eq sym-cc sym-cl)))
        (setf (gethash sym-cc *expression-analyzers*) (cdr entry))))))


(defun %083-require-2d-tensor (raw-type location)
  "Validates that RAW-TYPE is a 2D tensor and returns the canonical 6-tuple list.
   Unwraps single-element list wrappers and mangled symbols.
   Signals crisp-compiler-error if the type is not a 2D tensor."
  (let* ((resolved (resolve-type-alias raw-type))
         (resolved (if (and (listp resolved) (= (length resolved) 1) (listp (first resolved)))
                       (first resolved)
                       resolved))
         (canon (cond
                  ;; Already in canonical list form
                  ((and (listp resolved)
                        (symbolp (first resolved))
                        (string-equal (symbol-name (first resolved)) "TENSOR"))
                   resolved)
                  ;; Mangled symbol form — unmangle it
                  ((symbolp resolved)
                   (let ((u (unmangle-template-struct-name resolved)))
                     (if (and (listp u) (symbolp (first u))
                              (string-equal (symbol-name (first u)) "TENSOR"))
                         u nil)))
                  ;; Sugar form like (matrix ...)
                  ((consp resolved)
                   (let ((exp (expand-storage-handle-type-specifier resolved)))
                     (if (and (listp exp) (symbolp (first exp))
                              (string-equal (symbol-name (first exp)) "TENSOR"))
                         exp nil)))
                  (t nil))))
    (unless (and canon (eql (third canon) 2))
      (error 'crisp-compiler-error
             :message (format nil "Expected a 2D tensor (matrix) type, got ~a" raw-type)
             :source-location location))
    canon))




(defun %get-tensor-ct (canon)
  "Extracts the :contiguous-term keyword (6th element, index 5) from a
   canonical tensor type 6-tuple, defaulting to :last when absent."
  (if (and (listp canon) (>= (length canon) 6))
      (nth 5 canon)
      :last))

;; src/analysis/structs.lisp — transpose/col/row without access
(defun analyze-transpose-expression (expr env context location)
  "Analyzes (transpose M) for 2D tensors.
   Result type: (tensor elem 2 addr :strided src-ct)."
  (unless (= (length expr) 2)
    (error 'crisp-compiler-error
           :message "transpose expects exactly 1 argument: (transpose matrix)"
           :source-location location))
  (let* ((src-node (analyze-expression (second expr) env context location))
         (raw-type (semantic-node-type src-node))
         (canon    (%083-require-2d-tensor raw-type location))
         (elem     (second canon))
         (addr     (fourth canon))
         (src-ct   (%get-tensor-ct canon)))
    (make-semantic-stride-view
     :op :transpose
     :source-node src-node
     :index-node nil
     :type (list (find-symbol "TENSOR" :crisp.compiler) elem 2 addr :strided src-ct)
     :source-location location)))

(defun analyze-col-expression (expr env context location)
  "Analyzes (col index M) for 2D tensors.
   Result type: (tensor elem 1 addr :strided :last)."
  (unless (= (length expr) 3)
    (error 'crisp-compiler-error
           :message "col expects exactly 2 arguments: (col index matrix)"
           :source-location location))
  (let* ((idx-node (analyze-expression (second expr) env context location))
         (src-node (analyze-expression (third expr) env context location))
         (raw-type (semantic-node-type src-node))
         (canon    (%083-require-2d-tensor raw-type location))
         (elem     (second canon))
         (addr     (fourth canon)))
    (make-semantic-stride-view
     :op :col
     :source-node src-node
     :index-node idx-node
     :type (list (find-symbol "TENSOR" :crisp.compiler) elem 1 addr :strided :last)
     :source-location location)))

(defun analyze-row-expression (expr env context location)
  "Analyzes (row index M) for 2D tensors.
   Result type: (tensor elem 1 addr :strided :last)."
  (unless (= (length expr) 3)
    (error 'crisp-compiler-error
           :message "row expects exactly 2 arguments: (row index matrix)"
           :source-location location))
  (let* ((idx-node (analyze-expression (second expr) env context location))
         (src-node (analyze-expression (third expr) env context location))
         (raw-type (semantic-node-type src-node))
         (canon    (%083-require-2d-tensor raw-type location))
         (elem     (second canon))
         (addr     (fourth canon)))
    (make-semantic-stride-view
     :op :row
     :source-node src-node
     :index-node idx-node
     :type (list (find-symbol "TENSOR" :crisp.compiler) elem 1 addr :strided :last)
     :source-location location)))

;; src/analysis/structs.lisp
(defun analyze-transpose-bang-expression (expr env context location)
  "Analyzes (transpose! M). Expands to (set! M (transpose M)).
   Signals a type error if M's type is :compact (result is :strided, incompatible)."
  (unless (= (length expr) 2)
    (error 'crisp-compiler-error
           :message "transpose! expects exactly 1 argument: (transpose! matrix)"
           :source-location location))
  (let ((m (second expr)))
    (analyze-expression `(set! ,m (transpose ,m)) env context location)))


;;;; ===========================================================================================
;;;; Endeavour 222 -- soa-vector.  tests/spec/222-soa-vector/soa-vector.md
;;;; ===========================================================================================

(defun analyze-%soa-layout-expression (expr env context location)
  "Endeavour 222: analyzes the internal (%soa-layout S pitch [member]) -- the byte start of
   MEMBER's array in a soa block of struct S with field arrays of PITCH elements, or with no
   member the block's footprint.  Expands to plain ulong arithmetic (%soa-layout-form) and
   analyzes that.  Written by the system templates (footprint~), not by users."
  (unless (<= 3 (length expr) 4)
    (error 'crisp-compiler-error
           :message "%soa-layout expects (%soa-layout struct pitch [member])"
           :source-location location))
  (destructuring-bind (struct pitch-form &optional member) (rest expr)
    (let ((form (%soa-layout-form (resolve-type-alias struct) pitch-form member)))
      (log:debug "222: (%soa-layout ~s ~s ~s) => ~s" struct pitch-form member form)
      (analyze-expression form env context location))))

(defun %222-soa-member-access (op member-name expr obj-type env context location)
  "Endeavour 222 (D2, D3): when (OP obj [index]) names a member of a soa-vector OBJ's element
   struct, analyzes it: (m~ sv) is the member's field-array view (%soa-member-view-form) and
   (m~ sv i) is (~ (m~ sv) i).  Returns NIL -- the call is someone else's -- when OBJ-TYPE is not
   a soa-vector or MEMBER-NAME is not a member (soa-vector properties are record accessors).
   The view's tensor type is instantiated through the compiler first, so its accessors are
   compiled into the module even when the type appears nowhere else.
   Endeavour 224: a rank-1 vector / tensor of structs (AoS) too -- (m~ v) is the member's :strided
   field view (%224-aos-member-view-form) and (m~ v i) is (~ (m~ v) i).  The view is told V's
   layout (%224-aos-align), so a :compact V's view has literal offset and stride."
  (let* ((ty    (if (and (consp obj-type) (= (length obj-type) 1) (consp (first obj-type)))
                    (first obj-type) obj-type))
         (parts (ignore-errors (%soa-vector-parts ty)))
         (aos   (and (not parts) (ignore-errors (%224-aos-parts ty)))))
    (cond
      ((and parts
            (not (member (symbol-name member-name) *soa-vector-property-names* :test #'string=))
            (%soa-find-member (first parts) member-name))
       (destructuring-bind (struct addr align) parts
         (let ((nargs (length (rest expr))))
           (log:info "222: (~a ...) on a soa-vector of ~s, ~d arg(s)" op struct nargs)
           (case nargs
             (1 (let* ((mtype (second (%soa-find-member struct member-name)))
                       (vtype `(tensor ,mtype 1 ,addr ,(if (eq align :strided) :strided :compact-offset) :last)))
                  (unless (valid-parameterized-type-p vtype)
                    (error 'crisp-compiler-error
                           :message (format nil "soa-vector: cannot instantiate the field view type ~(~s~) of member ~(~a~)"
                                            vtype member-name)
                           :source-location location))
                  (log:debug "222: view type ~s instantiated" vtype)
                  (analyze-expression (%soa-member-view-form (second expr) struct addr align member-name)
                                      env context location)))
             (2 (analyze-expression `(~ (,op ,(second expr)) ,(third expr)) env context location))
             (t (error 'crisp-compiler-error
                       :message (format nil "(~(~a~) sv [index]) on a soa-vector takes 1 or 2 arguments, got ~d"
                                        op nargs)
                       :source-location location))))))
      ((and aos (%224-aos-member-row (first aos) member-name))
       (destructuring-bind (struct addr rank) aos
         (let ((nargs (length (rest expr))))
           (log:info "224: (~a ...) on a vector of ~s (rank ~d), ~d arg(s)" op struct rank nargs)
           (unless (= rank 1)
             (error 'crisp-compiler-error
                    :message (format nil "(~(~a~) v ...) on a rank-~d tensor of ~(~a~): member access by index is for vectors (rank 1) -- read the element, (~(~a~) (~~ v i j ...)), instead"
                                     op rank struct op)
                    :source-location location))
           (case nargs
             (1 (let* ((mtype (second (%224-aos-member-row struct member-name)))
                       (vtype `(tensor ,mtype 1 ,addr :strided :last)))
                  (unless (valid-parameterized-type-p vtype)
                    (error 'crisp-compiler-error
                           :message (format nil "cannot instantiate the field view type ~(~s~) of member ~(~a~)"
                                            vtype member-name)
                           :source-location location))
                  (analyze-expression (%224-aos-member-view-form (second expr) struct addr member-name
                                                                 (%224-aos-align ty))
                                      env context location)))
             (2 (analyze-expression `(~ (,op ,(second expr)) ,(third expr)) env context location))
             (t (error 'crisp-compiler-error
                       :message (format nil "(~(~a~) v [index]) on a vector of structs takes 1 or 2 arguments, got ~d"
                                        op nargs)
                       :source-location location))))))
      (t nil))))

(defun %soa-operand-parts (form env context location who)
  "Endeavour 222: analyzes FORM and returns its soa-vector parts (S addr align), or signals a
   crisp-compiler-error naming WHO when FORM is not a soa-vector."
  (let* ((node (analyze-expression form env context (append location '(1))))
         (ty   (semantic-node-type node))
         (ty   (if (and (consp ty) (= (length ty) 1) (consp (first ty))) (first ty) ty))
         (parts (ignore-errors (%soa-vector-parts ty))))
    (unless parts
      (error 'crisp-compiler-error
             :message (format nil "~(~a~) expects a soa-vector, got ~(~a~) of type ~(~s~)" who form ty)
             :source-location location))
    parts))

(defun %soa-accessor-symbol (member-name)
  "Endeavour 222: the NAME~ accessor symbol for MEMBER-NAME, in MEMBER-NAME's package (where
   the struct's own accessors live)."
  (intern (format nil "~a~~" (symbol-name member-name)) (symbol-package member-name)))

(defun analyze-get-struct-expression (expr env context location)
  "Endeavour 222: (get-struct sv i) -- element I of the soa-vector SV as a new struct value,
   gathered member by member: (%construct-struct S (m1~ sv i) ...).  SV must be free of side
   effects (it is evaluated once per member)."
  (unless (= (length expr) 3)
    (error 'crisp-compiler-error
           :message "get-struct expects (get-struct soa-vector index)"
           :source-location location))
  (destructuring-bind (sv-form index-form) (rest expr)
    (let* ((parts   (%soa-operand-parts sv-form env context location "get-struct"))
           (struct  (first parts))
           (members (%soa-runtime-members (find-struct-definition-by-name struct)))
           (form    `(%construct-struct ,struct
                       ,@(mapcar (lambda (m) `(,(%soa-accessor-symbol (first m)) ,sv-form ,index-form))
                                 members))))
      (log:debug "222: ~s => ~s" expr form)
      (analyze-expression form env context location))))

(defun analyze-%soa-over-scratch-expression (expr env context location)
  "Endeavour 222: (%soa-over-scratch S addr n scratch-form) -- the compact soa-vector of N
   elements of S over SCRATCH-FORM's storage.  Written by make-scratch-soa-vector only.
   The soa-vector type is instantiated through the compiler first (step 4's lesson: an eval'd
   template leaves its accessors uncompiled).
   Endeavour 225: the tile is recorded for fft! (%225-record-scratch-tile), after its inner
   make-scratch-vector of ulong words recorded itself under the same binding."
  (destructuring-bind (struct addr n scratch-form) (rest expr)
    (let* ((head    (find-symbol "SOA-VECTOR" :crisp.compiler))
           (keys    (list :address-space addr :align :compact))
           (spec    (%expand-soa-vector-type-specifier struct keys (list* head struct keys)))
           (mangled (progn
                      (unless (valid-parameterized-type-p spec)
                        (error 'crisp-compiler-error
                               :message (format nil "make-scratch-soa-vector: cannot instantiate ~(~s~)" spec)
                               :source-location location))
                      (mangle-template-struct-name (first spec) (rest spec))))
           (parent~ (find-symbol "PARENT~" :crisp.compiler))
           (form    `(%construct-struct ,mangled
                                        (,parent~ ,scratch-form)
                                        ,(%soa-ulong-literal 0) ,(%soa-ulong-literal 0)
                                        ,(%soa-ulong-literal n) ,(%soa-ulong-literal n)
                                        ,(%soa-ulong-literal 1))))
      (log:debug "222: %soa-over-scratch ~s => ~s" spec form)
      (prog1 (analyze-expression form env context location)
        (%225-record-scratch-tile context n struct :soa addr)))))

;;;; ----------------------------------------------------------------------
;;;; Endeavour 224 -- complex numbers (folded from the overlay, 2026-12-16)
;;;; See tests/spec/224-complex/complex.md.
;;;; ----------------------------------------------------------------------

(defun %224-soa-member-set-target (op arg-nodes target-form env context location)
  "Endeavour 224 (BUG 193): when TARGET-FORM is (m~ sv i) -- ARG-NODES its two analyzed
   arguments -- and SV is a soa-vector whose element struct has a member M, analyzes the target in
   :write mode through %222-soa-member-access and returns that node (an aref of the member's
   field view).  Returns NIL for anything else, so set! carries on as before."
  (when (and (symbolp op)
             (= (length arg-nodes) 2)
             (let ((n (symbol-name op)))
               (and (> (length n) 1) (alexandria:ends-with #\~ n))))
    (let ((member-name (intern (string-right-trim "~" (symbol-name op)) (symbol-package op)))
          (obj-type    (semantic-node-type (first arg-nodes))))
      (log:debug "224: set! target ~s, object type ~s" target-form obj-type)
      (let ((*analysis-access-mode* :write))
        (%222-soa-member-access op member-name target-form obj-type
                                env context (append location '(1)))))))

;;;; ----------------------------------------------------------------------
;;;; Endeavour 225 -- in-kernel FFT (folded from the overlay, 2026-12-19)
;;;; See tests/spec/225-fft/fft.md.
;;;; ----------------------------------------------------------------------

(defun %225-uninstantiated-template-constructor-p (op)
  "Endeavour 225 (BUG 206): T when OP is MAKE-X%DISPATCH -- the constructor alias of struct template
   X, which (make-x ...) expands to -- and no overload of it exists yet (no instance of X has been
   made in this compilation), while X itself is a registered template.  Such a call is a template
   instantiation waiting for its argument types, not an unknown form.
   NIL when MAKE-X%DISPATCH is a MACRO: an INCOMPLETE template (a :c-t field with no default, 037/07's
   fake-cell) installs it as one at partial instantiation, and analyze-expression macroexpands it
   (the corpus caught the first version sending 037/07 to analyze-function-call)."
  (and (symbolp op)
       (alexandria:ends-with-subseq "%DISPATCH" (symbol-name op))
       (null (macro-function op))
       (null (gethash op *expression-analyzers*))
       (null (gethash op *function-table*))
       (let ((tname (%resolve-template-name op)))
         (and tname (gethash tname *template-registry*) t))))

(defun %225-record-scratch-tile (context n elem layout as)
  "Endeavour 225: records the scratch tile being bound (the context's current binding name) in
   *225-scratch-tiles*: N elements of ELEM, LAYOUT :aos or :soa, address space AS."
  (let ((f (and context (compiler-context-current-compiling-function context)))
        (b (and context (compiler-context-current-binding-name context))))
    (when (and f b (integerp n))
      (log:debug "225: scratch tile ~a in ~a: ~d x ~s (~(~a~), ~(~a~))" b f n elem layout as)
      (setf (gethash (cons f b) *225-scratch-tiles*)
            (list :n n :elem elem :layout layout :address-space as)))))

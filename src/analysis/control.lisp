;;; src/analysis/control.lisp
(in-package :crisp.compiler)

;;; ---- migrated from overlays/crisp-compiler-overlay.lisp (endeavour 152) ----

(defun %mmts-accumulator-map-target (reduction-body c-tile)
  "The target symbol of a map-elements! applied to the ACCUMULATOR anywhere in REDUCTION-BODY,
   or NIL.  The accumulator is either C-TILE itself or the accum binding of a via-tile in the
   body.  Walks structurally; deliberately does not use an escape construct, because `return`
   in :crisp.compiler is Crisp's RETURN macro, not cl:return."
  (let ((acc-names (list c-tile)))
    ;; Collect via-tile accum bindings that appear in this reduction body.
    (labels ((collect (f)
               (when (consp f)
                 (when (and (%head-name-eq (first f) "MMA-ACCUMULATE-VIA-TILE")
                            (>= (length f) 6)
                            (consp (nth 5 f))
                            (= (length (nth 5 f)) 1)
                            (symbolp (first (nth 5 f))))
                   (push (first (nth 5 f)) acc-names))
                 (mapc #'collect f))))
      (mapc #'collect reduction-body))
    (labels ((find-map (f)
               (cond
                 ((not (consp f)) nil)
                 ((and (%head-name-eq (first f) "MAP-ELEMENTS!")
                       (>= (length f) 3)
                       (symbolp (second f))
                       (member (second f) acc-names))
                  (second f))
                 (t (some #'find-map f)))))
      (some #'find-map reduction-body))))




(defun %mma-operand-fragment-p (ty coop-dims)
  "T when TY is an MMA *operand* (A or B) fragment rather than an accumulator.

   PTX: by record name -- the fragment records are register-fragment-{a,b,acc}-<elem>-<MxN>.
   SPV: by the cooperative matrix's Use operand, which COOP-DIMS carries as its third element
   (0 = A, 1 = B, 2 = Accumulator); that is the authoritative encoding, so it is read rather
   than re-derived from the type list."
  (or (and coop-dims (member (third coop-dims) '(0 1)) t)
      (and ty (symbolp ty)
           (let ((n (symbol-name ty)))
             (and (>= (length n) 20)
                  (or (string= "REGISTER-FRAGMENT-A-" (subseq n 0 20))
                      (string= "REGISTER-FRAGMENT-B-" (subseq n 0 20)))))
           t)))

(defun %map-elements-fragment-fields (frag-type)
  "The number of scalar ELEMENTS per invocation in a PTX fragment record type, or NIL if
   FRAG-TYPE is not one.

   Endeavour 159: DERIVED from the record's own member list instead of a hardcoded case.  The
   fragment records declare one field per element (tf32 A 16x8 -> 4, B 8x8 -> 2, acc -> 4;
   fp16 A 16x16 -> 8, B 16x8 -> 4), so the member count IS the element count and a new record
   cannot fall out of sync with a second table.  REGISTERS are a different number at 16 bits
   (elements * width / 32) and are tracked separately by %ptx-note-register-demand.

   Hopper wgmma accumulators are minted as flat f32 records by %ensure-wgmma-acc-type and keep
   their own dimension-derived count (N/2 f32 registers per thread across the warpgroup)."
  (or (when (and frag-type (symbolp frag-type)
                 (let ((n (symbol-name frag-type)))
                   (and (>= (length n) 18)
                        (string= "REGISTER-FRAGMENT-" (subseq n 0 18)))))
        (let ((def (find-struct-definition-by-name frag-type)))
          (and def (length (crisp-struct-definition-members def)))))
      (when (%wgmma-acc-type-p frag-type)
        (floor (second (gethash frag-type *wgmma-acc-dims*)) 2))))

(defun analyze-map-elements (expr env context location)
  "(map-elements! TARGET #'FN) -> apply the unary FN to every element of TARGET, in place.

   Endeavor 150.  TWO LOWERINGS, because the vendors represent a fragment differently:

     PTX   a record of scalar fields, count known at compile time -> UNROLLED fieldwise onto
           %construct-struct / %extract-struct-member, which already exist.
     SPV   an opaque cooperative matrix whose per-invocation component count is a RUNTIME
           value (OpCooperativeMatrixLengthKHR) -> a semantic-coop-op :map node that codegen
           turns into a LOOP, rewriting each component through the variable's own alloca via
           OpAccessChain.

   Both are elementwise and layout-agnostic: neither learns which logical (row, col) a register
   or component holds, which is why this is portable and why layout-aware epilogues are out of
   scope.  A whole register TILE is handled earlier, in %explode-rewrite-body-form, which
   expands it to one of these per fragment.

   Endeavour 159: A/B OPERAND fragments are REFUSED.  See the header above -- this was reachable
   by accident and silently wrong at 16 bits.
   Endeavour 210 (D-210-5): a tcgen05 accumulator TARGET is refused first, naming :transformF
   -- it lives in tensor memory, not registers, and its only readers are the stores."
  (let* ((target (second expr))
         (ty (and (= (length (cdr expr)) 2)
                  (%208-source-type target env context location))))
    (when (and ty (%tcgen05-acc-type-p ty))
      (error 'crisp-compiler-error
             :message (format nil "map-elements!: ~(~a~) is a tcgen05 accumulator, which lives in tensor memory, not in registers.  Apply the function as it is stored instead: (store-tile ~(~a~) DEST (..) :transformF ~(~s~)) or (store-tile-at ~(~a~) DEST (ROW COL) :transformF ~(~s~))."
                              target target (third expr) target (third expr))
             :source-location location)))
  (unless (= (length (cdr expr)) 2)
    (error 'crisp-compiler-error
           :message (format nil "map-elements!: expects exactly 2 arguments — (map-elements! <fragment-or-tile> #'<unary-fn>) — got ~a."
                            (length (cdr expr)))
           :source-location location))
  (destructuring-bind (target fn-form) (cdr expr)
    (%map-elements-check-unary fn-form location)
    (let* ((node (analyze-expression target env context location))
           (ty   (get-single-value-type node))
           (nf   (%map-elements-fragment-fields ty))
           (coop (%map-elements-coop-dims ty)))
      ;; Endeavour 159 — operands are not epilogue targets.
      (when (%mma-operand-fragment-p ty coop)
        (error 'crisp-compiler-error
               :message (format nil "map-elements!: ~a is an MMA A/B OPERAND fragment, not an accumulator.  A fused epilogue applies to the RESULT of the contraction; transform an operand before it is loaded into fragments instead.  (At 16 bits an operand fragment's registers hold PACKED PAIRS, so an elementwise map over them would silently compute on reinterpreted bit patterns.)"
                               ty)
               :source-location location))
      (cond
        ;; ---- NVIDIA / PTX: unrolled fieldwise rewrite ----
        (nf
         (analyze-expression
          `(set! ,target
                 (%construct-struct ,ty
                                    ,@(loop for i below nf
                                            collect (%map-elements-call
                                                     fn-form
                                                     `(%extract-struct-member ,target ,i)))))
          env context location))
        ;; ---- Intel / SPV: runtime-length component loop ----
        (coop
         (unless (symbolp target)
           (error 'crisp-compiler-error
                  :message (format nil "map-elements!: on SPIR-V the target must be a cooperative-matrix VARIABLE (its storage is what OpAccessChain indexes), got ~a."
                                   target)
                  :source-location location))
         (destructuring-bind (rows cols use) coop
           (let* ((temp (gensym "CMELEM"))
                  (env2 (cons (make-parameter-def :name temp :type 'float :kind :local) env))
                  (body-node (analyze-expression (%map-elements-call fn-form temp)
                                                 env2 context location)))
             (make-semantic-coop-op
              :type 'void :kind :map
              :ty target :tx temp :tensor-node body-node
              :rows rows :cols cols :use use
              :source-location location))))
        (t
         (error 'crisp-compiler-error
                :message (format nil "map-elements!: unsupported target type ~a. Implemented for MMA fragments (PTX records and SPV cooperative matrices) and, via the tile explosion, whole register tiles."
                                 ty)
                :source-location location))))))

(defun analyze-map-elements-vjp (expr env context location)
  "(%map-elements-vjp! ADJ PRIMAL #'F_GRAD [IDX]) -> adj[i] <- F_GRAD(primal[i], adj[i]).

   IDX is bookkeeping for the tile explosion (see %emit-map-vjp-explode) and is inert here: by
   the time this analyzer runs, both operands are already single fragments."
  (unless (member (length (cdr expr)) '(3 4))
    (error 'crisp-compiler-error
           :message (format nil "%map-elements-vjp!: expects 3 or 4 arguments (adj primal #'fn-grad [idx]), got ~a."
                            (length (cdr expr)))
           :source-location location))
  (destructuring-bind (adj primal fn-form &optional idx) (cdr expr)
    (declare (ignore idx))
    (let* ((adj-node (analyze-expression adj env context location))
           (ty       (get-single-value-type adj-node))
           (nf       (%map-elements-fragment-fields ty))
           (coop     (%map-elements-coop-dims ty))
           (gname    (or (%map-elements-fn-name fn-form)
                         (error 'crisp-compiler-error
                                :message "%map-elements-vjp!: the gradient callee must be a #'NAME form."
                                :source-location location))))
      (cond
        (nf
         (analyze-expression
          `(set! ,adj
                 (%construct-struct ,ty
                                    ,@(loop for i below nf
                                            collect `(,gname (%extract-struct-member ,primal ,i)
                                                             (%extract-struct-member ,adj ,i)))))
          env context location))
        (coop
         (unless (and (symbolp adj) (symbolp primal))
           (error 'crisp-compiler-error
                  :message "%map-elements-vjp!: on SPIR-V both operands must be cooperative-matrix VARIABLES."
                  :source-location location))
         (destructuring-bind (rows cols use) coop
           (let* ((tp (gensym "CMPRM"))
                  (ta (gensym "CMADJ"))
                  (env2 (list* (make-parameter-def :name tp :type 'float :kind :local)
                               (make-parameter-def :name ta :type 'float :kind :local)
                               env))
                  (body-node (analyze-expression (list gname tp ta) env2 context location)))
             (make-semantic-coop-op
              :type 'void :kind :map2
              :ty adj :tx primal :layout (list tp ta) :tensor-node body-node
              :rows rows :cols cols :use use
              :source-location location))))
        (t
         (error 'crisp-compiler-error
                :message (format nil "%map-elements-vjp!: unsupported operand type ~a." ty)
                :source-location location))))))

(defun %parse-cluster-size-decl (decl kernel-name declarations)
  "Validate a (cluster-size ...) declaration and return its dims as a 3-list (x y z),
   padding absent axes with 1.  Returns NIL when DECL is NIL.

   Refuses, with a message that says WHY rather than merely that a key is unknown:
     * :derive-from  -- cluster-size is consumed at CODEGEN, so its shape cannot come
                        from a host-side runtime value.  Every sibling declaration in
                        the enqueue family is advisory; this one is not.
     * a missing or non-integer :set-to
     * rank > 3, or rank exceeding an explicit :tile-shape
     * extent > 8 (the portable maximum; 16 needs a non-portable opt-in the hoist
                   does not yet emit)"
  (when decl
    (let* ((opts   (cdr decl))
           (set-to (getf opts :set-to))
           (derive (getf opts :derive-from)))
      (when derive
        (error 'crisp-compiler-error
               :message (format nil "cluster-size does not support :derive-from (kernel ~a).  Unlike global-size / local-size, which only advise the hoisting code, cluster-size is consumed at code generation -- it decides the multicast mask, the leader predicate, and the cluster dimensions baked into the PTX -- so its shape cannot be computed from a host-side runtime value.  Use :set-to with a compile-time literal."
                                kernel-name)))
      (unless set-to
        (error 'crisp-compiler-error
               :message (format nil "cluster-size requires :set-to (kernel ~a), e.g. (cluster-size :set-to 2) or (cluster-size :set-to (2 1))."
                                kernel-name)))
      ;; Accept the scalar shorthand, following (local-size :set-to 256).  Tolerate a
      ;; quoted list too -- the docs show both (2 1) and '(2 2) in the wild.
      (let* ((raw  (if (and (consp set-to) (eq (car set-to) 'quote)) (second set-to) set-to))
             (dims (if (listp raw) raw (list raw))))
        (unless (and dims (every (lambda (d) (and (integerp d) (plusp d))) dims))
          (error 'crisp-compiler-error
                 :message (format nil "cluster-size :set-to must be a positive compile-time integer or a list of them (kernel ~a), got ~S."
                                  kernel-name set-to)))
        (when (> (length dims) 3)
          (error 'crisp-compiler-error
                 :message (format nil "cluster-size has rank ~a (kernel ~a); the maximum is 3."
                                  (length dims) kernel-name)))
        ;; Rank must agree with an EXPLICIT :tile-shape, mirroring the existing rule that
        ;; global-size and local-size must agree in arity.  Axes beyond the declared rank
        ;; default to 1, so an UNDER-specified cluster rank is legal -- only an
        ;; over-specified one is an error.
        ;;
        ;; TODO(152): an INFERRED :tile-shape (Endeavor 143, %ts-maybe-infer-tile-shape)
        ;; is not visible here -- inference runs during body analysis, after this point.
        ;; A kernel that relies on inference therefore escapes this check.  Move the rank
        ;; comparison to a post-inference pass when the multicast axis analysis lands,
        ;; since that pass needs the same information.
        (let* ((gs (find "GLOBAL-SIZE" declarations
                         :key (lambda (x) (when (consp x) (symbol-name (car x))))
                         :test #'string-equal))
               (ts (and gs (getf (cdr gs) :tile-shape))))
          (when (and ts (listp ts) (> (length dims) (length ts)))
            (error 'crisp-compiler-error
                   :message (format nil "cluster-size rank ~a exceeds the :tile-shape rank ~a (kernel ~a).  Cluster axes are interpreted in the tile grid's axis order, so a cluster axis with no corresponding tile axis has nothing to cluster along.  Axes beyond the tile-shape rank default to 1, so a SHORTER cluster-size is fine; a longer one is not."
                                    (length dims) (length ts) kernel-name))))
        (let ((total (reduce (function *) dims)))
          (when (> total 8)
            (error 'crisp-compiler-error
                   :message (format nil "cluster-size ~a gives ~a workgroups per cluster (kernel ~a); the portable maximum is 8.  Larger clusters (16 on Hopper) require cudaFuncAttributeNonPortableClusterSizeAllowed to be set at launch, which Crisp does not yet emit."
                                    dims total kernel-name))))
        ;; Normalise to 3 axes so codegen and the hoist never re-derive the padding.
        (let ((d (copy-list dims)))
          (loop while (< (length d) 3) do (setf d (append d (list 1))))
          (log:info "Kernel ~a: cluster-size ~a -> normalised dims ~a" kernel-name dims d)
          d)))))

(defun %effective-cluster-dims (dispatch declared)
  "The cluster dims codegen ACTUALLY built for this kernel, as recorded by
   %apply-cluster-dims-attribute.

   Falls back to (1 1 1) when no codegen pass ever stamped one -- which is the honest
   answer, since a kernel whose PTX carries no cluster directive forms clusters of one.
   DECLARED is accepted for symmetry with the caller but deliberately NOT used as a
   fallback: reporting the declaration as though it were the outcome is the exact
   confusion this field exists to prevent."
  (declare (ignore declared))
  (or (getf dispatch :effective-cluster-size) (list 1 1 1)))

(defvar *ts-grid-bindings* nil
  "The enclosing tile-stride's loop variables, IN AXIS ORDER, during analysis of its body.
   Endeavor 152: the multicast eligibility test needs to know which symbol is bound to a
   clustered axis.  Nothing else tracked this.")

(defvar *current-kernel-cluster-dims* nil
  "The normalised (x y z) cluster dims of the kernel currently being analysed, or NIL.
   Bound by internal-def-function so a load-tile deep in the body can consult it without
   having to rediscover which kernel it is inside.")

(defun %form-mentions-symbol-p (form sym)
  "T if SYM appears anywhere in FORM.  Symbol identity, not name equality -- a coordinate
   built from a DIFFERENT variable that happens to share a name is a different variable."
  (cond
    ((null form) nil)
    ((symbolp form) (eq form sym))
    ((consp form) (or (%form-mentions-symbol-p (car form) sym)
                      (%form-mentions-symbol-p (cdr form) sym)))
    (t nil)))

(defun %multicast-requested-p (key-args)
  "T if KEY-ARGS asks for a multicast.

   Crisp has no boolean literal yet -- `true` and `false` are still pending -- so the value
   arrives as a bare symbol and a naive non-NIL test would read `:multicast false` as a
   REQUEST.  Treat NIL and anything named FALSE as 'no'.  When the real literals land this
   predicate keeps working unchanged."
  (let ((v (%extract-key-arg key-args :multicast nil)))
    (and v
         (not (and (symbolp v) (string-equal (symbol-name v) "FALSE"))))))

(defvar *multicast-cluster-dims* nil
  "Bound by analyze-load-tile-expression around its delegation when the load carried a
   validated :multicast, so the TMA analyzer can tag the node it builds.")

(defun %multicast-1d-extent (dims)
  "The extent of a 1-D cluster, or NIL if DIMS clusters more than one axis.
   v1 supports only 1-D: the mask is then cluster-wide constant."
  (let ((nontrivial (remove-if (lambda (d) (= d 1)) dims)))
    (cond ((null nontrivial) nil)
          ((= (length nontrivial) 1) (first nontrivial))
          (t nil))))


(defvar *cluster-barrier-bindings* (make-hash-table :test 'eq)
  "Barrier binding SYMBOL (or ring symbol) -> T when declared :mode :cluster.
   Parallel to *async-barrier-modes*, which records the OBJECT kind; this records the REACH.")

(defun %cluster-barrier-p (barrier-form)
  "T if BARRIER-FORM names a barrier declared :mode :cluster.
   Mirrors async-barrier-mode-of: accepts the barrier SYMBOL or a (ring-get RING i) form,
   in which case the RING's declaration governs (every slot shares it)."
  (let ((ring (%barrier-ring-form-p barrier-form)))
    (or (and ring (gethash ring *cluster-barrier-bindings*))
        (and (symbolp barrier-form) (gethash barrier-form *cluster-barrier-bindings*))
        nil)))

(defvar *current-kernel-is-backward* nil
  "T while analysing an AD-generated backward kernel (its name ends _GRAD).
   Lets a check tell 'the user wrote this' from 'the differentiator generated this'.")

(defun %cluster-axis-strides (dims)
  "Rank strides for a cluster shape.  PTX linearises %cluster_ctarank with x fastest, and
   Crisp's cluster-size list is in that same order, so stride[0]=1, stride[1]=d0, ..."
  (let ((s 1))
    (loop for d in dims collect (prog1 s (setf s (* s d))))))

(defun %cluster-axis-sreg (axis)
  "NVVM special-register name for a cluster axis index."
  (nth axis (list "cluster.ctaid.x" "cluster.ctaid.y" "cluster.ctaid.z")))

(defun %multicast-mask-pattern (dims group-axes)
  "The ctaMask for a multicast group anchored at the cluster origin, as a compile-time integer.

   Every combination of coordinates on the GROUP axes contributes one bit, at that
   combination's linearised rank.  Shifting this pattern by a workgroup's position on the
   NON-group axes slides it onto that workgroup's own slice of the cluster."
  (let ((strides (%cluster-axis-strides dims))
        (pattern 0))
    (labels ((walk (axes acc)
               (if (null axes)
                   (setf pattern (logior pattern (ash 1 acc)))
                   (let ((a (first axes)))
                     (dotimes (c (nth a dims))
                       (walk (rest axes) (+ acc (* c (nth a strides)))))))))
      (walk group-axes 0))
    pattern))

(defun %multicast-group-extent (dims group-axes)
  "How many workgroups one multicast serves: the product of the group axes' extents."
  (reduce (function *) (mapcar (lambda (a) (nth a dims)) group-axes) :initial-value 1))

(defun %multicast-axis-plan (dims grid-list location &key (errorp t))
  "Classify each clustered axis as INVARIANT (the tile is identical across it, so the axis
   joins the multicast group) or VARYING (the workgroups want different tiles).

   Returns a plist (:dims :group-axes :extent :pattern), or NIL when ERRORP is false and the
   request cannot be honoured.  This is the SINGLE place the group is decided; the validator,
   the analyzer and codegen all read its answer rather than each re-deriving it."
  (let ((group-axes '())
        (varying '()))
    (loop for d in dims
          for i from 0
          when (> d 1)
          do (let ((axis-var (nth i *ts-grid-bindings*)))
               (cond
                 ((null axis-var)
                  (when errorp
                    (error 'crisp-compiler-error
                           :message (format nil ":multicast could not be verified: the cluster is ~a (extent ~a on axis ~a) but no enclosing tile-stride binds a loop variable for that axis, so there is nothing to prove the tile is identical across the cluster against.  Use :multicast only on a load inside a tile-stride whose rank covers the cluster."
                                            dims d i)
                           :source-location location))
                  (return-from %multicast-axis-plan nil))
                 ((%form-mentions-symbol-p grid-list axis-var) (push i varying))
                 (t (push i group-axes)))))
    (setf group-axes (nreverse group-axes)
          varying    (nreverse varying))
    (when (null group-axes)
      (when errorp
        (error 'crisp-compiler-error
               :message (format nil ":multicast is not possible here -- the tile coordinates ~a vary along EVERY clustered axis ~a, so each workgroup of the cluster wants a different tile and one fetch cannot serve them; multicasting would deliver one workgroup's tile to another.  Drop :multicast, or cluster on an axis this load does not vary along (in a matmul, A does not vary along N and B does not vary along M)."
                              grid-list varying)
               :source-location location))
      (return-from %multicast-axis-plan nil))
    (let ((plan (list :dims dims
                      :group-axes group-axes
                      :extent  (%multicast-group-extent dims group-axes)
                      :pattern (%multicast-mask-pattern dims group-axes))))
      (log:info "multicast plan: cluster ~a, invariant axes ~a (group of ~a), mask pattern ~x"
                dims group-axes (getf plan :extent) (getf plan :pattern))
      plan)))

(defun %validate-multicast-request (grid-list location)
  "Refuse a `:multicast` that cannot be honoured, naming the reason.

   `:multicast` is an ASSERTION, not a directive: the user says 'I expect this load to
   multicast' and the compiler either does it or refuses.  A load that quietly declined would
   be a silent bandwidth regression no correctness test can see -- which is why the key is
   explicit rather than inferred.

   Endeavor 152 step 10a: the axis classification now lives in %multicast-axis-plan, which
   accepts an N-D cluster provided the tile is invariant along at least one clustered axis."
  (let ((dims *current-kernel-cluster-dims*))
    (unless dims
      (error 'crisp-compiler-error
             :message ":multicast requires the kernel to declare a cluster.  Add (cluster-size :set-to N) to the kernel's declare block -- without a cluster there is no group of workgroups to deliver the tile to, so the request cannot be honoured.  This is a hard error rather than a silent fallback because a load-tile that quietly declines to multicast still computes the correct answer, at exactly the bandwidth the declaration was meant to avoid."
             :source-location location))
    (unless (> (reduce (function *) dims) 1)
      (error 'crisp-compiler-error
             :message (format nil ":multicast requires a cluster of more than one workgroup, but cluster-size is ~a.  A cluster of one has nobody to deliver to." dims)
             :source-location location))
    (%multicast-axis-plan dims grid-list location :errorp t)))


;;; ADV-007 (adversarial, 2026-10-12): two enum-valued if branches unify to their single common enumeration.
(defun %enum-type-for-branch (type)
  "The set of enumerations a branch of TYPE could belong to: for (keyword :k) every enum
   holding :k; for an enumeration name, just that name; otherwise NIL."
  (let ((resolved (if (symbolp type) (resolve-type-alias type) type)))
    (cond
      ((and (consp resolved) (eq (first resolved) 'keyword) (keywordp (second resolved)))
       (%enumerations-containing-keyword (second resolved)))
      ((and (symbolp resolved) (gethash resolved *crisp-enums*))
       (list resolved)))))

(defun ensure-branch-compatibility (then-node else-node location)
  "Unifies types of then/else branches. Returns (values unified-type new-then new-else).
   ADV-007: two enum-valued branches -- e.g. (if c :mul :add), whose keyword literals each
   have their own singleton type -- unify to their single common enumeration."
  (when else-node
    (let ((t-single (get-single-value-type then-node))
          (e-single (get-single-value-type else-node)))
      (unless (equal t-single e-single)
        (let* ((t-enums (%enum-type-for-branch t-single))
               (e-enums (%enum-type-for-branch e-single))
               (common (and t-enums e-enums (intersection t-enums e-enums))))
          (when (= (length common) 1)
            (log:debug "ensure-branch-compatibility: ~s / ~s unify to enum ~s" t-single e-single (first common))
            (return-from ensure-branch-compatibility
              (values (first common) then-node else-node)))))))
  (let ((t-type (semantic-node-type then-node)))
    (unless else-node
      ;; Propagate THEN type if no ELSE (implicitly returns void/nil or 0? 
      ;; Actually, for IF expression correctness, missing else implies value is unlikely to be used
      ;; unless it matches the implicit else value (int 0). 
      ;; For now, just return t-type. 
      (return-from ensure-branch-compatibility (values t-type then-node nil)))

    (let ((e-type (semantic-node-type else-node))
          (t-single (get-single-value-type then-node))
          (e-single (get-single-value-type else-node)))
      (if (equal t-type e-type)
          (values t-type then-node else-node)
          (let ((promoted (get-promoted-type t-single e-single)))
            (cond
             (promoted
               ;; Insert Casts
               (values promoted
                 (if (equal t-type promoted) then-node (create-implicit-cast then-node promoted location))
                 (if (equal e-type promoted) else-node (create-implicit-cast else-node promoted location))))

             ;; Special Case: Literal 0 (Int) can promote to any Pointer -> NULL
             ((and (eq t-single 'int) (typep then-node 'semantic-literal) (= (semantic-literal-value then-node) 0)
                   (listp e-type) (member (first e-type) '(ptr array)))
               (values e-type (create-implicit-cast then-node e-type location) else-node))

             ((and (eq e-single 'int) (typep else-node 'semantic-literal) (= (semantic-literal-value else-node) 0)
                   (listp t-type) (member (first t-type) '(ptr array)))
               (values t-type then-node (create-implicit-cast else-node t-type location)))

             ;; Void Compatibility. If BOTH branches are void, the if is void (a
             ;; statement (when ...) / (unless ...)).
             ((and (null t-single) (null e-single))
               (values '(nil) then-node else-node))
             ;; If only ONE branch is void — e.g. (if cond nil X), as produced by a
             ;; value-position (unless+ cond X) => (if+ cond nil X), or (if cond X nil)
             ;; — unify to the OTHER branch's real type. The void branch contributes
             ;; no value and its path is left undef by codegen (safe: under a uniform
             ;; if+/when+/unless+ condition that branch is untaken; for a plain
             ;; divergent if, using the value on the void path is the caller's
             ;; pre-existing undefined behaviour). This lets such an if be used as a
             ;; value, e.g. (set! (~ r) (unless+ ...)).
             ((null t-single)
               (values e-type then-node else-node))
             ((null e-single)
               (values t-type then-node else-node))

             ;; Endeavour 208: a statement node typed with the symbol VOID (dotimes, store-tile, the
             ;; tcgen05 forms) is void too.  The clauses above only knew NIL, so a warp-specialized kernel
             ;; whose role bodies end differently -- an epilogue ending in (signal ..), a producer ending
             ;; in a dotimes -- was refused here.  Only turns this error into the one-void-branch rule.
             ((and (symbolp t-single) (string= (symbol-name t-single) "VOID"))
               (values e-type then-node else-node))
             ((and (symbolp e-single) (string= (symbol-name e-single) "VOID"))
               (values t-type then-node else-node))
             (t
               (error "Branch type mismatch in IF expression. Then: ~a, Else: ~a" t-type e-type))))))))


;; These are the "explicit coords" variants of load-tile / store-tile.  They
;; expand into a workgroup-stride-shaped cooperative loop with bounds
;; checking and an implicit sync-workgroup.
;;
;; API (sub-step 1a, src-first universally):
;;   (load-tile-at  <src-global> <dest-tile> (origin-coords...) &key (identity 0) transpose)
;;   (store-tile-at <src-tile> <dest-global> (origin-coords...) &key transformF transpose)
;;
;; Semantics:
;;   load-tile-at:
;;     - For each tile coord (cooperatively across the workgroup), compute the
;;       corresponding source coord = origin + tile-coord (or transposed map
;;       for :transpose t).
;;     - If source coord is in-bounds, copy source[src-coord] -> tile[tile-coord].
;;     - If source coord is out-of-bounds, write the :identity value to
;;       tile[tile-coord] (default 0).
;;     - Ends with (sync-workgroup) so subsequent reads see the loaded tile.
;;
;;   store-tile-at:
;;     - Starts with (sync-workgroup) so all prior tile writes are visible.
;;     - For each tile coord (cooperatively), compute dest coord = origin +
;;       tile-coord (or transposed).
;;     - If dest coord is in-bounds, write tile[tile-coord] (optionally run
;;       through :transformF first) to dest[dest-coord].  Out-of-bounds
;;       tile slots are silently skipped (no :identity equivalent on store).
;;     - Ends with (sync-workgroup).
;;
;; Transpose handling (Phase 1a):
;;   - :transpose nil or absent: identity coord map.
;;   - :transpose t: swap the innermost two dims of the coord map.  Requires
;;     arity >= 2; arity 1 with :transpose t is a compile error.
;;   - Explicit permutation lists (e.g. '(0 2 1)): deferred.


(defun %extract-key-arg (key-args keyword default)
  "Parses a &key-style plist KEY-ARGS for KEYWORD, returning its value or
   DEFAULT if absent.  Phase 1a helper for load-tile-at / store-tile-at
   keyword parsing."
  (loop for (k v) on key-args by #'cddr
          when (eq k keyword) return v
        finally (cl:return default)))


(defun %tlc-transpose-permutation (n transpose-form location)
  "Returns the coord permutation list implied by TRANSPOSE-FORM for a tile of
   arity N.  Returns NIL for identity (no transpose).  Errors on invalid
   combinations.  Phase 1a: only NIL and T are supported; explicit permutation
   lists are deferred."
  (cond
   ((null transpose-form) nil)
   ((or (eq transpose-form t)
        (and (symbolp transpose-form)
             (string-equal (symbol-name transpose-form) "T")))
     (when (< n 2)
           (error 'crisp-compiler-error
             :message ":transpose t requires tensor arity >= 2 (1D tensors have nothing to transpose)"
             :source-location location))
     ;; Swap innermost two dims of the identity permutation.
     (let ((p (loop for i from 0 below n collect i)))
       (rotatef (nth (- n 2) p) (nth (- n 1) p))
       p))
   (t
     (error 'crisp-compiler-error
       :message (format nil
                    ":transpose ~S not supported in Phase 1a (only nil and t are accepted)"
                  transpose-form)
       :source-location location))))


(defun %tlc-coop-loop-skeleton (n tile-sym local-bindings tile-coord-syms
                                  tile-extent-syms lid-syms lws-syms inner-form
                                  cl-pkg)
  "Builds the cooperative N-dim workgroup-strided nest used by
   load-tile-at and store-tile-at.  At each level:
     (dotimes (K_k TE_k LWS_k)
       (let ((tile-coord-k (+ K_k LID_k)))
         (when (< tile-coord-k TE_k)
           <inner>)))
   Returns the nested form.  Local-bindings is the outer let's binding list
   (passed through unchanged; caller adds tensor/extent/lid/lws bindings).
   Tile-coord-syms / tile-extent-syms / lid-syms / lws-syms must be lists of
   length n."
  (declare (ignore tile-sym local-bindings))
  (let ((let-sym (intern "LET" cl-pkg))
        (dotimes-sym (intern "DOTIMES" cl-pkg))
        (when-sym (intern "WHEN" cl-pkg))
        (plus-sym (intern "+" cl-pkg))
        (lt-sym (intern "<" cl-pkg))
        (k-syms (loop for i from 0 below n collect (gensym (format nil "K~A" i))))
        (acc inner-form))
    (loop for i from (1- n) downto 0
          for tc-sym = (nth i tile-coord-syms)
          for te-sym = (nth i tile-extent-syms)
          for lid-sym = (nth i lid-syms)
          for lws-sym = (nth i lws-syms)
          for k-sym = (nth i k-syms)
          do (setf acc
               (list dotimes-sym
                     (list k-sym te-sym lws-sym)
                     (list let-sym
                           (list (list tc-sym (list plus-sym k-sym lid-sym)))
                           (list when-sym
                                 (list lt-sym tc-sym te-sym)
                                 acc)))))
    acc))


(defun %tlc-source-coord-exprs (n origin-syms tile-coord-syms perm plus-sym)
  "Returns a list of N source-coord expressions: source-coord[k] = origin[k]
   + tile-coord[perm[k]].  PERM is NIL for identity (no transpose) or a
   permutation list of length N."
  (loop for k from 0 below n
        for src-tile-idx = (if perm (nth k perm) k)
        collect (list plus-sym (nth k origin-syms) (nth src-tile-idx tile-coord-syms))))


(defun %tlc-all-in-bounds-form (n src-coord-exprs global-extent-syms
                                  lt-sym and-sym)
  "Builds an AND of per-dim bounds checks: (and (< src-coord[k] ge[k]) ...).
   For N=1, returns just the single comparison."
  (let ((tests (loop for k from 0 below n
                     collect (list lt-sym (nth k src-coord-exprs) (nth k global-extent-syms)))))
    (if (= (length tests) 1)
        (first tests)
        (cons and-sym tests))))

(defun %expand-load-tile-at-form (expr location)
  "Pure expansion of (load-tile-at SRC TILE (ORIGIN...) &key (identity 0) transpose).
   Returns a let/dotimes/when nest that cooperatively loads the tile, ending
   with (sync-workgroup)."
  (let* ((src-form (second expr))
         (tile-form (third expr))
         (origin-list (fourth expr))
         (key-args (nthcdr 4 expr)))
    (unless (and (listp origin-list)
                 (>= (length origin-list) 1))
      (error 'crisp-compiler-error
        :message "load-tile-at: origin must be a non-empty list of coord forms"
        :source-location location))
    (let* ((identity-form (%extract-key-arg key-args :identity 0))
           (transpose-form (%extract-key-arg key-args :transpose nil))
           (n (length origin-list))
           (perm (%tlc-transpose-permutation n transpose-form location))
           (cl-pkg (find-package :crisp-language))
           (let-sym (intern "LET" cl-pkg))
           (progn-sym (intern "PROGN" cl-pkg))
           (if-sym (intern "IF" cl-pkg))
           (set-sym (intern "SET!" cl-pkg))
           (aref-sym (intern "~" cl-pkg))
           (extents-tilde-sym (intern "EXTENTS~" cl-pkg))
           (get-local-id-sym (intern "GET-LOCAL-ID" cl-pkg))
           (get-lws-sym (intern "GET-LOCAL-WORK-SIZE" cl-pkg))
           (sync-workgroup-sym (intern "SYNC-WORKGROUP" cl-pkg))
           (to-ulong-sym (intern "TO-ULONG" cl-pkg))
           (plus-sym (intern "+" cl-pkg))
           (lt-sym (intern "<" cl-pkg))
           (and-sym (intern "AND" cl-pkg))
           (src-sym (gensym "SRC"))
           (tile-sym (gensym "TILE"))
           (ident-sym (gensym "IDENT"))
           (origin-syms (loop for i from 0 below n collect (gensym (format nil "ORIG~A" i))))
           (tile-coord-syms (loop for i from 0 below n collect (gensym (format nil "TLC~A" i))))
           (tile-extent-syms (loop for i from 0 below n collect (gensym (format nil "TE~A" i))))
           (global-extent-syms (loop for i from 0 below n collect (gensym (format nil "GE~A" i))))
           (lid-syms (loop for i from 0 below n collect (gensym (format nil "LID~A" i))))
           (lws-syms (loop for i from 0 below n collect (gensym (format nil "LWS~A" i))))
           ;; Source coord expressions: src[k] = origin[k] + tile-coord[perm[k]]
           (src-coord-exprs (%tlc-source-coord-exprs n origin-syms tile-coord-syms perm plus-sym))
           ;; The innermost body:  (if (and-bounds) (set! tile = src[..]) (set! tile = identity))
           (tile-aref (cons aref-sym (cons tile-sym tile-coord-syms)))
           (src-aref (cons aref-sym (cons src-sym src-coord-exprs)))
           (bounds-form (%tlc-all-in-bounds-form n src-coord-exprs
                                                 global-extent-syms lt-sym and-sym))
           (inner-body (list if-sym
                             bounds-form
                             (list set-sym tile-aref src-aref)
                             (list set-sym tile-aref ident-sym)))
           (loop-nest (%tlc-coop-loop-skeleton n tile-sym nil tile-coord-syms
                                               tile-extent-syms lid-syms lws-syms
                                               inner-body cl-pkg))
           (outer-bindings
            (append
              (list (list src-sym src-form)
                    (list tile-sym tile-form)
                    ;; Endeavour 186: the identity is converted to the tile's element type.
                    (list ident-sym (list (intern "%ELEMENT-OF-CAST" cl-pkg) tile-sym identity-form)))
              ;; Origin coords are wrapped in (to-ulong ...) so that the inner
              ;; arithmetic (+ origin tile-coord) is type-consistent regardless
              ;; of whether the user passed int literals or already-ulong values.
              (loop for i from 0 below n
                    for o-sym in origin-syms
                    collect (list o-sym (list to-ulong-sym (nth i origin-list))))
              (loop for i from 0 below n
                    for te-sym in tile-extent-syms
                    collect (list te-sym (list aref-sym (list extents-tilde-sym tile-sym) i)))
              (loop for i from 0 below n
                    for ge-sym in global-extent-syms
                    collect (list ge-sym (list aref-sym (list extents-tilde-sym src-sym) i)))
              (loop for i from 0 below n
                    for lid-sym in lid-syms
                    collect (list lid-sym (list get-local-id-sym i)))
              (loop for i from 0 below n
                    for lws-sym in lws-syms
                    collect (list lws-sym (list get-lws-sym i))))))
      (list let-sym outer-bindings
            (list progn-sym
                  loop-nest
                  (list sync-workgroup-sym))))))


;; Endeavor 136 (Chapter 1) — async variant of %expand-load-tile-at-form.  Same cooperative
;; N-D coop loop, but each in-bounds element is a non-blocking (%cp-async-copy-elem tile src)
;; instead of a (set!), and the loop is followed by (%cp-async-commit) instead of
;; (sync-workgroup) — the await lowers to cp.async.wait_group(0).  OOB elements still use a
;; sync (set! identity) — immediate, and unaffected by the async group.
(defun %expand-async-load-tile-at-form (expr location)
  "Async (cp.async) expansion of (load-tile-at SRC TILE (ORIGIN...) &key (identity 0)
   transpose barrier).  Cooperative cp.async copy + commit_group; the matching await
   emits wait_group(0)."
  (let* ((src-form (second expr))
         (tile-form (third expr))
         (origin-list (fourth expr))
         (key-args (nthcdr 4 expr)))
    (unless (and (listp origin-list) (>= (length origin-list) 1))
      (error 'crisp-compiler-error
        :message "load-tile-at: origin must be a non-empty list of coord forms"
        :source-location location))
    (let* ((identity-form (%extract-key-arg key-args :identity 0))
           (transpose-form (%extract-key-arg key-args :transpose nil))
           (n (length origin-list))
           (perm (%tlc-transpose-permutation n transpose-form location))
           (cl-pkg (find-package :crisp-language))
           (let-sym (intern "LET" cl-pkg))
           (progn-sym (intern "PROGN" cl-pkg))
           (if-sym (intern "IF" cl-pkg))
           (set-sym (intern "SET!" cl-pkg))
           (aref-sym (intern "~" cl-pkg))
           (extents-tilde-sym (intern "EXTENTS~" cl-pkg))
           (get-local-id-sym (intern "GET-LOCAL-ID" cl-pkg))
           (get-lws-sym (intern "GET-LOCAL-WORK-SIZE" cl-pkg))
           (to-ulong-sym (intern "TO-ULONG" cl-pkg))
           (plus-sym (intern "+" cl-pkg))
           (lt-sym (intern "<" cl-pkg))
           (and-sym (intern "AND" cl-pkg))
           (cp-async-copy-sym (intern "%CP-ASYNC-COPY-ELEM" cl-pkg))
           (cp-async-commit-sym (intern "%CP-ASYNC-COMMIT" cl-pkg))
           (src-sym (gensym "SRC"))
           (tile-sym (gensym "TILE"))
           (ident-sym (gensym "IDENT"))
           (origin-syms (loop for i from 0 below n collect (gensym (format nil "ORIG~A" i))))
           (tile-coord-syms (loop for i from 0 below n collect (gensym (format nil "TLC~A" i))))
           (tile-extent-syms (loop for i from 0 below n collect (gensym (format nil "TE~A" i))))
           (global-extent-syms (loop for i from 0 below n collect (gensym (format nil "GE~A" i))))
           (lid-syms (loop for i from 0 below n collect (gensym (format nil "LID~A" i))))
           (lws-syms (loop for i from 0 below n collect (gensym (format nil "LWS~A" i))))
           (src-coord-exprs (%tlc-source-coord-exprs n origin-syms tile-coord-syms perm plus-sym))
           (tile-aref (cons aref-sym (cons tile-sym tile-coord-syms)))
           (src-aref (cons aref-sym (cons src-sym src-coord-exprs)))
           (bounds-form (%tlc-all-in-bounds-form n src-coord-exprs
                                                 global-extent-syms lt-sym and-sym))
           ;; in-bounds -> async copy;  out-of-bounds -> sync identity store.
           (inner-body (list if-sym
                             bounds-form
                             (list cp-async-copy-sym tile-aref src-aref)
                             (list set-sym tile-aref ident-sym)))
           (loop-nest (%tlc-coop-loop-skeleton n tile-sym nil tile-coord-syms
                                               tile-extent-syms lid-syms lws-syms
                                               inner-body cl-pkg))
           (outer-bindings
            (append
              (list (list src-sym src-form)
                    (list tile-sym tile-form)
                    ;; Endeavour 186: the identity is converted to the tile's element type.
                    (list ident-sym (list (intern "%ELEMENT-OF-CAST" cl-pkg) tile-sym identity-form)))
              (loop for i from 0 below n
                    for o-sym in origin-syms
                    collect (list o-sym (list to-ulong-sym (nth i origin-list))))
              (loop for i from 0 below n
                    for te-sym in tile-extent-syms
                    collect (list te-sym (list aref-sym (list extents-tilde-sym tile-sym) i)))
              (loop for i from 0 below n
                    for ge-sym in global-extent-syms
                    collect (list ge-sym (list aref-sym (list extents-tilde-sym src-sym) i)))
              (loop for i from 0 below n
                    for lid-sym in lid-syms
                    collect (list lid-sym (list get-local-id-sym i)))
              (loop for i from 0 below n
                    for lws-sym in lws-syms
                    collect (list lws-sym (list get-lws-sym i))))))
      (list let-sym outer-bindings
            (list progn-sym
                  loop-nest
                  (list cp-async-commit-sym))))))

;; src/analysis/control.lisp
(defun %expand-store-tile-at-form (expr location)
  "Pure expansion of (store-tile-at TILE DEST (ORIGIN...) &key transformF transpose).
   Returns a let/progn nest with (sync-workgroup) BEFORE and AFTER the
   cooperative store loop.  TransformF is applied per-element (unary)."
  (let* ((tile-form (second expr))
         (dest-form (third expr))
         (origin-list (fourth expr))
         (key-args (nthcdr 4 expr)))
    (unless (and (listp origin-list)
                 (>= (length origin-list) 1))
      (error 'crisp-compiler-error
        :message "store-tile-at: origin must be a non-empty list of coord forms"
        :source-location location))
    (let* ((transformF-form (%extract-key-arg key-args :transformF nil))
           (transpose-form (%extract-key-arg key-args :transpose nil))
           (n (length origin-list))
           (perm (%tlc-transpose-permutation n transpose-form location))
           (cl-pkg (find-package :crisp-language))
           (let-sym (intern "LET" cl-pkg))
           (progn-sym (intern "PROGN" cl-pkg))
           (when-sym (intern "WHEN" cl-pkg))
           (set-sym (intern "SET!" cl-pkg))
           (funcall-sym (intern "FUNCALL" cl-pkg))
           (aref-sym (intern "~" cl-pkg))
           (extents-tilde-sym (intern "EXTENTS~" cl-pkg))
           (get-local-id-sym (intern "GET-LOCAL-ID" cl-pkg))
           (get-lws-sym (intern "GET-LOCAL-WORK-SIZE" cl-pkg))
           (sync-workgroup-sym (intern "SYNC-WORKGROUP" cl-pkg))
           (to-ulong-sym (intern "TO-ULONG" cl-pkg))
           (plus-sym (intern "+" cl-pkg))
           (lt-sym (intern "<" cl-pkg))
           (and-sym (intern "AND" cl-pkg))
           (tile-sym (gensym "TILE"))
           (dest-sym (gensym "DEST"))
           (origin-syms (loop for i from 0 below n collect (gensym (format nil "ORIG~A" i))))
           (tile-coord-syms (loop for i from 0 below n collect (gensym (format nil "TLC~A" i))))
           (tile-extent-syms (loop for i from 0 below n collect (gensym (format nil "TE~A" i))))
           (global-extent-syms (loop for i from 0 below n collect (gensym (format nil "GE~A" i))))
           (lid-syms (loop for i from 0 below n collect (gensym (format nil "LID~A" i))))
           (lws-syms (loop for i from 0 below n collect (gensym (format nil "LWS~A" i))))
           ;; Dest coord expressions: dest[k] = origin[k] + tile-coord[perm[k]]
           (dest-coord-exprs (%tlc-source-coord-exprs n origin-syms tile-coord-syms perm plus-sym))
           (tile-aref (cons aref-sym (cons tile-sym tile-coord-syms)))
           (dest-aref (cons aref-sym (cons dest-sym dest-coord-exprs)))
           (bounds-form (%tlc-all-in-bounds-form n dest-coord-exprs
                                                 global-extent-syms lt-sym and-sym))
           ;; Value to store: transformF(tile[..]) if transformF supplied, else tile[..]
           (value-form (if transformF-form
                           (list funcall-sym transformF-form tile-aref)
                           tile-aref))
           ;; The innermost body: (when bounds (set! dest = value))
           (inner-body (list when-sym
                             bounds-form
                             (list set-sym dest-aref value-form)))
           (loop-nest (%tlc-coop-loop-skeleton n tile-sym nil tile-coord-syms
                                               tile-extent-syms lid-syms lws-syms
                                               inner-body cl-pkg))
           (outer-bindings
            (append
              (list (list tile-sym tile-form)
                    (list dest-sym dest-form))
              (loop for i from 0 below n
                    for o-sym in origin-syms
                    collect (list o-sym (list to-ulong-sym (nth i origin-list))))
              (loop for i from 0 below n
                    for te-sym in tile-extent-syms
                    collect (list te-sym (list aref-sym (list extents-tilde-sym tile-sym) i)))
              (loop for i from 0 below n
                    for ge-sym in global-extent-syms
                    collect (list ge-sym (list aref-sym (list extents-tilde-sym dest-sym) i)))
              (loop for i from 0 below n
                    for lid-sym in lid-syms
                    collect (list lid-sym (list get-local-id-sym i)))
              (loop for i from 0 below n
                    for lws-sym in lws-syms
                    collect (list lws-sym (list get-lws-sym i))))))
      (list let-sym outer-bindings
            (list progn-sym
                  (list sync-workgroup-sym) ; barrier BEFORE
                  loop-nest
                  (list sync-workgroup-sym)))))) ; barrier AFTER


;; load-tile-at / store-tile-at (and the bare load-tile / store-tile
;; that rewrite to them) contain internal (sync-workgroup) calls.  Inside a
;; thread-divergent (if / when / unless / cond) where some threads enter the
;; branch and others don't, only some threads hit the barrier — deadlock.
;;
;; The compiler tracks divergent-conditional context via the dynamic
;; defvar *in-divergent-conditional*.  Set to T inside the analyzed branches
;; of a runtime if-expression (when both branches are analyzed, i.e. the
;; condition wasn't constant-folded).  The load-tile-at / store-tile-at
;; analyzers check the flag at entry and error if set.
;;
;; if+ / when+ / unless+ are compile-time conditionals — they DCE to a single
;; branch before analysis, so no runtime divergence is introduced.

(defvar *in-divergent-conditional* nil
        "T when the analyzer is currently inside a thread-divergent if/when/unless/cond
   branch (i.e. the conditional's test was not constant-folded).  Used by the
   load-tile-at / store-tile-at analyzers to reject placement that
   would deadlock at their internal sync-workgroups.

   Compiler-generated workgroup-uniform whens (e.g. the per-dim bounds check
   that wraps tile-stride / hardware-stride :workgroup-idx bodies) use the
   internal %uniform-when form instead, whose analyzer does NOT set this flag.")

;; Endeavour 184 -- (return-from-loop).
(defvar *loop-exit-context* nil
  "Endeavour 184: what (return-from-loop) would leave, while a loop body is analysed.
   NIL    -- no enclosing dotimes-family loop: return-from-loop is refused (D3).
   :PLAIN -- dotimes or a non-+ 172 variant: return-from-loop is allowed.
   :PLUS  -- a + loop, which promises a uniform trip count: refused (D2).
   Bound by %analyze-loop-with-unroll, which every dotimes-family analyser goes through.")

(defvar *in-early-exit-loop* nil
  "Endeavour 184 D4: T while analysing the body of a loop that can exit early, or anything nested in
   one.  A barrier there is refused: a thread that has left never reaches a later iteration's barrier.")

(defvar *in-warp-spec-block* nil
        "Endeavor 139 (Chapter 3), decision B: T when analyzing the body of a
   with-warp-specialization role block.  Such a block is warp-DIVERGENT (different warps run
   different roles), which sets *in-divergent-conditional* — but a :block (TMA) load-tile there is
   SAFE: it is leader-issued and mbarrier-tracked, with no workgroup collective to deadlock.  So
   %tlc-check-not-divergent relaxes when this is set.  A workgroup collective (sync-workgroup, a
   cooperative :linear load) inside a role block WOULD deadlock and is rejected separately.")

;;; Endeavour 194 -- the two-level scope rules.  State and lattice: analysis/core.lisp.

(defun %194-lane-index-form-p (form)
  "Endeavour 194: T when the SOURCE FORM is the local thread index, possibly cast, or a variable already
   known to hold it (*194-lane-index-names*)."
  (cl:cond
    ((symbolp form) (and form (member form *194-lane-index-names*) t))
    ((not (consp form)) nil)
    (t (let ((h (and (symbolp (car form)) (symbol-name (car form)))))
         (cl:cond ((null h) nil)
                  ((string= h "GET-LOCAL-LINEAR-ID") (null (cdr form)))
                  ((string= h "GET-LOCAL-ID") (equal (cdr form) '(0)))
                  ((member h '("TO-ULONG" "TO-UINT" "TO-LONG" "TO-INT") :test #'string=)
                   (and (= (length form) 2) (%194-lane-index-form-p (second form))))
                  (t nil))))))

(defun %194-call-in-scope (uniformity reason thunk)
  "Endeavour 194: calls THUNK to analyse code governed by a condition / bound / exit of UNIFORMITY.
     :uniform      -- every thread arrives together: nothing changes.
     :warp-uniform -- whole warps arrive together: barriers are refused (*in-divergent-conditional*),
                      warp collectives stay legal.
     otherwise     -- lanes may split: both are refused (*in-lane-divergent* too).
   REASON (:conditional or :loop-bound) only picks the refusal message.  Also lowers *194-loop-level*
   (the level a return-from-loop inside records) and bumps *divergent-scope-depth* (set! taint) for a
   lane-divergent scope, as the conditional and loop analysers always did."
  (let* ((level (%194-level uniformity))
         (*194-divergence-reason* (cl:cond ((eq level :uniform) *194-divergence-reason*)
                                           (*in-divergent-conditional* *194-divergence-reason*)
                                           ((eq level :warp-uniform) :warp-conditional)
                                           (t reason)))
         (*in-divergent-conditional* (or *in-divergent-conditional* (not (eq level :uniform))))
         (*in-lane-divergent* (or *in-lane-divergent* (eq level :divergent)))
         (*divergent-scope-depth* (if (eq level :divergent)
                                      (1+ *divergent-scope-depth*)
                                      *divergent-scope-depth*))
         (*194-loop-level* (%194-meet *194-loop-level* level)))
    (funcall thunk)))

(defun %194-note (kind name location &optional nested)
  "Endeavour 194: records that a barrier (KIND :barrier) or warp collective (:collective) named NAME was
   analysed at LOCATION -- into the innermost loop, which judges it against its exits when it ends, and
   into the summary of the function being compiled, which its call sites are checked against.  NESTED
   (a call: the callee may loop) marks it for the SPIR-V rule in %194-judge-loop."
  (when *194-loop*
    (push (list kind name location nested) (%194-loop-record-events *194-loop*)))
  (when *194-fn-summary*
    (if (eq kind :barrier)
        (unless (%194-fn-summary-barrier *194-fn-summary*)
          (setf (%194-fn-summary-barrier *194-fn-summary*) name))
        (unless (%194-fn-summary-collective *194-fn-summary*)
          (setf (%194-fn-summary-collective *194-fn-summary*) name)))))

(defun %194-barrier-refusal (name-str scope-word location)
  "Endeavour 194: the error for a barrier NAME-STR (every thread of the SCOPE-WORD must reach it) in code
   only some threads reach.  The :conditional wording is the original one (specs pin its phrases)."
  (error 'crisp-compiler-error
    :message
    (cl:case *194-divergence-reason*
      (:warp-conditional
       (format nil "~a cannot appear inside a branch that only some WARPS take.  It is a barrier every thread of the ~a must reach, and the condition here is only warp-uniform (to-warp-uniform, warp-id, reduce-warp, or a value set inside such a branch): the warps that skip it never arrive, so the ones that enter wait forever.  Use a workgroup-uniform condition (to-workgroup-uniform, get-workgroup-id, a kernel argument) -- or move the barrier out of the branch."
               name-str scope-word))
      (:loop-bound
       (format nil "~a cannot appear inside a loop whose trip count is not uniform across the ~a.  It is a barrier every thread of the ~a must reach on every iteration: a thread that runs fewer iterations stops arriving, so the others wait forever.  Make the bound uniform (to-workgroup-uniform, or (declare (uniform ...)) if it already is) and use dotimes+, or move the barrier out of the loop."
               name-str scope-word scope-word))
      (t
       (format nil "~a cannot appear inside a thread-divergent conditional (if / when / unless / cond).  It is a barrier every thread of the ~a must reach: threads that skip the branch never arrive, so the threads that enter it wait forever.  (sync-wait ends in a sync-workgroup, so it is refused here too.)  Compile-time conditionals (if+ / when+ / unless+) are safe, and so is a condition every thread of the ~a evaluates the same way (e.g. one based on get-workgroup-id, not get-local-id).  A mem-fence, which waits for no one, may appear here."
               name-str scope-word scope-word)))
    :source-location location))

(defun %194-collective-refusal (name location)
  "Endeavour 194: the error for warp collective NAME in code that only some lanes of a warp reach."
  (error 'crisp-compiler-error
    :message (format nil "~a is a warp collective and cannot appear ~a: the lanes that arrive would be asking for data from lanes that never will. Shuffle in every lane UNCONDITIONALLY and gate only what you do with the result, or use a uniform condition (if+ / when+ / unless+, a warp-uniform one such as to-warp-uniform, or one based on get-workgroup-id rather than get-local-id)"
                     name
                     (if (eq *194-divergence-reason* :loop-bound)
                         "inside a loop whose trip count differs between the lanes of a warp"
                         "inside a thread-divergent conditional (if / when / unless / cond)"))
    :source-location location))

(defun %194-judge-loop (record)
  "Endeavour 194: judges a finished loop's barriers and collectives against its exits (184 D4, made
   two-level).  The exit level is the lowest of the loop's return-from-loop levels (:uniform when it has
   none).
     A warp collective is refused only for a lane-divergent exit: a warp-uniform exit lets whole warps
     leave together, so every lane still inside has all of its warp (F1).
     On any target but PTX (SPIR-V, or :generic IR that may become SPIR-V) a collective in a NESTED loop
     (or behind a call) is refused even so: BMG mis-executes it (BUG 141, decision D-194-7).
     A BARRIER is refused for ANY exit, as 184 D4 had it.  A workgroup-uniform exit would be safe by the
     execution model, but BMG mis-executes a barrier in any loop holding a return-from-loop -- even one
     never taken (BUG 141) -- so the relaxation stops at collectives (decision D-194-6).
   Afterwards each variable the loop set! is lowered to the exit level: threads that left early hold an
   older value."
  (let* ((exits (%194-loop-record-exits record))
         (level (reduce #'%194-meet exits :initial-value :uniform)))
    (when exits
      (dolist (ev (reverse (%194-loop-record-events record)))
        (destructuring-bind (kind name loc nested) ev
          (cl:cond
            ((eq kind :barrier)
             (error 'crisp-compiler-error
               :message (format nil "~a cannot appear inside a loop that can exit early (one containing return-from-loop).  A thread that has left the loop never reaches this barrier on a later iteration, so the threads still inside wait for it forever.  ~a  Move the barrier out of the loop, or end the loop by its bound instead of by return-from-loop."
                                name
                                (cl:case level
                                  (:warp-uniform "Here an exit is warp-uniform: whole warps leave together, which keeps a warp collective legal but not a barrier.")
                                  (:uniform "Here every exit is workgroup-uniform, which the execution model allows -- but BMG mis-executes a barrier in a loop holding any return-from-loop (BUG 141), so Crisp refuses it.")
                                  (t "")))
               :source-location loc))
            ((and nested (not (eq *target-backend* :ptx)))
             (error 'crisp-compiler-error
               :message (format nil "~a is a warp collective inside a nested loop (or a called function) within a loop that can exit early.  The execution model allows it for a warp-uniform exit, but on SPIR-V BMG mis-executes it -- lanes see stale partners (BUG 141) -- so Crisp refuses it there.  Keep the collective directly in the early-exit loop's body (a flat shuffle is fine), do the reduction before or after the loop, or end the loop by its bound."
                                name)
               :source-location loc))
            ((eq level :divergent)
             (error 'crisp-compiler-error
               :message (format nil "~a is a warp collective and cannot appear inside a loop that can exit early on a per-lane condition: a lane that has left never reaches it on a later iteration, so the lanes still inside would ask for data from lanes that never will.  Make the exit condition warp-uniform (to-warp-uniform, or a reduce-warp result) -- whole warps then leave together -- or end the loop by its bound."
                                name)
               :source-location loc))))))
    (unless (eq level :uniform)
      (dolist (pd (%194-loop-record-sets record))
        (let ((u (parameter-def-uniformity pd)))
          (cl:cond ((eq level :divergent)
                    (setf (parameter-def-uniformity pd) :divergent))
                   ((eq u :uniform)
                    (setf (parameter-def-uniformity pd) :warp-uniform))))))
    level))


(defun analyze-%uniform-if-impl (expr env context location)
  "Internal-use: structurally identical to analyze-if-expression-impl but
   does NOT bind *in-divergent-conditional* on the two-branch path.  Use
   only from compiler-generated forms whose conditions are guaranteed
   workgroup-uniform."
  (let* ((raw-cond-node (analyze-expression (second expr) env context (append location '(1))))
         (cond-node (try-constant-fold raw-cond-node)))
    (when (typep cond-node 'semantic-literal)
          (let ((val (semantic-literal-value cond-node)))
            (if (or (null val) (and (integerp val) (= val 0)))
                (if (fourth expr)
                    (return-from analyze-%uniform-if-impl (analyze-expression (fourth expr) env context (append location '(3))))
                    (return-from analyze-%uniform-if-impl (make-semantic-literal :value-type 'int :value 0 :source-location location)))
                (return-from analyze-%uniform-if-impl (analyze-expression (third expr) env context (append location '(2)))))))
    ;; Two-branch path — NO flag binding (caller asserts workgroup-uniform).
    (let* ((then-node (analyze-expression (third expr) env context (append location '(2))))
           (else-node (if (fourth expr) (analyze-expression (fourth expr) env context (append location '(3))) nil)))
      (multiple-value-bind (unified-type final-then final-else)
          (ensure-branch-compatibility then-node else-node location)
        (make-semantic-if :type unified-type
                          :condition-node cond-node
                          :then-node final-then
                          :else-node final-else
                          :source-location location)))))


(defun analyze-%uniform-when-expression (expr env context location)
  "Internal: like when, but workgroup-uniform — does not set
   *in-divergent-conditional*.  Used by compiler-generated stride bounds-
   checks; not exposed to user code."
  (let ((cond (second expr))
        (body (cons 'progn (cddr expr))))
    (analyze-%uniform-if-impl `(if ,cond ,body) env context location)))


(defun %tlc-check-not-divergent (op-name location)
  "Signals a clear compile error if (op-name) appears inside a thread-divergent
   conditional.  Call from load-tile-at / store-tile-at analyzers.
   NOTE (Endeavor 139): a with-warp-specialization role block ALSO sets *in-divergent-conditional*,
   but its callers gate this on (not *in-warp-spec-block*) and apply the mode-aware
   %warp-spec-check-block-only instead — a :block load there is leader-issued and safe.
   Endeavour 194: the internal sync-workgroup is recorded (%194-note) for loop exits and call sites."
  (%194-note :barrier op-name location)
  (when *in-divergent-conditional*
        (error 'crisp-compiler-error
          :message (format nil
                       "~A cannot appear inside a thread-divergent conditional (if / when / unless / cond).  It contains an internal sync-workgroup that would deadlock when only some threads enter the branch.  Compile-time conditionals (if+ / when+ / unless+) are safe.  If you need a guarded copy, use a non-divergent condition (e.g. one based on get-workgroup-id, not get-local-id) or restructure the kernel."
                     op-name)
          :source-location location)))

(defun %shuffle-check-not-divergent (op-name location)
  "Endeavour 173, D6: a shuffle is a warp collective and every lane must reach it.

   Endeavour 194: the test is *in-lane-divergent* -- whether LANES of one warp may have split.  A
   branch whole warps take or skip (a warp-uniform condition, or an Endeavour 139 role block, which used
   to be a special case here) leaves every warp converged, so the shuffle is legal there.  The
   collective is also recorded (%194-note) for the enclosing loop's exits and for call sites."
  (%194-note :collective op-name location)
  (when *in-lane-divergent*
    (%194-collective-refusal op-name location)))

;;; Endeavour 173 — `let*` is not a Crisp form.
;;;
;;; Crisp's LET is ALREADY SEQUENTIAL and destructures multiple values, so `let*` adds nothing.
;;; :crisp-language deliberately does not import let/let* from CL, so `let*` in Crisp source is
;;; MINTED as a fresh symbol -- yet register-mma-analyzers aliased it onto the LET analyzer, so it
;;; compiled forward and emitted byte-identical SPIR-V.
;;;
;;; Only the expression analyzer knew.  The uniformity pre-pass matches the operator name "LET"
;;; exactly (%uni-analyze-let's caller, src/analysis/core.lisp), and the AD walk runs before
;;; semantic analysis and knows only `let`.  So `let*` worked until someone added --differentiate,
;;; then failed with "Function SET! is not differentiable" -- blaming an operator that
;;; differentiates fine.  Forward-legal / backward-fatal / blames a bystander is worse than
;;; refused, so: refused.  See BUG 069.
;;;
;;; The registration lives in register-mma-analyzers (src/mma.lisp), which is the site that
;;; interns "LET*" into :crisp-language -- and that intern is what mints the very symbol the Crisp
;;; reader later reuses for user source.  common-lisp::LET* stays pointed at analyze-let-expression
;;; by register-control-analyzers below: no lowering generates a crisp-language LET* form (the
;;; tile/stride lowerings all intern "LET"), and leaving the CL spelling alone keeps this surgical.

(defun %analyze-let-star-rejected (expr env context location)
  "Signals a clear error for `let*`, which is not a Crisp form.  Crisp's LET is already
   sequential (later bindings see earlier ones) and destructures multiple values, so LET*
   is redundant; it was previously aliased onto LET in the expression analyzer only, which
   made it compile forward and fail under --differentiate naming an unrelated operator."
  (declare (ignore expr env context))
  (error 'crisp-compiler-error
         :message "Crisp has no LET*. Use LET — Crisp's LET is already sequential, so later bindings may refer to earlier ones"
         :source-location location))



(defun %warp-spec-check-sync (builtin-kw name-str location)
  "Endeavor 139 (decision B): the sync/fence builtins inside a role block.  A workgroup collective
   (sync-workgroup, sync-cluster) DEADLOCKS -- only one role's warps reach it -- so it is forbidden;
   warp-scoped ops (sync-warp, mem-fence) are fine.  Outside a warp-spec block, a BARRIER inside a
   thread-divergent conditional is refused.

   Endeavour 183 (BUG 082): a FENCE (mem-fence, mem-fence-workgroup) is exempt.  It orders the calling
   thread's own memory accesses and waits for no one, so there is nothing to deadlock.

   Endeavour 194: two levels.  sync-warp needs only its WARP converged (*in-lane-divergent*); a
   workgroup barrier needs the whole WORKGROUP (*in-divergent-conditional*, which a warp-uniform
   condition or a non-uniform loop bound now sets too).  A barrier inside a loop that can exit early is
   no longer refused HERE: it is recorded (%194-note) and judged when the loop ends, against the
   uniformity of the loop's exits (%194-judge-loop)."
  (cl:cond
    ((member builtin-kw '(:mem-fence :mem-fence-workgroup)) nil)
    ((eq builtin-kw :sync-warp)
     (%194-note :collective name-str location)
     (when *in-lane-divergent*
       (%194-collective-refusal name-str location)))
    (*in-warp-spec-block*
     (%194-note :barrier name-str location)
     (when (member builtin-kw '(:sync-workgroup :sync-cluster))
       (error 'crisp-compiler-error
         :message (format nil "~a cannot appear inside a with-warp-specialization role block — it is a COLLECTIVE and only one role's warps reach it, so it deadlocks.  Synchronize the producer and consumer through the barrier rings (await / signal) instead; sync-warp is fine for intra-warp ordering." name-str)
         :source-location location)))
    (t
     (%194-note :barrier name-str location)
     (when *in-divergent-conditional*
       (%194-barrier-refusal name-str
                             (if (eq builtin-kw :sync-cluster) "cluster" "workgroup")
                             location)))))


(defun %warp-spec-check-block-only (op-name mode location)
  "Endeavor 139 (decision B): inside a with-warp-specialization role block, only a :block (TMA,
   leader-issued) tile op is safe.  A synchronous (no-barrier) or :linear tile op is a WORKGROUP
   COLLECTIVE — its cooperative copy has all threads participate — so with only one role's warps
   present it deadlocks.  MODE is the resolved barrier :mode, or NIL for a synchronous op."
  (when (and *in-warp-spec-block* (not (eq mode :block)))
    (error 'crisp-compiler-error
      :message (format nil
                   "~A inside a with-warp-specialization role block must use a :block barrier — a ~A tile op is a workgroup-collective cooperative copy that deadlocks when only some warps run the block.  Stage with (make-async-barrier[-ring] :mode :block) on the producer; for the consumer's write-back use per-thread stores or a warp-scoped path (there is no :block store yet)."
                   op-name (if mode (string-downcase (symbol-name mode)) "synchronous"))
      :source-location location)))

(defun analyze-%element-of-cast-expression (expr env context location)
  "Endeavour 186 (BUG 059 fallout): (%element-of-cast TILE VALUE) analyses as (to ELEM VALUE), ELEM
   being TILE's element type.  Internal: emitted by the load-tile-at expansions for the identity.

   The out-of-bounds fill is an element store, (set! (~ tile ..) ident), and an element holds
   exactly its own type.  The default identity was the int literal 0: harmless bits for a float
   tile, but a 4-byte store into each 2-byte slot of a half/bfloat16 tile and half of each 8-byte
   slot of a double tile.  The identity is a FILL VALUE named by the op, not a value the user
   computes, so converting it is the op's own semantics rather than an implicit cast.

   TILE is the expansion's let-bound gensym, so analysing it is a pure variable read, whatever
   the user's destination form was (a symbol, a ring-get, ...).  When no element type can be
   found VALUE is analysed unchanged, and the element-store check reports any mismatch."
  (destructuring-bind (tile value) (rest expr)
    (let* ((tile-node (analyze-expression tile env context (append location '(1))))
           (elem (get-array-element-type (semantic-node-type tile-node))))
      (log:debug "186: %element-of-cast ~s: element type ~s" value elem)
      (analyze-expression (if elem
                              (list (intern "TO" (find-package :crisp-language)) elem value)
                              value)
                          env context location))))

;;;; ----------------------------------------------------------------------
;;;; Endeavour 192 (cache hints) -- tile operations take their hint from the TYPE; a per-operation :cache is refused
;;;; See tests/spec/192-cache-hints/cache-hints.md.
;;;; ----------------------------------------------------------------------

;; src/analysis/control.lisp
(defun %refuse-per-operation-cache (op-name key-args location)
  "Endeavour 192.  Signal a crisp-compiler-error when KEY-ARGS (a keyword plist) carries :cache."
  (loop for (k nil) on key-args by #'cddr
        when (and k (symbolp k) (string-equal (symbol-name k) "CACHE"))
          do (error 'crisp-compiler-error
                    :message (format nil "~a: per-operation :cache is not supported -- declare :cache on the tensor's TYPE (e.g. (vector float :address-space :global ... :cache :streaming)); every tile operation honours the type's hint."
                                     op-name)
                    :source-location location)))

;;;; ----------------------------------------------------------------------
;;;; Endeavour 196 -- the Ampere cp.async load-tile, vectorized (16-byte chunks)
;;;; See tests/spec/196-matmul-contest/matmul-contest.md.
;;;; ----------------------------------------------------------------------

(defun %196-expand-async-load-tile-vec-form (expr location vec &optional static-dims)
  "Endeavour 196.  Like %expand-async-load-tile-at-form, but the LAST tile dimension is walked in
   chunks of VEC elements (VEC x element-size = 16 bytes), each chunk one (%cp-async-copy-elem tile src 16).

   A uniform run-time test VOK picks the vector nest or the original per-element nest:
     - source and tile have stride 1 in the last dimension,
     - every other source / tile stride is a multiple of VEC,
     - the origin's last coordinate is a multiple of VEC.
   Each thread's chunk starts at a multiple of VEC within the tile, so together these make every
   chunk 16-byte aligned on both sides -- ASSUMING the tensors' base addresses (pointer + offsets)
   are 16-byte aligned, which no Crisp form can test (D-196-8).

   A chunk that is not wholly inside the tile and the source is copied element by element, with the
   identity for out-of-bounds elements -- the same contract as the scalar path.

   Thread mapping (like the scalar nest): dims 0..n-2 stride by the local work size, the last dim
   strides by VEC x its local work size, thread lid starting at lid x VEC.

   STATIC-DIMS, when the tile's shape is a compile-time literal (a make-scratch-matrix / -ring binding),
   replaces the run-time extents~ reads: the chunk walk divides and takes remainders by the tile
   extents, and a 64-bit divide by a VARIABLE costs dozens of instructions per chunk, where a divide by
   a literal power of two is a shift.  (A100: the flattened walk on run-time extents made the 1-warp
   kernel 6.8 -> 9.6 ms.)"
  (let* ((src-form (second expr))
         (tile-form (third expr))
         (origin-list (fourth expr))
         (key-args (nthcdr 4 expr))
         (identity-form (%extract-key-arg key-args :identity 0))
         (n (length origin-list))
         (last (1- n))
         (cl (find-package :crisp-language))
         (s (lambda (name) (intern name cl)))
         (src (gensym "SRC")) (tile (gensym "TILE")) (ident (gensym "IDENT")) (vok (gensym "VOK"))
         (orig (loop for i below n collect (gensym (format nil "ORIG~A" i))))
         (tc   (loop for i below n collect (gensym (format nil "TLC~A" i))))
         (te   (loop for i below n collect (gensym (format nil "TE~A" i))))
         (ge   (loop for i below n collect (gensym (format nil "GE~A" i))))
         (lid  (loop for i below n collect (gensym (format nil "LID~A" i))))
         (lws  (loop for i below n collect (gensym (format nil "LWS~A" i))))
         (uvec (list (funcall s "TO-ULONG") vec)))
    (labels ((sym (name) (funcall s name))
             (u (x) (list (sym "TO-ULONG") x))
             (stride (tensor k) (list (sym "~") (list (sym "STRIDES~") tensor) k))
             (src-coords (last-coord)
               (loop for k below n
                     collect (list (sym "+") (nth k orig) (if (= k last) last-coord (nth k tc)))))
             (tile-aref (last-coord)
               (list* (sym "~") tile (loop for k below n collect (if (= k last) last-coord (nth k tc)))))
             (src-aref (last-coord) (list* (sym "~") src (src-coords last-coord)))
             (in-bounds (last-coord)
               (%tlc-all-in-bounds-form n (src-coords last-coord) ge (sym "<") (sym "AND")))
             (one-elem (last-coord)
               ;; per-element: async when in bounds (sync for <4-byte elements), identity otherwise
               (list (sym "IF") (in-bounds last-coord)
                     (list (sym "%CP-ASYNC-COPY-ELEM") (tile-aref last-coord) (src-aref last-coord))
                     (list (sym "SET!") (tile-aref last-coord) ident))))
      (let* ((tcl (nth last tc)) (tel (nth last te))
             (chunk-end (list (sym "+") tcl uvec))
             (whole-chunk-ok
               (list (sym "AND")
                     (list (sym "<=") chunk-end tel)
                     (%tlc-all-in-bounds-form
                      n (src-coords (list (sym "+") tcl (u (1- vec)))) ge (sym "<") (sym "AND"))))
             (chunk
               (list (sym "IF") whole-chunk-ok
                     (list (sym "%CP-ASYNC-COPY-ELEM") (tile-aref tcl) (src-aref tcl) 16)
                     (cons (sym "PROGN")
                           (loop for j below vec
                                 for cj = (if (zerop j) tcl (list (sym "+") tcl (u j)))
                                 collect (list (sym "WHEN") (list (sym "<") cj tel) (one-elem cj))))))
             ;; FLATTENED chunk walk: every thread of the workgroup takes chunks q = LIN, LIN+NT, ...
             ;; over all TE0 x .. x TE(n-2) x NCH chunks, row-major, so consecutive threads take
             ;; consecutive 16-byte chunks of a row (coalesced) and no thread idles because a tile
             ;; dimension is shorter than the workgroup (a 16-row B slice under 128 threads).
             (nch (gensym "NCH")) (tot (gensym "TOT")) (lin (gensym "LIN")) (nt (gensym "NT"))
             (qb (gensym "QB")) (q (gensym "Q"))
             (rests (loop for k below n collect (gensym "R")))
             (mul (lambda (forms) (reduce (lambda (x y) (list (sym "*") x y)) forms)))
             (decomp-bindings
               (append
                (list (list tcl (list (sym "*") (list (sym "REM") q nch) uvec)))
                (when (> n 1)
                  (list (list (nth (- n 2) rests) (list (sym "/") q nch))))
                (loop for k from (- n 2) downto 0
                      append (list (list (nth k tc) (list (sym "REM") (nth k rests) (nth k te))))
                      when (> k 0)
                        append (list (list (nth (1- k) rests) (list (sym "/") (nth k rests) (nth k te)))))))
             (vec-nest
               (list (sym "LET")
                     (list (list nch (list (sym "/") (list (sym "+") tel (u (1- vec))) uvec))
                           (list lin (u (list (sym "GET-LOCAL-LINEAR-ID"))))
                           (list nt (funcall mul lws))
                           (list tot (funcall mul (append (butlast te) (list nch)))))
                     (list (sym "DOTIMES") (list qb tot nt)
                           (list (sym "LET") (list (list q (list (sym "+") qb lin)))
                                 (list (sym "WHEN") (list (sym "<") q tot)
                                       (list (sym "LET") decomp-bindings chunk))))))
             (scalar-nest (%tlc-coop-loop-skeleton n tile nil tc te lid lws (one-elem tcl) cl))
             (vok-form
               (cons (sym "AND")
                     (append
                      (list (list (sym "=") (stride src last) (u 1))
                            (list (sym "=") (stride tile last) (u 1))
                            (list (sym "=") (list (sym "REM") (nth last orig) uvec) (u 0)))
                      (loop for k below last
                            append (list (list (sym "=") (list (sym "REM") (stride src k) uvec) (u 0))
                                         (list (sym "=") (list (sym "REM") (stride tile k) uvec) (u 0)))))))
             (bindings
               (append
                (list (list src src-form)
                      (list tile tile-form)
                      (list ident (list (sym "%ELEMENT-OF-CAST") tile identity-form)))
                (loop for i below n collect (list (nth i orig) (u (nth i origin-list))))
                (loop for i below n collect (list (nth i te)
                                                  (if static-dims
                                                      (u (nth i static-dims))
                                                      (list (sym "~") (list (sym "EXTENTS~") tile) i))))
                (loop for i below n collect (list (nth i ge) (list (sym "~") (list (sym "EXTENTS~") src) i)))
                (loop for i below n collect (list (nth i lid) (list (sym "GET-LOCAL-ID") i)))
                (loop for i below n collect (list (nth i lws) (list (sym "GET-LOCAL-WORK-SIZE") i))))))
        (declare (ignorable location))
        (log:debug "196 vectorized load-tile: n=~a vec=~a" n vec)
        (list (sym "LET") bindings
              (list (sym "LET") (list (list vok vok-form))
                    (list (sym "PROGN")
                          (list (sym "IF") vok vec-nest scalar-nest)
                          (list (sym "%CP-ASYNC-COMMIT")))))))))

(defun %196-static-tile-dims (tile-form rank)
  "Endeavour 196.  The compile-time (ROWS COLS) of TILE-FORM -- a scratch-matrix binding or a ring-get of
   a scratch-matrix ring -- from *mma-scratch-tile-dims* (published by the enclosing LET), or NIL."
  (let* ((sym (cond ((symbolp tile-form) tile-form)
                    ((and (consp tile-form) (symbolp (first tile-form))
                          (string= (symbol-name (first tile-form)) "RING-GET")
                          (symbolp (second tile-form)))
                     (second tile-form))))
         (dims (and sym (cdr (assoc sym *mma-scratch-tile-dims*)))))
    (and dims (= (length dims) rank) (every #'integerp dims) dims)))

(defun %196-cp-async-vec-width (tile-form env context location)
  "Endeavour 196.  Elements per 16-byte cp.async chunk for TILE-FORM's element type (8 for half /
   bfloat16, 4 for float / int, 2 for double / long, 16 for char), or NIL when the element type is
   unknown.  Analysing TILE-FORM here is a pure read: it is a variable or a ring-get."
  (let* ((node (analyze-expression tile-form env context location))
         (elem (get-array-element-type (semantic-node-type node))))
    (case elem
      ((char uchar) 16)
      ((short ushort half bfloat16) 8)
      ((int uint float) 4)
      ((long ulong double) 2)
      (t nil))))

;;;; ----------------------------------------------------------------------
;;;; Endeavour 217 F-217-2 -- a count-correct cp.async ring await
;;;; See tests/spec/217-swizzle/swizzle.md (F-217-2).
;;;; ----------------------------------------------------------------------

(defvar *217-count-await* t
  "F-217-2.  T: a :linear ring's await waits for the groups actually committed (count-correct).  NIL: the
   old static cp.async.wait_group (ring-count - 1) x arrivals -- kept only so a twin build can price it.")

(defvar *217-commit-ring* nil
  "F-217-2.  Bound by analyze-load-tile-at-expression to the barrier RING symbol of a :linear ring load on
   PTX while its expansion is analyzed; analyze-%cp-async-commit-expression tags its commit with it.")

(defvar *217-commit-ring-of* (make-hash-table :test 'eq :weakness :key)
  "F-217-2.  semantic-cp-async-commit node -> the barrier ring symbol whose stage it closes.")

(defvar *217-await-ring-of* (make-hash-table :test 'eq :weakness :key)
  "F-217-2.  semantic-nvvm-cp-async-wait node -> (RING-SYMBOL ARRIVALS DEPTH) for a :linear ring await.")

(defun analyze-load-tile-at-expression-base (expr env context location)
  "Analyzer for (load-tile-at SRC TILE (ORIGIN...) &key (identity 0) transpose barrier).
   Rejects placement inside a thread-divergent conditional. If :barrier is provided
   and target is :ptx, emits semantic-nvvm-cp-async-tile-copy. Otherwise, delegates
   codegen via %expand-load-tile-at-form.
   Endeavour 192: a per-operation :cache key is refused (the hint comes from the tensor's type).
   Endeavour 196: a :linear barrier on PTX without :transpose takes the VECTORIZED cp.async nest
   (%196-expand-async-load-tile-vec-form, 16-byte chunks); with :transpose the per-element one.

   F-217-2: analyze-load-tile-at-expression (below) marks a :linear ring load's commit."
  ;; Endeavour 192: the cache hint comes from the tensor's type; a per-operation :cache is refused.
  (%refuse-per-operation-cache "load-tile-at" (nthcdr 4 expr) location)
  ;; Endeavor 139: inside a warp-spec block, %warp-spec-check-block-only (after mode resolution)
  ;; governs instead of the thread-divergent check.
  (unless *in-warp-spec-block* (%tlc-check-not-divergent "load-tile-at" location))
  (%tlc-check-elem-match (second expr) (third expr) env "load-tile-at" location)
  (let* ((key-args (nthcdr 4 expr))
         (barrier-form (%extract-key-arg key-args :barrier nil)))
    (when (and (getf key-args :barrier) (getf key-args :transformF))
       (error 'crisp-compiler-error :message "Cannot use :barrier and :transformF together" :source-location location))
    ;; Endeavor 137: the barrier's :mode (looked up via its binding) picks the lowering.
    (let ((mode (and barrier-form (async-barrier-mode-of barrier-form))))
      (%warp-spec-check-block-only "load-tile" mode location)
      (cond
        ;; :block on PTX (Chapter 1.5, Phase 2) — NVIDIA TMA: one bulk descriptor-driven copy
        ;; (cp.async.bulk.tensor...mbarrier::complete_tx::bytes) issued by an elected leader,
        ;; tracked by the barrier's SLM mbarrier.  Arch (sm_90+) already gated at barrier parse.
        ((and barrier-form (eq mode :block) (eq *target-backend* :ptx))
         (%analyze-nvvm-tma-load-tile-at expr env context location))
        ;; :block on any other target (the GENERIC compile-check pass; SPV is rejected at
        ;; barrier parse) — fall to the sync staging so the kernel still compiles + runs
        ;; correctly (just not block-optimized).
        ((and barrier-form (eq mode :block))
         (analyze-expression (%expand-load-tile-at-form expr location)
                             env context location))
        ((and barrier-form (eq mode :linear) (eq *target-backend* :ptx))
         ;; Endeavor 136 (Chapter 1): cooperative cp.async copy + commit_group.
         ;; Endeavour 196: vectorized (16-byte chunks) unless :transpose reorders the walk.
         (let ((vec (and (null (%extract-key-arg key-args :transpose nil))
                         (%196-cp-async-vec-width (third expr) env context (append location '(2))))))
           (log:debug "196 load-tile-at :linear PTX: vec=~a" vec)
           (analyze-expression (if vec
                                   (%196-expand-async-load-tile-vec-form
                                    expr location vec (%196-static-tile-dims (third expr) (length (fourth expr))))
                                   (%expand-async-load-tile-at-form expr location))
                               env context location)))
        ((and barrier-form (eq mode :linear) (eq *target-backend* :spirv)
              (<= (length (fourth expr)) 2))
         ;; Endeavor 136 (Chapter 1, SPV): 1D -> one OpGroupAsyncCopy; 2D -> per-row.
         (analyze-expression (%expand-spirv-async-load-tile-at-form expr location)
                             env context location))
        (t
         (analyze-expression (%expand-load-tile-at-form expr location)
                             env context location))))))

(defun analyze-load-tile-at-expression (expr env context location)
  "F-217-2 wrapper: a load-tile-at whose :barrier is (ring-get RING i) on a :linear ring, on PTX, binds
   *217-commit-ring* to RING while the original analyzes it, so the cp.async commit its expansion ends with
   is counted against RING (see analyze-%cp-async-commit-expression)."
  (let* ((barrier-form (%extract-key-arg (nthcdr 4 expr) :barrier nil))
         (ring (and barrier-form
                    (eq *target-backend* :ptx)
                    (%barrier-ring-form-p barrier-form)
                    (eq (async-barrier-mode-of barrier-form) :linear)
                    (%barrier-ring-form-p barrier-form))))
    (when ring
      (log:debug "F-217-2: load-tile-at into :linear ring ~S -- its commit is counted" ring))
    (let ((*217-commit-ring* ring))
      (analyze-load-tile-at-expression-base expr env context location))))

;;; Endeavour 152: this function was an OVERLAY WRAPPER around the original definition,
;;; captured with (fdefinition ...) at load time.  That trick cannot survive the move into
;;; src -- the capture would find the wrapper itself.  The original body is preserved
;;; verbatim as %analyze-nvvm-tma-load-tile-at-base, and the wrapper below calls it directly.



(defun %analyze-nvvm-tma-load-tile-at-base (expr env context location)
  "Endeavor 137 (Chapter 1.5, Phase 2) — analyze (load-tile-at SRC TILE (ORIGIN...) :barrier BAR)
   for a NVIDIA :block barrier into a semantic-nvvm-tma-tile-copy.  Codegen emits one bulk
   cp.async.bulk.tensor copy issued by an elected leader, tracked by BAR's mbarrier.  We build
   the dest/source as aref-at-base forms so codegen can reuse the aref element-address machinery
   for the SLM tile base (addrspace 3) and the source tensor base (addrspace 1, the STAND-IN
   tensormap pointer).  The ORIGIN coords become the TMA {x,y} tile-box operands (element units).

   Endeavour 159: 16-bit element types are accepted.  ELEM-BYTES feeds only the
   mbarrier.arrive.expect_tx byte count; the copy is descriptor-driven cp.async.bulk.tensor,
   whose tensormap encodes f16/bf16 directly.  See the header above for why the cp.async sibling
   site keeps its 4/8-byte restriction -- there it is a hardware limit, not a table omission."
  (let* ((src-form     (second expr))
         (tile-form    (third expr))
         (origin-list  (fourth expr))
         (key-args     (nthcdr 4 expr))
         (barrier-form (%extract-key-arg key-args :barrier nil))
         (cl-pkg       (find-package :crisp-language))
         (aref-sym     (intern "~" cl-pkg))
         (length-sym   (intern "LENGTH~" cl-pkg))
         (to-ulong-sym (intern "TO-ULONG" cl-pkg))
         (rank         (length origin-list))
         (base-idx     (make-list rank :initial-element (list to-ulong-sym 0)))
         (dst-aref     (list* aref-sym tile-form base-idx))
         (src-aref     (list* aref-sym src-form base-idx))
         (dst-node     (analyze-expression dst-aref env context (append location '(1))))
         (src-node     (analyze-expression src-aref env context (append location '(2))))
         (coord-nodes  (loop for o in origin-list for i from 0
                             collect (analyze-expression o env context (append location (list 3 i)))))
         (barrier-node (analyze-expression barrier-form env context (append location '(4))))
         ;; tx byte count for mbarrier.arrive.expect_tx = (length~ TILE) * elem-bytes.
         (len-node     (analyze-expression (list length-sym tile-form) env context (append location '(5))))
         (elem-type    (semantic-node-type dst-node))
         (elem-bytes   (case (if (listp elem-type) (first elem-type) elem-type)
                         ((half bfloat16) 2)       ; Endeavour 159
                         ((int uint float) 4)
                         ((long ulong double) 8)
                         (t (if (eql (%mma-elem-bits (if (listp elem-type) (first elem-type) elem-type)) 8) 1 (error (quote crisp-compiler-error)
                              :message (format nil "load-tile :block: element type ~S needs 2, 4 or 8 bytes" elem-type)
                              :source-location location))))))
    ;; Endeavor 140 (warp-spec leader): tag the copy node when it is analyzed inside a
    ;; with-warp-specialization role block, so codegen elects laneid==0 of the producer warp
    ;; (not global tid==0) — making consumer-first warp specialization first-class and removing
    ;; the producer-first ordering constraint.
    (let ((node (make-semantic-nvvm-tma-tile-copy
                 :dst-aref-node dst-node
                 :src-aref-node src-node
                 :coord-nodes coord-nodes
                 :barrier-node barrier-node
                 :tile-length-node len-node
                 :elem-bytes elem-bytes
                 :src-name (and (symbolp src-form) src-form)
                 :type 'nil
                 :source-location location)))
      (when *in-warp-spec-block*
        (setf (gethash node *tma-copy-ws-leader*) t))
      node)))

;;;; ----------------------------------------------------------------------
;;;; Endeavour 198 -- a :128b TMA box wider than 128 bytes is issued as several boxes
;;;; See tests/spec/198-wgmma-transb/wgmma-transb.md.
;;;; ----------------------------------------------------------------------

(defvar *198-tma-copy-split* (make-hash-table :test 'eq)
  "Endeavour 198.  TMA tile-copy node -> (:count C :inner E :box-bytes B) when the copy is issued as C
   boxes E elements wide (a :128b-swizzled tile wider than 128 bytes).  Absent = one copy.")

(defun %198-elem-bytes (elem)
  "Endeavour 198.  Bytes of a TMA element type, or NIL."
  (case (if (listp elem) (first elem) elem)
    ((char uchar) 1)
    ((short ushort half bfloat16) 2)
    ((int uint float) 4)
    ((long ulong double) 8)
    (t nil)))

(defun %198-swizzle-128b-p (swizzle)
  "Endeavour 198.  True for the :128b swizzle keyword (any package)."
  (and swizzle (symbolp swizzle) (string-equal (symbol-name swizzle) "128B")))

(defun %198-tma-split (dims elem-bytes)
  "Endeavour 198.  For a :128b-swizzled TMA tile of DIMS whose innermost extent is wider than 128 bytes:
   (:count C :inner E :box-bytes B), E = 128 / ELEM-BYTES elements per box, C boxes.  NIL when no
   split is needed.  Refuses an innermost extent that is not a whole number of boxes."
  (let* ((last (car (last dims)))
         (inner (and elem-bytes (floor 128 elem-bytes))))
    (when (and inner (> (* last elem-bytes) 128))
      (unless (zerop (rem last inner))
        (error 'crisp-compiler-error
               :message (format nil "load-tile :swizzle :128b: the tile's innermost extent ~a (~a bytes) is wider than one 128-byte swizzle box, so it is loaded as boxes of ~a elements -- but ~a is not a multiple of ~a." last (* last elem-bytes) inner last inner)))
      (list :count (floor last inner)
            :inner inner
            :box-bytes (* inner elem-bytes (reduce #'* (butlast dims)))))))

(defun %198-tile-static-dims (tile-form rank context)
  "Endeavour 198.  TILE-FORM's static dims for the TMA box split: the enclosing let's published dims
   (%196-static-tile-dims), else *scratch-tile-dims* -- the table resolve-tma-descriptors narrows the
   descriptor box from, so the copy and the descriptor cannot disagree.  A ring's entry carries the
   slot count first; the last RANK dims are the tile."
  (or (%196-static-tile-dims tile-form rank)
      (let* ((sym (cond ((symbolp tile-form) tile-form)
                        ((and (consp tile-form) (symbolp (first tile-form))
                              (string= (symbol-name (first tile-form)) "RING-GET")
                              (symbolp (second tile-form)))
                         (second tile-form))))
             (fn (and context (compiler-context-current-compiling-function context)))
             (info (and sym fn (gethash (cons fn sym) *scratch-tile-dims*)))
             (dims (getf info :box-dims)))
        (and dims (>= (length dims) rank) (every #'integerp dims) (last dims rank)))))

(defun %analyze-nvvm-tma-load-tile-at-multicast (expr env context location)
  "Endeavor 152 wrapper: builds the copy node as before, then tags it as a multicast when the
   enclosing load-tile validated one.  Wrapped rather than copied -- this adds two lines to a
   45-line analyzer.

   Endeavour 198: %analyze-nvvm-tma-load-tile-at (below) tags a wide :128b load with its box split."
  (let ((node (%analyze-nvvm-tma-load-tile-at-base expr env context location)))
    (when (and node *multicast-cluster-dims*)
      (log:info "load-tile: tagging TMA copy node as multicast across ~a" *multicast-cluster-dims*)
      (setf (gethash node *tma-copy-multicast*) *multicast-cluster-dims*))
    node))

(defun %analyze-nvvm-tma-load-tile-at (expr env context location)
  "Endeavor 152 wrapper (multicast tag), plus Endeavour 198: a :128b load of a tile wider than 128
   bytes is tagged with its box split, which codegen issues as one copy per box.
   Endeavour 217: its destination must not be a swizzled tile (a compiler bug, never silent)."
  (when (%217-form-shift (third expr))
    (error 'crisp-compiler-error
           :message (format nil "Endeavour 217 internal: TMA load-tile into the swizzled tile ~a." (third expr))
           :source-location location))
  (let* ((node (%analyze-nvvm-tma-load-tile-at-multicast expr env context location))
         (tile-form (third expr))
         (swizzle (%extract-key-arg (nthcdr 4 expr) :swizzle nil)))
    (when (and node (semantic-nvvm-tma-tile-copy-p node) (%198-swizzle-128b-p swizzle))
      (let* ((rank (length (fourth expr)))
             (dims (%198-tile-static-dims tile-form rank context))
             (bytes (semantic-nvvm-tma-tile-copy-elem-bytes node)))
        (if dims
            (let ((split (%198-tma-split dims bytes)))
              (when split
                (log:info "198 load-tile ~a: ~a x ~a-element boxes (~a bytes apart)"
                          tile-form (getf split :count) (getf split :inner) (getf split :box-bytes))
                (setf (gethash node *198-tma-copy-split*) split)))
            (log:warn "198 load-tile ~a :swizzle :128b: no static tile dims, so one TMA copy is issued; if the tile is wider than 128 bytes its descriptor box will not match" tile-form))))
    node))

(defun %expand-spirv-async-load-tile-at-form (expr location)
  "Endeavor 136 (Chapter 1, SPV) — async load-tile-at via OpGroupAsyncCopy.
   Rank 1: one collective (%spirv-async-copy <tile[0]> <src[ORIGIN]> <tile-length> BAR)
   of the whole contiguous run.  Rank 2 (M x N tile from a strided source): a runtime
   (dotimes (r M) (%spirv-async-copy <tile[r,0]> <src[ORIGIN0+r,ORIGIN1]> N BAR)) — one
   OpGroupAsyncCopy PER ROW, each copying N contiguous elements, its event chained
   through the barrier's spirv.Event slot.  The matching await lowers to OpGroupWaitEvents."
  (declare (ignore location))
  (let* ((src-form (second expr))
         (tile-form (third expr))
         (origin-list (fourth expr))
         (key-args (nthcdr 4 expr))
         (barrier-form (%extract-key-arg key-args :barrier nil))
         (rank (length origin-list))
         (cl-pkg (find-package :crisp-language))
         (let-sym (intern "LET" cl-pkg))
         (aref-sym (intern "~" cl-pkg))
         (length-tilde-sym (intern "LENGTH~" cl-pkg))
         (extents-tilde-sym (intern "EXTENTS~" cl-pkg))
         (dotimes-sym (intern "DOTIMES" cl-pkg))
         (plus-sym (intern "+" cl-pkg))
         (to-int-sym (intern "TO-INT" cl-pkg))
         (to-ulong-sym (intern "TO-ULONG" cl-pkg))
         (copy-sym (intern "%SPIRV-ASYNC-COPY" cl-pkg))
         (src-sym (gensym "SRC"))
         (tile-sym (gensym "TILE")))
    (ecase rank
      (1
       (list let-sym (list (list src-sym src-form)
                           (list tile-sym tile-form))
             (list copy-sym
                   (list aref-sym tile-sym (list to-ulong-sym 0))               ;; dest run start (as3)
                   (list aref-sym src-sym (list to-ulong-sym (first origin-list))) ;; source run start (as1)
                   (list length-tilde-sym tile-sym)                             ;; element count
                   barrier-form)))
      (2
       (let ((nrows-sym  (gensym "NROWS"))
             (rowlen-sym (gensym "ROWLEN"))
             (r-sym      (gensym "R"))
             (origin0    (first origin-list))
             (origin1    (second origin-list)))
         (list let-sym
               (list (list src-sym src-form)
                     (list tile-sym tile-form)
                     ;; M rows (dotimes bound = int); N contiguous elements per row.
                     (list nrows-sym  (list to-int-sym (list aref-sym (list extents-tilde-sym tile-sym) 0)))
                     (list rowlen-sym (list aref-sym (list extents-tilde-sym tile-sym) 1)))
               (list dotimes-sym (list r-sym nrows-sym)
                     (list copy-sym
                           ;; dest: contiguous tile row r start
                           (list aref-sym tile-sym (list to-ulong-sym r-sym) (list to-ulong-sym 0))
                           ;; source: strided row (ORIGIN0 + r, ORIGIN1)
                           (list aref-sym src-sym
                                 (list plus-sym (list to-ulong-sym origin0) (list to-ulong-sym r-sym))
                                 (list to-ulong-sym origin1))
                           rowlen-sym
                           barrier-form))))))))

(defun analyze-%spirv-async-copy-expression (expr env context location)
  "Analyzer for (%spirv-async-copy <dst-aref> <src-aref> <num> BARRIER) — one collective
   OpGroupAsyncCopy.  dst/src are aref forms (codegen reuses their element-address 3rd
   value); num is the element count; BARRIER carries the chained spirv.Event slot."
  (let* ((dst-node (analyze-expression (second expr) env context (append location '(1))))
         (src-node (analyze-expression (third expr) env context (append location '(2))))
         (num-node (analyze-expression (fourth expr) env context (append location '(3))))
         (barrier-node (analyze-expression (fifth expr) env context (append location '(4))))
         (elem-type (semantic-node-type dst-node)))
    (make-semantic-spirv-async-copy
     :dst-aref-node dst-node
     :src-aref-node src-node
     :num-node num-node
     :elem-type (if (listp elem-type) (first elem-type) elem-type)
     :barrier-node barrier-node
     :type 'nil
     :source-location location)))

(defun analyze-%cp-async-copy-elem-expression (expr env context location)
  "Analyzer for (%cp-async-copy-elem <dst-aref> <src-aref> [BYTES]) — one non-blocking cp.async,
   dst (SLM) <- src (global).  Both operands are aref forms; codegen grabs each element's address
   (the aref's 3rd return value) and emits cp.async.ca.shared.global.

   Endeavour 196: optional BYTES (4, 8 or 16) copies that many bytes starting at the element -- the
   vectorized load-tile passes 16 for a whole chunk.  BYTES must be a multiple of the element size.
   Without BYTES an element under 4 bytes (half, bfloat16, char ...) cannot be a cp.async at all, so it
   is analysed as the SYNCHRONOUS copy (set! dst src): the per-element fallback of a 16-bit tile stays
   correct instead of being refused."
  (let* ((bytes-arg (fourth expr))
         (dst-node (analyze-expression (second expr) env context (append location '(1))))
         (elem-type (semantic-node-type dst-node))
         (elem (if (listp elem-type) (first elem-type) elem-type))
         (elem-size (case elem
                      ((char uchar) 1)
                      ((short ushort half bfloat16) 2)
                      ((int uint float) 4)
                      ((long ulong double) 8)
                      (t nil))))
    (log:debug "196 cp-async-copy-elem: elem=~a size=~a bytes=~a" elem elem-size bytes-arg)
    (cond
      ((null elem-size)
       (error 'crisp-compiler-error
              :message (format nil "%cp-async-copy-elem: element type ~S has no cp.async size" elem-type)
              :source-location location))
      ((and (null bytes-arg) (< elem-size 4))
       (analyze-expression (list (intern "SET!" (find-package :crisp-language)) (second expr) (third expr))
                           env context location))
      (t
       (let ((bytes (or bytes-arg elem-size)))
         (unless (and (member bytes '(4 8 16)) (zerop (mod bytes elem-size)))
           (error 'crisp-compiler-error
                  :message (format nil "%cp-async-copy-elem: ~a bytes is not a cp.async size (4, 8, 16) that is a multiple of the ~a-byte element ~S" bytes elem-size elem)
                  :source-location location))
         (make-semantic-cp-async-copy-elem
          :dst-aref-node dst-node
          :src-aref-node (analyze-expression (third expr) env context (append location '(2)))
          :elem-bytes bytes
          :type 'nil
          :source-location location))))))

(defun analyze-%cp-async-commit-expression-base (expr env context location)
  "Analyzer for (%cp-async-commit) — emits cp.async.commit_group.

   F-217-2: analyze-%cp-async-commit-expression (below) tags the node with its ring."
  (declare (ignore env context))
  (unless (= (length expr) 1)
    (error 'crisp-compiler-error :message "%cp-async-commit: takes no arguments"
      :source-location location))
  (make-semantic-cp-async-commit :type 'nil :source-location location))

(defun analyze-%cp-async-commit-expression (expr env context location)
  "Analyzer for (%cp-async-commit) -- emits cp.async.commit_group.
   F-217-2: inside a :linear ring load (*217-commit-ring* bound) the node is tagged with the ring, so its
   codegen also counts the group on the ring's pending counter."
  (let ((node (analyze-%cp-async-commit-expression-base expr env context location)))
    (when *217-commit-ring*
      (setf (gethash node *217-commit-ring-of*) *217-commit-ring*))
    node))


(defun analyze-store-tile-at-expression (expr env context location)
  "Analyzer for (store-tile-at TILE DEST (ORIGIN...) &key transformF transpose).
   Rejects placement inside a thread-divergent conditional, then delegates
   codegen via %expand-store-tile-at-form.
   Endeavour 192: a per-operation :cache key is refused (the hint comes from the tensor's type)."
  ;; Endeavour 192: the cache hint comes from the tensor's type; a per-operation :cache is refused.
  (%refuse-per-operation-cache "store-tile-at" (nthcdr 4 expr) location)
  (let ((key-args (nthcdr 4 expr)))
    (when (and (getf key-args :barrier) (getf key-args :transformF))
          (error 'crisp-compiler-error :message "Cannot use :barrier and :transformF together" :source-location location))
    (unless *in-warp-spec-block* (%tlc-check-not-divergent "store-tile-at" location))
    ;; Endeavor 139 (decision B): a store-tile in a role block is a workgroup-collective cooperative
    ;; store (there is no :block store path) — resolve its mode for the message and reject.
    (%warp-spec-check-block-only "store-tile"
                                 (let ((b (%extract-key-arg key-args :barrier nil)))
                                   (and b (async-barrier-mode-of b)))
                                 location))
  (analyze-expression (%expand-store-tile-at-form expr location)
                      env context location))

(defun analyze-await-expression-base (expr env context location)
  "Emits semantic-nvvm-cp-async-wait on :ptx; no-op fallback elsewhere.
   Endeavor 139: for a warp-spec ring (has :initial-state) the :phase is
   (initial-phase ring-count) so codegen can inject the flipping parity.
   BUG 156: the :phase is (initial-phase ring-count ring-base-node) for a (ring-get RING i) barrier,
   so codegen can recover the slot and keep one phase bit per slot.  A ring of more than 32 slots
   is refused (the bits live in one i32).

   Endeavour 196: analyze-await-expression (below) adds the workgroup barrier after a cp.async wait."
  (unless (= (length expr) 2)
    (error 'crisp-compiler-error
      :message (format nil "await: expected (await BARRIER), got ~S" expr)
      :source-location location))
  (let ((barrier-node (analyze-expression (second expr) env context (append location '(1))))
        (mode (async-barrier-mode-of (second expr))))
    (cond
      ((and (eq mode :block) (eq *target-backend* :ptx))
       (make-semantic-nvvm-tma-wait
        :barrier-node barrier-node
        :load-count (barrier-load-count-of (second expr))
        ;; Endeavor 139: a warp-spec ring -> (initial-phase ring-count base) for the flipping await;
        ;; a plain 138 ring -> NIL (re-init await).
        :phase (let ((ip (barrier-initial-phase-of (second expr))))
                 (when ip
                   (let* ((ring-n (barrier-ring-count-of (second expr)))
                          (ring   (%barrier-ring-form-p (second expr)))
                          (base   (and ring
                                       (analyze-expression ring env context (append location '(1 1))))))
                     (when (> ring-n 32)
                       (error 'crisp-compiler-error
                         :message (format nil "await: the barrier ring ~S has ~a slots; at most 32 are supported (one phase bit per slot)"
                                          ring ring-n)
                         :source-location location))
                     (log:debug "BUG 156 await: ring ~S, ~a slots, initial phase ~a (per-slot phase bits)"
                                ring ring-n ip)
                     (list ip ring-n base))))
        :type 'ulong
        :source-location location))
      ((eq mode :block)
       (analyze-expression nil env context location))
      ((eq *target-backend* :ptx)
       (make-semantic-nvvm-cp-async-wait
        :barrier-node barrier-node
        :group-count (* (1- (barrier-ring-count-of (second expr)))
                        (barrier-load-count-of (second expr)))
        :type 'ulong
        :source-location location))
      ((eq *target-backend* :spirv)
       (make-semantic-spirv-group-wait
        :barrier-node barrier-node
        :type 'ulong
        :source-location location))
      (t
       (analyze-expression nil env context location)))))

(defun %217-tag-ring-await (expr node)
  "F-217-2: NODE, the analyzed (await BARRIER) EXPR.  A cp.async await on (ring-get RING i) of a :linear ring with depth > 0, outside a
   warp-specialized block, is tagged (RING ARRIVALS DEPTH) so codegen emits the count-correct wait."
  (progn
    (when (and (semantic-nvvm-cp-async-wait-p node)
               (not *in-warp-spec-block*)
               (plusp (semantic-nvvm-cp-async-wait-group-count node)))
      (let ((ring (%barrier-ring-form-p (second expr))))
        (if ring
            (let ((info (list ring (barrier-load-count-of (second expr))
                              (semantic-nvvm-cp-async-wait-group-count node))))
              (log:debug "F-217-2: await on :linear ring ~S, arrivals ~a, depth ~a -- count-correct" ring
                         (second info) (third info))
              (setf (gethash node *217-await-ring-of*) info))
            (log:debug "F-217-2: await ~S has depth ~a but no literal (ring-get RING i) -- static wait kept"
                       (second expr) (semantic-nvvm-cp-async-wait-group-count node)))))
    node))

(defun analyze-await-expression (expr env context location)
  "Endeavour 196 wrapper: a cp.async await (a :linear barrier on PTX) outside a warp-specialized block
   becomes wait_group + sync-workgroup, so every thread sees every thread's copies.  See D-196-11.
   F-217-2: a :linear ring's await is tagged for the count-correct wait (%217-tag-ring-await)."
  (let ((node (%217-tag-ring-await
               expr (analyze-await-expression-base expr env context location))))
    (if (and (semantic-nvvm-cp-async-wait-p node) (not *in-warp-spec-block*))
        (let ((sync (analyze-expression (list (intern "SYNC-WORKGROUP" (find-package :crisp-language)))
                                        env context location)))
          (log:debug "196 await: cp.async wait_group + sync-workgroup")
          (make-semantic-progn :type (semantic-node-type sync)
                               :body (list node sync)
                               :source-location location))
        node)))

(defun %if-missing-else-is-false-p (expr then-node)
  "BUG 092.  True when the IF form EXPR has no else, or a NIL else, and its THEN branch THEN-NODE
   produces a scalar value that a false 0 can unify with.  In CL, (if x y) means (if x y nil):
   the false path has a value, and it is false.  Crisp analyzed a missing else as NO branch, so the
   false path never stored the IF's result -- and CL's AND expands to exactly (IF X Y), so every
   (and X Y) used as a value read an uninitialised slot on the X-false path.  -O3 then deleted X
   outright, or (in the tile bounds checks) turned the path into an llvm.assume with no store.

   Deliberately narrow:
     * a void THEN (a statement IF, e.g. a SET! body) is unchanged -- there is no value to supply;
     * a THEN whose type cannot promote with int (struct, tensor, ...) is unchanged, since a 0
       else would be a type error; ensure-branch-compatibility keeps its old void-branch rule.
   The int 0 literal is promoted to THEN's type by ensure-branch-compatibility, the same path any
   mixed-type IF takes."
  (and (null (fourth expr))
       (let ((t-single (get-single-value-type then-node)))
         (and t-single
              (symbolp t-single)
              (get-promoted-type t-single 'int)
              t))))

(defun analyze-if-expression-impl (expr env context location &key enforce-constant)
  "Analyzes (if c then [else]).  Endeavour 219: a literal NIL condition is FALSE (BUG 165 -- macros
   produce it); a float condition is refused (D-219-2 / BUG 164); a missing/NIL else of a bool THEN is
   a bool false, so CL's (and p q) = (if p q nil) over bools stays bool."
  (let* ((raw-cond-node (analyze-expression (if (null (second expr)) 'false (second expr))
                                            env context (append location '(1))))
         (cond-node (try-constant-fold raw-cond-node)))
    (%219-refuse-float-condition raw-cond-node "if" location)

    ;; DCE Optimization: If condition is a constant int/bool literal, analyze ONLY the live branch.
    ;; No runtime divergence — analyze the live branch without setting the divergent flag.
    (when (typep cond-node 'semantic-literal)
          (let ((val (semantic-literal-value cond-node)))
            ;; Treat 0 and NIL as false, everything else as true.
            (if (or (null val) (and (integerp val) (= val 0)))
                ;; Constant False -> Analyze Else only, skip Then.
                (if (fourth expr)
                    (return-from analyze-if-expression-impl (analyze-expression (fourth expr) env context (append location '(3))))
                    (return-from analyze-if-expression-impl (make-semantic-literal :value-type 'int :value 0 :source-location location))) ; Empty else -> Constant False
                ;; Constant True -> Analyze Then only, skip Else.
                (return-from analyze-if-expression-impl (analyze-expression (third expr) env context (append location '(2)))))))

    ;; If we are here, the condition is NOT a constant.
    (when enforce-constant
          (error "IF+ condition failed to evaluate at compile time: ~a" expr))

    ;; Calculate uniformity state of the condition
    (let ((cond-uniformity (calculate-uniformity-state cond-node env)))

      ;; Phase 1d: both branches will be analyzed → runtime divergence.  Bind
      ;; *in-divergent-conditional* to T for the branch analyses so that any
      ;; load-tile-at / store-tile-at inside either branch is rejected.
      ;;
      ;; Endeavor 138: ...but ONLY when the condition can actually diverge.  A
      ;; workgroup-UNIFORM condition takes every thread down the same branch, so an internal
      ;; sync-workgroup cannot deadlock and the tile op is safe.  We already compute
      ;; COND-UNIFORMITY and already trust it for *divergent-scope-depth* (right below); using
      ;; it here too is what makes this check's own advice ("use a non-divergent condition")
      ;; actually achievable — previously a uniform guard was rejected identically, which made
      ;; the guarded prefetch of a pipelined ring loop (`(when (< next-k n-k-steps) ...)`,
      ;; uniform in the K-loop counter) impossible to express.
      ;;
      ;; Endeavour 194: two levels.  A WARP-uniform condition takes whole warps down one branch:
      ;; barriers are refused inside (*in-divergent-conditional*), warp collectives are not
      ;; (*in-lane-divergent* stays clear).  Only a lane-divergent condition bumps the set! taint depth;
      ;; a warp-level scope taints through %194-current-level.
      (let* ((%194-lv (%194-level cond-uniformity))
             (*194-divergence-reason* (cl:cond ((eq %194-lv :uniform) *194-divergence-reason*)
                                               (*in-divergent-conditional* *194-divergence-reason*)
                                               ((eq %194-lv :warp-uniform) :warp-conditional)
                                               (t :conditional)))
             (*in-divergent-conditional* (or *in-divergent-conditional* (not (eq %194-lv :uniform))))
             (*in-lane-divergent* (or *in-lane-divergent* (eq %194-lv :divergent)))
             (*divergent-scope-depth* (if (eq %194-lv :divergent)
                                          (1+ *divergent-scope-depth*)
                                          *divergent-scope-depth*))
             (*194-loop-level* (%194-meet *194-loop-level* %194-lv))
             (then-node (analyze-expression (third expr) env context (append location '(2))))
             (else-node
               (cond
                 ((fourth expr)
                  (analyze-expression (fourth expr) env context (append location '(3))))
                 ;; BUG 092: a MISSING (or NIL) else is a false VALUE when THEN produces a scalar
                 ;; one -- CL semantics, where (if x y) means (if x y nil).  CL's AND expands to
                 ;; exactly (IF X Y), and the false path used to be left unstored.
                 ((%if-missing-else-is-false-p expr then-node)
                  (let ((false-type (if (%bool-type-p (get-single-value-type then-node)) 'bool 'int)))
                    (log:debug "BUG 092: missing/NIL else of a value IF analyzed as false (~a 0): ~s" false-type expr)
                    (make-semantic-literal :value-type false-type :value 0
                                           :source-location (append location '(3)))))
                 (t nil))))

      (multiple-value-bind (unified-type final-then final-else)
          (ensure-branch-compatibility then-node else-node location)

        (make-semantic-if :type unified-type
                          :condition-node cond-node
                          :then-node final-then
                          :else-node final-else
                          :source-location location))))))

(defun analyze-if-expression (expr env context location)
  (analyze-if-expression-impl expr env context location :enforce-constant nil))

(defun analyze-if+-expression (expr env context location)
  "Strictly checks that the condition is workgroup-uniform at compile time.
   If unknown, prompts for a declare uniform."
  (let* ((raw-cond-node (analyze-expression (second expr) env context (append location '(1))))
         (cond-node (try-constant-fold raw-cond-node))
         (cond-uniformity (calculate-uniformity-state cond-node env)))
    (unless (eq cond-uniformity :uniform)
      (error 'crisp-compiler-error
        :message (format nil "if+ requires a provably uniform condition. Condition was inferred as ~a. If you are certain it is uniform, use (declare (uniform ...)) or (let ((u (to-workgroup-uniform ...))) ...) to assert uniformity." cond-uniformity)
        :source-location location))
    ;; Condition is proven uniform. Hand off to uniform-if-impl which does NOT increment scope depth.
    (analyze-%uniform-if-impl expr env context location)))

(defun analyze-static-if-expression (expr env context location)
  (analyze-if-expression-impl expr env context location :enforce-constant t))

(defun analyze-when-expression (expr env context location)
  ;; Delegate to analyze-if-expression to leverage DCE.
  ;; (when cond body...) -> (if cond (progn body...) nil)
  (let ((cond (second expr))
        (body (cons 'progn (cddr expr))))
    (analyze-if-expression `(if ,cond ,body) env context location)))

(defun analyze-when+-expression (expr env context location)
  (let ((cond (second expr))
        (body (cons 'progn (cddr expr))))
    (analyze-if+-expression `(if+ ,cond ,body) env context location)))


(defun analyze-unless-expression (expr env context location)
  ;; Delegate to analyze-if-expression to leverage DCE.
  ;; (unless cond body...) -> (if cond nil (progn body...))
  (let ((cond (second expr))
        (body (cons 'progn (cddr expr))))
    (analyze-if-expression `(if ,cond nil ,body) env context location)))

(defun analyze-unless+-expression (expr env context location)
  (let ((cond (second expr))
        (body (cons 'progn (cddr expr))))
    (analyze-if+-expression `(if+ ,cond nil ,body) env context location)))



(defun %strip-execution-context-declares (body-forms)
  "Strips leading (declare ...) forms from BODY-FORMS.
   Returns (values remaining-body all-decl-specs).
   Uses string-equal matching so package of 'declare doesn't matter."
  (let ((decl-forms (loop for f in body-forms
                          while (and (listp f)
                                     (symbolp (car f))
                                     (string-equal (symbol-name (car f)) "DECLARE"))
                          collect f)))
    (values (nthcdr (length decl-forms) body-forms)
      (loop for d in decl-forms append (rest d)))))

(defun %check-context-declarations (decl-specs location)
  "Checks DECL-SPECS for (grid-level) and (workgroup-level) declarations.
   Enforces that:
   - (grid-level) requires *in-dispatch-context* and cannot be nested.
   - (workgroup-level) cannot be nested inside another workgroup-level context.
   - (unroll ...) is refused (endeavour 180): it belongs to a loop body, and a let used to drop it
     silently.
   Returns (values has-grid-level has-workgroup-level)."
  (let ((has-grid-level (find "GRID-LEVEL" decl-specs
                          :key (lambda (x) (when (consp x) (symbol-name (car x))))
                          :test #'string-equal))
        (has-workgroup-level (find "WORKGROUP-LEVEL" decl-specs
                               :key (lambda (x) (when (consp x) (symbol-name (car x))))
                               :test #'string-equal)))

    (when (find-if (lambda (s) (%declaration-spec-named-p s "UNROLL")) decl-specs)
      (%refuse-misplaced-unroll location))

    (when has-grid-level
          (unless *in-dispatch-context*
            (error 'crisp-compiler-error
              :message "Grid-level context cannot appear in a thread-level function. A dispatch context (def-kernel or def-grid-function) is required."
              :source-location location))
          (when *in-grid-level-context*
                (error 'crisp-compiler-error
                  :message "Grid-level contexts cannot be nested. Sequential usage is allowed but nesting is not."
                  :source-location location)))

    (when has-workgroup-level
          (when *in-workgroup-level-context*
                (error 'crisp-compiler-error
                  :message "Workgroup-level contexts cannot be nested inside another workgroup-level context."
                  :source-location location)))

    (values has-grid-level has-workgroup-level)))

(defun %refuse-misplaced-unroll (location)
  "Endeavour 180.  The error for a (declare (unroll ...)) anywhere but the head of a loop body."
  (error 'crisp-compiler-error
    :message "(declare (unroll ...)) is allowed only at the start of a loop body -- dotimes and its variants, or loop-vector-stride."
    :source-location location))

(defun analyze-declare-expression (expr env context location)
  "Endeavour 180.  A (declare ...) analyzed as an expression is out of place: declarations are
   taken off the head of a let, a function or a loop body before the body is analyzed.  An
   unroll declaration gets its own message; any other is the unsupported form it always was."
  (declare (ignore env context))
  (if (find-if (lambda (s) (%declaration-spec-named-p s "UNROLL")) (rest expr))
      (%refuse-misplaced-unroll location)
      (error 'crisp-unsupported-form-error :form (car expr) :source-location (append location '(0)))))



(defvar *to-uniform-allowed* nil
  "T only while analyzing a let-binding initializer that is itself a direct
   to-warp-uniform / to-workgroup-uniform form.")

(defun %to-uniform-form-p (form)
  "T if FORM is a direct (to-warp-uniform ...) or (to-workgroup-uniform ...)."
  (and (consp form) (symbolp (car form))
       (member (symbol-name (car form))
               '("TO-WARP-UNIFORM" "TO-WORKGROUP-UNIFORM")
               :test #'string=)))

;;;; ----------------------------------------------------------------------
;;;; Endeavour 217 -- swizzle state (the decisions are made in src/mma.lisp)
;;;; See tests/spec/217-swizzle/swizzle.md.
;;;; ----------------------------------------------------------------------

(defvar *217-swizzle* t
  "Endeavour 217.  NIL turns the compiler-owned swizzle of ldmatrix scratch tiles off (twin builds).")

(defvar *217-swizzled-names* nil
  "Endeavour 217.  ((SYM . S) ...): the scratch bindings (and their LET aliases) in scope whose tiles are
   XOR-swizzled with shift S.  Bound by analyze-let-with-tile-explosion (decisions) and
   analyze-let-expression (aliases).")

(defvar *217-node-shift* (make-hash-table :test 'eq :weakness :key)
  "Endeavour 217.  semantic node -> S: an aref's array node, or an ldmatrix hw-op, that addresses a
   swizzled tile.")

(defvar *217-shift* nil "Endeavour 217.  Bound around an ldmatrix hw-op's codegen: its S, or NIL.")

(defun analyze-let-expression-base (expr env context location)
  "Analyzes a `(let ...)` expression.
   Extended (091): strips leading declare forms from the body, checks for
   (grid-level) and (workgroup-level) declarations, and enforces nesting rules.
   Extended (120): propagates each binding's uniformity from its init.
   Endeavour 194 (D-194-15): tracks which bindings hold the local thread index (*194-lane-index-names*)
   for the body.  Sequential, like the let: a binding sees the ones before it, and rebinding a name
   shadows an outer index of that name.

   Endeavour 217: analyze-let-expression (below) carries swizzled tile names through aliases."
  (let ((%194-names *194-lane-index-names*))
    (dolist (b (and (consp (cdr expr)) (listp (second expr)) (second expr)))
      (let ((name (if (consp b) (first b) b))
            (init (and (consp b) (second b))))
        (when (and name (symbolp name))
          (setf %194-names (remove name %194-names))
          (when (let ((*194-lane-index-names* %194-names)) (%194-lane-index-form-p init))
            (push name %194-names)))))
    (let ((*194-lane-index-names* %194-names))
        (unless (and (>= (length expr) 2) (listp (cadr expr)))
          (error "Malformed let form: ~a" expr))

        (let* ((binding-forms (cadr expr))
               (raw-body (cddr expr)))

          ;; Strip leading declares and check for execution-context declarations
          (multiple-value-bind (body-forms decl-specs)
              (%strip-execution-context-declares raw-body)
            (multiple-value-bind (has-grid-level has-workgroup-level)
                (%check-context-declarations decl-specs location)

              ;; Bind context vars for the body analysis
              (let ((*in-grid-level-context* (or *in-grid-level-context* has-grid-level))
                    (*in-workgroup-level-context* (or *in-workgroup-level-context* has-workgroup-level)))

                ;; Implement let* scoping by sequentially building the environment.
                (multiple-value-bind (final-env analyzed-bindings)
                    (let ((current-env env)
                          (bindings-list '()))
                      (loop for binding in binding-forms
                            for i from 0 do
                              (log:debug "Analyzing let binding form: ~s" binding)

                              (let ((is-flat-mvb (and (> (length binding) 2)
                                                      (not (listp (first binding))))))

                                (let* ((binding-vars (if is-flat-mvb
                                                         (butlast binding)
                                                         (if (and (= (length binding) 2) (listp (first binding)))
                                                             (first binding)
                                                             (list (first binding)))))
                                       (init-form (first (last binding)))
                                       (current-binding-name (if (= (length binding-vars) 1) (first binding-vars) nil))
                                       (init-node
                                        (let ((old-name (compiler-context-current-binding-name context)))
                                          (when current-binding-name
                                                (setf (compiler-context-current-binding-name context) current-binding-name))
                                          (unwind-protect
                                              ;; Endeavor 120 gap #4: permit to-*-uniform only when it
                                              ;; is the direct initializer of this binding.
                                              (let ((*to-uniform-allowed* (%to-uniform-form-p init-form))
                                                    (init-loc (append location '(1) (list i) (list (if is-flat-mvb (length binding-vars) 1)))))
                                                ;; Endeavour 185 D1: (q r (floor a b)) etc. -> quotient AND remainder.
                                                (or (%185-maybe-divmod-node init-form binding-vars current-env context init-loc)
                                                    (analyze-expression init-form current-env context init-loc)))
                                            (when current-binding-name
                                                  (setf (compiler-context-current-binding-name context) old-name)))))
                                       (init-node-types (semantic-node-type init-node))
                                       ;; Endeavor 120: uniformity of the init, computed in the
                                       ;; pre-binding environment (let* sequential scope).
                                       (init-uniformity (calculate-uniformity-state init-node current-env)))

                                  (cond
                                   ((= (length binding-vars) 1)
                                     (let* ((var-name (first binding-vars))
                                            (var-type (get-single-value-type init-node)))
                                       (log:warn "ANALYZE-LET VAR: ~a -> Inferred Type: ~a Uniformity: ~a" var-name var-type init-uniformity)
                                       (push (cons var-name init-node) bindings-list)
                                       (setf current-env (cons (make-parameter-def :name var-name :type var-type :kind :local
                                                                                   :uniformity init-uniformity)
                                                               current-env))))

                                   ((> (length binding-vars) 1)
                                     (unless (listp init-node-types)
                                       (error "Cannot destructure a single-value return into multiple variables at ~a. Got type ~a for binding ~a."
                                         (semantic-node-source-location init-node) init-node-types binding))
                                     (unless (>= (length init-node-types) (length binding-vars))
                                       (error "Not enough return values from ~a to bind ~a variables at ~a" init-form (length binding-vars) (semantic-node-source-location init-node)))

                                     (loop for var-name in binding-vars
                                           for j from 0 do
                                             (let* ((var-type (nth j init-node-types))
                                                    (extract-node (make-semantic-extract-value
                                                                   :type var-type
                                                                   :aggregate-node init-node
                                                                   :index j
                                                                   :source-location (semantic-node-source-location init-node))))
                                               (push (cons var-name extract-node) bindings-list)
                                               (setf current-env (cons (make-parameter-def :name var-name :type var-type :kind :local
                                                                                           :uniformity init-uniformity)
                                                                       current-env)))))
                                   (t (error "Malformed let binding: ~a" binding))))))
                      (values current-env (reverse bindings-list)))

                  ;; Endeavor 120 gap #2/#3: apply (declare (uniform v)) hints from the
                  ;; let block. Only let-bound variables are eligible (so the hint
                  ;; cannot leak into an outer scope's shared parameter-def). A hint on
                  ;; a provably-divergent binding is an error -- the user can always use
                  ;; a plain if/when/dotimes instead, so an unsafe assertion buys
                  ;; nothing.
                  (let ((let-bound-names (mapcar #'car analyzed-bindings)))
                    (dolist (uvar (loop for d in decl-specs
                                        when (and (consp d) (symbolp (car d))
                                                  (string-equal (symbol-name (car d)) "UNIFORM"))
                                        append (rest d)))
                      (cond
                       ((not (member uvar let-bound-names))
                        (log:warn "(declare (uniform ~s)) ignored: not a variable bound by this let." uvar))
                       (t
                        (let ((pd (find-variable-in-env uvar final-env)))
                          (cond
                           ((null pd)
                            (log:warn "(declare (uniform ~s)): binding not found." uvar))
                           ((eq (parameter-def-uniformity pd) :divergent)
                            (error 'crisp-compiler-error
                              :message (format nil "(declare (uniform ~a)) is invalid: ~a is provably divergent in this scope. Use a plain if/when/dotimes instead."
                                               uvar uvar)
                              :source-location location))
                           (t
                            (log:debug "Endeavor 120: (declare (uniform ~a)) -> :uniform (was ~a)"
                                       uvar (parameter-def-uniformity pd))
                            (setf (parameter-def-uniformity pd) :uniform))))))))

                  (let* ((analyzed-body (analyze-body-expressions body-forms final-env context (append location '(2))))
                         (last-body-node (first (last analyzed-body)))
                         (return-type (if last-body-node (semantic-node-type last-body-node) 'nil)))
                    (log:debug "Analyzed let bindings: ~s~% Analyzed body nodes: ~s~% Let return type: ~s"
                               analyzed-bindings analyzed-body return-type)
                    (make-semantic-let :type return-type
                                       :bindings analyzed-bindings
                                       :body analyzed-body
                                       :source-location location))))))))))

(defun analyze-let-expression (expr env context location)
  "Endeavour 217 wrapper around the let analyzer: a binding whose init is a swizzled tile (or a ring-get
   of a swizzled ring) is swizzled too, for the body; rebinding a swizzled name to anything else hides it.
   Sequential, like the let."
  ;; Endeavour 219 (BUG 165): a binding initialized to a literal NIL is FALSE -- (let ((on nil)) ..) is
  ;; what a macro writes when a compile-time switch computed to NIL.  Only an init that is literally NIL;
  ;; a NIL elsewhere (e.g. the void branch of (if c nil x), CL's UNLESS) keeps its old meaning.
  (when (and (consp (cdr expr)) (listp (second expr))
             (some (lambda (b) (and (consp b) (= (length b) 2) (symbolp (first b)) (null (second b))))
                   (second expr)))
    (log:debug "219: let binding(s) initialized to NIL read as FALSE: ~s" (second expr))
    (setf expr (list* (first expr)
                      (mapcar (lambda (b)
                                (if (and (consp b) (= (length b) 2) (symbolp (first b)) (null (second b)))
                                    (list (first b) 'false)
                                    b))
                              (second expr))
                      (cddr expr))))
  (if (null *217-swizzled-names*)
      (analyze-let-expression-base expr env context location)
      (let ((names *217-swizzled-names*))
        (dolist (b (and (consp (cdr expr)) (listp (second expr)) (second expr)))
          (let ((name (if (consp b) (first b) b))
                (init (and (consp b) (second b))))
            (when (and name (symbolp name)
                       ;; a scratch binding's own decision was made by analyze-let-with-tile-explosion
                       (not (and (consp init)
                                 (or (%head-name-eq (first init) "MAKE-SCRATCH-MATRIX")
                                     (%head-name-eq (first init) "MAKE-SCRATCH-MATRIX-RING")))))
              (let ((src (%217-tile-ref-name init names)))
                (setf names (remove name names :key #'car))
                (when src
                  (log:debug "217 alias ~a -> ~a" name src)
                  (push (cons name (cdr (assoc src names))) names))))))
        (let ((*217-swizzled-names* names))
          (analyze-let-expression-base expr env context location)))))

(defun analyze-progn-expression (expr env context location)
  "Analyzes a `(progn ...)` expression.
   Extended (091): strips leading declare forms, checks for
   (grid-level) and (workgroup-level) declarations, and enforces nesting rules."
  (let ((raw-body (cdr expr)))

    ;; Strip leading declares and check for execution-context declarations
    (multiple-value-bind (body-forms decl-specs)
        (%strip-execution-context-declares raw-body)
      (multiple-value-bind (has-grid-level has-workgroup-level)
          (%check-context-declarations decl-specs location)

        ;; Bind context vars for the body analysis
        (let ((*in-grid-level-context* (or *in-grid-level-context* has-grid-level))
              (*in-workgroup-level-context* (or *in-workgroup-level-context* has-workgroup-level))
              (nodes '()))
          (dolist (form body-forms)
            (push (analyze-expression form env context location) nodes))
          (setf nodes (nreverse nodes))
          (let ((last-node (first (last nodes))))
            (make-semantic-progn
             :type (if last-node (semantic-node-type last-node) 'void)
             :body nodes
             :source-location location)))))))

(defun analyze-with-precision-expression (expr env context location)
  "Endeavor 126 (pass 5): analyzes (with-precision (KEY) body...), KEY = fast|ieee.
   Produces a semantic-with-precision node carrying the region MODE + body nodes; its
   codegen scopes *math-precision* over just the body (respecting the --force lock).
   The region's value is the last body form's value (like progn). KEY may be written
   parenthesised — (with-precision (ieee) ...) — or bare."
  (let* ((spec  (second expr))
         (key   (if (consp spec) (first spec) spec))
         (kname (and (symbolp key) (symbol-name key)))
         (mode  (cond ((and kname (string-equal kname "FAST")) :fast)
                      ((and kname (string-equal kname "IEEE")) :ieee)
                      (t (error 'crisp-compiler-error
                           :message (format nil "with-precision: expected (fast) or (ieee), got ~a" spec)
                           :source-location location))))
         (nodes (loop for form in (cddr expr)
                      collect (analyze-expression form env context location)))
         (last-node (first (last nodes))))
    (make-semantic-with-precision
     :type (if last-node (semantic-node-type last-node) 'void)
     :mode mode
     :body nodes
     :source-location location)))


(defun analyze-return-expression (expr env context location)
  "Analyzes a `(return ...)` expression.
   FIX: A 1-element list whose sole element is a symbol (e.g. (INDEX-T)) is always
   treated as a return-types list, not a parameterized type. This mirrors the fix
   in validate-return-types.
   Endeavour 194 (D3): also records the uniformity of what this (return ...) returns -- its values
   joined with the scope it runs in -- in the function's summary."
  (let ((%194-node
         (progn
             (let* ((value-forms (rest expr))
                    (value-nodes (loop for form in value-forms
                                       for i from 1
                                       collect (analyze-expression form env context (append location (list i)))))

                    ;; Flatten types to check against signature
                    ;; FIX: Also treat 1-element symbol lists as return-type lists, not parameterized types
                    (all-inferred-types (if value-nodes
                                            (loop for node in value-nodes
                                                    append (let ((t-spec (semantic-node-type node)))
                                                             (if (and (listp t-spec)
                                                                      (or (not (valid-type-p t-spec))
                                                                          (and (= (length t-spec) 1)
                                                                               (symbolp (first t-spec)))))
                                                                 t-spec
                                                                 (list t-spec))))
                                            '(nil)))

                    ;; Context
                    (current-func (compiler-context-current-compiling-function context))
                    (sig (if current-func (first (gethash current-func *function-table*)) nil))
                    (declared-ret (if sig (function-signature-return-types sig) nil))

                    ;; Check for invalid return (Deferred Error 04)
                    (is-kernel (member '(entry-point) (compiler-context-declarations context) :test #'equal))
                    (invalid-return-p (and declared-ret
                                           (or (null declared-ret) (equal declared-ret '(nil)))
                                           value-nodes
                                           is-kernel
                                           (not (every (lambda (n)
                                                         (let ((t-spec (semantic-node-type n)))
                                                           (or (eq t-spec :void)
                                                               (eq t-spec 'void)
                                                               (equal t-spec '(void))
                                                               (equal t-spec '(nil))
                                                               (null t-spec))))
                                                    value-nodes)))))

               (when invalid-return-p
                     (let* ((node (first value-nodes))
                            (is-explicit-nil (and (= (length value-nodes) 1)
                                                  (or (and (typep node 'semantic-literal)
                                                           (null (semantic-literal-value node)))
                                                      (and (typep node 'semantic-progn)
                                                           (equal (semantic-node-type node) '(nil))
                                                           (null (semantic-progn-body node)))))))
                       (unless is-explicit-nil
                         (error 'crisp-compiler-error :message (format nil "Invalid Return: Function declared to return VOID/NIL but returned a value. Declared: ~a" declared-ret) :source-location location))))

               (let ((return-types all-inferred-types))

                 ;; Truncation Logic
                 (when (and declared-ret (not (equal declared-ret '(nil))))
                       (let ((num-declared (length declared-ret))
                             (num-inferred (length all-inferred-types)))

                         (when (> num-inferred num-declared)
                               (log:info "Truncating return values for ~a. declared: ~a inferred: ~a" current-func declared-ret all-inferred-types)
                               (let ((new-nodes '())
                                     (captured 0))
                                 (loop for node in value-nodes
                                       while (< captured num-declared)
                                       do (let* ((type (semantic-node-type node))
                                                 (is-mv (and (listp type) (not (valid-type-p type))))
                                                 (count (if is-mv (length type) 1)))
                                            (cond
                                             (is-mv
                                               (loop for i from 0 below count
                                                     while (< captured num-declared)
                                                     do (push (make-semantic-extract-value :type (nth i type) :aggregate-node node :index i :source-location (semantic-node-source-location node)) new-nodes)
                                                       (incf captured)))
                                             (t
                                               (push node new-nodes)
                                               (incf captured)))))
                                 (setf value-nodes (nreverse new-nodes))
                                 (setf return-types declared-ret)))))

                 (make-semantic-explicit-return :type return-types
                                                :value-nodes value-nodes
                                                :source-location location))))))
    (when *194-fn-summary*
      (let* ((vals (cl:cond ((semantic-explicit-return-p %194-node) (semantic-explicit-return-value-nodes %194-node))
                            ((semantic-return-p %194-node) (list (semantic-return-value-node %194-node)))
                            (t nil)))
             (u (%uniformity-join
                 (cons (%194-current-level)
                       (mapcar (lambda (n) (if n (calculate-uniformity-state n env) :uniform)) vals)))))
        (push u (%194-fn-summary-returns *194-fn-summary*))))
    %194-node))

(defun analyze-function-literal (expr env context location)
  "Analyzes (function x) or #'(...)"
  (declare (ignore env context))
  (let ((fn-name (second expr)))
    ;; Check if the function exists (simplistic check for now)
    (unless (or (fboundp fn-name) (gethash fn-name *function-table*))
      (log:warn "Function literal ~a refers to unknown function (at compile time)." fn-name))

    (make-semantic-literal
     :value-type `(:function-literal ,fn-name)
     :value fn-name
     :source-location location)))

(defun analyze-funcall-expression (expr env context location)
  "Analyzes a (funcall f args...) form."
  (let* ((func-expr (second expr))
         (args-exprs (cddr expr))
         (func-node (analyze-expression func-expr env context location))
         (func-type (semantic-node-type func-node)))

    ;; Check if the function expression resolved to a function type or literal.
    ;; e.g. (:function-type (int) :params (int int)) 
    ;; or (:function-literal +)

    (let ((signature-return-type nil)
          (signature-params nil))

      (cond
       ;; Case 1: Function Type (e.g. from a parameter)
       ((and (listp func-type) (eq (first func-type) :function-type))
         (setf signature-return-type (second func-type)) ; (int)
         (setf signature-params (getf (cddr func-type) :params))) ;; Case 2: Function Literal (e.g. #'+)
       ((and (listp func-type) (eq (first func-type) :function-literal))
         (let ((name (second func-type)))
           ;; Sub-case 2a: It is a primitive/special-form with an analyzer (e.g. +)
           (when (gethash name *expression-analyzers*)
                 ;; Re-dispatch as if it were a direct call: (+ a b)
                 (let ((new-expr (cons name args-exprs)))
                   (return-from analyze-funcall-expression
                                (funcall (gethash name *expression-analyzers*) new-expr env context location))))

           ;; Sub-case 2b: It is a user function. Lower to direct semantic-call.
           (let* ((arg-nodes (loop for arg in args-exprs collect (analyze-expression arg env context location)))
                  (arg-types (mapcar #'semantic-node-type arg-nodes))
                  (signatures (gethash name *function-table*))
                  (match (find-if (lambda (sig)
                                    (equal arg-types (mapcar #'parameter-def-type (function-signature-parameters sig))))
                             signatures)))
             (unless match
               (error "No matching signature for funcall of literal ~a with types ~a. Table count: ~a" name arg-types (hash-table-count *function-table*)))

             (return-from analyze-funcall-expression
                          (make-semantic-call
                           :name name
                           :type (function-signature-return-types match)
                           :args arg-nodes
                           :signature match
                           :source-location location)))))

       (t
         (error "First argument to funcall must be a function type or literal. Got ~a" func-type)))

      ;; Continued Case 1 logic (Function Type)
      ;; Verify argument count
      (unless (= (length args-exprs) (length signature-params))
        (error 'crisp-signature-arity-error :expected (length signature-params) :inferred (length args-exprs)))

      ;; Analyze and check arguments
      (let ((arg-nodes
             (loop for arg-expr in args-exprs
                   for expected-type in signature-params
                   for i from 0
                   collect (let ((node (analyze-expression arg-expr env context location)))
                             ;; Type check
                             (unless (equal (semantic-node-type node) expected-type)
                               (error 'crisp-type-error :expected expected-type :inferred (semantic-node-type node) :source-location location))
                             node))))
        (make-semantic-funcall
         :func-node func-node
         :type signature-return-type ; e.g. (int)
         :args arg-nodes
         :source-location location)))))

(defun analyze-quote (expr env context location)
  (declare (ignore env context))
  (let ((val (second expr)))
    (cond
     ((keywordp val) (make-semantic-literal :value-type 'keyword :value val :source-location location))
     ((symbolp val) (make-semantic-literal :value-type 'symbol :value val :source-location location))
     (t (make-semantic-literal :value-type 'quote :value val :source-location location)))))

(defun analyze-sizeof-expression (expr env context location)
  (declare (ignore env context))
  (unless (= (length expr) 2)
    (error "sizeof expects exactly 1 argument: (sizeof type)"))
  (let* ((raw-type (second expr))
         (type-spec (parse-type-specifier raw-type)))
    (unless (valid-type-p type-spec)
      (error 'crisp-unknown-type-error :type-name raw-type :source-location location))
    (make-semantic-sizeof :type 'ulong
                          :target-type type-spec
                          :source-location location)))

(defun analyze-compiler-no-op (expr env context location)
  "Analyzes a (compiler-no-op) form, which results in a void literal.
   Used by compile-time macros (c-t-assert, c-t-output) to emit no code."
  (declare (ignore expr env context))
  (make-semantic-literal :value-type 'void :value nil :source-location location))

(defun analyze-nested-def-function (expr env context location)
  "Analyzes a nested `(def-function ...)` expression (e.g. from a template)."
  (declare (ignore env))
  (unless (compiler-context-allow-nested-def-function context)
    (error "Unsupported form 'DEF-FUNCTION' found in function body."))

  (unless (and *current-module* *current-builder*)
    (error "Cannot compile nested def-function without active LLVM context."))

  ;; Compile the function as a top-level form
  (compile-toplevel-form expr location *current-module* *current-builder* *current-di-builder* *current-di-compile-unit* *current-location-map*)

  ;; Return a void literal so it doesn't affect the expression value
  (make-semantic-literal :value-type 'void :value nil :source-location location))

(defun analyze-template-instantiation (expr env context location)
  "Analyzes a `(template-instantiation ...)` form, allowing nested def-functions."
  (let ((old-allow (compiler-context-allow-nested-def-function context))
        (body (second expr)))
    (setf (compiler-context-allow-nested-def-function context) t)
    (unwind-protect
        (progn
         (log:info "ANALYZE-TEMPLATE-INSTANTIATION: Body=~a" body)
         ;; Eval the body to ensure macros (defmacro) and struct definitions (eval-when)
         ;; are registered in the current environment BEFORE analysis proceeds.
         ;; This allows subsequent forms in the function to usage the newly defined macros.
         ;; This allows subsequent forms in the function to usage the newly defined macros.
         (eval body)

         (let ((sym (find-symbol "MAKE-POINT_FLOAT" "CRISP-LANGUAGE")))
           (if sym
               (log:info "Check: MAKE-POINT_FLOAT in CRISP-LANGUAGE. Macro? ~a" (macro-function sym))
               (log:info "Check: MAKE-POINT_FLOAT NOT FOUND in CRISP-LANGUAGE")))

         ;; The body is typically a PROGN or a single form.
         ;; We analyze it recursively to generate IR for functions.
         (analyze-expression body env context location))
      ;; Cleanup
      (setf (compiler-context-allow-nested-def-function context) old-allow))))

(defun analyze-eval-when (expr env context location)
  "Analyzes (eval-when ...) forms by ignoring them in the runtime IR.
   Side effects (like struct registration) should have already occurred during macro expansion."
  (declare (ignore expr env context))
  (make-semantic-literal :value-type 'void :value nil :source-location location))

(defun analyze-is-set-expression (expr env context location)
  "Analyzes (is-set? var). Returns 1 (true) if var is bound in env, 0 (false) otherwise."
  (declare (ignore context))
  (let ((var (second expr)))
    (unless (symbolp var)
      (error "is-set? expects a symbol, got ~s" var))
    ;; Since this is a compile-time check for optional parameters in specialized templates,
    ;; the 'env' contains *only* the parameters present for this specific specialization.
    (if (find-variable-in-env var env)
        (make-semantic-literal :value-type 'int :value 1 :source-location location)
        (make-semantic-literal :value-type 'int :value 0 :source-location location))))


(defun analyze-length-tilde-expression (expr env context location)
  "Analyzes (length~ arr).
   For (array T N): returns compile-time constant N as ulong literal.
   For tensor/vector/matrix types: dispatches to the runtime length~ accessor.
   Endeavour 222: so does a soa-vector (its record's length field, in elements).
   Signals crisp-compiler-error if argument is none of the above."
  (unless (= (length expr) 2)
    (error 'crisp-compiler-error
      :message "length~ expects exactly 1 argument: (length~ arr)"
      :source-location location))
  (let* ((arg-node (analyze-expression (second expr) env context location))
         (raw-type (semantic-node-type arg-node))
         (arg-type (resolve-type-alias
                    (if (and (listp raw-type) (= (length raw-type) 1) (listp (first raw-type)))
                        (first raw-type)
                        raw-type)))
         ;; Expand vector/matrix sugar so we can inspect the canonical form
         (expanded (expand-storage-handle-type-specifier (resolve-type-alias arg-type)))
         ;; A type is tensor-like if it's a mangled tensor symbol, a canonical (tensor ...) list,
         ;; or if expanding it yields a (tensor ...) list (i.e. vector/matrix sugar).
         (is-tensor (let ((resolved (resolve-type-alias arg-type)))
                      (or (and (symbolp resolved)
                               (let* ((parts (unmangle-template-struct-name resolved))
                                      (base (first parts)))
                                 (and base (string-equal (symbol-name base) "TENSOR"))))
                          (and (listp resolved)
                               (symbolp (first resolved))
                               (string-equal (symbol-name (first resolved)) "TENSOR"))
                          ;; VECTOR / MATRIX expand to (tensor ...) via expand-storage-handle-type-specifier
                          (and (listp expanded)
                               (symbolp (first expanded))
                               (string-equal (symbol-name (first expanded)) "TENSOR"))))))
    (cond
     ;; Endeavour 222: soa-vector -- the record's runtime length~ accessor
     ((%soa-vector-parts (resolve-type-alias arg-type))
       (log:info "length~~: soa-vector type ~a -> delegating to runtime accessor" arg-type)
       (analyze-function-call 'length~ expr env context location))
     ;; Tensor / vector / matrix: delegate to the runtime length~ accessor
     (is-tensor
       (log:info "length~~: tensor/vector/matrix type ~a -> delegating to runtime accessor" arg-type)
       (analyze-function-call 'length~ expr env context location))
     ;; Fixed-size array: compile-time constant
     ((%array-type-p arg-type)
       (let* ((n-raw (third arg-type))
              (n (etypecase n-raw
                   (integer n-raw)
                   (symbol (parse-integer (symbol-name n-raw))))))
         (log:info "length~~: array type ~a -> N=~a" arg-type n)
         (make-semantic-literal :value-type 'ulong
                                :value (coerce n '(unsigned-byte 64))
                                :source-location location)))
     ;; Neither: error
     (t
       (error 'crisp-compiler-error
         :message (format nil "length~~ requires an (array T N), tensor, vector, matrix or soa-vector type, got ~a"
                    arg-type)
         :source-location location)))))


;;;; ===========================================================================================
;;;; Endeavour 180 -- loop unrolling.  tests/spec/180-loop-unroll/loop-unroll.md
;;;;
;;;;   (dotimes (k n) (declare (unroll 4)) ...)      unroll by 4, LLVM adds the remainder loop
;;;;   (dotimes (k 8) (declare (unroll t)) ...)      unroll fully (constant trip count only)
;;;;   (loop-vector-stride v (i) (declare (unroll nil)) ...)   never unroll
;;;;   (reduce-vec #'+ v 0.0 out :unroll 2)          passed to its loop-vector-stride
;;;;
;;;; Unrolling is CODEGEN ONLY: the declaration becomes !llvm.loop metadata on the loop's latch
;;;; branch and LLVM does the work.  The analyzer strips the declaration off the body and records it
;;;; on the node (semantic-dotimes-unroll); ANF and AD see the declaration as an inert form.
;;;; loop-vector-stride with no declaration gets the STREAM DEFAULT: a byte budget in flight per
;;;; thread, from the hardware profile's :stream-bytes-in-flight (endeavour 182; 180 kept it in a
;;;; per-target constant).
;;;; ===========================================================================================

(defun %declaration-spec-named-p (spec name)
  "Endeavour 180.  T when SPEC, one spec of a (declare ...) form, is a list headed by a symbol
   named NAME (compared by name, so the reading package does not matter)."
  (and (consp spec) (symbolp (car spec)) (string-equal (symbol-name (car spec)) name)))

(defun %parse-unroll-spec (spec head location)
  "Endeavour 180.  Parses one (unroll V) declaration SPEC on the loop headed HEAD.  V is a positive
   integer literal (unroll by V), t (unroll fully) or nil (never unroll).  Returns (:count V),
   (:full) or (:disable); anything else is a compile error."
  (unless (and (consp (cdr spec)) (null (cddr spec)))
    (error 'crisp-compiler-error
      :message (format nil "~(~a~): malformed unroll declaration ~s -- expected (unroll N), (unroll t) or (unroll nil)."
                       head spec)
      :source-location location))
  (let ((v (second spec)))
    (cond ((and (integerp v) (plusp v)) (list :count v))
          ((and (symbolp v) (string= (symbol-name v) "T")) (list :full))
          ((and (symbolp v) (string= (symbol-name v) "NIL")) (list :disable))
          (t (error 'crisp-compiler-error
               :message (format nil "~(~a~): in (unroll ~s), the unroll factor must be a positive integer literal, t (unroll fully) or nil (never unroll)."
                                head v)
               :source-location location)))))

(defun %split-loop-body-declarations (body-forms head location)
  "Endeavour 180.  Splits the leading (declare ...) forms off a counted loop's BODY-FORMS.  A loop
   body accepts ONE declaration: (unroll V) -- or (%unroll-default VEC), which only
   loop-vector-stride's expansion writes.  Any other declaration, or a second unroll, is a compile
   error naming the loop HEAD.  Returns (values remaining-body spec), where spec is NIL (none),
   (:count N), (:full), (:disable) or (:stream VEC-FORM)."
  (let* ((decls (loop for f in body-forms
                      while (and (consp f) (symbolp (car f))
                                 (string-equal (symbol-name (car f)) "DECLARE"))
                      collect f))
         (rest (nthcdr (length decls) body-forms))
         (spec nil))
    (dolist (s (loop for d in decls append (rest d)))
      (cond
       ((%declaration-spec-named-p s "UNROLL")
        (when (and spec (not (eq (first spec) :stream)))
          (error 'crisp-compiler-error
            :message (format nil "~(~a~): more than one unroll declaration on one loop -- write one (unroll ...)."
                             head)
            :source-location location))
        (setf spec (%parse-unroll-spec s head location)))
       ((%declaration-spec-named-p s "%UNROLL-DEFAULT")
        (unless spec (setf spec (list :stream (second s)))))
       (t
        (error 'crisp-compiler-error
          :message (format nil "~(~a~): only (unroll ...) may be declared at the start of a loop body, but found (declare ~s)."
                           head s)
          :source-location location))))
    (log:debug "180: ~a body declarations ~s -> unroll ~s" head decls spec)
    (values rest spec)))

(defun %loop-trip-count-constant-p (node)
  "Endeavour 180.  T when every operand of the counted loop NODE (a semantic-dotimes or
   semantic-loop-variant) is a literal, so its trip count is known at compile time."
  (flet ((lit-or-absent (n) (or (null n) (semantic-literal-p n))))
    (and (lit-or-absent (semantic-dotimes-limit-node node))
         (lit-or-absent (semantic-dotimes-stride-node node))
         (or (not (semantic-loop-variant-p node))
             (and (lit-or-absent (semantic-loop-variant-init-node node))
                  (lit-or-absent (semantic-loop-variant-factor-node node)))))))

(defun %stream-element-bytes (vec-form env context location)
  "Endeavour 180.  The size in bytes of VEC-FORM's element type, or NIL when it is not a
   registered scalar type (a struct element, say).  Used for loop-vector-stride's stream default;
   never an error -- an unknown size only means no default."
  (handler-case
      (let* ((elem (resolve-type-alias
                    (semantic-node-type
                     (analyze-expression (list (intern "~" (find-package :crisp-language)) vec-form 0)
                                         env context location))))
             (ct (and (symbolp elem) (gethash elem *crisp-types*)))
             (bits (and ct (crisp-type-size ct))))
        (when (and bits (plusp bits)) (ceiling bits 8)))
    (error (e)
      (log:debug "180: no stream default for ~s -- element size unknown (~a)" vec-form e)
      nil)))

(defun %resolve-unroll-spec (spec node head env context location)
  "Endeavour 180.  Turns the parsed SPEC of the loop NODE into what the node keeps: checks that
   (unroll t) has a constant trip count, and sizes the stream default from the vector's element
   type -- (:stream VEC-FORM) becomes (:stream BYTES), or NIL when the size is unknown."
  (ecase (first spec)
    ((:count :disable) spec)
    (:full
     (unless (%loop-trip-count-constant-p node)
       (error 'crisp-compiler-error
         :message (format nil "~(~a~): (unroll t) unrolls a loop fully, so its trip count must be a compile-time constant -- here it is computed at run time.  Use (unroll N) for a factor."
                          head)
         :source-location location))
     spec)
    (:stream
     (let ((bytes (%stream-element-bytes (second spec) env context location)))
       (when bytes (list :stream bytes))))))

(defun %analyze-loop-with-unroll (analyzer expr env context location)
  "Endeavour 180.  Runs the counted-loop ANALYZER on EXPR with its body's leading declarations
   stripped, then records the unroll request on the node it returns.  The loop's own analysis
   never sees a declaration.
   Endeavour 184: every dotimes-family loop comes through here, so this is also where
   return-from-loop learns which loop it is in.
     D2 -- a + loop whose own body exits early is refused: a + loop promises a uniform trip count.
   Endeavour 194: D4 is now judged AFTER the body (%194-judge-loop), against the uniformity of the
   loop's exits, which only the analysis of the body can tell.  The body runs with a fresh
   %194-loop-record; what it recorded also goes to the enclosing loop, which an exit of its own would
   strand before this whole loop."
  (let ((plus-p (%rfl-plus-loop-p expr))
        (exits-p (%rfl-free-in-forms-p (cddr expr))))
    (log:debug "184 loop ~a: plus-p=~a exits-early=~a" (%rfl-head-name expr) plus-p exits-p)
    (when (and plus-p exits-p)
      (error 'crisp-compiler-error
        :message (format nil "return-from-loop cannot appear in ~(~a~).  A + loop promises a uniform trip count -- every thread of the workgroup runs the same iterations -- and an early exit taken per thread breaks that promise.  Use the plain form, ~(~a~), for a loop that may end early."
                         (%rfl-head-name expr)
                         (subseq (%rfl-head-name expr) 0 (1- (length (%rfl-head-name expr)))))
        :source-location location))
    (let ((outer *194-loop*)
          (record (make-%194-loop-record))
          (node nil))
      (let ((*loop-exit-context* (if plus-p :plus :plain))
            (*194-loop* record)
            (*194-loop-level* :uniform))
        (multiple-value-bind (body spec)
            (%split-loop-body-declarations (cddr expr) (car expr) location)
          (setf node (funcall analyzer
                              (if (eq body (cddr expr)) expr (list* (car expr) (cadr expr) body))
                              env context location))
          (when (and spec (semantic-dotimes-p node))
            (setf (semantic-dotimes-unroll node)
                  (%resolve-unroll-spec spec node (car expr) env context location)))))
      (let ((level (%194-judge-loop record)))
        (log:debug "194 loop ~a: exits ~s -> ~a; ~d barrier/collective event(s), ~d set!"
                   (%rfl-head-name expr) (%194-loop-record-exits record) level
                   (length (%194-loop-record-events record)) (length (%194-loop-record-sets record))))
      (when outer
        (setf (%194-loop-record-events outer)
              (append (mapcar (lambda (ev) (list (first ev) (second ev) (third ev) t))
                              (%194-loop-record-events record))
                      (%194-loop-record-events outer)))
        (setf (%194-loop-record-sets outer)
              (append (%194-loop-record-sets record) (%194-loop-record-sets outer))))
      node)))

(defun %rfl-head-name (form)
  "The SYMBOL-NAME of FORM's head when FORM is a cons headed by a symbol, else NIL.  Endeavour 184."
  (and (consp form) (symbolp (car form)) (symbol-name (car form))))

(defun %rfl-free-in-forms-p (forms)
  "Endeavour 184: T when the SURFACE forms FORMS contain a (return-from-loop) that belongs to the loop
   whose body they are -- one not inside a nested dotimes-family loop, which would own it instead.
   Lexical, like the construct: it does not look inside called functions.  Quoted data is skipped."
  (labels ((walk (x)
             (let ((h (%rfl-head-name x)))
               (cl:cond
                 ((not (consp x)) nil)
                 ((and h (string= h "RETURN-FROM-LOOP")) t)
                 ((and h (string= h "QUOTE")) nil)
                 ((and h (member h *dotimes-family-names* :test #'string=)) nil)
                 (t (loop for tail on x thereis (walk (car tail))))))))
    (some #'walk forms)))

(defun %rfl-plus-loop-p (expr)
  "T when EXPR is headed by a + loop (dotimes+, dec-times+, ...).  Endeavour 184 D2."
  (let ((h (%rfl-head-name expr)))
    (and h (plusp (length h)) (char= (cl:char h (1- (length h))) #\+))))

(defun analyze-return-from-loop-expression (expr env context location)
  "Analyzes (return-from-loop).  Endeavour 184 D1-D3: legal only in the body of a dotimes or a non-+
   172 variant, lexically.  Returns a semantic-return-from-loop node (type void).
   Endeavour 194: records the exit's uniformity -- the lowest condition between it and its loop
   (*194-loop-level*) -- for %194-judge-loop."
  (declare (ignore env context))
  (unless (= (length expr) 1)
    (error 'crisp-compiler-error
      :message (format nil "return-from-loop takes no arguments, got ~a.  It leaves the loop and yields no value -- store a result in a variable before leaving." (1- (length expr)))
      :source-location location))
  (cl:case *loop-exit-context*
    (:plain
     (when *194-loop*
       (push *194-loop-level* (%194-loop-record-exits *194-loop*)))
     (make-semantic-return-from-loop :type 'void :source-location location))
    (:plus
     ;; Normally refused at the loop by %analyze-loop-with-unroll; this is the backstop.
     (error 'crisp-compiler-error
       :message "return-from-loop cannot appear in a + loop.  A + loop promises a uniform trip count, and an early exit taken per thread breaks that promise.  Use the plain form for a loop that may end early."
       :source-location location))
    (t
     (error 'crisp-compiler-error
       :message "return-from-loop has no enclosing loop.  It leaves the innermost dotimes-family loop (dotimes, dec-times, do-power-step, ...) that LEXICALLY contains it.  A function called from inside a loop cannot leave its caller's loop."
       :source-location location))))

(defun %rfl-wrap-stride-analyzer (name analyzer)
  "Endeavour 184 D3: wraps the analyser of the stride loop NAME so that a return-from-loop belonging to
   it is refused.  A stride loop expands into a hidden dotimes; without this, return-from-loop would
   silently leave that hidden loop."
  (lambda (expr env context location)
    (when (%rfl-free-in-forms-p (cdr expr))
      (error 'crisp-compiler-error
        :message (format nil "return-from-loop cannot leave a stride loop (~(~a~)).  The stride loop decides which elements each thread visits, and leaving it early would silently skip elements.  To stop early over part of the work, write a dotimes inside the stride body and leave that." name)
        :source-location location))
    (funcall analyzer expr env context location)))

(defun analyze-dotimes-expression (expr env context location)
  "Analyzes (dotimes (var limit [stride]) body...).
   VAR is bound as the limit's type (int, ulong, etc.) in the body.
   STRIDE is optional; defaults to literal 1 of the limit's type.
   Endeavour 180: a leading (declare (unroll ...)) in the body is the loop's unroll request.
   Returns a semantic-dotimes node (type void)."
  (%analyze-loop-with-unroll #'%analyze-dotimes-core expr env context location))

(defun %analyze-dotimes-core (expr env context location)
  "Analyzes (dotimes (var limit [stride]) body...).
   VAR is bound as the limit's type (int, ulong, etc.) in the body.
   STRIDE is optional; defaults to literal 1 of the limit's type.
   Returns a semantic-dotimes node (type void).
   Endeavour 180: the CORE of analyze-dotimes-expression -- called with the body's leading declarations already
   stripped by %analyze-loop-with-unroll, which records the unroll request on the node."
  (unless (and (>= (length expr) 2) (listp (second expr)) (>= (length (second expr)) 2))
    (error 'crisp-compiler-error
      :message "Malformed dotimes: expected (dotimes (var limit [stride]) body...)"
      :source-location location))
  (let* ((binding (second expr))
         (var-name (first binding))
         (limit-form (second binding))
         (stride-form (third binding)) ;; NIL when omitted
         (body-forms (cddr expr))
         ;; Analyze limit
         (limit-node (analyze-expression limit-form env context (append location '(0))))
         (limit-type (get-single-value-type limit-node))
         (limit-ct (gethash limit-type *crisp-types*)))
    ;; Validate: limit must be a registered integer type
    (unless (and limit-ct (member (crisp-type-category limit-ct)
                                  '(:signed-int :unsigned-int)))
      (error 'crisp-compiler-error
        :message (format nil "dotimes limit must be an integer type, got ~a" limit-type)
        :source-location location))
    ;; Analyze stride if provided
    ;; Analyze stride if provided
    (let ((stride-node (when stride-form
                             (analyze-expression stride-form env context (append location '(0 1))))))
      ;; Endeavour 172: a literal stride of 0 (or negative) can never advance the loop variable
      ;; -- that is an unbounded loop, which Crisp forbids.  (A stride computed at runtime is
      ;; caught by the codegen guard instead: it runs ZERO iterations.)
      (when (and stride-node (semantic-literal-p stride-node)
                 (integerp (semantic-literal-value stride-node))
                 (< (semantic-literal-value stride-node) 1))
        (error 'crisp-compiler-error
          :message (format nil "dotimes: stride must be greater than 0, got ~a"
                           (semantic-literal-value stride-node))
          :source-location location))
      ;; Check uniformity
      (let* ((limit-uniformity (calculate-uniformity-state limit-node env))
             (stride-uniformity (if stride-node (calculate-uniformity-state stride-node env) :uniform))
             (bound-uniformity (%uniformity-join (list limit-uniformity stride-uniformity))))
        ;; Extend env: bind var as the limit's type, inheriting uniformity from the limit
        ;; Endeavour 194: a trip count that is not uniform divides threads exactly like a branch, so the
        ;; body is analysed in that scope -- barriers / collectives refused by level -- not only tainted.
        (let* ((body-env (cons (make-parameter-def :name var-name :type limit-type :kind :local :uniformity limit-uniformity) env))
               (body-nodes (%194-call-in-scope
                            bound-uniformity :loop-bound
                            (lambda ()
                              (analyze-body-expressions body-forms body-env context (append location '(1)))))))
          (make-semantic-dotimes :type 'void
                                 :var-name var-name
                                 :limit-node limit-node
                                 :stride-node stride-node
                                 :body body-nodes
                                 :source-location location))))))

(defun analyze-dotimes+-expression (expr env context location)
  "Strictly checks that the limit (and stride) are workgroup-uniform."
  (let* ((binding (second expr))
         (limit-form (second binding))
         (stride-form (third binding))
         (limit-node (analyze-expression limit-form env context (append location '(0))))
         (stride-node (when stride-form (analyze-expression stride-form env context (append location '(0 1)))))
         (limit-uniformity (calculate-uniformity-state limit-node env))
         (stride-uniformity (if stride-node (calculate-uniformity-state stride-node env) :uniform)))
    (unless (and (eq limit-uniformity :uniform) (eq stride-uniformity :uniform))
      (error 'crisp-compiler-error
        :message "dotimes+ requires provably uniform limit and stride."
        :source-location location))
    (analyze-dotimes-expression expr env context location)))


;;; ---------------------------------------------------------------------------
;;; Endeavour 172 -- the dotimes family: dec-times, dec-times-by-half / -by-factor,
;;; do-times-by-doubling / -by-multiply, do-power-step, dec-power-step, each with a +
;;; variant.  Decisions D1-D7: tests/spec/172-do-times-variants/do-times-variants.md
;;; ---------------------------------------------------------------------------
(defparameter *loop-variant-specs*
  ;; head                   kind           operand roles (in binding order)
  '(("DEC-TIMES"            :dec-times     (:n &optional :stride))
    ("DEC-TIMES-BY-HALF"    :dec-by-factor (:n))
    ("DEC-TIMES-BY-FACTOR"  :dec-by-factor (:n :factor))
    ("DO-TIMES-BY-DOUBLING" :multiply      (:init :n))
    ("DO-TIMES-BY-MULTIPLY" :multiply      (:init :n :factor))
    ("DO-POWER-STEP"        :power-up      (:n))
    ("DEC-POWER-STEP"       :power-down    (:n)))
  "Endeavour 172: per-head lowering kind and operand roles.  The + variant of each head
   shares its entry (the trailing + is stripped before lookup).")

(defun %loop-variant-role-name (role)
  "Display name of a loop-variant operand role: N, init, stride or factor."
  (if (eq role :n) "N" (string-downcase (symbol-name role))))

(defun %loop-variant-usage (head-name roles)
  "The usage text for a loop-variant head, e.g. (dec-times (i N [stride]) body...)."
  (let ((parts (loop with opt = nil
                     for r in roles
                     if (eq r '&optional)
                       do (setf opt t)
                     else
                       collect (let ((nm (%loop-variant-role-name r)))
                                 (if opt (format nil "[~a]" nm) nm)))))
    (format nil "(~(~a~) (i~{ ~a~}) body...)" head-name parts)))

(defun %analyze-loop-variant-operand (form role head-name env context location)
  "Analyzes one loop-variant operand and enforces D2 and the literal half of D3.
   A non-negative integer literal becomes a ulong literal node; a negative literal, a signed
   or a float operand is an error.  Literal gates: init and stride must be greater than 0,
   factor greater than 1.  Returns the analyzed node."
  (let ((role-name (%loop-variant-role-name role))
        (node nil))
    (cond
      ((integerp form)
       (when (minusp form)
         (error 'crisp-compiler-error
                :message (format nil "~(~a~): ~a must be an unsigned integer (a non-negative literal), got ~a"
                                 head-name role-name form)
                :source-location location))
       (setf node (make-semantic-literal :value-type 'ulong :value form :source-location location)))
      (t
       (setf node (analyze-expression form env context location))
       (let* ((ty (get-single-value-type node))
              (ct (gethash ty *crisp-types*)))
         (unless (and ct (eq (crisp-type-category ct) :unsigned-int))
           (error 'crisp-compiler-error
                  :message (format nil "~(~a~): ~a must be an unsigned integer type, got ~a"
                                   head-name role-name ty)
                  :source-location location)))))
    ;; D3, literal half.  (The runtime half is the codegen guard: zero iterations.)
    (when (and (semantic-literal-p node) (integerp (semantic-literal-value node)))
      (let ((v (semantic-literal-value node)))
        (when (and (member role '(:init :stride)) (< v 1))
          (error 'crisp-compiler-error
                 :message (format nil "~(~a~): ~a must be greater than 0, got ~a" head-name role-name v)
                 :source-location location))
        (when (and (eq role :factor) (< v 2))
          (error 'crisp-compiler-error
                 :message (format nil "~(~a~): factor must be greater than 1, got ~a" head-name v)
                 :source-location location))))
    node))

(defun analyze-loop-variant-expression (expr env context location)
  "Analyzes a dotimes-family variant (dec-times, do-times-by-doubling, ... and the + forms;
   endeavour 172).  Endeavour 180: a leading (declare (unroll ...)) in the body is the loop's
   unroll request.  Returns a semantic-loop-variant."
  (%analyze-loop-with-unroll #'%analyze-loop-variant-core expr env context location))

(defun %analyze-loop-variant-core (expr env context location)
  "Analyzes every dotimes variant and its + form (endeavour 172):
     (dec-times            (i N [stride]) body...)    i = ((N-1)/s)*s ... 0, the exact reverse of dotimes
     (dec-times-by-half    (i N) body...)             i = N, N/2, ... 1
     (dec-times-by-factor  (i N factor) body...)      i = N, N/f, ... >= 1
     (do-times-by-doubling (i init N) body...)        i = init, 2*init, ... <= N
     (do-times-by-multiply (i init N factor) body...) i = init, init*f, ... <= N
     (do-power-step        (i N) body...)             i = 1, 2, 4, ... < N
     (dec-power-step       (i N) body...)             i = largest power of 2 below N, ... 1
   Operands must be unsigned (D2); literal gates per D3.  A + form requires every operand to
   be provably uniform (D5).  The loop variable takes N's type and the combined uniformity of
   all operands.  Returns a semantic-loop-variant.
   Endeavour 180: the CORE of analyze-loop-variant-expression -- called with the body's leading declarations already
   stripped by %analyze-loop-with-unroll, which records the unroll request on the node."
  (let* ((head (car expr))
         (head-name (symbol-name head))
         (plus-p (and (> (length head-name) 1)
                      (char= (cl:char head-name (1- (length head-name))) #\+)))
         (base-name (if plus-p (subseq head-name 0 (1- (length head-name))) head-name))
         (spec (find base-name *loop-variant-specs* :key #'first :test #'string-equal))
         (kind (second spec))
         (roles (third spec))
         (required (loop for r in roles until (eq r '&optional) collect r))
         (all-roles (remove '&optional roles))
         (binding (and (consp (cdr expr)) (second expr))))
    (unless spec
      (error 'crisp-compiler-error
             :message (format nil "Internal: no loop-variant spec for ~a" head-name)
             :source-location location))
    (unless (and (consp binding) (symbolp (first binding))
                 (<= (1+ (length required)) (length binding) (1+ (length all-roles))))
      (error 'crisp-compiler-error
             :message (format nil "Malformed ~(~a~): expected ~a"
                              head-name (%loop-variant-usage base-name roles))
             :source-location location))
    (let* ((var-name (first binding))
           (operand-forms (rest binding))
           (nodes (loop for form in operand-forms
                        for role in all-roles
                        for k from 1
                        collect (cons role (%analyze-loop-variant-operand
                                            form role base-name env context
                                            (append location (list 0 k))))))
           (n-node (cdr (assoc :n nodes)))
           (var-type (get-single-value-type n-node))
           (states (mapcar (lambda (p) (cons (car p) (calculate-uniformity-state (cdr p) env)))
                           nodes))
           ;; Endeavour 194: %uniformity-join, so warp-uniform operands give a warp-uniform loop.
           (combined (%uniformity-join (mapcar #'cdr states))))
      (log:debug "~a: kind ~s, var ~a : ~a, operand uniformity ~s" head-name kind var-name var-type states)
      (when plus-p
        (let ((bad (find-if-not (lambda (s) (eq (cdr s) :uniform)) states)))
          (when bad
            (error 'crisp-compiler-error
                   :message (format nil "~(~a~) requires every operand to be provably uniform; ~a is ~(~a~).~@[ ~a~]"
                                    head-name (%loop-variant-role-name (car bad)) (cdr bad)
                                    (when (eq (cdr bad) :unknown)
                                      "Use (declare (uniform ...)) if it is uniform."))
                   :source-location location))))
      (let* ((body-env (cons (make-parameter-def :name var-name :type var-type :kind :local
                                                 :uniformity combined)
                             env))
             ;; Endeavour 194: analysed in the scope its operands give it, like dotimes.
             (body-nodes (%194-call-in-scope
                          combined :loop-bound
                          (lambda ()
                            (analyze-body-expressions (cddr expr) body-env context (append location '(1)))))))
        (make-semantic-loop-variant :type 'void
                                    :var-name var-name
                                    :var-type var-type
                                    :kind kind
                                    :limit-node n-node
                                    :stride-node (cdr (assoc :stride nodes))
                                    :init-node (cdr (assoc :init nodes))
                                    :factor-node (cdr (assoc :factor nodes))
                                    :body body-nodes
                                    :source-location location)))))

(defun register-loop-variant-analyzers ()
  "Endeavour 172: registers analyze-loop-variant-expression for every dotimes variant and its
   + form, under BOTH :crisp-language and :crisp.compiler (as dotimes is).  Called from
   register-control-analyzers, so it survives initialize-compiler's clrhash."
  (dolist (name (remove-if (lambda (n) (member n '("DOTIMES" "DOTIMES+") :test #'string=))
                           *dotimes-family-names*))
    (dolist (pkg (list (find-package :crisp-language) (find-package :crisp.compiler)))
      (when pkg
        (setf (gethash (intern name pkg) *expression-analyzers*) #'analyze-loop-variant-expression))))
  (log:debug "registered ~d loop-variant analyzers" (- (length *dotimes-family-names*) 2)))

(defun analyze-while-expression (expr env context location)
  "Analyzes (while condition body...).
   Returns a semantic-while node (type void)."
  (unless (>= (length expr) 2)
    (error 'crisp-compiler-error
      :message "Malformed while: expected (while condition body...)"
      :source-location location))
  (let* ((condition-form (second expr))
         (body-forms (cddr expr))
         (condition-node (analyze-expression condition-form env context (append location '(0))))
         (condition-type (get-single-value-type condition-node))
         (condition-ct (gethash condition-type *crisp-types*)))
    (unless (and condition-ct (member (crisp-type-category condition-ct)
                                      '(:boolean :signed-int :unsigned-int)))
      (error 'crisp-compiler-error
        :message (format nil "while condition must be a boolean or integer type, got ~a" condition-type)
        :source-location location))
    (let ((body-nodes (analyze-body-expressions body-forms env context (append location '(1)))))
      (make-semantic-while :type 'void
                           :condition-node condition-node
                           :body body-nodes
                           :source-location location))))

(defun analyze-uniformity-state (expr env context location)
  (unless (= (length expr) 2)
    (error 'crisp-compiler-error :message "uniformity-state expects 1 argument" :source-location location))
  ;; Evaluate the expression for its uniformity state (compile time)
  (let* ((arg-node (analyze-expression (second expr) env context (append location '(1))))
         (state (calculate-uniformity-state arg-node env)))
    (make-semantic-literal :value-type 'keyword :value state :source-location location)))

(defun analyze-provably-uniform? (expr env context location)
  (unless (= (length expr) 2)
    (error 'crisp-compiler-error :message "provably-uniform? expects 1 argument" :source-location location))
  (let* ((arg-node (analyze-expression (second expr) env context (append location '(1))))
         (state (calculate-uniformity-state arg-node env)))
    ;; Endeavor 124 (AD issues) B: Crisp represents booleans as int (comparisons
    ;; fold to int 1/0; the if-DCE treats 0/NIL as false). Returning an int 1/0
    ;; literal — rather than a 'boolean t/NIL literal that has no LLVM type —
    ;; keeps this compile-time predicate MATERIALIZABLE, so it survives being
    ;; recomputed inside a backward kernel's forward-recompute let-binding.
    (make-semantic-literal :value-type 'int :value (if (eq state :uniform) 1 0) :source-location location)))

(defun analyze-provably-divergent? (expr env context location)
  (unless (= (length expr) 2)
    (error 'crisp-compiler-error :message "provably-divergent? expects 1 argument" :source-location location))
  (let* ((arg-node (analyze-expression (second expr) env context (append location '(1))))
         (state (calculate-uniformity-state arg-node env)))
    ;; See analyze-provably-uniform? — int 1/0 (Crisp's bool repr), not 'boolean.
    (make-semantic-literal :value-type 'int :value (if (eq state :divergent) 1 0) :source-location location)))



(defun analyze-to-workgroup-uniform (expr env context location)
  "Analyzes (to-workgroup-uniform X), legal only as a let initializer.
   Endeavour 194 (F7): it BROADCASTS -- local thread 0's X reaches every thread through workgroup memory
   and a barrier -- so it is a barrier: refused where only some threads arrive, and recorded for loop
   exits and call sites like one."
  (unless *to-uniform-allowed*
    (error 'crisp-compiler-error
      :message "to-workgroup-uniform may only be used as the initializer of a let binding, e.g. (let ((u (to-workgroup-uniform ...))) ...)."
      :source-location location))
  (unless (= (length expr) 2)
    (error 'crisp-compiler-error :message "to-workgroup-uniform expects 1 argument" :source-location location))
  (%194-note :barrier "to-workgroup-uniform" location)
  (when *in-divergent-conditional*
    (%194-barrier-refusal "to-workgroup-uniform (it broadcasts through a barrier)" "workgroup" location))
  (let* ((val-node (let ((*to-uniform-allowed* nil))
                     (analyze-expression (second expr) env context (append location '(1)))))
         (type (get-single-value-type val-node)))
    (make-semantic-to-workgroup-uniform :type type :value-node val-node :source-location location)))

;; src/analysis/control.lisp
(defun analyze-to-warp-uniform (expr env context location)
  "Analyzes (to-warp-uniform X), legal only as a let initializer.
   Endeavour 194 (F7): it BROADCASTS lane 0's X to its warp with a shuffle, so it is a warp collective:
   refused where lanes of a warp may have split, and recorded like one."
  (unless *to-uniform-allowed*
    (error 'crisp-compiler-error
      :message "to-warp-uniform may only be used as the initializer of a let binding, e.g. (let ((u (to-warp-uniform ...))) ...)."
      :source-location location))
  (unless (= (length expr) 2)
    (error 'crisp-compiler-error :message "to-warp-uniform expects 1 argument" :source-location location))
  (%shuffle-check-not-divergent "to-warp-uniform (it broadcasts with a shuffle)" location)
  (let* ((val-node (let ((*to-uniform-allowed* nil))
                     (analyze-expression (second expr) env context (append location '(1)))))
         (type (get-single-value-type val-node)))
    ;; Endeavour 219: a bool (a comparison, usually) is i32 0/1 -- broadcast it as the int it was before
    ;; 219, then cast the uniform result back to bool so the binding keeps its type.
    (when (%bool-type-p type)
      (log:debug "219: to-warp-uniform of a bool broadcasts it as int, result cast back to bool")
      (return-from analyze-to-warp-uniform
        (create-implicit-cast
         (make-semantic-to-warp-uniform :type 'int
                                        :value-node (create-implicit-cast val-node 'int location)
                                        :source-location location)
         'bool location)))
    (unless (member (resolve-type-alias type) *shuffle-value-types*)
      (error 'crisp-compiler-error
        :message (format nil "to-warp-uniform broadcasts with a shuffle, which moves ~{~(~a~)~^, ~} -- ~(~a~) is not one of them.  Convert the value to one of those types first."
                         *shuffle-value-types* type)
        :source-location location))
    (make-semantic-to-warp-uniform :type type :value-node val-node :source-location location)))

;; ==========================================================================
;; Endeavor 107 — make stride macros AD-able by expanding them BEFORE the
;; AD pipeline walks the kernel body.
;;
;; Background
;; ----------
;; loop-vector-stride / tensor-stride / grid-stride were implemented as
;; expression analyzers (run during the analysis phase of forward
;; compilation).  But %generate-backward-kernel-ast in src/macros.lisp
;; walks the kernel's RAW source body through `anf-transform` BEFORE the
;; analyzer phase runs.  When the AD pass sees `(tensor-stride A (i) ...)`,
;; it never expands the macro — it falls through to "Function X is not
;; differentiable" once the walk reaches some opcode inside the unexpanded
;; body.  Result: every test that used a stride macro had to be tagged
;; `forward-only`, even when its chain rule was otherwise well-defined.
;;
;; Fix
;; ---
;; Extract the analyzer-time expansion logic into source-to-source helper
;; functions:
;;   %expand-tensor-stride-form         (form ct location)        → expansion
;;   %expand-grid-stride-form           (form location)           → expansion
;;   %expand-loop-vector-stride-form    (form location)           → expansion
;;
;; The analyzers call these helpers (passing the env-resolved CT).  A new
;; AD pre-pass — %expand-stride-macros-in-form — walks the kernel body and
;; rewrites every stride form into its expansion before anf-transform sees
;; it.  The pre-pass resolves CT statically via the kernel's signature-types
;; (no env needed for the bare-symbol case which covers all of 092/093/105).
;;
;; Forward IR is unchanged in shape (the analyzers still drive the forward
;; compile).  Backward IR sees an `if + dotimes + let + set!` tree which AD
;; already knows how to walk.

;; --------------------------------------------------------------------------
;; Source-to-source expansion helpers.  Pure: no env, no analyze-expression.
;; Each takes the source form + (for tensor-stride) the resolved CT, and
;; returns the expanded source form ready for either analyze-expression
;; (forward path) or anf-transform (backward path).


;; ======================================================================
;; Endeavor: stride macros — exact-iter-count rewrite (Group A)
;;
;; Group A is the 1-D family of grid-stride loops that all share the same
;; broken pattern:
;;
;;   (dotimes (k LEN GSIZE)            ; k = 0, GSIZE, 2*GSIZE, ...
;;     (let ((flat (+ k GID)))
;;       (if (< flat LEN) BODY ())))
;;
;; The per-iteration `if (< flat LEN)` is a runtime bounds check that
;; LLVM SCEV can't always remove (the dotimes trip count covers all gid
;; values, so the predicate depends on `gid + k * gsize` and is not
;; loop-invariant).  Hand-written CUDA writes the loop as
;; `for (int i = gid; i < n; i += gstride)` — a single-counter affine
;; loop the unroller / vectorizer handle aggressively.
;;
;; New shape mirrors that:
;;
;;   (let ((iters (if (>= GID LEN)
;;                    (to-ulong 0)
;;                    (+ (to-ulong 1) (/ (- (- LEN (to-ulong 1)) GID) GSIZE)))))
;;     (dotimes (k iters)
;;       (let ((flat (+ GID (* k GSIZE))))
;;         BODY)))
;;
;; iters formula: 1 + floor((len - 1 - gid) / gsize) for gid < len, else 0.
;; The outer guard short-circuits the (len - 1 - gid) underflow when
;; gid >= len or len = 0.
;;
;; Macros covered here (all share the shared helper):
;;   - tensor-stride        — N-D tensor walk (decode flat → coords inside)
;;   - grid-stride          — synthetic N-D walk over a size-list
;;   - hardware-stride
;;       :warp-idx          — 1D warp-strided walk over flattened linear domain
;;   - loop-vector-stride   — 1D walk over a vector (refactor for consistency)
;;
;; AD compatibility: backward walker recognises LET, IF (in let-binding
;; init position), DOTIMES, PROGN — all forms used here.  The IF in the
;; iters compute returns an integer count, not a differentiable value,
;; so AD handles it as straight control flow.

(defun %build-exact-iter-count-form (start-sym stride-sym len-sym cl-pkg)
  "Returns an expression that computes the exact iteration count for a
   grid-stride loop starting at START-SYM and stepping by STRIDE-SYM,
   visiting only positions < LEN-SYM.  All three symbols name ULONG values.

   Formula:
     iters = (start >= len) ? 0
                            : 1 + (len - 1 - start) / stride

   The outer (>= start len) guard short-circuits the (len - 1 - start)
   ulong underflow when start >= len or len = 0."
  (let ((if-sym (intern "IF" cl-pkg))
        (ge-sym (intern ">=" cl-pkg))
        (plus-sym (intern "+" cl-pkg))
        (minus-sym (intern "-" cl-pkg))
        (div-sym (intern "/" cl-pkg))
        (to-ulong-sym (intern "TO-ULONG" cl-pkg)))
    (let ((zero (list to-ulong-sym 0))
          (one (list to-ulong-sym 1)))
      (list if-sym
            (list ge-sym start-sym len-sym)
            zero
            (list plus-sym
                  one
                  (list div-sym
                        (list minus-sym
                              (list minus-sym len-sym one)
                              start-sym)
                        stride-sym))))))


(defun %expand-tensor-stride-form (expr ct location)
  "Pure expansion of (tensor-stride T [LAYOUT-TAG] (BINDINGS...) BODY...).
   CT must be :last or :first (already resolved by caller).  Returns the
   expanded let+dotimes tree.  Validates form shape only — strict-tag vs
   CT agreement and tensor-arity checks are the caller's job.

   New shape: exact-iter-count + simple dotimes (no per-iter bounds check)."
  (let* ((strict-p (keywordp (third expr)))
         (bindings (if strict-p (fourth expr) (third expr)))
         (body-forms (if strict-p (cddddr expr) (cdddr expr)))
         (tensor-form (second expr)))
    (unless (and bindings (listp bindings) (every #'symbolp bindings)
                 (>= (length bindings) 1))
      (error 'crisp-compiler-error
        :message (if strict-p
                     "Malformed tensor-stride: expected (tensor-stride TENSOR LAYOUT-TAG (BINDING ...) BODY...)"
                     "Malformed tensor-stride: expected (tensor-stride TENSOR (BINDING ...) BODY...)")
        :source-location location))
    (let* ((n (length bindings))
           (t-sym (gensym "T"))
           (gid-sym (gensym "GID"))
           (gsize-sym (gensym "GSIZE"))
           (len-sym (gensym "LEN"))
           (iters-sym (gensym "ITERS"))
           (k-sym (gensym "K"))
           (flat-sym (gensym "FLAT"))
           (extents-syms (loop for i from 0 below n collect (gensym (format nil "E~A" i))))
           (cl-pkg (find-package :crisp-language))
           (let-sym (intern "LET" cl-pkg))
           (declare-sym (intern "DECLARE" cl-pkg))
           (grid-level-sym (intern "GRID-LEVEL" cl-pkg))
           (dotimes-sym (intern "DOTIMES" cl-pkg))
           (progn-sym (intern "PROGN" cl-pkg))
           (get-gid-sym (intern "GET-GLOBAL-ID" cl-pkg))
           (get-gsize-sym (intern "GET-GLOBAL-WORK-SIZE" cl-pkg))
           (len-tilde-sym (intern "LENGTH~" cl-pkg))
           (extents-tilde (intern "EXTENTS~" cl-pkg))
           (aref-sym (intern "~" cl-pkg))
           (plus-sym (intern "+" cl-pkg))
           (mul-sym (intern "*" cl-pkg))
           (extent-bindings
            (loop for esym in extents-syms
                  for i from 0
                  collect (list esym (list aref-sym (list extents-tilde t-sym) i))))
           (stride-bindings (%ts-build-stride-bindings extents-syms ct))
           (decode-bindings (if (= n 1)
                                (list (list (first bindings) flat-sym))
                                (%ts-build-decode-bindings flat-sym bindings
                                                           (mapcar #'first stride-bindings)
                                                           ct)))
           (inner-body (if (= (length body-forms) 1)
                           (first body-forms)
                           (cons progn-sym body-forms)))
           ;; Decode multi-D coords + body, run unconditionally.
           (decode-let (list let-sym decode-bindings inner-body))
           ;; flat = gid + k * gsize
           (flat-let (list let-sym
                           (list (list flat-sym
                                       (list plus-sym gid-sym
                                             (list mul-sym k-sym gsize-sym))))
                           decode-let))
           (dotimes-form (list dotimes-sym
                               (list k-sym iters-sym)
                               flat-let))
           (iters-let (list let-sym
                            (list (list iters-sym
                                        (%build-exact-iter-count-form
                                         gid-sym gsize-sym len-sym cl-pkg)))
                            dotimes-form))
           (outer-let
            (list* let-sym
              (append (list (list t-sym tensor-form)
                            (list gid-sym (list get-gid-sym 0))
                            (list gsize-sym (list get-gsize-sym 0))
                            (list len-sym (list len-tilde-sym t-sym)))
                extent-bindings
                stride-bindings)
              (list (list declare-sym (list grid-level-sym))
                    iters-let))))
      outer-let)))

(defun %expand-grid-stride-form (expr location)
  "Pure expansion of (grid-stride (SIZE-LIST) (BINDINGS) BODY...).  No type
   info needed — grid-stride is always rightmost-binding-gets-warp.

   New shape: exact-iter-count + simple dotimes (no per-iter bounds check)."
  (unless (and (>= (length expr) 4)
               (listp (second expr)) (listp (third expr))
               (every #'symbolp (third expr))
               (>= (length (second expr)) 1)
               (= (length (second expr)) (length (third expr))))
    (error 'crisp-compiler-error
      :message "Malformed grid-stride: expected (grid-stride (SIZE ...) (BINDING ...) BODY...) with size and binding arity matching and >= 1"
      :source-location location))
  (let* ((size-forms (second expr))
         (bindings (third expr))
         (body-forms (cdddr expr))
         (n (length bindings))
         (cl-pkg (find-package :crisp-language))
         (let-sym (intern "LET" cl-pkg))
         (declare-sym (intern "DECLARE" cl-pkg))
         (grid-level-sym (intern "GRID-LEVEL" cl-pkg))
         (dotimes-sym (intern "DOTIMES" cl-pkg))
         (progn-sym (intern "PROGN" cl-pkg))
         (get-gid-sym (intern "GET-GLOBAL-ID" cl-pkg))
         (get-gsize-sym (intern "GET-GLOBAL-WORK-SIZE" cl-pkg))
         (plus-sym (intern "+" cl-pkg))
         (mul-sym (intern "*" cl-pkg))
         (to-ulong-sym (intern "TO-ULONG" cl-pkg))
         (gid-sym (gensym "GID"))
         (gsize-sym (gensym "GSIZE"))
         (len-sym (gensym "LEN"))
         (iters-sym (gensym "ITERS"))
         (k-sym (gensym "K"))
         (flat-sym (gensym "FLAT"))
         (extents-syms (loop for i from 0 below n collect (gensym (format nil "E~A" i))))
         (size-bindings (loop for esym in extents-syms
                              for form in size-forms
                              collect (list esym (list to-ulong-sym form))))
         (len-form (if (= n 1)
                       (first extents-syms)
                       (reduce (lambda (a b) (list mul-sym a b)) extents-syms)))
         (stride-bindings (%ts-build-stride-bindings extents-syms :last))
         (decode-bindings (if (= n 1)
                              (list (list (first bindings) flat-sym))
                              (%ts-build-decode-bindings flat-sym bindings
                                                         (mapcar #'first stride-bindings)
                                                         :last)))
         (inner-body (if (= (length body-forms) 1)
                         (first body-forms)
                         (cons progn-sym body-forms)))
         (decode-let (list let-sym decode-bindings inner-body))
         (flat-let (list let-sym
                         (list (list flat-sym
                                     (list plus-sym gid-sym
                                           (list mul-sym k-sym gsize-sym))))
                         decode-let))
         (dotimes-form (list dotimes-sym
                             (list k-sym iters-sym)
                             flat-let))
         (iters-let (list let-sym
                          (list (list iters-sym
                                      (%build-exact-iter-count-form
                                       gid-sym gsize-sym len-sym cl-pkg)))
                          dotimes-form))
         (outer-let
          (list* let-sym
            (append (list (list gid-sym (list get-gid-sym 0))
                          (list gsize-sym (list get-gsize-sym 0)))
              size-bindings
              (list (list len-sym len-form))
              stride-bindings)
            (list (list declare-sym (list grid-level-sym))
                  iters-let))))
    outer-let))


(defun %expand-loop-vector-stride-form (expr location)
  "Pure expansion of (loop-vector-stride VEC (VAR) BODY...).
   Refactored to use %build-exact-iter-count-form for consistency with
   the rest of Group A.  Same behaviour as the earlier rewrite — single
   counter dotimes, body runs unconditionally.
   Endeavour 180: leading (declare ...) forms of BODY belong to the LOOP, so they move to the head
   of the dotimes body, where (declare (unroll ...)) is understood.  With no unroll declaration the
   dotimes gets (declare (%unroll-default VEC)) -- the stream default, sized by VEC's element type
   when the dotimes is analyzed.  (unroll t) is refused here: the trip count depends on the
   vector's length and the grid, so it is never a compile-time constant.
   Endeavour 182: marks the function being analyzed as containing a stream loop (*stream-functions*),
   which is what gives it the hardware profile's :stream-occupancy-target."
  (when *analyzing-function*
    (setf (gethash *analyzing-function* *stream-functions*) t))
  (unless (and (>= (length expr) 3)
               (listp (third expr))
               (= (length (third expr)) 1)
               (symbolp (first (third expr))))
    (error 'crisp-compiler-error
      :message "Malformed loop-vector-stride: expected (loop-vector-stride VEC (VAR) BODY...)"
      :source-location location))
  (let* ((vec-form (second expr))
         (var-name (first (third expr)))
         (loop-decls (loop for f in (cdddr expr)
                           while (and (consp f) (symbolp (car f))
                                      (string-equal (symbol-name (car f)) "DECLARE"))
                           collect f))
         (body-forms (nthcdr (length loop-decls) (cdddr expr)))
         (unroll-specs (loop for d in loop-decls
                             append (remove-if-not (lambda (s)
                                                     (and (consp s) (symbolp (car s))
                                                          (string-equal (symbol-name (car s)) "UNROLL")))
                                                   (rest d))))
         (gid-sym (gensym "GID"))
         (gsize-sym (gensym "GSIZE"))
         (len-sym (gensym "LEN"))
         (iters-sym (gensym "ITERS"))
         (k-sym (gensym "K"))
         (cl-pkg (find-package :crisp-language))
         (let-sym (intern "LET" cl-pkg))
         (declare-sym (intern "DECLARE" cl-pkg))
         (grid-level-sym (intern "GRID-LEVEL" cl-pkg))
         (dotimes-sym (intern "DOTIMES" cl-pkg))
         (progn-sym (intern "PROGN" cl-pkg))
         (get-gid-sym (intern "GET-GLOBAL-ID" cl-pkg))
         (get-gsize-sym (intern "GET-GLOBAL-WORK-SIZE" cl-pkg))
         (len-tilde-sym (intern "LENGTH~" cl-pkg))
         (plus-sym (intern "+" cl-pkg))
         (mul-sym (intern "*" cl-pkg))
         (i-binding (list var-name
                          (list plus-sym gid-sym
                                (list mul-sym k-sym gsize-sym))))
         (inner-body (if (= (length body-forms) 1)
                         (first body-forms)
                         (cons progn-sym body-forms)))
         (inner-let (list let-sym (list i-binding) inner-body))
         (dotimes-form (list* dotimes-sym (list k-sym iters-sym)
                              (append loop-decls
                                      (unless unroll-specs
                                        (list (list declare-sym
                                                    (list (intern "%UNROLL-DEFAULT" cl-pkg) vec-form))))
                                      (list inner-let))))
         (iters-let (list let-sym
                          (list (list iters-sym
                                      (%build-exact-iter-count-form
                                       gid-sym gsize-sym len-sym cl-pkg)))
                          dotimes-form))
         (expansion (list let-sym
                          (list (list gid-sym (list get-gid-sym 0))
                                (list gsize-sym (list get-gsize-sym 0))
                                (list len-sym (list len-tilde-sym vec-form)))
                          (list declare-sym (list grid-level-sym))
                          iters-let)))
    (when (find-if (lambda (s) (and (= (length s) 2) (symbolp (second s))
                                    (string-equal (symbol-name (second s)) "T")))
                   unroll-specs)
      (error 'crisp-compiler-error
        :message "loop-vector-stride: (unroll t) unrolls a loop fully, so its trip count must be a compile-time constant -- a loop-vector-stride's depends on the vector's length and the grid.  Use (unroll N) for a factor."
        :source-location location))
    (log:debug "180: loop-vector-stride over ~s, loop declarations ~s~:[, stream default~;~]"
               vec-form loop-decls unroll-specs)
    expansion))

(defun analyze-loop-vector-stride-expression (expr env context location)
  "Analyzes (loop-vector-stride VEC (VAR) BODY...).  Delegates to
   %expand-loop-vector-stride-form."
  (analyze-expression (%expand-loop-vector-stride-form expr location)
                      env context location))


;; ==========================================================================
;; Endeavor 105 — tensor-stride and grid-stride.
;;
;; Phase A (this commit): safe `tensor-stride` analyzer.  Mirrors
;; analyze-loop-vector-stride-expression in src/analysis/control.lisp but
;; generalizes to N dimensions.  Form:
;;
;;   (tensor-stride T (b0 b1 ... b_{N-1}) BODY...)
;;
;; Expands to a single linear dotimes over total length, then decodes
;; multi-D coords from the flat index.  Decode direction depends on the
;; tensor's static contiguous-term (CT):
;;   :last  — warp varies last binding (row-major-style).
;;            flat = i0*s0 + i1*s1 + ... + i_{N-1}
;;            s_k = product(extents[k+1..N-1]); s_{N-1} = 1
;;   :first — warp varies first binding (col-major-style).
;;            flat = i_{N-1}*s_{N-1} + ... + i_0
;;            s_k = product(extents[0..k-1]); s_0 = 1
;;
;; Decode without `mod` (no user-facing op): i = flat / s; rem = flat - i*s.

(defun %ts-build-decode-bindings (flat-sym binding-syms stride-syms ct)
  "Builds the let* binding list that decodes FLAT-SYM into BINDING-SYMS using
   STRIDE-SYMS (per-iteration-strides for each dim, length N or N-1) under
   contiguous-term CT (:last or :first).

   For CT :last:  i0 = flat/s0; rem1 = flat - i0*s0; i1 = rem1/s1; ...; i_{N-1} = rem_{N-1}
   For CT :first: i_{N-1} = flat/s_{N-1}; rem1 = flat - i_{N-1}*s_{N-1}; ...; i_0 = rem_{N-1}"
  (let* ((cl-pkg (find-package :crisp-language))
         (div-sym (intern "/" cl-pkg))
         (sub-sym (intern "-" cl-pkg))
         (mul-sym (intern "*" cl-pkg))
         (n (length binding-syms))
         (ordered-bindings (if (eq ct :first)
                               (reverse binding-syms)
                               binding-syms)))
    ;; ordered-bindings[k] gets stride-syms[k] for k < N-1; last gets rem.
    ;; For N=1, no decode needed — caller handles that case separately.
    (let ((bindings nil)
          (current-flat flat-sym))
      (loop for k from 0 below (1- n)
            for bsym = (nth k ordered-bindings)
            for s = (nth k stride-syms)
            for next-rem = (gensym "REM")
            do (push (list bsym (list div-sym current-flat s)) bindings)
              (push (list next-rem (list sub-sym current-flat
                                         (list mul-sym bsym s)))
                    bindings)
              (setf current-flat next-rem))
      ;; Last binding takes the final remainder
      (push (list (nth (1- n) ordered-bindings) current-flat) bindings)
      (nreverse bindings))))

(defun %ts-build-stride-bindings (extents-syms ct)
  "Returns a list of (stride-sym stride-form) bindings for the per-iteration
   strides, in dim-index order (s_0 .. s_{N-2}).  For N=1, returns NIL.

   For CT :last:  s_k = product(E_{k+1} .. E_{N-1})
   For CT :first: s_k = product(E_0     .. E_{k-1})  but iteration uses these
                  in reverse, so we build s_{N-1} .. s_1 instead.
   Returned bindings have the same indexing convention as %ts-build-decode-bindings."
  (let* ((cl-pkg (find-package :crisp-language))
         (mul-sym (intern "*" cl-pkg))
         (n (length extents-syms))
         (result nil))
    (when (= n 1)
          (return-from %ts-build-stride-bindings nil))
    (case ct
      (:last
       ;; ordered-bindings[k] corresponds to dim k; needs s_k = E_{k+1} * .. * E_{N-1}
       (loop for k from 0 below (1- n)
             for sym = (gensym (format nil "S~A" k))
             for factors = (subseq extents-syms (1+ k))
             for form = (if (= (length factors) 1)
                            (first factors)
                            (reduce (lambda (a b) (list mul-sym a b)) factors))
             do (push (list sym form) result)))
      (:first
       ;; ordered-bindings is reversed; ordered-bindings[k] corresponds to dim N-1-k.
       ;; Needs s = E_0 * .. * E_{N-2-k} for k = 0 .. N-2.
       (loop for k from 0 below (1- n)
             for dim-idx = (- n 2 k)
             for sym = (gensym (format nil "S~A" k))
             for factors = (subseq extents-syms 0 (1+ dim-idx))
             for form = (if (= (length factors) 1)
                            (first factors)
                            (reduce (lambda (a b) (list mul-sym a b)) factors))
             do (push (list sym form) result))))
    (nreverse result)))

(defun %ts-canonicalize-tensor-type (raw-type)
  "Resolves RAW-TYPE down to the canonical 6-tuple (TENSOR elem N addr aln ct).
   Mirrors %083-require-2d-tensor's normalisation but is arity-agnostic.
   Returns the 6-tuple, or NIL when RAW-TYPE isn't a tensor."
  (let* ((resolved (resolve-type-alias raw-type))
         (resolved (if (and (listp resolved) (= (length resolved) 1) (listp (first resolved)))
                       (first resolved)
                       resolved))
         (canon (cond
                 ((and (listp resolved)
                       (symbolp (first resolved))
                       (string-equal (symbol-name (first resolved)) "TENSOR"))
                   resolved)
                 ((symbolp resolved)
                   (let ((u (unmangle-template-struct-name resolved)))
                     (if (and (listp u) (symbolp (first u))
                              (string-equal (symbol-name (first u)) "TENSOR"))
                         u nil)))
                 ((and (listp resolved)
                       (symbolp (first resolved))
                       (member (symbol-name (first resolved))
                               '("VECTOR" "MATRIX") :test #'string-equal))
                   (canonicalize-type-specifier resolved))
                 (t nil))))
    canon))

(defun %ts-layout-tag-to-ct (tag n location)
  "Maps a strict layout-tag to its effective contiguous-term (:last or :first).
   Validates the tag and (for :row-major / :col-major) the 2D restriction."
  (case tag
    (:row-major
     (unless (= n 2)
       (error 'crisp-compiler-error
         :message (format nil "tensor-stride :row-major requires a 2D tensor, got ~A bindings" n)
         :source-location location))
     :last)
    (:col-major
     (unless (= n 2)
       (error 'crisp-compiler-error
         :message (format nil "tensor-stride :col-major requires a 2D tensor, got ~A bindings" n)
         :source-location location))
     :first)
    (:contiguous-last :last)
    (:contiguous-first :first)
    (otherwise
     (error 'crisp-compiler-error
       :message (format nil "tensor-stride: unknown layout-tag ~S (expected :row-major, :col-major, :contiguous-last, or :contiguous-first)" tag)
       :source-location location))))


(defun analyze-tensor-stride-expression (expr env context location)
  "Analyzes (tensor-stride T [LAYOUT-TAG] (BINDINGS...) BODY...).
   Delegates expansion to %expand-tensor-stride-form (shared with the AD
   pre-pass).  Env-based CT resolution: pre-analyzes the tensor form to
   read its static type."
  (let* ((tensor-form (second expr))
         (env-resolver
          (lambda (sym)
            (when (symbolp sym)
                  (handler-case
                      (let ((node (analyze-expression sym env context (append location '(1)))))
                        (semantic-node-type node))
                    (error () nil)))))
         (static-ct (%resolve-tensor-form-ct tensor-form env-resolver))
         ;; Strict variant validation reuses %tensor-stride-resolve-ct.  For the
         ;; safe variant fall back to %tensor-stride-resolve-ct's default chain.
         (ct (%tensor-stride-resolve-ct expr env-resolver location))
         ;; Bindings-arity vs declared-N check (env path only — pre-pass relies
         ;; on the type-resolver miss for non-symbol tensor forms).
         (strict-p (keywordp (third expr)))
         (bindings (if strict-p (fourth expr) (third expr)))
         (n (length bindings))
         (canon (and (symbolp tensor-form)
                     (let ((ty (funcall env-resolver tensor-form)))
                       (and ty (%ts-canonicalize-tensor-type ty)))))
         (declared-n (when (and (listp canon) (>= (length canon) 3))
                           (third canon))))
    (declare (ignore static-ct))
    (when (and (integerp declared-n) (/= declared-n n))
          (error 'crisp-compiler-error
            :message (format nil
                         "tensor-stride: tensor has ~A dimension(s) but ~A binding(s) provided"
                       declared-n n)
            :source-location location))
    (analyze-expression (%expand-tensor-stride-form expr ct location)
                        env context location)))

;; ==========================================================================
;; Phase C — grid-stride.  No tensor: a size-list and a bindings-list.
;; Total iteration = product of sizes.  Iteration is always row-major
;; (rightmost binding gets the warp).  Equivalent to safe tensor-stride
;; with CT=:last, but bypasses tensor introspection.
;;
;;   (grid-stride (<size-list>) (<bindings>) BODY...)


(defun analyze-grid-stride-expression (expr env context location)
  "Analyzes (grid-stride (SIZE-LIST) (BINDINGS) BODY...).  Delegates to
   %expand-grid-stride-form."
  (analyze-expression (%expand-grid-stride-form expr location)
                      env context location))


;; ============================================================================
;; Endeavor 109 — tile-stride (Pass 1: safe + size-list, no helpers yet).
;;
;; Per the chapter doc 14/11 implementation note, the iteration loop for
;; tile-stride is identical to tensor-stride.  The tile spec (size-list or
;; tile-tensor) is only consumed by the helper macros (tile-coords /
;; tile-indices / tensor-coords) which expand inside the body — those are
;; added in Pass 4.  For Pass 1, the analyzer parses the tile-spec for shape
;; validation, ignores it for codegen, and delegates the loop expansion
;; to %expand-tensor-stride-form.
;;
;; Form variants (parsing precedence):
;;   (tile-stride T (SIZE-LIST) (BINDINGS) BODY...)            ; safe + size-list
;;   (tile-stride T <tile-tensor> (BINDINGS) BODY...)          ; safe + tile-tensor (Pass 2)
;;   (tile-stride T :tag (SIZE-LIST) (BINDINGS) BODY...)       ; strict + size-list (Pass 3)
;;   (tile-stride T :tag <tile-tensor> (BINDINGS) BODY...)     ; strict + tile-tensor (Pass 3)



;;; =====================================================================
;;; Endeavor 143 — infer :tile-shape from the tile-stride form
;;;
;;; The dispatch grid for a tiled kernel is ceil(extent[k] / tile[k]) per axis, so the host
;;; needs the tile extents.  Those extents are ALREADY written in the body:
;;;
;;;     (tile-stride C (32 32) (grid-y grid-x) ...)
;;;
;;; but until now the host only learned them if the user ALSO repeated them in a declaration:
;;;
;;;     (global-size :derive-from C :strategy :strided :tile-shape (32 32))
;;;
;;; and when the declaration was missing the hoist silently emitted a 1-D occupancy grid, which
;;; under an N-D tile-stride loop serializes an axis (measured: 7.6x on BMG — see the hoist-l0
;;; overlay notes).  A survey of this repo found **59 of 61** tile-stride kernels omitting the
;;; declaration, the author's own benchmarks included.  A 59/61 miss rate is not a discipline
;;; problem, it is a bad default: the compiler was discarding information it already had.
;;;
;;; So: infer it.  The explicit :tile-shape remains available and always wins; if it DISAGREES
;;; with the body we warn rather than silently preferring one.
;;;
;;; Conservative by design — inference only fires when all of these hold:
;;;   * the tile spec is a literal size-list (a :tile-tensor spec, as produced by
;;;     matrix-multiply-tile-stride, carries its extents in a tile tensor we cannot read here)
;;;   * the kernel declares :strategy :strided or :exact (the two the tile grid applies to)
;;;   * no :tile-shape is already present
;;;   * the tile-stride tensor matches :derive-from, or the scalar :derive-from list has the
;;;     same rank as the tile spec — otherwise we would be inferring a grid for a different
;;;     iteration space than the one declared
;;;
;;; Hooked into %tile-stride-parse rather than analyze-tile-stride-expression: the parser is the
;;; one place every tile-stride form funnels through, it already owns the grammar (including the
;;; optional layout tag), and it is 25 lines instead of 120.  Recording is idempotent, so being
;;; called again during codegen is harmless.

;; src/analysis/control.lisp  (new)
(defvar *kernel-inferred-tile-shapes* (make-hash-table :test #'eq)
  "Maps kernel name symbol -> the tile-shape this pass inferred from its tile-stride form.
   Lets us tell an inference/inference conflict (two tile-stride forms of different shape in
   one kernel) apart from a declaration/body conflict, so the warning can say which it is.")

;; src/analysis/control.lisp  (new)
(defun %ts-normalize-derive-from (derive)
  "Strip a (quote ...) wrapper from a :derive-from value — the docs show both
   `:derive-from (width height)` and `:derive-from '(width height)`."
  (if (and (consp derive) (symbolp (car derive))
           (string-equal (symbol-name (car derive)) "QUOTE"))
      (second derive)
      derive))

;; src/analysis/control.lisp  (new)
(defun %ts-derive-from-agrees-p (derive tensor-form tile-spec)
  "True when a tile grid built from TILE-SPEC describes the same iteration space the kernel
   declared with :derive-from.  A tensor :derive-from must name the very tensor being strided;
   a scalar list must have the same rank as the tile spec."
  (let ((d (%ts-normalize-derive-from derive)))
    (cond
     ((null d) nil)
     ((symbolp d) (and (symbolp tensor-form)
                       (string-equal (symbol-name d) (symbol-name tensor-form))))
     ((listp d) (= (length d) (length tile-spec)))
     (t nil))))

;; src/analysis/control.lisp  (new)
(defun %ts-maybe-infer-tile-shape (tensor-form tile-spec tile-spec-kind)
  "Enrich the current kernel's dispatch declaration with an inferred :tile-shape.

   Writes into *kernel-dispatch-declarations*, which is what both the metacrisp writer
   (src/metadata.lisp) and the MMA analyzers already read — so the inferred value reaches the
   hoist backends with no change to either.  Silent no-op unless every condition in the header
   comment holds."
  (when (eq tile-spec-kind :size-list)
    (let* ((ctx  *compiler-context*)
           (fn   (and ctx (compiler-context-current-compiling-function ctx)))
           (disp (and fn (gethash fn *kernel-dispatch-declarations*))))
      (when disp
        (let* ((key  (if (getf disp :global-size) :global-size :num-groups))
               (decl (getf disp key)))
          (when (consp decl)
            (let* ((opts     (cdr decl))
                   (strategy (getf opts :strategy))
                   (declared (getf opts :tile-shape))
                   (derive   (getf opts :derive-from))
                   (sname    (and strategy (symbolp strategy) (symbol-name strategy)))
                   (tiled-p  (and sname (or (string-equal sname "STRIDED")
                                            (string-equal sname "EXACT")))))
              (cond
               ((not tiled-p)
                 (log:debug "tile-shape inference: kernel ~a strategy ~a is not tiled; skipping"
                            fn strategy))
               ;; Already carries a shape — verify rather than overwrite.
               (declared
                 (unless (equal declared tile-spec)
                   (if (equal (gethash fn *kernel-inferred-tile-shapes*) declared)
                       (log:warn "Kernel ~a has tile-stride forms of DIFFERENT shapes (~a and ~a).  :tile-shape was inferred as ~a; declare it explicitly to choose."
                                 fn declared tile-spec declared)
                       (log:warn "Kernel ~a declares :tile-shape ~a but its tile-stride form uses ~a.  The declaration wins; one of them is wrong."
                                 fn declared tile-spec))))
               ((not (%ts-derive-from-agrees-p derive tensor-form tile-spec))
                 (log:debug "tile-shape inference: kernel ~a :derive-from ~a does not agree with  tile-stride over ~a ~a; skipping"
                            fn derive tensor-form tile-spec))
               (t
                 (let ((new-decl (append decl (list :tile-shape tile-spec))))
                   (setf (gethash fn *kernel-inferred-tile-shapes*) tile-spec)
                   (setf (gethash fn *kernel-dispatch-declarations*)
                         (let ((copy (copy-list disp)))
                           (setf (getf copy key) new-decl)
                           copy))
                   (log:info "Kernel ~a: inferred :tile-shape ~a from its tile-stride form  (no explicit declaration)."
                             fn tile-spec)))))))))))



(defun %tile-stride-parse (expr)
  "Returns (values strict-p layout-tag tile-spec tile-spec-kind bindings body-forms tensor-form)
   for a tile-stride EXPR.  TILE-SPEC-KIND is one of :size-list or :tile-tensor.
   Form-shape validation only — does not check arity vs tensor.

   Endeavor 143: also infers :tile-shape into the kernel's dispatch declaration when the user
   did not write one (see %ts-maybe-infer-tile-shape).  Parsing is unchanged."
  (let* ((tensor-form (second expr))
         (third (third expr))
         (strict-p (keywordp third))
         (layout-tag (when strict-p third))
         (tile-pos (if strict-p 3 2))
         (tile-spec (nth tile-pos expr))
         (bind-pos (1+ tile-pos))
         (bindings (nth bind-pos expr))
         (body-forms (nthcdr (1+ bind-pos) expr))
         (tile-spec-kind
          (cond
           ((and (listp tile-spec)
                 (>= (length tile-spec) 1)
                 (every #'integerp tile-spec))
             :size-list)
           ((or (symbolp tile-spec)
                (and (consp tile-spec) (symbolp (car tile-spec))))
             :tile-tensor)
           (t
             (error 'crisp-compiler-error
               :message (format nil "tile-stride: tile spec must be a size-list of integers or a tile-tensor reference, got ~S" tile-spec)
               :source-location nil)))))
    (ignore-errors (%ts-maybe-infer-tile-shape tensor-form tile-spec tile-spec-kind))
    (values strict-p layout-tag tile-spec tile-spec-kind bindings body-forms tensor-form)))


(defun %expand-hw-workgroup-idx-form (tensor-form bindings body-forms location)
  "Outer-loop expansion for hardware-stride :workgroup-idx.  Phase 1b:
   pre-walks the body to rewrite bare load-tile / store-tile into their
   -coords forms using the bindings as the origin."
  (let* ((n (length bindings))
         (cl-pkg (find-package :crisp-language))
         (get-local-size-sym (intern "GET-LOCAL-WORK-SIZE" cl-pkg))
         (ts-syms (loop for i from 0 below n
                        collect (gensym (format nil "LS~A" i))))
         (size-expr-fn (lambda (k) (list get-local-size-sym k))))
    (%expand-workgroup-strided-outer-loop-with-ts-syms
     tensor-form n bindings body-forms ts-syms size-expr-fn location)))


(defun %expand-hw-warp-idx-form (tensor-form bindings body-forms location)
  "Outer-loop expansion for hardware-stride :warp-idx.  Always 1D.
   Bare load-tile / store-tile inside :warp-idx remain a compile error.

   New shape: exact-iter-count + simple dotimes (no per-iter bounds check).
   Loop start  = mywarp * ws         (warp-uniform within a warp)
   Loop stride = ws * numwarps       (warp-uniform across the device)
   Loop var    = start + k * stride."
  (declare (ignore location))
  (dolist (f body-forms)
    (%detect-bare-load-store-tile-in-form f "hardware-stride :warp-idx"))
  (let* ((cl-pkg (find-package :crisp-language))
         (let-sym (intern "LET" cl-pkg))
         (declare-sym (intern "DECLARE" cl-pkg))
         (grid-level-sym (intern "GRID-LEVEL" cl-pkg))
         (dotimes-sym (intern "DOTIMES" cl-pkg))
         (progn-sym (intern "PROGN" cl-pkg))
         (to-ulong-sym (intern "TO-ULONG" cl-pkg))
         (len-tilde-sym (intern "LENGTH~" cl-pkg))
         (get-glid-sym (intern "GET-GLOBAL-LINEAR-ID" cl-pkg))
         (get-glsize-sym (intern "GET-GLOBAL-LINEAR-SIZE" cl-pkg))
         (plus-sym (intern "+" cl-pkg))
         (mul-sym (intern "*" cl-pkg))
         (div-sym (intern "/" cl-pkg))
         (t-sym (gensym "T"))
         (ws-sym (gensym "WSIZE"))
         (len-sym (gensym "LEN"))
         (glid-sym (gensym "GLID"))
         (glsize-sym (gensym "GLSIZE"))
         (mywarp-sym (gensym "MYWARP"))
         (numwarps-sym (gensym "NUMWARPS"))
         (start-sym (gensym "WSTART"))
         (stride-sym (gensym "WSTRIDE"))
         (iters-sym (gensym "ITERS"))
         (k-sym (gensym "K"))
         (var-name (first bindings))
         (inner-body (if (= (length body-forms) 1)
                         (first body-forms)
                         (cons progn-sym body-forms)))
         (var-let (list let-sym
                        (list (list var-name
                                    (list plus-sym mywarp-sym
                                          (list mul-sym k-sym numwarps-sym))))
                        inner-body))
         (dotimes-form (list dotimes-sym
                             (list k-sym iters-sym)
                             var-let))
         (iters-let (list let-sym
                          (list (list iters-sym
                                      (%build-exact-iter-count-form
                                       start-sym stride-sym len-sym cl-pkg)))
                          dotimes-form))
         (outer-let (list let-sym
                          (list (list t-sym tensor-form)
                                (list ws-sym (list to-ulong-sym 32))
                                (list len-sym (list len-tilde-sym t-sym))
                                (list glid-sym (list get-glid-sym))
                                (list glsize-sym (list get-glsize-sym))
                                (list mywarp-sym (list div-sym glid-sym ws-sym))
                                (list numwarps-sym (list div-sym glsize-sym ws-sym))
                                (list start-sym (list mul-sym mywarp-sym ws-sym))
                                (list stride-sym (list mul-sym ws-sym numwarps-sym)))
                          (list declare-sym (list grid-level-sym))
                          iters-let)))
    outer-let))



(defun %expand-tile-stride-swizzled (tensor-form bindings body-forms ts-syms
                                     tile-size-expr-fn strip-width location)
  "Endeavor 144 Phase 1: the GROUPED (column-strip) rank-2 tile-stride expansion.

   Replaces the per-axis nest with ONE grid-strided loop over the flat tile index, then
   delinearizes through a STRIP-WIDTH-wide column strip.  See the header block for the mapping
   and its bijectivity argument; because the map is a bijection over [0, nt_rows*nt_cols) and
   the loop grid-strides that flat range, coverage is exactly preserved for ANY grid size —
   including an oversubscribed or under-dispatched one, where a naive 'swizzle the per-axis
   start' would double-visit or miss tiles."
  (declare (ignore location))
  (let* ((cl-pkg (find-package :crisp-language))
         (let-sym      (intern "LET" cl-pkg))
         (declare-sym  (intern "DECLARE" cl-pkg))
         (wg-level-sym (intern "WORKGROUP-LEVEL" cl-pkg))
         (dotimes-sym  (intern "DOTIMES" cl-pkg))
         (progn-sym    (intern "PROGN" cl-pkg))
         (aref-sym     (intern "~" cl-pkg))
         (extents-sym  (intern "EXTENTS~" cl-pkg))
         (wgid-sym     (intern "GET-WORKGROUP-ID" cl-pkg))
         (numgrp-sym   (intern "GET-NUM-GROUPS" cl-pkg))
         (to-ulong-sym (intern "TO-ULONG" cl-pkg))
         (if-sym       (intern "IF" cl-pkg))
         (lt-sym       (intern "<" cl-pkg))
         (plus-sym     (intern "+" cl-pkg))
         (minus-sym    (intern "-" cl-pkg))
         (mul-sym      (intern "*" cl-pkg))
         (div-sym      (intern "/" cl-pkg))
         (rem-sym      (intern "REM" cl-pkg))
         (t-sym    (gensym "TSW"))
         (e0 (gensym "E0")) (e1 (gensym "E1"))
         (nt0 (gensym "NT0")) (nt1 (gensym "NT1"))
         (total (gensym "TOTAL")) (lwg (gensym "LWG")) (nwg (gensym "NWG"))
         (iters (gensym "ITERS")) (k (gensym "K")) (tid (gensym "TID"))
         (wsym (gensym "W")) (tpg (gensym "TPG"))
         (grp (gensym "GRP")) (idg (gensym "IDG"))
         (fc (gensym "FC")) (gc (gensym "GC"))
         (row-sym (first bindings)) (col-sym (second bindings))
         (ts0 (first ts-syms)) (ts1 (second ts-syms))
         (inner-body (if (= (length body-forms) 1)
                         (first body-forms)
                         (cons progn-sym body-forms))))
    (list let-sym
          (list
           (list t-sym tensor-form)
           (list ts0 (funcall tile-size-expr-fn 0))
           (list ts1 (funcall tile-size-expr-fn 1))
           (list e0 (list aref-sym (list extents-sym t-sym) 0))
           (list e1 (list aref-sym (list extents-sym t-sym) 1))
           ;; nt_i = ceil(e_i / ts_i) — tile ROWS and tile COLS of the output
           (list nt0 (list div-sym (list plus-sym e0 (list minus-sym ts0 (list to-ulong-sym 1))) ts0))
           (list nt1 (list div-sym (list plus-sym e1 (list minus-sym ts1 (list to-ulong-sym 1))) ts1))
           (list total (list mul-sym nt0 nt1))
           ;; Flatten the workgroup id and the grid, so one loop grid-strides the flat tile range.
           (list lwg (list plus-sym
                           (list mul-sym (list wgid-sym 1) (list numgrp-sym 0))
                           (list wgid-sym 0)))
           (list nwg (list mul-sym (list numgrp-sym 0) (list numgrp-sym 1)))
           (list iters (%build-exact-iter-count-form lwg nwg total cl-pkg)))
          (list declare-sym (list wg-level-sym))
          (list dotimes-sym (list k iters)
                (list let-sym (list (list tid (list plus-sym lwg (list mul-sym k nwg)))
                                    (list wsym (list to-ulong-sym strip-width)))
                      (list let-sym (list (list tpg (list mul-sym wsym nt0)))
                            (list let-sym (list (list grp (list div-sym tid tpg))
                                                (list idg (list rem-sym tid tpg)))
                                  (list let-sym (list (list fc (list mul-sym grp wsym)))
                                        ;; gc = min(W, nt1 - fc): the final strip may be narrower.
                                        (list let-sym
                                              (list (list gc (list if-sym
                                                                   (list lt-sym (list minus-sym nt1 fc) wsym)
                                                                   (list minus-sym nt1 fc)
                                                                   wsym)))
                                              (list let-sym
                                                    (list (list row-sym (list div-sym idg gc))
                                                          (list col-sym (list plus-sym fc (list rem-sym idg gc))))
                                                    inner-body))))))))))

(defun %ts-persistent-grid-p ()
  "Endeavour 209 (F-209-3): true when the kernel being compiled declares a FIXED 1-D global
   size, (global-size :set-to N) with N an integer -- the persistent shape, launched as one
   row of workgroups.  Read from *kernel-dispatch-declarations*, as %ts-maybe-infer-tile-shape
   reads it."
  (let* ((ctx  *compiler-context*)
         (fn   (and ctx (compiler-context-current-compiling-function ctx)))
         (disp (and fn (gethash fn *kernel-dispatch-declarations*)))
         (decl (and disp (getf disp :global-size))))
    (and (consp decl)
         (integerp (getf (cdr decl) :set-to)))))

(defun %expand-tile-stride-form (expr ct location)
  "Pure expansion of (tile-stride T [LAYOUT-TAG] <TILE-SPEC> (BINDINGS) BODY...).
   Outer loop over tile origins, workgroup-strided.  Phase 1b: pre-walks the
   body to rewrite bare load-tile / store-tile into their -coords forms using
   the tile-stride's binding syms as the origin.

   Endeavor 144 Phase 1: when the visit order should be GROUPED (rank 2, compile-time tile
   size-list, an active profile with :l2-cache-size — see %tile-visit-strip-width), emit the
   L2-aware column-strip walk instead.  Everything else takes the original linear expansion
   completely unchanged.

   Endeavour 209 (F-209-3): a rank-2 compile-time tile-stride in a kernel that declares a FIXED
   1-D global size (%ts-persistent-grid-p) also takes the column-strip walk -- at the measured
   strip width when the profile has one, else 1 (one tile column at a time) -- because the
   per-axis walk hands every tile column to the single y group.  A rank-3 tile-stride there
   keeps the per-axis walk and is warned about."
  (declare (ignore ct))
  (multiple-value-bind (strict-p layout-tag tile-spec tile-spec-kind bindings body-forms tensor-form)
      (%tile-stride-parse expr)
    (declare (ignore strict-p layout-tag))
    (unless (and (listp bindings)
                 (every #'symbolp bindings)
                 (>= (length bindings) 1))
      (error 'crisp-compiler-error
        :message "Malformed tile-stride: expected (tile-stride TENSOR [LAYOUT-TAG] <TILE-SPEC> (BINDING ...) BODY...)"
        :source-location location))
    (let* ((n (length bindings))
           (cl-pkg (find-package :crisp-language))
           (to-ulong-sym (intern "TO-ULONG" cl-pkg))
           (aref-sym (intern "~" cl-pkg))
           (extents-tilde-sym (intern "EXTENTS~" cl-pkg))
           (ts-syms (loop for i from 0 below n
                          collect (gensym (format nil "TS~A" i))))
           (tile-size-expr-fn
            (ecase tile-spec-kind
              (:size-list
               (let ((sizes tile-spec))
                 (lambda (k) (list to-ulong-sym (nth k sizes)))))
              (:tile-tensor
               (let ((tile-form tile-spec))
                 (lambda (k)
                   (list aref-sym (list extents-tilde-sym tile-form) k))))))
           (strip-width (%tile-visit-log-decision
                         n tile-spec-kind tile-spec
                         (%tile-visit-strip-width
                          n (when (eq tile-spec-kind :size-list) tile-spec))))
           (persistent (%ts-persistent-grid-p))
           (flat-ok (and (= n 2) (eq tile-spec-kind :size-list)
                         (not (eq (%tile-visit-override) :linear)))))
      (when (and persistent (> n 1) (not flat-ok))
        (log:warn "tile-stride rank ~a (~a) in a kernel with a fixed 1-D global size keeps the per-axis walk: only the workgroups with x id below the tile count of axis 0 will own tiles (F-209-3)."
                  n tile-spec-kind))
      (cond
        ((> strip-width 1)
         (%expand-tile-stride-swizzled tensor-form bindings body-forms ts-syms
                                       tile-size-expr-fn strip-width location))
        ((and persistent flat-ok)
         (log:info "tile-visit: fixed 1-D global size -> flat walk, strip-width 1 (F-209-3)")
         (%expand-tile-stride-swizzled tensor-form bindings body-forms ts-syms
                                       tile-size-expr-fn 1 location))
        (t
         (%expand-workgroup-strided-outer-loop-with-ts-syms
          tensor-form n bindings body-forms ts-syms tile-size-expr-fn location))))))

;; src/analysis/control.lisp
;; Endeavor 144 Phase 1 — visibility on the visit-order decision.  Logged (log4cl, so it
;; costs nothing at --log-level=off) because "did the swizzle actually engage?" is otherwise
;; invisible: the choice leaves no trace in the kernel source and only a subtle one in the IR.
;; src/analysis/control.lisp
(defun %tile-visit-log-decision (n tile-spec-kind tile-spec strip-width)
  "Report the tile visit-order decision for one tile-stride expansion."
  (log:info "tile-visit: rank=~a spec-kind=~a spec=~a -> strip-width=~a (~a)"
            n tile-spec-kind tile-spec strip-width
            (if (> strip-width 1) "GROUPED" "linear"))
  strip-width)

;; src/analysis/control.lisp
(defun analyze-tile-stride-expression (expr env context location)
  "Analyzes (tile-stride T [LAYOUT-TAG] <TILE-SPEC> (BINDINGS) BODY...).
   Validates tensor-arity-vs-bindings and tile-arity-vs-bindings, then
   delegates codegen via %expand-tile-stride-form.
   Endeavor 152: publishes BINDINGS as *ts-grid-bindings* so a load-tile in the body can
   test whether its coordinates vary along a clustered axis."
  (multiple-value-bind (strict-p layout-tag tile-spec tile-spec-kind bindings body-forms tensor-form)
      (%tile-stride-parse expr)
    (declare (ignore layout-tag body-forms))
    (let* ((env-resolver
            (lambda (sym)
              (when (symbolp sym)
                    (handler-case
                        (let ((node (analyze-expression sym env context (append location '(1)))))
                          (semantic-node-type node))
                      (error () nil)))))
           (cl-pkg (find-package :crisp-language))
           (ts-sym (intern "TENSOR-STRIDE" cl-pkg))
           (synth-for-ct (if strict-p
                             (list ts-sym tensor-form (third expr) bindings)
                             (list ts-sym tensor-form bindings)))
           (ct (%tensor-stride-resolve-ct synth-for-ct env-resolver location))
           (n (length bindings))
           (canon (and (symbolp tensor-form)
                       (let ((ty (funcall env-resolver tensor-form)))
                         (and ty (%ts-canonicalize-tensor-type ty)))))
           (declared-n (when (and (listp canon) (>= (length canon) 3))
                             (third canon))))
      (when (and (integerp declared-n) (/= declared-n n))
            (error 'crisp-compiler-error
              :message (format nil
                           "tile-stride: tensor has ~A dimension(s) but ~A binding(s) provided"
                         declared-n n)
              :source-location location))
      (when (and (eq tile-spec-kind :size-list)
                 (/= (length tile-spec) n))
            (error 'crisp-compiler-error
              :message (format nil
                           "tile-stride: tile size-list has ~A dimension(s) but tensor has ~A dimension(s)"
                         (length tile-spec) n)
              :source-location location))
      (let ((*ts-grid-bindings* bindings))
        (analyze-expression (%expand-tile-stride-form expr ct location)
                            env context location)))))


(defun %hardware-stride-parse (expr)
  "Returns (values strict-p layout-tag hw-tag bindings body-forms tensor-form)
   for a hardware-stride EXPR.  Form-shape validation only — does not check
   arity vs tensor."
  (let* ((tensor-form (second expr))
         (third (third expr))
         (strict-p (and (keywordp third)
                        (member third '(:row-major :col-major :contiguous-last :contiguous-first))))
         (layout-tag (when strict-p third))
         (hw-tag-pos (if strict-p 3 2))
         (hw-tag (nth hw-tag-pos expr))
         (bind-pos (1+ hw-tag-pos))
         (bindings (nth bind-pos expr))
         (body-forms (nthcdr (1+ bind-pos) expr)))
    (unless (member hw-tag '(:workgroup-idx :warp-idx))
      (error 'crisp-compiler-error
        :message (format nil "hardware-stride: unknown hw-tag ~S (expected :workgroup-idx or :warp-idx)" hw-tag)
        :source-location nil))
    (values strict-p layout-tag hw-tag bindings body-forms tensor-form)))



;; ======================================================================
;; src/analysis/control.lisp — %expand-workgroup-strided-outer-loop-with-ts-syms
;;   (used by tile-stride and hardware-stride :workgroup-idx — Group B)
;; ======================================================================
;;
;; Old shape (per dim):
;;
;;   (dotimes (k_i E_i (* TS_i NG_i))     ; k_i = 0, TS_i*NG_i, 2*TS_i*NG_i, ...
;;     (let ((b_i (+ k_i (* GID_i TS_i))))
;;       (%uniform-when (< b_i E_i)
;;         <next-dim-or-body>)))
;;
;; Where:
;;   GID_i = get-workgroup-id i      (workgroup-uniform)
;;   NG_i  = get-num-groups i        (workgroup-uniform)
;;   TS_i  = tile size               (workgroup-uniform / compile-time)
;;   E_i   = extents[i]              (workgroup-uniform)
;;
;; The `%uniform-when` is workgroup-uniform (b_i is workgroup-uniform),
;; but it's NOT loop-invariant — b_i changes every iteration.  llc emits
;; it as a per-iter `setp + @p bra` inside the body, and opt -O3 can only
;; sometimes elide it.
;;
;; New shape (per dim): per-workgroup exact-iter-count over chunk origins.
;;
;;   START_i  = GID_i * TS_i              (this WG's chunk origin in dim i)
;;   STRIDE_i = TS_i * NG_i               (distance between chunk origins)
;;   ITERS_i  = (START_i >= E_i) ? 0
;;                               : 1 + (E_i - 1 - START_i) / STRIDE_i
;;   (dotimes (j_i ITERS_i)
;;     (let ((b_i (+ START_i (* j_i STRIDE_i))))
;;       <next-dim-or-body>))
;;
;; No %uniform-when needed.  Divergence checker is happy because there's
;; no conditional to check.

;; Endeavor 135: binds GRID TERMS (tile-IDs), not element origins.  The bare tile forms
;; (load-tile / store-tile / position-tile) already scale a grid coord by the tile extent,
;; so an element origin would DOUBLE-SCALE (out of bounds for any multi-tile launch).  Per
;; dim: NT_i = ceil(E_i/ts_i); start_i = gid_i; stride_i = ng_i; b_i = gid_i + k_i*ng_i (a
;; TILE-ID).  Shared by tile-stride (ts = tile size) and hardware-stride :workgroup-idx
;; (ts = get-local-work-size).
(defun %expand-workgroup-strided-outer-loop-with-ts-syms
    (tensor-form n bindings body-forms ts-syms tile-size-expr-fn location)
  "Workgroup-strided outer loop over TILE-IDs.  Per-workgroup exact iter count per dim —
   body runs unconditionally, with each binding bound to a tile-ID (0-based chunk index),
   grid-strided by the number of workgroups."
  (declare (ignore location))
  (let* ((cl-pkg (find-package :crisp-language))
         (let-sym (intern "LET" cl-pkg))
         (declare-sym (intern "DECLARE" cl-pkg))
         (workgroup-level-sym (intern "WORKGROUP-LEVEL" cl-pkg))
         (dotimes-sym (intern "DOTIMES" cl-pkg))
         (progn-sym (intern "PROGN" cl-pkg))
         (aref-sym (intern "~" cl-pkg))
         (extents-tilde-sym (intern "EXTENTS~" cl-pkg))
         (get-wg-id-sym (intern "GET-WORKGROUP-ID" cl-pkg))
         (get-num-groups-sym (intern "GET-NUM-GROUPS" cl-pkg))
         (to-ulong-sym (intern "TO-ULONG" cl-pkg))
         (plus-sym (intern "+" cl-pkg))
         (minus-sym (intern "-" cl-pkg))
         (mul-sym (intern "*" cl-pkg))
         (div-sym (intern "/" cl-pkg))
         (t-sym (gensym "T"))
         (e-syms (loop for i from 0 below n collect (gensym (format nil "E~A" i))))
         (nt-syms (loop for i from 0 below n collect (gensym (format nil "NT~A" i))))
         (gid-syms (loop for i from 0 below n collect (gensym (format nil "WGID~A" i))))
         (ng-syms (loop for i from 0 below n collect (gensym (format nil "NG~A" i))))
         (start-syms (loop for i from 0 below n collect (gensym (format nil "START~A" i))))
         (stride-syms (loop for i from 0 below n collect (gensym (format nil "STRIDE~A" i))))
         (iters-syms (loop for i from 0 below n collect (gensym (format nil "ITERS~A" i))))
         (k-syms (loop for i from 0 below n collect (gensym (format nil "K~A" i))))
         (inner-body (if (= (length body-forms) 1)
                         (first body-forms)
                         (cons progn-sym body-forms)))
         (nest
          (let ((acc inner-body))
            (loop for i from (1- n) downto 0
                  for b-sym = (nth i bindings)
                  for start-sym = (nth i start-syms)
                  for stride-sym = (nth i stride-syms)
                  for iters-sym = (nth i iters-syms)
                  for k-sym = (nth i k-syms)
                  do (setf acc
                       (list dotimes-sym
                             (list k-sym iters-sym)
                             (list let-sym
                                   (list (list b-sym
                                               (list plus-sym start-sym
                                                     (list mul-sym k-sym stride-sym))))
                                   acc))))
            acc))
         (outer-bindings
          (append
            (list (list t-sym tensor-form))
            ;; ts_i  = chunk size (tile size / local-work-size, from caller)
            (loop for i from 0 below n
                  for ts-sym in ts-syms
                  collect (list ts-sym (funcall tile-size-expr-fn i)))
            ;; e_i   = extents[i]
            (loop for i from 0 below n
                  for e-sym in e-syms
                  collect (list e-sym (list aref-sym (list extents-tilde-sym t-sym) i)))
            ;; nt_i  = ceil(e_i / ts_i) = (e_i + ts_i - 1) / ts_i   (number of tiles)
            (loop for i from 0 below n
                  for nt-sym in nt-syms
                  for e-sym in e-syms
                  for ts-sym in ts-syms
                  collect (list nt-sym
                                (list div-sym
                                      (list plus-sym e-sym
                                            (list minus-sym ts-sym (list to-ulong-sym 1)))
                                      ts-sym)))
            ;; gid_i = get-workgroup-id i
            (loop for i from 0 below n
                  for gid-sym in gid-syms
                  collect (list gid-sym (list get-wg-id-sym i)))
            ;; ng_i  = get-num-groups i
            (loop for i from 0 below n
                  for ng-sym in ng-syms
                  collect (list ng-sym (list get-num-groups-sym i)))
            ;; start_i  = gid_i           (this WG's first tile-id)
            (loop for i from 0 below n
                  for start-sym in start-syms
                  for gid-sym in gid-syms
                  collect (list start-sym gid-sym))
            ;; stride_i = ng_i            (grid-stride in tile units)
            (loop for i from 0 below n
                  for stride-sym in stride-syms
                  for ng-sym in ng-syms
                  collect (list stride-sym ng-sym))
            ;; iters_i  = exact count over the TILE count nt_i
            (loop for i from 0 below n
                  for iters-sym in iters-syms
                  for start-sym in start-syms
                  for stride-sym in stride-syms
                  for nt-sym in nt-syms
                  collect (list iters-sym
                                (%build-exact-iter-count-form
                                 start-sym stride-sym nt-sym cl-pkg))))))
    (list let-sym outer-bindings
          (list declare-sym (list workgroup-level-sym))
          nest)))


(defun %expand-hardware-stride-form (expr ct location)
  "Pure expansion of (hardware-stride T [LAYOUT-TAG] <HW-TAG> (BINDINGS) BODY...).

   :workgroup-idx — N-dim outer loop with chunk-size = (get-local-size k)
                    per dim.  Shares structure with tile-stride; body runs
                    once per workgroup per chunk.
   :warp-idx       — 1D outer loop with chunk-size = warp width (currently
                     hardcoded to 32 as a placeholder for (get-warp-size)).
                     Body runs once per warp per chunk.  Iteration is
                     warp-strided over the flattened global execution space."
  (declare (ignore ct))
  (multiple-value-bind (strict-p layout-tag hw-tag bindings body-forms tensor-form)
      (%hardware-stride-parse expr)
    (declare (ignore strict-p layout-tag))
    (unless (and (listp bindings) (every #'symbolp bindings) (>= (length bindings) 1))
      (error 'crisp-compiler-error
        :message "Malformed hardware-stride: expected (hardware-stride TENSOR [LAYOUT-TAG] <HW-TAG> (BINDING ...) BODY...)"
        :source-location location))
    (when (and (eq hw-tag :warp-idx) (/= (length bindings) 1))
          (error 'crisp-compiler-error
            :message "hardware-stride :warp-idx must have exactly 1 binding — warp iteration is always linear over the flattened global execution space"
            :source-location location))
    (ecase hw-tag
      (:workgroup-idx
       (%expand-hw-workgroup-idx-form tensor-form bindings body-forms location))
      (:warp-idx
       (%expand-hw-warp-idx-form tensor-form bindings body-forms location)))))

(defun analyze-hardware-stride-expression (expr env context location)
  "Analyzes (hardware-stride T [LAYOUT-TAG] <HW-TAG> (BINDINGS) BODY...).
   Validates arity (:warp-idx must be 1 binding, :workgroup-idx must match
   tensor arity) and delegates codegen via %expand-hardware-stride-form."
  (multiple-value-bind (strict-p layout-tag hw-tag bindings body-forms tensor-form)
      (%hardware-stride-parse expr)
    (declare (ignore layout-tag body-forms))
    (let* ((env-resolver
            (lambda (sym)
              (when (symbolp sym)
                    (handler-case
                        (let ((node (analyze-expression sym env context (append location '(1)))))
                          (semantic-node-type node))
                      (error () nil)))))
           (cl-pkg (find-package :crisp-language))
           (ts-sym (intern "TENSOR-STRIDE" cl-pkg))
           (synth-for-ct (if strict-p
                             (list ts-sym tensor-form (third expr) bindings)
                             (list ts-sym tensor-form bindings)))
           (ct (%tensor-stride-resolve-ct synth-for-ct env-resolver location))
           (n (length bindings))
           (canon (and (symbolp tensor-form)
                       (let ((ty (funcall env-resolver tensor-form)))
                         (and ty (%ts-canonicalize-tensor-type ty)))))
           (declared-n (when (and (listp canon) (>= (length canon) 3))
                             (third canon))))
      (when (and (eq hw-tag :warp-idx) (/= n 1))
            (error 'crisp-compiler-error
              :message "hardware-stride :warp-idx must have exactly 1 binding — warp iteration is always linear over the flattened global execution space"
              :source-location location))
      (when (and (eq hw-tag :workgroup-idx)
                 (integerp declared-n) (/= declared-n n))
            (error 'crisp-compiler-error
              :message (format nil
                           "hardware-stride :workgroup-idx: tensor has ~A dimension(s) but ~A binding(s) provided"
                         declared-n n)
              :source-location location))
      (analyze-expression (%expand-hardware-stride-form expr ct location)
                          env context location))))


;; Endeavor 110: workgroup-stride
;;
;; Cooperative inner loop for a workgroup to walk a tile's coordinates.
;; The body executes once per (thread × visit), with each binding bound to
;; the local coord within the tile's dim.  Threads step by local-work-size
;; per dim, starting at their local-id, until the dim's extent is reached.
;;
;; Scenarios handled by the bounds check:
;;   A. tile > workgroup: each thread iterates multiple times.
;;   B. tile < workgroup: threads with local-id beyond extent skip.
;;
;; Does NOT inject an end barrier (per chapter 13).  Caller inserts
;; (sync-workgroup) explicitly when needed.

(defun %workgroup-stride-parse (expr)
  "Returns (values bindings body-forms tensor-form) for a workgroup-stride EXPR.
   Form-shape validation only — does not check tensor arity vs bindings arity."
  (let* ((tensor-form (second expr))
         (bindings (third expr))
         (body-forms (cdddr expr)))
    (values bindings body-forms tensor-form)))


;; ======================================================================
;; src/analysis/control.lisp — %expand-workgroup-stride-form (Group C)
;; ======================================================================
;;
;; Cooperative inner loop for a workgroup to walk a tile's coordinates.
;; Per dim, each thread strides by LWS_i starting at LID_i.
;;
;; Old shape (per dim):
;;
;;   (dotimes (k_i E_i LWS_i)            ; k_i = 0, LWS_i, 2*LWS_i, ...
;;     (let ((b_i (+ k_i LID_i)))
;;       (when (< b_i E_i)
;;         <inner-or-next-dim>)))
;;
;; Two scenarios the old `when` guards:
;;   A. tile > workgroup → some threads iterate multiple times; the tail
;;      iteration may go past extent for some threads.
;;   B. tile < workgroup → threads with LID_i ≥ E_i never enter the body.
;;
;; The `when (< b_i E_i)` is THREAD-DIVERGENT (different threads, different
;; LID_i) — the SCEV unroller can't remove it.
;;
;; New shape (per dim): exact per-thread iter count, no inner guard.
;;
;;   ITERS_i = (LID_i >= E_i) ? 0
;;                            : 1 + (E_i - 1 - LID_i) / LWS_i
;;   (dotimes (j_i ITERS_i)
;;     (let ((b_i (+ LID_i (* j_i LWS_i))))
;;       <inner-or-next-dim>))
;;
;; All ITERS_i bindings sit at the outer LET so the nest stays flat.
;; Threads in scenario B compute ITERS_i = 0 and skip the dim entirely.
;; In both scenarios the body is unconditional — no per-iter compare.
;;
;; Does NOT inject an end barrier (per chapter 13).  Caller inserts
;; (sync-workgroup) explicitly when needed.

(defun %expand-workgroup-stride-form (expr location)
  "Pure expansion of (workgroup-stride T (BINDINGS) BODY...).  N-dim nested
   per-thread cooperative loop.  Each dim's iter count is computed up
   front (per thread) so the inner dotimes is a single-counter, body-
   unconditional loop the unroller can attack."
  (multiple-value-bind (bindings body-forms tensor-form)
      (%workgroup-stride-parse expr)
    (unless (and (listp bindings)
                 (every #'symbolp bindings)
                 (>= (length bindings) 1))
      (error 'crisp-compiler-error
        :message "Malformed workgroup-stride: expected (workgroup-stride TENSOR (BINDING ...) BODY...)"
        :source-location location))
    (let* ((n (length bindings))
           (cl-pkg (find-package :crisp-language))
           (let-sym (intern "LET" cl-pkg))
           (dotimes-sym (intern "DOTIMES" cl-pkg))
           (progn-sym (intern "PROGN" cl-pkg))
           (aref-sym (intern "~" cl-pkg))
           (extents-tilde-sym (intern "EXTENTS~" cl-pkg))
           (get-local-id-sym (intern "GET-LOCAL-ID" cl-pkg))
           (get-lws-sym (intern "GET-LOCAL-WORK-SIZE" cl-pkg))
           (plus-sym (intern "+" cl-pkg))
           (mul-sym (intern "*" cl-pkg))
           (t-sym (gensym "T"))
           (e-syms (loop for i from 0 below n collect (gensym (format nil "E~A" i))))
           (lid-syms (loop for i from 0 below n collect (gensym (format nil "LID~A" i))))
           (lws-syms (loop for i from 0 below n collect (gensym (format nil "LWS~A" i))))
           (iters-syms (loop for i from 0 below n collect (gensym (format nil "ITERS~A" i))))
           (k-syms (loop for i from 0 below n collect (gensym (format nil "K~A" i))))
           (inner-body (if (= (length body-forms) 1)
                           (first body-forms)
                           (cons progn-sym body-forms)))
           ;; Build the nest from innermost out.  At each level:
           ;;   (dotimes (K_i ITERS_i)
           ;;     (let ((b_i (+ LID_i (* K_i LWS_i))))
           ;;       <inner-or-next-dim>))
           (nest
            (let ((acc inner-body))
              (loop for i from (1- n) downto 0
                    for b-sym = (nth i bindings)
                    for lid-sym = (nth i lid-syms)
                    for lws-sym = (nth i lws-syms)
                    for k-sym = (nth i k-syms)
                    for iters-sym = (nth i iters-syms)
                    do (setf acc
                         (list dotimes-sym
                               (list k-sym iters-sym)
                               (list let-sym
                                     (list (list b-sym
                                                 (list plus-sym lid-sym
                                                       (list mul-sym k-sym lws-sym))))
                                     acc))))
              acc))
           (outer-bindings
            (append
              (list (list t-sym tensor-form))
              (loop for i from 0 below n
                    for e-sym in e-syms
                    collect (list e-sym (list aref-sym (list extents-tilde-sym t-sym) i)))
              (loop for i from 0 below n
                    for lid-sym in lid-syms
                    collect (list lid-sym (list get-local-id-sym i)))
              (loop for i from 0 below n
                    for lws-sym in lws-syms
                    collect (list lws-sym (list get-lws-sym i)))
              ;; Per-dim exact-iter-count, one per thread.
              (loop for i from 0 below n
                    for iters-sym in iters-syms
                    for lid-sym in lid-syms
                    for lws-sym in lws-syms
                    for e-sym in e-syms
                    collect (list iters-sym
                                  (%build-exact-iter-count-form
                                   lid-sym lws-sym e-sym cl-pkg))))))
      (list let-sym outer-bindings nest))))


(defun analyze-workgroup-stride-expression (expr env context location)
  "Analyzes (workgroup-stride T (BINDINGS) BODY...).  Validates arity-vs-tensor
   then delegates codegen via %expand-workgroup-stride-form."
  (multiple-value-bind (bindings body-forms tensor-form)
      (%workgroup-stride-parse expr)
    (declare (ignore body-forms))
    (let* ((env-resolver
            (lambda (sym)
              (when (symbolp sym)
                    (handler-case
                        (let ((node (analyze-expression sym env context (append location '(1)))))
                          (semantic-node-type node))
                      (error () nil)))))
           (n (length bindings))
           (canon (and (symbolp tensor-form)
                       (let ((ty (funcall env-resolver tensor-form)))
                         (and ty (%ts-canonicalize-tensor-type ty)))))
           (declared-n (when (and (listp canon) (>= (length canon) 3))
                             (third canon))))
      (when (and (integerp declared-n) (/= declared-n n))
            (error 'crisp-compiler-error
              :message (format nil
                           "workgroup-stride: tensor has ~A dimension(s) but ~A binding(s) provided"
                         declared-n n)
              :source-location location))
      (analyze-expression (%expand-workgroup-stride-form expr location)
                          env context location))))


(defun %expand-load-tile-at-bwd-form (expr location)
  "Pure expansion of (%load-tile-at-bwd SRC-ADJ TILE-ADJ (ORIGIN...) &key transpose).
   Cooperative scatter-add via atomic-add!."
  (let* ((src-adj-form (second expr))
         (tile-adj-form (third expr))
         (origin-list (fourth expr))
         (key-args (nthcdr 4 expr)))
    (unless (and (listp origin-list) (>= (length origin-list) 1))
      (error 'crisp-compiler-error
        :message "%load-tile-at-bwd: origin must be a non-empty list of coord forms"
        :source-location location))
    (let* ((transpose-form (%extract-key-arg key-args :transpose nil))
           (n (length origin-list))
           (perm (%tlc-transpose-permutation n transpose-form location))
           (cl-pkg (find-package :crisp-language))
           (let-sym (intern "LET" cl-pkg))
           (progn-sym (intern "PROGN" cl-pkg))
           (when-sym (intern "WHEN" cl-pkg))
           (aref-sym (intern "~" cl-pkg))
           (extents-tilde-sym (intern "EXTENTS~" cl-pkg))
           (get-local-id-sym (intern "GET-LOCAL-ID" cl-pkg))
           (get-lws-sym (intern "GET-LOCAL-WORK-SIZE" cl-pkg))
           (sync-workgroup-sym (intern "SYNC-WORKGROUP" cl-pkg))
           (to-ulong-sym (intern "TO-ULONG" cl-pkg))
           (plus-sym (intern "+" cl-pkg))
           (lt-sym (intern "<" cl-pkg))
           (and-sym (intern "AND" cl-pkg))
           (atomic-add-sym (intern "ATOMIC-ADD!" cl-pkg))
           (src-adj-sym (gensym "SRC-ADJ"))
           (tile-adj-sym (gensym "TILE-ADJ"))
           (origin-syms (loop for i from 0 below n collect (gensym (format nil "ORIG~A" i))))
           (tile-coord-syms (loop for i from 0 below n collect (gensym (format nil "TLC~A" i))))
           (tile-extent-syms (loop for i from 0 below n collect (gensym (format nil "TE~A" i))))
           (global-extent-syms (loop for i from 0 below n collect (gensym (format nil "GE~A" i))))
           (lid-syms (loop for i from 0 below n collect (gensym (format nil "LID~A" i))))
           (lws-syms (loop for i from 0 below n collect (gensym (format nil "LWS~A" i))))
           (src-coord-exprs (%tlc-source-coord-exprs n origin-syms tile-coord-syms perm plus-sym))
           (tile-aref (cons aref-sym (cons tile-adj-sym tile-coord-syms)))
           (src-aref (cons aref-sym (cons src-adj-sym src-coord-exprs)))
           (bounds-form (%tlc-all-in-bounds-form n src-coord-exprs
                                                 global-extent-syms lt-sym and-sym))
           ;; Inner body: scatter-add tile_adj[lc] into src_adj[orig+lc] via atomic-add!.
           ;; Skip silently when out of bounds (no contribution).
           (inner-body (list when-sym
                             bounds-form
                             (list atomic-add-sym src-aref tile-aref)))
           (loop-nest (%tlc-coop-loop-skeleton n tile-adj-sym nil tile-coord-syms
                                               tile-extent-syms lid-syms lws-syms
                                               inner-body cl-pkg))
           (outer-bindings
            (append
              (list (list src-adj-sym src-adj-form)
                    (list tile-adj-sym tile-adj-form))
              (loop for i from 0 below n
                    for o-sym in origin-syms
                    collect (list o-sym (list to-ulong-sym (nth i origin-list))))
              (loop for i from 0 below n
                    for te-sym in tile-extent-syms
                    collect (list te-sym (list aref-sym (list extents-tilde-sym tile-adj-sym) i)))
              (loop for i from 0 below n
                    for ge-sym in global-extent-syms
                    collect (list ge-sym (list aref-sym (list extents-tilde-sym src-adj-sym) i)))
              (loop for i from 0 below n
                    for lid-sym in lid-syms
                    collect (list lid-sym (list get-local-id-sym i)))
              (loop for i from 0 below n
                    for lws-sym in lws-syms
                    collect (list lws-sym (list get-lws-sym i))))))
      (list let-sym outer-bindings
            (list progn-sym
                  loop-nest
                  (list sync-workgroup-sym))))))


(defun %expand-store-tile-at-bwd-form (expr location)
  "Pure expansion of (%store-tile-at-bwd TILE-ADJ DEST-ADJ (ORIGIN...) &key transpose).
   Cooperative non-atomic accumulate into local tile_adj.  Barriers before
   and after so prior tile_adj writes are visible and subsequent ones see
   the result."
  (let* ((tile-adj-form (second expr))
         (dest-adj-form (third expr))
         (origin-list (fourth expr))
         (key-args (nthcdr 4 expr)))
    (unless (and (listp origin-list) (>= (length origin-list) 1))
      (error 'crisp-compiler-error
        :message "%store-tile-at-bwd: origin must be a non-empty list of coord forms"
        :source-location location))
    (let* ((transpose-form (%extract-key-arg key-args :transpose nil))
           (n (length origin-list))
           (perm (%tlc-transpose-permutation n transpose-form location))
           (cl-pkg (find-package :crisp-language))
           (let-sym (intern "LET" cl-pkg))
           (progn-sym (intern "PROGN" cl-pkg))
           (when-sym (intern "WHEN" cl-pkg))
           (set-sym (intern "SET!" cl-pkg))
           (aref-sym (intern "~" cl-pkg))
           (extents-tilde-sym (intern "EXTENTS~" cl-pkg))
           (get-local-id-sym (intern "GET-LOCAL-ID" cl-pkg))
           (get-lws-sym (intern "GET-LOCAL-WORK-SIZE" cl-pkg))
           (sync-workgroup-sym (intern "SYNC-WORKGROUP" cl-pkg))
           (to-ulong-sym (intern "TO-ULONG" cl-pkg))
           (plus-sym (intern "+" cl-pkg))
           (lt-sym (intern "<" cl-pkg))
           (and-sym (intern "AND" cl-pkg))
           (tile-adj-sym (gensym "TILE-ADJ"))
           (dest-adj-sym (gensym "DEST-ADJ"))
           (origin-syms (loop for i from 0 below n collect (gensym (format nil "ORIG~A" i))))
           (tile-coord-syms (loop for i from 0 below n collect (gensym (format nil "TLC~A" i))))
           (tile-extent-syms (loop for i from 0 below n collect (gensym (format nil "TE~A" i))))
           (global-extent-syms (loop for i from 0 below n collect (gensym (format nil "GE~A" i))))
           (lid-syms (loop for i from 0 below n collect (gensym (format nil "LID~A" i))))
           (lws-syms (loop for i from 0 below n collect (gensym (format nil "LWS~A" i))))
           (dest-coord-exprs (%tlc-source-coord-exprs n origin-syms tile-coord-syms perm plus-sym))
           (tile-aref (cons aref-sym (cons tile-adj-sym tile-coord-syms)))
           (dest-aref (cons aref-sym (cons dest-adj-sym dest-coord-exprs)))
           (bounds-form (%tlc-all-in-bounds-form n dest-coord-exprs
                                                 global-extent-syms lt-sym and-sym))
           ;; tile_adj[lc] += dest_adj[orig+lc].  No atomic — each tile slot
           ;; is written by exactly one thread in the workgroup-cooperative loop.
           (acc-form (list plus-sym tile-aref dest-aref))
           (inner-body (list when-sym
                             bounds-form
                             (list set-sym tile-aref acc-form)))
           (loop-nest (%tlc-coop-loop-skeleton n tile-adj-sym nil tile-coord-syms
                                               tile-extent-syms lid-syms lws-syms
                                               inner-body cl-pkg))
           (outer-bindings
            (append
              (list (list tile-adj-sym tile-adj-form)
                    (list dest-adj-sym dest-adj-form))
              (loop for i from 0 below n
                    for o-sym in origin-syms
                    collect (list o-sym (list to-ulong-sym (nth i origin-list))))
              (loop for i from 0 below n
                    for te-sym in tile-extent-syms
                    collect (list te-sym (list aref-sym (list extents-tilde-sym tile-adj-sym) i)))
              (loop for i from 0 below n
                    for ge-sym in global-extent-syms
                    collect (list ge-sym (list aref-sym (list extents-tilde-sym dest-adj-sym) i)))
              (loop for i from 0 below n
                    for lid-sym in lid-syms
                    collect (list lid-sym (list get-local-id-sym i)))
              (loop for i from 0 below n
                    for lws-sym in lws-syms
                    collect (list lws-sym (list get-lws-sym i))))))
      (list let-sym outer-bindings
            (list progn-sym
                  (list sync-workgroup-sym)
                  loop-nest
                  (list sync-workgroup-sym))))))


(defun analyze-%load-tile-at-bwd-expression (expr env context location)
  "Analyzer for compiler-internal %load-tile-at-bwd."
  (analyze-expression (%expand-load-tile-at-bwd-form expr location)
                      env context location))


(defun analyze-%store-tile-at-bwd-expression (expr env context location)
  "Analyzer for compiler-internal %store-tile-at-bwd."
  (analyze-expression (%expand-store-tile-at-bwd-form expr location)
                      env context location))


(defun %rewrite-bare-tile-in-form (form origin-binding-syms cl-pkg)
  (cond
   ((atom form) form)
   ((not (and (consp form) (symbolp (car form))))
     (mapcar (lambda (sub) (%rewrite-bare-tile-in-form sub origin-binding-syms cl-pkg))
         form))
   (t
     (let ((op-name (symbol-name (car form))))
       (cond
        ((or (string-equal op-name "LOAD-TILE")
             (string-equal op-name "REQUEST-LOAD-TILE"))
          (if (>= (length form) 4)
              (cons (car form) (mapcar (lambda (sub) (%rewrite-bare-tile-in-form sub origin-binding-syms cl-pkg)) (cdr form)))
              (let ((sym (car form))
                    (src (second form))
                    (tile (third form))
                    (key-args (nthcdr 3 form)))
                (append (list sym src tile origin-binding-syms) key-args))))
        ((or (string-equal op-name "STORE-TILE")
             (string-equal op-name "REQUEST-STORE-TILE"))
          (if (>= (length form) 4)
              (cons (car form) (mapcar (lambda (sub) (%rewrite-bare-tile-in-form sub origin-binding-syms cl-pkg)) (cdr form)))
              (let ((sym (car form))
                    (tile (second form))
                    (dest (third form))
                    (key-args (nthcdr 3 form)))
                (append (list sym tile dest origin-binding-syms) key-args))))
        (t (cons (car form)
                 (mapcar (lambda (sub) (%rewrite-bare-tile-in-form sub origin-binding-syms cl-pkg))
                     (cdr form)))))))))


(defun %detect-bare-load-store-tile-in-form (form path)
  (cond
   ((atom form) nil)
   ((not (and (consp form) (symbolp (car form))))
     (dolist (sub form) (%detect-bare-load-store-tile-in-form sub path)))
   (t
     (let ((op-name (symbol-name (car form))))
       (cond
        ((or (string-equal op-name "LOAD-TILE")
             (string-equal op-name "STORE-TILE")
             (string-equal op-name "REQUEST-LOAD-TILE")
             (string-equal op-name "REQUEST-STORE-TILE"))
          (when (< (length form) 4)
                (error 'crisp-compiler-error
                  :message (format nil "~A: bare ~A is not allowed inside ~A..."
                             (string-downcase op-name) (string-downcase op-name) path)
                  :source-location nil)))
        (t
          (dolist (sub (cdr form))
            (%detect-bare-load-store-tile-in-form sub path))))))))

(defun analyze-load-tile-expression (expr env context location)
  "Endeavor 152: validates a `:multicast` assertion against the kernel's cluster shape and the
   enclosing tile-stride's axis bindings, then delegates to load-tile-at.

   Step 10a: what gets published to the TMA analyzer is now the multicast AXIS PLAN, not the
   raw cluster dims -- codegen needs to know WHICH axes form the group, since in an N-D cluster
   the group is a slice rather than the whole cluster."
  (let* ((src (second expr))
         (tile (third expr))
         (grid-list (fourth expr))
         (key-args (nthcdr 4 expr))
         (cl-pkg (find-package :crisp-language))
         (mul-sym (intern "*" cl-pkg))
         (extents-sym (intern "EXTENTS~" cl-pkg))
         (aref-sym (intern "~" cl-pkg))
         (mcast-p (%multicast-requested-p key-args))
         (mc-plan nil))
    (unless (and (listp grid-list) (>= (length grid-list) 1))
      (error 'crisp-compiler-error :message "load-tile: origin must be a non-empty list of grid coords" :source-location location))
    (when mcast-p (setf mc-plan (%validate-multicast-request grid-list location)))
    (let ((pixel-coords
           (loop for g in grid-list
                 for i from 0
                 collect (list mul-sym (list (intern "TO-ULONG" cl-pkg) g)
                               (list aref-sym (list extents-sym tile) i)))))
      (let ((delegated-keys (loop for (k v) on key-args by (function cddr)
                                  unless (eq k :multicast) append (list k v)))
            (*multicast-cluster-dims* mc-plan))
        (analyze-load-tile-at-expression
         (append (list (intern "LOAD-TILE-AT" cl-pkg) src tile pixel-coords) delegated-keys)
         env context location)))))

(defun analyze-store-tile-expression (expr env context location)
  (let* ((tile (second expr))
         (dest (third expr))
         (grid-list (fourth expr))
         (key-args (nthcdr 4 expr))
         (cl-pkg (find-package :crisp-language))
         (mul-sym (intern "*" cl-pkg))
         (extents-sym (intern "EXTENTS~" cl-pkg))
         (aref-sym (intern "~" cl-pkg)))
    (unless (and (listp grid-list) (>= (length grid-list) 1))
      (error 'crisp-compiler-error :message "store-tile: origin must be a non-empty list of grid coords" :source-location location))
    (let ((pixel-coords
           (loop for g in grid-list
                 for i from 0
                 collect (list mul-sym (list (intern "TO-ULONG" cl-pkg) g)
                               (list aref-sym (list extents-sym tile) i)))))
      (analyze-store-tile-at-expression
       (append (list (intern "STORE-TILE-AT" cl-pkg) tile dest pixel-coords) key-args)
       env context location))))

(defun analyze-load-local-expression (expr env context location)
  "Analyzer for (load-local global-tensor scratch-tensor &key identity barrier)."
  (let* ((src (second expr))
         (dest (third expr))
         (key-args (nthcdr 3 expr))
         (src-node (analyze-expression src env context (append location '(1))))
         (src-type (semantic-node-type src-node)))
    (unless (%tensor-type-p src-type)
      (error 'crisp-compiler-error :message "load-local: source must be a tensor" :source-location location))
    (let ((num-dims (%get-tensor-arity src-type))
          (cl-pkg (find-package :crisp-language)))
      (analyze-load-tile-at-expression
       (append (list (intern "LOAD-TILE-AT" cl-pkg) src dest
                     (loop repeat num-dims collect 0))
               key-args)
       env context location))))

(defun analyze-store-global-expression (expr env context location)
  "Analyzer for (store-global scratch-tensor global-tensor &key (transformF #'identityF) barrier)."
  (let* ((src (second expr))
         (dest (third expr))
         (key-args (nthcdr 3 expr))
         (dest-node (analyze-expression dest env context (append location '(2))))
         (dest-type (semantic-node-type dest-node)))
    (unless (%tensor-type-p dest-type)
      (error 'crisp-compiler-error :message "store-global: destination must be a tensor" :source-location location))
    (let ((num-dims (%get-tensor-arity dest-type))
          (cl-pkg (find-package :crisp-language)))
      (analyze-store-tile-at-expression
       (append (list (intern "STORE-TILE-AT" cl-pkg) src dest
                     (loop repeat num-dims collect 0))
               key-args)
       env context location))))

(defun %parse-async-barrier-keys (expr location)
  "Parse (make-async-barrier &key mode) -> barrier-mode.

   Step 10c: :mode :cluster accepts an N-D cluster; arrivals are cluster-wide (see below).

   Endeavor 152: `:cluster` is accepted, gated, and then RETURNED AS :block — a cluster barrier
   is a workgroup-local mbarrier that peers may additionally arrive on, so every existing
   consumer of the mode should treat it as :block.  The reach is recorded separately, against
   this barrier's let-binding name, in *cluster-barrier-bindings*."
  (let ((keys (rest expr))
        (bmode :linear)
        (clusterp nil))
    (unless (evenp (length keys))
      (error 'crisp-compiler-error
        :message "make-async-barrier: keys must be :mode value pairs"
        :source-location location))
    (loop for (k v) on keys by (function cddr) do
      (cond
        ((eq k :mode) (setf bmode v))
        ((eq k :type)
         (error 'crisp-compiler-error
           :message "make-async-barrier: the :type key was removed (def-topology is set aside); use only :mode"
           :source-location location))
        (t (error 'crisp-compiler-error
             :message (format nil "make-async-barrier: unknown key ~S (expected :mode)" k)
             :source-location location))))
    (unless (member bmode (list :linear :block :cluster))
      (error 'crisp-compiler-error
        :message (format nil "make-async-barrier :mode ~S unknown — expected :linear (cp.async / OpGroupAsyncCopy), :block (a workgroup-local mbarrier) or :cluster (an mbarrier peers may arrive on)" bmode)
        :source-location location))
    (when (eq bmode :cluster)
      ;; A BACKWARD kernel DOWNGRADES rather than refusing.  The AD walk replays the forward's
      ;; bindings, so the barrier appears in the _GRAD twin -- but cluster-size is a DISPATCH
      ;; declaration and deliberately does NOT propagate (endeavour 146: a schedule is not
      ;; mathematics).  A backward therefore legitimately has a cluster barrier and legitimately
      ;; has no cluster, and a workgroup-local mbarrier is exactly right: it runs no multicast
      ;; pipeline and has no peers.  Same principle as %ad-canonicalize-wgmma substituting sync
      ;; MMA for wgmma.
      ;;
      ;; THIS BRANCH WAS LOST AND RESTORED.  Step 10c rebuilt this function from a copy that
      ;; predated it, which made every :mode :cluster RING spec fail under --differentiate on
      ;; the endeavour's own refusal.  It must stay ahead of that refusal.
      (when *current-kernel-is-backward*
        (log:info "backward kernel: downgrading :mode :cluster to :block (a schedule does not propagate into a derivative)")
        (setf bmode :block)))
    (when (eq bmode :cluster)
      ;; :cluster asserts that PEERS EXIST.  With no cluster a remote arrive resolves to the
      ;; signaller's own barrier — releasing something nobody waits on while the intended peer
      ;; waits forever.  At extent 1 the two addresses coincide, so such a kernel passes small
      ;; tests and hangs at scale; hence a hard error rather than a degrade.
      (unless (and *current-kernel-cluster-dims*
                   (> (reduce (function *) *current-kernel-cluster-dims*) 1))
        (error 'crisp-compiler-error
          :message ":mode :cluster requires the kernel to declare a cluster of more than one workgroup.  Add (cluster-size :set-to N) to the declare block.  A cluster barrier's whole meaning is that PEER workgroups may arrive on it; with no peers the remote arrive would resolve to this workgroup's own barrier, releasing a barrier nobody is waiting on."
          :source-location location))
      ;; Endeavor 152 step 10c: the 1-D restriction is LIFTED.  A :mode :cluster barrier now
      ;; collects arrivals from the WHOLE cluster regardless of its rank, which is deliberately
      ;; the simpler of the two available answers.  The precise alternative -- scoping each
      ;; barrier to the multicast group that feeds it -- is not merely more code: in a 2-D
      ;; matmul cluster A's group is a ROW and B's is a COLUMN, so a single shared `empty` ring
      ;; cannot be scoped to both and the kernel would need one ring per operand.  Full-cluster
      ;; arrivals over-synchronise slightly (a row neighbour waits on a column neighbour that
      ;; never touched its slot) and cost nothing in correctness.  If that shows up in the
      ;; benchmark, per-operand rings are the contained follow-up to measure against it.
      (setf clusterp t
            bmode :block))
    ;; :block (which :cluster has now become) is NVIDIA-only.
    (when (eq bmode :block)
      (case crisp.compiler:*target-backend*
        (:spirv
         (error 'crisp-compiler-error
           :message ":mode :block is not supported on Intel / SPIR-V — Intel's fast 2D path (LSC block loads) loads global into registers directly and is not a barrier mode, and Intel has no workgroup-cluster hardware at all, so :mode :cluster is unavailable for the same reason. Use :mode :linear, or the direct block-load path."
           :source-location location))
        (:ptx
         (unless (%arch-supports-block-p (resolved-target-arch))
           (error 'crisp-compiler-error
             :message (format nil ":mode :block / :cluster needs a Hopper-or-newer NVIDIA arch (sm_90+); got ~(~a~). Pass --ir-target-arch=sm_90 (or later)."
                              (resolved-target-arch))
             :source-location location)))))
    ;; Record the reach against this barrier's binding name.  The let analyzer set
    ;; current-binding-name before analyzing us, which is the same hook *async-barrier-modes*
    ;; uses for the mode itself.
    (when clusterp
      (let ((bname (and *compiler-context*
                        (compiler-context-current-binding-name *compiler-context*))))
        (when bname
          (log:info "barrier ~a declared :mode :cluster (peers may arrive)" bname)
          (setf (gethash bname *cluster-barrier-bindings*) t))))
    bmode))

;;; Endeavour 152: this function was an OVERLAY WRAPPER around the original definition,
;;; captured with (fdefinition ...) at load time.  That trick cannot survive the move into
;;; src -- the capture would find the wrapper itself.  The original body is preserved
;;; verbatim as analyze-make-async-barrier-expression-base, and the wrapper below calls it directly.
(defun analyze-make-async-barrier-expression-base (expr env context location)
  "Endeavor 136/137: (make-async-barrier &key mode).  :linear is a PHANTOM barrier on PTX —
   commit_group/wait_group need no object, so we codegen a constant 0; on SPV it owns a
   target(\"spirv.Event\") slot to chain OpGroupAsyncCopy events.  The node carries :mode so
   load-tile/await pick the lowering (Endeavor 137 mode-threading)."
  (declare (ignore env))
  (let ((bmode (%parse-async-barrier-keys expr location)))
    ;; Endeavor 137: record the barrier's binding name -> resolved mode so load-tile/await
    ;; can pick the lowering.  The let analyzer set current-binding-name before analyzing us.
    (let ((bname (and context (compiler-context-current-binding-name context))))
      (when bname
        (setf (gethash bname *async-barrier-modes*) bmode))
      (make-semantic-make-async-barrier
       :cell-node nil                 ;; phantom — no mbarrier SLM object
       :barrier-mode bmode
       ;; Endeavor 137 Phase 2d: mbarrier init arrival count = #block loads sharing this barrier
       ;; (scan-counted).  Default 1 for a single-load barrier.
       :load-count (max 1 (or (and bname (gethash bname *async-barrier-load-count*)) 1))
     ;; SPV :linear needs a target("spirv.Event") slot to chain OpGroupAsyncCopy events
     ;; through; PTX commit_group/wait_group needs none (const-0 phantom).
       :spirv-event-p (and (eq crisp.compiler:*target-backend* :spirv) (eq bmode :linear))
       :type 'ulong
       :source-location location))))

(defun analyze-make-async-barrier-expression (expr env context location)
  "Endeavor 152 wrapper: builds the barrier node as before, then records the cluster group
   extent against it when the binding was declared :mode :cluster, so codegen can scale the
   mbarrier init count."
  (let ((node (analyze-make-async-barrier-expression-base expr env context location))
        (bname (and context (compiler-context-current-binding-name context))))
    (when (and node bname (gethash bname *cluster-barrier-bindings*))
      (let ((ext (and *current-kernel-cluster-dims*
                      (reduce (function *) *current-kernel-cluster-dims*))))
        (when (and ext (> ext 1))
          (setf (gethash node *cluster-barrier-nodes*) ext))))
    node))

(defun %check-barrier-ring-arrivals (arrivals bmode location)
  "Endeavor 138: validate :arrivals on a barrier ring.  Positive compile-time integer, and
   REQUIRED for EVERY barrier ring — both modes need the per-stage transfer count:
     :block  -> the mbarrier init ARRIVAL count.
     :linear -> the loads-per-stage factor in the cp.async wait_group((ring-count-1)*arrivals).
   (An earlier note said :linear ignored it; Endeavor 138's :linear ring pipelining needs it too,
   and requiring it for both keeps an arch-automatic ring kernel portable — the same :arrivals
   works whether the arch resolves to :block on sm_90 or :linear on sm_80.)

   Why explicit and not inferred: for :block the count must be exact — a hardware mbarrier
   completes only when BOTH its arrival count and its transaction bytes are met, so too high HANGS
   the kernel and too low reads a half-arrived tile.  A single make-async-barrier can be inferred
   (one stage in the text), but through a RING the prologue AND the main loop both load it, so the
   textual tally (2 prologue + 2 loop = 4) is NOT the per-stage count (2).  Static 'per phase'
   grouping is fragile and fails silently on the GPU, so we ask."
  (when (and arrivals (not (and (integerp arrivals) (plusp arrivals))))
    (error 'crisp-compiler-error
      :message (format nil "make-async-barrier-ring: :arrivals must be a positive compile-time integer, got ~S" arrivals)
      :source-location location))
  (when (null arrivals)
    (error 'crisp-compiler-error
      :message (concatenate 'string
                 "make-async-barrier-ring requires :arrivals — how many transfers EACH SLOT tracks "
                 "per pipeline stage (i.e. how many load-tiles name one slot in a single stage; the "
                 "classic A+B staging is 2).  It is explicit rather than inferred because a ring's "
                 "prologue and main loop both load the same ring, so counting load-tiles textually "
                 "does not give the per-stage count — and a wrong count "
                 (if (eq bmode :block)
                     "hangs the GPU (mbarrier arrival count)."
                     "breaks the pipeline overlap (cp.async wait_group depth).")
                 "  e.g. (make-async-barrier-ring :ring-count 3 :mode " (string-downcase (symbol-name bmode)) " :arrivals 2)")
      :source-location location)))

;;; Endeavour 152: this function was an OVERLAY WRAPPER around the original definition,
;;; captured with (fdefinition ...) at load time.  That trick cannot survive the move into
;;; src -- the capture would find the wrapper itself.  The original body is preserved
;;; verbatim as analyze-make-async-barrier-ring-expression-base, and the wrapper below calls it directly.
(defun analyze-make-async-barrier-ring-expression-base (expr env context location)
  "Endeavor 138 (Chapter 2): (make-async-barrier-ring &key ring-count mode arrivals) -> a ring
   of RING-COUNT async barriers for pipelining.

   Unification: a plain (make-async-barrier) is simply a RING OF 1.  Both build the same
   semantic-make-async-barrier node; this one just sets :ring-count N.  Codegen allocates
   [N x i64] of SLM mbarriers and yields the BASE address as an i64 — so (ring-get r i) is
   nothing but (base + i*8), which load-tile/await already inttoptr back to an mbarrier ptr.
   That means the whole 137 barrier path is reused verbatim for every slot.

   :ARRIVALS is how many transfers EACH SLOT tracks per pipeline stage.  It is REQUIRED for every
   barrier ring (both modes) — the mbarrier arrival count on :block, the cp.async wait_group depth
   factor on :linear — see %check-barrier-ring-arrivals for why it is explicit not scan-inferred."
  (declare (ignore env))
  (let* ((keys (rest expr))
         (n    (getf keys :ring-count))
         (arr  (getf keys :arrivals))
         (init-state (getf keys :initial-state))
         ;; Endeavor 139: :initial-state -> the awaiter's starting try_wait.parity phase.
         ;; :waiting -> 0 (blocks until first arrival); :signaled -> 1 (passes immediately on a
         ;; fresh mbarrier).  Absent -> NIL (a plain 138 ring whose await re-inits each step).
         (init-phase (cond ((null init-state) nil)
                           ((eq init-state :waiting)  0)
                           ((eq init-state :signaled) 1)
                           (t (error 'crisp-compiler-error
                                :message (format nil "make-async-barrier-ring: :initial-state must be :signaled or :waiting, got ~S" init-state)
                                :source-location location))))
         (bmode (%parse-async-barrier-keys
                 ;; reuse the single-barrier key parser (validation + arch gating) by handing it
                 ;; just the :mode pair — :ring-count / :arrivals / :initial-state are ours.
                 (list* (first expr)
                        (let ((m (getf keys :mode)))
                          (when m (list :mode m))))
                 location)))
    (unless (evenp (length keys))
      (error 'crisp-compiler-error
        :message "make-async-barrier-ring: keys must be :key value pairs"
        :source-location location))
    (loop for (k nil) on keys by #'cddr do
      (unless (member k '(:ring-count :mode :arrivals :initial-state))
        (error 'crisp-compiler-error
          :message (format nil "make-async-barrier-ring: unknown key ~S (expected :ring-count, :mode, :arrivals or :initial-state)" k)
          :source-location location)))
    (unless (and (integerp n) (plusp n))
      (error 'crisp-compiler-error
        :message (format nil "make-async-barrier-ring: :ring-count must be a positive compile-time integer, got ~S" n)
        :source-location location))
    ;; Endeavor 138: :linear ring pipelining is PTX-only for now.  On SPIR-V a :linear ring would
    ;; need N target("spirv.Event") slots + per-slot OpGroupWaitEvents (deferred).  A non-ring
    ;; :linear barrier (ring-count 1) is fine on SPV — guard only a genuine ring (n > 1).
    (when (and (eq crisp.compiler:*target-backend* :spirv) (eq bmode :linear) (> n 1))
      (error 'crisp-compiler-error
        :message "make-async-barrier-ring: :mode :linear rings are not yet implemented on SPIR-V (would need per-slot spirv.Event chaining). Use a single (make-async-barrier :mode :linear) for non-pipelined async on Intel, or :mode :block on NVIDIA sm_90+."
        :source-location location))
    (%check-barrier-ring-arrivals arr bmode location)
    (let ((bname (and context (compiler-context-current-binding-name context)))
          (count (max 1 (or arr 1))))
      (when bname
        (setf (gethash bname *async-barrier-modes*) bmode)
        (setf (gethash bname *async-barrier-ring-counts*) n)
        ;; Publish the EXPLICIT count under the ring's binding so barrier-load-count-of can serve
        ;; every consumer (notably await's re-init) from the one table — a ring slot re-armed with
        ;; a count that disagrees with its init is exactly the hang/torn-tile bug :arrivals exists
        ;; to prevent.
        (setf (gethash bname *async-barrier-load-count*) count)
        ;; Endeavor 139: the ring's initial await phase (marks it a warp-spec producer/consumer ring).
        (when init-phase (setf (gethash bname *async-barrier-initial-phase*) init-phase)))
      (make-semantic-make-async-barrier
       :cell-node nil
       :barrier-mode bmode
       :ring-count n
       ;; Endeavor 138: EXPLICIT for a ring (never scan-counted — see the check above).
       :load-count count
       :initial-phase init-phase
       :spirv-event-p (and (eq crisp.compiler:*target-backend* :spirv) (eq bmode :linear))
       :type 'ulong
       :source-location location))))

(defun analyze-make-async-barrier-ring-expression (expr env context location)
  "Endeavor 152 wrapper — as above, for a barrier RING."
  (let ((node (analyze-make-async-barrier-ring-expression-base expr env context location))
        (bname (and context (compiler-context-current-binding-name context))))
    (when (and node bname (gethash bname *cluster-barrier-bindings*))
      (let ((ext (and *current-kernel-cluster-dims*
                      (reduce (function *) *current-kernel-cluster-dims*))))
        (when (and ext (> ext 1))
          (setf (gethash node *cluster-barrier-nodes*) ext))))
    node))

(defun %barrier-ring-form-p (form)
  "T if FORM is (ring-get RING i) naming an async-barrier RING; returns the ring symbol."
  (and (consp form)
       (symbolp (first form))
       (string-equal (symbol-name (first form)) "RING-GET")
       (symbolp (second form))
       (gethash (second form) *async-barrier-ring-counts*)
       (second form)))

(defun barrier-load-count-of (barrier-form)
  "Endeavor 137\138: the mbarrier arrival count for the barrier a load-tile/await refers to.
   BARRIER-FORM is either the barrier variable SYMBOL, or — Endeavor 138 — a
   (ring-get BARRIER-RING i) form, in which case the count is the RING's (every slot shares it:
   each stage issues the same loads).  Defaults to 1.

   For a single barrier this is the scan-counted tally of :block loads naming it; for a ring it is
   the user's explicit :arrivals, recorded under the ring's binding by
   analyze-make-async-barrier-ring-expression.  Both land in *async-barrier-load-count*, so
   consumers need only resolve the ring and look up one table.

   This MUST agree with the count the barrier was init'd with — await re-inits the mbarrier to
   restart it at phase 0, and re-arming with the wrong count either hangs the kernel (too high)
   or completes it on a half-arrived tile (too low)."
  (let ((ring (%barrier-ring-form-p barrier-form)))
    (max 1 (or (and ring (gethash ring *async-barrier-load-count*))
               (and (symbolp barrier-form) (gethash barrier-form *async-barrier-load-count*))
               1))))

(defun barrier-ring-count-of (barrier-form)
  "Endeavor 138: the RING DEPTH of the barrier a load-tile/await refers to (1 for a plain,
   non-ring barrier).  BARRIER-FORM is either the barrier symbol or a (ring-get RING i) form;
   resolves to the ring and looks up *async-barrier-ring-counts*.  Used to size the :linear
   cp.async.wait_group idiom: keep (ring-count - 1) stages of groups in flight."
  (let ((ring (%barrier-ring-form-p barrier-form)))
    (max 1 (or (and ring (gethash ring *async-barrier-ring-counts*))
               (and (symbolp barrier-form) (gethash barrier-form *async-barrier-ring-counts*))
               1))))

(defun analyze-signal-expression (expr env context location)
  "Endeavor 139: (signal (ring-get empty-ring slot)) — the consumer's manual mbarrier.arrive.
   Endeavor 152: when the barrier was declared :mode :cluster the arrive must reach PEER
   workgroups, so tag the node with the group extent for codegen."
  (unless (= (length expr) 2)
    (error 'crisp-compiler-error
      :message (format nil "signal: expected (signal BARRIER), got ~S" expr)
      :source-location location))
  (let* ((clusterp (%cluster-barrier-p (second expr)))
         (barrier-node (analyze-expression (second expr) env context (append location (list 1)))))
    (if (eq *target-backend* :ptx)
        (let ((node (make-semantic-signal
                     :barrier-node barrier-node
                     :type 'ulong
                     :source-location location)))
          (when clusterp
            (let ((ext (and *current-kernel-cluster-dims*
                            (reduce (function *) *current-kernel-cluster-dims*))))
              (when (and ext (> ext 1))
                (log:info "signal: cluster-scoped remote arrive across ~a peers" ext)
                (setf (gethash node *signal-cluster-extent*) ext))))
          node)
        (analyze-expression nil env context location))))

(defun barrier-initial-phase-of (barrier-form)
  "Endeavor 139: the initial await phase (0/1) of the barrier a load-tile/await refers to, or NIL
   if it is a plain 138 ring (no :initial-state).  BARRIER-FORM is the barrier SYMBOL or a
   (ring-get RING i) form.  A non-NIL value selects the warp-spec await (phase-tracked, no re-init)."
  (let ((ring (%barrier-ring-form-p barrier-form)))
    (or (and ring (gethash ring *async-barrier-initial-phase*))
        (and (symbolp barrier-form) (gethash barrier-form *async-barrier-initial-phase*)))))

(defun async-barrier-mode-of (barrier-form)
  "Endeavor 137/138: resolved :mode (:linear/:block) of the barrier a load-tile/await refers to.
   BARRIER-FORM is either the barrier variable SYMBOL, or — Endeavor 138 — a
   (ring-get BARRIER-RING i) form, in which case the mode is the RING's (every slot shares it).
   Defaults to :linear when unknown (bare/older barriers)."
  (let ((ring (%barrier-ring-form-p barrier-form)))
    (or (and ring (gethash ring *async-barrier-modes*))
        (and (symbolp barrier-form) (gethash barrier-form *async-barrier-modes*))
        :linear)))


;;; ===================================================================
;;; Endeavor 139 (Chapter 3) — warp specialization.
;;; ===================================================================

(defun %role-name-eq (a b)
  "Role identity: package-insensitive symbol-name compare, so :producer (keyword) and a
   bare producer symbol both match.  Roles are normally keywords."
  (and (symbolp a) (symbolp b) (string-equal (symbol-name a) (symbol-name b))))

(defun %parse-warp-specialization (expr location)
  "Parse (with-warp-specialization (ROLE COUNT ...) (ROLE BODY...) ...).
   Returns (values role-counts role-blocks): role-counts an ordered list of (role . count);
   role-blocks an alist role -> body-forms.  Validates: even ROLE/COUNT plist with positive
   integer counts; every block names a declared role; every declared role has exactly one block;
   no duplicate blocks."
  (let ((role-spec (second expr))
        (blocks    (cddr expr)))
    (unless (and (listp role-spec) (plusp (length role-spec)) (evenp (length role-spec)))
      (error 'crisp-compiler-error
        :message "with-warp-specialization: first argument must be a (ROLE COUNT ...) list, e.g. (:producer 1 :consumer 3)"
        :source-location location))
    (let ((role-counts (loop for (role count) on role-spec by #'cddr
                             do (unless (and (symbolp role) (integerp count) (plusp count))
                                  (error 'crisp-compiler-error
                                    :message (format nil "with-warp-specialization: each ROLE COUNT must be a symbol and a positive integer, got ~S ~S" role count)
                                    :source-location location))
                             collect (cons role count))))
      (unless blocks
        (error 'crisp-compiler-error
          :message "with-warp-specialization: expected one (ROLE BODY...) block per declared role"
          :source-location location))
      (let ((role-blocks
             (loop for blk in blocks
                   do (unless (and (consp blk) (symbolp (first blk)))
                        (error 'crisp-compiler-error
                          :message (format nil "with-warp-specialization: each role block must be (ROLE BODY...), got ~S" blk)
                          :source-location location))
                   collect (cons (first blk) (rest blk)))))
        ;; every block names a declared role
        (dolist (blk role-blocks)
          (unless (assoc (car blk) role-counts :test #'%role-name-eq)
            (error 'crisp-compiler-error
              :message (format nil "with-warp-specialization: block role ~S is not one of the declared roles ~S"
                               (car blk) (mapcar #'car role-counts))
              :source-location location)))
        ;; exactly one block per declared role
        (dolist (rc role-counts)
          (let ((matches (count (car rc) role-blocks :key #'car :test #'%role-name-eq)))
            (when (zerop matches)
              (error 'crisp-compiler-error
                :message (format nil "with-warp-specialization: declared role ~S has no (~S ...) block" (car rc) (car rc))
                :source-location location))
            (when (> matches 1)
              (error 'crisp-compiler-error
                :message (format nil "with-warp-specialization: role ~S has ~a blocks; expected exactly one" (car rc) matches)
                :source-location location))))
        (values role-counts role-blocks)))))

(defun %lower-warp-specialization (expr location &key (gated t))
  "Endeavor 139 / 146: the PURE SYNTACTIC lowering of with-warp-specialization.  Returns the
   replacement form; it analyses nothing and has no side effects.

   EXTRACTED FROM THE ANALYZER in endeavour 146 so the AD walk can reuse it.  The walk runs
   BEFORE semantic analysis, so without this it sees the raw construct and reads a role block
   `(:consumer ...)` as a call to a function named CONSUMER.

   TWO CONSUMERS, ONE LOWERING.  The alternative was a second, hand-written warp-gated rewrite
   inside the AD normalizer — which would be free to drift from this one, and a gradient that
   is correct for a kernel nobody runs is worse than no gradient at all.  Note this differs
   from how wgmma is handled in the same normalizer: there the backward deliberately uses a
   DIFFERENT instruction from the forward (sync MMA rather than warpgroup-async), which is a
   real semantic choice.  Here the backward wants the SAME expansion the forward gets, only
   earlier — reuse, not substitution.

   (with-warp-specialization (ROLE COUNT ...) (ROLE BODY...) ...).  Splits the
   workgroup by WARP — warp k runs the role whose cumulative count range contains k.  Lowers to a
   warp-id-gated nested if: (let ((wsid (to-int (warp-id)))) (if (< wsid t1) BODY1 (if (< wsid t2)
   BODY2 ...))) where t_i is the running sum of role counts.  Role blocks are warp-UNIFORM (all
   lanes of a warp take the same branch) but workgroup-DIVERGENT — so an internal workgroup
   collective (sync-workgroup, a cooperative load-tile) inside a block would DEADLOCK.  Forbidding
   those is decision B, enforced when the load path is added (Chapter 3 step 2); the skeleton here
   just lowers the branch."
  (multiple-value-bind (role-counts role-blocks) (%parse-warp-specialization expr location)
    (let* ((cl        (find-package :crisp-language))
           (let-sym   (intern "LET" cl))
           (if-sym    (intern "IF" cl))
           (lt-sym    (intern "<" cl))
           (progn-sym (intern "PROGN" cl))
           (to-int-sym (intern "TO-INT" cl))
           (warp-id-sym (intern "WARP-ID" cl))
           (wsid      (gensym "WSID"))
           (n         (length role-counts))
           ;; each role's body wrapped in a progn (in declaration order)
           ;; Endeavour 208: a GATED role body is (%in-warp-role FIRST COUNT BODY..), analysed as
           ;; (progn BODY..) with the role's warps bound for the tcgen05 forms -- same node, same IR.
           ;; The ungated (backward) lowering keeps plain progns: the AD walk runs before analysis.
           (bodies    (let ((first-warp 0))
                        (loop for (role . count) in role-counts
                              for body = (cdr (assoc role role-blocks :test #'%role-name-eq))
                              collect (prog1 (if gated
                                                 (list* (intern "%IN-WARP-ROLE" (find-package :crisp.compiler))
                                                        first-warp count body)
                                                 (cons progn-sym body))
                                        (incf first-warp count)))))
           ;; running-sum upper bounds t_1..t_n
           (thresholds (let ((acc 0))
                         (loop for (role . count) in role-counts
                               do (progn role) (incf acc count)
                               collect acc)))
           ;; Nested if with the LAST role as the final else — decision C guarantees warps
           ;; [t_{n-1}, t_n) are exactly that role and there are none beyond t_n, so we need no
           ;; numeric fall-through (which would clash types with the void role bodies).  For a
           ;; single role there is no branch at all.
           (nest (let ((acc (car (last bodies))))
                   (loop for i from (- n 2) downto 0
                         do (setf acc (list if-sym
                                            (list lt-sym wsid (nth i thresholds))
                                            (nth i bodies)
                                            acc)))
                   acc)))
      ;; (warp-id) is the STABLE block-local warp index — on PTX it now synthesizes
      ;; local-linear-id/32 (Endeavor 139 fixed it from the volatile %warpid); on SPV it is
      ;; SubgroupId.  Either way it is safe for the producer/consumer split.
      ;;
      ;; GATED NIL — endeavour 146, the BACKWARD lowering.  Roles partition WORK, not
      ;; mathematics, and every backward the engine emits for a tile-level operation is
      ;; WORKGROUP-COLLECTIVE by construction (workgroup-stride + sync-workgroup writing a
      ;; shared scratch adjoint).  Emitting that inside a warp-divergent gate is what the
      ;; divergence checker correctly rejects — only some warps would reach a barrier the
      ;; whole workgroup must reach.  So the backward runs the union of the role bodies
      ;; workgroup-wide.  Safe for collective bodies because workgroup-stride DISTRIBUTES
      ;; work rather than replicating it.  See the limitation noted in the 146 endeavor doc
      ;; for the case this does not cover.
      (if gated
          (list let-sym (list (list wsid (list to-int-sym (list warp-id-sym))))
                nest)
          (cons progn-sym bodies)))))

(defun analyze-with-warp-specialization-expression (expr env context location)
  "Endeavor 139: analyzes (with-warp-specialization ...) by lowering it with
   %lower-warp-specialization and analysing the result.

   Decision B: bind *in-warp-spec-block* around the role-block analysis so a :block load-tile
   inside a role block is permitted (leader-issued, no workgroup sync) despite the
   warp-divergent branch the expansion introduces."
  (let ((*in-warp-spec-block* t))
    (analyze-expression (%lower-warp-specialization expr location)
                        env context location)))

(defun analyze-make-c-handle (expr env context location)
  "Analyzer for (make-c-handle <held-ptr-type>)."
  (declare (ignore env context))
  (unless (= (length expr) 2)
    (error 'crisp-compiler-error
      :message "make-c-handle expects 1 argument: the held pointer type, e.g. (make-c-handle (c-pointer :address-space :global))"
      :source-location location))
  (let ((held (second expr)))
    (unless (and (consp held) (symbolp (first held))
                 (string-equal (symbol-name (first held)) "C-POINTER"))
      (error 'crisp-compiler-error
        :message (format nil "make-c-handle requires a (c-pointer :address-space ...) type; got ~a" held)
        :source-location location))
    (make-semantic-make-c-handle
     :type (list (intern "C-HANDLE" (find-package :crisp.compiler)) held)
     :held-type held
     :source-location location)))

(defun analyze-get-pointer (expr env context location)
  "Analyzer for (get-pointer <c-handle>) — loads the held pointer from the slot."
  (unless (= (length expr) 2)
    (error 'crisp-compiler-error
      :message "get-pointer expects 1 argument (a c-handle)"
      :source-location location))
  (let* ((handle-node (analyze-expression (second expr) env context (append location '(1))))
         (htype (get-single-value-type handle-node)))
    (unless (and (consp htype) (symbolp (first htype))
                 (string-equal (symbol-name (first htype)) "C-HANDLE"))
      (error 'crisp-compiler-error
        :message (format nil "get-pointer requires a c-handle argument; got type ~a" htype)
        :source-location location))
    (make-semantic-get-pointer
     :type (second htype)
     :handle-node handle-node
     :source-location location)))


(defun analyze-fill-tile-expression (expr env context location)
  "(fill-tile T V) for a scratch/SLM tile — workgroup-collective fill of every element of
   the tensor T to V.  No barrier is inserted; the caller syncs before reading.  Register
   tiles are handled earlier in the SROA explosion and never reach here."
  (unless (= (length expr) 3)
    (error 'crisp-compiler-error
      :message "fill-tile: expected (fill-tile <tile> <value>)"
      :source-location location))
  (let* ((tensor (second expr))
         (val    (third expr))
         (tnode  (analyze-expression tensor env context (append location '(1))))
         (ttype  (semantic-node-type tnode)))
    (unless (%tensor-type-p ttype)
      (error 'crisp-compiler-error
        :message "fill-tile: first argument must be a tile (vector / matrix / tensor)."
        :source-location location))
    (let* ((arity    (%get-tensor-arity ttype))
           (cl-pkg   (find-package :crisp-language))
           (ws-sym   (intern "WORKGROUP-STRIDE" cl-pkg))
           (aref-sym (intern "~" cl-pkg))
           (set-sym  (intern "SET!" cl-pkg))
           (bindings (loop repeat arity collect (gensym "FI"))))
      (analyze-expression
       (list ws-sym tensor bindings
             (list set-sym (list* aref-sym tensor bindings) val))
       env context location))))


;; ======================================================================
;; Endeavor 135 — matrix-multiply-tile-stride
;;
;; Envelope/body macro for tiled matmul.  SUGAR over the (grid-correct) tile-stride: strides
;; C's output tiles (grid-y/grid-x as TILE-IDs), runs a K/k-step reduction loop (grid-k, the
;; fastest-changing binding), then AUTO-STORES C-tile back to C.  The body stages + accumulates.
;;
;;   (matrix-multiply-tile-stride C C-tile K <k-step> (grid-y grid-x grid-k) BODY...)
;;     =>  (tile-stride C C-tile (grid-y grid-x)
;;           (dotimes (grid-k (/ (to-ulong K) (to-ulong <k-step>))) BODY...)
;;           (store-tile C-tile C (grid-y grid-x)))
;;
;; %mmts-parse / %mmts-lower are shared with the register-tile pre-lowering in src/mma.lisp
;; (%expand-matmul-tile-stride-register-forms).  A register-tile C-tile is a record-of-fragments
;; the SROA explosion turns into C-tile$Fi + rewrites store-tile/mma — so a register-tile matmul
;; is pre-lowered BEFORE the explosion (in analyze-let-with-tile-explosion) with a compile-time
;; (M N) size-list tile-spec (a register tile has no extents~); a scratch C-tile is a real tensor
;; and takes THIS ordinary analyzer path (tile-tensor spec).
(defun %mmts-parse (expr location)
  "Validate + destructure a matrix-multiply-tile-stride form.  Returns
   (values c-form c-tile k-form k-step grid-y grid-x grid-k body)."
  (let* ((c-tile   (third expr))
         (k-step   (fifth expr))
         (bindings (sixth expr))
         (body     (nthcdr 6 expr)))
    (declare (ignore c-tile))
    ;; Old pre-k-step 4-arg shape: the grid bindings sit in the <k-step> slot.
    (when (listp k-step)
      (error 'crisp-compiler-error
        :message "matrix-multiply-tile-stride: missing scalar <k-step> before the grid bindings — expected (matrix-multiply-tile-stride C C-tile K <k-step> (grid-y grid-x grid-k) BODY...)"
        :source-location location))
    (unless (and (listp bindings) (= (length bindings) 3) (every #'symbolp bindings))
      (error 'crisp-compiler-error
        :message "matrix-multiply-tile-stride: expected exactly three grid bindings (grid-y grid-x grid-k)"
        :source-location location))
    (unless body
      (error 'crisp-compiler-error
        :message "matrix-multiply-tile-stride: empty body"
        :source-location location))
    (values (second expr) (third expr) (fourth expr) k-step
            (first bindings) (second bindings) (third bindings) body)))

(defun %form-tree-mentions-store-tile-p (forms)
  "T if any form in the tree FORMS is a (store-tile ...) / (store-tile-at ...) call."
  (labels ((walk (f)
             (cond
               ((not (consp f)) nil)
               ((and (symbolp (car f))
                     (member (symbol-name (car f)) '("STORE-TILE" "STORE-TILE-AT")
                             :test #'string-equal))
                t)
               (t (some #'walk f)))))
    (some #'walk forms)))

(defparameter *mmts-sections* '(:let :prologue :body :epilogue)
  "The section markers of matrix-multiply-tile-stride, in their REQUIRED order.
   Closed set: a keyword in section position that is not here is an error, because the
   pre-167 behaviour for a typo'd marker was to silently fold it into the reduction body.")

(defun %mmts-section-error (message location)
  "Signal a section-grammar error for matrix-multiply-tile-stride."
  (error 'crisp-compiler-error
         :message (concatenate 'string "matrix-multiply-tile-stride: " message)
         :source-location location))

(defun %mmts-split-sections (body &optional location)
  "Split a matrix-multiply-tile-stride BODY into its four sections.
   Returns (values LET-BINDINGS PROLOGUE-FORMS REDUCTION-FORMS EPILOGUE-FORMS).

   GRAMMAR.  Sections are introduced by a bare keyword at the top level of the body and run
   until the next marker, so every section but :let holds an implicit progn.  :let holds
   exactly one binding group.  The markers must appear in the order given by *mmts-sections*
   and at most once each.

   ORDER IS ENFORCED, NOT ENCOURAGED.  The split is positional, so a :prologue written after
   :epilogue would still lower to code that runs BEFORE the K loop -- the text would read one
   way and execute another with nothing to warn you.

   LEGACY SHAPE.  With neither :let nor :prologue present the body may stay unmarked and the
   reduction is simply everything before :epilogue, exactly as %mmts-split-epilogue did.  That
   is what keeps the 41 pre-167 call sites compiling untouched.  Once :let or :prologue appears
   the boundary between prologue and reduction is no longer inferable, so :body is required."
  (let ((marks '()))
    (loop for f in body
          for i from 0
          when (keywordp f)
            do (unless (member f *mmts-sections*)
                 (%mmts-section-error
                  (format nil "unknown section keyword ~s. The sections are ~{~s~^, ~} and the set is closed -- a keyword in section position that is not one of them is almost always a typo, and before 167 it was silently folded into the reduction body."
                          f *mmts-sections*)
                  location))
               (push (cons f i) marks))
    (setf marks (nreverse marks))
    ;; No duplicates: a repeated marker has no sensible reading (first wins discards the
    ;; second's forms, last wins discards the first's, concatenating reorders code across
    ;; the K loop -- the one thing this grammar exists to make explicit).
    (dolist (m marks)
      (let ((kw (car m)))
        (when (> (count kw marks :key #'car) 1)
          (%mmts-section-error
           (format nil "section ~s appears more than once. Each section may appear at most once; merge the forms into a single ~:*~s block." kw)
           location))))
    ;; In order.
    (let ((seen (mapcar #'car marks)))
      (unless (equal seen (remove-if-not (lambda (s) (member s seen)) *mmts-sections*))
        (%mmts-section-error
         (format nil "sections out of order: found ~{~s~^ ~}, but they must appear in the order ~{~s~^ ~}. The split is positional, so an out-of-order section still lowers to its own slot -- the code would read in one order and execute in another."
                 seen *mmts-sections*)
         location)))
    (labels ((section (kw)
               (let ((hit (assoc kw marks)))
                 (when hit
                   (let* ((start (1+ (cdr hit)))
                          (next  (loop for m in marks
                                       when (> (cdr m) (cdr hit)) return (cdr m))))
                     (subseq body start (or next (length body)))))))
             (present (kw) (and (assoc kw marks) t)))
      (let* ((leading   (subseq body 0 (if marks (cdr (first marks)) (length body))))
             (let-forms (section :let))
             (prologue  (section :prologue))
             (marked    (section :body))
             (epilogue  (section :epilogue)))
        ;; :let takes ONE binding group, not a form sequence.  The asymmetry is easy to trip
        ;; over because the other three take an implicit progn.
        ;; A single form that merely IS a list is not enough: (fill-tile C-tile 0.0) passes
        ;; that test and then dies much later naming FILL-TILE as if it were a variable.
        ;; Every element must be a (var ... value) binding.
        (when (present :let)
          (unless (and (= (length let-forms) 1)
                       (listp (first let-forms))
                       (every (lambda (b) (and (consp b) (>= (length b) 2) (symbolp (first b))))
                              (first let-forms)))
            (%mmts-section-error
             ":let takes exactly one binding group -- a list of (variable value) bindings, e.g. :let ((C-tile (make-register-tile float (8 16) 0.0))). Unlike :prologue / :body / :epilogue it does not hold statements, so a bare form here is almost certainly a section that should have been :prologue."
             location)))
        ;; Once :let or :prologue appears, the prologue/reduction boundary is not inferable.
        (when (and (or (present :let) (present :prologue)) (not (present :body)))
          (%mmts-section-error
           "an explicit :body is required once :let or :prologue is used -- without it there is no way to tell where the prologue ends and the K-step reduction begins, and guessing would silently move a warm-up into the loop (or a load out of it)."
           location))
        ;; Unmarked leading forms ARE the body in the legacy shape (the only marker there is
        ;; :epilogue).  Once :body is explicit they have nowhere to go, so they are an error
        ;; rather than a silently-dropped or silently-prepended block.
        (when (and (present :body) leading)
          (%mmts-section-error
           (format nil "~d form~:p appear before the first section marker ~s, but this call has an explicit :body. Move them into :prologue (to run once per output tile) or into :body (to run once per K-step)."
                   (length leading) (car (first marks)))
           location))
        (values (when (present :let) (first let-forms))
                prologue
                (if (present :body) marked leading)
                epilogue)))))


(defvar *mmts-tcgen05-tile* nil
  "Endeavour 208 (D-208-17).  While a matrix-multiply-tile-stride whose C-tile is a tcgen05 accumulator
   is lowered: that C-tile's symbol.  %mmts-reset-forms then resets it by re-initialisation instead of
   fill-tile + a workgroup sync.  NIL otherwise.")

(defun %mmts-reset-forms (c-tile let-bindings tile-spec reset-value fill-sym sync-sym)
  "The per-OUTPUT-TILE accumulator reset (BUG 036), decided by WHERE the C-tile is bound.

   Measured 2026-09-17 by compiling both shapes and reading the LLVM IR: a register tile
   bound INSIDE tile-stride emits its zero CompositeConstruct + store in the grid-x loop
   body, after grid-x is stored and before the K loop is entered -- precisely the slot this
   function's fill would occupy.  Bound in the ENCLOSING let it lands in the kernel entry
   block instead, once per WORKGROUP, which is the BUG 036 exposure.

   So:
     * register tile in :let      -> NOTHING.  The binding already is the per-tile reset;
                                    a fill here would be a redundant full-tile zero-write on
                                    the hot path, correct and invisible to MMA_CORRECT.
     * register tile outside      -> fill to its DECLARED INIT (pre-167 behaviour, kept).
     * scratch tile, either place -> fill to 0.0 PLUS a barrier.  make-scratch-matrix takes
                                    no init, so a scratch tile never self-resets wherever it
                                    is bound; and fill-tile on scratch is a workgroup-
                                    collective write that inserts no barrier of its own, so
                                    the macro (its caller) supplies one.  Endeavour 167
                                    behaviour change: before this, %mmts-lower gated the
                                    reset on REGISTER-P and scratch got nothing, leaving
                                    every scratch call site to hand-write it.
     * tcgen05 accumulator        -> Endeavour 208 (D-208-17), C-TILE eq *mmts-tcgen05-tile*.
                                    Bound in :let: NOTHING, the binding is fresh every tile.
                                    Bound outside: (set! D (%tcgen05-reset D)), which marks it
                                    FRESH so the first MMA overwrites -- no write to tensor
                                    memory, no barrier."
  (let* ((entry      (and (listp let-bindings) (assoc c-tile let-bindings)))
         (register-p (and (listp tile-spec) tile-spec (every #'integerp tile-spec))))
    (cond
      ;; Endeavour 208: a tcgen05 accumulator resets by re-initialisation (or its :let binding).
      ((and *mmts-tcgen05-tile* (eq c-tile *mmts-tcgen05-tile*))
       (if entry
           nil
           (list (list (intern "SET!" (find-package :crisp-language)) c-tile
                       (list (intern "%TCGEN05-RESET" (find-package :crisp.compiler)) c-tile)))))
      ;; Bound in :let and it is a register tile -> the binding resets it. Emit nothing.
      ((and entry (%register-tile-init-form-p (second entry))) nil)
      ;; Register tile bound in the enclosing let.
      ((and register-p (null entry)) (list (list fill-sym c-tile reset-value)))
      ;; Everything else is a scratch accumulator: fill + barrier.
      (t (list (list fill-sym c-tile 0.0) (list sync-sym))))))

(defun %mmts-lower (c-form c-tile tile-spec k-form k-step grid-y grid-x grid-k body location
                    &optional (reset-value 0.0))
  "The tile-stride (over TILE-SPEC) + grid-k K/k-step reduction loop.

   Endeavor 167 shape:

     (tile-stride C TILE-SPEC (grid-y grid-x)
       [ (let (:let BINDINGS)      ; only when :let is present
           RESET
           PROLOGUE...
           (dotimes (grid-k (/ K k-step)) BODY...)
           EPILOGUE...) ])

   With no :let the wrapping let is omitted entirely, so the legacy call sites lower to
   byte-identical IR.  RESET comes BEFORE the prologue deliberately: that is what lets a
   prologue seed the accumulator (a bias tile) instead of being clobbered by the macro.

   Endeavor 137: no auto-store -- the :epilogue holds the explicit store + any fusion.
   Endeavor 150: refuses a map-elements! on the accumulator inside the reduction body,
   where the accumulator is only a partial sum."
  (multiple-value-bind (let-bindings prologue-body reduction-body epilogue-body)
      (%mmts-split-sections body location)
    (let ((bad (%mmts-accumulator-map-target reduction-body c-tile)))
      (when bad
        (error 'crisp-compiler-error
               :message (format nil "map-elements! on ~a inside a matrix-multiply-tile-stride reduction body: the macro runs this body once per K-step, so ~:*~a holds a partial sum here and mapping it re-transforms the running total on every step (even a linear function is wrong — only the identity survives). Move the map into the :epilogue, where the C-tile is complete."
                                bad)
               :source-location location)))
    (unless (%form-tree-mentions-store-tile-p epilogue-body)
      (format *error-output*
        "WARNING: matrix-multiply-tile-stride: the C-tile is computed but never stored — add an :epilogue with (store-tile ~a ~a (~a ~a)).~%"
        (if (symbolp c-tile) c-tile 'C-tile) (if (symbolp c-form) c-form 'C) grid-y grid-x))
    (let* ((cl-pkg          (find-package :crisp-language))
           (tile-stride-sym (intern "TILE-STRIDE" cl-pkg))
           (dotimes-sym     (intern "DOTIMES" cl-pkg))
           (let-sym         (intern "LET" cl-pkg))
           (div-sym         (intern "/" cl-pkg))
           (to-ulong-sym    (intern "TO-ULONG" cl-pkg))
           (fill-sym        (intern "FILL-TILE" cl-pkg))
           (sync-sym        (intern "SYNC-WORKGROUP" cl-pkg))
           (reset-forms     (%mmts-reset-forms c-tile let-bindings tile-spec reset-value
                                               fill-sym sync-sym))
           (k-loop          (list* dotimes-sym
                                   (list grid-k
                                         (list div-sym
                                               (list to-ulong-sym k-form)
                                               (list to-ulong-sym k-step)))
                                   reduction-body))
           (inner           (append reset-forms prologue-body (list k-loop) epilogue-body)))
      (append (list tile-stride-sym c-form tile-spec (list grid-y grid-x))
              (if let-bindings
                  (list (list* let-sym let-bindings inner))
                  inner)))))

(defun %mmts-let-accumulator-entry (c-tile body location)
  "The :let binding of C-TILE in a matrix-multiply-tile-stride BODY, or NIL.

   With :let the accumulator's dims and declared init sit INSIDE the macro form, so the
   lowering reads its own argument instead of peeking at the enclosing let the way
   %mmts-register-dims-map has to.  That is what lifts the pre-167 constraint that a
   register accumulator be bound in the directly-enclosing let."
  (multiple-value-bind (let-bindings) (%mmts-split-sections body location)
    (and (listp let-bindings) (assoc c-tile let-bindings))))

(defun analyze-matrix-multiply-tile-stride-expression (expr env context location)
  "Analyzer for (matrix-multiply-tile-stride C C-tile K <k-step> (gy gx gk) SECTIONS...).

   A register C-tile needs a COMPILE-TIME (M N) size-list tile-spec (a register tile has no
   extents), a scratch C-tile is a real tensor and passes itself as the spec.  Pre-167 the
   register case could only be recognised by the pre-lowering in src/mma.lisp, which reads
   the ENCLOSING let; when the tile is bound in :let the constructor is right here, so this
   path handles it and the emitted inner let trips the SROA explosion on its own.

   Endeavour 208 (D-208-17): a tcgen05 accumulator C-tile -- bound in :let or outside -- takes its
   tile-spec from its (M N) (it has no extents~), and *mmts-tcgen05-tile* tells %mmts-reset-forms
   to reset it by re-initialisation."
  (multiple-value-bind (c-form c-tile k-form k-step gy gx gk body)
      (%mmts-parse expr location)
    (let* ((entry     (%mmts-let-accumulator-entry c-tile body location))
           (ctor      (and entry (second entry)))
           (reg-ctor  (and ctor (%register-tile-init-form-p ctor) ctor))
           ;; A :let-bound C-tile cannot name ITSELF as the tile-spec: tile-stride reads the
           ;; spec outside the let the lowering emits, where the symbol is not yet bound
           ;; ("Unknown variable C-TILE").  Both tile constructors carry compile-time dims in
           ;; the same position -- (make-register-tile elem (M N) init) and
           ;; (make-scratch-matrix elem (M N)) -- so the spec comes from the binding.
           (tile-spec (if (and ctor (consp ctor) (listp (third ctor))
                               (every #'integerp (third ctor)))
                          (third ctor)
                          c-tile))
           (reset-val (if reg-ctor (fourth reg-ctor) 0.0))
           ;; Endeavour 208: an outer-bound tcgen05 accumulator (a :let one is caught above).
           (tc-type   (and (null entry) (symbolp c-tile) (%208-source-type c-tile env context location)))
           (tc-dims   (and tc-type (%tcgen05-acc-type-p tc-type) (gethash tc-type *tcgen05-acc-dims*)))
           (tc-p      (or tc-dims
                          (and ctor (consp ctor) (symbolp (first ctor))
                               (string-equal (symbol-name (first ctor)) "MAKE-TCGEN05-ACCUMULATOR")))))
      (when tc-dims
        (setf tile-spec (list (first tc-dims) (second tc-dims))))
      (log:debug "208 matrix-multiply-tile-stride: C-tile ~a tcgen05 ~a tile-spec ~a" c-tile (and tc-p t) tile-spec)
      (let ((*mmts-tcgen05-tile* (and tc-p c-tile)))
        (analyze-expression
         (%mmts-lower c-form c-tile tile-spec k-form k-step gy gx gk body location reset-val)
         env context location)))))


;;
;;   (setf (gethash sym *expression-analyzers*) #'analyze-matrix-multiply-tile-stride-expression)
;; which captures the function at load time.  Redefining the defun above is dead code until

(defun %mmts-scan-sections (args)
  "Pass-1 scan for a matrix-multiply-tile-stride form's ARGS (the form's cdr).

   WHY THIS EXISTS.  Pass 1 lifts every make-scratch-matrix / make-scratch-cell into an
   implicit kernel argument named <binding>_FROM_<kernel>_<n>, taking <binding> from
   compiler-context-current-binding-name -- which only the LET scanner ever sets.  A macro
   form is not a let, so a scratch tile declared in :let was scanned with no binding name,
   registered as __STORAGE_FROM_<kernel>_<n>, and then codegen went looking for
   A-TILE_FROM_<kernel>_<n> and found nothing:

     Missing implicit argument A-TILE_FROM_MM_LET_ENVELOPE_1 for (TENSOR FLOAT 2 LOCAL ...)

   The storage was allocated -- it was simply allocated under the wrong name.  So the scan
   has to walk :let the way scan-operator walks a let's bindings.

   Mirrors that scanner exactly, including its rule that a MULTIPLE-VALUE binding sets no
   current-binding-name (there is no single variable to name the storage after)."
  (let ((body (nthcdr 5 args)))
    (dolist (a (subseq args 0 (min 5 (length args))))
      (scan-form a))
    (multiple-value-bind (bindings prologue reduction epilogue)
        (%mmts-split-sections body nil)
      (let ((old (compiler-context-current-binding-name *compiler-context*)))
        (dolist (b bindings)
          (when (consp b)
            (let ((named (= (length b) 2)))
              (when named
                (setf (compiler-context-current-binding-name *compiler-context*) (first b)))
              (scan-form (car (last b)))
              (when named
                (setf (compiler-context-current-binding-name *compiler-context*) old))))))
      (dolist (f prologue)  (scan-form f))
      (dolist (f reduction) (scan-form f))
      (dolist (f epilogue)  (scan-form f)))))

;; and needs no re-registration (unlike the analyzer table above).
(defmethod scan-operator ((op (eql (intern "MATRIX-MULTIPLY-TILE-STRIDE" (find-package :crisp-language)))) args)
  (%mmts-scan-sections args))

(defmethod scan-operator ((op (eql (intern "MATRIX-MULTIPLY-TILE-STRIDE" (find-package :crisp.compiler)))) args)
  (%mmts-scan-sections args))


;;;; ----------------------------------------------------------------------
;;;; Endeavour 197 -- the %store-pair / %pair-ok-p analyzers
;;;; See tests/spec/197-packed-stores/packed-stores.md.
;;;; ----------------------------------------------------------------------

(defun %197-pair-elem-bytes (elem-type)
  "Endeavour 197.  Bytes per element for a packable element type (2, 4 or 8), else NIL.  NIL turns
   %pair-ok-p into a constant 0 and %store-pair into two plain set!s.
   Endeavour 207: a DERIVED numeric type (q-a-accum over int) packs at its primitive's width."
  (or (case elem-type
        ((short ushort half bfloat16) 2)
        ((int uint float) 4)
        ((long ulong double) 8)
        (t nil))
      (let* ((base (and elem-type (symbolp elem-type) (not (keywordp elem-type))
                        (ignore-errors (get-type-base (resolve-type-alias elem-type)))))
             (n (and base (symbolp base) (not (eq base elem-type)) (symbol-name base))))
        (cond ((null n) nil)
              ((member n '("SHORT" "USHORT" "HALF" "BFLOAT16") :test #'string=) 2)
              ((member n '("INT" "UINT" "FLOAT") :test #'string=) 4)
              ((member n '("LONG" "ULONG" "DOUBLE") :test #'string=) 8)
              (t nil)))))

(defun analyze-%pair-ok-p-expression (expr env context location)
  "Analyzer for (%pair-ok-p P0 P1), P0 / P1 aref forms naming adjacent elements of one storage.
   Type int (like a comparison).  An element type that cannot be packed analyses to the literal 0,
   so the guarded pair branch is dead and the scalar branch runs."
  (unless (= (length expr) 3)
    (error 'crisp-compiler-error :message "%pair-ok-p: expects two aref forms" :source-location location))
  (let* ((p0 (analyze-expression (second expr) env context (append location '(1))))
         (p1 (analyze-expression (third expr) env context (append location '(2))))
         (bytes (%197-pair-elem-bytes (semantic-node-type p0))))
    (log:debug "197 %pair-ok-p: elem-type=~a bytes=~a" (semantic-node-type p0) bytes)
    (if (and bytes (semantic-aref-p p0) (semantic-aref-p p1))
        (make-semantic-pair-ok-p :place0-node p0 :place1-node p1 :elem-bytes bytes
                                 :type 'int :source-location location)
        (make-semantic-literal :value-type 'int :value 0 :source-location location))))

(defun analyze-%store-pair-expression (expr env context location)
  "Analyzer for (%store-pair P0 P1 LO HI): one <2 x T> store when LO and HI already have P0's element
   type and that type packs; otherwise exactly (progn (set! P0 LO) (set! P1 HI)), so conversions
   and type errors are set!'s own.  The caller guards it with (%pair-ok-p P0 P1).
   Endeavour 210: LO / HI are compared by their SINGLE-VALUE type.  A function call's node type is the
   list of its return types -- (FLOAT) -- so an element passed through a store's :transformF never
   matched FLOAT and every pair fell back to two scalar stores (a B200 tcgen05 store lost all 128 of
   its st.global.v2)."
  (unless (= (length expr) 5)
    (error 'crisp-compiler-error :message "%store-pair: expects (%store-pair P0 P1 LO HI)"
           :source-location location))
  (destructuring-bind (p0-form p1-form lo-form hi-form) (rest expr)
    (let* ((p0 (analyze-expression p0-form env context (append location '(1))))
           (elem (semantic-node-type p0))
           (bytes (%197-pair-elem-bytes elem))
           (lo (analyze-expression lo-form env context (append location '(3))))
           (hi (analyze-expression hi-form env context (append location '(4)))))
      (if (and bytes (semantic-aref-p p0)
               (equal (get-single-value-type lo) elem) (equal (get-single-value-type hi) elem))
          (make-semantic-store-pair :place-node p0 :lo-node lo :hi-node hi :elem-bytes bytes
                                    :type 'nil :source-location location)
          (progn
            (log:debug "197 %store-pair: falling back to two set!s (elem ~a, lo ~a, hi ~a)"
                       elem (semantic-node-type lo) (semantic-node-type hi))
            (analyze-expression `(progn (set! ,p0-form ,lo-form) (set! ,p1-form ,hi-form))
                                env context location))))))

;;;; Endeavour 215 -- the %run-ok-p / %store-run analyzers.  See tests/spec/215-tcgen05-vector-stores/.

(defun analyze-%run-ok-p-expression (expr env context location)
  "Endeavour 215.  Analyzer for (%run-ok-p P0 P1), P0 / P1 aref forms naming adjacent elements of one
   storage.  Type int.  An element type that does not pack (endeavour 197's rule) analyses to the
   literal 0, so the guarded wide branch is dead and the pair / scalar arms behind it run."
  (unless (= (length expr) 3)
    (error 'crisp-compiler-error :message "%run-ok-p: expects two aref forms" :source-location location))
  (let* ((p0 (analyze-expression (second expr) env context (append location '(1))))
         (p1 (analyze-expression (third expr) env context (append location '(2))))
         (bytes (%197-pair-elem-bytes (semantic-node-type p0))))
    (log:debug "215 %run-ok-p: elem-type=~a bytes=~a" (semantic-node-type p0) bytes)
    (if (and bytes (semantic-aref-p p0) (semantic-aref-p p1))
        (make-semantic-run-ok-p :place0-node p0 :place1-node p1 :elem-bytes bytes
                                :type 'int :source-location location)
        (make-semantic-literal :value-type 'int :value 0 :source-location location))))

(defun analyze-%store-run-expression (expr env context location)
  "Endeavour 215.  Analyzer for (%store-run P0 .. Pn-1 V0 .. Vn-1): one semantic-store-run when every
   value already has P0's element type, that type packs, and the run is a whole number of 16-byte
   vectors; otherwise exactly (progn (set! P0 V0) ... (set! Pn-1 Vn-1)), so conversions and type errors
   are set!'s own.  Values are compared by their SINGLE-VALUE type (210's rule for :transformF calls).
   The caller guards it with (%run-ok-p P0 P1)."
  (let* ((args (rest expr))
         (n (floor (length args) 2)))
    (unless (and (evenp (length args)) (>= n 2))
      (error 'crisp-compiler-error :message "%store-run: expects (%store-run P0 .. Pn-1 V0 .. Vn-1), n >= 2"
             :source-location location))
    (let* ((place-forms (subseq args 0 n))
           (value-forms (subseq args n))
           (p0 (analyze-expression (first place-forms) env context (append location '(1))))
           (elem (semantic-node-type p0))
           (bytes (%197-pair-elem-bytes elem))
           (vals (loop for v in value-forms
                       for i from (1+ n)
                       collect (analyze-expression v env context (append location (list i))))))
      (if (and bytes (semantic-aref-p p0)
               (zerop (mod (* n bytes) 16))
               (every (lambda (v) (equal (get-single-value-type v) elem)) vals))
          (progn
            (log:debug "215 %store-run: ~a x ~a (~a bytes) -> ~a sixteen-byte store~:p"
                       n elem bytes (/ (* n bytes) 16))
            (make-semantic-store-run :place-node p0 :lo-node (first vals) :hi-node (second vals)
                                     :elem-bytes bytes :value-nodes vals
                                     :type 'nil :source-location location))
          (progn
            (log:debug "215 %store-run: falling back to ~a set!s (elem ~a, bytes ~a, value types ~a)"
                       n elem bytes (mapcar #'semantic-node-type vals))
            (analyze-expression `(progn ,@(mapcar (lambda (p v) `(set! ,p ,v)) place-forms value-forms))
                                env context location))))))

(defun register-197-pair-store-analyzers ()
  "Endeavour 197.  Registers %store-pair and %pair-ok-p (internal forms of the accumulator store
   lowering) in both packages, like the other % forms in register-control-analyzers.
   Endeavour 215: also %store-run / %run-ok-p (the tcgen05 store's 16-byte arm)."
  (dolist (entry (list (cons "%STORE-PAIR" #'analyze-%store-pair-expression)
                       (cons "%PAIR-OK-P"  #'analyze-%pair-ok-p-expression)
                       (cons "%STORE-RUN"  #'analyze-%store-run-expression)
                       (cons "%RUN-OK-P"   #'analyze-%run-ok-p-expression)))
    (let ((sym-cl (intern (car entry) (find-package :crisp-language)))
          (sym-cc (intern (car entry) (find-package :crisp.compiler))))
      (setf (gethash sym-cl *expression-analyzers*) (cdr entry))
      (unless (eq sym-cl sym-cc)
        (setf (gethash sym-cc *expression-analyzers*) (cdr entry))))))

(defun register-control-analyzers ()
  "Registers all control flow expression analyzers, including loop-vector-stride,
   tensor-stride, grid-stride, tile-stride, hardware-stride, workgroup-stride,
   and (111 Phase 1a) load-tile-at / store-tile-at.
   Endeavor 113: also registers request-load-tile-at and await-request.
   Endeavour 197: also %store-pair / %pair-ok-p."
  (def-expression-analyzer function analyze-function-literal)
  (def-expression-analyzer common-lisp:function analyze-function-literal)
  (def-expression-analyzer funcall analyze-funcall-expression)
  (def-expression-analyzer let analyze-let-expression)
  (def-expression-analyzer common-lisp:let analyze-let-expression)
  (def-expression-analyzer let* analyze-let-expression)
  (def-expression-analyzer common-lisp:let* analyze-let-expression)
  (def-expression-analyzer progn analyze-progn-expression)
  (def-expression-analyzer sizeof analyze-sizeof-expression)
  (def-expression-analyzer compiler-no-op analyze-compiler-no-op)
  (def-expression-analyzer is-set? analyze-is-set-expression)
  (def-expression-analyzer if analyze-if-expression)
  (def-expression-analyzer when analyze-when-expression)
  (def-expression-analyzer common-lisp:when analyze-when-expression)
  (def-expression-analyzer unless analyze-unless-expression)
  (def-expression-analyzer common-lisp:unless analyze-unless-expression)
  (def-expression-analyzer if+ analyze-if+-expression)
  (def-expression-analyzer when+ analyze-when+-expression)
  (def-expression-analyzer unless+ analyze-unless+-expression)
  (def-expression-analyzer dotimes+ analyze-dotimes+-expression)
  ;; Endeavor 126 (pass 5): with-precision — register under BOTH :crisp-language and
  ;; :crisp.compiler so a form read in either package dispatches (cf. warp builtins).
  (let ((sym-cl (intern "WITH-PRECISION" (find-package :crisp-language)))
        (sym-cc (intern "WITH-PRECISION" (find-package :crisp.compiler))))
    (setf (gethash sym-cl *expression-analyzers*) #'analyze-with-precision-expression)
    (unless (eq sym-cl sym-cc)
      (setf (gethash sym-cc *expression-analyzers*) #'analyze-with-precision-expression)))
  ;; Endeavor 139 (Chapter 3): warp specialization — the warp-role split.
  (let ((sym-cl (intern "WITH-WARP-SPECIALIZATION" (find-package :crisp-language)))
        (sym-cc (intern "WITH-WARP-SPECIALIZATION" (find-package :crisp.compiler))))
    (setf (gethash sym-cl *expression-analyzers*) #'analyze-with-warp-specialization-expression)
    (unless (eq sym-cl sym-cc)
      (setf (gethash sym-cc *expression-analyzers*) #'analyze-with-warp-specialization-expression)))
  (def-expression-analyzer uniformity-state analyze-uniformity-state)
  (def-expression-analyzer provably-uniform? analyze-provably-uniform?)
  (def-expression-analyzer provably-divergent? analyze-provably-divergent?)
  (def-expression-analyzer to-workgroup-uniform analyze-to-workgroup-uniform)
  (def-expression-analyzer to-warp-uniform analyze-to-warp-uniform)
  ;; Endeavor 122 (FFI) Pass 4: handle forms (analyzers live in the overlay).
  (def-expression-analyzer make-c-handle analyze-make-c-handle)
  (def-expression-analyzer get-pointer analyze-get-pointer)
  (def-expression-analyzer return analyze-return-expression)
  (def-expression-analyzer explicit-return analyze-return-expression)
  (def-expression-analyzer semantic-return analyze-return-expression)
  (def-expression-analyzer quote analyze-quote)

  (def-expression-analyzer def-function analyze-nested-def-function)
  (def-expression-analyzer template-instantiation analyze-template-instantiation)
  (def-expression-analyzer common-lisp:eval-when analyze-eval-when)
  (let ((sym-cl (intern "LENGTH~" (find-package :crisp-language)))
        (sym-cc (intern "LENGTH~" (find-package :crisp.compiler))))
    (setf (gethash sym-cl *expression-analyzers*) #'analyze-length-tilde-expression)
    (setf (gethash sym-cc *expression-analyzers*) #'analyze-length-tilde-expression))
  (let ((sym-cl (intern "DOTIMES" (find-package :crisp-language)))
        (sym-cc (intern "DOTIMES" (find-package :crisp.compiler))))
    (setf (gethash sym-cl *expression-analyzers*) #'analyze-dotimes-expression)
    (unless (eq sym-cl sym-cc)
      (setf (gethash sym-cc *expression-analyzers*) #'analyze-dotimes-expression)))
  ;; Endeavour 172: dec-times, dec-times-by-half/-by-factor, do-times-by-doubling/-by-multiply,
  ;; do-power-step, dec-power-step, and every + form.
  (register-loop-variant-analyzers)
  ;; Endeavour 200 (BUG 148): the while analyzer is registered ONLY as crisp.compiler::%while.  It was also
  ;; registered as crisp-language::while, so authors could write unbounded loops -- Crisp is not
  ;; Turing-complete.  The compiler hides a spin (sync-wait, look-back-scan) as %while, which no user form names.
  (setf (gethash (intern "%WHILE" (find-package :crisp.compiler)) *expression-analyzers*)
        #'analyze-while-expression)
  ;; Endeavour 201: look-back-scan's typed helpers and its phase-1 backward check (src/analysis/ops.lisp).
  (setf (gethash (intern "%LBS-TO-BITS" (find-package :crisp.compiler)) *expression-analyzers*)
        #'analyze-lbs-to-bits)
  (setf (gethash (intern "%LBS-FROM-BITS" (find-package :crisp.compiler)) *expression-analyzers*)
        #'analyze-lbs-from-bits)
  (setf (gethash (intern "%LOOK-BACK-SCAN-INTEGER-ONLY" (find-package :crisp.compiler)) *expression-analyzers*)
        #'analyze-lbs-integer-adjoint)
  (let ((sym-cl (intern "LOOP-VECTOR-STRIDE" (find-package :crisp-language)))
        (sym-cc (intern "LOOP-VECTOR-STRIDE" (find-package :crisp.compiler))))
    (setf (gethash sym-cl *expression-analyzers*) #'analyze-loop-vector-stride-expression)
    (unless (eq sym-cl sym-cc)
      (setf (gethash sym-cc *expression-analyzers*) #'analyze-loop-vector-stride-expression)))
  ;; Endeavour 180: a misplaced (declare (unroll ...)) is named, not reported as an unsupported form.
  (dolist (pkg (list (find-package :crisp-language) (find-package :crisp.compiler)))
    (setf (gethash (intern "DECLARE" pkg) *expression-analyzers*) #'analyze-declare-expression))
  (let ((sym-cl (intern "TENSOR-STRIDE" (find-package :crisp-language)))
        (sym-cc (intern "TENSOR-STRIDE" (find-package :crisp.compiler))))
    (setf (gethash sym-cl *expression-analyzers*) #'analyze-tensor-stride-expression)
    (unless (eq sym-cl sym-cc)
      (setf (gethash sym-cc *expression-analyzers*) #'analyze-tensor-stride-expression)))
  (let ((sym-cl (intern "GRID-STRIDE" (find-package :crisp-language)))
        (sym-cc (intern "GRID-STRIDE" (find-package :crisp.compiler))))
    (setf (gethash sym-cl *expression-analyzers*) #'analyze-grid-stride-expression)
    (unless (eq sym-cl sym-cc)
      (setf (gethash sym-cc *expression-analyzers*) #'analyze-grid-stride-expression)))
  (let ((sym-cl (intern "TILE-STRIDE" (find-package :crisp-language)))
        (sym-cc (intern "TILE-STRIDE" (find-package :crisp.compiler))))
    (setf (gethash sym-cl *expression-analyzers*) #'analyze-tile-stride-expression)
    (unless (eq sym-cl sym-cc)
      (setf (gethash sym-cc *expression-analyzers*) #'analyze-tile-stride-expression)))
  (let ((sym-cl (intern "HARDWARE-STRIDE" (find-package :crisp-language)))
        (sym-cc (intern "HARDWARE-STRIDE" (find-package :crisp.compiler))))
    (setf (gethash sym-cl *expression-analyzers*) #'analyze-hardware-stride-expression)
    (unless (eq sym-cl sym-cc)
      (setf (gethash sym-cc *expression-analyzers*) #'analyze-hardware-stride-expression)))
  (let ((sym-cl (intern "WORKGROUP-STRIDE" (find-package :crisp-language)))
        (sym-cc (intern "WORKGROUP-STRIDE" (find-package :crisp.compiler))))
    (setf (gethash sym-cl *expression-analyzers*) #'analyze-workgroup-stride-expression)
    (unless (eq sym-cl sym-cc)
      (setf (gethash sym-cc *expression-analyzers*) #'analyze-workgroup-stride-expression)))
  (register-warp-builtins)
  ;; (Old element-coordinate load/store aliases removed — endeavor 135 rename.
  ;;  The load-tile-at / store-tile-at primitives are registered below.)
  (let ((sym-cl (intern "LOAD-TILE" (find-package :crisp-language)))
        (sym-cc (intern "LOAD-TILE" (find-package :crisp.compiler))))
    (setf (gethash sym-cl *expression-analyzers*) #'analyze-load-tile-expression)
    (unless (eq sym-cl sym-cc)
      (setf (gethash sym-cc *expression-analyzers*) #'analyze-load-tile-expression)))
  (let ((sym-cl (intern "STORE-TILE" (find-package :crisp-language)))
        (sym-cc (intern "STORE-TILE" (find-package :crisp.compiler))))
    (setf (gethash sym-cl *expression-analyzers*) #'analyze-store-tile-expression)
    (unless (eq sym-cl sym-cc)
      (setf (gethash sym-cc *expression-analyzers*) #'analyze-store-tile-expression)))
  ;; Endeavor 135 — matrix-multiply-tile-stride (scratch path) + fill-tile.
  (let ((sym-cl (intern "MATRIX-MULTIPLY-TILE-STRIDE" (find-package :crisp-language)))
        (sym-cc (intern "MATRIX-MULTIPLY-TILE-STRIDE" (find-package :crisp.compiler))))
    (setf (gethash sym-cl *expression-analyzers*) #'analyze-matrix-multiply-tile-stride-expression)
    (unless (eq sym-cl sym-cc)
      (setf (gethash sym-cc *expression-analyzers*) #'analyze-matrix-multiply-tile-stride-expression)))
  (let ((sym-cl (intern "FILL-TILE" (find-package :crisp-language)))
        (sym-cc (intern "FILL-TILE" (find-package :crisp.compiler))))
    (setf (gethash sym-cl *expression-analyzers*) #'analyze-fill-tile-expression)
    (unless (eq sym-cl sym-cc)
      (setf (gethash sym-cc *expression-analyzers*) #'analyze-fill-tile-expression)))
  (let ((sym-cl (intern "LOAD-LOCAL" (find-package :crisp-language)))
        (sym-cc (intern "LOAD-LOCAL" (find-package :crisp.compiler))))
    (setf (gethash sym-cl *expression-analyzers*) #'analyze-load-local-expression)
    (unless (eq sym-cl sym-cc)
      (setf (gethash sym-cc *expression-analyzers*) #'analyze-load-local-expression)))
  (let ((sym-cl (intern "STORE-GLOBAL" (find-package :crisp-language)))
        (sym-cc (intern "STORE-GLOBAL" (find-package :crisp.compiler))))
    (setf (gethash sym-cl *expression-analyzers*) #'analyze-store-global-expression)
    (unless (eq sym-cl sym-cc)
      (setf (gethash sym-cc *expression-analyzers*) #'analyze-store-global-expression)))
  (let ((sym-cl (intern "%UNIFORM-WHEN" (find-package :crisp-language)))
        (sym-cc (intern "%UNIFORM-WHEN" (find-package :crisp.compiler))))
    (setf (gethash sym-cl *expression-analyzers*) #'analyze-%uniform-when-expression)
    (unless (eq sym-cl sym-cc)
      (setf (gethash sym-cc *expression-analyzers*) #'analyze-%uniform-when-expression)))
  (let ((sym-cl (intern "%LOAD-TILE-AT-BWD" (find-package :crisp-language)))
        (sym-cc (intern "%LOAD-TILE-AT-BWD" (find-package :crisp.compiler))))
    (setf (gethash sym-cl *expression-analyzers*) #'analyze-%load-tile-at-bwd-expression)
    (unless (eq sym-cl sym-cc)
      (setf (gethash sym-cc *expression-analyzers*) #'analyze-%load-tile-at-bwd-expression)))
  (let ((sym-cl (intern "%STORE-TILE-AT-BWD" (find-package :crisp-language)))
        (sym-cc (intern "%STORE-TILE-AT-BWD" (find-package :crisp.compiler))))
    (setf (gethash sym-cl *expression-analyzers*) #'analyze-%store-tile-at-bwd-expression)
    (unless (eq sym-cl sym-cc)
      (setf (gethash sym-cc *expression-analyzers*) #'analyze-%store-tile-at-bwd-expression)))
  (let ((sym-cl (intern "AWAIT" (find-package :crisp-language)))
        (sym-cc (intern "AWAIT" (find-package :crisp.compiler))))
    (setf (gethash sym-cl *expression-analyzers*) #'analyze-await-expression)
    (unless (eq sym-cl sym-cc)
      (setf (gethash sym-cc *expression-analyzers*) #'analyze-await-expression)))
  ;; Endeavor 139 (Chapter 3): signal — the consumer's manual mbarrier.arrive on an empty ring.
  (let ((sym-cl (intern "SIGNAL" (find-package :crisp-language)))
        (sym-cc (intern "SIGNAL" (find-package :crisp.compiler))))
    (setf (gethash sym-cl *expression-analyzers*) #'analyze-signal-expression)
    (unless (eq sym-cl sym-cc)
      (setf (gethash sym-cc *expression-analyzers*) #'analyze-signal-expression)))
  (let ((sym-cl (intern "LOAD-TILE-AT" (find-package :crisp-language)))
        (sym-cc (intern "LOAD-TILE-AT" (find-package :crisp.compiler))))
    (setf (gethash sym-cl *expression-analyzers*) #'analyze-load-tile-at-expression)
    (setf (gethash sym-cc *expression-analyzers*) #'analyze-load-tile-at-expression))
  (let ((sym-cl (intern "STORE-TILE-AT" (find-package :crisp-language)))
        (sym-cc (intern "STORE-TILE-AT" (find-package :crisp.compiler))))
    (setf (gethash sym-cl *expression-analyzers*) #'analyze-store-tile-at-expression)
    (setf (gethash sym-cc *expression-analyzers*) #'analyze-store-tile-at-expression))
  (let ((sym-cl (intern "MAKE-ASYNC-BARRIER" (find-package :crisp-language)))
        (sym-cc (intern "MAKE-ASYNC-BARRIER" (find-package :crisp.compiler))))
    (setf (gethash sym-cl *expression-analyzers*) #'analyze-make-async-barrier-expression)
    (setf (gethash sym-cc *expression-analyzers*) #'analyze-make-async-barrier-expression))
  ;; Endeavor 138 (Chapter 2): a ring of async barriers for pipelining.
  (let ((sym-cl (intern "MAKE-ASYNC-BARRIER-RING" (find-package :crisp-language)))
        (sym-cc (intern "MAKE-ASYNC-BARRIER-RING" (find-package :crisp.compiler))))
    (setf (gethash sym-cl *expression-analyzers*) #'analyze-make-async-barrier-ring-expression)
    (unless (eq sym-cl sym-cc)
      (setf (gethash sym-cc *expression-analyzers*) #'analyze-make-async-barrier-ring-expression)))
  ;; Endeavor 136 (Chapter 1): internal forms produced by the async load-tile-at expansion.
  (let ((sym-cl (intern "%CP-ASYNC-COPY-ELEM" (find-package :crisp-language)))
        (sym-cc (intern "%CP-ASYNC-COPY-ELEM" (find-package :crisp.compiler))))
    (setf (gethash sym-cl *expression-analyzers*) #'analyze-%cp-async-copy-elem-expression)
    (unless (eq sym-cl sym-cc)
      (setf (gethash sym-cc *expression-analyzers*) #'analyze-%cp-async-copy-elem-expression)))
  ;; Endeavour 186: the load-tile-at identity, converted to the tile's element type.
  (let ((sym-cl (intern "%ELEMENT-OF-CAST" (find-package :crisp-language)))
        (sym-cc (intern "%ELEMENT-OF-CAST" (find-package :crisp.compiler))))
    (setf (gethash sym-cl *expression-analyzers*) #'analyze-%element-of-cast-expression)
    (unless (eq sym-cl sym-cc)
      (setf (gethash sym-cc *expression-analyzers*) #'analyze-%element-of-cast-expression)))
  (let ((sym-cl (intern "%CP-ASYNC-COMMIT" (find-package :crisp-language)))
        (sym-cc (intern "%CP-ASYNC-COMMIT" (find-package :crisp.compiler))))
    (setf (gethash sym-cl *expression-analyzers*) #'analyze-%cp-async-commit-expression)
    (unless (eq sym-cl sym-cc)
      (setf (gethash sym-cc *expression-analyzers*) #'analyze-%cp-async-commit-expression)))
  ;; Endeavor 136 (Chapter 1, SPV): internal form from the async SPV load-tile expansion.
  (let ((sym-cl (intern "%SPIRV-ASYNC-COPY" (find-package :crisp-language)))
        (sym-cc (intern "%SPIRV-ASYNC-COPY" (find-package :crisp.compiler))))
    (setf (gethash sym-cl *expression-analyzers*) #'analyze-%spirv-async-copy-expression)
    (unless (eq sym-cl sym-cc)
      (setf (gethash sym-cc *expression-analyzers*) #'analyze-%spirv-async-copy-expression)))
  ;; Endeavour 184: return-from-loop, and the D3 check on every *-STRIDE loop -- a stride loop expands
  ;; into a hidden dotimes, which return-from-loop must not silently leave.
  (dolist (pkg (list (find-package :crisp-language) (find-package :crisp.compiler)))
    (when pkg
      (setf (gethash (intern "RETURN-FROM-LOOP" pkg) *expression-analyzers*)
            #'analyze-return-from-loop-expression)))
  (let ((wrapped '()))
    (maphash (lambda (sym fn)
               (declare (ignore fn))
               (let ((n (symbol-name sym)))
                 (when (and (> (length n) 7) (string= "-STRIDE" n :start2 (- (length n) 7)))
                   (push sym wrapped))))
             *expression-analyzers*)
    (dolist (sym wrapped)
      (setf (gethash sym *expression-analyzers*)
            (%rfl-wrap-stride-analyzer (symbol-name sym) (gethash sym *expression-analyzers*))))
    (log:debug "184: return-from-loop registered; stride analysers wrapped: ~a" wrapped))
  ;; Endeavour 197: %store-pair / %pair-ok-p.
  (register-197-pair-store-analyzers))

;;;; ============================================================================================
;;;; Folded in from overlays/crisp-compiler-overlay.lisp on 2026-08-26.
;;;; These were appended to the overlay in this order and are kept in it, because
;;;; later definitions here reference earlier ones.
;;;; ============================================================================================
(defun %parse-mma-lowering-decl (decl kernel-name profile)
  "Validate a (mma-lowering <keyword>) declaration and return the chosen lowering keyword.

   DECL absent -> the active profile's default (its first :mma-lowerings entry, else :coop-matrix).
   DECL present -> that lowering, if the profile offers it; otherwise a compile-time REFUSAL.

   The refusal is the point.  Silently falling back to the portable path would hand the user a slow
   kernel with no way to tell that their request was ignored -- exactly the failure mode that hid
   :warps-on-a-ring being a no-op through two endeavours."
  (let ((available (%hp-mma-lowerings profile)))
    (if (null decl)
        (first available)
        (let ((v (second decl)))
          (unless (and (= (length decl) 2) (keywordp v))
            (error 'crisp-compiler-error
              :message (format nil "mma-lowering takes exactly one keyword (kernel ~a), e.g. (mma-lowering :coop-matrix).  Got ~S."
                               kernel-name decl)
              :source-location nil))
          (unless (member v *known-mma-lowerings*)
            (error 'crisp-compiler-error
              :message (format nil "mma-lowering ~s is not a lowering Crisp knows (kernel ~a).  Known lowerings: ~{~s~^, ~}"
                               v kernel-name *known-mma-lowerings*)
              :source-location nil))
          (unless (member v available)
            (error 'crisp-compiler-error
              :message (format nil "mma-lowering ~s is not available on the active hardware profile (kernel ~a).  This profile offers: ~{~s~^, ~}.  Crisp REFUSES rather than falling back to a different lowering, because a silent downgrade would give you a slow kernel and no way to see why.  Either pick an offered lowering, or add ~s to the profile's :mma-lowerings once a backend implements it"
                               v kernel-name available v)
              :source-location nil))
          v))))

;;; ==================================================================
;;; Endeavour 163 — helpers folded in from overlays/crisp-compiler-overlay.lisp
;;; on 2026-09-06.  Appended rather than placed beside their callers; move them
;;; if a tidier home is wanted.  Function calls are late-bound, so position only
;;; affects compile-time style warnings, not behaviour.
;;; ==================================================================


;;; Endeavour 152: this function was an OVERLAY WRAPPER around the original definition,
;;; captured with (fdefinition ...) at load time.  That trick cannot survive the move into
;;; src -- the capture would find the wrapper itself.  The original body is preserved
;;; verbatim as %analyze-nvvm-tma-load-tile-at-base, and the wrapper below calls it directly.




;;; ======================================================================
;;; BUG 057 — load-tile-at across an ELEMENT-TYPE mismatch is now REFUSED.
;;;
;;; It used to compile clean and corrupt memory: staging a `float` global into a `half` scratch
;;; tile emitted NO fptrunc and NOT ONE `store half` -- only `store float ... ptr addrspace(3)`,
;;; i.e. 4-byte values written into a 2-byte-element SLM tile, overrunning it by 2x while every
;;; element after the first sat at the wrong offset.  The coop-matrix types in the same module
;;; were half, so the MMA then read packed-half lanes out of float bit patterns.  Observed via
;;; VERIFY-AUTODIFF as analytical=30.87 / numerical=0.0 against an expected 1.2.
;;;
;;; REFUSED RATHER THAN CONVERTED, deliberately.  Emitting an implicit fptrunc here would bury
;;; per-element cast instructions inside a bulk staging loop that exists to be fast -- the one
;;; place in a GPU kernel where hidden work is least acceptable -- and it would silently change
;;; the numerics of a load the user believes is a copy.  Crisp already prefers a compile-time
;;; refusal to a helpful guess (see BUG 035, and 161's wgmma operand-shape refusal).  If a user
;;; genuinely wants a narrowing stage, they can write it explicitly with workgroup-stride and a
;;; cast, where the cost is visible in the source.
;;; ======================================================================
;; BUG 057, final form.  The first cut used a hand-rolled canonicalize + (tensor ELEM ...) match
;; and never fired: a KERNEL PARAM's type is not a list at all, it is the generated record name
;; TENSOR_FLOAT_2_GLOBAL_COMPACT_LAST, while the let-bound tile's type IS a (TENSOR ...) list.
;; get-array-element-type already handles BOTH -- it unmangles the template-struct name -- so it
;; replaces the bespoke extractor rather than teaching a second thing the same trick.
(defun %tlc-check-elem-match-base (src tile env op-name location)
  "BUG 057: refuse a tile-staging op whose SOURCE and DESTINATION element types differ.

   A tile stage is a COPY.  Staging a `float` global into a `half` tile emitted no fptrunc and
   no `store half`, only `store float ... ptr addrspace(3)` -- 4-byte values into a
   2-byte-element SLM tile, overrunning it 2x with every element past the first at the wrong
   offset.  It compiled clean and corrupted memory.

   Refused rather than converted: an implicit fptrunc would put per-element casts inside a bulk
   staging loop whose entire purpose is speed, and would silently change the numerics of a load
   the user reads as a copy.

   Both types come from a pure environment lookup, so no sub-expression is re-analysed and no
   side effect is duplicated.  Skipped whenever either side's element type cannot be determined,
   which keeps a false refusal off kernels this was never about.

   Endeavour 208: %tlc-check-elem-match (below) wraps this; block codes staged into a uchar tile
   are accepted before this check."
  (when (and (symbolp src) (symbolp tile))
    (let ((src-pd  (find-variable-in-env src env))
          (tile-pd (find-variable-in-env tile env)))
      (when (and src-pd tile-pd)
        (let ((src-elem  (get-array-element-type (parameter-def-type src-pd)))
              (tile-elem (get-array-element-type (parameter-def-type tile-pd))))
          (log:debug "057 elem-check ~a: ~a=~a vs ~a=~a" op-name src src-elem tile tile-elem)
          (when (and src-elem tile-elem
                     (not (eq src-elem tile-elem))
                     (not (ignore-errors (types-equivalent-p src-elem tile-elem))))
            (error 'crisp-compiler-error
              :message (format nil "~a: element type mismatch — source ~a holds ~a but tile ~a holds ~a.  A tile stage is a COPY, not a conversion: it would write ~a-sized values into a ~a-sized buffer.  Give the tile the source's element type, or stage the conversion explicitly (workgroup-stride + a cast) so its cost is visible."
                               op-name src src-elem tile tile-elem src-elem tile-elem)
              :source-location location)))))))

(defun %tlc-check-elem-match (src tile env op-name location)
  "Endeavour 208 phase 4 wrapper.  A matrix of a microfloat block holds its packed codes, and the
   source rewrite stages them into a uchar tile: that pair is the byte copy it looks like, so it is
   accepted.  Every other pair goes to BUG 057's check."
  (let* ((src-pd  (and (symbolp src) (find-variable-in-env src env)))
         (tile-pd (and (symbolp tile) (find-variable-in-env tile env)))
         (se (and src-pd (get-array-element-type (parameter-def-type src-pd))))
         (te (and tile-pd (get-array-element-type (parameter-def-type tile-pd)))))
    (if (and se te (%208-block-info se) (%208-sym= te "UCHAR"))
        (log:debug "208 ~a: block codes ~a (~a) staged as bytes into ~a" op-name src se tile)
        (%tlc-check-elem-match-base src tile env op-name location))))


;;;; ===========================================================================================
;;;; Endeavour 222 -- soa-vector.  tests/spec/222-soa-vector/soa-vector.md
;;;; ===========================================================================================

(defun analyze-loop-soa-stride-expression (expr env context location)
  "Endeavour 222: (loop-soa-stride sv (i) body...) -- each thread gets its indices into the
   soa-vector SV, exactly as loop-vector-stride over one of its field arrays (they all have
   length~ sv): it IS (loop-vector-stride (m1~ sv) (i) body...), m1 the struct's first member.
   Declarations (unroll ...) pass through; the stream default is sized by m1's type."
  (unless (and (>= (length expr) 3) (listp (third expr)) (= (length (third expr)) 1)
               (symbolp (first (third expr))))
    (error 'crisp-compiler-error
           :message "Malformed loop-soa-stride: expected (loop-soa-stride SOA-VECTOR (VAR) BODY...)"
           :source-location location))
  (let* ((sv-form (second expr))
         (parts   (%soa-operand-parts sv-form env context location "loop-soa-stride"))
         (first-m (first (%soa-runtime-members (find-struct-definition-by-name (first parts)))))
         (lvs     (intern "LOOP-VECTOR-STRIDE" :crisp-language))
         (form    `(,lvs (,(%soa-accessor-symbol (first first-m)) ,sv-form) ,@(cddr expr))))
    (log:debug "222: loop-soa-stride over ~s => loop-vector-stride over ~s" sv-form (second form))
    (analyze-expression form env context location)))

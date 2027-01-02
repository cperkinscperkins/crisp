;;; src/analysis/core.lisp
(in-package :crisp.compiler)

;;; ============================================================================================
;;; Endeavour 194 -- two-level uniformity: WORKGROUP-uniform vs WARP-uniform.
;;; Design + decisions: tests/spec/194-uniformity/uniformity.md
;;;
;;; Two questions at every program point:
;;;   does every thread of the WORKGROUP arrive here?  -- barriers need it  (*in-divergent-conditional*)
;;;   does every lane of the WARP arrive here?         -- warp collectives need it (*in-lane-divergent*)
;;; and a third uniformity value, :warp-uniform, between :uniform and :divergent.
;;; The scope rules live in analysis/control.lisp (%194-call-in-scope, %194-judge-loop).
;;; ============================================================================================

;; internal-compile-function (below) BINDS these.  *divergent-scope-depth* is defvar'd later in this
;; file and the other two in analysis/control.lisp, which compiles after it.  src/specials.lisp
;; (generated, loaded first) already proclaims every global special; this keeps the bindings correct
;; even read on their own -- a binding compiled before its defvar would otherwise silently be LEXICAL.
(declaim (special *divergent-scope-depth* *in-divergent-conditional* *loop-exit-context*))

(defvar *in-lane-divergent* nil
  "Endeavour 194: T when some LANES of a warp may not reach the code being analysed -- inside a branch,
   a loop bound or a loop exit governed by a per-thread (:divergent or :unknown) value.  A warp
   collective (shuffle, reduce-warp, to-warp-uniform, sync-warp, or a call to a function containing one)
   is refused here.  Its workgroup-level partner is *in-divergent-conditional*, which a merely
   WARP-uniform condition also sets: a barrier needs the whole workgroup, a collective only the warp.")

(defvar *194-divergence-reason* nil
  "Endeavour 194: why *in-divergent-conditional* is set, for the refusal message -- :conditional (a
   per-thread if / when / unless / cond), :warp-conditional (a condition only WARP-uniform), or
   :loop-bound (a loop whose trip count is not uniform).  NIL outside any such scope.")

(defvar *194-loop-level* :uniform
  "Endeavour 194: the lowest uniformity of the conditions entered SINCE the innermost dotimes-family
   loop began.  A return-from-loop records it as the uniformity of that exit.")

(defstruct %194-loop-record
  "Endeavour 194: what the innermost dotimes-family loop's body contained, judged when the loop ends.
   EXITS  -- the scope level of each of its own return-from-loop forms.
   EVENTS -- (kind name location nested) for each barrier (:barrier) or warp collective (:collective)
             in it, nested loops included: an exit of THIS loop strands threads before all of them.
             NESTED is T when the event sits in a nested loop or behind a call (BUG 141, SPIR-V).
   SETS   -- the variables (parameter-defs) set! in it, lowered to the exit level afterwards."
  (exits nil) (events nil) (sets nil))

(defvar *194-loop* nil
  "Endeavour 194: the %194-loop-record of the innermost dotimes-family loop being analysed, or NIL.")

(defstruct %194-fn-summary
  "Endeavour 194: what a function's body does that its CALLERS must know (D3/D4).
   BARRIER    -- the name of a barrier it reaches (directly or through a callee), or NIL.
   COLLECTIVE -- the name of a warp collective it reaches, or NIL.
   RETURNS    -- the uniformity of each (return ...) it executes, joined with the scope it ran in."
  (barrier nil) (collective nil) (returns nil))

(defvar *194-fn-summary* nil
  "Endeavour 194: the %194-fn-summary of the function whose body is being analysed, or NIL.")

(defvar *194-function-summaries* (make-hash-table :test #'equal)
  "Endeavour 194: function NAME (string) -> %194-fn-summary, filled as each function is compiled.
   Overloads of one name share an entry, merged conservatively.  Cleared by initialize-compiler.")

(defvar *194-lane-index-names* nil
  "Endeavour 194 (D-194-15): names of let-bound variables holding the local thread index --
   (get-local-linear-id), or (get-local-id 0), through to-ulong / to-uint / to-long / to-int.  The
   provenance %194-warp-index-division-p needs to see that (/ tid 32ul) is warp-uniform; uniformity values
   alone cannot, since tid itself is just :divergent.")

(defun %194-level (u)
  "Endeavour 194: uniformity U as a SCOPE level -- :uniform, :warp-uniform or :divergent.  :unknown
   proves nothing, so it counts as :divergent."
  (cl:case u
    ((:uniform :warp-uniform) u)
    (t :divergent)))

(defun %194-meet (a b)
  "Endeavour 194: the lower of two scope levels, ordered :uniform > :warp-uniform > :divergent."
  (let ((a (%194-level a))
        (b (%194-level b)))
    (cl:cond ((or (eq a :divergent) (eq b :divergent)) :divergent)
             ((or (eq a :warp-uniform) (eq b :warp-uniform)) :warp-uniform)
             (t :uniform))))

(defun %194-current-level ()
  "Endeavour 194: the scope level of the code being analysed right now."
  (cl:cond ((or *in-lane-divergent* (> *divergent-scope-depth* 0)) :divergent)
           (*in-divergent-conditional* :warp-uniform)
           (t :uniform)))

(defun %194-summary-key (name)
  "Endeavour 194: the *194-function-summaries* key for function NAME (a symbol or string)."
  (string-upcase (if (symbolp name) (symbol-name name) (princ-to-string name))))

(defun %194-record-summary (name summary)
  "Endeavour 194: stores SUMMARY for function NAME, merging with an overload already stored -- a call
   site cannot always tell overloads apart, so the merge is the conservative union."
  (let* ((key (%194-summary-key name))
         (old (gethash key *194-function-summaries*)))
    (setf (gethash key *194-function-summaries*)
          (if old
              (make-%194-fn-summary
               :barrier (or (%194-fn-summary-barrier old) (%194-fn-summary-barrier summary))
               :collective (or (%194-fn-summary-collective old) (%194-fn-summary-collective summary))
               :returns (append (%194-fn-summary-returns summary) (%194-fn-summary-returns old)))
              summary))))

(defun %194-summary-result (summary)
  "Endeavour 194: the uniformity of a call's result from its callee SUMMARY -- the join of every return
   it executes, whatever the arguments.  :unknown when nothing was recorded."
  (let ((rs (and summary (%194-fn-summary-returns summary))))
    (if rs (%uniformity-join rs) :unknown)))

(defun %194-clear-summaries ()
  "Endeavour 194: forgets every function summary.  Called by initialize-compiler, which lives in
   src/compiler.lisp -- compiled before this file, hence a function rather than the variable."
  (clrhash *194-function-summaries*))

(defun %194-lane-index-node-p (n)
  "Endeavour 194: T when the analysed node N is the local thread index, through casts."
  (cl:cond ((semantic-cast-p n) (%194-lane-index-node-p (semantic-cast-arg n)))
           ((semantic-var-read-p n) (and (member (semantic-var-read-name n) *194-lane-index-names*) t))
           ((semantic-gpu-builtin-p n)
            (let ((b (semantic-gpu-builtin-builtin-name n)))
              (or (eq b :get-local-linear-id)
                  (and (eq b :get-local-id) (eql (semantic-gpu-builtin-dimension n) 0)))))
           (t nil)))

(defun %194-one-dimensional-workgroup-p ()
  "Endeavour 194: T when the function being compiled declares a compile-time workgroup that is 1-D
   (Y = Z = 1).  Warps are then consecutive runs of the local index on both targets."
  (let ((dims (and *compiler-context*
                   (%declared-local-size-dims (compiler-context-declarations *compiler-context*)))))
    (and dims (every (lambda (d) (= d 1)) (rest dims)))))

(defun %194-warp-index-division-p (node)
  "Endeavour 194 (D-194-15): T when the division NODE is (/ <local thread index> K) with K a literal the
   warp size divides, in a 1-D workgroup -- constant across every warp, so :warp-uniform.  (K need only
   be a multiple of the width the kernel is compiled against: a smaller real warp divides it too.)"
  (let ((r (semantic-div-right-arg node)))
    (and (semantic-literal-p r)
         (integerp (semantic-literal-value r))
         (plusp (semantic-literal-value r))
         (zerop (mod (semantic-literal-value r) (%173-warp-size)))
         (%194-lane-index-node-p (semantic-div-left-arg node))
         (%194-one-dimensional-workgroup-p))))

(defvar *176-generic-scratch-range* (make-hash-table :test 'eq)
  "Endeavour 176.  Generic (&optional / &key) function name -> (START . COUNT): the scratch counter
   before its body was scanned, and how many scratch buffers the scan registered.  Set by Pass 1
   (multi-pass) or at the function's skip point (single-pass); read when its variants are generated.")

(defvar *analysis-access-mode* :read)


(defvar *in-dispatch-context* nil
  "T when the analyzer is inside a def-kernel/def-grid-function body.
   Used to restrict GPU built-in calls to kernel entry points only.")


(defvar *in-grid-level-context* nil
  "T when the analyzer is currently inside a (declare (grid-level)) let/progn scope.
   Grid-level contexts cannot be nested inside each other.")

(defvar *in-workgroup-level-context* nil
  "T when the analyzer is currently inside a (declare (workgroup-level)) let/progn scope.
   Workgroup-level contexts cannot be nested inside each other.")


(defun %dvec-integral-type-p (type-sym)
  "Returns T if TYPE-SYM is a registered integer (signed or unsigned) Crisp type."
  (let ((ct (gethash type-sym *crisp-types*)))
    (and ct (member (crisp-type-category ct) '(:signed-int :unsigned-int)))))

(defun %dvec-float-type-p (type-sym)
  "Returns T if TYPE-SYM is a registered floating-point Crisp type."
  (let ((ct (gethash type-sym *crisp-types*)))
    (and ct (eq (crisp-type-category ct) :float))))

(defun %dvec-infer-comp-type (elem-node location)
  "Returns the component type symbol for a device vector element node.
   Plain int literals -> 'int, plain float literals -> 'float,
   typed literals -> their explicit type.
   Signals crisp-compiler-error for device-vector or unknown types."
  (let ((ty (semantic-node-type elem-node)))
    (cond
      ((eq ty 'int)   'int)
      ((eq ty 'float) 'float)
      ((and (gethash ty *crisp-types*)
            (not (eq (crisp-type-category (gethash ty *crisp-types*)) :device-vector)))
       ty)
      ((eq (crisp-type-category (gethash ty *crisp-types*)) :device-vector)
       (error 'crisp-compiler-error
              :message "##(...) elements cannot themselves be device vectors"
              :source-location location))
      (t
       (error 'crisp-compiler-error
              :message (format nil "##(...) first element has unrecognised type ~a" ty)
              :source-location location)))))

(defun %dvec-element-compatible-p (elem-type comp-type)
  "Returns T if ELEM-TYPE (of a subsequent element) is compatible with COMP-TYPE
   under the first-term coercion rule:
   - Exact match always passes.
   - Plain 'int is coercible to any integral comp-type.
   - Plain 'float is coercible to any float comp-type."
  (or (eq elem-type comp-type)
      (and (eq elem-type 'int)   (%dvec-integral-type-p comp-type))
      (and (eq elem-type 'float) (%dvec-float-type-p    comp-type))))

(defun analyze-crisp-dvec-literal (expr env context location)
  "Analyzes (crisp-vec-literal e1 e2 ...) -- produced by the ##(...) reader macro.
   Infers the component type from the first element, validates width (2-4) and
   element type compatibility, then returns a semantic-device-vec-literal node."
  (let* ((raw-elements (rest expr))
         (width        (length raw-elements)))
    ;; Width check
    (unless (member width '(2 3 4))
      (error 'crisp-compiler-error
             :message (format nil "##(...) must have 2, 3, or 4 elements; got ~a" width)
             :source-location location))
    ;; Analyze all elements
    (let* ((analyzed  (mapcar (lambda (e) (analyze-expression e env context location))
                              raw-elements))
           (comp-type (%dvec-infer-comp-type (first analyzed) location)))
      ;; Validate remaining elements
      (dolist (elem (rest analyzed))
        (let ((et (semantic-node-type elem)))
          (unless (%dvec-element-compatible-p et comp-type)
            (error 'crisp-compiler-error
                   :message (format nil "##(...) has mixed element types: component type is ~a but got ~a"
                                    comp-type et)
                   :source-location location))))
      ;; Look up the NxT type (e.g. float4, int3) in :crisp-language
      (let* ((vec-name (intern (format nil "~a~a" (symbol-name comp-type) width)
                               (find-package :crisp-language)))
             (vec-ct   (gethash vec-name *crisp-types*)))
        (unless vec-ct
          (error 'crisp-compiler-error
                 :message (format nil "##(...) no registered device vector type ~a" vec-name)
                 :source-location location))
        (log:debug "analyze-crisp-dvec-literal: ~a width=~a comp=~a -> ~a"
                   expr width comp-type vec-name)
        (make-semantic-device-vec-literal
         :vec-type     vec-name
         :element-type comp-type
         :width        width
         :elements     analyzed
         :source-location location)))))




;; 110 — warp helper builtins.  Three zero-arg builtins returning uint:
;;   (warp-id)    → SPIR-V SubgroupId
;;   (warp-lane)  → SPIR-V SubgroupLocalInvocationId
;;   (warp-count) → SPIR-V NumSubgroups
;;
;; They register the same analyzer (%analyze-gpu-builtin) used by other GPU
;; builtins; their return-type metadata lives in %gpu-builtin-info (overridden
;; below).  Codegen lives in the %call-spirv-uint-global-builtin helper plus
;; new cases in generate-node-ir for semantic-gpu-builtin.

(defun %173-warp-size ()
  "Lanes per warp for the current compilation: the active hardware profile's :simd-width,
   else 32.  Single source of truth -- the shuffle width rules and the SPIR-V subgroup-size
   gate must agree with this, or a kernel could be checked against one width and run at
   another."
  (if (eq *target-backend* :ptx)
      ;; NVIDIA's warp is 32 lanes by architecture on every part ever shipped, so the PTX
      ;; `c` encoding is computed against the hardware, not against a profile.  This only
      ;; differs when a profile and the target disagree (--hardware-profile=bmg with
      ;; --ir-target=ptx, which a dual-backend spec produces); 32 is the truth there.
      ;; :simd-width describes the SPIR-V subgroup width the driver would otherwise choose.
      32
      (let ((profile (active-hardware-profile)))
        (or (and profile (getf profile :simd-width)) 32))))

(defun %analyze-warp-size (expr env context location)
  "Analyzer for (warp-size) -- folds to a uint literal.  See %173-WARP-SIZE."
  (declare (ignore env context))
  (when (cdr expr)
    (error 'crisp-compiler-error
           :message (format nil "(warp-size) takes no arguments, got ~a. It is lanes-per-warp, a compile-time constant from the hardware profile's :simd-width — you may be looking for (warp-count), which is warps-per-workgroup"
                            (length (cdr expr)))
           :source-location location))
  (let ((n (%173-warp-size)))
    (log:debug "173: (warp-size) folded to ~a" n)
    (make-semantic-literal :value-type 'uint :value n :source-location location)))

(defun register-warp-builtins ()
  "Registers the warp-id / warp-lane / warp-count GPU builtins in
   *expression-analyzers* for both :crisp-language and :crisp.compiler.
   Endeavour 173: also WARP-SIZE, which is NOT a runtime builtin like its three siblings --
   it folds to an integer LITERAL at analysis time (decision D2).  That is the whole point:
   a literal is legal where a runtime value is not -- as a loop limit, as the default width
   of a shuffle, and as the operand of a 172 `+` form, which requires every operand to be
   provably uniform.  Folding also means the uniformity pre-pass and the AD walk never see a
   WARP-SIZE operator at all, so neither needs a registration for it."
  (let ((cl-pkg (find-package :crisp-language))
        (cc-pkg (find-package :crisp.compiler)))
    (dolist (entry '(("WARP-ID"    :warp-id)
                     ("WARP-LANE"  :warp-lane)
                     ("WARP-COUNT" :warp-count)))
      (let* ((name-str (first entry))
             (kw       (second entry))
             (fn       (let ((kw0 kw) (ns0 name-str))
                         (lambda (expr env context location)
                           (%analyze-gpu-builtin kw0 ns0 expr env context location))))
             (sym-cl (intern name-str cl-pkg))
             (sym-cc (intern name-str cc-pkg)))
        (setf (gethash sym-cl *expression-analyzers*) fn)
        (unless (eq sym-cl sym-cc)
          (setf (gethash sym-cc *expression-analyzers*) fn))))
    ;; WARP-SIZE takes its own analyzer rather than a row in the table above, which builds a
    ;; %analyze-gpu-builtin closure per entry.
    (let ((sym-cl (intern "WARP-SIZE" cl-pkg))
          (sym-cc (intern "WARP-SIZE" cc-pkg)))
      (setf (gethash sym-cl *expression-analyzers*) '%analyze-warp-size)
      (unless (eq sym-cl sym-cc)
        (setf (gethash sym-cc *expression-analyzers*) '%analyze-warp-size)))))


(defun %gpu-builtin-info (builtin-kw)
  "Returns (base-return-type accepts-dim-p) for a GPU builtin keyword.
   BASE-RETURN-TYPE: return type when called with no args (nil = void).
   ACCEPTS-DIM-P: T if the builtin accepts a scalar dimension arg 0/1/2."
  (case builtin-kw
    ((:get-global-id :get-local-id :get-workgroup-id :get-num-groups
      :get-local-work-size :get-global-work-size :get-global-offset
      :get-global-id-abs)
     (list 'ulong3 t))
    (:get-work-dim          (list 'uint  nil))
    ((:get-local-linear-id :get-local-linear-size
      :get-global-linear-id :get-global-linear-size
      :get-total-threads :get-total-groups)
     (list 'ulong nil))
    ;; 157: the split halves are ordinary VOID builtins as far as everything downstream is
    ;; concerned -- minting them as distinct keywords keeps semantic-gpu-builtin untouched.
    ((:sync-workgroup :sync-warp :mem-fence :sync-cluster
      :sync-workgroup-arrive :sync-workgroup-wait
      ;; 175: the workgroup-scoped fence, minted as its own keyword for exactly the reason the
      ;; comment above gives for the split-barrier halves -- it keeps semantic-gpu-builtin
      ;; untouched, which an extra slot would not.
      :mem-fence-workgroup)
     (list nil nil))
    ;; 110 — warp helpers (scalar uint, no dim arg)
    ((:warp-id :warp-lane :warp-count)
     (list 'uint nil))
    (t (error "Unknown GPU builtin: ~a" builtin-kw))))

;;; ----- Analyzer -----

;;;; Endeavour 157 Phase 2 (b) — pairing refusals as CRISP-COMPILER-ERROR.
(defun %analyze-gpu-builtin (builtin-kw name-str expr env context location)
  "Analyzer for all GPU built-in function forms."
  (declare (ignore env context))
  (unless *in-dispatch-context*
    (error "GPU built-in '~a' is only valid inside a kernel (dispatch context)" name-str))
  (when (member builtin-kw '(:sync-workgroup :sync-warp :mem-fence :mem-fence-workgroup :sync-cluster))
    ;; Endeavor 139 (decision B): inside a warp-spec role block, forbid sync-workgroup (deadlock),
    ;; allow warp-scoped sync-warp / mem-fence; outside, the normal thread-divergent check.
    (%warp-spec-check-sync builtin-kw name-str location))
  (let* ((info     (%gpu-builtin-info builtin-kw))
         (base-ty  (first info))
         (acc-dim  (second info))
         (args     (rest expr)))
    (cond
      ((null args)
       (make-semantic-gpu-builtin :builtin-name builtin-kw
                                  :dimension nil
                                  :type base-ty
                                  :source-location location))
      ;; 157: (sync-workgroup :arrive) / (sync-workgroup :wait).  A split barrier separates the
      ;; announcement from the block so work can sit between them; it is an EXECUTION rendezvous
      ;; and moves no data, which is why it extends sync-workgroup rather than await/signal.
      ;; The phase becomes its own builtin keyword so semantic-gpu-builtin needs no new field.
      ((and (eq builtin-kw :sync-workgroup)
            (= (length args) 1)
            (member (first args) (list :arrive :wait)))
       ;; 157 analysis 1: one window at a time, and it must close.  Both failures HANG rather than
       ;; miscompute, so they are refused here rather than left to the user to discover on hardware.
       (cl:when *split-barrier-depth*
         (cl:if (eq (first args) :arrive)
                (cl:progn
                  (cl:when (cl:plusp *split-barrier-depth*)
                    (error 'crisp-compiler-error
                      :message "(sync-workgroup :arrive) cannot nest -- a window is already open in this kernel.  There is one rendezvous per scope, not a stack of them; close the first with (sync-workgroup :wait) before opening another."
                      :source-location location))
                  (cl:incf *split-barrier-depth*))
                (cl:progn
                  (cl:when (cl:zerop *split-barrier-depth*)
                    (error 'crisp-compiler-error
                      :message "(sync-workgroup :wait) has no matching (sync-workgroup :arrive) -- the two halves must be paired.  A :wait with nothing to wait on blocks forever."
                      :source-location location))
                  (cl:decf *split-barrier-depth*))))
       (make-semantic-gpu-builtin
        :builtin-name (if (eq (first args) :arrive) :sync-workgroup-arrive :sync-workgroup-wait)
        :dimension nil
        :type nil
        :source-location location))
      ((and (eq builtin-kw :sync-workgroup) (= (length args) 1))
       (error "sync-workgroup takes no argument, or one of :arrive / :wait (the split barrier's two halves), got: ~S"
              (first args)))
      ;; 175: (mem-fence :scope :grid | :workgroup).  Two args -- the keyword and its value.
      ;;
      ;; :grid IS THE DEFAULT, and the asymmetry is deliberate: a fence that is too strong only
      ;; costs performance, while one that is too weak yields a wrong answer that no test reliably
      ;; catches.  BUG 088 was precisely that -- a bare (mem-fence) meant device scope on SPIR-V and
      ;; workgroup scope on PTX, and grid-reduce-last-man! depended on the stronger reading.  So the
      ;; safe scope is what you get for free and the cheap one has to be asked for.
      ((and (member builtin-kw '(:mem-fence :mem-fence-workgroup))
            (= (length args) 2)
            (eq (first args) :scope))
       (let ((scope (second args)))
         (unless (member scope '(:grid :workgroup))
           (error "mem-fence: :scope must be :grid or :workgroup, got ~S.  :grid (the default) orders memory for the whole device, which is what any cross-workgroup publication needs; :workgroup orders it only within this workgroup and is cheaper.  There is no narrower scope -- a warp-scoped fence would be very nearly a no-op on hardware that runs a warp in lockstep, so Crisp does not offer one."
                  scope))
         (make-semantic-gpu-builtin
          :builtin-name (if (eq scope :workgroup) :mem-fence-workgroup :mem-fence)
          :dimension nil
          :type nil
          :source-location location)))
      ;; A 1-arg mem-fence is a mis-spelled scope, and saying so beats "takes 0 or 1 arguments".
      ((and (member builtin-kw '(:mem-fence :mem-fence-workgroup))
            (= (length args) 1))
       (error "mem-fence takes no arguments, or the pair :scope :grid / :scope :workgroup, got: ~S.  The keyword is not optional -- (mem-fence :workgroup) is not accepted, because a bare keyword would read as a dimension argument everywhere else in this family."
              (first args)))
      ((= (length args) 1)
       (let ((dim-arg (first args)))
         (unless acc-dim
           (error "GPU built-in '~a' does not accept a dimension argument" name-str))
         (unless (integerp dim-arg)
           (error "GPU built-in '~a': dimension must be a compile-time integer constant (0, 1, or 2), got: ~a"
                  name-str dim-arg))
         (unless (member dim-arg '(0 1 2))
           (error "GPU built-in '~a': dimension ~a is out of valid range (must be 0, 1, or 2)"
                  name-str dim-arg))
         (make-semantic-gpu-builtin :builtin-name builtin-kw
                                    :dimension dim-arg
                                    :type 'ulong
                                    :source-location location)))
      (t
       (error "GPU built-in '~a' takes 0 or 1 arguments, got ~a" name-str (length args))))))



;; ==========================================================================
;; IGC SROA-aliasing workaround (endeavor 103 phase B, 2026-05-16):
;;   %volatile-read pseudo-op
;;
;; Symptom: when the shadow-struct write at the end of a backward kernel reads
;; two (or more) sibling float adjoint allocas (e.g. P_X_ADJ and P_Y_ADJ) into
;; a {float, float} aggregate that is then stored to addrspace(1), Intel/IGC
;; coalesces the allocas — both reads return the value of one of them.  E.g.
;; the canonical 056/01 case wrote {4.0, 4.0} instead of the IR-correct
;; {4.0, 3.0}.  The same LLVM IR translated to PTX (NVPTX backend) produces
;; the correct output, so the IR itself is well-formed — see
;; research/igc-sroa-alias-030/ for the minimal reproducer.
;;
;; Workaround: emit each leaf adjoint read in the shadow-write as
;; `load volatile`, which inhibits SROA promotion of the alloca and avoids
;; the miscompilation.  We do this surgically — only the loads that feed the
;; shadow constructor — not all loads in the backward kernel.
;;
;; Implementation:
;;   1. A new Crisp pseudo-op `%volatile-read` whose analyzer is a no-op on
;;      semantics but records the underlying semantic-var-read in a side
;;      table (*volatile-var-reads*).
;;   2. The var-read codegen consults that side table and, if present,
;;      calls LLVMSetVolatile on the emitted load.
;;   3. %build-shadow-ctor-form wraps each leaf adj-sym in (%volatile-read ...).
;;
;; Remove the wrap (and ideally this whole block) once IGC ships the fix.

(defvar *volatile-var-reads*
  (make-hash-table :test 'eq :weakness :key)
  "Set of semantic-var-read nodes whose load should be emitted as volatile.
   Weak-keyed so entries vanish when the kernel's AST is GC'd.")

(defun analyze-%volatile-read-expression (expr env context location)
  "Analyzes (%volatile-read SYM): produces the same semantic node as a plain
   var-read for SYM, but tags the node in *volatile-var-reads* so codegen
   emits the load as volatile.  IGC SROA-aliasing workaround."
  (let ((inner (analyze-expression (second expr) env context
                                   (append location '(1)))))
    (setf (gethash inner *volatile-var-reads*) t)
    inner))



(defun initialize-expression-analyzers ()
  "Registers all expression analyzers; extended for 087-gpu-builtins.
   Endeavor 103 phase B: adds %volatile-read for the IGC workaround.
   Endeavour 238: also the c-t forms (register-238-compile-time-analyzers, src/analysis/compile-time.lisp),
   which resets what c-t-output printed -- this runs once per compile."
  (clrhash *expression-analyzers*)
  (register-ops-analyzers)
  (register-control-analyzers)
  (register-struct-analyzers)
  (register-mma-analyzers)         ; Endeavor 132 — MMA fundamentals (src/mma.lisp)
  (register-238-compile-time-analyzers) ; Endeavour 238 — c-t-assert / c-t-output (src/analysis/compile-time.lisp)
  ;; ##(...) device vector literal
  (setf (gethash 'crisp-vec-literal *expression-analyzers*)
        #'analyze-crisp-dvec-literal)
  (let ((cl-pkg (find-package :crisp-language))
        (cc-pkg (find-package :crisp.compiler)))
    ;; Component accessors x~ / y~ / z~ / w~
    (dolist (name '("X~" "Y~" "Z~" "W~"))
      (let ((sym-cl (intern name cl-pkg))
            (sym-cc (intern name cc-pkg)))
        (setf (gethash sym-cl *expression-analyzers*) #'analyze-dvec-component-ref)
        (unless (eq sym-cl sym-cc)
          (setf (gethash sym-cc *expression-analyzers*) #'analyze-dvec-component-ref))))
    ;; 083 matrix helpers: transpose, col, row, transpose!
    (dolist (entry `(("TRANSPOSE"  . ,#'analyze-transpose-expression)
                     ("COL"        . ,#'analyze-col-expression)
                     ("ROW"        . ,#'analyze-row-expression)
                     ("TRANSPOSE!" . ,#'analyze-transpose-bang-expression)))
      (let ((sym-cl (intern (car entry) cl-pkg))
            (sym-cc (intern (car entry) cc-pkg))
            (fn     (cdr entry)))
        (setf (gethash sym-cl *expression-analyzers*) fn)
        (unless (eq sym-cl sym-cc)
          (setf (gethash sym-cc *expression-analyzers*) fn))))
    ;; 087 GPU built-in functions
    (dolist (entry '(("GET-GLOBAL-ID"          :get-global-id)
                     ("GET-LOCAL-ID"            :get-local-id)
                     ("GET-WORKGROUP-ID"        :get-workgroup-id)
                     ("GET-NUM-GROUPS"          :get-num-groups)
                     ("GET-LOCAL-WORK-SIZE"     :get-local-work-size)
                     ("GET-GLOBAL-WORK-SIZE"    :get-global-work-size)
                     ("GET-GLOBAL-OFFSET"       :get-global-offset)
                     ("GET-GLOBAL-ID-ABS"       :get-global-id-abs)
                     ("GET-WORK-DIM"            :get-work-dim)
                     ("GET-LOCAL-LINEAR-ID"     :get-local-linear-id)
                     ("GET-LOCAL-LINEAR-SIZE"   :get-local-linear-size)
                     ("GET-GLOBAL-LINEAR-ID"    :get-global-linear-id)
                     ("GET-GLOBAL-LINEAR-SIZE"  :get-global-linear-size)
                     ("GET-TOTAL-THREADS"       :get-total-threads)
                     ("GET-TOTAL-GROUPS"        :get-total-groups)
                     ("SYNC-WORKGROUP"          :sync-workgroup)
                     ("SYNC-CLUSTER"            :sync-cluster)
                     ("SYNC-WARP"               :sync-warp)
                     ("MEM-FENCE"               :mem-fence)))
      (let* ((name-str (first entry))
             (kw       (second entry))
             (fn       (let ((kw0 kw) (ns0 name-str))
                         (lambda (expr env context location)
                           (%analyze-gpu-builtin kw0 ns0 expr env context location)))))
        (let ((sym-cl (intern name-str cl-pkg))
              (sym-cc (intern name-str cc-pkg)))
          (setf (gethash sym-cl *expression-analyzers*) fn)
          (unless (eq sym-cl sym-cc)
            (setf (gethash sym-cc *expression-analyzers*) fn)))))
    ;; IGC SROA-aliasing workaround (endeavor 103 phase B): %volatile-read
    (setf (gethash '%volatile-read *expression-analyzers*)
          #'analyze-%volatile-read-expression)))
          
;; ---------------------------------
;; The Brain (Semantic Analyzer)
;; ---------------------------------

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Multi-Pass Orchestration
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; *IMPLICIT-ARG-MAP* lives in src/types/registry.lisp, which crisp.asd loads 11 files EARLIER.
;; The duplicate defvar that stood here was a silent no-op.

(defvar *async-barrier-modes* (make-hash-table)
        "Endeavor 137: map of async-barrier binding SYMBOL -> resolved :mode (:linear/:block).
         make-async-barrier records its let-binding name here (via
         compiler-context-current-binding-name); load-tile/await look the barrier variable
         up to pick the lowering (cp.async/OpGroupAsyncCopy vs TMA/LSC 2D block). Rebound
         per module for clean state.")

(defvar *scratch-cell-counter* 0
        "Monotonic counter for disambiguating scratch cells.
         Used TWICE per module:
         1. During Analysis Scan (Pass 1) to generate Implicit Arguments.
         2. During Codegen (Pass 2) to generate LLVM IR.
         MUST BE RESET TO 0 BETWEEN PASSES.")

(defvar *async-barrier-ring-counts* (make-hash-table)
        "Endeavor 138: map of async-barrier-RING binding SYMBOL -> :ring-count.  Presence in this
         table is also what marks a binding as a BARRIER ring (vs a scratch tile ring), so
         ring-get can dispatch: a barrier slot is address arithmetic (base + i*8), a tile slot is
         an offset view.  Rebound per module.")

(defvar *async-barrier-load-count* (make-hash-table)
        "Endeavor 137 Phase 2d: scan-time map of async-barrier binding SYMBOL -> count of :block
         load-tiles that reference it.  Becomes the mbarrier init arrival count (each TMA load
         issues one mbarrier.arrive.expect_tx).  Rebound per module.")

(defvar *async-barrier-initial-phase* (make-hash-table)
        "Endeavor 139: map of async-barrier-RING binding SYMBOL -> initial await phase (0 :waiting /
         1 :signaled).  Presence marks a WARP-SPEC producer/consumer ring, whose await is
         phase-tracked and does NOT re-init (unlike a plain 138 ring).  Rebound per module.")

(defvar *scratch-tile-dims* (make-hash-table :test 'equal)
        "Endeavor 137: scan-time map of (fn . scratch-tile-binding-SYMBOL) -> plist
         (:element-type E :box-dims (D...) :rank N).  Populated when scanning a
         make-scratch-{vector,matrix,tensor} binding; consulted when a :block load-tile mints
         a CUtensorMap descriptor to record the tile-box shape.  Rebound per module.")

(defvar *tma-descriptor-info* (make-hash-table)
        "Endeavor 137: map of CUtensorMap descriptor implicit-arg unique-NAME -> plist
         (:originator F0 :describes-sym SRC :tile-sym TILE).  Populated at scan when a :block
         load-tile mints a descriptor.  These are ORIGINATOR-frame symbols; resolve-tma-descriptors
         walks the carrier chain to turn them into concrete kernel-frame values in *tma-resolved*.
         PERSISTENT (cleared via clrhash in the compiler reset) — survives to metadata emit.")

(defvar *call-site-args* (make-hash-table)
        "Endeavor 137: scan-time map fn-name -> list of (callee-name . explicit-arg-list) for the
         user-function calls in fn's body.  Used to resolve a descriptor's describes/tile refs
         down the carrier call chain (args are threaded positionally at each hop).  Rebound per
         module (only consulted during resolution, which runs inside compile-module).")

(defvar *tma-resolved* (make-hash-table :test 'equal)
        "Endeavor 137: map (kernel-name . descriptor-uname) -> plist (:describes NAME
         :element-type E :rank N :box-dims (D...)), resolved through the carrier chain by
         resolve-tma-descriptors; read by generate-implicit-signature.  PERSISTENT (cleared via
         clrhash in the compiler reset) — metadata emit runs after compile-module returns.")

(defvar *tma-copy-ws-leader* (make-hash-table :test 'eq)
        "Endeavor 140 (warp-spec leader): semantic-nvvm-tma-tile-copy node -> T when the load-tile
         :block sits inside a with-warp-specialization role block.  Populated by
         %analyze-nvvm-tma-load-tile-at (control.lisp); read by the tile-copy codegen (codegen.lisp)
         to elect laneid==0 of the producer warp rather than global tid==0.  Defined here in core so
         it is a declared special before both control.lisp and codegen.lisp load.")

(defun compile-module (forms module builder di-builder di-compile-unit location-map)
  "Orchestrates the multi-pass compilation of a list of top-level forms.
   When --differentiate is enabled, pre-injects shadow def-struct forms for
   AD support before any of the passes see the forms list.
   Endeavour 230: the whole unit is read by now, so every -D must name a def-parameter."
  (%230-check-defines-used)
  (log:debug "*crisp-types*: ~s~%*expression-analyzers*: ~s"
             (alexandria:hash-table-keys *crisp-types*)
             (alexandria:hash-table-keys *expression-analyzers*))

  (let ((forms (if *differentiate-p*
                   (%inject-shadow-struct-forms forms)
                   forms)))
    ;; Pass 1: Gather all function signatures and build the call graph.
    (let ((*call-graph* (make-hash-table))
          (*originator-functions* (make-hash-table))
          (*implicit-arg-map* (make-hash-table)) ; Rebind for a clean state per module.
          (*async-barrier-modes* (make-hash-table)) ; Endeavor 137: barrier var -> mode.
          (*scratch-tile-dims* (make-hash-table :test 'equal)) ; Endeavor 137: (fn.tile) -> box-dims.
          (*async-barrier-load-count* (make-hash-table)) ; Endeavor 137: barrier -> #block loads.
          (*async-barrier-ring-counts* (make-hash-table)) ; Endeavor 138: barrier-ring -> ring-count.
          (*async-barrier-initial-phase* (make-hash-table)) ; Endeavor 139: ring -> initial await phase.
          (*call-site-args* (make-hash-table))      ; Endeavor 137: fn -> (callee . args) list.
          ;; NB: *tma-descriptor-info* is a PERSISTENT global (cleared via clrhash in the compiler
          ;; reset, like *implicit-scratch-size-expr-map*) — metadata emission reads it AFTER
          ;; compile-module returns, so it must NOT be dynamically rebound here.
          (*scratch-cell-counter* 0)) ; Reset counter for deterministic naming
      (let ((*defer-struct-validation* t)
            (*pending-struct-definitions* nil))
        (analyze-signatures-pass forms)
        ;; Now finalize any structs that were deferred
        (finalize-struct-definitions))

      ;; Pass 1.5: Propagate implicit argument requirements up the call graph.
      (propagate-implicit-arguments)

      ;; Pass 2: Now that all signatures are known, compile the function bodies.
      ;; Reset counter so codegen (Pass 2) generates the same unique IDs as Pass 1
      (setf *scratch-cell-counter* 0)
      (log:info "Reset *scratch-cell-counter* to 0 for Pass 2 Codegen")
      (compile-forms-pass forms module builder di-builder di-compile-unit location-map)
      ;; Endeavor 137 Phase 2c: resolve CUtensorMap descriptors' describes/box-dims through the
      ;; carrier chain.  Runs AFTER Pass 2 so *kernel-declared-signatures* (populated by each
      ;; def-kernel's eval-when during codegen) is available for the kernel's logical params;
      ;; still inside the per-module let, so the Pass-1 scan tables (*call-site-args*,
      ;; *scratch-tile-dims*, *implicit-arg-map*) are alive.
      (resolve-tma-descriptors)
      (check-for-recursion-cycles)
      ;; Endeavor 130 Phase 2: validate each kernel's local (shared) memory against the
      ;; active hardware profile, now that all signatures (incl. implicit scratch) are
      ;; finalized.
      (%hp-check-all-shared-memory))))


;;;; Endeavour 193: which functions may die, and the source site of a form.

(defun %193-compute-may-die-functions ()
  "Endeavour 193, Pass 1.5 (multi-pass only).  Seeds *may-die-functions* from every function body
   Pass 1 captured in *fn-normalized-info* that dies directly, then propagates to callers over
   *call-graph* -- the same walk propagate-implicit-arguments does for scratch.  Crisp has no
   recursion, so this terminates."
  (clrhash *may-die-functions*)
  (let ((worklist '()))
    (maphash (lambda (name info)
               (when (%193-body-dies-directly-p (getf info :body))
                 (log:info "193: ~a dies directly" name)
                 (setf (gethash name *may-die-functions*) t)
                 (push name worklist)))
             *fn-normalized-info*)
    (loop while worklist
          do (let ((callee (pop worklist)))
               (loop for caller being the hash-keys of *call-graph* using (hash-value callees)
                     when (and (member callee callees) (not (gethash caller *may-die-functions*)))
                       do (log:info "193: ~a may die (calls ~a)" caller callee)
                          (setf (gethash caller *may-die-functions*) t)
                          (push caller worklist))))
    (log:info "193: may-die functions: ~s" (alexandria:hash-table-keys *may-die-functions*))))

(defun %193-current-function (context)
  "Endeavour 193.  The name of the function whose body is being analysed, or NIL."
  (or *analyzing-function*
      (and context (compiler-context-current-compiling-function context))))

(defun %193-site-of (expr)
  "Endeavour 193.  (FILE . LINE) for EXPR: its own entry; else that of an EQUAL subform of the
   innermost enclosing read form (EXPR was copied by a body-rewriting macro); else the enclosing
   form's line (EXPR was built by a macro)."
  (or (and (consp expr) (gethash expr *193-form-sites*))
      (and (consp expr) *193-enclosing-form*
           (labels ((walk (f depth)
                      (when (and (consp f) (< depth 400))
                        (if (and (equal f expr) (gethash f *193-form-sites*))
                            (gethash f *193-form-sites*)
                            (loop for tail on f
                                  thereis (and (consp tail) (walk (car tail) (1+ depth))))))))
             (walk *193-enclosing-form* 0)))
      *193-enclosing-site*))

(defun propagate-implicit-arguments ()
  "Phase 4: Traverses the call graph backwards from originators to find all carriers."
  (log:info "OVERLAY: propagate-implicit-arguments called with ~a originators"
            (hash-table-count *originator-functions*))
  (let ((worklist '()))
    ;; 1. Seed the worklist with all originator functions.
    ;; NOTE: Don't set their *implicit-arg-map* here - analyze-scratch-expression already did
    (loop for fn-name being the hash-keys of *originator-functions*
          do (progn
              (log:info "OVERLAY: Originator ~a has implicit-args: ~a"
                        fn-name (gethash fn-name *implicit-arg-map*))
              (push fn-name worklist)))

    ;; 2. Process the worklist until it's empty.
    (loop while worklist
          do (let* ((callee (pop worklist))
                    (callee-implicit (gethash callee *implicit-arg-map*))
                    ;; Find all functions that call the current callee.
                    (callers (loop for caller being the hash-keys of *call-graph*
                                   using (hash-value callees)
                                     when (member callee callees)
                                   collect caller)))
               (log:debug "OVERLAY: Processing callee ~a with implicit ~a, callers: ~a"
                          callee callee-implicit callers)
               (dolist (caller callers)
                 (let* ((existing (gethash caller *implicit-arg-map*))
                        ;; Use UNION to merge requirements. TEST=EQUAL ensures (name . type) pairs are unique keys.
                        (merged (union existing callee-implicit :test #'equal)))
                   (when (> (length merged) (length existing))
                         (log:info "OVERLAY: Propagating implicit args to ~a (Merged ~d -> ~d)"
                                   caller (length existing) (length merged))
                         (setf (gethash caller *implicit-arg-map*) merged)
                         (pushnew caller worklist)))))))
  ;; Endeavour 193: the same call graph decides which functions may die (they get the die flag).
  (%193-compute-may-die-functions))

;; -----------------------------------------------------------------------------------------
;; Endeavor 137 Phase 2c — resolve a CUtensorMap descriptor's describes/tile references down
;; the carrier call chain.  A descriptor originates in F0 at (load-tile SRC TILE :barrier bar)
;; and threads up (by unique name) to every caller, ending at the kernel where the hoist runs.
;; SRC/TILE are the originator's params; at each call hop they map positionally to the caller's
;; argument, until SRC lands on a kernel global tensor param (describes) and TILE lands on a
;; scratch-tile binding (box-dims).  Assumes the tensor/tile are passed as direct arguments.
;; -----------------------------------------------------------------------------------------

(defun %fn-explicit-params (fn-name)
  "The LOGICAL explicit parameter symbols of FN-NAME, &out removed.  For a kernel we use the
   declared signature — its *fn-normalized-info* :params are the EXPLODED physical ABI (a_ptr,
   a_byte_size, ...) after def-kernel expansion, not the logical tensors.  Sub-functions keep
   their logical params in *fn-normalized-info*."
  (let ((raw (if (%fn-is-kernel-p fn-name)
                 (mapcar #'car (gethash fn-name *kernel-declared-signatures*))
                 (getf (gethash fn-name *fn-normalized-info*) :params))))
    (remove-if (lambda (s) (and (symbolp s) (string-equal (symbol-name s) "&OUT"))) raw)))

(defun %fn-is-kernel-p (fn-name)
  "T if FN-NAME is a kernel entry point."
  (getf (gethash fn-name *fn-normalized-info*) :entry-point-p))

(defun %kernel-param-contiguous-term (kernel sym)
  "The :contiguous-term (:row-major / :col-major) of KERNEL's tensor param SYM, from its
   declared type (resolving a type alias).  The CUtensorMap encode is layout-dependent.
   Defaults to :row-major."
  (let* ((decl     (cdr (assoc sym (gethash kernel *kernel-declared-signatures*))))
         (resolved (or (and decl (gethash decl *crisp-type-aliases*)) decl))
         (m        (and (listp resolved) (member :contiguous-term resolved))))
    (if m (second m) :row-major)))

(defun %fn-carries-descriptor-p (fn-name uname)
  "T if FN-NAME carries the descriptor implicit UNAME (in its *implicit-arg-map* entry)."
  (find uname (gethash fn-name *implicit-arg-map*) :key #'car))

(defun %tma-downstream-carrier (fn uname)
  "The callee FN calls that carries descriptor UNAME, plus the explicit args of that call.
   Returns (values callee-name arg-list) or NIL."
  (loop for (callee . args) in (gethash fn *call-site-args*)
        when (%fn-carries-descriptor-p callee uname)
          do (return-from %tma-downstream-carrier (values callee args)))
  nil)

(defun %tma-classify (fn sym kind)
  "Classify SYM in FN's frame for KIND (:describes / :tile).  Returns a concrete
   (:tensor SYM) / (:tile DIMS ELEM RANK), or (:param SYM) to continue up the chain, or NIL."
  (let ((tile-info (gethash (cons fn sym) *scratch-tile-dims*)))
    (cond
      ((and (eq kind :tile) tile-info)
       (list :tile (getf tile-info :box-dims) (getf tile-info :element-type) (getf tile-info :rank)))
      ((member sym (%fn-explicit-params fn))
       (if (and (eq kind :describes) (%fn-is-kernel-p fn))
           (list :tensor sym)      ;; kernel global tensor param -> concrete describes
           (list :param sym)))     ;; otherwise a param: continue up the carrier chain
      (t (list :param sym)))))

(defun %tma-resolve-ref (fn uname kind &optional visited)
  "Resolve descriptor UNAME's KIND reference in FN's frame by substituting through the carrier
   chain.  Returns concrete (:tensor SYM) / (:tile DIMS ELEM RANK), (:param SYM), or NIL."
  (when (member fn visited) (return-from %tma-resolve-ref nil))
  (let* ((info (gethash uname *tma-descriptor-info*))
         (originator (getf info :originator)))
    (if (eq fn originator)
        (%tma-classify fn (if (eq kind :describes)
                              (getf info :describes-sym)
                              (getf info :tile-sym))
                       kind)
        (multiple-value-bind (g args) (%tma-downstream-carrier fn uname)
          (when g
            (let ((rg (%tma-resolve-ref g uname kind (cons fn visited))))
              (cond
                ((null rg) nil)
                ((member (first rg) '(:tensor :tile)) rg)   ;; concrete -> propagate unchanged
                ((eq (first rg) :param)
                 ;; rg = (:param symG); symG is G's explicit param at position POS -> FN's POS-th arg
                 (let* ((pos (position (second rg) (%fn-explicit-params g))))
                   (if (and pos (< pos (length args)))
                       (%tma-classify fn (nth pos args) kind)
                       nil)))
                (t nil))))))))

(defun resolve-tma-descriptors-base ()
  "Endeavor 137/140: resolve describes + box-dims through the carrier chain into *tma-resolved*,
   carrying the :swizzle marking from *tma-descriptor-info*.

   Endeavours 198 / 199: the original resolution; %resolve-tma-load-descriptors narrows its wide :128b boxes and resolve-tma-descriptors adds the TMA STORE descriptors."
  (loop for kernel being the hash-keys of *implicit-arg-map*
        when (%fn-is-kernel-p kernel)
          do (dolist (entry (gethash kernel *implicit-arg-map*))
               (let ((uname (car entry)))
                 (when (gethash uname *tma-descriptor-info*)
                   (let ((d (%tma-resolve-ref kernel uname :describes))
                         (til (%tma-resolve-ref kernel uname :tile)))
                     (cond
                       ((and d (eq (first d) :tensor) til (eq (first til) :tile))
                        (let* ((via-ring (getf (gethash uname *tma-descriptor-info*) :tile-via-ring))
                               (swizzle  (getf (gethash uname *tma-descriptor-info*) :swizzle))
                               (dims     (second til))
                               (box      (if via-ring (rest dims) dims)))
                          (setf (gethash (cons kernel uname) *tma-resolved*)
                                (list :describes (second d)
                                      :element-type (third til)
                                      :rank (length box)
                                      :box-dims box
                                      :layout (%kernel-param-contiguous-term kernel (second d))
                                      :swizzle swizzle))))
                       (t
                        (log:warn "Endeavor 137: unresolved CUtensorMap descriptor ~a in kernel ~a (describes=~a tile=~a)"
                                  uname kernel d til)))))))))

(defun %resolve-tma-load-descriptors ()
  "Resolve every CUtensorMap descriptor to (:describes :element-type :rank :box-dims :layout :swizzle).
   Endeavour 198: a :128b box wider than 128 bytes is narrowed to 128 bytes (the hardware limit);
   the load issues one copy per box (%198-tma-split)."
  (prog1 (resolve-tma-descriptors-base)
    (maphash (lambda (key info)
               (let* ((box (getf info :box-dims))
                      (split (and (eq (getf info :swizzle) :128b) box
                                  (%198-tma-split box (%198-elem-bytes (getf info :element-type))))))
                 (when split
                   (let ((narrow (append (butlast box) (list (getf split :inner)))))
                     (log:info "198 TMA descriptor ~a: box ~a -> ~a (~a boxes)" key box narrow (getf split :count))
                     (setf (getf (gethash key *tma-resolved*) :box-dims) narrow)))))
             *tma-resolved*)))

(defun resolve-tma-descriptors ()
  "Endeavor 137/140: resolve describes + box-dims through the carrier chain into *tma-resolved*,
   carrying the :swizzle marking from *tma-descriptor-info*.  Endeavour 198: a :128b box wider than
   128 bytes is narrowed to 64-column boxes.

   Endeavour 199: a STORE descriptor (:store-box in its info) has no tile to resolve -- its box is the
   store box and its element type the conversion's.  Store entries are held back from the load
   resolution (which would warn 'unresolved') and resolved here: describes through the carrier chain,
   then the fixed box.  The TMA store writes row-major boxes, so a :col-major destination is refused."
  (let ((stores (loop for k being the hash-keys of *tma-descriptor-info* using (hash-value v)
                      when (getf v :store-box) collect (cons k v))))
    (dolist (s stores) (remhash (car s) *tma-descriptor-info*))
    (unwind-protect (%resolve-tma-load-descriptors)
      (dolist (s stores) (setf (gethash (car s) *tma-descriptor-info*) (cdr s))))
    (loop for kernel being the hash-keys of *implicit-arg-map*
          when (%fn-is-kernel-p kernel)
            do (dolist (entry (gethash kernel *implicit-arg-map*))
                 (let* ((uname (car entry))
                        (info  (cdr (assoc uname stores))))
                   (when info
                     (let ((d (%tma-resolve-ref kernel uname :describes)))
                       (if (and d (eq (first d) :tensor))
                           (let ((layout (%kernel-param-contiguous-term kernel (second d))))
                             (unless (eq layout :row-major)
                               (error 'crisp-compiler-error
                                      :message (format nil "store-tile-at :via :tma: ~a is ~(~a~); the TMA store writes row-major boxes, so the destination must be :row-major." (second d) layout)
                                      :source-location nil))
                             (setf (gethash (cons kernel uname) *tma-resolved*)
                                   (list :describes (second d)
                                         :element-type (getf info :store-element)
                                         :rank 2
                                         :box-dims (getf info :store-box)
                                         :layout layout
                                         :swizzle :128b))
                             (log:info "199 store descriptor ~a in ~a: ~a box ~a"
                                       uname kernel (getf info :store-element) (getf info :store-box)))
                           (log:warn "Endeavour 199: unresolved TMA store descriptor ~a in kernel ~a (describes=~a)"
                                     uname kernel d)))))))))

;; --- Generic Dependency Scanner ---


(defun multi-pass-mode-p ()
  "Returns T if in multi-pass compilation mode, NIL if in single-pass mode.

   Multi-pass mode builds a call graph, propagates implicit arguments, and
   allows forward references. Single-pass requires dependency-ordered code."
  (not (null *call-graph*)))

(defun single-pass-mode-p ()
  "Returns T if in single-pass compilation mode, NIL if in multi-pass mode.

   Single-pass mode compiles each form immediately as read, requiring functions
   to be defined before use (no forward references). Used for fast JIT compilation."
  (null *call-graph*))

(defvar *scanning-function-name* nil
        "The name of the function currently being scanned in Pass 1.")

;; *SCRATCH-CELL-COUNTER* is already defvar'd earlier in THIS file, with a fuller docstring that
;; records the reset-between-passes contract.  The duplicate that stood here was a silent no-op.

(defvar *scan-callees* nil)
(defvar *scan-is-originator* nil)

(defgeneric scan-form (form)
  (:documentation "Scans a form to find dependencies and side-channel originators."))

(defmethod scan-form ((form t))
  ;; Base case: Atoms (symbols, numbers, etc) don't have dependencies we care about here
  nil)

(defmethod scan-form ((form cons))
  (let ((op (car form)))
    (if (symbolp op)
        (scan-operator op (cdr form))
        ;; Lambda expression or other cons-car? Walk elements.
        (dolist (f form) (scan-form f)))))

(defgeneric scan-operator (op args)
  (:documentation "Handles specific operators for dependency scanning."))

;; Default Handler (Function Calls & Macros)
(defmethod scan-operator (op args)
  (cond
   ((and (symbolp op)
         (not (gethash op *expression-analyzers*))
         (macro-function op))
    ;; Expand macro and scan the result
    (handler-case
        (let ((expanded (macroexpand-1 (cons op args))))
          (scan-form expanded))
      (error ()
        ;; If macroexpansion fails, fall back to scanning arguments.
        ;; This allows the analyzer in Pass 2 to generate the proper compiler error.
        (dolist (arg args) (scan-form arg)))))
   ((member op *side-channel-originators*)
    (setf *scan-is-originator* t))
   (t
    ;; Endeavor 137 Phase 2b: a :block load-tile[-at] mints a CUtensorMap descriptor implicit
    ;; arg for its source tensor.  Matched by symbol-name so it is package-agnostic.
    (when (and (symbolp op)
               (member (symbol-name op) '("LOAD-TILE" "LOAD-TILE-AT") :test #'string-equal))
      (%scan-register-tma-descriptor args))
    ;; Endeavour 199: a (store-tile-at ... :via :tma) on PTX registers its CUtensorMap store
    ;; descriptor and the kernel's staging buffer.  Matched by symbol-name, like LOAD-TILE.
    (when (and (symbolp op) (string= (symbol-name op) "STORE-TILE-AT")
               (eq *target-backend* :ptx)
               (consp args) (>= (length args) 3)
               (%199-via-tma-p (cdddr args)))
      (%199-scan-register-tma-store args))
    (when (and (symbolp op) (not (macro-function op)) (not (special-operator-p op)))
          (pushnew op *scan-callees*)
          ;; Endeavor 137: record this call site's explicit args so a descriptor's describes/tile
          ;; refs can be resolved positionally down the carrier chain.
          (let ((fn (compiler-context-scanning-function-name *compiler-context*)))
            (when fn (pushnew (cons op args) (gethash fn *call-site-args*) :test #'equal))))
    (dolist (arg args) (scan-form arg)))))

;; Special Form Handlers
(defmethod scan-operator ((op (eql 'declare)) args) nil)
(defmethod scan-operator ((op (eql 'quote)) args) nil)
(defmethod scan-operator ((op (eql 'function)) args) nil)

(defmethod scan-operator ((op (eql 'let)) args)
  (let ((bindings (first args))
        (body (rest args)))
    (let ((old-binding (compiler-context-current-binding-name *compiler-context*)))
      (dolist (b bindings)
        ;; Bindings can be (var val) or var
        (when (consp b)
              ;; Set the current binding name for deep scanning
              (let ((var-name (first b)))
                (log:debug "Pass 1: Scanning let binding for ~a" var-name)
                (setf (compiler-context-current-binding-name *compiler-context*) var-name)
                (scan-form (second b))
                ;; Restore after scanning the value form
                (setf (compiler-context-current-binding-name *compiler-context*) old-binding))))
      (dolist (f body) (scan-form f)))))


(defmethod scan-operator ((op (eql 'let*)) args)
  (scan-operator 'let args))

(defmethod scan-operator ((op (eql 'cl:let)) args)
  (scan-operator 'let args))

(defmethod scan-operator ((op (eql 'cl:let*)) args)
  (scan-operator 'let args))

(defmethod scan-operator ((op (eql 'if)) args)
  (dolist (arg args) (scan-form arg)))

(defmethod scan-operator ((op (eql 'go)) args) (scan-operator 'progn args))
(defmethod scan-operator ((op (eql 'return-from)) args) (scan-operator 'progn args))
(defmethod scan-operator ((op (eql 'semantic-return)) args) (scan-operator 'progn args))
(defmethod scan-operator ((op (eql 'explicit-return)) args) (scan-operator 'progn args))
(defmethod scan-operator ((op (eql 'semantic-explicit-return)) args) (scan-operator 'progn args))
(defmethod scan-operator ((op (eql 'progn)) args)
  (dolist (arg args) (scan-form arg)))

;; This specialized scan-operator method handles make-scratch-cell specifically
(defmethod scan-operator ((op (eql 'make-scratch-cell)) args)
  "Scans make-scratch-cell and extracts the type for *implicit-arg-map*."
  (setf *scan-is-originator* t)

  ;; Extract the type argument: (make-scratch-cell TYPE)
  ;; Per design: scratch cells default to :address-space :local in absence of
  ;; an explicit user-supplied address-space.
  (when args
        (let* ((arg1 (first args))
               (address-space (if (and (>= (length args) 3) (eq (second args) :address-space))
                                  (third args)
                                  :local))
               (raw-spec (cond
                           ((and (consp arg1) (eq (first arg1) 'cell))
                            ;; User wrote (cell elem ...).  Inject :local if
                            ;; no address-space is present.
                            (if (or (member :address-space arg1)
                                    (some (lambda (x)
                                            (and (symbolp x)
                                                 (member (symbol-name x)
                                                         '("GLOBAL" "LOCAL" "PRIVATE" "CONSTANT" "GENERIC")
                                                         :test #'string-equal)))
                                          (rest arg1)))
                                arg1
                                (append arg1 '(:address-space :local))))
                           (t (list 'cell arg1 :address-space address-space))))
               (canonical-spec (expand-storage-handle-type-specifier raw-spec)))
          ;; Store in *implicit-arg-map* for this function
          ;; Unique Naming: varName_from_FnName_N
          (let* ((binding-name (or (compiler-context-current-binding-name *compiler-context*) '__storage))
                 (fn-name (compiler-context-scanning-function-name *compiler-context*))
                 (counter (incf *scratch-cell-counter*))
                 (unique-name-str (format nil "~a_FROM_~a_~d" binding-name fn-name counter))
                 (unique-name (intern unique-name-str (symbol-package binding-name))))

            (log:info "Pass 1: make-scratch-cell ~a -> implicit: ~a" binding-name unique-name)

            (let* ((existing (gethash fn-name *implicit-arg-map*))
                   (match (find canonical-spec existing :key #'cdr :test #'equal)))
              (declare (ignore match))
              (cond
               (t
                 (let ((new-entry (cons unique-name canonical-spec)))
                   (push new-entry (gethash fn-name *implicit-arg-map*)))))))))

  ;; Continue scanning arguments
  (dolist (arg args) (scan-form arg)))

(defun %resolve-async-barrier-mode-scan (args)
  "Scan-pass resolution of a (make-async-barrier &key mode) form's :mode WITHOUT the Pass-2
   gating/validation.  Explicit :mode wins; otherwise arch-automatic — :block on a TMA-capable
   NVIDIA arch (sm_90+), else :linear.  Used to decide at scan time whether a :block load-tile
   needs a CUtensorMap descriptor implicit arg (Endeavor 137 Phase 2b)."
  (let ((explicit (getf args :mode)))
    (cond (explicit explicit)
          ((and (eq *target-backend* :ptx)
                (%arch-supports-block-p (resolved-target-arch)))
           :block)
          (t :linear))))

(defmethod scan-operator ((op (eql 'make-async-barrier)) args)
  "Endeavor 136: the :linear async barrier is a PHANTOM (commit_group / OpGroupAsyncCopy need no
   object) — no shared memory.  Endeavor 137 Phase 2b: record this barrier binding's resolved
   :mode into *async-barrier-modes* during the SCAN pass, so a later :block load-tile can mint a
   CUtensorMap descriptor implicit arg in the same pass.  (Pass 2's
   analyze-make-async-barrier-expression re-records + validates + gates.)"
  (let ((bname (compiler-context-current-binding-name *compiler-context*)))
    (when bname
      (setf (gethash bname *async-barrier-modes*)
            (%resolve-async-barrier-mode-scan args))))
  nil)

(defmethod scan-operator ((op (eql 'make-async-barrier-ring)) args)
  "Endeavor 138: record a barrier RING's resolved :mode AND :ring-count during the scan pass, so
   a later :block load-tile through (ring-get r i) can resolve the mode (and mint its CUtensorMap
   descriptor) in the same pass — exactly as make-async-barrier does for a single barrier."
  (let ((bname (compiler-context-current-binding-name *compiler-context*)))
    (when bname
      (setf (gethash bname *async-barrier-modes*)
            (%resolve-async-barrier-mode-scan args))
      (let ((n (getf args :ring-count)))
        (when (and (integerp n) (plusp n))
          (setf (gethash bname *async-barrier-ring-counts*) n)))))
  nil)

;;;; ----------------------------------------------------------------------
;;;; Endeavour 199 -- pass 1 of (store-tile-at ... :via :tma): the store descriptor and staging buffer
;;;; See tests/spec/199-tma-store/tma-store.md.
;;;; ----------------------------------------------------------------------

(defun %199-scan-register-tma-store (args)
  "Endeavour 199, pass 1.  (store-tile-at SRC DEST ORIGIN :via :tma) with SRC a (to-half X) /
   (to-bfloat16 X): register DEST's CUtensorMap descriptor (marked :store-box, so resolution gives it
   the store box instead of looking for a tile) and the function's staging buffer, an implicit LOCAL
   scratch vector of half.  Both once per function.  The staging size is a placeholder here: analysis
   knows the kernel's local-size and sets it (16 KB per warpgroup).  Anything malformed is left for
   analysis to refuse with a message."
  (multiple-value-bind (src convert) (%196-peel-store-conversion (first args))
    (declare (ignore src))
    (let ((dest (second args))
          (elem (%199-convert-element convert))
          (fn   (compiler-context-scanning-function-name *compiler-context*)))
      (when (and fn elem dest (symbolp dest))
        (setf *scan-is-originator* t)
        (let ((desc     (%199-descriptor-name dest fn))
              (stage    (%199-stage-name fn))
              (existing (gethash fn *implicit-arg-map*)))
          (unless (find desc existing :key #'car)
            (push (cons desc (list (intern "TENSOR-MAP" (find-package :crisp.compiler)) dest))
                  (gethash fn *implicit-arg-map*))
            (setf (gethash desc *tma-descriptor-info*)
                  (list :originator fn :describes-sym dest :tile-sym nil
                        :store-box *199-store-box* :store-element elem :swizzle :128b))
            (log:info "Pass 1: store-tile-at :via :tma into ~a -> CUtensorMap store descriptor ~a (~a, box ~a)"
                      dest desc elem *199-store-box*))
          (unless (find stage existing :key #'car)
            (let ((spec (%scratch-tensor-canonical-spec 'make-scratch-vector
                                                         (list (%199-type-symbol "HALF") 8192))))
              (push (cons stage spec) (gethash fn *implicit-arg-map*))
              (setf (gethash stage *implicit-scratch-size-expr-map*) 8704)
              (log:info "Pass 1: store-tile-at :via :tma in ~a -> staging buffer ~a (~a)" fn stage spec))))))))

(defun %scan-register-tma-descriptor (args)
  "Endeavor 137/140: register a CUtensorMap descriptor for a :block load-tile's SRC; capture the
   optional :swizzle key (:128b for wgmma) so the hoist emits CU_TENSOR_MAP_SWIZZLE_128B."
  (let* ((src     (first args))
         (tile    (second args))
         (barrier (getf (cdddr args) :barrier))
         (swizzle (getf (cdddr args) :swizzle))
         (bar-ring  (%barrier-ring-form-p barrier))
         (bar-key   (or bar-ring (and (symbolp barrier) barrier)))
         (tile-ring (and (consp tile) (symbolp (first tile))
                         (string-equal (symbol-name (first tile)) "RING-GET")
                         (symbolp (second tile))
                         (second tile)))
         (tile-key  (or tile-ring (and (symbolp tile) tile))))
    (when (and (symbolp src) bar-key
               (eq (async-barrier-mode-of barrier) :block)
               (eq *target-backend* :ptx))
      (setf *scan-is-originator* t)
      (unless bar-ring
        (incf (gethash bar-key *async-barrier-load-count* 0)))
      (let* ((fn-name  (compiler-context-scanning-function-name *compiler-context*))
             (existing (gethash fn-name *implicit-arg-map*))
             (already  (find-if (lambda (e)
                                  (let ((spec (cdr e)))
                                    (and (consp spec)
                                         (symbolp (first spec))
                                         (string-equal (symbol-name (first spec)) "TENSOR-MAP")
                                         (eq (second spec) src))))
                                existing)))
        (unless already
          (let* ((uname (intern (format nil "~a_TENSORMAP_FROM_~a" src fn-name)
                                (symbol-package src)))
                 (spec  (list (intern "TENSOR-MAP" (find-package :crisp.compiler)) src)))
            (log:info "Pass 1: :block load-tile of ~a (tile ~a, swizzle ~a) -> CUtensorMap descriptor ~a"
                      src tile swizzle uname)
            (push (cons uname spec) (gethash fn-name *implicit-arg-map*))
            (setf (gethash uname *tma-descriptor-info*)
                  (list :originator fn-name :describes-sym src
                        :tile-sym (or tile-key tile)
                        :tile-via-ring (and tile-ring t)
                        :swizzle swizzle))))))))



(defmethod scan-operator ((op (eql 'make-scratch-vector)) args)
  "Scans make-scratch-vector and registers the implicit tensor (N=1) arg."
  (%register-scratch-tensor-implicit op args)
  (dolist (arg args) (scan-form arg)))

(defmethod scan-operator ((op (eql 'make-scratch-matrix)) args)
  "Scans make-scratch-matrix and registers the implicit tensor (N=2) arg."
  (%register-scratch-tensor-implicit op args)
  (dolist (arg args) (scan-form arg)))

(defmethod scan-operator ((op (eql 'make-scratch-tensor)) args)
  "Scans make-scratch-tensor and registers the implicit tensor (N from args) arg."
  (%register-scratch-tensor-implicit op args)
  (dolist (arg args) (scan-form arg)))

(defun shallow-analyze-body (forms)
  "Performs a shallow, recursive walk of a function's body.
  Returns two values:
  1. A boolean indicating if a side-channel originator was found.
  2. A list of all unique symbols found in the 'car' of lists (potential function calls)."
  (let ((*scan-callees* nil)
        (*scan-is-originator* nil))
    (dolist (form forms)
      (scan-form form))
    (values *scan-is-originator* *scan-callees*)))

(defun %process-declaim (form)
  "Endeavor 126: handle (declaim (precision KEY)) — the first (and currently only)
   supported declaim: a file-level precision selection. Sets *math-precision* to
   :fast/:ieee for the rest of the compilation, UNLESS --force-math-precision is
   active (force locks precision; declaim is then ignored). Runs in both the analysis
   and codegen passes — each processes the declaim before the functions, so
   *math-precision* is correct when FP ops are emitted. Unknown declaim clauses are
   ignored (forward-compatible); an unknown precision key is an error."
  (dolist (clause (cdr form))
    (when (and (consp clause) (symbolp (car clause))
               (string-equal (symbol-name (car clause)) "PRECISION"))
      (let* ((key (second clause))
             (kname (and (symbolp key) (symbol-name key)))
             (mode (cond ((and kname (string-equal kname "FAST")) :fast)
                         ((and kname (string-equal kname "IEEE")) :ieee)
                         (t (error "declaim (precision ~a): unknown precision key (expected fast or ieee)" key)))))
        (if *force-math-precision*
            (log:info "declaim (precision ~a) ignored — --force-math-precision locks precision" key)
            (progn
              (setf *math-precision* mode)
              (log:info "declaim (precision ~a) -> *math-precision* = ~a" key mode)))))))

(defun visit-toplevel-form-base (form location visitor-fn)
  "Recursively visits a top-level form, handling macros and progn.
   Visitor-fn is called as (visitor-fn form location) for def-function forms.
   Other forms are evaluated if they are not special forms handled by the walker.

   Endeavour 208: visit-toplevel-form (below) wraps this; a def-function form passes through
   %208-rewrite-block-kernel first."
  (cond
   ;; Endeavor 126: (declaim (precision KEY)) — file-level precision. Intercept
   ;; before the CL macro/eval path (CL's declaim -> proclaim rejects `precision`
   ;; and treats the key as an unbound variable).
   ((and (consp form) (symbolp (car form))
         (string-equal (symbol-name (car form)) "DECLAIM"))
     (%process-declaim form))

   ;; Case 1: def-function -> Visit it
   ((and (consp form) (eq (car form) 'def-function))
     (funcall visitor-fn form location))

   ;; Case 2: progn -> Recurse
   ((and (consp form) (eq (car form) 'progn))
     (loop for sub-form in (cdr form)
           for i from 0
           do (visit-toplevel-form sub-form (append location (list i)) visitor-fn)))

   ;; Case 3: Macro -> Expand and Recurse
   ((and (consp form) (symbolp (car form)) (macro-function (car form)))
     (visit-toplevel-form (macroexpand-1 form) location visitor-fn))

   ;; Case 4: Other -> Eval (for side effects like defmacro, register-template)
   (t
     (eval form))))

;;;; ----------------------------------------------------------------------
;;;; Endeavour 220 -- instantiate the storage-handle types a kernel declares (BUG 182)
;;;; See tests/spec/220-in-out-xxxx/in-out-xxxx.md.
;;;; ----------------------------------------------------------------------

(defun %220-templated-alias-application-p (spec)
  "Endeavour 220.  T if SPEC is an application of a TEMPLATED def-type alias -- one registered with
   template parameters, e.g. (in-vec float :compact).  A list headed by a plain alias, such as the
   function type (bar => bar), is not."
  (and (%220-template-alias-application-p spec)
       (car (gethash (first spec) *crisp-template-aliases*))
       t))

(defun %220-storage-handle-spec-p (spec)
  "Endeavour 220.  T if SPEC is a storage-handle type written out -- a list headed by CELL, VECTOR,
   MATRIX or TENSOR -- or an application of a TEMPLATED def-type alias, e.g. (in-vec float :compact)
   (%220-templated-alias-application-p).  Plain aliases are left to the analyzer."
  (and (consp spec)
       (symbolp (first spec))
       (first spec)
       (or (member (symbol-name (first spec)) '("CELL" "VECTOR" "MATRIX" "TENSOR") :test #'string-equal)
           (%220-templated-alias-application-p spec))
       t))

(defun %220-check-template-alias-arity (spec form)
  "Endeavour 220.  Refuse SPEC, an application of a templated def-type alias inside FORM (a def-kernel or
   def-function), when it gives fewer arguments than the alias has template parameters -- e.g.
   (in-vec float) for (in-vec ELEMENT-TYPE ALIGN).  Without this the expansion died inside PAIRLIS with
   'The lists of keys and data are of unequal length'.  The message shows the full shape, and the legal
   aligns when a parameter is named ALIGN (the built-ins).  Parameter lists carrying lambda keywords
   (&optional ..) are left alone."
  (let* ((params  (car (gethash (first spec) *crisp-template-aliases*)))
         (given   (length (rest spec)))
         (align-p (find "ALIGN" params :key (lambda (p) (and (symbolp p) (symbol-name p))) :test #'equal)))
    (when (and params
               (notany (lambda (p) (and (symbolp p) (cl:char= #\& (cl:char (symbol-name p) 0)))) params)
               (< given (length params)))
      (error 'crisp-compiler-error
             :message (let ((*package* (find-package :crisp-language)))
                        (format nil "In ~(~a~): the type ~(~s~) is missing template arguments: ~(~a~) takes ~d, (~(~a~)~{ ~(~a~)~}), but ~d ~:*~[were~;was~:;were~] given~@[.  The align is one of :compact, :strided or :compact-offset~]"
                                (second form) spec (first spec) (length params) (first spec) params given
                                align-p))))))

(defun %220-instantiate-declared-handle-types (form)
  "Endeavour 220.  Before the def-kernel / def-function FORM is visited, run valid-type-p on every
   storage-handle type its declarations name (%220-storage-handle-spec-p), so the handle's record -- with
   its accessor functions, e.g. length__tensor_float_1_global_compact_last -- is instantiated now, at
   top-level time, exactly as a def-type form instantiates it.  Without this, a type that reached a kernel
   only inline or through a template application left those accessors declared but never defined.
   An application of a templated alias with too few arguments is refused first
   (%220-check-template-alias-arity).  Otherwise best effort: a type that fails here is left for the
   analyzer, which reports it properly."
  (let ((seen nil))
    (labels ((walk (x)
               (when (consp x)
                 (if (%220-storage-handle-spec-p x)
                     (unless (member x seen :test #'equal)
                       (push x seen)
                       (when (%220-template-alias-application-p x)
                         (%220-check-template-alias-arity x form))
                       (handler-case
                           (let ((valid (valid-type-p x)))
                             (log:debug "220: pre-instantiated ~s for ~a -> ~a" x (second form) valid))
                         (error (e)
                           (log:debug "220: pre-instantiation of ~s for ~a declined: ~a" x (second form) e))))
                     (mapc #'walk x)))))
      (dolist (sub (cdddr form))
        (when (and (consp sub) (symbolp (first sub)) (string-equal (symbol-name (first sub)) "DECLARE"))
          (mapc #'walk (rest sub)))))))

(defun visit-toplevel-form (form location visitor-fn)
  "Endeavour 208 wrapper: a def-function form passes through %208-rewrite-block-kernel (scale-layout
   declarations; block scratch tiles) before both passes see it; then the original walker.

   Endeavour 220: the storage-handle types declared by a def-kernel form (before it expands and explodes
   its handles into scalars) or a def-function form are instantiated first
   (%220-instantiate-declared-handle-types), as a def-type form would instantiate them."
  (let ((form (if (and (consp form) (eq (car form) 'def-function)) (%208-rewrite-block-kernel form) form)))
    (when (and (consp form) (symbolp (car form))
               (member (symbol-name (car form)) '("DEF-FUNCTION" "DEF-KERNEL") :test #'string=))
      (%220-instantiate-declared-handle-types form))
    (visit-toplevel-form-base form location visitor-fn)))


(defun %compile-standard-function (form location module builder di-builder di-compile-unit location-map)
  "Helper: Compiles a standard (non-generic) function definition."
  (let* ((name (second form))
         (context *compiler-context*))
    (setf (compiler-context-current-compiling-function context) name)
    ;; PATCHED: Removed push/pop of single-pass-call-stack
    (unwind-protect
        (let* ((form-with-location (append form (list :source-location `',location)))
               (expanded-form (macroexpand-1 form-with-location))
               (semantic-node (eval expanded-form)))
          ;; Handle implicit templates which return nil
          (when semantic-node
                (log:info "Generating IR for function ~a in module ~a" name module)
                (generate-llvm-ir semantic-node module builder di-builder di-compile-unit location-map)))
      ;; Cleanup: clear current function (replaces pop of stack)
      (setf (compiler-context-current-compiling-function context) nil))))



;;; Fix: compile-def-function -- Option A: wrap backward companion compilation
;;; in handler-case. If the generated _GRAD def-function fails to compile
;;; (e.g. type mismatch for double/derived-type gradients), catch the error,
;;; unregister the function from *differentiable-functions*, log info, and
;;; continue. The kernel backward walk (GBW) will error if this function is
;;; actually called in a differentiable context.
;;; src/analysis/core.lisp
;;;; Endeavour 176 -- scratch in generic (&optional / &key) functions: scratch DEFAULTS, scratch in the
;;;; BODY, and generating the lazily instantiated variants.  %generate-lazy-variant-ir lives here rather
;;;; than in environment.lisp because it LET-binds *scratch-cell-counter*, whose defvar is in this file:
;;;; compiled before that defvar, the binding would be lexical and the counter replay would silently do
;;;; nothing.

(defun %scratch-allocation-form-p (form)
  "T when FORM is a (make-scratch-vector|matrix|tensor|cell ...) allocation, by symbol name."
  (and (consp form) (symbolp (car form))
       (member (symbol-name (car form))
               '("MAKE-SCRATCH-VECTOR" "MAKE-SCRATCH-MATRIX" "MAKE-SCRATCH-TENSOR" "MAKE-SCRATCH-CELL")
               :test #'string-equal)))

(defun %default-scratch-implicit-name (fn-name param-name)
  "The implicit-parameter name a scratch DEFAULT of PARAM-NAME in generic function FN-NAME is
   registered under: <PARAM>-DEFAULT_FROM_<FN>_1.  Built by the same rule the scratch scanners use
   (<binding>_FROM_<fn>_<n>, interned in the binding's package), with the binding <PARAM>-DEFAULT
   and a private counter of 1 -- so Pass 1 (which registers it) and instantiation (which binds the
   parameter to it) compute the same symbol without consulting any table."
  (let ((binding (intern (format nil "~a-DEFAULT" (symbol-name param-name))
                         (or (symbol-package param-name) (find-package :crisp-language)))))
    (intern (format nil "~a_FROM_~a_~d" binding fn-name 1) (symbol-package binding))))

(defun %scan-generic-default-scratch (fn-name)
  "Pass 1, endeavour 176.  When FN-NAME is a generic (&optional / &key) function, register every
   make-scratch-* DEFAULT of its parameters as an implicit argument of FN-NAME.  Returns T when any
   was registered (the caller then marks FN-NAME an originator).

   The scan runs with *scratch-cell-counter* rebound to 0: the scanners name scratch by counter, and
   Pass 2 replays the module-wide counter to find ordinary scratch again.  A default's scratch is
   never replayed (instantiation binds the parameter to the implicit argument directly), so it must
   not advance the module-wide count."
  (let ((generic-def (gethash fn-name *generic-functions*))
        (found nil))
    (when generic-def
      (loop for (param-name . default-form) in (generic-function-def-defaults generic-def)
            when (%scratch-allocation-form-p default-form)
              do (let ((*scratch-cell-counter* 0)
                       (prev (compiler-context-current-binding-name *compiler-context*)))
                   (setf (compiler-context-current-binding-name *compiler-context*)
                         (intern (format nil "~a-DEFAULT" (symbol-name param-name))
                                 (or (symbol-package param-name) (find-package :crisp-language))))
                   (unwind-protect (scan-form default-form)
                     (setf (compiler-context-current-binding-name *compiler-context*) prev))
                   (log:info "176: Pass 1 registered scratch default ~a of ~a as ~a"
                             param-name fn-name (%default-scratch-implicit-name fn-name param-name))
                   (setf found t))))
    found))

(defun %176-generic-skip-scratch (name body)
  "Endeavour 176.  At the point where Pass 2 (or single-pass compilation) SKIPS generic function NAME,
   keep the scratch counter in step.  Multi-pass: advance it by the COUNT Pass 1 recorded, since Pass 1
   advanced it that far while scanning the body.  Single-pass: there was no Pass 1, so scan the body
   (scan-for-carriers) and the scratch defaults now, and record the counter as the START."
  (if (single-pass-mode-p)
      (progn
        (setf (gethash name *176-generic-scratch-range*) (cons *scratch-cell-counter* 0))
        (scan-for-carriers name body)
        (let ((*compiler-context* (make-compiler-context)))
          (setf (compiler-context-scanning-function-name *compiler-context*) name)
          (%scan-generic-default-scratch name))
        (log:info "176: single-pass pre-scan of generic ~a; implicit ~s"
                  name (mapcar #'car (gethash name *implicit-arg-map*))))
      (let ((range (gethash name *176-generic-scratch-range*)))
        (when (and range (plusp (cdr range)))
          (log:debug "176: skipping generic ~a -- advancing scratch counter by ~d" name (cdr range))
          (incf *scratch-cell-counter* (cdr range))))))

(defun %generate-lazy-variant-ir (ast-node variant-name &optional base-name)
  "BUG 090.  Emit the IR for a lazily instantiated variant whose AST instantiate-generic-function
   just analyzed.  Instantiation happens mid-analysis of the CALLER, so the builder's insertion
   point is saved and restored around generation.  Does nothing without a module (Pass 1 /
   signature-only analysis): the variant is then generated when Pass 2 instantiates it.

   176: with BASE-NAME (the generic function's own name), the current function is bound to it and the
   scratch counter replayed from the start Pass 1 recorded for it, so scratch in the variant's body
   rebuilds the names Pass 1 registered (<binding>_FROM_<base>_<n>) -- for every variant alike."
  (let ((session *compiler-session*))
    (if (not (and ast-node session (compiler-session-module session)))
        (log:debug "BUG 090: no module -- not generating lazy variant ~s now" variant-name)
        (let* ((builder (compiler-session-builder session))
               (saved (llvm-get-insert-block builder))
               (range (and base-name (gethash base-name *176-generic-scratch-range*)))
               (context *compiler-context*)
               (prev-fn (and context (compiler-context-current-compiling-function context)))
               (*scratch-cell-counter* (if range (car range) *scratch-cell-counter*)))
          (log:info "BUG 090: generating IR for lazy variant ~s (base ~s, scratch from ~s)"
                    variant-name base-name (and range (car range)))
          (unwind-protect
               (progn
                 (when (and context base-name)
                   (setf (compiler-context-current-compiling-function context) base-name))
                 (generate-llvm-ir ast-node (compiler-session-module session) builder
                                   (compiler-session-di-builder session)
                                   (compiler-session-di-compile-unit session)
                                   (compiler-session-location-map session)))
            (when (and context base-name)
              (setf (compiler-context-current-compiling-function context) prev-fn))
            (unless (cffi:null-pointer-p saved)
              (llvm-position-builder-at-end builder saved)))))))

(defun compile-def-function (form location module builder di-builder di-compile-unit location-map)
  "Compiles a single def-function form. Handles optional parameters by generating
overloaded variants. When *differentiate-p* is T, also generates and compiles
the _GRAD backward companion after the forward function."
  ;; In single-pass mode, the signature won't be registered yet.
  (unless (gethash (second form) *function-table*)
    (register-function-signature form location))

  (let* ((name (second form))
            (params (third form))
            (body-and-loc (cdddr form))
            ;; Extract declarations manually to check for optional args and system flag.
            (declare-forms (loop for f in body-and-loc
                                    while (and (listp f) (eq (car f) 'declare))
                                    collect f))
            (declarations (loop for f in declare-forms append (rest f)))
            (is-system (member '(crisp-system-generated) declarations :test #'equal)))

    (multiple-value-bind (explicit-env return-types optional-idx defaults key-idx)
        (parse-function-declarations params declarations)
      (declare (ignore explicit-env return-types defaults))

      (cond
       ;; --- OPTIONAL/KEY PARAMETERS: Lazy Instantiation (Generic Template) ---
       ((or optional-idx key-idx)
         (log:info "Skipping eager compilation for GENERIC function template: ~a. Variants will be compiled on demand." name)
         ;; 176: keep the scratch counter in step (and, single-pass, scan the generic's scratch now).
         (%176-generic-skip-scratch name body-and-loc))

       ;; --- STANDARD Compilation (No Optionals) ---
       (t
         (%compile-standard-function form location module builder di-builder di-compile-unit location-map)
         ;; Feature 052: After compiling the forward function, generate and compile
         ;; the _GRAD backward companion when differentiating.
         (when (and *differentiate-p*
                    (not (%fn-name-is-grad-p name))
                    (not is-system))
           (let* ((body-forms (nthcdr (length declare-forms) body-and-loc))
                     (bkwd-form (%generate-backward-function-ast name params declarations body-forms)))
             (when bkwd-form
               (log:info "AUTODIFF: Compiling backward companion for ~a" name)
               (handler-case
                 (compile-def-function bkwd-form location module builder
                                       di-builder di-compile-unit location-map)
                 (error (e)
                   (log:info "AUTODIFF: ~a _GRAD compilation failed: ~a. Unregistering; will error if called from a differentiable kernel." name e)
                   (remhash name *differentiable-functions*)))))))))))

(defun walk-code-forms (forms visitor-fn)
  "Walks top-level forms, handling macros and progn, and calling visitor-fn on def-function."
  (loop for form in forms
        for i from 0
        do (visit-toplevel-form form (list i) visitor-fn)))





(defun analyze-signatures-pass (forms)
  "Pass 1: Pre-register differentiable functions, then iterate through forms
to find and register all function signatures and build the call graph.
Pre-registration ensures *differentiable-functions* is populated before
def-kernel macros expand and call generate-backward-walk (feature 052).
Also scans *template-registry* for HOF templates after walk-code-forms.

Endeavor 120: also captures each function's macro-expanded params/body and
runs infer-param-uniformity once the call graph is complete."
  ;; Endeavor 120: reset per-module uniformity/inert state.
  (clrhash *176-generic-scratch-range*)   ; 176: per-module, like the tables below
  (clrhash *inert-functions*)
  (clrhash *fn-normalized-info*)
  (clrhash *inferred-param-uniformity*)
  ;; Step 1: Pre-populate from top-level def-function forms.
  (%pre-register-differentiable-fns forms)
  ;; Step 2: Walk all forms (registers templates, signatures, etc.)
  (walk-code-forms forms
                   (lambda (form location)
                     (let* ((name (second form))
                               (body (cdddr form))
                               (body-forms (loop for f in body
                                                 unless (and (listp f) (eq (car f) 'declare))
                                                 collect f))
                               (decls (loop for f in body
                                            when (and (listp f) (eq (car f) 'declare))
                                            append (rest f)))
                               (entry-point-p (loop for d in decls
                                                    thereis (and (listp d) (symbolp (first d))
                                                                 (string-equal (symbol-name (first d)) "ENTRY-POINT")))))
                       ;; Endeavor 120: capture normalized info for inference.
                       (setf (gethash name *fn-normalized-info*)
                             (list :params (third form) :body body-forms :entry-point-p entry-point-p))
                       (register-function-signature form location)
                       (let ((*compiler-context* (make-compiler-context)))
                         (setf (compiler-context-scanning-function-name *compiler-context*) name)
                         (multiple-value-bind (is-originator callees scratch-before)
                             ;; 176: also capture the scratch counter BEFORE the body scan.
                             (let ((before *scratch-cell-counter*))
                               (multiple-value-call (lambda (&optional o c &rest ignore)
                                                      (declare (ignore ignore))
                                                      (values o c before))
                                 (shallow-analyze-body body)))
                           (when is-originator
                             (setf (gethash name *originator-functions*) t))
                           ;; 176: a generic function's make-scratch-* DEFAULTS are scratch too.
                           (when (%scan-generic-default-scratch name)
                             (setf (gethash name *originator-functions*) t))
                           (setf (gethash name *call-graph*) callees)
                           ;; 176: a generic body's scratch range, for its skip point and variants.
                           (when (gethash name *generic-functions*)
                             (setf (gethash name *176-generic-scratch-range*)
                                   (cons scratch-before (- *scratch-cell-counter* scratch-before)))))))))
  ;; Step 3: After walk-code-forms, scan template registry for HOF templates.
  (%pre-register-hof-templates)
  ;; Endeavor 120: interprocedural uniformity inference (call graph is ready).
  (infer-param-uniformity))



(defun %uni-param-names (params)
  "Extract ordered parameter names from a def-function parameter list,
   handling both plain symbols and (name type ...) interleaved specs."
  (loop for p in params
        collect (if (consp p) (first p) p)))

(defun %uni-combine (states)
  "Taint-max over a list of uniformity STATES. :divergent dominates, then
   :unknown, otherwise :uniform. (Empty list -> :uniform.)"
  (cond ((null states) :uniform)
        ((member :divergent states) :divergent)
        ((member :unknown states) :unknown)
        (t :uniform)))

(defun %uni-builtin-state (op)
  "Return :uniform or :divergent if OP is a recognized GPU builtin operator,
   else NIL. Matched by symbol-name so it is package-agnostic."
  (let ((n (symbol-name op)))
    (cond ((member n '("GET-LOCAL-ID" "GET-GLOBAL-ID") :test #'string=) :divergent)
          ((member n '("GET-WORKGROUP-ID" "GET-WORKGROUP-SIZE" "GET-WARP-SIZE"
                       "GET-GLOBAL-SIZE" "GET-NUM-GROUPS" "GET-LOCAL-WORK-SIZE"
                       "GET-GLOBAL-WORK-SIZE" "GET-GLOBAL-OFFSET")
                   :test #'string=) :uniform)
          (t nil))))

(defun %uni-contribute (callee param-name state)
  "Meet STATE into *uni-meet-table*[CALLEE][PARAM-NAME]."
  (let ((tbl (or (gethash callee *uni-meet-table*)
                 (setf (gethash callee *uni-meet-table*) (make-hash-table :test 'eq)))))
    (multiple-value-bind (existing present) (gethash param-name tbl)
      (setf (gethash param-name tbl)
            (if present (%uni-combine (list existing state)) state)))))

(defun %uni-analyze-let (form env)
  "Uniformity walk of a (let (bindings...) body...) form. Crisp let is
   let*-like, so bindings extend ENV sequentially. Multi-value bindings bind
   each var to :unknown (conservative). Returns the state of the last body
   form."
  (let ((bindings (second form))
        (body (cddr form))
        (new-env env))
    (dolist (b bindings)
      (cond
       ((and (consp b) (= (length b) 2) (symbolp (first b)))
        (let ((st (%uni-analyze (second b) new-env)))
          (setf new-env (acons (first b) st new-env))))
       ((consp b)
        ;; multi-value bind: walk the init (last element) for nested calls;
        ;; the bound vars are conservatively :unknown.
        (%uni-analyze (car (last b)) new-env)
        (dolist (vv (butlast b))
          (when (symbolp vv) (setf new-env (acons vv :unknown new-env)))))
       (t nil)))
    (let ((last-state :uniform))
      (dolist (f body last-state)
        (setf last-state (%uni-analyze f new-env))))))

(defun %uni-analyze (form env)
  "Lightweight uniformity walk of a raw body FORM under ENV (an alist
   name -> state). Returns FORM's uniformity state; as a side effect,
   contributes call-site argument states to *uni-meet-table* for every call
   to a known user function (see infer-param-uniformity)."
  (cond
   ((null form) :uniform)
   ((integerp form) :uniform)
   ((floatp form) :uniform)
   ((keywordp form) :uniform)
   ((symbolp form)
    (let ((cell (assoc form env)))
      (if cell (cdr cell) :unknown)))
   ((consp form)
    (let* ((op (car form))
           ;; Compute builtin state up front. NOTE: crisp.compiler's `cond`
           ;; macro drops the value of a clause that has only a test and no
           ;; body, so we must NOT rely on the bare `((%uni-builtin-state op))`
           ;; idiom — give the builtin clause an explicit body (`(bs bs)`).
           (bs (and (symbolp op) (%uni-builtin-state op))))
      (cond
       ((not (symbolp op))
        ;; e.g. ((lambda ...) ...) — just recurse for nested calls.
        (dolist (a (cdr form)) (when (consp a) (%uni-analyze a env)))
        :unknown)
       ;; let / let* : sequential scoping
       ((string-equal (symbol-name op) "LET")
        (%uni-analyze-let form env))
       ;; arithmetic / comparison contagion
       ((or (member (symbol-name op)
                    '("+" "-" "*" "/" "SIN" "COS"
                      ;; Endeavor 128: transcendentals combine uniformity like arithmetic
                      "EXP" "LOG" "LOG2" "TAN" "ASIN" "ACOS" "ATAN" "POW" "ATAN2"
                      "<" ">" "<=" ">=" "=" "/=" "MOD" "REM")
                    :test #'string=)
            ;; Endeavour 170: the hardware math ops do too.  Matched by NAME against the op list
            ;; (not by symbol), so a kernel's reader may have interned them in any package.
            (member (symbol-name op) *hw-op-symbols* :key #'symbol-name :test #'string=))
        (%uni-combine (mapcar (lambda (a) (%uni-analyze a env)) (cdr form))))
       ;; Endeavor 124: memory read (~ src [idx]) is uniform when every thread
       ;; reads the SAME location — a uniform handle at a uniform index. A
       ;; whole-cell read (~ x) has no index sub-form (implicit element 0, which
       ;; is uniform), so its state is just SRC's. This lets a scalar kernel-input
       ;; cell, dereferenced at a call site (e.g. (clampish (~ x))), contribute
       ;; :uniform to the callee's parameter. Taint-max is sound: a divergent
       ;; index makes the read divergent, which (like :unknown) blocks the
       ;; upgrade-only :uniform inference.
       ((string= (symbol-name op) "~")
        (%uni-combine (mapcar (lambda (a) (%uni-analyze a env)) (cdr form))))
       ;; Endeavor 124: a marshalled aggregate handle (marshall-cell /
       ;; marshall-tensor / marshall-vector / marshall-matrix, incl. the internal
       ;; %marshall-tensor) is uniform when its RUNTIME components are — the
       ;; leading TYPE argument is a compile-time constant and is skipped. Kernel
       ;; entry explodes a cell/tensor param into (ptr byte-size offset ...) and
       ;; reassembles it via a (let ((x (marshall-cell TYPE size ptr off))) ...);
       ;; without this the reassembled local reads :unknown and blocks uniformity
       ;; from flowing through (~ x) at a call site into the callee's parameter.
       ((search "MARSHALL-" (symbol-name op))
        (%uni-combine (mapcar (lambda (a) (%uni-analyze a env)) (cddr form))))
       ;; forced-uniform constructs
       ((member (symbol-name op) '("TO-WARP-UNIFORM" "TO-WORKGROUP-UNIFORM") :test #'string=)
        (dolist (a (cdr form)) (%uni-analyze a env))
        :uniform)
       ;; type conversions are uniformity-transparent (Endeavor 120 gap #6).
       ;; (to-*-uniform handled above, so a TO-/AS- prefix here is a cast.)
       ((and (> (length (symbol-name op)) 3)
             (or (string= (subseq (symbol-name op) 0 3) "TO-")
                 (string= (subseq (symbol-name op) 0 3) "AS-")))
        (%uni-combine (mapcar (lambda (a) (%uni-analyze a env)) (cdr form))))
       ;; GPU builtins (uniform / divergent roots). Explicit body required —
       ;; see the cond-quirk note above.
       (bs bs)
       ;; call to a known user function: contribute argument uniformities
       ((gethash op *fn-normalized-info*)
        (let* ((callee-params (%uni-param-names (getf (gethash op *fn-normalized-info*) :params)))
               (args (cdr form))
               (arg-states (mapcar (lambda (a) (%uni-analyze a env)) args)))
          ;; Only contribute when arity matches positionally — exploded
          ;; storage-handle calls or arity mismatches are left uninferred
          ;; (safe: callee param stays :unknown).
          (when (= (length args) (length callee-params))
            (loop for pname in callee-params
                  for st in arg-states
                  do (%uni-contribute op pname st)))
          :unknown))
       ;; anything else: recurse to discover nested calls; value :unknown
       (t
        (dolist (a (cdr form)) (when (consp a) (%uni-analyze a env)))
        :unknown))))
   (t :unknown)))

(defun %uni-topo-order (nodes)
  "Topological order of NODES (function-name symbols) by *call-graph* edges
   caller->callee, callers first. Recursion is banned so this is a DAG; any
   leftover (cyclic) nodes are appended at the end."
  (let ((indeg (make-hash-table :test 'eq))
        (succ (make-hash-table :test 'eq))
        (nodeset (make-hash-table :test 'eq)))
    (dolist (n nodes)
      (setf (gethash n nodeset) t)
      (setf (gethash n indeg) 0))
    (dolist (caller nodes)
      (let ((callees (remove-duplicates
                      (loop for c in (gethash caller *call-graph*)
                            when (and (gethash c nodeset) (not (eq c caller)))
                            collect c))))
        (setf (gethash caller succ) callees)
        (dolist (c callees) (incf (gethash c indeg)))))
    (let ((queue (loop for n in nodes when (zerop (gethash n indeg)) collect n))
          (order '()))
      (loop while queue do
        (let ((n (pop queue)))
          (push n order)
          (dolist (c (gethash n succ))
            (when (zerop (decf (gethash c indeg)))
              (push c queue)))))
      (dolist (n nodes)
        (unless (member n order) (push n order)))
      (nreverse order))))

(defun infer-param-uniformity ()
  "Endeavor 120 (Option 1): conservative interprocedural uniformity inference.
   Seeds kernel (entry-point) parameters as :uniform, then propagates argument
   uniformity down the call graph (callers processed before callees). A
   function parameter is inferred :uniform only when EVERY observed call site
   passes a provably-uniform argument. Results are stored in
   *inferred-param-uniformity* and applied (upgrade-only) to the
   body-compilation environment by inject-implicit-arguments.

   Generic/template functions are skipped: their call sites can be created
   lazily during Pass 2, so the pre-pass cannot see all of them, and an
   incorrectly-inferred :uniform would be unsafe."
  (let ((nodes (loop for k being the hash-keys of *fn-normalized-info* collect k)))
    (let ((*uni-meet-table* (make-hash-table :test 'eq))
          (order (%uni-topo-order nodes)))
      (dolist (name order)
        (let* ((info (gethash name *fn-normalized-info*))
               (params (%uni-param-names (getf info :params)))
               (entry-point-p (getf info :entry-point-p))
               (body (getf info :body))
               (lazy-p (or (and (boundp '*generic-functions*) (gethash name *generic-functions*))
                           (and (boundp '*template-registry*) (gethash name *template-registry*))))
               (param-states
                (cond
                 (entry-point-p
                  (loop for p in params collect (cons p :uniform)))
                 (lazy-p
                  (loop for p in params collect (cons p :unknown)))
                 (t
                  (let ((tbl (gethash name *uni-meet-table*)))
                    (loop for p in params
                          collect (cons p (if tbl
                                              (multiple-value-bind (s present) (gethash p tbl)
                                                (if present s :unknown))
                                              :unknown))))))))
          (setf (gethash name *inferred-param-uniformity*) param-states)
          ;; Walk the body to contribute argument uniformities to callees,
          ;; using this function's own resolved parameter environment.
          (let ((env param-states))
            (dolist (f body)
              (%uni-analyze f env)))))
      (log:debug "Endeavor 120 inferred param uniformity: ~s"
                 (loop for k being the hash-keys of *inferred-param-uniformity*
                       using (hash-value vv) collect (cons k vv))))))

(defun compile-forms-pass (forms module builder di-builder di-compile-unit location-map)
  "Pass 2: Iterates through forms to perform full analysis and codegen."
  (let ((*compiler-session* (make-compiler-session :module module
                                                   :builder builder
                                                   :di-builder di-builder
                                                   :di-compile-unit di-compile-unit
                                                   :location-map location-map))
        (*compiler-context* (make-compiler-context))) ; <--- Context

    ;; Pre-Pass: Ensure all templates instantiated during Pass 1 (signatures only) 
    ;; are now fully compiled to IR/Structs in this module.
    (maphash (lambda (key status)
               (when (eq status :analyzed)
                     (let ((name (car key))
                           (types (cdr key)))
                       (log:info "Pass 2: Rehydrating/Compiling template instance: ~a ~a" name types)
                       (funcall *template-instantiator-fn* name types
                         (lambda (form location)
                           (compile-toplevel-form form location module builder di-builder di-compile-unit location-map))))))
             *instantiated-templates*)

    (walk-code-forms forms
                     (lambda (form location)
                       (compile-toplevel-form form location module builder di-builder di-compile-unit location-map)))))

  
  
(defvar *234-form-template* (make-hash-table :test 'eq :weakness :key)
  "Endeavour 234.  An instantiated top-level form (the fresh cons instantiate-template made) -> the
   TEMPLATE-DATA it came from, so Pass 2 can replay that template's scratch counter range.  Weak, and
   never cleared (see the clrhash-of-a-weak-table note in MEMORY: SBCL 2.5.11 corrupts it).")

(defun compile-toplevel-form (form location module builder di-builder di-compile-unit location-map)
  "Analyzes and compiles a single top-level form (used in Pass 2 and single-pass mode).
When *differentiate-p* is T, also calls %pre-register-hof-templates after each form
so that with-template-type HOF definitions are available before kernel backward walks
in single-pass mode.
Endeavour 234: a form instantiated from a template whose body Pass 1 scanned is compiled with
*scratch-cell-counter* rebound to that template's recorded start, so its scratch rebuilds the implicit
names Pass 1 registered -- for every instantiation alike, and without moving the caller's counter."
  (let* ((tmpl (and (consp form) (gethash form *234-form-template*)))
         (range (and tmpl (gethash tmpl *234-template-scratch-range*))))
    (flet ((%234-compile ()
        (log:debug "Compiling top-level form at ~a: ~s" location form)

        (let ((*compiler-session* (make-compiler-session :module module
                                                         :builder builder
                                                         :di-builder di-builder
                                                         :di-compile-unit di-compile-unit
                                                         :location-map location-map))
              (*compiler-context* (make-compiler-context)))
          (prog1
            (visit-toplevel-form form location
                                 (lambda (form location)
                                   (compile-def-function form location module builder di-builder di-compile-unit location-map)))
            ;; After processing any form, re-scan the template registry for HOF templates.
            ;; This ensures that HOFs registered by with-template-type are available to
            ;; kernel backward walks in single-pass mode before the next form is processed.
            (when *differentiate-p*
              (%pre-register-hof-templates))))))
      (if range
          (let ((*scratch-cell-counter* (car range)))
            (log:debug "234: Pass 2 compiles ~a with the scratch counter at ~d" (second form) (car range))
            (%234-compile))
          (%234-compile)))))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Recursion Cycle Detection
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(defun check-for-recursion-cycles ()
  "Iterates through the call graph to find any recursive cycles."
  (log:debug "Checking for recursion cycles in call graph: ~s" *call-graph*)
  (let ((visited (make-hash-table)))
    (loop for caller being the hash-keys of *call-graph*
          do (unless (gethash caller visited)
               (detect-cycle-from-node caller visited (make-hash-table))))))

(defun detect-cycle-from-node (node visited visiting)
  "Performs a DFS from the given node to detect a cycle."
  (setf (gethash node visiting) t)

  (let ((callees (gethash node *call-graph*)))
    (dolist (callee callees)
      (cond
       ;; If the callee is in the current 'visiting' path, we found a cycle.
       ((gethash callee visiting)
         (let ((sig (first (gethash callee *function-table*))))
           (error 'crisp-recursion-error
             :form callee
             :source-location (when sig (function-signature-source-location sig)))))

       ;; If the callee has not been visited at all yet, recurse.
       ((not (gethash callee visited))
         (detect-cycle-from-node callee visited visiting)))))

  ;; We're done with this node's path. Remove it from 'visiting'
  ;; and add it to 'visited' so we don't check it again.
  (remhash node visiting)
  (setf (gethash node visited) t))

(defun find-variable-in-env (name env)
  "Finds a variable definition in the environment."
  (find name env :key #'parameter-def-name))


(defun validate-return-types (name body env context declared-return-types location)
  "Analyzes the function body and validates return types.
   Fixes: A 1-element list whose sole element is a symbol (e.g. (TOKEN-T)) is always
   treated as a return-types list, never as a parameterized type. This prevents
   double-wrapping when the type name is a type alias."
  (declare (ignore name))
  ;; Handle the case where a function promises a return value but has no body.
  (when (and (not (equal declared-return-types '(nil))) (null body))
        (error 'crisp-type-error :expected declared-return-types :inferred '(nil) :source-location location))

  (let* ((body-nodes (analyze-body-expressions body env context location))
         (return-node (first (last body-nodes)))
         (inferred-types (if return-node
                             (let ((node-type (semantic-node-type return-node)))
                               ;; If the node-type is a list, we need to distinguish between
                               ;; a multi-value return type like '(int int) and a single
                               ;; parameterized type like '(cell int).
                               ;; A 1-element list of a symbol (e.g. (TOKEN-T)) is always a
                               ;; return-types list - no parameterized type has 0 args.
                               (if (and (listp node-type)
                                        (or (not (valid-type-p node-type))
                                            (and (= (length node-type) 1)
                                                 (symbolp (first node-type)))))
                                   node-type ; It's a list of return values, use as-is.
                                   (list node-type))) ; It's a single value, wrap it in a list.
                             '(nil))))

    (log:debug "Analyzed body nodes: ~s~% Return node: ~s~% Inferred types: ~s~% Declared return types: ~s" body-nodes return-node inferred-types declared-return-types)

    (log:debug "Type Check. Inferred: ~s (is list: ~s)~% Declared: ~s (is list: ~s)"
               inferred-types (listp inferred-types)
               declared-return-types (listp declared-return-types))

    ;; Check Types. This allows for a function returning multiple values
    ;; to be used in a context that expects fewer values (the extras are dropped).
    (let* ((num-declared (length declared-return-types))
           (num-inferred (length inferred-types))
           ;; Take the first N inferred types, where N is the number of declared types.
           (inferred-subset (if (>= num-inferred num-declared)
                                (subseq inferred-types 0 num-declared)
                                inferred-types)))
      (unless (and (>= num-inferred num-declared)
                   ;; Fix for Regression in 30-derived-numeric-types:
                   ;; Instead of strict equivalence, we check if the inferred type is assignable
                   ;; to the declared type (e.g. EQ-WEAK is assignable to FLOAT).
                   (every #'types-assignable-p inferred-subset declared-return-types))
        (error 'crisp-type-error
          :expected declared-return-types
          :inferred inferred-types
          :source-location (if return-node
                               (semantic-node-source-location return-node)
                               location))))
    (values body-nodes inferred-types)))

(defun internal-compile-function (name explicit-env return-type params body declarations location context)
  "Core compilation logic for a function, accepting a pre-parsed environment.
   Endeavour 194: the body is analysed in a FRESH divergence context -- a template instantiated while
   its caller is mid-analysis must not inherit the caller's branch -- and leaves a %194-fn-summary that
   its call sites are checked against (D3/D4).  The inner BLOCK keeps the template early-return on
   that path, so the summary is recorded whichever way the body ends."
  (let ((%194-summary (make-%194-fn-summary)))
    (multiple-value-prog1
        (let ((*in-divergent-conditional* nil)
              (*in-lane-divergent* nil)
              (*divergent-scope-depth* 0)
              (*194-divergence-reason* nil)
              (*194-loop* nil)
              (*194-loop-level* :uniform)
              (*loop-exit-context* nil)
              (*194-lane-index-names* nil)
              (*194-fn-summary* %194-summary))
          (block internal-compile-function
            (log:info "COMPILE: ~s (single-pass: ~a)" name (single-pass-mode-p))
            (log:info "COMPILE: ~s (env keys for ~s: ~s)" name name (mapcar #'car (gethash name *implicit-arg-map*)))

            ;; 0-a. Reserved Name Validation (Accessors ~x~ are not overloadable unless system generated)
            (let ((name-str (symbol-name name)))
              (when (and (> (cl:length name-str) 2)
                         (cl:char= (cl:char name-str 0) #\~)
                         (cl:char= (cl:char name-str (1- (length name-str))) #\~))
                    (unless (find 'crisp-system-generated declarations :key (lambda (x) (if (listp x) (car x) x)))
                      (error 'crisp-compiler-error
                        :source-location location
                        :message (format nil "Function name '~a' is reserved (accessors ending in ~~ are not overloadable)." name)))))

            ;; 0-b. Implicit Template Detection
            (when (detect-and-register-implicit-template name explicit-env return-type params body declarations)
                  (return-from internal-compile-function nil))

            ;; 1. Single-Pass Carrier Look-ahead
            (scan-for-carriers name body)

            ;; 2. Implicit Argument Handling
            (let ((env (inject-implicit-arguments name explicit-env)))
              ;; Save old declarations to restore after (for nested definitions support)
              (let ((old-declarations (compiler-context-declarations context)))
                (setf (compiler-context-declarations context) declarations)
                (let ((compilation-result
                       (unwind-protect
                           ;; 3. Analyze Body and Validate Return Types
                         (multiple-value-bind (body-nodes inferred-return-types)
                             (validate-return-types name body env context return-type location)

                           ;; Update the function registry if we inferred a return type and none was declared.
                           (when (and (or (null return-type) (equal return-type '(nil)))
                                      (not (equal inferred-return-types '(nil))))
                                 (log:info "Updating signature for ~a with inferred return types: ~a" name inferred-return-types)
                                 (let* ((param-types (mapcar #'parameter-def-type explicit-env))
                                        (sig (find-if (lambda (s) (equal (mapcar #'parameter-def-type (function-signature-parameters s)) param-types))
                                                 (gethash name *function-table*))))
                                   (when sig
                                         (setf (function-signature-return-types sig) inferred-return-types))))

                           ;; Update implicit parameters in recursive registry
                           (let* ((num-explicit (length explicit-env))
                                  (num-total (length env)))
                             (when (> num-total num-explicit)
                                   (let* ((implicit-count (- num-total num-explicit))
                                          (implicit-params (subseq env 0 implicit-count))
                                          ;; Find the signature again (or reuse if I refactor, but robust to find it)
                                          (param-types (mapcar #'parameter-def-type explicit-env))
                                          (sig (find-if (lambda (s) (equal (mapcar #'parameter-def-type (function-signature-parameters s)) param-types))
                                                   (gethash name *function-table*))))
                                     (when sig
                                           (log:info "Persisting implicit parameters for ~a: ~s" name implicit-params)
                                           (setf (function-signature-implicit-parameters sig) implicit-params)))))

                           ;; 4. Build and return the "blueprint"
                           (let ((return-node (first (last body-nodes))))
                             (make-semantic-function
                              :name name
                              :param-list (loop for param in env
                                                collect (make-semantic-param :name (parameter-def-name param)
                                                                             :type (parameter-def-type param)
                                                                             :source-location location))
                              :return-type (cond
                                            ((or (null return-type) (equal return-type '(nil)))
                                              inferred-return-types)
                                            (t
                                              return-type))
                              :body (cond
                                     ((null return-node)
                                       (list (make-semantic-return :return-type '(nil) :value-node nil)))
                                     ((typep return-node 'semantic-explicit-return)
                                       body-nodes)
                                     (t
                                       (append (butlast body-nodes)
                                         (list (make-semantic-return
                                                :return-type (let ((nt (semantic-node-type return-node)))
                                                               (if (and (listp nt) (not (valid-type-p nt)))
                                                                   nt
                                                                   (list nt)))
                                                ;; TRUNCATION LOGIC FOR IMPLICIT RETURN
                                                :value-node (let* ((nt (semantic-node-type return-node))
                                                                   (val-types (if (and (listp nt) (not (valid-type-p nt))) nt (list nt)))
                                                                   (target-types (cond ((or (null return-type) (equal return-type '(nil))) inferred-return-types)
                                                                                       (t return-type)))
                                                                   (target-list (if (and (listp target-types) (not (valid-type-p target-types))) target-types (list target-types))))

                                                              (cond
                                                               ;; Case: 1 value needed, >1 provided. Extract index 0.
                                                               ((and (= (length target-list) 1) (> (length val-types) 1))
                                                                 (log:info "Implicit Return Truncation: ~a -> ~a" val-types target-list)
                                                                 (make-semantic-extract-value
                                                                  :type (first target-list)
                                                                  :aggregate-node return-node
                                                                  :index 0
                                                                  :source-location (if return-node (semantic-node-source-location return-node) location)))

                                                               ;; TODO: Handle N -> M (where M > 1 and N > M) case if needed.
                                                               ;; For now return original node.
                                                               (t return-node)))

                                                :source-location (if return-node (semantic-node-source-location return-node) location))))))
                              :is-entry-point (loop for decl in declarations
                                                      thereis (and (listp decl) (eq (first decl) 'entry-point)))
                              :source-location location)))
                         ;; Cleanup
                         (setf (compiler-context-declarations context) old-declarations))))
                  (log:info "INTERNAL-COMPILE-FUNCTION RESULT ~s" (type-of compilation-result))
                  compilation-result)))))
      (log:debug "194 summary ~a: barrier ~a, collective ~a, returns ~s" name
                 (%194-fn-summary-barrier %194-summary) (%194-fn-summary-collective %194-summary)
                 (%194-fn-summary-returns %194-summary))
      (%194-record-summary name %194-summary))))





;;; ============================================================
;;; Struct Immutability at Kernel Boundary
;;; src/analysis/core.lisp, src/analysis/structs.lisp
;;; ============================================================
;;; def-struct parameters at the kernel boundary are semantically
;;; immutable (SPIR-V constant memory). Two dynamic variables and
;;; checks in the analysis phase enforce this.
;;;
;;; *boundary-struct-params* -- list of uppercase param-name strings
;;;   for def-struct-typed parameters of the current entry-point kernel.
;;;   Nil when compiling regular functions.
;;;
;;; *struct-mutating-functions* -- hash table mapping uppercase
;;;   function names -> T for functions that (directly or indirectly)
;;;   mutate a struct-typed :in parameter.
;;;
;;; Enforcement paths:
;;;   1. Direct: (set! (x~ p) val) in kernel where p is boundary -> error
;;;   2. Indirect: (f p) in kernel where f is struct-mutating -> error
;;;   3. Propagation: f mutates :in param -> register f as struct-mutating
;;; ============================================================

(defvar *divergent-scope-depth* 0
  "Tracks the depth of nested divergent control flow constructs (if, when, etc.
   with divergent conditions) during semantic analysis.")

(defvar *boundary-struct-params* nil
  "Dynamic variable: list of uppercase param name strings that are def-struct
   params at the current kernel boundary. Non-nil only when compiling an
   entry-point kernel body. Nil in regular functions.")

(defvar *struct-mutating-functions* (make-hash-table :test #'equal)
  "Maps uppercase function name (string) -> T for functions that directly or
   indirectly mutate a struct-typed :in parameter.")

;; Helper: check if a type symbol names a registered def-struct (not def-record, package-safe)
(defun %boundary-struct-type-p (type)
  "Returns T if TYPE is a symbol naming a registered def-struct (category :struct)
   in *crisp-structs*. Returns NIL for def-record types (category :record).
   Uses string-equal for package-agnostic comparison."
  (when (symbolp type)
    (let ((type-name (symbol-name type)))
      (loop for k being the hash-keys of *crisp-structs*
            thereis (and (symbolp k)
                         (string-equal (symbol-name k) type-name)
                         ;; Only match actual def-struct entries (not def-record)
                         (let ((ct (gethash k *crisp-types*)))
                           (and ct (eq (crisp-type-category ct) :struct))))))))

;; Helper: enforce immutability or mark current function as struct-mutating
(defun %check-struct-boundary-mutation (struct-node env context location)
  "Called when a struct member update is about to be emitted.
   In kernel context (*boundary-struct-params* bound): error if the struct
   being mutated is a kernel boundary parameter.
   In function context: mark the current function as struct-mutating if it is
   mutating an :in parameter."
  (when (semantic-var-read-p struct-node)
    (let* ((vname     (semantic-var-read-name struct-node))
           (vname-str (string-upcase (symbol-name vname))))
      (if *boundary-struct-params*
          ;; Kernel context: check if this var is a boundary struct param
          (when (member vname-str *boundary-struct-params* :test #'string=)
            (error 'crisp-compiler-error
                   :message (format nil "Cannot mutate struct parameter '~a': struct parameters at kernel boundary are immutable"
                                    vname)
                   :source-location location))
          ;; Regular function context: mark as struct-mutating if mutating :in param
          (let ((var-info (find-variable-in-env vname env)))
            (when (and var-info (eq (parameter-def-kind var-info) :in))
              (let ((fn-name (compiler-context-current-compiling-function context)))
                (when fn-name
                  (log:debug "Marking ~a as struct-mutating (mutates :in param ~a)" fn-name vname)
                  (setf (gethash (string-upcase (symbol-name fn-name)) *struct-mutating-functions*) t)))))))))

;; Helper: check if a function call passes a boundary struct to a mutating function
(defun %check-struct-mutating-call (op explicit-arg-nodes env context location)
  "Called during function call analysis when OP is in *struct-mutating-functions*.
   Kernel context: error if any arg is a boundary struct param.
   Function context: propagate struct-mutating mark if any :in struct param is passed."
  (when (and (symbolp op)
             (gethash (string-upcase (symbol-name op)) *struct-mutating-functions*))
    (dolist (arg-node explicit-arg-nodes)
      (when (semantic-var-read-p arg-node)
        (let* ((vname     (semantic-var-read-name arg-node))
               (vname-str (string-upcase (symbol-name vname))))
          (if *boundary-struct-params*
              ;; Kernel context: error if passing a boundary param to struct-mutating fn
              (when (member vname-str *boundary-struct-params* :test #'string=)
                (error 'crisp-compiler-error
                       :message (format nil "Cannot pass boundary struct '~a' to '~a' which mutates its struct argument: struct parameters at kernel boundary are immutable"
                                        vname op)
                       :source-location location))
              ;; Regular function context: propagate struct-mutating mark
              (let ((var-info (find-variable-in-env vname env)))
                (when (and var-info
                           (eq (parameter-def-kind var-info) :in)
                           (%boundary-struct-type-p (parameter-def-type var-info)))
                  (let ((fn-name (compiler-context-current-compiling-function context)))
                    (when fn-name
                      (log:debug "Marking ~a as struct-mutating (passes :in param ~a to ~a)" fn-name vname op)
                      (setf (gethash (string-upcase (symbol-name fn-name)) *struct-mutating-functions*) t)))))))))))


;;; src/analysis/core.lisp
(defvar *boundary-array-params* nil
  "Dynamic variable: list of uppercase param name strings that are (array T N)
   params at the current kernel boundary. Non-nil only when compiling an
   entry-point kernel. Nil in regular functions.")

;;; src/analysis/core.lisp
(defun %check-aref-boundary-mutation (aref-node location)
  "Called when a semantic-aref is the target of a set!.
   Error 01: If the array-node is a direct var-read in *boundary-array-params*, error.
   Error 02: If the array-node is a call (accessor) whose first arg is a boundary struct, error."
  (when (semantic-aref-p aref-node)
    (let ((array-node (semantic-aref-array-node aref-node)))
      ;; Error 01: direct kernel boundary array param
      (when (and *boundary-array-params* (semantic-var-read-p array-node))
        (let ((vname-str (string-upcase (symbol-name (semantic-var-read-name array-node)))))
          (when (member vname-str *boundary-array-params* :test #'string=)
            (error 'crisp-compiler-error
                   :message (format nil "Cannot write to array parameter '~(~a~)': (array T N) parameters at kernel boundary are immutable"
                                    vname-str)
                   :source-location location))))
      ;; Error 02: array extracted from a boundary struct param
      (when (and *boundary-struct-params* (semantic-call-p array-node))
        (dolist (arg (semantic-call-args array-node))
          (when (semantic-var-read-p arg)
            (let ((vname-str (string-upcase (symbol-name (semantic-var-read-name arg)))))
              (when (member vname-str *boundary-struct-params* :test #'string=)
                (error 'crisp-compiler-error
                       :message (format nil "Cannot write to array member of boundary struct '~(~a~)': struct parameters at kernel boundary are immutable"
                                        vname-str)
                       :source-location location)))))))))




;;; Removes the ANF pre-processing step from the FORWARD compilation pass.
;;; That step was causing (declare (grid-level/workgroup-level)) inside let bodies to:
;;;   (a) be stripped before semantic analysis → context enforcement bypassed, or
;;;   (b) land in malformed let-binding positions → analyze-expression crash.
;;;
;;; The backward pass (%generate-backward-function-ast) does its own anf-transform
;;; separately, so forward compilation does not need to pre-ANF the body.
;;; The %anf-transform redef above handles ctx-declare stripping for the backward pass.

;; src/analysis/core.lisp

;; Endeavour 182 -- (declare (occupancy-target N)).
(defun %declared-local-size-dims (declarations)
  "Endeavour 182.  The compile-time workgroup extents from a (local-size :set-to X) among DECLARATIONS --
   X an integer, a list of integers, or a quoted list -- as a list of 1-3 integers; NIL when the kernel
   declares none, or one not fixed at compile time."
  (let* ((decl (find "LOCAL-SIZE" declarations
                     :key (lambda (x) (when (and (consp x) (symbolp (car x))) (symbol-name (car x))))
                     :test #'string-equal))
         (v (and decl (getf (rest decl) :set-to)))
         (v (if (and (consp v) (symbolp (car v)) (string-equal (symbol-name (car v)) "QUOTE")) (second v) v)))
    (cond ((and (integerp v) (plusp v)) (list v))
          ((and (consp v) (<= 1 (length v) 3) (every (lambda (n) (and (integerp n) (plusp n))) v)) v)
          (t nil))))

(defun %parse-occupancy-target-decl (name declarations)
  "Endeavour 182.  Validates kernel NAME's (occupancy-target N) among DECLARATIONS.  Returns
   (values present-p value): PRESENT-P is NIL when there is no such declaration; VALUE is a positive
   integer (threads per compute unit) or NIL (opt out of the profile's automatic bound)."
  (let ((decl (find "OCCUPANCY-TARGET" declarations
                    :key (lambda (x) (when (and (consp x) (symbolp (car x))) (symbol-name (car x))))
                    :test #'string-equal)))
    (flet ((fail (fmt &rest args)
             (error 'crisp-compiler-error
                    :message (format nil "Kernel ~a: ~?" name fmt args)
                    :source-location nil)))
      (cond
        ((null decl) (values nil nil))
        ((/= (length (rest decl)) 1)
         (fail "(occupancy-target ...) takes exactly one value -- threads per compute unit, or nil to turn the hardware profile's automatic bound off -- got ~s." (list decl)))
        (t
         (let ((v (second decl)))
           (cond
             ((null v) (values t nil))
             ((not (and (integerp v) (plusp v)))
              (fail "(occupancy-target ~s): the target must be a positive integer literal (threads per compute unit) or nil.  It becomes a launch bound in the PTX, so it has to be known at compile time." (list v)))
             (t
              (let ((dims (%declared-local-size-dims declarations)))
                (unless dims
                  (fail "(occupancy-target ~a) needs a compile-time workgroup size -- declare (local-size :set-to ...) -- because the target is THREADS per compute unit and the launch bound is a number of workgroups." (list v)))
                (let ((wg (reduce #'* dims)))
                  (when (< v wg)
                    (fail "(occupancy-target ~a) is less than one workgroup of ~a threads, so no launch bound can express it.  Use at least ~a, or nil." (list v wg wg))))
                (values t v))))))))))

;;;; ----------------------------------------------------------------------
;;;; BUG 135 / Endeavour 206 -- register budgets; a microfloat block at the kernel boundary
;;;; See tests/spec/182-nvidia-register-budget/register-budget.md, tests/spec/206-microfloat-blocks/microfloat-blocks.md.
;;;; ----------------------------------------------------------------------

(defun %parse-register-budget-decl (name declarations label)
  "BUG 135.  The value of the (LABEL N) declaration among DECLARATIONS, or NIL when there is none.
   N must be a positive integer literal: it reaches ptxas as a directive."
  (let ((decl (find label declarations
                    :key (lambda (x) (when (and (consp x) (symbolp (car x))) (symbol-name (car x))))
                    :test #'string-equal)))
    (when decl
      (unless (and (= (length (rest decl)) 1) (integerp (second decl)) (plusp (second decl)))
        (error 'crisp-compiler-error
               :message (format nil "Kernel ~a: (~(~a~) ...) takes one positive integer literal, registers per thread, got ~s."
                                name label (rest decl))
               :source-location nil))
      (second decl))))

(defun %record-register-budgets (name declarations)
  "BUG 135.  Validates NAME's (max-registers N) and (warn-max-registers N) and records them in
   *kernel-register-budgets*, clearing any left by an earlier compile.  Refused on a function that
   is not an entry point: a register limit belongs to the kernel it is compiled into."
  (when name
    (let ((entry-p (loop for d in declarations
                         thereis (and (listp d) (symbolp (first d))
                                      (string-equal (symbol-name (first d)) "ENTRY-POINT"))))
          (max-regs (%parse-register-budget-decl name declarations "MAX-REGISTERS"))
          (warn-regs (%parse-register-budget-decl name declarations "WARN-MAX-REGISTERS")))
      (when (and (or max-regs warn-regs) (not entry-p))
        (error 'crisp-compiler-error
               :message (format nil "Function ~a: a register budget belongs on a kernel, because a function is compiled into the kernel that calls it."
                                name)
               :source-location nil))
      (if (or max-regs warn-regs)
          (setf (gethash name *kernel-register-budgets*) (list :max max-regs :warn warn-regs))
          (remhash name *kernel-register-budgets*)))))

(defun %mf-refuse-block-at-boundary (name declarations)
  "Endeavour 206: a kernel takes handles, and builds a record that holds them inside, because what a
   host would pass for a record of handles is not defined.  Functions and grid functions may take one."
  (labels ((holds-handle-p (sym)
             (let ((def (and (symbolp sym) sym (gethash sym *crisp-structs*))))
               (and def (some (lambda (m) (%storage-handle-type-p (second m)))
                              (crisp-struct-definition-members def)))))
           (walk (form)
             (cond ((and (symbolp form) (microfloat-block-p form))
                    (error 'crisp-compiler-error
                           :message (format nil "Kernel ~a: a microfloat block cannot be a kernel parameter.  Take ~(~a~)-codes and ~(~a~)-scales, and build it with make-~(~a~)."
                                            name form form form)
                           :source-location nil))
                   ((holds-handle-p form)
                    (error 'crisp-compiler-error
                           :message (format nil "Kernel ~a: a record holding handles cannot be a kernel parameter.  Take the handles, and build the ~(~a~) inside the kernel."
                                            name form)
                           :source-location nil))
                   ((consp form) (walk (car form)) (walk (cdr form))))))
    (when (loop for d in declarations
                thereis (and (listp d) (symbolp (first d))
                             (string-equal (symbol-name (first d)) "ENTRY-POINT")))
      (walk declarations))))

(defun %227-unquote-set-to (decl)
  "BUG 174.  DECL with a quoted :set-to -- (local-size :set-to '(16 8)), read as (QUOTE (16 8)) --
   replaced by the list itself, when DECL is a global-size / local-size / num-groups declaration;
   anything else unchanged.  The analysis accepted the quote, but both hoisters crashed on it ('The value
   QUOTE is not of type REAL'); normalised here, once, nothing downstream ever sees it."
  (if (and (consp decl) (symbolp (car decl))
           (member (symbol-name (car decl)) '("GLOBAL-SIZE" "LOCAL-SIZE" "NUM-GROUPS") :test #'string-equal)
           (evenp (length (cdr decl))))
      (let ((v (getf (cdr decl) :set-to)))
        (if (and (consp v) (symbolp (car v)) (string-equal (symbol-name (car v)) "QUOTE")
                 (consp (cdr v)) (null (cddr v)))
            (progn
              (log:debug "BUG 174: ~a :set-to ~s unquoted to ~s" (car decl) v (second v))
              (cons (car decl)
                    (loop for (k val) on (cdr decl) by #'cddr
                          append (list k (if (eq k :set-to) (second v) val)))))
            decl))
      decl))

(defun internal-def-function (name params declarations body location)
  "Endeavor 152: binds *current-kernel-cluster-dims* and *current-kernel-is-backward* around the
   body analysis.  Otherwise identical to the Phase 2 definition.
   Endeavour 182: also binds *analyzing-function*, so a stream loop is attributed to the function it is
   in (*stream-functions*), and records an entry point's (occupancy-target ...).
   BUG 135: records the kernel's register budgets.  Endeavour 206: refuses a microfloat block at the
   kernel boundary.
   BUG 174: a quoted dispatch :set-to ('(16 8)) is unquoted first (%227-unquote-set-to)."
  ;; BUG 174: (local-size :set-to '(16 8)) -> (16 8), once, before anything reads the declarations.
  (setf declarations (mapcar #'%227-unquote-set-to declarations))
  ;; Endeavour 206: a microfloat block is refused at the kernel boundary.
  (%mf-refuse-block-at-boundary name declarations)
  ;; BUG 135: (max-registers N) / (warn-max-registers N).
  (%record-register-budgets name declarations)
  (log:info "Analyzing function ~s" name)
  ;; 182: a stale mark from an earlier compile of a function with this name must not survive
  (when name (remhash name *stream-functions*))
  (multiple-value-bind (explicit-env return-type)
      (parse-function-declarations params declarations)
    (let* ((*compiler-context* (or *compiler-context* (make-compiler-context)))
           (*analyzing-function* name)
           (is-entry-p (loop for d in declarations
                             thereis (and (listp d) (symbolp (first d))
                                          (string-equal (symbol-name (first d)) "ENTRY-POINT"))))
           (is-grid-fn-p (loop for d in declarations
                               thereis (and (listp d) (symbolp (first d))
                                            (string-equal (symbol-name (first d)) "GRID-FUNCTION"))))
           (*in-dispatch-context* (or is-entry-p is-grid-fn-p))
           (*boundary-struct-params*
             (if is-entry-p
                 (loop for param in explicit-env
                       when (%boundary-struct-type-p (parameter-def-type param))
                       collect (string-upcase (symbol-name (parameter-def-name param))))
                 *boundary-struct-params*))
           (*boundary-array-params*
             (if is-entry-p
                 (loop for param in explicit-env
                       when (%array-type-p (parameter-def-type param))
                       collect (string-upcase (symbol-name (parameter-def-name param))))
                 *boundary-array-params*))
           (*current-kernel-is-backward*
             (and name (symbolp name)
                  (let ((n (symbol-name name)))
                    (and (>= (length n) 5)
                         (string-equal "_GRAD" (subseq n (- (length n) 5)))))))
           (cluster-dims nil))
      (when (and is-entry-p *boundary-struct-params*)
            (log:debug "Kernel ~a has boundary struct params: ~a" name *boundary-struct-params*))
      (when (and is-entry-p *boundary-array-params*)
            (log:debug "Kernel ~a has boundary array params: ~a" name *boundary-array-params*))
      (when is-grid-fn-p
        (log:info "Compiling grid function ~a (dispatch context)" name)
        (%validate-grid-function-return-type return-type))
      (when is-entry-p
        (let* ((global-size-decl (find "GLOBAL-SIZE" declarations
                                       :key (lambda (x) (when (consp x) (symbol-name (car x))))
                                       :test #'string-equal))
               (local-size-decl  (find "LOCAL-SIZE" declarations
                                       :key (lambda (x) (when (consp x) (symbol-name (car x))))
                                       :test #'string-equal))
               (num-groups-decl  (find "NUM-GROUPS" declarations
                                       :key (lambda (x) (when (consp x) (symbol-name (car x))))
                                       :test #'string-equal))
               (cluster-size-decl (find "CLUSTER-SIZE" declarations
                                        :key (lambda (x) (when (consp x) (symbol-name (car x))))
                                        :test #'string-equal))
               ;; 156: (mma-lowering :xe-native) -- which code-generation strategy this kernel wants
               ;; for its matrix-engine operations.  Parsed here so an unavailable request is refused
               ;; at analysis time, next to the other dispatch declarations.
               (mma-lowering-decl (find "MMA-LOWERING" declarations
                                        :key (lambda (x) (when (consp x) (symbol-name (car x))))
                                        :test #'string-equal))
               (mma-lowering (%parse-mma-lowering-decl mma-lowering-decl name
                                                       (active-hardware-profile))))
          (setf cluster-dims (%parse-cluster-size-decl cluster-size-decl name declarations))
          ;; 182: (occupancy-target N | nil) -- validated here, applied as launch bounds at codegen
          (multiple-value-bind (present value) (%parse-occupancy-target-decl name declarations)
            (if present
                (setf (gethash name *kernel-occupancy-targets*) value)
                (remhash name *kernel-occupancy-targets*)))
          (when (or global-size-decl local-size-decl num-groups-decl cluster-size-decl
                    mma-lowering-decl)
            (let ((dispatch-plist
                    (append (when global-size-decl (list :global-size global-size-decl))
                            (when local-size-decl  (list :local-size  local-size-decl))
                            (when num-groups-decl  (list :num-groups  num-groups-decl))
                            (when cluster-size-decl (list :cluster-size-decl cluster-size-decl))
                            (when cluster-dims      (list :cluster-size cluster-dims))
                            ;; Recorded even when defaulted, so the metacrisp -- and therefore any
                            ;; benchmark row -- can say which lowering produced a number.  A figure
                            ;; you cannot attribute to a code path is not evidence.
                            (when mma-lowering      (list :mma-lowering mma-lowering)))))
              (log:info "Kernel ~a: storing dispatch declarations ~a" name dispatch-plist)
              (setf (gethash name *kernel-dispatch-declarations*) dispatch-plist)))
          (%hp-check-workgroup-bounds name local-size-decl (active-hardware-profile))))
      (let ((*current-kernel-cluster-dims* cluster-dims)
            ;; 157: a split-barrier window is per KERNEL.  Bound here so the check below sees the
            ;; whole body, and so one kernel's unclosed window cannot leak into the next.
            (*split-barrier-depth* 0))
        (multiple-value-prog1
            (internal-compile-function name explicit-env return-type params body declarations
                                       location *compiler-context*)
          (cl:when (cl:plusp *split-barrier-depth*)
            (error 'crisp-compiler-error
              :message (format nil "(sync-workgroup :arrive) in kernel ~a must be paired with (sync-workgroup :wait) before the kernel ends.  An arrival that is never awaited leaves every other thread in the workgroup blocked on it."
                               name)
              :source-location location)))))))



(defun %uniformity-join (states)
  "The uniformity of a value computed from parts whose uniformity STATES are given: :divergent if any
   part is, :uniform only if every part is, :unknown otherwise.
   Endeavour 194: :warp-uniform when every part is :uniform or :warp-uniform (and not all :uniform)."
  (cl:cond ((member :divergent states) :divergent)
           ((every (lambda (s) (eq s :uniform)) states) :uniform)
           ((every (lambda (s) (member s '(:uniform :warp-uniform))) states) :warp-uniform)
           (t :unknown)))

(defun %uniformity-of-all (nodes env)
  "%uniformity-join over the uniformity of each of NODES, computed in order."
  (%uniformity-join (mapcar (lambda (n) (calculate-uniformity-state n env)) nodes)))

(defun %212-vote-node-p (node)
  "Endeavour 212: T when NODE is a semantic-hw-op for a warp vote."
  (and (semantic-hw-op-p node)
       (member (semantic-hw-op-op node) '(%212-warp-ballot %212-warp-any %212-warp-all))
       t))

(defun calculate-uniformity-state (node env)
  "Recursively determines the uniformity state of an analyzed semantic AST node.
   Returns :uniform, :warp-uniform (Endeavour 194), :divergent, or :unknown.
   - Literals are :uniform.
   - Variables are looked up in the env for their stored uniformity. If env lookup
     fails or missing, defaults to :unknown. Kernel arguments are initialized to :uniform.
   - GPU Builtins: per-work-item ids (get-global-id/get-local-id/*-linear-id/
     get-global-id-abs) are :divergent; ids/sizes/offsets constant across the
     workgroup (get-workgroup-id, get-num-groups, get-*-work-size, get-global-offset,
     get-work-dim, get-*-linear-size, get-total-*) are :uniform.
   - Math operations (add, sub, mul, etc): if all args are :uniform, it is :uniform.
     If any arg is :divergent, it is :divergent. Otherwise :unknown.
   - Casts/conversions (to-*, as-*) are passthrough: same uniformity as the operand.
   - Memory reads (aref) are :divergent (or :unknown) unless explicitly cast.
   Endeavour 212: a warp vote (warp-ballot / warp-any? / warp-all?) is :warp-uniform (:uniform when its
   predicate is)."
  (etypecase node
    (semantic-literal :uniform)
    ;; Endeavor 132 (MMA): the accumulator fragment is per-lane (warp-distributed), so
    ;; the MMA result is divergent.
    (semantic-mma-accumulate :divergent)
    ;; Endeavor 133 (MMA on SPV): a cooperative-matrix op is subgroup-collective -> divergent.
    (semantic-coop-op :divergent)
    ;; Endeavor 132 (MMA) F2: a multi-value pack is as uniform as its least-uniform member.
    (semantic-values
     (%uniformity-of-all (semantic-values-value-nodes node) env))
    (semantic-device-vec-literal
     (%uniformity-of-all (semantic-device-vec-literal-elements node) env))
    (semantic-var-read
     (let ((v (find-variable-in-env (semantic-var-read-name node) env)))
       (if v
           (parameter-def-uniformity v)
           :unknown)))
    (semantic-add
     (%uniformity-of-all (list (semantic-add-left-arg node) (semantic-add-right-arg node)) env))
    (semantic-sub
     (%uniformity-of-all (list (semantic-sub-left-arg node) (semantic-sub-right-arg node)) env))
    (semantic-mul
     (%uniformity-of-all (list (semantic-mul-left-arg node) (semantic-mul-right-arg node)) env))
    ;; Endeavour 194 (D-194-15): (/ tid K) is WARP-uniform when tid is the local thread index of a 1-D
    ;; workgroup and the warp size divides K -- "warp 0 does X" written as (= (/ tid 32ul) 0ul).
    (semantic-div
     (if (%194-warp-index-division-p node)
         :warp-uniform
         (%uniformity-of-all (list (semantic-div-left-arg node) (semantic-div-right-arg node)) env)))
    (semantic-sin
     (calculate-uniformity-state (semantic-sin-arg node) env))
    (semantic-cos
     (calculate-uniformity-state (semantic-cos-arg node) env))
    ;; Endeavor 128: transcendentals. Unary intrinsics are passthrough on
    ;; uniformity; the binary ones combine both operands like mul/div.
    (semantic-exp  (calculate-uniformity-state (semantic-exp-arg node) env))
    (semantic-log  (calculate-uniformity-state (semantic-log-arg node) env))
    (semantic-log2 (calculate-uniformity-state (semantic-log2-arg node) env))
    (semantic-tan  (calculate-uniformity-state (semantic-tan-arg node) env))
    (semantic-asin (calculate-uniformity-state (semantic-asin-arg node) env))
    (semantic-acos (calculate-uniformity-state (semantic-acos-arg node) env))
    (semantic-atan (calculate-uniformity-state (semantic-atan-arg node) env))
    (semantic-pow
     (%uniformity-of-all (list (semantic-pow-left-arg node) (semantic-pow-right-arg node)) env))
    (semantic-atan2
     (%uniformity-of-all (list (semantic-atan2-left-arg node) (semantic-atan2-right-arg node)) env))
    ;; Endeavour 170: a hardware math op combines its arguments exactly like arithmetic --
    ;; divergent if any argument is, uniform only if all of them are.
    ;; Endeavour 212: a vote hands every lane of the warp the same result -- warp-uniform, and :uniform
    ;; when the predicate already was (every lane voted alike).  Ahead of the generic hw-op clause.
    ((and semantic-hw-op
          (satisfies %212-vote-node-p))
     (if (eq (%uniformity-of-all (semantic-hw-op-args node) env) :uniform) :uniform :warp-uniform))
    (semantic-hw-op
     (%uniformity-of-all (semantic-hw-op-args node) env))
    ;; Endeavor 120: casts/conversions (to-*, as-*) are passthrough. Covers all
    ;; semantic-cast subtypes (value-cast, bitcast, fp-truncate-cast, truncate).
    (semantic-cast
     (calculate-uniformity-state (semantic-cast-arg node) env))
    ((or semantic-lt semantic-gt semantic-le semantic-ge semantic-eq semantic-neq)
     (%uniformity-of-all (list (slot-value node 'left-arg) (slot-value node 'right-arg)) env))
    (semantic-if
     (%uniformity-of-all (list (semantic-if-condition-node node) (semantic-if-then-node node)
                               (semantic-if-else-node node))
                         env))
    ;; Endeavour 194: a let used as a VALUE (ANF wraps --differentiate's expressions this way) is as uniform
    ;; as its last body form, with each binding as uniform as its init.  It was a flat :unknown, which made
    ;; every tile-stride bound in a _GRAD kernel non-uniform once loop bounds started to count.
    (semantic-let
     (let ((e env))
       (dolist (b (semantic-let-bindings node))
         (when (and (consp b) (car b) (symbolp (car b)) (cdr b))
           (push (make-parameter-def :name (car b) :kind :local
                                     :uniformity (calculate-uniformity-state (cdr b) e))
                 e)))
       (let ((last-form (car (last (semantic-let-body node)))))
         (if last-form (calculate-uniformity-state last-form e) :unknown))))
    (semantic-gpu-builtin
     (let ((name (semantic-gpu-builtin-builtin-name node)))
       (cond
         ;; Per-work-item: differ across the workgroup.
         ((member name '(:get-global-id :get-local-id :get-global-id-abs
                         :get-local-linear-id :get-global-linear-id))
          :divergent)
         ;; Constant across the workgroup: ids/sizes/offsets/dims/totals.
         ((member name '(:get-workgroup-id :get-num-groups
                         :get-local-work-size :get-global-work-size
                         :get-global-offset :get-work-dim
                         :get-local-linear-size :get-global-linear-size
                         :get-total-threads :get-total-groups))
          :uniform)
         ;; Endeavour 194: the warp (sub-group) index is shared by every lane of a warp.
         ((eq name :warp-id) :warp-uniform)
         (t :unknown))))
    (semantic-to-workgroup-uniform :uniform)
    ;; Endeavour 194: a warp broadcast makes a value uniform across its WARP only.
    (semantic-to-warp-uniform :warp-uniform)
    ;; Endeavor 124: a memory read (~ src [idx]) is UNIFORM when every thread reads
    ;; the same location — a uniform storage handle at a uniform index. The common
    ;; case is a whole-cell read (~ x) of a scalar kernel-input cell: x's handle is
    ;; a uniform kernel arg and the index is the literal 0. This lets such a value
    ;; be used as an if+ condition / uniform sub-fn arg without a (declare (uniform))
    ;; assertion. Conservative: only the :uniform case is asserted; every other read
    ;; stays :unknown (as before), so no NEW :divergent flags are introduced.
    (semantic-aref
     (let ((as (calculate-uniformity-state (semantic-aref-array-node node) env))
           (is (calculate-uniformity-state (semantic-aref-index-node node) env)))
       (if (and (eq as :uniform) (eq is :uniform))
           :uniform
           :unknown)))
    ;; Endeavour 194: a struct is as uniform as its fields, and a field as its struct.  Kernel entry
    ;; re-binds every storage-handle parameter as a struct built from its (uniform) NAME_PTR / extents /
    ;; strides arguments, so without these a kernel's own tensor read as :unknown -- and with it every
    ;; extent, and the hidden loop of every tile-stride (D-194-5 fallout).
    (semantic-struct-construction
     (%uniformity-of-all (semantic-struct-construction-args node) env))
    (semantic-extract-value
     (calculate-uniformity-state (semantic-extract-value-aggregate-node node) env))
    (semantic-ct-array
     (%uniformity-of-all (semantic-ct-array-val-nodes node) env))
    ;; Endeavour 194: a view (make-matrix / make-vector / ... over a handle) is as uniform as its source
    ;; and whichever of its offset / length / extents / strides are runtime NODES (literals are fixed).
    (semantic-make-view
     (flet ((nodes (x) (remove-if-not (lambda (v) (typep v 'structure-object))
                                      (if (listp x) x (list x)))))
       (%uniformity-of-all (append (list (semantic-make-view-source-node node))
                                   (nodes (semantic-make-view-offset node))
                                   (nodes (semantic-make-view-offset-node node))
                                   (nodes (semantic-make-view-length node))
                                   (nodes (semantic-make-view-extents node))
                                   (nodes (semantic-make-view-strides node)))
                           env)))
    ;; Endeavour 194 (D3): a shuffle FROM one lane every lane names, across the whole warp, hands every
    ;; lane the same value.
    (semantic-shuffle
     (let ((iu (calculate-uniformity-state (semantic-shuffle-index node) env)))
       (if (and (eq (semantic-shuffle-op node) :idx)
                (member iu '(:uniform :warp-uniform))
                (>= (semantic-shuffle-width node) (%173-warp-size)))
           (if (eq (calculate-uniformity-state (semantic-shuffle-value node) env) :uniform)
               :uniform
               :warp-uniform)
           :unknown)))
    ;; Endeavour 194 (D3): a call is as uniform as every return its callee executes -- its summary,
    ;; which does not depend on the arguments.  :unknown for a callee not compiled yet.
    ;; A generated ACCESSOR (EXTENTS~, LENGTH~, ~OFFSET~ ...) is a pure function of the storage handle,
    ;; so it is exactly as uniform as its arguments: (~ (extents~ T) 0) of a kernel argument is :uniform,
    ;; which is what makes tile-stride's hidden loop provably uniform (D-194-5 fallout).
    (semantic-call
     (let ((key (%194-summary-key (semantic-call-name node))))
       (if (and (plusp (length key)) (char= (cl:char key (1- (length key))) #\~))
           (%uniformity-of-all (semantic-call-args node) env)
           (%194-summary-result (gethash key *194-function-summaries*)))))
    ;; Memory reads and anything else
    (t :unknown)))

(defun analyze-body-expressions (body-list env context location)
  "Recursively analyzes a list of expressions."
  (loop for expr in body-list
        for i from 0
          unless (null expr)
        collect (analyze-expression expr env context (append location (list i)))))


(defun analyze-expression (expr env context location)
  "Recursively analyzes a *single* expression.
   Endeavour 219: a bare T that names no variable is refused with a message pointing to `true`."
  ;; Endeavour 193: track the innermost form that came from a file, for die / log site lines.
  (let* ((own (and (consp expr)
                   (or (gethash expr *193-form-sites*)
                       (and (symbolp (car expr))
                            (member (symbol-name (car expr))
                                    '("DIE" "R-T-ASSERT" "R-T-ASSERT-0" "R-T-OUTPUT" "R-T-OUTPUT-0")
                                    :test #'string=)
                            *193-enclosing-form*
                            (let ((s (%193-site-of expr)))
                              (and (not (eq s *193-enclosing-site*)) s))))))
         (*193-enclosing-site* (or own *193-enclosing-site*))
         (*193-enclosing-form* (if (and own (gethash expr *193-form-sites*)) expr *193-enclosing-form*)))
    (when (and *runtime-checks-enabled* *193-enclosing-site* (consp expr))
      (setf (gethash location *193-location-sites*) *193-enclosing-site*))
  (log:debug "analyze-expression expr: ~s location: ~s" expr location)
  ;; Handle empty body case, which `read` can return as NIL
  (when (null expr)
        (return-from analyze-expression (make-semantic-progn :type '(nil) :body nil :source-location location)))

  (let ((res
         (cond
          ;; Case 1: It's a literal, like 7
          ((integerp expr)
            (make-semantic-literal :value-type 'int :value expr :source-location location))

          ;; Case 1.1: It's a float literal, like 3.14
          ((floatp expr)
            ;; For now, all floating point literals default to the 'float' type.
            (make-semantic-literal :value-type 'float :value expr :source-location location))

          ;; Case 1.5: It's a keyword symbol, like :foo
          ((keywordp expr)
            (make-semantic-literal :value-type (list 'keyword expr) :value expr :source-location location))

          ;; Case 2: It's a typed numeric literal (e.g. 255uc, 1000UL, 1.5f) or a variable.
          ;; Try the literal parser first; fall through to env lookup if it doesn't match.
          ((symbolp expr)
            (let ((literal-node (%try-parse-typed-literal expr location)))
              (if literal-node
                  literal-node
                  (let ((found (find-variable-in-env expr env)))
                    (if found
                        (let ((type-val (parameter-def-type found)))
                          (log:warn "ANALYZE-EXPR VAR: ~a -> Type: ~a" expr type-val)
                          (make-semantic-var-read :name expr :type type-val :source-location location))
                        (progn
                         ;; Endeavour 219 (BUG 165): a bare T that names no variable.  In Crisp T is the
                         ;; template type name; a variable named T (194/07 binds one) was found above.
                         (when (string= (symbol-name expr) "T")
                           (error 'crisp-compiler-error
                                  :message "T is the template type name, not a value.  Write `true` for the bool literal (and `else` for a cond catch-all)."
                                  :source-location location))
                         (log:error "Unknown Variable Lookup: ~a (pkg: ~a)" expr (package-name (symbol-package expr)))
                         (log:error "Env Keys: ~a" (mapcar (lambda (p) (let ((s (parameter-def-name p))) (if (symbolp s) (format nil "~a (pkg: ~a)" s (package-name (symbol-package s))) (format nil "NON-SYMBOL-KEY: ~a" s)))) env))
                         (error 'crisp-unknown-variable
                           :name expr
                           :source-location location)))))))

          ;; Case 3: It's a function call, like '(+ a b)'
          ((listp expr) (let ((op (first expr)))
                          (log:warn "analyze-expression list op: ~a (pkg: ~a) macro-function: ~a" op (package-name (symbol-package op)) (macro-function op))
                          (when (eq op 'quote)
                                (log:warn "ANALYZE-EXPR (NEW): QUOTE check. Analyzer: ~a" (gethash op *expression-analyzers*)))
                          (log:debug "analyze-expression list op: ~a~%  *expression-analyzers*: ~a~% *function-table*: ~a~%" op *expression-analyzers* *function-table*)

                          ;; HOISTED CHECK: Try incomplete accessor first
                          (let ((hook-res (analyze-incomplete-type-accessor op expr env context location)))
                            (if hook-res
                                hook-res
                                ;; Otherwise continue with standard checks
                                (cond ;; Case 3a: Is there a specific handler for this operator (e.g., '+', 'to-char')?
                                     ((gethash op *expression-analyzers*)
                                       (funcall (gethash op *expression-analyzers*) expr env context location))
                                     ;; Case 3b: Is it a macro?
                                     ((macro-function op)
                                       (let ((expanded (macroexpand-1 expr)))
                                         (log:warn "ANALYZE-EXPR MACRO: ~s -> ~s" expr expanded)
                                         (analyze-expression expanded env context location)))
                                     ;; Case 3c: Is it a call to a known user-defined function?
                                     ;; Also check implicit *template-registry* for overloading
                                     ;; AND *generic-functions* for lazy instantiation
                                     ((or (gethash op *function-table*)
                                          (gethash op *template-registry*)
                                          (gethash op *generic-functions*))
                                       (analyze-function-call op expr env context location))
                                     ;; Case 3e: Otherwise, we don't know what this is.
                                     (t
                                       (let ((pkg (symbol-package op)))
                                         (log:debug "  UNSUPPORTED FORM: ~s (pkg: ~a)" op (if pkg (package-name pkg) "NIL"))
                                         (log:debug "  Macro Function? ~a" (macro-function op))
                                         (log:debug "  Bound Function? ~a" (fboundp op)))
                                       (log:debug "  Function Table Keys: ~a" (alexandria:hash-table-keys *function-table*))
                                       (error 'crisp-unsupported-form-error
                                         :form op
                                         :source-location (append location '(0)))))))))
          (t (error 'crisp-unsupported-form-error
               :form expr
               :source-location location)))))
    res)))





(defun analyze-function-call (op expr env context location)
  "Analyzes a function call expression.
   Checks for struct immutability violations via %check-struct-mutating-call.
   Extended (091): grid functions can only be called from a dispatch context.
   Endeavour 193: a call to a function that may die makes the caller may-die too.  Multi-pass compiles
   know this from Pass 1.5 already; --single-pass relies on this.  (A lazily instantiated variant marks
   itself when its own body is analysed.)
   Endeavour 194 (D4, F3): a call reaches whatever its callee reaches.  A callee that contains a
   barrier is refused where only some threads of the workgroup arrive; one that contains a warp
   collective, where lanes may have split.  Both are recorded for the enclosing loop and the caller's
   own summary, so the rule is transitive."
  (let ((%194-node
         (progn
             (when (%193-may-die-p op)
               (let ((caller (%193-current-function context)))
                 (when (and caller (not (%193-may-die-p caller)))
                   (log:info "193: ~a may die (analysis: calls ~a)" caller op)
                   (setf (gethash caller *may-die-functions*) t))))
             (log:debug "Analyzing function call to ~s. Current function: ~s" op (compiler-context-current-compiling-function context))

             ;; Recursion / call-graph tracking
             (if (multi-pass-mode-p)
                 (when (compiler-context-current-compiling-function context)
                       (pushnew op (gethash (compiler-context-current-compiling-function context) *call-graph*)))
                 (when (eq op (compiler-context-current-compiling-function context))
                       (error 'crisp-recursion-error :form op :source-location (append location '(0)))))

             ;; Grid function dispatch-context check
             (when (and (gethash op *grid-functions*)
                        (not *in-dispatch-context*))
               (error 'crisp-compiler-error
                 :message (format nil "Grid function '~(~a~)' cannot be called outside a dispatch context. Use def-kernel or def-grid-function to provide a dispatch context." op)
                 :source-location location))

             ;; Implicit args
             (let ((implicit-args-required (gethash op *implicit-arg-map*)))
               (when (and (single-pass-mode-p) implicit-args-required)
                     (setf (gethash (compiler-context-current-compiling-function context) *implicit-arg-map*) implicit-args-required))

               (let* ((arg-forms (rest expr))
                      (explicit-arg-nodes (loop for arg-form in arg-forms
                                                for i from 1
                                                collect (analyze-expression arg-form env context (append location (list i)))))
                      (explicit-arg-types (mapcar #'get-single-value-type explicit-arg-nodes))
                      (signature (resolve-best-signature op explicit-arg-types context)))

                 ;; Struct mutating function check
                 (%check-struct-mutating-call op explicit-arg-nodes env context location)

                 (let ((final-arg-nodes
                        (if implicit-args-required
                            (let ((implicit-arg-nodes
                                   (loop for (param-name . param-type) in implicit-args-required
                                         collect (let ((found (find-variable-in-env param-name env)))
                                                   (if found
                                                       (make-semantic-var-read :name param-name :type (parameter-def-type found) :source-location location)
                                                       (error "Compiler bug: Carrier function ~s is missing implicit argument ~s."
                                                         (compiler-context-current-compiling-function context) param-name))))))
                              (append implicit-arg-nodes explicit-arg-nodes))
                            explicit-arg-nodes)))

                   (unless (= (length explicit-arg-types) (length (function-signature-parameters signature)))
                     (error 'crisp-signature-arity-error
                       :expected (length (function-signature-parameters signature))
                       :inferred (length explicit-arg-types)
                       :source-location location))

                   ;; === Uniformity Constraint Checking ===
                   (let ((sig-params (function-signature-parameters signature)))
                     (loop for param in sig-params
                           for arg-node in explicit-arg-nodes
                           do (when (eq (parameter-def-uniformity param) :uniform)
                                (let ((arg-uniformity (calculate-uniformity-state arg-node env)))
                                  (unless (eq arg-uniformity :uniform)
                                    (error 'crisp-compiler-error
                                      :message (format nil "Function ~a requires parameter ~a to be :uniform, but inferred state was ~a. Use (to-workgroup-uniform ...) if you must."
                                                       (function-signature-name signature)
                                                       (parameter-def-name param)
                                                       arg-uniformity)
                                      :source-location location))))))

                   (let ((augmented-signature
                          (if implicit-args-required
                              (let ((implicit-params (loop for (param-name . param-type) in implicit-args-required
                                                           collect (make-parameter-def :name param-name :type param-type :kind :in))))
                                (make-function-signature
                                 :name (function-signature-name signature)
                                 :parameters (append implicit-params (function-signature-parameters signature))
                                 :return-types (function-signature-return-types signature)
                                 :source-location (function-signature-source-location signature)
                                 :is-template-p (function-signature-is-template-p signature)
                                 :template-params (function-signature-template-params signature)))
                              signature)))

                     ;; === Brand Instance Type Checking (when --differentiate is active) ===
                     (let ((refined-return-types (function-signature-return-types augmented-signature)))

                       (progn
                         (let ((sig-params (function-signature-parameters augmented-signature)))

                           ;; 1. Brand parameter type checking
                           (loop for param in sig-params
                                 for arg-node in final-arg-nodes
                                 for param-type = (parameter-def-type param)
                                 do (let ((brand-def (is-brand-type-p param-type)))
                                      (when (and brand-def (brand-active-p brand-def))
                                        (let ((owner-var (%find-brand-owner-var (brand-definition-brand-name brand-def)
                                                                                   sig-params final-arg-nodes)))
                                          (when owner-var
                                            (let* ((expected-type (resolve-brand-type param-type owner-var))
                                                      (actual-type (get-single-value-type arg-node)))
                                              (unless (or (eq actual-type expected-type)
                                                          (is-substitutable-for? actual-type expected-type))
                                                (error 'crisp-type-error
                                                  :expected (list expected-type)
                                                  :inferred (list actual-type)
                                                  :source-location location))))))))

                           ;; 2. Brand return type refinement
                           (setf refined-return-types
                             (loop for ret-type in (function-signature-return-types augmented-signature)
                                   collect (let ((brand-def (is-brand-type-p ret-type)))
                                             (if (and brand-def (brand-active-p brand-def))
                                                 (let ((owner-var (%find-brand-owner-var (brand-definition-brand-name brand-def)
                                                                                            sig-params final-arg-nodes)))
                                                   (if owner-var
                                                       (resolve-brand-type ret-type owner-var)
                                                       ret-type))
                                                 ret-type))))))

                       (make-semantic-call :name (function-signature-name augmented-signature)
                                           :type refined-return-types
                                           :args final-arg-nodes
                                           :signature augmented-signature
                                           :source-location location))))))))) 
    (when (semantic-call-p %194-node)
      (let ((summary (gethash (%194-summary-key (semantic-call-name %194-node)) *194-function-summaries*)))
        (if (null summary)
            (log:debug "194: no summary for callee ~a (not compiled yet) -- call site unchecked"
                       (semantic-call-name %194-node))
            (let ((barrier (%194-fn-summary-barrier summary))
                  (collective (%194-fn-summary-collective summary))
                  (callee (string-downcase (%194-summary-key (semantic-call-name %194-node)))))
              (when barrier
                (%194-note :barrier (format nil "~a (it reaches ~a)" callee barrier) location t)
                (when *in-divergent-conditional*
                  (%194-barrier-refusal (format nil "A call to ~a, which reaches ~a," callee barrier)
                                        "workgroup" location)))
              (when collective
                (%194-note :collective (format nil "~a (it reaches ~a)" callee collective) location t)
                (when *in-lane-divergent*
                  (%194-collective-refusal (format nil "A call to ~a, which reaches ~a," callee collective)
                                           location)))))))
    %194-node))

;; --- Helper to get the type from any node ---


(defun semantic-node-type (node)
  "Returns the Crisp type of a semantic node.
   Extended for 092-dotimes and 114 Phase B (semantic-nvvm-cp-async-*).
   Endeavour 197: semantic-store-pair, semantic-pair-ok-p.  Endeavour 199: semantic-wgmma-tma-store.
   Endeavour 200 (BUG 145): semantic-while (void).
   Endeavour 208: semantic-tcgen05-op."
  (etypecase node
    ;; Endeavour 200 (BUG 145): a while as the last form of a let body is asked for its type.
    (semantic-while (semantic-while-type node))
    ;; Endeavours 197 / 199: the packed-store and TMA-store nodes.
    (semantic-store-pair (semantic-store-pair-type node))
    (semantic-pair-ok-p (semantic-pair-ok-p-type node))
    (semantic-wgmma-tma-store (semantic-wgmma-tma-store-type node))
    (semantic-tcgen05-op (semantic-tcgen05-op-type node))
    (semantic-to-workgroup-uniform (semantic-to-workgroup-uniform-type node))
    (semantic-to-warp-uniform (semantic-to-warp-uniform-type node))
    (semantic-dotimes (semantic-dotimes-type node))
    (semantic-literal (semantic-literal-value-type node))
    (semantic-device-vec-literal (semantic-device-vec-literal-vec-type node))
    (semantic-var-read (semantic-var-read-type node))
    (semantic-add (semantic-add-type node))
    (semantic-sub (semantic-sub-type node))
    (semantic-mul (semantic-mul-type node))
    (semantic-div (semantic-div-type node))
    (semantic-sin (semantic-sin-type node))
    (semantic-cos (semantic-cos-type node))
    ;; Endeavor 128: transcendentals
    (semantic-exp   (semantic-exp-type node))
    (semantic-log   (semantic-log-type node))
    (semantic-log2  (semantic-log2-type node))
    (semantic-tan   (semantic-tan-type node))
    (semantic-asin  (semantic-asin-type node))
    (semantic-acos  (semantic-acos-type node))
    (semantic-atan  (semantic-atan-type node))
    (semantic-pow   (semantic-pow-type node))
    (semantic-atan2 (semantic-atan2-type node))
    ;; Endeavour 170: hardware math ops.  TYPE is the result type the analyzer computed
    ;; (a list of two for op-sincos-approx, which returns two values).
    (semantic-hw-op (semantic-hw-op-type node))
    (semantic-lt (semantic-lt-type node))
    (semantic-gt (semantic-gt-type node))
    (semantic-le (semantic-le-type node))
    (semantic-ge (semantic-ge-type node))
    (semantic-eq (semantic-eq-type node))
    (semantic-neq (semantic-neq-type node))
    (semantic-if (semantic-if-type node))
    (semantic-set! 'void)
    (semantic-aref (semantic-aref-type node))
    (semantic-value-cast (semantic-value-cast-type node))
    (semantic-let (semantic-let-type node))
    (semantic-bitcast (semantic-bitcast-type node))
    (semantic-fp-truncate-cast (semantic-fp-truncate-cast-type node))
    (semantic-truncate (semantic-truncate-type node))
    (semantic-values (semantic-values-type node))
    (semantic-coop-op (semantic-coop-op-type node))
    (semantic-explicit-return (semantic-explicit-return-type node))
    (semantic-call (semantic-call-type node))
    (semantic-funcall (semantic-funcall-type node))
    ;; Endeavor 122 (FFI) Pass 4: handle forms.
    (semantic-make-c-handle (semantic-make-c-handle-type node))
    (semantic-get-pointer (semantic-get-pointer-type node))
    (semantic-extract-value (semantic-extract-value-type node))
    (semantic-insert-value (semantic-insert-value-type node))
    (semantic-struct-construction (semantic-struct-construction-type node))
    (semantic-ct-array (semantic-ct-array-type node))
    (semantic-progn (semantic-progn-type node))
    (semantic-with-precision (semantic-with-precision-type node))
    (semantic-struct-member-update (semantic-struct-member-update-type node))
    (semantic-sizeof (semantic-sizeof-type node))
    (semantic-make-view (semantic-make-view-type node))
    (semantic-atomic-rmw (semantic-atomic-rmw-type node))
    (semantic-stride-view (semantic-stride-view-type node))
    (semantic-gpu-builtin (semantic-gpu-builtin-type node))
    (semantic-nvvm-cp-async-tile-copy (semantic-nvvm-cp-async-tile-copy-type node))
    (semantic-nvvm-tma-tile-copy      (semantic-nvvm-tma-tile-copy-type node))
    (semantic-nvvm-tma-wait           (semantic-nvvm-tma-wait-type node))
    (semantic-make-async-barrier      (semantic-make-async-barrier-type node))
    (semantic-signal                  (semantic-signal-type node))
    (semantic-nvvm-cp-async-wait      (semantic-nvvm-cp-async-wait-type node))
    (semantic-cp-async-copy-elem      (semantic-cp-async-copy-elem-type node))
    (semantic-cp-async-commit         (semantic-cp-async-commit-type node))
    (semantic-spirv-async-copy        (semantic-spirv-async-copy-type node))
    (semantic-spirv-group-wait        (semantic-spirv-group-wait-type node))
    (semantic-shuffle                 (semantic-shuffle-type node))
    (semantic-mma-accumulate          (semantic-mma-accumulate-type node))
    ;; Endeavour 175: atomic compare-and-swap.
    (semantic-atomic-cas              (semantic-atomic-cas-type node))
    ;; Endeavour 184: (return-from-loop).
    (semantic-return-from-loop        (semantic-return-from-loop-type node))))

(defun semantic-node-source-location (node)
  "Returns the source location of a semantic node.
   Extended for 092-dotimes and 114 Phase B.
   Endeavour 197: semantic-store-pair, semantic-pair-ok-p.  Endeavour 199: semantic-wgmma-tma-store.
   Endeavour 200 (BUG 145): semantic-while.
   Endeavour 208: semantic-tcgen05-op."
  (etypecase node
    ;; Endeavour 200 (BUG 145).
    (semantic-while (semantic-while-source-location node))
    ;; Endeavours 197 / 199: the packed-store and TMA-store nodes.
    (semantic-store-pair (semantic-store-pair-source-location node))
    (semantic-pair-ok-p (semantic-pair-ok-p-source-location node))
    (semantic-wgmma-tma-store (semantic-wgmma-tma-store-source-location node))
    (semantic-tcgen05-op (semantic-tcgen05-op-source-location node))
    ;; Endeavor 122 (FFI) Pass 4: handle forms.
    (semantic-make-c-handle (semantic-make-c-handle-source-location node))
    (semantic-get-pointer (semantic-get-pointer-source-location node))
    (semantic-shuffle (semantic-shuffle-source-location node))
    (semantic-dotimes (semantic-dotimes-source-location node))
    (semantic-literal (semantic-literal-source-location node))
    (semantic-device-vec-literal (semantic-device-vec-literal-source-location node))
    (semantic-var-read (semantic-var-read-source-location node))
    (semantic-value-cast (semantic-value-cast-source-location node))
    (semantic-bitcast (semantic-bitcast-source-location node))
    (semantic-let (semantic-let-source-location node))
    (semantic-fp-truncate-cast (semantic-fp-truncate-cast-source-location node))
    (semantic-truncate (semantic-truncate-source-location node))
    (semantic-values (semantic-values-source-location node))
    (semantic-coop-op (semantic-coop-op-source-location node))
    (semantic-add (semantic-add-source-location node))
    (semantic-sub (semantic-sub-source-location node))
    (semantic-mul (semantic-mul-source-location node))
    (semantic-div (semantic-div-source-location node))
    (semantic-sin (semantic-sin-source-location node))
    (semantic-cos (semantic-cos-source-location node))
    ;; Endeavor 128: transcendentals
    (semantic-exp   (semantic-exp-source-location node))
    (semantic-log   (semantic-log-source-location node))
    (semantic-log2  (semantic-log2-source-location node))
    (semantic-tan   (semantic-tan-source-location node))
    (semantic-asin  (semantic-asin-source-location node))
    (semantic-acos  (semantic-acos-source-location node))
    (semantic-atan  (semantic-atan-source-location node))
    (semantic-pow   (semantic-pow-source-location node))
    (semantic-atan2 (semantic-atan2-source-location node))
    (semantic-hw-op (semantic-hw-op-source-location node))   ; Endeavour 170
    (semantic-lt (semantic-lt-source-location node))
    (semantic-gt (semantic-gt-source-location node))
    (semantic-le (semantic-le-source-location node))
    (semantic-ge (semantic-ge-source-location node))
    (semantic-eq (semantic-eq-source-location node))
    (semantic-neq (semantic-neq-source-location node))
    (semantic-if (semantic-if-source-location node))
    (semantic-set! (semantic-set!-source-location node))
    (semantic-aref (semantic-aref-source-location node))
    (semantic-explicit-return (semantic-explicit-return-source-location node))
    (semantic-call (semantic-call-source-location node))
    (semantic-funcall (semantic-funcall-source-location node))
    (semantic-extract-value (semantic-extract-value-source-location node))
    (semantic-insert-value (semantic-insert-value-source-location node))
    (semantic-struct-construction (semantic-struct-construction-source-location node))
    (semantic-ct-array (semantic-ct-array-source-location node))
    (semantic-progn (semantic-progn-source-location node))
    (semantic-with-precision (semantic-with-precision-source-location node))
    (semantic-struct-member-update (semantic-struct-member-update-source-location node))
    (semantic-sizeof (semantic-sizeof-source-location node))
    (semantic-make-view (semantic-make-view-source-location node))
    (semantic-atomic-rmw (semantic-atomic-rmw-source-location node))
    (semantic-stride-view (semantic-stride-view-source-location node))
    (semantic-gpu-builtin (semantic-gpu-builtin-source-location node))
    (semantic-nvvm-cp-async-tile-copy (semantic-nvvm-cp-async-tile-copy-source-location node))
    (semantic-nvvm-tma-tile-copy      (semantic-nvvm-tma-tile-copy-source-location node))
    (semantic-nvvm-tma-wait           (semantic-nvvm-tma-wait-source-location node))
    (semantic-make-async-barrier      (semantic-make-async-barrier-source-location node))
    (semantic-signal                  (semantic-signal-source-location node))
    (semantic-nvvm-cp-async-wait      (semantic-nvvm-cp-async-wait-source-location node))
    (semantic-cp-async-copy-elem      (semantic-cp-async-copy-elem-source-location node))
    (semantic-cp-async-commit         (semantic-cp-async-commit-source-location node))
    (semantic-spirv-async-copy        (semantic-spirv-async-copy-source-location node))
    (semantic-spirv-group-wait        (semantic-spirv-group-wait-source-location node))
    (semantic-mma-accumulate          (semantic-mma-accumulate-source-location node))
    ;; Endeavour 175: atomic compare-and-swap.
    (semantic-atomic-cas              (semantic-atomic-cas-source-location node))
    ;; Endeavour 184: (return-from-loop).
    (semantic-return-from-loop        (semantic-return-from-loop-source-location node))))

;; --- Helper to get the type from a node expected to be a single value ---
(defun get-single-value-type (node)
  "Returns the type of a semantic node, assuming a single-value context.
  If the node's type is a list (e.g., from a multi-value function call),
  this returns the first type in the list. Otherwise, it returns the type as-is."
  ;; Safety: Ensure we have a semantic node, not a type specifier
  (when (and (listp node) (not (typep node 'structure-object)))
        (log:warn "get-single-value-type called with list (likely a type spec): ~a. Treating as type." node)
        (labels ((unwrap (t-spec)
                         (if (and (listp t-spec) (= (length t-spec) 1) (valid-type-p t-spec)
                                  (symbolp (first t-spec))
                                  (not (get-template-arity (first t-spec))))
                             (unwrap (first t-spec))
                             t-spec)))
          (return-from get-single-value-type (unwrap node))))

  (let ((type (semantic-node-type node)))
    (labels ((unwrap (t-spec)
                     (if (and (listp t-spec) (= (length t-spec) 1) (valid-type-p t-spec)
                              (symbolp (first t-spec))
                              (not (get-template-arity (first t-spec))))
                         (unwrap (first t-spec))
                         t-spec)))
      (if (and (listp type) (not (valid-type-p type))
               (not (eq (first type) 'keyword))) ;; Preserve keyword literal values
          (unwrap (first type))
          (unwrap type)))))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; DWARF Location Mapping
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(defun walk-and-map-locations (expr location map counter)
  "Recursively walks an S-expression, populating a map from location paths to line numbers."
  ;; Add the current expression's location to the map
  (setf (gethash location map) (incf counter))

  ;; For lists, recurse on children, but with a special check for `declare`.
  (when (listp expr)
        (loop for sub-expr in expr
              for i from 0
              do (setf counter
                   (if (and (eq (first expr) 'declare) (listp sub-expr))
                       ;; For forms inside a `declare` block (like `(return-type int)`),
                       ;; map them but do not recurse into them.
                       (progn
                        (setf (gethash (append location (list i)) map) (incf counter))
                        counter)
                       ;; For everything else, recurse normally.
                       (walk-and-map-locations sub-expr (append location (list i)) map counter)))))
  counter)

(defun generate-location-map (forms)
  "Creates a map from S-expression location paths to virtual line numbers."
  (let ((location-map (make-hash-table :test 'equal)) ; Use 'equal' for list keys
                                                     (line-counter 0))
    (loop for form in forms
          for i from 0
          do (setf line-counter (walk-and-map-locations form (list i) location-map line-counter)))
    location-map))

(defun compile-crisp-form-to-ir-string (crisp-form &key (debug-p nil))
  "Takes a single Crisp s-expression (like a def-function form),
  compiles it, and returns its LLVM IR as a string.
  This is a developer utility for REPL use and testing."
  (let* ((module (llvm-module-create "repl-module"))
         (builder (llvm-create-builder))
         (di-builder (when debug-p (llvm-create-di-builder module)))
         (location-map (when debug-p (generate-location-map (list crisp-form))))
         (di-compile-unit (when debug-p
                                (let* ((f "repl.crisp") (d "/tmp/")
                                                        (di-file (llvm-di-builder-create-file di-builder f (length f) d (length d))))
                                  (llvm-di-builder-create-compile-unit di-builder 32768 di-file "Crisp" 5 nil "" 0 0 "" 0 1 0 nil nil "" 0 "" 0)))))
    (unwind-protect
        (progn
         (let* ((*compiler-context* (make-compiler-context))
                (*compiler-session* (make-compiler-session :module module :builder builder :di-builder di-builder :di-compile-unit di-compile-unit :location-map location-map))
                (form-with-location (append crisp-form (list :source-location ''(0))))
                (expanded-form (macroexpand-1 form-with-location))
                (semantic-fn (progn
                                (log:debug "context is: ~s type: ~s" *compiler-context* (type-of *compiler-context*))
                                (log:debug "expansion: ~s" expanded-form)
                                (let ((val (eval expanded-form)))
                                  (log:debug "eval result: ~s" val)
                                  val))))
           (generate-llvm-ir semantic-fn module builder di-builder di-compile-unit location-map))
         (cffi:foreign-string-to-lisp (llvm-print-module-to-string module)))
      ;; Cleanup.
      (when di-builder (llvm-di-builder-finalize di-builder))
      (when di-builder (llvm-dispose-di-builder di-builder))
      (llvm-dispose-builder builder)
      (llvm-dispose-module module))))



;; src/analysis/core.lisp
(defun %try-parse-typed-literal (expr location)
  "If EXPR is a symbol whose name matches <integer><suffix> or <number><suffix>,
   returns a semantic-literal node with the appropriate Crisp type and value.
   Suffixes (symbols are already upcased by the SBCL reader):
     BF -> bfloat16   UC -> uchar   UL -> ulong   US -> ushort
     U  -> uint       S  -> short   L  -> long     C  -> char
     H  -> half       F  -> float   D  -> double
   Multi-character suffixes are tested first to avoid BF matching F,
   UL matching L, etc.  Returns NIL if EXPR does not match."
  (unless (symbolp expr)
    (return-from %try-parse-typed-literal nil))
  ;; Endeavour 219: the bool literals.  TRUE / FALSE are reserved words (a literal wins over any
  ;; variable of that name).  (A bare T is refused in analyze-expression, only when no variable is
  ;; named T -- 194/07 binds one.)
  (let ((name (symbol-name expr)))
    (cond
      ((string= name "TRUE")
       (return-from %try-parse-typed-literal
         (make-semantic-literal :value-type 'bool :value 1 :source-location location)))
      ((string= name "FALSE")
       (return-from %try-parse-typed-literal
         (make-semantic-literal :value-type 'bool :value 0 :source-location location)))))
  (let ((name (symbol-name expr)))
    (flet ((try-int (suffix type)
             (let ((slen (length suffix)))
               (when (and (> (length name) slen)
                          (string= name suffix :start1 (- (length name) slen)))
                 (let ((num-str (subseq name 0 (- (length name) slen))))
                   (multiple-value-bind (val end)
                       (parse-integer num-str :junk-allowed t)
                     (when (and val (= end (length num-str)))
                       (log:debug "%try-parse-typed-literal: ~a -> (~a ~a)" name type val)
                       (make-semantic-literal :value-type type
                                              :value val
                                              :source-location location)))))))
           (try-float (suffix type)
             (let ((slen (length suffix)))
               (when (and (> (length name) slen)
                          (string= name suffix :start1 (- (length name) slen)))
                 (let* ((num-str (subseq name 0 (- (length name) slen)))
                        ;; Endeavour 225 (BUG 205): the digits of a D literal are read as a
                        ;; DOUBLE.  Read with the default format (single-float), 2*pi became
                        ;; 0d401921FB60000000 -- float precision widened -- for every 1.5d.
                        (val (ignore-errors
                               (let ((v (let ((*read-default-float-format*
                                                (if (eq type 'double) 'double-float
                                                    *read-default-float-format*)))
                                          (with-input-from-string (in num-str)
                                            (read in nil nil)))))
                                 (when (realp v) v)))))
                   (when val
                     (log:debug "%try-parse-typed-literal: ~a -> (~a ~a)" name type val)
                     (make-semantic-literal :value-type type
                                            :value val
                                            :source-location location)))))))
      ;; Multi-char suffixes first to prevent substring ambiguity
      (or (try-float "BF" 'bfloat16)
          (try-int   "UC" 'uchar)
          (try-int   "UL" 'ulong)
          (try-int   "US" 'ushort)
          (try-int   "U"  'uint)
          (try-int   "S"  'short)
          (try-int   "L"  'long)
          (try-int   "C"  'char)
          (try-float "H"  'half)
          (try-float "F"  'float)
          (try-float "D"  'double)))))





(defun %extract-fn-body-and-declarations (body-and-loc)
  "Helper: Splits the body-and-loc of a function into declare-forms, flat declarations, and the actual fn-body."
  (let* ((declare-forms (loop for f in body-and-loc
                              while (and (listp f)
                                         (symbolp (first f))
                                         (string-equal (symbol-name (first f)) "DECLARE"))
                              collect f))
         (declarations (loop for f in declare-forms append (rest f)))
         (fn-body (nthcdr (length declare-forms) body-and-loc)))
    (values declare-forms declarations fn-body)))

(defun %detect-hof-param-via-funcall (params fn-body)
  "Helper: Scans parameters for one that is funcall'd in the body.
   Returns (values fn-param-idx fn-param-sym float-param-syms)."
  (let (fn-param-idx fn-param-sym)
    (loop for p in params
          for i from 0
          do (when (%tree-has-funcall-p fn-body p)
               (setf fn-param-idx i)
               (setf fn-param-sym p)
               (cl:return)))
    (let ((float-param-syms (when fn-param-idx
                              (loop for p in params
                                    for i from 0
                                    unless (= i fn-param-idx)
                                    collect p))))
      (values fn-param-idx fn-param-sym float-param-syms))))

(defparameter *234-no-gradient-functions*
  '("SORT-RADIX" "SORT-RADIX-PASS" "SORT-BITONIC" "SORT-BITONIC-STEP")
  "Endeavour 234.  The sort prelude's grid functions: no _GRAD companion is generated for them.")

(defun %register-hof-entry (name type-desc params fn-param-idx fn-param-sym float-param-syms clean-body n-float-params n-return)
  "Helper: Registers a HOF in *differentiable-hof-store* and *differentiable-functions*.
   Endeavour 234: not for the sort prelude's functions (*234-no-gradient-functions*), which have no gradient."
  (when (and (symbolp name) (member (symbol-name name) *234-no-gradient-functions* :test #'string=))
    (log:debug "234: ~a is a sort function -- not registered as a differentiable HOF" name)
    (return-from %register-hof-entry nil))
  (log:info "AUTODIFF: Pre-registering HOF ~a ~a (fn-param=~a idx=~a)" type-desc name fn-param-sym fn-param-idx)
  (setf (gethash name *differentiable-hof-store*)
        (list :param-syms       params
              :fn-param-idx     fn-param-idx
              :fn-param-sym     fn-param-sym
              :float-param-syms float-param-syms
              :body-forms       clean-body))
  (setf (gethash name *differentiable-functions*)
        (list :hof t
              :n-float-params n-float-params
              :n-return n-return)))

(defun %register-standard-differentiable-entry (name type-desc n-float-params n-return &key optimistic-p)
  "Helper: Registers a non-HOF function in *differentiable-functions*."
  (let* ((pkg (symbol-package name))
         (bkwd-name (intern (format nil "~A_GRAD" (symbol-name name)) pkg)))
    (if optimistic-p
        (log:info "AUTODIFF: Pre-registering non-HOF ~a ~a (n-params=~a, optimistic)" type-desc name n-float-params)
        (log:info "AUTODIFF: Pre-registering ~a ~a -> ~a (n-fp=~a n-ret=~a)" type-desc name bkwd-name n-float-params n-return))
    (setf (gethash name *differentiable-functions*)
          (list :bkwd-name bkwd-name
                :n-float-params n-float-params
                :n-return n-return))))

(defun %lambda-list-generic-p (params)
  "T when lambda list PARAMS has &optional or &key -- a generic function whose variants are instantiated
   lazily.  Matched by name, so the reading package does not matter."
  (some (lambda (p) (and (symbolp p) (member (symbol-name p) '("&OPTIONAL" "&KEY") :test #'string-equal)))
        params))

(defun %pre-register-differentiable-fns (forms &optional record-info)
  "When *differentiate-p* is T, walk FORMS for def-function forms and
pre-register them in *differentiable-functions* (and *differentiable-hof-store*
for HOF functions). Handles top-level def-function, progn, and with-template-type.
Guards parse-function-declarations against unknown-type errors from brand types
that are not yet registered at pre-registration time.

101 widening: records / structs / derived-from-record-or-struct contribute
their runtime-field count to the differentiable-param count, and a function
with any tensor or cell parameter is differentiable (handle-grad pathway).

RECORD-INFO is an alist of (NAME-STR . FIELD-COUNT) built by
%scan-forms-for-record-info at top-level call.  Recursive calls reuse it.

Endeavour 240: at the top-level call the type functions and constraints among FORMS are registered first
(%240-pre-register-forms), so a declared type spelled by one parses here -- else the parse error skipped the
function, and its call was 'not differentiable'."
  (unless record-info
    (%240-pre-register-forms forms))
  (let ((record-info (or record-info (%scan-forms-for-record-info forms))))
    (when *differentiate-p*
      (dolist (form forms)
        (cond
          ;; Top-level def-function: existing HOF-aware logic, widened gate.
          ((and (consp form) (eq (car form) 'def-function))
           (let* ((name (second form))
                  (params (third form))
                  (body-and-loc (cdddr form)))
             (multiple-value-bind (declare-forms declarations fn-body)
                 (%extract-fn-body-and-declarations body-and-loc)
               (declare (ignore declare-forms))
               (let ((is-system (member '(crisp-system-generated) declarations :test #'equal)))
                 ;; BUG 097 (stopgap): an &optional / &key function is NOT differentiable yet -- its variants
                 ;; are instantiated lazily and no _GRAD companion is generated for them, so registering it
                 ;; made the backward pass call <name>_GRAD, which does not exist.  Unregistered, a call in an
                 ;; inactive context is a constant, and one that needs a gradient fails loudly as "not
                 ;; differentiable".  The real fix -- a lazily instantiated _GRAD per variant -- is BUG 097.
                 (when (%lambda-list-generic-p params)
                   (log:info "BUG 097: ~a has &optional/&key parameters -- not registered as differentiable" name))
                 (unless (or is-system (%fn-name-is-grad-p name) (%lambda-list-generic-p params))
                   (handler-case
                       (multiple-value-bind (env return-types)
                           (parse-function-declarations params declarations)
                         (let* ((float-param-entries
                                 (loop for pd in env
                                       when (and (not (string-equal (symbol-name (parameter-def-name pd)) "&OUT"))
                                                 (%crisp-float-type-p (parameter-def-type pd)))
                                       collect pd))
                                ;; A2: active int scalar params (reach the return
                                ;; differentiably). Structural ints stay inactive.
                                (active-set (%active-scalar-param-set
                                             (mapcar #'parameter-def-name env) fn-body))
                                ;; 101: widened — counts record/struct field
                                ;; contributions and float scalars; handle types
                                ;; (tensors, cells) contribute 0 here and flow
                                ;; grad via the &out grad-handle pathway instead.
                                ;; A2: plus ACTIVE integer scalar params.
                                (n-diff-params
                                 (loop for pd in env
                                       when (not (string-equal (symbol-name (parameter-def-name pd)) "&OUT"))
                                       sum (%count-active-contributions
                                            (parameter-def-type pd) (parameter-def-name pd)
                                            active-set record-info)))
                                (n-return (length (remove nil return-types)))
                                (fn-param-entries
                                 (loop for pd in env
                                       for i from 0
                                       when (and (not (string-equal (symbol-name (parameter-def-name pd)) "&OUT"))
                                                 (%crisp-function-type-p (parameter-def-type pd)))
                                       collect (cons i pd)))
                                (is-hof (consp fn-param-entries)))
                           ;; Gate: register if any scalar-delta contribution
                           ;; OR any handle (tensor/cell) param.
                           ;; Endeavour 219: a function with NO differentiable params (all-inactive
                           ;; ints / bools, e.g. (def-function pick (b) #'(bool => int) (if b 10 20)))
                           ;; is pre-registered INERT -- the decision %generate-backward-function-ast
                           ;; makes for it in the compile pass, made here because a kernel's backward
                           ;; walk (macroexpanded in the signatures pass) meets the call first and used
                           ;; to error "Function PICK is not differentiable".
                           ;; ONLY when every parameter is an integer scalar (bool included): a function
                           ;; taking a tensor / tile / struct may still be differentiated by INLINING its
                           ;; body (BUG 038, 137/04's `stage`), which an inert mark would pre-empt.
                           (unless (or (> n-diff-params 0)
                                       (%has-tensor-diff-param-p env)
                                       is-hof
                                       (notevery (lambda (pd)
                                                   (or (string-equal (symbol-name (parameter-def-name pd)) "&OUT")
                                                       (%crisp-integer-scalar-type-p (parameter-def-type pd))))
                                                 env))
                             (log:info "AUTODIFF: Pre-registering ~a as gradient-inert (no differentiable params)" name)
                             (setf (gethash name *inert-functions*) t))
                           (when (or (> n-diff-params 0)
                                     (%has-tensor-diff-param-p env))
                             (if is-hof
                                 ;; HOF path unchanged — open Q4 deferred.
                                 (let* ((fn-param-idx (car (car fn-param-entries)))
                                        (fn-param-sym (parameter-def-name (cdr (car fn-param-entries))))
                                        (float-param-syms (mapcar #'parameter-def-name float-param-entries))
                                        (clean-body  (loop for f in fn-body
                                                           unless (and (atom f) (not (symbolp f)))
                                                           collect f))
                                        (param-syms (loop for pd in env collect (parameter-def-name pd))))
                                   (%register-hof-entry name "definition" param-syms fn-param-idx fn-param-sym float-param-syms clean-body (length float-param-entries) n-return))
                                 (%register-standard-differentiable-entry name "definition" n-diff-params n-return)))))
                     (error (e)
                       (log:debug "AUTODIFF: Skipping pre-registration of ~a -- type parse error: ~a" name e))))))))

          ;; progn: recurse, passing record-info through
          ((and (consp form) (eq (car form) 'progn))
           (%pre-register-differentiable-fns (rest form) record-info))

          ;; with-template-type: walk body for def-functions using funcall scanning.
          ;; Cannot use parse-function-declarations here -- types contain T placeholder.
          ;; HOF branch: funcall detected -> register in *differentiable-hof-store*.
          ;; Non-HOF branch: register optimistically; concrete instantiation will update
          ;;   the entry with accurate counts before the backward walk runs.
          ((and (consp form) (eq (car form) 'with-template-type))
           (dolist (bform (cddr form))
             (when (and (consp bform) (eq (car bform) 'def-function))
               (let* ((name   (second bform))
                      (params (third bform))
                      (body-and-loc (cdddr bform)))
                 (multiple-value-bind (declare-forms declarations fn-body)
                     (%extract-fn-body-and-declarations body-and-loc)
                   (declare (ignore declare-forms declarations))
                   (multiple-value-bind (fn-param-idx fn-param-sym float-param-syms)
                       (%detect-hof-param-via-funcall params fn-body)
                     (cond
                       ((and fn-param-idx (not (gethash name *differentiable-functions*)))
                        (%register-hof-entry name "template via with-template-type" params fn-param-idx fn-param-sym float-param-syms fn-body (1- (length params)) 1))
                       ((not (gethash name *differentiable-functions*))
                        (let ((n-params (count-if (lambda (p) (not (string-equal (symbol-name p) "&OUT"))) params)))
                          (%register-standard-differentiable-entry name "template via with-template-type" n-params 1 :optimistic-p t)))))))))))))))

(defun %234-scan-reachable-templates ()
  "Endeavour 234, Pass 1.  Scans the body of every callable template reachable from *call-graph* (a
   callee that is a template, not a module function), records its callees under its name in *call-graph*,
   marks it an originator when its body allocates scratch, and records its scratch counter range in
   *234-template-scratch-range*.  Repeats until no new template is reached, so templates calling templates
   are followed.  Runs after walk-code-forms, so every module function's range comes first and the module's
   own names are unchanged.
   NOT cleared per call: under --differentiate analyze-signatures-pass runs SEVERAL times for one module,
   and the later runs reach no new template -- clearing lost the ranges the first run recorded ("Missing
   implicit argument ..._1").  A range is overwritten when its template is scanned again; a template the
   call graph does not reach is never instantiated, so an old entry is never read."
  (let ((scanned (make-hash-table :test 'eq))
        (changed t))
    (loop while changed
          do (setf changed nil)
             (let ((reached '()))
               (maphash (lambda (caller callees) (declare (ignore caller))
                          (dolist (c callees) (pushnew c reached)))
                        *call-graph*)
               (dolist (name (sort reached #'string< :key #'symbol-name))   ; deterministic order
                 (when (and (symbolp name)
                            (not (gethash name scanned))
                            (not (gethash name *call-graph*))
                            (gethash name *template-registry*))
                   (setf (gethash name scanned) t
                         changed t)
                   (let ((all-callees '())
                         (originator nil))
                     (dolist (tmpl (reverse (gethash name *template-registry*)))
                       (let ((body (template-data-body tmpl)))
                         (when (%234-callable-template-body-p body)
                           (let ((*compiler-context* (make-compiler-context))
                                 (before *scratch-cell-counter*))
                             (setf (compiler-context-scanning-function-name *compiler-context*) name)
                             (multiple-value-bind (is-originator callees)
                                 (shallow-analyze-body (cdddr body))
                               (setf all-callees (union all-callees callees))
                               (when is-originator (setf originator t))
                               (setf (gethash tmpl *234-template-scratch-range*)
                                     (cons before (- *scratch-cell-counter* before)))
                               (log:debug "234: Pass 1 scanned template ~a: scratch ~d..~d, callees ~s"
                                          name before *scratch-cell-counter* callees))))))
                     (when (or originator (gethash name *implicit-arg-map*))
                       (setf (gethash name *originator-functions*) t))
                     (setf (gethash name *call-graph*) all-callees)))))))
  (log:info "234: Pass 1 template scan: ~d template(s) with a scratch range"
            (hash-table-count *234-template-scratch-range*)))

(defun %pre-register-hof-templates ()
  "When *differentiate-p* is T, scan *template-registry* for def-function templates
that use (funcall <param> ...) in their body, indicating a HOF parameter. Pre-register
each such template in *differentiable-hof-store* and *differentiable-functions*.
Must be called after walk-code-forms so *template-registry* is populated.
Endeavour 234: then, in MULTI-pass mode, scan the reachable templates' bodies for Pass 1
(%234-scan-reachable-templates); single-pass has its own scan, in scan-for-carriers."
  (when *differentiate-p*
    (maphash
     (lambda (name templates)
       (dolist (tmpl templates)
         (let* ((body (template-data-body tmpl)))
           ;; Only process def-function templates (not def-kernel, def-struct, etc.)
           (when (and (consp body)
                      (symbolp (first body))
                      (string-equal (symbol-name (first body)) "DEF-FUNCTION"))
             (let* ((params (third body))
                       (body-and-loc (nthcdr 3 body)))
               (multiple-value-bind (declare-forms declarations fn-body)
                   (%extract-fn-body-and-declarations body-and-loc)
                 (declare (ignore declare-forms declarations))
                 (multiple-value-bind (fn-param-idx fn-param-sym float-param-syms)
                     (%detect-hof-param-via-funcall params fn-body)
                   ;; If found and not already registered, pre-register as HOF
                   (when (and fn-param-idx (not (gethash name *differentiable-functions*)))
                     (%register-hof-entry name "template" params fn-param-idx fn-param-sym float-param-syms fn-body (1- (length params)) 1)))))))))
     *template-registry*))
  ;; Endeavour 234: Pass 1's template scan (single-pass: scan-for-carriers)
  (when (multi-pass-mode-p)
    (%234-scan-reachable-templates)))




(defun %tree-has-funcall-p (tree target-sym)
  "Returns T if any subtree in TREE contains (funcall TARGET-SYM ...)."
  (cond
    ((null tree) nil)
    ((atom tree) nil)
    ;; Is this a (funcall target ...) form?
    ((and (symbolp (first tree))
          (string= (symbol-name (first tree)) "FUNCALL")
          (eq (second tree) target-sym))
     t)
    ;; Recurse into sub-trees
    (t (some (lambda (sub) (%tree-has-funcall-p sub target-sym)) tree))))




;; src/analysis/core.lisp
(defun %dvec-type-lookup (type-sym)
  "Returns the crisp-type entry for TYPE-SYM if it is a registered device-vector
   type, trying both :crisp-language and :crisp.compiler packages.
   Returns NIL when TYPE-SYM is not a device-vector type."
  (when (symbolp type-sym)
    (or (gethash type-sym *crisp-types*)
        (let ((alt (intern (symbol-name type-sym) (find-package :crisp.compiler))))
          (gethash alt *crisp-types*)))))

;; src/analysis/core.lisp
(defun %dvec-check-cell-write-access (aref-node location)
  "Signals crisp-compiler-error if the cell accessed through AREF-NODE is
   read-only.  The check examines the mangled struct name for 'READ-ONLY'."
  (let* ((cell-type (semantic-node-type (semantic-aref-array-node aref-node)))
         (resolved  (resolve-type-alias cell-type))
         (canon     (canonicalize-type-specifier resolved))
         (cell-spec (when (and (listp canon) (eq (first canon) 'cell)) canon)))
    (when cell-spec
      (let ((mangled (mangle-template-struct-name (first cell-spec) (rest cell-spec))))
        (when (search "READ-ONLY" (symbol-name mangled))
          (error 'crisp-compiler-error
                 :message (format nil
                   "Cannot write through read-only cell of type ~a" cell-type)
                 :source-location location))))))




(defun analyze-dvec-component-ref (expr env context location)
  "Analyzes (x~ v), (y~ v), (z~ v), (w~ v) -- device-vector component accessors.
   The operator symbol determines the 0-based LLVM element index (0..3).
   Returns a semantic-extract-value node whose type is the scalar component type.

   Brand-instance gensyms (e.g. VALUE-T-204 derived from float2) are resolved
   to their concrete device-vector base type via *type-derivation-graph* before
   width and component-scalar extraction.

   In :write mode (inside a set! target), also validates that a cell-deref
   aggregate is not read-only."
  (let* ((op       (first expr))
         (op-name  (symbol-name op))
         (index    (cond ((string= op-name "X~") 0)
                         ((string= op-name "Y~") 1)
                         ((string= op-name "Z~") 2)
                         ((string= op-name "W~") 3)
                         (t (error "analyze-dvec-component-ref: unknown accessor ~a" op))))
         ;; Always read the aggregate; the write context is on the component, not the vector.
         (arg-node (let ((*analysis-access-mode* :read))
                     (analyze-expression (second expr) env context
                                         (append location '(1)))))
         (arg-type (semantic-node-type arg-node))
         (ct       (%dvec-type-lookup arg-type)))

    ;; If the argument is NOT a device-vector:
    ;; - When ct is nil (user-defined struct/record not in *crisp-types*), or
    ;;   ct is a struct/record category -- fall back to the function call path
    ;;   so that user-defined x~/y~/z~/w~ struct accessors still work.
    ;; - For clearly non-aggregate built-in types (scalar, void, pointer, meta)
    ;;   signal a type error immediately so the user gets a clear message.
    (unless (and ct (eq (crisp-type-category ct) :device-vector))
      (let ((should-fallback
             (or (null ct)
                 (member (crisp-type-category ct) '(:struct :record)))))
        (if should-fallback
            (return-from analyze-dvec-component-ref
              (analyze-function-call op expr env context location))
            (error 'crisp-compiler-error
                   :message (format nil "~a requires a device-vector argument; got ~a"
                                    (string-downcase op-name) arg-type)
                   :source-location location))))

    ;; Resolve brand-instance / derived types to their concrete device-vector
    ;; base type for width and component-scalar extraction.
    ;; e.g. VALUE-T-204 (descendant of float2) -> float2 -> width 2, comp "FLOAT"
    (let* ((dvec-type (let ((node (gethash arg-type *type-derivation-graph*)))
                        (if node (type-node-base-type node) arg-type)))
           (type-name (symbol-name dvec-type))
           (width     (digit-char-p (cl:char type-name (1- (length type-name))))))

      ;; Validate: component index must be in range for this vector width.
      (unless (and width (< index width))
        (error 'crisp-compiler-error
               :message (format nil
                 "~a is out of range for ~a (width ~a); valid accessors: ~a"
                 (string-downcase op-name) arg-type width
                 (subseq '("x~" "y~" "z~" "w~") 0 (or width 0)))
               :source-location location))

      ;; In write mode: check that a cell-dereference aggregate is writable.
      (when (and (eq *analysis-access-mode* :write) (semantic-aref-p arg-node))
        (%dvec-check-cell-write-access arg-node location))

      ;; Component scalar type: strip trailing width digit(s) from the CONCRETE type name.
      ;; e.g.  "FLOAT2" -> "FLOAT",  "USHORT4" -> "USHORT",  "HALF3" -> "HALF"
      (let* ((base-name (string-right-trim "1234" type-name))
             (comp-sym  (intern base-name (find-package :crisp-language))))
        (log:debug "analyze-dvec-component-ref: ~a on ~a (dvec ~a) -> index ~a, comp ~a"
                   op-name arg-type dvec-type index comp-sym)
        (make-semantic-extract-value
         :type           comp-sym
         :aggregate-node arg-node
         :index          index
         :source-location location)))))


(defun %mv-resolve-src-type (src-type)
  "Resolve a source storage-handle type to a canonical list.
   Handles type aliases, mangled symbols (e.g. TENSOR_INT_1_...),
   (vector ...) / (matrix ...) sugar, and already-canonical lists.
   Returns (CELL elem addr access) or (TENSOR elem N addr access align), or NIL."
  (labels ((fully-expand (x)
                "Recursively resolve alias or unmangle, then expand sugar."
                (let* ((r  (resolve-type-alias x))
                           (ex (cond
                                 ;; Already a canonical list
                                 ((consp r)
                                  (let ((h (symbol-name (first r))))
                                    (cond
                                      ((string-equal h "CELL")   r)
                                      ((string-equal h "TENSOR") r)
                                      ((or (string-equal h "VECTOR")
                                           (string-equal h "MATRIX"))
                                       (expand-storage-handle-type-specifier r))
                                      (t r))))
                                 ;; Symbol: try unmangle first (for mangled names like
                                 ;; TENSOR_INT_1_GLOBAL_READ-WRITE_COMPACT), then alias expand
                                 ((symbolp r)
                                  (let* ((unmangled (unmangle-template-struct-name r))
                                             ;; unmangle returns a list like (TENSOR INT 1 ...) or nil
                                             (unm-head  (and (consp unmangled)
                                                             (symbolp (first unmangled))
                                                             (symbol-name (first unmangled)))))
                                    (cond
                                      ;; Successfully unmangled to a TENSOR or CELL form
                                      ((and unm-head (string-equal unm-head "TENSOR"))
                                       ;; reconstruct canonical 6-tuple from unmangled args
                                       (expand-storage-handle-type-specifier unmangled))
                                      ((and unm-head (string-equal unm-head "CELL"))
                                       (expand-storage-handle-type-specifier unmangled))
                                      ;; Not a mangled name -- try normal expansion
                                      (t
                                       (let ((e (expand-storage-handle-type-specifier r)))
                                         (if (consp e) (fully-expand e) r))))))
                                 (t r))))
                  ex)))
    (let ((result (fully-expand src-type)))
      (when (consp result) result))))

;;;; Crisp - Lisp for Developing GPU Kernels
;;;; Copyright (c) 2025 Christopher Perkins
;;;;
;;;; Licensed under the Apache License v2.0 with LLVM Exceptions. See LICENSE file in the project root.
;;;; SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

(in-package :crisp.compiler)

;;; ---- migrated from overlays/crisp-compiler-overlay.lisp (endeavour 152) ----

(defun %vjp-via-tile-body-map (form)
  "The (map-elements! ACC #'FN) call in a via-tile BODY, or NIL.

   Returns (values ACC-SYM FN-FORM).  Looks only after the accum binding, which is the only
   place a fused epilogue can legally be — it does not search the whole form."
  (when (>= (length form) 7)
    (let ((binding (nth 5 form))
          (body    (nthcdr 6 form)))
      (when (and (consp binding) (= (length binding) 1) (symbolp (first binding)))
        (let ((hit (find-if (lambda (f)
                              (and (consp f)
                                   (%head-name-eq (first f) "MAP-ELEMENTS!")
                                   (= (length f) 3)
                                   (eq (second f) (first binding))))
                            body)))
          (when hit
            (values (second hit) (third hit))))))))


;;; ===================================================================
;;; SPECIALS DECLARED EARLY -- these three are LET-BOUND above their DEFVAR.
;;;
;;; Each of the variables below is bound with LET/LET* earlier in this file than
;;; the DEFVAR that declares it:
;;;
;;;     *ad-loop-vars*            bound line ~1274, defvar line ~4745
;;;     *record-param-field-adjs* bound line ~1770, defvar line ~3159
;;;     *ad-any-output-double*    bound line ~1819, defvar line ~3142
;;;
;;; DEFVAR proclaims a variable special when the COMPILER REACHES IT.  A binding
;;; that appears earlier in the same file is therefore compiled as a LEXICAL
;;; binding -- it creates a fresh local variable that shadows nothing, so the
;;; dynamic value never propagates and every reader elsewhere sees the global NIL.
;;;
;;; The bug this caused was invisible in day-to-day work and brutal in CI, because
;;; it depends on HOW THE FILE WAS COMPILED.  Compile it into an image that has
;;; already loaded a previous version (any incremental rebuild) and the DEFVARs
;;; have already run, the bindings compile as SPECIAL, and everything works.
;;; Compile it from a cleared FASL cache -- which is exactly what CI and
;;; scripts/run-on-pod.sh do -- and the bindings go lexical.  The same source then
;;; produces two different compilers, and the clean one is the broken one.
;;;
;;; Symptom when it bit (endeavour 149, on an H100 pod): 14 specs failed under
;;; --differentiate, 9 of them in 111-load-and-store-tile, with
;;;     Type mismatch! Expected FLOAT but inferred DOUBLE
;;; because *ad-any-output-double* read NIL inside %handle-value-let-backward, so
;;; a value-let's fresh adjoints were typed FLOAT while the surrounding chain --
;;; correctly promoted for a ULONG kernel -- was DOUBLE.
;;;
;;; Declaring them here fixes the class rather than the instance.  Anything else
;;; LET-bound above its DEFVAR in this file belongs in this list too.
;;;
;;; The last two are a milder case of the same file-order hazard: endeavour 149's
;;; replay state is SETF and READ by generate-backward-walk (~line 1866), well above
;;; the DEFVARs that declare it (~line 4700).  A free reference like that still
;;; compiles as a special access, so it works -- but it warns on every from-scratch
;;; compile, and warnings are precisely the noise the FLOAT/DOUBLE bug hid inside.
;;; Declaring them keeps a clean build quiet, and makes the file safe if anyone ever
;;; LET-binds them, which is the form that silently breaks.
;;; ===================================================================
(declaim (special *ad-loop-vars*
                  *record-param-field-adjs*
                  *ad-any-output-double*
                  *ad-replay-pending*
                  *ad-output-syms*))


;;;; ----------------------------------------------------------------------
;;;; Endeavour 223 -- BUG 189: adjoint types converted at the sub-function call boundary
;;;; See tests/spec/223-soa-vector-autodiff/soa-vector-autodiff.md.
;;;; ----------------------------------------------------------------------

(defun %189-scalar-adj-kind (type-spec)
  "BUG 189: :DOUBLE or :FLOAT when TYPE-SPEC is the scalar adjoint type double / float (any
   package -- crisp.compiler shadows both names), else NIL (a struct, tensor, or unknown type,
   which the boundary conversion leaves alone)."
  (when (and type-spec (symbolp type-spec))
    (cl:cond
      ((string-equal (symbol-name type-spec) "DOUBLE") :double)
      ((string-equal (symbol-name type-spec) "FLOAT") :float)
      (t nil))))

(defun %189-agreed-kind (kinds)
  "BUG 189: the one scalar adjoint kind shared by every element of KINDS (one per companion
   overload), or NIL when KINDS is empty, has a NIL, or disagrees."
  (and kinds
       (car kinds)
       (every (lambda (k) (eq k (car kinds))) (cdr kinds))
       (car kinds)))

(defun %189-companion-boundary-kinds (bkwd-fn n-seeds n-deltas)
  "BUG 189: the companion BKWD-FN's boundary types, read from its compiled signatures in
   *function-table*.  Returns (values SEED-KINDS DELTA-KINDS): for seed i the kind
   (%189-scalar-adj-kind) of its T_GRAD<i> parameter, for delta j that of its j-th return type
   -- each :DOUBLE / :FLOAT when every overload of BKWD-FN agrees, else NIL (convert nothing).
   An unregistered companion gives all NILs."
  (let ((sigs (and bkwd-fn (gethash bkwd-fn *function-table*))))
    (flet ((seed-kind (sig i)
             (let* ((want (format nil "T_GRAD~A" i))
                    (pd (find-if (lambda (p)
                                   (let ((nm (parameter-def-name p)))
                                     (and (symbolp nm) (string-equal (symbol-name nm) want))))
                                 (function-signature-parameters sig))))
               (and pd (%189-scalar-adj-kind (parameter-def-type pd)))))
           (delta-kind (sig j)
             (%189-scalar-adj-kind (nth j (function-signature-return-types sig)))))
      (values
       (loop for i from 0 below n-seeds
             collect (and sigs (%189-agreed-kind (mapcar (lambda (s) (seed-kind s i)) sigs))))
       (loop for j from 0 below n-deltas
             collect (and sigs (%189-agreed-kind (mapcar (lambda (s) (delta-kind s j)) sigs))))))))

(defun %189-caller-adj-double-p (arg)
  "BUG 189: T when the CALLER's adjoint of ARG is DOUBLE.  The kernel walk zeroes a kernel INPUT's
   adjoint at (or (%ad-promotes-to-double-p in-type) any-output-double) and every other adjoint at
   the chain type (%gbw-assemble-backward), and the sub-function walk zeroes all of them at its
   chain type.  So: the chain type (*ad-any-output-double*), or a kernel input param (from
   *195-ad-param-types*, bound by generate-backward-walk) whose own adjoint promotes to double."
  (let ((param (and (symbolp arg) (assoc arg *195-ad-param-types*))))
    (and (or *ad-any-output-double*
             (and param (%ad-promotes-to-double-p (cdr param))))
         t)))

(defun %189-seed-at-companion-kind (form kind)
  "BUG 189: the caller's seed FORM (an adjoint at the caller's chain type) as the companion's
   T_GRAD of KIND: (to-double FORM) for :DOUBLE under a FLOAT chain (an integer / double return),
   (to-float FORM) for :FLOAT under a DOUBLE chain, else FORM (incl. KIND NIL: unknown)."
  (cl:cond
    ((and (eq kind :double) (not *ad-any-output-double*))
     (log:debug "BUG 189: seed ~s widened to the companion's DOUBLE T_GRAD" form)
     `(to-double ,form))
    ((and (eq kind :float) *ad-any-output-double*)
     (log:debug "BUG 189: seed ~s narrowed to the companion's FLOAT T_GRAD" form)
     `(to-float ,form))
    (t form)))

(defun %189-delta-at-caller-type (delta kind arg)
  "BUG 189: the returned DELTA (of KIND per the companion's signatures) as it is accumulated into
   ARG's caller-side adjoint: (to-float DELTA) when KIND is :DOUBLE and that adjoint is FLOAT
   (set! does not narrow a (+ float double)), else DELTA."
  (cl:cond
    ((and (eq kind :double) (not (%189-caller-adj-double-p arg)))
     (log:debug "BUG 189: DOUBLE delta ~s for ~s narrowed to the caller's FLOAT adjoint" delta arg)
     `(to-float ,delta))
    (t delta)))

(defun %emit-sub-fn-backward (fn args bkwd-fn t-adj-forms n-fp pkg emit-fn local-adj-fn &optional (sym-prefix "BW"))
  "Emits the call to BKWD-FN and routes returned deltas / passed-through
   &out grad-tensors per the AD convention.

   - Scalar arg: one delta from multi-value return → accumulated into
     (local-adj arg).
   - Record/struct arg (looked up via *record-param-field-adjs*): N deltas
     in declaration order → accumulated into each per-field synth adj.
   - Endeavour 224: a struct arg with a shadow (*struct-kernel-param-shadows*): one delta per
     float leaf, in declaration order → each field's adjoint.
   - Tensor arg (identified via fn's :tensor-param-indices registry slot):
     pairs with an &out arg in the call.  The kernel's corresponding
     `<arg>_GRAD` is passed; the chain rule's atomic-add happens inside
     the sub-fn body.  No scalar delta to accumulate.

   BUG 189: the call boundary converts between the caller's adjoint chain and
   the companion's types, read from BKWD-FN's signatures
   (%189-companion-boundary-kinds): each seed is passed at its T_GRAD type
   (%189-seed-at-companion-kind) and a DOUBLE delta is narrowed into a FLOAT
   caller adjoint (%189-delta-at-caller-type).  A position the companion's
   overloads disagree on converts nothing, as before.

   The call is emitted whenever there's any accumulation OR any tensor
   arg (the tensor case writes via &out, not via accumulation, but the
   call itself still needs to happen)."
  (multiple-value-bind (seed-kinds delta-kinds)
      (%189-companion-boundary-kinds bkwd-fn (length t-adj-forms) n-fp)
   (let* ((info (and fn (gethash fn *differentiable-functions*)))
          (tensor-indices (and info (getf info :tensor-param-indices)))
          (has-tensor-args (consp tensor-indices))
          (t-adj-forms (loop for form in t-adj-forms
                             for kind in seed-kinds
                             collect (%189-seed-at-companion-kind form kind)))
          (deltas (loop for i from 0 below n-fp
                        collect (intern (format nil "%~A_D~a" sym-prefix i) pkg)))
          (accum-forms nil)
          (delta-idx 0))
     (log:debug "BUG 189: ~a backward call ~a: seed-kinds=~s delta-kinds=~s chain-double=~a"
                fn bkwd-fn seed-kinds delta-kinds *ad-any-output-double*)
     (dolist (arg args)
       (cond
        ;; Record arg with per-field adjs: distribute the next N deltas
        ;; across the arg's fields in declaration order (alist iteration).
        ((and (symbolp arg)
              *record-param-field-adjs*
              (gethash arg *record-param-field-adjs*))
          (let ((field-alist (gethash arg *record-param-field-adjs*)))
            (loop for (field-name-str . field-adj-sym) in field-alist
                    when (< delta-idx n-fp)
                  do (push `(set! ,field-adj-sym
                                  (+ ,field-adj-sym ,(nth delta-idx deltas)))
                           accum-forms)
                    (incf delta-idx))))
        ;; Endeavour 224: a struct arg with a shadow (*struct-kernel-param-shadows*: a struct
        ;; kernel parameter, or an element copy of a vector of structs): the companion returns one
        ;; delta per float leaf, in declaration order -- distribute them over the shadow's field
        ;; adjoints.  Before, ONE delta went into a scalar <arg>_adj nothing read, and the others
        ;; were dropped: a struct passed to a sub-function got a zero gradient.
        ((and (symbolp arg)
              *struct-kernel-param-shadows*
              (gethash arg *struct-kernel-param-shadows*))
          (let ((leaves (%224-shadow-leaf-adjs (gethash arg *struct-kernel-param-shadows*))))
            (log:debug "224: struct arg ~s of ~s: deltas ~d.. over field adjoints ~s" arg fn delta-idx leaves)
            (dolist (leaf leaves)
              (when (< delta-idx n-fp)
                (push `(set! ,leaf (+ ,leaf ,(nth delta-idx deltas))) accum-forms)
                (incf delta-idx)))))
        ;; Scalar symbol arg: single delta accumulation, converted to the
        ;; caller's adjoint type at the boundary (BUG 189).
        ((symbolp arg)
          (when (< delta-idx n-fp)
                (push `(set! ,(funcall local-adj-fn arg)
                             (+ ,(funcall local-adj-fn arg)
                                ,(%189-delta-at-caller-type (nth delta-idx deltas)
                                                            (nth delta-idx delta-kinds)
                                                            arg)))
                      accum-forms)
                (incf delta-idx)))
        (t nil)))
     (setf accum-forms (nreverse accum-forms))
     (cond
      ;; Tensor-arg case: emit the call with grad-tensors appended.
      ;; The grad-tensor for each tensor arg is the kernel-side `<arg>_GRAD`
      ;; symbol (convention used at the kernel level for grad-out cells).
      ;; `&out` appears in the signature, not the call form.
      (has-tensor-args
        (let* ((grad-args
                (loop for i in tensor-indices
                      for arg = (nth i args)
                        when (symbolp arg)
                      collect (intern (format nil "~A_GRAD" (symbol-name arg))
                                      (symbol-package arg))))
               (call-form `(,bkwd-fn ,@args ,@t-adj-forms ,@grad-args)))
          (cond
           ;; Has scalar deltas too: multi-value bind, then accumulate, plus call.
           ((or accum-forms (> n-fp 0))
             (funcall emit-fn
               `(let (,@(mapcar (lambda (d) `(,d ,(%ad-zero *ad-any-output-double*))) deltas))
                  (let (,(append deltas (list call-form)))
                    ,@accum-forms))))
           ;; Tensor-only: just emit the call as a statement.
           (t (funcall emit-fn call-form)))))
      ;; No tensors, has scalar accumulations: existing multi-value-bind path.
      (accum-forms
        (funcall emit-fn
          `(let (,@(mapcar (lambda (d) `(,d ,(%ad-zero *ad-any-output-double*))) deltas))
             (let (,(append deltas (list `(,bkwd-fn ,@args ,@t-adj-forms))))
               ,@accum-forms))))
      (t nil)))))


(defvar *ffi-baseptr-src* nil
  "Endeavor 123 (FFI-AD) backward-walk dynamic map: pointer-temp-sym -> source
   storage sym, built from (temp (base-ptr~ src)) ANF bindings. Lets
   %emit-foreign-backward route a foreign pointer argument's gradient SHADOW to
   the source storage's grad cell, <src>_GRAD. Bound in generate-backward-walk.")

(defun %emit-foreign-backward (fn args t-adj-forms pkg emit-fn local-adj-fn)
  "Endeavor 123 (FFI-AD): emits the user-supplied VJP call for foreign function
   FN. Call shape mirrors the mechanically-derived VJP signature:

       (BKWD  primals...  seeds...  shadows...)

     - primals = ARGS (the original forward args, in order)
     - seeds   = T-ADJ-FORMS (adjoints of the active returns; empty for => nil)
     - shadows = (base-ptr~ <src>_GRAD) for each c-pointer/voidp param, where
                 <src> is the storage the forward pointer came from via
                 (base-ptr~ <src>), resolved through *ffi-baseptr-src*.

   The VJP returns one delta per ACTIVE SCALAR input (float/int), in forward
   order; each is accumulated into that input arg's local adjoint. Pointer-input
   gradients are written through the shadow pointers by the VJP body, not
   returned. Handles and other passive params get nothing."
  (let* ((info (gethash fn *differentiable-functions*))
         (bkwd (getf info :bkwd-name))
         (ptr-indices (getf info :pointer-param-indices))
         (scalar-indices (getf info :active-scalar-indices))
         (base-ptr-sym (or (find-symbol "BASE-PTR~" (find-package :crisp-language))
                           (intern "BASE-PTR~" (find-package :crisp-language))))
         (shadow-args
          (loop for i in ptr-indices
                for arg = (nth i args)
                for src = (and (symbolp arg) (gethash arg *ffi-baseptr-src*))
                collect (if src
                            (list base-ptr-sym
                                  (intern (format nil "~A_GRAD" (symbol-name src))
                                          (symbol-package src)))
                            (error "FFI-AD: cannot route a gradient shadow for pointer argument ~A of foreign function ~A inside a differentiable kernel. FFI pointer arguments must be produced by (base-ptr~~ <storage>) so the shadow can target <storage>_GRAD." arg fn))))
         (call-form `(,bkwd ,@args ,@t-adj-forms ,@shadow-args))
         (n-fp (length scalar-indices))
         (deltas (loop for i from 0 below n-fp
                       collect (intern (format nil "%FBW_D~a" i) pkg))))
    (if (zerop n-fp)
        ;; No active scalar inputs (e.g. all-pointer / void-return): the shadow
        ;; writes are the whole backward effect; emit the call as a statement.
        (funcall emit-fn call-form)
        ;; Bind the returned deltas, then accumulate each into its active scalar
        ;; argument's adjoint (skipping pointer/handle args by index).
        (let ((accum (loop for d in deltas
                           for idx in scalar-indices
                           for arg = (nth idx args)
                             when (symbolp arg)
                           collect `(set! ,(funcall local-adj-fn arg)
                                          (+ ,(funcall local-adj-fn arg) ,d)))))
          (funcall emit-fn
            `(let (,@(mapcar (lambda (d) `(,d ,(%ad-zero *ad-any-output-double*))) deltas))
               (let (,(append deltas (list call-form)))
                 ,@accum)))))))



(defun %crisp-float-tensor-type-p (type-spec)
  "Returns T if TYPE-SPEC resolves to a tensor/vector/matrix whose element type
   is a float type (float, double, etc.).  Non-float tensors (e.g. vector long)
   are not differentiable and should not receive gradient parameters."
  (let ((canonical (canonicalize-type-specifier type-spec)))
    (and (consp canonical)
         (string-equal (symbol-name (first canonical)) "TENSOR")
         (%crisp-float-type-p (second canonical)))))


(defun %ensure-tensor-read-write (type-spec)
  "For backwards compatibility: returns the canonical 6-tuple unchanged.
   Access was removed; tensors are always read-write."
  type-spec)


(defun %strip-accessor-tildes (accessor)
  "Strips trailing tilde, and leading tilde if present, from an accessor
   name string.  X~ → X, ~X~ → X."
  (let* ((no-trail (subseq accessor 0 (1- (length accessor)))))
    (if (and (> (length no-trail) 0)
             (cl:char= (cl:char no-trail 0) #\~))
        (subseq no-trail 1)
        no-trail)))


(defvar *ad-barrier-ring-syms* nil
  "Symbols bound by make-async-barrier / make-async-barrier-ring in the kernel being
   differentiated.  Bound by generate-backward-walk.")

(defun %ad-view-constructor-p (form)
  "T when FORM is a pure VIEW constructor over a base storage handle.

   All of these take the BASE first and carry only address arithmetic afterwards — strides,
   offsets, a ring slot index — which is what makes 138's rule apply uniformly to them:
   THE ADJOINT OF A VIEW IS THE SAME VIEW OF THE ADJOINT.  A view owns no storage, so it has
   no adjoint of its own to allocate; its gradient is its base's gradient, seen through the
   same arithmetic."
  (and (consp form) (symbolp (car form))
       (member (symbol-name (car form))
               '("RING-GET" "MAKE-MATRIX" "MAKE-VECTOR" "MAKE-TENSOR" "MAKE-CELL")
               :test #'string=)))

(defun %ad-collect-view-aliases (flat-anf)
  "Alist SYM -> VIEW-FORM for every symbol bound to a pure view constructor.

   Two distinct populations, both needed:
     - ANF TEMPS that ANF hoisted a view into, e.g. `(%ANF-T-3 (RING-GET TILES 0))`, so
       accessors can see through the hoist (139/02).
     - USER BINDINGS that reinterpret a parameter, e.g.
       `(C (make-matrix C0 float 16 8 :strides '(16 1)))` (135/09), so the adjoint namer
       resolves C to a view of C0's gradient rather than inventing an unbacked C_ADJ."
  (let ((acc nil))
    (%mma-ad-walk-forms
     flat-anf
     (lambda (form)
       (when (and (= (length form) 2) (symbolp (first form)) (first form)
                  (%ad-view-constructor-p (second form))
                  (not (assoc (first form) acc)))
         (push (cons (first form) (second form)) acc))))
    acc))

(defun %ad-collect-barrier-ring-syms (flat-anf)
  "The symbols in FLAT-ANF bound to a BARRIER (ring) constructor.

   Needed because `ring-get` means two different things depending on what it indexes, and the
   walk cannot tell them apart from the call alone."
  (let ((acc nil))
    (%mma-ad-walk-forms
     flat-anf
     (lambda (form)
       (when (and (= (length form) 2) (symbolp (first form))
                  (consp (second form)) (symbolp (first (second form)))
                  (member (symbol-name (first (second form)))
                          '("MAKE-ASYNC-BARRIER" "MAKE-ASYNC-BARRIER-RING")
                          :test #'string=))
         (pushnew (first form) acc))))
    acc))

(defun %ad-inert-ring-get-p (expr)
  "T when EXPR is `(ring-get R i)` and R is a BARRIER ring.

   RING-GET MUST NOT BE DECLARED INERT AS AN OPERATOR.  It means two different things:

     (ring-get BARRIER-RING i) -> a barrier.  Carries ordering, not value; gradient is
                                  exactly zero, same footing as make-async-barrier itself.
     (ring-get TILE-RING i)    -> a VIEW of slot i.  Its adjoint is slot i of the adjoint
                                  ring, and the engine already relies on that in
                                  %ad-tile-base / %tlc-bwd-adj-name.

   Declaring the operator inert would silently zero the gradient of every ring-staged tile —
   the exact failure mode endeavour 146 Gap 2 removed for rem/mod.  So the distinction is made
   from the RING's constructor, which *ad-barrier-ring-syms* records."
  (and (consp expr) (symbolp (car expr))
       (string-equal (symbol-name (car expr)) "RING-GET")
       (symbolp (second expr))
       (member (second expr) *ad-barrier-ring-syms*)))

(defun %ad-rem-or-mod-form-p (expr)
  "T when EXPR is a two-argument (rem a b) or (mod a b) call.
   Matched by symbol-NAME so it holds whichever package the kernel's reader interned
   the operator into."
  (and (consp expr) (symbolp (car expr))
       (member (symbol-name (car expr)) '("REM" "MOD") :test #'string=)
       (= (length expr) 3)))

(defun %ad-widening-conversion-form-p (expr)
  "T when EXPR is a conversion to a FLOAT type — `(to-float x)`, `(to-double x)`,
   `(to-half x)`, `(to-bfloat16 x)`.

   The asymmetry with the INTEGER conversions is mathematical, not arbitrary, and worth
   stating because the two look alike:

     int -> float   is the IDENTITY on value.  d/dx = 1, so the adjoint passes straight
                    through.  That is this predicate.
     float -> int   TRUNCATES.  It is a step function, so d/dx = 0 almost everywhere, and
                    treating it as gradient-inert is CORRECT rather than a convenience —
                    which is why %backward-skip-fn-p-145p1's TO-<int-type> suffix rule is
                    sound where an operator-level claim about, say, rem would not have been."
  (and (consp expr) (symbolp (car expr))
       (member (symbol-name (car expr))
               '("TO-FLOAT" "TO-DOUBLE" "TO-HALF" "TO-BFLOAT16")
               :test #'string=)
       (= (length expr) 2)))

(defun %ad-handle-widening-conversion-backward (v expr emit-fn local-adj-fn)
  "Backward rule for a float-widening conversion: d/dx = 1, so `x_adj += v_adj`.

   Endeavor 146: before this, `to-float` had no rule at all and reported
   `Function TO-FLOAT is not differentiable` — which 132/08 carried as a skip reason
   describing it, correctly, as a gap the engine simply lacked rather than an MMA limit.

   The `symbolp` guard matches the other math rules: a literal operand has no adjoint to
   update.  Note that when the argument is itself gradient-inert — a shape query, as in
   132/08's `(to-float M)` where M comes from outer-dimensions — the adjoint flows into
   something the walk already skips, and the result is a correct zero reached by the
   analysis rather than asserted by a special case."
  (flet ((local-adj (x) (funcall local-adj-fn x))
         (emit (x) (funcall emit-fn x)))
    (let ((a (cadr expr)))
      (when (symbolp a)
        (emit `(set! ,(local-adj a) (+ ,(local-adj a) ,(local-adj v)))))
      t)))

(defun %ad-handle-rem-backward (v expr emit-fn local-adj-fn)
  "Backward rule for (rem a b) / (mod a b) — endeavor 146 Gap 2.

       rem(a,b) = a - b*q,  q = trunc(a/b)
       d/da = 1                    ->  a_adj += v_adj
       d/db = -q = -((a - v)/b)    ->  b_adj += -((a-v)/b) * v_adj

   q is reconstructed from the already-bound result V rather than recomputed, which keeps
   this EXACT for integers: a - v is exactly b*q, so the division cannot truncate away
   anything.  Crisp does mathematically accurate derivatives for integer types too; the
   result being trivially zero downstream is the activeness analysis's conclusion to draw,
   not this rule's assumption to make.

   MOD shares the formula — it differs from REM only in taking floor rather than trunc for
   negative operands, and q = (a - v)/b holds for either.

   d/da = 1 holds almost everywhere: rem is piecewise linear with slope 1, discontinuous at
   multiples of b.  That is the same a.e. footing abs() already stands on.

   Mirrors the shape of the '/' rule below, including the `symbolp` guards — a literal
   operand has no adjoint to update, which is why the overwhelmingly common `(rem li 8)`
   emits only the d/da term.

   Before this, rem/mod sat in %backward-skip-fn-p and contributed zero gradient ALWAYS.
   See that function's docstring for why an entry there was the wrong shape of fix."
  (flet ((local-adj (x) (funcall local-adj-fn x))
         (emit (x) (funcall emit-fn x)))
    (let* ((a (cadr expr)) (b (caddr expr)) (v-adj (local-adj v)))
      (when (symbolp a)
        (emit `(set! ,(local-adj a) (+ ,(local-adj a) ,v-adj))))
      (when (symbolp b)
        (emit `(set! ,(local-adj b)
                     (+ ,(local-adj b)
                        (* (* -1.0 (/ (- ,a ,v) ,b)) ,v-adj)))))
      t)))

(defun %handle-math-and-trig-backward (v expr emit-fn local-adj-fn adjoint-map)
  "Handles mathematical operations (+, -, *, /) and trigonometric functions (sin, cos).
   BUG 197 (endeavour 224): unary (- a) has its own rule, d/da = -1."
  (flet ((local-adj (x) (funcall local-adj-fn x))
         (emit (x) (funcall emit-fn x)))
    (cond
     ((eq (car expr) '+)
       (let ((a (cadr expr)) (b (caddr expr)))
         (when (symbolp a) (emit `(set! ,(local-adj a) (+ ,(local-adj a) ,(local-adj v)))))
         ;; BUG 197: a unary (+ a) has no b -- and NIL is a SYMBOL, so it minted nil_adj.
         (when (and b (symbolp b)) (emit `(set! ,(local-adj b) (+ ,(local-adj b) ,(local-adj v)))))
         t))
     ;; BUG 197: unary minus, (- a): d/da = -1.  It used to take the binary branch with b = NIL
     ;; (a symbol): a got +v_adj -- the WRONG SIGN -- and a phantom nil_adj got -v_adj.
     ((and (eq (car expr) '-) (null (cddr expr)))
       (let ((a (cadr expr)) (v-adj (local-adj v)))
         (when (symbolp a) (emit `(set! ,(local-adj a) (+ ,(local-adj a) (* -1.0 ,v-adj)))))
         t))
     ((eq (car expr) '-)
       (let* ((a (cadr expr)) (b (caddr expr)) (v-adj (local-adj v)))
         (when (symbolp a) (emit `(set! ,(local-adj a) (+ ,(local-adj a) ,v-adj))))
         (when (and b (symbolp b)) (emit `(set! ,(local-adj b) (+ ,(local-adj b) (* -1.0 ,v-adj)))))
         t))
     ((eq (car expr) '*)
       (let* ((a (cadr expr)) (b (caddr expr)) (v-adj (local-adj v)))
         (when (symbolp a) (emit `(set! ,(local-adj a) (+ ,(local-adj a) (* ,b ,v-adj)))))
         (when (symbolp b) (emit `(set! ,(local-adj b) (+ ,(local-adj b) (* ,a ,v-adj)))))
         t))
     ((eq (car expr) '/)
       (let* ((a (cadr expr)) (b (caddr expr)) (v-adj (local-adj v)))
         (when (symbolp a) (emit `(set! ,(local-adj a) (+ ,(local-adj a) (* (/ 1.0 ,b) ,v-adj)))))
         (when (symbolp b) (emit `(set! ,(local-adj b) (+ ,(local-adj b) (* (* -1.0 (/ ,a (* ,b ,b))) ,v-adj)))))
         t))
     ((eq (car expr) 'sin)
       (let* ((a (cadr expr)) (v-adj (local-adj v)))
         (when (symbolp a)
               (let* ((a-adj (local-adj a))
                      (cos-a (intern (format nil "~a_COS" (symbol-name a)) (symbol-package a))))
                 (setf (gethash cos-a adjoint-map) cos-a)
                 (emit `(set! ,cos-a (cos ,a)))
                 (emit `(set! ,a-adj (+ ,a-adj (* ,cos-a ,v-adj)))))
               t)))
     ((eq (car expr) 'cos)
       (let* ((a (cadr expr)) (v-adj (local-adj v)))
         (when (symbolp a)
               (let* ((a-adj (local-adj a))
                      (sin-a (intern (format nil "~a_SIN" (symbol-name a)) (symbol-package a))))
                 (setf (gethash sin-a adjoint-map) sin-a)
                 (emit `(set! ,sin-a (sin ,a)))
                 (emit `(set! ,a-adj (+ ,a-adj (* (* ,sin-a -1.0) ,v-adj)))))
               t)))
     ;; Endeavor 128: transcendental derivatives. The derivative sub-expressions are
     ;; plain forward ops in the backward kernel (recomputed from the primal input),
     ;; not re-differentiated. asin/acos use pow(1-a^2, -0.5) rather than a sqrt op,
     ;; which isn't wired.
     ((eq (car expr) 'exp)   ; d/da exp(a) = exp(a)
       (let* ((a (cadr expr)) (v-adj (local-adj v)))
         (when (symbolp a)
               (emit `(set! ,(local-adj a) (+ ,(local-adj a) (* (exp ,a) ,v-adj)))))
         t))
     ((eq (car expr) 'log)   ; d/da log(a) = 1/a
       (let* ((a (cadr expr)) (v-adj (local-adj v)))
         (when (symbolp a)
               (emit `(set! ,(local-adj a) (+ ,(local-adj a) (* (/ 1.0 ,a) ,v-adj)))))
         t))
     ((eq (car expr) 'log2)  ; d/da log2(a) = 1/(a*ln2) = log2(e)/a
       (let* ((a (cadr expr)) (v-adj (local-adj v)))
         (when (symbolp a)
               (emit `(set! ,(local-adj a) (+ ,(local-adj a) (* (/ 1.4426950408889634 ,a) ,v-adj)))))
         t))
     ((eq (car expr) 'tan)   ; d/da tan(a) = 1 + tan^2(a)
       (let* ((a (cadr expr)) (v-adj (local-adj v)))
         (when (symbolp a)
               (emit `(set! ,(local-adj a) (+ ,(local-adj a) (* (+ 1.0 (* (tan ,a) (tan ,a))) ,v-adj)))))
         t))
     ((eq (car expr) 'asin)  ; d/da asin(a) = 1/sqrt(1-a^2) = (1-a^2)^-0.5
       (let* ((a (cadr expr)) (v-adj (local-adj v)))
         (when (symbolp a)
               (emit `(set! ,(local-adj a) (+ ,(local-adj a) (* (pow (- 1.0 (* ,a ,a)) -0.5) ,v-adj)))))
         t))
     ((eq (car expr) 'acos)  ; d/da acos(a) = -1/sqrt(1-a^2)
       (let* ((a (cadr expr)) (v-adj (local-adj v)))
         (when (symbolp a)
               (emit `(set! ,(local-adj a) (+ ,(local-adj a) (* (* -1.0 (pow (- 1.0 (* ,a ,a)) -0.5)) ,v-adj)))))
         t))
     ((eq (car expr) 'atan)  ; d/da atan(a) = 1/(1+a^2)
       (let* ((a (cadr expr)) (v-adj (local-adj v)))
         (when (symbolp a)
               (emit `(set! ,(local-adj a) (+ ,(local-adj a) (* (/ 1.0 (+ 1.0 (* ,a ,a))) ,v-adj)))))
         t))
     ((eq (car expr) 'pow)   ; v = a^b: d/da = b*a^(b-1); d/db = a^b*log(a)
       (let* ((a (cadr expr)) (b (caddr expr)) (v-adj (local-adj v)))
         (when (symbolp a)
               (emit `(set! ,(local-adj a) (+ ,(local-adj a) (* (* ,b (pow ,a (- ,b 1.0))) ,v-adj)))))
         (when (symbolp b)
               (emit `(set! ,(local-adj b) (+ ,(local-adj b) (* (* (pow ,a ,b) (log ,a)) ,v-adj)))))
         t))
     ((eq (car expr) 'atan2) ; v = atan2(y,x): d/dy = x/(x^2+y^2); d/dx = -y/(x^2+y^2)
       (let* ((y (cadr expr)) (x (caddr expr)) (v-adj (local-adj v)))
         (when (symbolp y)
               (emit `(set! ,(local-adj y) (+ ,(local-adj y) (* (/ ,x (+ (* ,x ,x) (* ,y ,y))) ,v-adj)))))
         (when (symbolp x)
               (emit `(set! ,(local-adj x) (+ ,(local-adj x) (* (/ (* -1.0 ,y) (+ (* ,x ,x) (* ,y ,y))) ,v-adj)))))
         t))
     (t nil))))

(defvar *ad-view-alias-map* nil
  "Alist TEMP -> VIEW-FORM for ANF temps bound to a pure view selector, currently
   `(ring-get R i)`.  Bound by generate-backward-walk.

   ANF hoists a view out of its enclosing expression:

       (LET ((%ANF-T-3 (RING-GET TILES 0)) (%ANF-T-4 (~ %ANF-T-3 0)))
         (SET! (~ C 0) %ANF-T-4))

   so the accessor's source is a TEMP rather than the view the engine was taught about in
   endeavour 138.  This map lets the accessor see through it.")

(defun %ad-resolve-view-alias (sym)
  "SYM's view form if it is an ANF temp bound to one, else NIL."
  (and (symbolp sym) (cdr (assoc sym *ad-view-alias-map*))))

(defun %ad-view-adjoint (view)
  "The adjoint of a pure view is THE SAME VIEW OF THE ADJOINT — endeavour 138's rule.
   `(ring-get TILES 0)` -> `(ring-get TILES_ADJ 0)`.

   Holds because ring-get is address arithmetic with no side effects, so slot i of the
   adjoint ring IS the adjoint of slot i.  Recurses so a view of a view still works."
  (if (and (consp view) (symbolp (car view))
           (string-equal (symbol-name (car view)) "RING-GET"))
      (let ((base (second view)))
        (list (car view)
              (if (symbolp base)
                  (intern (format nil "~A_ADJ" (symbol-name base)) (symbol-package base))
                  (%ad-view-adjoint base))
              (third view)))
      view))

;;;; ----------------------------------------------------------------------
;;;; Endeavour 223 -- member views: (m~ sv) bound in a let is rewritten to member reads before the walk
;;;; See tests/spec/223-soa-vector-autodiff/soa-vector-autodiff.md.
;;;; ----------------------------------------------------------------------

(defun %223-soa-view-candidates (body soa-params)
  "Endeavour 223: (SYM ACC SV) for every 2-element LET binding (SYM (ACC SV)) in BODY where SV is a
   soa-vector parameter (SOA-PARAMS: alist SV -> struct name) and ACC is m~ for a member m of its
   struct -- i.e. SYM is bound to a member VIEW (222 D2).  Only LET binding lists are looked at, so a
   call (f (m~ sv)) is not mistaken for a binding."
  (let ((found nil))
    (labels ((walk (x)
               (when (consp x)
                 (when (and (symbolp (car x)) (car x)
                            (string= (symbol-name (car x)) "LET")
                            (consp (cdr x)) (listp (cadr x)))
                   (dolist (b (cadr x))
                     (when (and (consp b) (consp (cdr b)) (null (cddr b))
                                (symbolp (first b)) (first b)
                                (consp (second b)) (consp (cdr (second b))) (null (cddr (second b)))
                                (symbolp (first (second b))) (symbolp (second (second b))))
                       (let* ((acc (first (second b)))
                              (sv (second (second b)))
                              (struct (cdr (assoc sv soa-params)))
                              (aname (symbol-name acc)))
                         (when (and struct
                                    (> (length aname) 1)
                                    (cl:char= (cl:char aname (1- (length aname))) #\~)
                                    (%soa-find-member struct (make-symbol (subseq aname 0 (1- (length aname))))))
                           (push (list (first b) acc sv) found))))))
                 (loop for y on x do (walk (car y))))))
      (walk body))
    (nreverse found)))

(defun %223-count-car (sym form)
  "Endeavour 223: how many conses in FORM have SYM as their CAR -- a binding (SYM ..), a loop
   variable list (SYM), a call (SYM ..).  Used to prove a view symbol is bound exactly once."
  (if (consp form)
      (+ (if (eq (car form) sym) 1 0)
         (loop for y on form sum (%223-count-car sym (car y))))
      0))

(defun %223-set!-target-p (sym form)
  "Endeavour 223: T when FORM contains (set! SYM ..) -- a view symbol that is reassigned."
  (and (consp form)
       (or (and (symbolp (car form)) (car form)
                (string= (symbol-name (car form)) "SET!")
                (consp (cdr form)) (eq (second form) sym))
           (loop for y on form thereis (%223-set!-target-p sym (car y))))))

(defun %223-rewrite-view-accesses (form alias-ht)
  "Endeavour 223: FORM with every (~ VIEW i), VIEW a key of ALIAS-HT -> (ACC SV), replaced by
   (ACC SV i).  Reads and set! places alike: (set! (~ ws i) v) becomes (set! (w~ out i) v)."
  (cl:cond
    ((atom form) form)
    ((and (symbolp (car form)) (car form)
          (string= (symbol-name (car form)) "~")
          (consp (cdr form)) (symbolp (second form))
          (consp (cddr form)) (null (cdddr form))
          (gethash (second form) alias-ht))
     (destructuring-bind (acc sv) (gethash (second form) alias-ht)
       (list acc sv (%223-rewrite-view-accesses (third form) alias-ht))))
    (t
     (let ((head nil) (tail nil))
       (loop for y on form
             do (let ((cell (list (%223-rewrite-view-accesses (car y) alias-ht))))
                  (if tail (setf (cdr tail) cell) (setf head cell))
                  (setf tail cell))
             finally (when (and tail (cdr (last form))) (setf (cdr tail) (cdr (last form)))))
       head))))

(defun %223-canonicalize-soa-member-views (body params types)
  "Endeavour 223: the backward pass's BODY with soa member VIEWS turned back into member accesses
   (%224-canonicalize-member-views-core, the src function renamed).
   Endeavour 224: AoS member views too, and then %224-refuse-whole-struct-element-access -- this is
   the last canonicalization before ANF, so whatever whole struct element access is left is real."
  (%224-refuse-whole-struct-element-access
   (%224-canonicalize-member-views-core body params types)
   params types))

;;;; ----------------------------------------------------------------------
;;;; Endeavour 223 -- get-struct on a soa-vector, rewritten to member reads before the walk
;;;; See tests/spec/223-soa-vector-autodiff/soa-vector-autodiff.md.
;;;; ----------------------------------------------------------------------

(defun %223-get-struct-candidates (body soa-inputs)
  "Endeavour 223: (BINDING S SV IDX LET-FORM) for every 2-element LET binding (S (get-struct SV IDX))
   in BODY with SV a soa-vector INPUT (SOA-INPUTS: alist SV -> struct name) and IDX a symbol or an
   integer literal.  BINDING is the binding cons itself and LET-FORM the enclosing LET, both by
   identity, so the rewrite can drop exactly that binding.
   Endeavour 224: (S (~ AV IDX)), an element copy of a vector of structs (AoS) input, too."
  (let ((found nil))
    (labels ((walk (x)
               (when (consp x)
                 (when (and (symbolp (car x)) (car x)
                            (string= (symbol-name (car x)) "LET")
                            (consp (cdr x)) (listp (cadr x)))
                   (dolist (b (cadr x))
                     (when (and (consp b) (consp (cdr b)) (null (cddr b))
                                (symbolp (first b)) (first b)
                                (consp (second b))
                                (symbolp (first (second b))) (first (second b))
                                (member (symbol-name (first (second b))) '("GET-STRUCT" "~") :test #'string=)
                                (= (length (second b)) 3))
                       (let ((sv (second (second b)))
                             (idx (third (second b))))
                         (when (and (symbolp sv) (assoc sv soa-inputs)
                                    (or (integerp idx) (and (symbolp idx) idx)))
                           (push (list b (first b) sv idx x) found))))))
                 (loop for y on x do (walk (car y))))))
      (walk body))
    (nreverse found)))

(defun %223-member-accessor-of-p (form s struct)
  "Endeavour 223: the accessor m~ when FORM is (m~ S) with m a member of STRUCT, else NIL."
  (and (consp form) (consp (cdr form)) (null (cddr form))
       (eq (second form) s)
       (symbolp (car form)) (car form)
       (let ((aname (symbol-name (car form))))
         (and (> (length aname) 1)
              (cl:char= (cl:char aname (1- (length aname))) #\~)
              (%soa-find-member struct (make-symbol (subseq aname 0 (1- (length aname)))))
              (car form)))))

(defun %223-only-member-reads-p (s struct binding body)
  "Endeavour 223: T when every occurrence of S in BODY, apart from its BINDING (by identity), is a
   member READ (m~ S) -- never the place of a set!, never an argument to anything else, never
   bare.  Only then is (m~ S) interchangeable with (m~ SV IDX)."
  (labels ((ok (x)
             (cl:cond
               ((eq x s) nil)
               ((atom x) t)
               ((eq x binding) t)
               ((%223-member-accessor-of-p x s struct) t)
               ((and (symbolp (car x)) (car x) (string= (symbol-name (car x)) "SET!")
                     (consp (cdr x)) (%223-member-accessor-of-p (second x) s struct))
                nil)
               (t (loop for y on x
                        always (and (ok (car y))
                                    (or (listp (cdr y)) (not (eq (cdr y) s)))))))))
    (ok body)))

(defun %223-rewrite-get-struct (form alias-ht drop-bindings)
  "Endeavour 223: FORM with every (m~ S), S a key of ALIAS-HT -> (SV IDX), replaced by (m~ SV IDX),
   and every binding cons in DROP-BINDINGS (by identity) removed from its LET."
  (cl:cond
    ((atom form) form)
    ((and (consp (cdr form)) (null (cddr form)) (symbolp (second form))
          (gethash (second form) alias-ht)
          (symbolp (car form)) (car form))
     (destructuring-bind (sv idx) (gethash (second form) alias-ht)
       (list (car form) sv idx)))
    ((and (symbolp (car form)) (car form) (string= (symbol-name (car form)) "LET")
          (consp (cdr form)) (listp (cadr form))
          (some (lambda (b) (member b drop-bindings :test #'eq)) (cadr form)))
     (list* (car form)
            (loop for b in (cadr form)
                  unless (member b drop-bindings :test #'eq)
                    collect (%223-rewrite-get-struct b alias-ht drop-bindings))
            (mapcar (lambda (f) (%223-rewrite-get-struct f alias-ht drop-bindings)) (cddr form))))
    (t
     (let ((head nil) (tail nil))
       (loop for y on form
             do (let ((cell (list (%223-rewrite-get-struct (car y) alias-ht drop-bindings))))
                  (if tail (setf (cdr tail) cell) (setf head cell))
                  (setf tail cell))
             finally (when (and tail (cdr (last form))) (setf (cdr tail) (cdr (last form)))))
       head))))

(defun %223-canonicalize-soa-get-struct (body inputs input-types)
  "Endeavour 223: the backward pass's BODY with get-struct copies of a soa-vector INPUT turned
   into member reads:
       (let (.. (s (get-struct sv i)) ..) .. (x~ s) ..)   ->   (let (..) .. (x~ sv i) ..)
   so gap 2a's member-read rule (atomic-add! into (x~ sv_GRAD i)) applies.  Sound because sv is an
   INPUT -- read-only under --differentiate -- so the copy can never go stale.  Conservative, and
   otherwise a no-op that leaves the honest 'GET-STRUCT is not differentiable' refusal in place:
   s is the car of exactly one cons (its binding), never set!, and used ONLY as (m~ s); sv is never
   rebound; IDX is an integer or a symbol that is bound at most once and never set!; dropping the
   binding must not empty its LET.
   Endeavour 224: an element copy (s (~ av i)) of a vector of structs (AoS) input too -> (m~ av i)."
  (let ((soa-inputs (loop for p in inputs
                          for ty in input-types
                          for parts = (and p (symbolp p) (or (%soa-vector-parts ty) (%224-aos-parts ty)))
                          when parts collect (cons p (first parts)))))
    (if (null soa-inputs)
        body
        (let ((alias-ht (make-hash-table :test 'eq))
              (drop nil))
          (dolist (c (%223-get-struct-candidates body soa-inputs))
            (destructuring-bind (binding s sv idx let-form) c
              (let ((struct (cdr (assoc sv soa-inputs))))
                (cl:cond
                  ((/= 1 (%223-count-car s body))
                   (log:debug "223: get-struct ~s: bound or used as a car more than once -- not rewritten" s))
                  ((%223-set!-target-p s body)
                   (log:debug "223: get-struct ~s: set! -- not rewritten" s))
                  ((/= 0 (%223-count-car sv body))
                   (log:debug "223: get-struct ~s: ~s rebound -- not rewritten" s sv))
                  ((and (symbolp idx) (or (> (%223-count-car idx body) 1) (%223-set!-target-p idx body)))
                   (log:debug "223: get-struct ~s: index ~s rebound or set! -- not rewritten" s idx))
                  ((null (remove binding (cadr let-form) :test #'eq))
                   (log:debug "223: get-struct ~s: its LET would be left with no bindings -- not rewritten" s))
                  ((not (%223-only-member-reads-p s struct binding body))
                   (log:debug "223: get-struct ~s: used other than as (m~~ ~s) -- not rewritten" s s))
                  (t
                   (log:debug "223: get-struct ~s = (get-struct ~s ~s): (m~~ ~s) -> (m~~ ~s ~s)" s sv idx s sv idx)
                   (setf (gethash s alias-ht) (list sv idx))
                   (push binding drop))))))
          (if (zerop (hash-table-count alias-ht))
              body
              (mapcar (lambda (f) (%223-rewrite-get-struct f alias-ht drop)) body))))))

;;;; ----------------------------------------------------------------------
;;;; Endeavour 223 -- scratch soa-vectors, rewritten to one scratch vector per member before the walk
;;;; See tests/spec/223-soa-vector-autodiff/soa-vector-autodiff.md.
;;;; ----------------------------------------------------------------------

(defun %223-scratch-soa-ctor-parts (form)
  "Endeavour 223: (values STRUCT N ADDRESS-SPACE) when FORM constructs a scratch soa-vector --
   (make-scratch-soa-vector S N [:address-space AS]) as written, or its expansion
   (%soa-over-scratch S AS N (make-scratch-vector ..)) -- with N an integer.  Otherwise NIL.
   Endeavour 225: also an AoS scratch tile of a struct, (make-scratch-vector S N [:address-space
   AS]) (BUG 203), and S a template instance such as (complex float), returned as its instance
   struct COMPLEX_FLOAT (BUG 204) -- %225-scratch-struct-name.  A make-scratch-vector of a scalar
   is not a struct tile and stays NIL."
  (when (and (consp form) (symbolp (car form)) (car form))
    (let ((head (symbol-name (car form))))
      (cl:cond
        ((and (or (string= head "MAKE-SCRATCH-SOA-VECTOR")
                  (string= head "MAKE-SCRATCH-VECTOR"))          ; 225: the AoS tile
              (consp (cdr form)) (consp (cddr form))
              (integerp (third form)))
         (let ((struct (%225-scratch-struct-name (second form)))
               (as (or (getf (cdddr form) :address-space) :local)))
           (when struct
             (log:debug "225: scratch tile ~s of ~s -> struct ~s" head (second form) struct)
             (values struct (third form) as))))
        ((and (string= head "%SOA-OVER-SCRATCH")
              (= (length form) 5)
              (keywordp (third form)) (integerp (fourth form)))
         (let ((struct (%225-scratch-struct-name (second form))))
           (when struct
             (values struct (fourth form) (third form)))))
        (t nil)))))

(defun %223-scratch-soa-uses-ok-p (tile struct binding body)
  "Endeavour 223: T when every occurrence of TILE in BODY, apart from its BINDING (by identity), is
   an INDEXED member access (m~ TILE i ..) -- read or set! place -- with m a member of STRUCT.  A
   member view (m~ TILE), a property, an argument or a bare use makes it NIL.
   Endeavour 225: (fft! TILE ..) and (ifft! TILE ..) are accepted too; the rewrite turns them into
   (%225-fft-planar! TILE__REAL TILE__IMAG ..)."
  (labels ((member-access-p (x)
             (and (consp x) (consp (cdr x)) (eq (second x) tile) (consp (cddr x))
                  (symbolp (car x)) (car x)
                  (let ((aname (symbol-name (car x))))
                    (and (> (length aname) 1)
                         (cl:char= (cl:char aname (1- (length aname))) #\~)
                         (%soa-find-member struct (make-symbol (subseq aname 0 (1- (length aname)))))))))
           (fft-p (x)
             (and (consp x) (consp (cdr x)) (eq (second x) tile) (symbolp (car x)) (car x)
                  (member (symbol-name (car x)) '("FFT!" "IFFT!") :test #'string=)))
           (ok (x)
             (cl:cond
               ((eq x tile) nil)
               ((atom x) t)
               ((eq x binding) t)
               ((member-access-p x) (every #'ok (cddr x)))
               ;; Endeavour 225: (fft! TILE ..) / (ifft! TILE ..) -- rewritten to the planar form
               ((fft-p x) (every #'ok (cddr x)))
               (t (loop for y on x
                        always (and (ok (car y))
                                    (or (listp (cdr y)) (not (eq (cdr y) tile)))))))))
    (ok body)))

(defun %223-rewrite-scratch-soa (form tiles)
  "Endeavour 223: FORM with each scratch soa-vector in TILES split per member.  TILES is a list of
   (BINDING TILE STRUCT N AS MEMBER-SYMS), MEMBER-SYMS an alist member-name-string -> new symbol.
   The binding becomes one (SYM (make-scratch-vector TYPE N :address-space AS)) per member, in
   place; (m~ TILE i ..) becomes (~ SYM_m i ..).
   Endeavour 225: (fft! TILE ..) / (ifft! TILE ..) becomes the planar transform over the members'
   vectors, (%225-fft-planar! SYM_real SYM_imag :inverse INV ..)."
  (cl:cond
    ((atom form) form)
    ;; Endeavour 225: (fft! TILE . keys) -> (%225-fft-planar! TILE__REAL TILE__IMAG :inverse INV . keys).
    ;; FIRST: the member-access clause below would take (fft! TILE :norm ..) for one.
    ((and (consp (cdr form)) (symbolp (car form)) (car form)
          (member (symbol-name (car form)) '("FFT!" "IFFT!") :test #'string=)
          (find (second form) tiles :key #'second))
     (let* ((entry (find (second form) tiles :key #'second))
            (syms (sixth entry))
            (re (cdr (assoc "REAL" syms :test #'string=)))
            (im (cdr (assoc "IMAG" syms :test #'string=))))
       (log:debug "225: ~s -> planar over ~s ~s" (car form) re im)
       (list* (intern "%225-FFT-PLANAR!" :crisp-language) re im
              :inverse (string= (symbol-name (car form)) "IFFT!")
              (cddr form))))
    ;; (m~ TILE i ..)
    ((and (consp (cdr form)) (consp (cddr form)) (symbolp (car form)) (car form)
          (find (second form) tiles :key #'second))
     (let* ((entry (find (second form) tiles :key #'second))
            (aname (symbol-name (car form)))
            (mname (subseq aname 0 (1- (length aname))))
            (sym (cdr (assoc mname (sixth entry) :test #'string=))))
       (list* '~ sym (mapcar (lambda (f) (%223-rewrite-scratch-soa f tiles)) (cddr form)))))
    ;; a LET whose binding list holds a tile binding
    ((and (symbolp (car form)) (car form) (string= (symbol-name (car form)) "LET")
          (consp (cdr form)) (listp (cadr form))
          (some (lambda (b) (find b tiles :key #'first :test #'eq)) (cadr form)))
     (list* (car form)
            (loop for b in (cadr form)
                  for entry = (find b tiles :key #'first :test #'eq)
                  if entry
                    append (destructuring-bind (binding tile struct n as member-syms) entry
                             (declare (ignore binding tile))
                             (loop for (mname . sym) in member-syms
                                   for m = (%soa-find-member struct (make-symbol mname))
                                   collect (list sym (list (find-symbol "MAKE-SCRATCH-VECTOR" :crisp.compiler)
                                                           (second m) n :address-space as))))
                  else collect (%223-rewrite-scratch-soa b tiles))
            (mapcar (lambda (f) (%223-rewrite-scratch-soa f tiles)) (cddr form))))
    (t
     (let ((head nil) (tail nil))
       (loop for y on form
             do (let ((cell (list (%223-rewrite-scratch-soa (car y) tiles))))
                  (if tail (setf (cdr tail) cell) (setf head cell))
                  (setf tail cell))
             finally (when (and tail (cdr (last form))) (setf (cdr tail) (cdr (last form)))))
       head))))

(defun %223-canonicalize-scratch-soa-vectors (body)
  "Endeavour 223: the backward pass's BODY with every scratch soa-vector split into one scratch
   VECTOR per member -- the shortcut of reusing an existing derivative:
       (let ((tile (make-scratch-soa-vector S 4)) ..) .. (set! (x~ tile i) a) .. (w~ tile j) ..)
    -> (let ((tile__X (make-scratch-vector float 4)) (tile__W (make-scratch-vector float 4)) ..)
         .. (set! (~ tile__X i) a) .. (~ tile__W j) ..)
   Scratch is private to the kernel, so the backward kernel may lay it out as it likes; the
   scratch-vector A|D (BUG 032's consume/reset, BUG 041's adjoint zeroing, the barriers) then
   applies unchanged, cross-thread reads included (223/08 is that baseline, on metal).
   Conservative, otherwise a no-op: TILE is the car of exactly one cons (its LET binding), never
   set!, used ONLY as (m~ TILE i ..); no new name already occurs in BODY."
  (let ((tiles nil))
    (labels ((walk (x)
               (when (consp x)
                 (when (and (symbolp (car x)) (car x) (string= (symbol-name (car x)) "LET")
                            (consp (cdr x)) (listp (cadr x)))
                   (dolist (b (cadr x))
                     (when (and (consp b) (consp (cdr b)) (null (cddr b)) (symbolp (first b)) (first b))
                       (multiple-value-bind (struct n as) (%223-scratch-soa-ctor-parts (second b))
                         (when struct
                           (push (list b (first b) struct n as) tiles))))))
                 (loop for y on x do (walk (car y))))))
      (walk body))
    (let ((accepted nil))
      (dolist (c (nreverse tiles))
        (destructuring-bind (binding tile struct n as) c
          (let* ((def (find-struct-definition-by-name struct))
                 (members (and def (%soa-runtime-members def)))
                 (pkg (symbol-package tile))
                 (member-syms (loop for m in members
                                    collect (cons (symbol-name (first m))
                                                  (intern (format nil "~A__~A" (symbol-name tile)
                                                                  (symbol-name (first m)))
                                                          pkg)))))
            (cl:cond
              ((null members)
               (log:debug "223: scratch soa ~s: struct ~s has no members found -- not rewritten" tile struct))
              ((/= 1 (%223-count-car tile body))
               (log:debug "223: scratch soa ~s: bound or used as a car more than once -- not rewritten" tile))
              ((%223-set!-target-p tile body)
               (log:debug "223: scratch soa ~s: set! -- not rewritten" tile))
              ((some (lambda (ms) (%223-tree-mentions-p (cdr ms) body)) member-syms)
               (log:debug "223: scratch soa ~s: a per-member name already occurs -- not rewritten" tile))
              ((not (%223-scratch-soa-uses-ok-p tile struct binding body))
               (log:debug "223: scratch soa ~s: used other than as (m~~ ~s i) -- not rewritten" tile tile))
              (t
               (log:debug "223: scratch soa ~s (~s x ~d, ~s) -> per-member scratch vectors ~s"
                          tile struct n as (mapcar #'cdr member-syms))
               (push (list binding tile struct n as member-syms) accepted))))))
      (if accepted
          (mapcar (lambda (f) (%223-rewrite-scratch-soa f accepted)) body)
          body))))

(defun %223-tree-mentions-p (sym form)
  "Endeavour 223: T when SYM occurs anywhere in FORM."
  (cl:cond
    ((eq form sym) t)
    ((consp form) (loop for y on form
                        thereis (or (%223-tree-mentions-p sym (car y))
                                    (and (atom (cdr y)) (eq (cdr y) sym)))))
    (t nil)))

;;;; ----------------------------------------------------------------------
;;;; Endeavour 223 -- loop-soa-stride, rewritten as the analyzer does; BUG 187 refused
;;;; See tests/spec/223-soa-vector-autodiff/soa-vector-autodiff.md.
;;;; ----------------------------------------------------------------------

(defun %187-refuse-grad-name-collisions (kernel-name param-names)
  "BUG 187: signals an error when one of PARAM-NAMES (a kernel's inputs and outputs) is spelled
   <P>_GRAD, case-insensitively, for another of them P -- the name the backward kernel gives P's
   gradient.  Otherwise returns NIL."
  (let ((names (remove-if-not (lambda (p) (and p (symbolp p) (not (keywordp p))
                                               (not (string-equal (symbol-name p) "&OUT"))))
                              param-names)))
    (dolist (p names)
      (let* ((grad-name (format nil "~A_GRAD" (symbol-name p)))
             (clash (find grad-name names :key #'symbol-name :test #'string-equal)))
        (when clash
          (log:debug "BUG 187: ~a param ~a collides with the gradient name of ~a" kernel-name clash p)
          (error "Cannot differentiate kernel ~(~A~): its parameter ~(~A~) has the name the backward kernel gives the gradient of parameter ~(~A~) (Crisp names are case-insensitive, so they would be one variable and the gradient would be silently wrong).  Rename ~(~A~)."
                 kernel-name clash p clash))))
    nil))

(defun %223-loop-soa-stride-form-p (form)
  "Endeavour 223: T when FORM is (loop-soa-stride SV (VAR) BODY...) with a symbol SV."
  (and (consp form) (symbolp (car form))
       (string-equal (symbol-name (car form)) "LOOP-SOA-STRIDE")
       (consp (cdr form)) (symbolp (second form))
       (consp (cddr form)) (listp (third form))))

(defun %223-canonicalize-loop-soa-stride (body params types)
  "Endeavour 223: BODY with every (loop-soa-stride SV (VAR) BODY...) whose SV is one of PARAMS of
   a soa-vector type in TYPES rewritten to (loop-vector-stride (M1~ SV) (VAR) BODY...), M1 the
   first runtime member of SV's struct -- the rewrite analyze-loop-soa-stride-expression does for
   the forward.  Any other loop-soa-stride is left alone (and fails as before)."
  (labels ((first-member-accessor (sv)
             (let* ((pos   (position sv params))
                    (parts (and pos (%soa-vector-parts (nth pos types))))
                    (sdef  (and parts (find-struct-definition-by-name (first parts))))
                    (m1    (and sdef (first (%soa-runtime-members sdef)))))
               (and m1 (%soa-accessor-symbol (first m1)))))
           (walk (form)
             (cl:cond
               ((atom form) form)
               ((%223-loop-soa-stride-form-p form)
                (let ((acc (first-member-accessor (second form))))
                  (cl:cond
                    (acc
                     (log:debug "223: backward loop-soa-stride over ~s => loop-vector-stride over (~s ~s)"
                                (second form) acc (second form))
                     `(,(intern "LOOP-VECTOR-STRIDE" (symbol-package (car form)))
                       (,acc ,(second form))
                       ,(third form)
                       ,@(mapcar #'walk (cdddr form))))
                    (t
                     (log:debug "223: loop-soa-stride over ~s left alone (not a soa-vector param)" (second form))
                     (cons (car form) (mapcar #'walk (cdr form)))))))
               ;; a proper list: walk every element; a dotted one is left as is
               ((null (cdr (last form))) (mapcar #'walk form))
               (t form))))
    (walk body)))

(defun %handle-tilde-backward (v expr emit-fn local-adj-fn tensor-inputs-ht scratch-tile-syms)
  "Handles the tilde (~) indexing operation.

   Endeavor 146: the source may be an ANF temp aliasing a VIEW (see *ad-view-alias-map*).
   Before this, such a source was not a symbol the branches below recognised and the whole
   `when` simply fell through — dropping the gradient SILENTLY rather than erroring, which is
   the worst of the two.  A view source now scatters into the same view of the adjoint.

   BUG 188: a tensor input's atomic-add! now narrows the adjoint to the gradient's element type
   (%188-narrow-to-grad-elem) -- under a double chain a float A_GRAD got an 8-byte f64 atomic."
  (flet ((local-adj (x) (funcall local-adj-fn x))
         (emit (x) (funcall emit-fn x)))
    (let* ((src (cadr expr))
           (indices (cddr expr))
           (v-adj (local-adj v))
           (view (or (%ad-resolve-view-alias src)
                     (and (consp src) (symbolp (car src))
                          (string-equal (symbol-name (car src)) "RING-GET")
                          src))))
      (when view
        (let ((dst (%ad-view-adjoint view)))
          (emit `(set! (~ ,dst ,@indices) (+ (~ ,dst ,@indices) ,v-adj))))
        (return-from %handle-tilde-backward t))
      (when (symbolp src)
            (cond
             ((and indices tensor-inputs-ht (gethash src tensor-inputs-ht))
               (let ((grad-sym (intern (format nil "~A_GRAD" (symbol-name src))
                                       (symbol-package src))))
                 (emit `(atomic-add! (~ ,grad-sym ,@indices)
                                     ,(%188-narrow-to-grad-elem
                                       v-adj (%188-tensor-grad-elem-type (gethash src tensor-inputs-ht)))))))
             ((and (null indices) tensor-inputs-ht (gethash src tensor-inputs-ht))
               (let ((grad-sym (intern (format nil "~A_GRAD" (symbol-name src))
                                       (symbol-package src))))
                 (emit `(atomic-add! (~ ,grad-sym)
                                     ,(%188-narrow-to-grad-elem
                                       v-adj (%188-tensor-grad-elem-type (gethash src tensor-inputs-ht)))))))
             ((and indices scratch-tile-syms
                   (gethash src scratch-tile-syms))
               (let ((src-adj (intern (format nil "~A_ADJ" (symbol-name src))
                                      (symbol-package src))))
                 (emit `(set! (~ ,src-adj ,@indices)
                              (+ (~ ,src-adj ,@indices) ,v-adj)))))
             (t
               (emit `(set! ,(local-adj src) (+ ,(local-adj src) ,v-adj))))))
      t)))

(defun %handle-sub-fn-call-backward (v expr emit-fn local-adj-fn hof-handler-fn)
  "Handles differentiable sub-function calls."
  (flet ((local-adj (x) (funcall local-adj-fn x)))
    (let* ((fn (car expr))
           (args (cdr expr))
           (info (gethash fn *differentiable-functions*)))
      (cond
       ((getf info :hof)
         (if hof-handler-fn
             (funcall hof-handler-fn fn args v)
             (error "HOF handler required for sub-function ~A but not provided" fn)))
       ;; Endeavor 123 (FFI-AD): a foreign function with a single active return
       ;; bound as (v (c_foo ...)). The seed is v's adjoint; shadows + scalar
       ;; deltas are handled by %emit-foreign-backward.
       ((getf info :foreign)
         (%emit-foreign-backward fn args
                                 (list (local-adj v))
                                 (symbol-package v)
                                 emit-fn local-adj-fn))
       (t
         (%emit-sub-fn-backward fn args
                                (getf info :bkwd-name)
                                (list (local-adj v))
                                (getf info :n-float-params)
                                (symbol-package v)
                                emit-fn local-adj-fn
                                (if (symbolp v) (symbol-name v) "BW")))))
    t))

(defun %is-accessor-p (expr)
  (and (consp expr)
       (symbolp (car expr))
       (= (length (cdr expr)) 1)
       (let ((fname (symbol-name (car expr))))
         (and (> (length fname) 1)
              (cl:char= (cl:char fname (1- (length fname))) #\~)))))

(defun %handle-accessor-backward (v expr emit-fn local-adj-fn adjoint-map)
  "Handles record and struct accessors."
  (flet ((local-adj (x) (funcall local-adj-fn x))
         (emit (x) (funcall emit-fn x)))
    (cond
     ((and *record-param-field-adjs*
           (symbolp (cadr expr))
           (gethash (cadr expr) *record-param-field-adjs*))
       (let* ((accessor (symbol-name (car expr)))
              (field-name-str (%strip-accessor-tildes accessor))
              (record-sym (cadr expr))
              (field-alist (gethash record-sym *record-param-field-adjs*))
              (field-entry (assoc field-name-str field-alist :test #'string-equal))
              (field-adj-sym (cdr field-entry))
              (v-adj (local-adj v)))
         (when field-adj-sym
               (setf (gethash field-adj-sym adjoint-map) field-adj-sym)
               (emit `(set! ,field-adj-sym (+ ,field-adj-sym ,v-adj))))
         t))
     ((and *struct-kernel-param-shadows*
           (symbolp (cadr expr))
           (gethash (cadr expr) *struct-kernel-param-shadows*))
       (let* ((accessor (symbol-name (car expr)))
              (field-name-str (%strip-accessor-tildes accessor))
              (struct-sym (cadr expr))
              (entry (gethash struct-sym *struct-kernel-param-shadows*))
              (field-alist (if (and (consp entry) (symbolp (car entry)))
                               (cdr entry)
                               entry))
              (field-entry (assoc field-name-str field-alist :test #'string-equal))
              (field-info (cdr field-entry))
              (v-adj (local-adj v)))
         (cond
          ((%nested-field-info-p field-info) nil)
          ((symbolp field-info)
            (setf (gethash field-info adjoint-map) field-info)
            (emit `(set! ,field-info (+ ,field-info ,v-adj))))
          (t nil))
         t))
     (t
       (let* ((a (cadr expr)) (v-adj (local-adj v)))
         (when (symbolp a)
               (emit `(set! ,(local-adj a) (+ ,(local-adj a) ,v-adj))))
         t)))))

(defun %handle-constructor-backward (v expr emit-fn local-adj-fn adjoint-map)
  "Handles %CONSTRUCT-STRUCT backward rule."
  (flet ((local-adj (x) (funcall local-adj-fn x))
         (emit (x) (funcall emit-fn x)))
    (let* ((ctor-args (cddr expr))
           (field-alist (gethash v *record-param-field-adjs*)))
      (loop for (field-name-str . field-adj-sym) in field-alist
            for ctor-arg in ctor-args
              when (and (symbolp ctor-arg) field-adj-sym)
            do (setf (gethash field-adj-sym adjoint-map) field-adj-sym)
              (emit `(set! ,(local-adj ctor-arg)
                           (+ ,(local-adj ctor-arg) ,field-adj-sym)))))
    t))


  
;; Re-definition of the src/ original.  CHANGE: one added clause giving the fragment-level
;; MMA forms an actionable error instead of the generic "not differentiable" advice.
;;; ---------------------------------------------------------------------------------------------
;;; ---------------------------------------------------------------------------------------------
;;; Endeavour 173: autodiff for the warp shuffles (decision D8).
;;;
;;; The AD walk runs BEFORE semantic analysis, so these rules match RAW FORMS by operator name and
;;; emit raw forms, which are analyzed later like any other source.
;;;
;;; A shuffle is a gather across lanes, so its adjoint is a scatter-add.  Writing k for a lane's
;;; index within its segment and w for the width:
;;;
;;;   xor m     y[L] = v[L^m]                          (an involution)
;;;             => vbar[j] += shuffle-xor(g, m, w)      -- itself, exactly, no correction
;;;
;;;   up d      y[L] = v[L-d] if k(L)>=d else v[L]
;;;             => vbar[j] += [k(j)+d <  w] * g[j+d]  +  [k(j) <  d] * g[j]
;;;
;;;   down d    y[L] = v[L+d] if k(L)+d<w else v[L]
;;;             => vbar[j] += [k(j)   >= d] * g[j-d]  +  [k(j)+d >= w] * g[j]
;;;
;;; THE INDICATORS ARE NOT OPTIONAL, and this is the subtle part.  shuffle-down(g,d,w) already
;;; returns g[j] (own value) where it runs off the end -- but the transpose wants ZERO there, plus
;;; a SEPARATE own-value term under a different condition (k<d).  The two conditions are disjoint
;;; for d <= w/2, so without the mask the top edge would collect a spurious g[j] and the gradient
;;; would be silently wrong only at the segment boundary -- exactly the lane an aggregate check
;;; cannot see.  Hence the edge tests in tests/spec/173-shuffles/10.
;;;
;;; The zero is spelled (- g g) rather than 0.0 so it carries g's own type; these rules must work
;;; for float and for double (spec 12) without a literal committing to one.
;;; ---------------------------------------------------------------------------------------------

(defun %shuffle-form-op (expr)
  "The shuffle op keyword if EXPR is a raw shuffle form, else NIL.  Matched by symbol-name,
   so it does not matter which package the kernel's reader interned the operator into."
  (when (and (consp expr) (symbolp (car expr)))
    (cdr (assoc (symbol-name (car expr)) *shuffle-op-names* :test #'string=))))

(defun %shuffle-form-width-form (expr)
  "The width argument of a raw shuffle form, or (warp-size) when it was left to default."
  (or (fourth expr) (list (intern "WARP-SIZE" (find-package :crisp.compiler)))))

(defun %shuffle-backward-base (v expr emit-fn local-adj-fn)
  "Emits the adjoint updates for a raw shuffle form bound to V.  See the section header."
  (let* ((op (%shuffle-form-op expr))
         (value (second expr))
         (idx (third expr))
         (tail (cddr expr))                     ; (index [width]) -- reused verbatim
         (w (%shuffle-form-width-form expr))
         (g (funcall local-adj-fn v)))
    (flet ((acc (x term)
             (when (and x (symbolp x))
               (funcall emit-fn `(set! ,(funcall local-adj-fn x)
                                       (+ ,(funcall local-adj-fn x) ,term))))))
      (log:debug "173 %shuffle-backward: ~a := ~a" v expr)
      (let ((k `(rem (to-ulong (warp-lane)) (to-ulong ,w)))
            (zero `(- ,g ,g)))
        (ecase op
          (:xor
           ;; Self-transposing.  This is the one reductions are built from.
           (acc value `(shuffle-xor ,g ,@tail)))
          ;; NOTE THE `let`, which is not stylistic.  The shuffle is evaluated OUTSIDE the
          ;; conditionals and only its RESULT is gated -- because a shuffle inside an `if` is
          ;; a warp collective in divergent control flow, which D6 rejects.  The first cut
          ;; wrote (if cond (shuffle-down ...) 0) and this endeavour's own gate refused it,
          ;; which is the rule working: the backward pass has to obey the same convergence
          ;; contract as the forward pass, and the fix is the one the error message gives
          ;; users -- shuffle unconditionally, gate the result.
          (:up
           (acc value `(let ((s (shuffle-down ,g ,@tail)))
                         (+ (if (< (+ ,k (to-ulong ,idx)) (to-ulong ,w)) s ,zero)
                            (if (< ,k (to-ulong ,idx)) ,g ,zero)))))
          (:down
           (acc value `(let ((s (shuffle-up ,g ,@tail)))
                         (+ (if (>= ,k (to-ulong ,idx)) s ,zero)
                            (if (>= (+ ,k (to-ulong ,idx)) (to-ulong ,w)) ,g ,zero)))))
          (:idx
           ;; See D8.  A literal target makes every lane read the SAME source, so this is a
           ;; broadcast, and the transpose of a broadcast is a warp REDUCTION, not a shuffle.
           (error "~A: no VJP is registered for an indexed shuffle with a runtime target lane.  Its transpose is a genuine scatter-add -- several lanes may read the same source, so the adjoint must sum an unknown number of contributions, which is not a shuffle at all.  A CONSTANT target is no simpler: every lane then reads the SAME lane, so the form is a broadcast whose transpose is a warp-wide reduction rather than a permutation.  Use shuffle-xor (self-transposing), shuffle-up or shuffle-down, all of which differentiate exactly; or if this kernel really is forward-only, SKIP-WITH[--differentiate]."
                  (car expr)))))
      t)))

;;; Endeavour 175 — the 173 shuffle VJPs, ahead of the original walk.

(defun %shuffle-backward (v expr emit-fn local-adj-fn)
  "handles the :idx (broadcast) case 173 refused; everything else unchanged."
  (if (and (eq (%shuffle-form-op expr) :idx)
           (%175-raw-integer-literal (third expr)))
      (let* ((value (second expr))
             (idx   (third expr))
             (tail  (cddr expr))
             (w     (%shuffle-form-width-form expr))
             (g     (funcall local-adj-fn v)))
        (log:debug "175 broadcast VJP: ~a := ~a" v expr)
        (if (and value (symbolp value))
            (funcall emit-fn (%175-broadcast-vjp-form
                              g (funcall local-adj-fn value) idx tail w `(- ,g ,g)))
            (log:debug "175 broadcast VJP: operand ~a is not a symbol; nothing to accumulate" value))
        t)
      (if (eq (%shuffle-form-op expr) :idx)
          ;; KEEP THE PHRASE "runtime target lane".  173-shuffles/errors/07 matches on it
          ;; (CHECK-FAIL), and "no VJP is registered for an indexed shuffle" is its FAIL-WITH
          ;; string -- rewording either silently turns that spec from a real check into a
          ;; failure, which is how this was caught.
          (error "~A: no VJP is registered for an indexed shuffle with a runtime target lane.  A CONSTANT target lane IS supported: every lane then reads the same lane, so the form is a broadcast whose transpose is a segment-wide sum, which differentiates exactly.  The distinction that matters is UNIFORM vs LANE-VARYING, not constant vs runtime -- a lane-varying index is a general gather, where several lanes may read the same source and others none, so its transpose is a scatter-add of unknown multiplicity and not a shuffle at all.  A uniform RUNTIME index is differentiable in principle, but Crisp cannot tell it apart here because the uniformity pre-pass runs after the autodiff walk.  Use a constant target lane, or shuffle-xor / shuffle-up / shuffle-down, all of which differentiate exactly; or if this kernel really is forward-only, SKIP-WITH[--differentiate]."
                 (car expr))
          (%shuffle-backward-base v expr emit-fn local-adj-fn))))


;;; Endeavour 170: autodiff for the hardware-supported math ops.
;;; Integer operands differentiate like any integer input (promoted adjoints).  The *-approx
;;; derivatives are EVALUATED with the approx ops (decision D20): the rule is the ordinary calculus
;;; (d sin = cos), but computing it exactly would call libdevice on PTX, which made AD of an
;;; approx-trig kernel refuse to compile unless the user linked libdevice.10.bc.
;;; ---------------------------------------------------------------------------------------------

(defun %hw-op-form-op (expr)
  "The endeavour-170 op symbol (public or internal) if EXPR is a hardware math op form, else NIL.
   Matched by symbol name, so it works whichever package the kernel's reader interned into."
  (and (consp expr) (car expr) (symbolp (car expr))
       (let ((name (symbol-name (car expr))))
         (or (find name *hw-op-symbols* :key #'symbol-name :test #'string=)
             (find name *hw-internal-op-symbols* :key #'symbol-name :test #'string=)))))

(defun %hw-split-sincos-bindings (form)
  "Rewrite every multi-value binding (S C (op-sincos-approx X)) in FORM -- at any depth, since
   ANF leaves nested bodies (if / let / dotimes) inside the flat list -- into the two single
   bindings (S (op-sin-approx X)) and (C (op-cos-approx X)), spliced in its place. A form whose
   head is an operator (set!, let, ...) is never mistaken for a binding."
  (labels ((sincos-binding-p (f)
             (and (consp f) (= (length f) 3)
                  (symbolp (first f)) (symbolp (second f))
                  (first f) (second f)
                  (not (gethash (first f) *expression-analyzers*))
                  (not (member (symbol-name (first f)) '("SET!" "LET" "LET*" "IF" "WHEN" "UNLESS" "PROGN")
                               :test #'string=))
                  (consp (third f))
                  (eq (%hw-op-form-op (third f)) 'op-sincos-approx)))
           (walk-list (lst)
             (loop for f in lst
                   if (sincos-binding-p f)
                     append (let ((x (second (third f))))
                              (log:debug "%hw-split-sincos-bindings: ~a -> sin/cos bindings" f)
                              (list (list (first f) (list 'op-sin-approx x))
                                    (list (second f) (list 'op-cos-approx x))))
                   else collect (walk f)))
           (walk (f)
             (if (and (consp f) (null (cdr (last f))))   ; proper lists only
                 (walk-list f)
                 f)))
    (if (listp form) (walk-list form) form)))

(defun %hw-op-backward (v expr emit-fn local-adj-fn)
  "Backward rules for the endeavour-170 hardware math ops (v := EXPR). Each operand's adjoint
   accumulates d(op)/d(operand) * v_adj. Integer operands get promoted adjoints like any integer
   input. Kinks and ties use the conventions recorded in the endeavour doc (D7-D10); the *-approx
   derivatives are evaluated with the approx ops themselves (D20). Returns T."
  (let ((op (%hw-op-form-op expr))
        (args (cdr expr))
        (g (funcall local-adj-fn v)))
    (flet ((acc (x term)
             (when (and x (symbolp x))
               (funcall emit-fn `(set! ,(funcall local-adj-fn x) (+ ,(funcall local-adj-fn x) ,term))))))
      (log:debug "%hw-op-backward: ~a := ~a" v expr)
      (destructuring-bind (a &optional b c) args
        (ecase op
          ((op-fma op-imad)
           (acc a `(* ,b ,g)) (acc b `(* ,a ,g)) (acc c g))
          (op-imad-sat
           (let ((mask `(%hw-sat-interior (op-imad-sat ,a ,b ,c))))
             (acc a `(* (* ,b ,g) ,mask)) (acc b `(* (* ,a ,g) ,mask)) (acc c `(* ,g ,mask))))
          (op-saturate
           ;; gradient 1 wherever the clamp is the identity (0 <= x <= 1, endpoints included), else 0
           (acc a `(* ,g (to-float (= (op-saturate ,a) ,a)))))
          ((op-abs-diff op-abs-diff-add)
           (let ((sign `(- (to-float (> ,a ,b)) (to-float (< ,a ,b)))))
             (acc a `(* ,sign ,g)) (acc b `(* (* -1.0 ,sign) ,g))
             (when (eq op 'op-abs-diff-add) (acc c g))))
          ((op-min3 op-max3)
           (let ((r `(,op ,a ,b ,c)))
             (acc a `(* (to-float (= ,a ,r)) ,g))
             (acc b `(* (to-float (* (= ,b ,r) (!= ,a ,r))) ,g))
             (acc c `(* (to-float (* (= ,c ,r) (* (!= ,a ,r) (!= ,b ,r)))) ,g))))
          ;; d/dx x^-1/2 = -0.5 * x^-3/2 = -0.5 * rsqrt(x) / x
          (op-rsqrt-approx (acc a `(* (* -0.5 (/ (op-rsqrt-approx ,a) ,a)) ,g)))
          ;; d/dx 1/x = -(1/x)^2
          (op-rcp-approx (acc a `(* (* -1.0 (* (op-rcp-approx ,a) (op-rcp-approx ,a))) ,g)))
          ;; d/dx log2(x) = 1/(x ln2) -- division only, no library call on any target
          (op-log2-approx (acc a `(* (/ 1.4426950408889634 ,a) ,g)))
          ;; d/dx 2^x = ln2 * 2^x
          (op-exp2-approx (acc a `(* (* 0.6931471805599453 (op-exp2-approx ,a)) ,g)))
          (op-sin-approx (acc a `(* (op-cos-approx ,a) ,g)))
          (op-cos-approx (acc a `(* (* -1.0 (op-sin-approx ,a)) ,g)))
          ((op-sad op-sincos-approx %hw-sat-interior)
           (error "~(~a~): no backward rule yet (endeavour 170 gap -- see the endeavour doc)." op)))))
    t))

;;; Endeavour 185: backward rules for the math-ops, matched by NAME (see %handle-single-value-backward).

(defun %185-math-backward (v expr emit-fn local-adj-fn)
  "Backward rules for the endeavour-185 P1 ops, matched by NAME.  Returns T when EXPR is one of
   them (the clause handled it), else NIL.
   Endeavour 206: %mf-block-scale is a constant and %mf-ste is straight-through."
  (flet ((local-adj (x) (funcall local-adj-fn x))
         (emit (x) (funcall emit-fn x))
         (sym (n) (%185-crisp-sym n)))
    (let ((op (car expr)))
      (cond
        ;; Endeavour 206: (%mf-block-scale ..) is a constant; (%mf-ste NAME X SV) passes V's adjoint to X.
        ((%185-op-named-p op "%MF-BLOCK-SCALE") t)
        ((%185-op-named-p op "%MF-STE")
         (let ((x (third expr)))
           (when (symbolp x)
             (funcall emit-fn `(set! ,(funcall local-adj-fn x)
                                     (+ ,(funcall local-adj-fn x) ,(funcall local-adj-fn v)))))
           t))
        ((and (%qint-narrowing-target op) (= (length expr) 2)) ; endeavour 205: a raw cast truncates
         (when (symbolp (cadr expr))           ; here, not the skip list: q-int ends in INT, a silent zero
           (error 'crisp-compiler-error
                  :message (format nil "(~(~a~) ~(~a~)): a raw cast has no gradient.  Use (~(~a~) x scale) or (~(~a~) acc multiplier)."
                                   op (cadr expr) op op)))
         t)
        ((or (%185-op-named-p op "MAX") (%185-op-named-p op "MIN")) ; endeavour 205: follows the winner
         (let* ((a (cadr expr)) (b (caddr expr)) (v-adj (local-adj v))
                (ge (%185-crisp-sym ">=")) (lt (%185-crisp-sym "<"))
                (if-sym (%185-crisp-sym "IF"))
                (a-wins (if (%185-op-named-p op "MAX") `(,ge ,a ,b) `(,lt ,a ,b)))
                (a-share `(%q-raw-float (,if-sym ,a-wins 1 0) ,v-adj))
                (b-share `(%q-raw-float (,if-sym ,a-wins 0 1) ,v-adj)))
           (when (symbolp a) (emit `(set! ,(local-adj a) (+ ,(local-adj a) (* ,a-share ,v-adj)))))
           (when (symbolp b) (emit `(set! ,(local-adj b) (+ ,(local-adj b) (* ,b-share ,v-adj)))))
           t))
        ((and (%qint-narrowing-target op) (= (length expr) 3)) ; endeavour 205: straight-through
         (let ((x (cadr expr)) (y (caddr expr)) (q (%qint-narrowing-target op)) (v-adj (local-adj v)))
           (when (symbolp x)
             (emit `(set! ,(local-adj x) (+ ,(local-adj x) (* (%q-ste :value ,q ,x ,y) ,v-adj)))))
           (when (symbolp y)
             (emit `(set! ,(local-adj y) (+ ,(local-adj y) (* (%q-ste :scale ,q ,x ,y) ,v-adj)))))
           t))
        ((and (%185-op-named-p op "TO-FLOAT") (= (length expr) 3)) ; endeavour 205: scale * q is exact
         (let ((q (cadr expr)) (s (caddr expr)) (v-adj (local-adj v)))
           (when (symbolp q) (emit `(set! ,(local-adj q) (+ ,(local-adj q) (* ,s ,v-adj)))))
           (when (symbolp s) (emit `(set! ,(local-adj s) (+ ,(local-adj s) (* (%q-raw-float ,q ,s) ,v-adj)))))
           t))
        ((%185-op-named-p op "SQRT")            ; d/da sqrt(a) = 0.5 / sqrt(a)
         (let ((a (cadr expr)) (v-adj (local-adj v)))
           (when (symbolp a)
             (emit `(set! ,(local-adj a) (+ ,(local-adj a) (* (/ 0.5 (,(sym "SQRT") ,a)) ,v-adj)))))
           t))
        ((%185-op-named-p op "RSQRT")           ; d/da a^-1/2 = -0.5 rsqrt(a) / a
         (let ((a (cadr expr)) (v-adj (local-adj v)))
           (when (symbolp a)
             (emit `(set! ,(local-adj a) (+ ,(local-adj a) (* (* -0.5 (/ (,(sym "RSQRT") ,a) ,a)) ,v-adj)))))
           t))
        ((%185-op-named-p op "TANH")            ; d/da tanh(a) = 1 - tanh(a)^2
         (let ((a (cadr expr)) (v-adj (local-adj v)))
           (when (symbolp a)
             (emit `(set! ,(local-adj a) (+ ,(local-adj a) (* (- 1.0 (* (,(sym "TANH") ,a) (,(sym "TANH") ,a))) ,v-adj)))))
           t))
        ((%185-op-named-p op "ERF")             ; d/da erf(a) = 2/sqrt(pi) exp(-a^2)
         (let ((a (cadr expr)) (v-adj (local-adj v)))
           (when (symbolp a)
             (emit `(set! ,(local-adj a) (+ ,(local-adj a) (* (* 1.1283791670955126 (exp (- 0.0 (* ,a ,a)))) ,v-adj)))))
           t))
        ((%185-op-named-p op "EXP2")            ; d/da 2^a = ln2 2^a
         (let ((a (cadr expr)) (v-adj (local-adj v)))
           (when (symbolp a)
             (emit `(set! ,(local-adj a) (+ ,(local-adj a) (* (* 0.6931471805599453 (,(sym "EXP2") ,a)) ,v-adj)))))
           t))
        ((%185-op-named-p op "ABS")             ; d/da |a| = sign(a)  (0 at 0)
         (let ((a (cadr expr)) (v-adj (local-adj v)))
           (when (symbolp a)
             (emit `(set! ,(local-adj a) (+ ,(local-adj a)
                                            (* (- (to-float (> ,a 0.0)) (to-float (< ,a 0.0))) ,v-adj)))))
           t))
        ((%185-op-named-p op "CLAMP")           ; x passes through inside [lo,hi]; lo below; hi above
         (destructuring-bind (x lo hi) (cdr expr)
           (let ((v-adj (local-adj v)))
             (when (symbolp x)
               (emit `(set! ,(local-adj x) (+ ,(local-adj x) (* (to-float (* (>= ,x ,lo) (<= ,x ,hi))) ,v-adj)))))
             (when (symbolp lo)
               (emit `(set! ,(local-adj lo) (+ ,(local-adj lo) (* (to-float (< ,x ,lo)) ,v-adj)))))
             (when (symbolp hi)
               (emit `(set! ,(local-adj hi) (+ ,(local-adj hi) (* (to-float (> ,x ,hi)) ,v-adj)))))
             t)))
        ((%185-op-named-p op "+!")              ; endeavour 203: on the basic types +! is +
         (let* ((a (cadr expr)) (b (caddr expr)) (v-adj (local-adj v)))
           (when (symbolp a) (emit `(set! ,(local-adj a) (+ ,(local-adj a) ,v-adj))))
           (when (symbolp b) (emit `(set! ,(local-adj b) (+ ,(local-adj b) ,v-adj))))
           t))
        ((%185-op-named-p op "-!")              ; endeavour 203: on the basic types -! is -
         (let* ((a (cadr expr)) (b (caddr expr)) (v-adj (local-adj v)))
           (when (symbolp a) (emit `(set! ,(local-adj a) (+ ,(local-adj a) ,v-adj))))
           (when (symbolp b) (emit `(set! ,(local-adj b) (- ,(local-adj b) ,v-adj))))
           t))
        ((%185-op-named-p op "WIDEN")           ; endeavour 203: the identity on basic types
         (let ((a (cadr expr)) (v-adj (local-adj v)))
           (when (symbolp a) (emit `(set! ,(local-adj a) (+ ,(local-adj a) ,v-adj))))
           t))
        ((%185-op-named-p op "*!")              ; D6: *! is *
         (let* ((a (cadr expr)) (b (caddr expr)) (v-adj (local-adj v)))
           (when (symbolp a) (emit `(set! ,(local-adj a) (+ ,(local-adj a) (* (%q-raw-float ,b ,v-adj) ,v-adj)))))
           (when (symbolp b) (emit `(set! ,(local-adj b) (+ ,(local-adj b) (* (%q-raw-float ,a ,v-adj) ,v-adj)))))
           t))
        ;; P2 + P0: integer results carry no gradient -- the bit operations, and floor / ceil /
        ;; round (float -> int rounding is piecewise constant: derivative 0 almost everywhere).
        ((some (lambda (n) (%185-op-named-p op n))
               '("ASH" "LOGAND" "LOGIOR" "LOGXOR" "LOGNOT" "POPCOUNT" "FLOOR" "CEIL" "ROUND" "TO-SAT"
                 "SHIFT-LEFT" "SHIFT-RIGHT" "ROTATE-LEFT" "ROTATE-RIGHT"     ; endeavour 211
                 "WARP-BALLOT" "WARP-ANY?" "WARP-ALL?"                  ; endeavour 212: a mask / a 0-1 int
                 "OP-BIT-REVERSE"                                       ; endeavour 225: a permuted integer
                 "%225-CONST-TABLE-REF"))                               ; 225: a constant chosen by an integer
         t)
        (t nil)))))

;;;; ----------------------------------------------------------------------
;;;; Endeavour 223 -- soa member reads in the backward walk (gap 2; BUG 188 narrows the adjoint)
;;;; See tests/spec/223-soa-vector-autodiff/soa-vector-autodiff.md.
;;;; ----------------------------------------------------------------------

(defun %223-soa-member-read-parts (expr tensor-inputs-ht)
  "Endeavour 223: when EXPR is a member read (m~ sv i ...) of a soa-vector INPUT sv (one in
   TENSOR-INPUTS-HT, see %gbw-float-tensor-inputs) and m is a member of its struct, returns
   (values sv accessor indices).  Otherwise NIL.  A 1-arg (m~ sv) -- the member VIEW -- and the
   properties (length~ sv ...) are not member reads and return NIL.
   Endeavour 224: a vector of structs (AoS, %224-aos-parts) input too."
  (when (and (consp expr) (symbolp (car expr))
             (>= (length expr) 3)
             (symbolp (second expr))
             tensor-inputs-ht)
    (let* ((acc (car expr))
           (aname (symbol-name acc))
           (sv (second expr))
           (parts (or (%soa-vector-parts (gethash sv tensor-inputs-ht))
                      (%224-aos-parts (gethash sv tensor-inputs-ht)))))
      (when (and parts
                 (> (length aname) 1)
                 (cl:char= (cl:char aname (1- (length aname))) #\~))
        (let ((member (%soa-find-member (first parts)
                                        (intern (subseq aname 0 (1- (length aname)))
                                                (symbol-package acc)))))
          (log:debug "223: ~s on soa-vector input ~s (struct ~s) -> member ~s"
                     acc sv (first parts) member)
          (when member
            (values sv acc (cddr expr))))))))

(defun %188-tensor-grad-elem-type (type-spec)
  "BUG 188: the element type of the GRADIENT of a tensor-like input of TYPE-SPEC -- the element of
   its float-promoted adjoint type, canonicalized (as %ad-promotes-to-double-p reads it).  NIL when
   it cannot be told."
  (let* ((promoted (%promote-to-float-adjoint type-spec))
         (canon (or (ignore-errors (canonicalize-type-specifier promoted)) promoted)))
    (and (consp canon) (symbolp (second canon)) (second canon))))

(defun %188-narrow-to-grad-elem (value elem-type)
  "BUG 188: VALUE (an adjoint expression) as it must be atomic-added into a gradient element of
   ELEM-TYPE.  Under a DOUBLE adjoint chain (*ad-any-output-double*, endeavour 124 C) a FLOAT
   element gets (to-float VALUE): unlike set!, atomic-add! does not narrow, and an f64 atomic into
   a float array writes 8 bytes over a 4-byte element (and is misaligned at odd indices).
   Otherwise VALUE unchanged."
  (cl:cond
    ((and *ad-any-output-double* elem-type (symbolp elem-type)
          (string-equal (symbol-name elem-type) "FLOAT"))
     (log:debug "BUG 188: double adjoint ~s narrowed to float for a float gradient element" value)
     `(to-float ,value))
    (t value)))

(defun %223-soa-grad-member-type (sv-type acc)
  "Endeavour 223 / BUG 188: the type of member ACC (an accessor m~) in the GRADIENT of a soa-vector
   of SV-TYPE -- i.e. in S_ADJ, where an int member's adjoint is a float.  NIL when not found.
   Endeavour 224: a vector of structs (AoS) too -- the member's type in S_ADJ."
  (let ((aos (%224-aos-parts sv-type)))
    (if aos
        (let* ((aname (symbol-name acc))
               (row (and (> (length aname) 1)
                         (%224-aos-member-row (%shadow-type-name-for (first aos))
                                              (make-symbol (subseq aname 0 (1- (length aname))))))))
          (and row (second row)))
        (let* ((adj-parts (%soa-vector-parts (%223-soa-vector-adjoint-type sv-type)))
               (aname (symbol-name acc))
               (m (and adj-parts (> (length aname) 1)
                       (%soa-find-member (first adj-parts)
                                         (make-symbol (subseq aname 0 (1- (length aname))))))))
          (and m (second m))))))

(defun %223-handle-soa-member-read-backward (v expr emit-fn local-adj-fn tensor-inputs-ht)
  "Endeavour 223: the backward of v := (m~ sv i) for a soa-vector input sv -- exactly the tensor
   input rule of %handle-tilde-backward with the member accessor in place of ~:
       (atomic-add! (m~ sv_GRAD i) v_adj)
   sv_GRAD is (soa-vector S_ADJ ..) (E1); S_ADJ has the same member accessors.  Atomic for the same
   reason as a tensor input: several threads may read the same element.
   BUG 188: v_adj is narrowed to the S_ADJ member's type (a double chain into a float member)."
  (multiple-value-bind (sv acc indices) (%223-soa-member-read-parts expr tensor-inputs-ht)
    (let* ((grad-sym (intern (format nil "~A_GRAD" (symbol-name sv)) (symbol-package sv)))
           (v-adj (funcall local-adj-fn v))
           (value (%188-narrow-to-grad-elem
                   v-adj (%223-soa-grad-member-type (gethash sv tensor-inputs-ht) acc))))
      (log:debug "223: backward of ~s := ~s -> atomic-add! into (~s ~s ~{~s~^ ~}) of ~s"
                 v expr acc grad-sym indices value)
      (funcall emit-fn `(atomic-add! (,acc ,grad-sym ,@indices) ,value))
      t)))

(defun %handle-single-value-backward (v expr adjoint-map emit-fn local-adj-fn
                                        &key hof-handler-fn (error-on-unknown t)
                                        tensor-inputs-ht
                                        scratch-tile-syms)
  "Generates backward-pass adjoint updates for a single ANF binding (v := expr)."
  (cond
   ;; BUG 099: a COPY binding, v := s.  The reverse walk has already processed every use of v, so
   ;; v's adjoint is final here and flows to s unchanged.  Without this clause the binding fell
   ;; through to (t nil) and v's adjoint was dropped -- (let ((v0 v)) (* v v0)) differentiated to x,
   ;; not 2x.  (%backward-value-expr has the same rule for let/if VALUE expressions; the top-level
   ;; walk never went there.)
   ;;
   ;; Scoped to SCALAR dataflow: a tensor input, a scratch tile, or a view alias keeps its adjoint
   ;; in a TENSOR named <sym>_ADJ, and minting a scalar of the same name here would shadow it (the
   ;; collision described at the accessor clause below).  And only when v already HAS an adjoint --
   ;; a copy nothing downstream reads contributes nothing, and must not mint a binding for s.
   ((and expr (symbolp expr) (not (keywordp expr)))
     (when (and (not (eq expr v))
                (gethash v adjoint-map)
                (not (and tensor-inputs-ht (gethash expr tensor-inputs-ht)))
                ;; scratch-tile-syms is a HASH TABLE here (a list elsewhere) -- accept either.
                (not (if (hash-table-p scratch-tile-syms)
                         (gethash expr scratch-tile-syms)
                         (member expr scratch-tile-syms)))
                (not (%ad-resolve-view-alias expr))
                (not (%ad-resolve-view-alias v)))
       (log:debug "099: copy binding ~a := ~a -- adjoint flows to ~a" v expr expr)
       (funcall emit-fn `(set! ,(funcall local-adj-fn expr)
                               (+ ,(funcall local-adj-fn expr) ,(funcall local-adj-fn v))))))
   ;; Endeavour 170: the hardware math ops carry their own backward rules.  First, because the
   ;; clauses below key on operator names this one does not share.
   ((%hw-op-form-op expr)
     (%hw-op-backward v expr emit-fn local-adj-fn))
   ;; Endeavour 173: likewise the warp shuffles.  Ahead of the catch-all below, which would
   ;; otherwise report a shuffle as simply not differentiable.
   ((%shuffle-form-op expr)
     (%shuffle-backward v expr emit-fn local-adj-fn))
   ;; Endeavor 146 Gap 2: rem / mod.  Kept as its own clause rather than added to the
   ;; member list below because that list tests with #'eq against symbols read in THIS
   ;; package, and a kernel's reader may intern `rem` elsewhere.  Matching by symbol-name
   ;; sidesteps the question entirely.
   ((%ad-rem-or-mod-form-p expr)
     (%ad-handle-rem-backward v expr emit-fn local-adj-fn))
   ;; Endeavor 146: int -> float is the identity on value, so the adjoint passes through.
   ;; (float -> int truncates and stays inert — see %ad-widening-conversion-form-p.)
   ((%ad-widening-conversion-form-p expr)
     (%ad-handle-widening-conversion-backward v expr emit-fn local-adj-fn))
   ;; Endeavor 146: (ring-get BARRIER-RING i) is a scheduling object, not a value.  Scoped by
   ;; the ring's constructor rather than by the operator name — see %ad-inert-ring-get-p.
   ((%ad-inert-ring-get-p expr) nil)
   ;; Endeavor 146: (V (ring-get TILE-RING i)) is an ALIAS, not a computation — ANF hoisted a
   ;; pure view selector into its own binding.  Nothing to emit here; the use sites see through
   ;; it via *ad-view-alias-map* (see %handle-tilde-backward).  Distinct from the barrier case
   ;; above, which is inert because a barrier carries no value at all.
   ((and (consp expr) (symbolp (car expr))
         (string-equal (symbol-name (car expr)) "RING-GET"))
     nil)
   ;; Endeavour 185: sqrt / rsqrt / abs / clamp / *! (and the zero-gradient integer ops), by name.
   ((and (consp expr) (%185-math-backward v expr emit-fn local-adj-fn)) t)
   ((and (consp expr) (member (car expr)
                              ;; Endeavor 128: transcendentals join the math/trig backward.
                              '(+ - * / sin cos exp log log2 tan asin acos atan pow atan2)
                              :test #'eq))
     (%handle-math-and-trig-backward v expr emit-fn local-adj-fn adjoint-map))
   ((and (consp expr) (eq (car expr) '~))
     (%handle-tilde-backward v expr emit-fn local-adj-fn tensor-inputs-ht scratch-tile-syms))
   ;; Endeavour 223: (m~ sv i), a member read of a soa-vector input -> (atomic-add! (m~ sv_GRAD i) adj).
   ((%223-soa-member-read-parts expr tensor-inputs-ht)
     (%223-handle-soa-member-read-backward v expr emit-fn local-adj-fn tensor-inputs-ht))
   ((and (consp expr)
         (symbolp (car expr))
         (gethash (car expr) *differentiable-functions*))
     (%handle-sub-fn-call-backward v expr emit-fn local-adj-fn hof-handler-fn))
   ;; An accessor that is GRADIENT-INERT must not be claimed here.  `extents~` ends in a
   ;; tilde, so %is-accessor-p takes it and %handle-accessor-backward mints a SCALAR adjoint
   ;; for its source.  On a scratch tile that scalar `<tile>_ADJ` COLLIDES with the tensor
   ;; `<tile>_ADJ` from scratch-adj-bindings, and since Crisp's LET is let*-like the scalar
   ;; (bound second) SHADOWS the tensor — after which every `(~ <tile>_ADJ i j)` indexes a
   ;; float.  That is what "No matching function overload for '~' / 'EXTENTS~' with argument
   ;; types (FLOAT ...)" meant, and it hit any differentiable kernel reading a scratch tile's
   ;; extents, i.e. every tile-stride matmul.
   ;;
   ;; Guarded HERE rather than by hoisting the skip clause to the top of the cond: that was
   ;; tried first and cost 11 specs (101/05, 101/06, 031/05 — record-field adjoints like
   ;; PA_X_ADJ went missing), because the skip predicate also matches mangled sub-function
   ;; names that the clauses below need to see.
   ((and (%is-accessor-p expr)
         (not (and (consp expr) (symbolp (car expr))
                   (%backward-skip-fn-p (car expr)))))
     (%handle-accessor-backward v expr emit-fn local-adj-fn adjoint-map))
   ((and (consp expr) (symbolp (car expr))
         (string-equal (symbol-name (car expr)) "%CONSTRUCT-STRUCT")
         *record-param-field-adjs*
         (gethash v *record-param-field-adjs*))
     (%handle-constructor-backward v expr emit-fn local-adj-fn adjoint-map))
   ;; Endeavour 219 (D-219-4): (not x) is (= x 0), piecewise constant like the comparisons; "!=" is
   ;; Crisp's not-equal (the list only had CL's "/=", so (!= a b) was "Function != is not differentiable").
   ((and (consp expr) (symbolp (car expr))
         (member (symbol-name (car expr)) '("<" ">" "<=" ">=" "=" "/=" "!=" "NOT") :test #'string=))
     nil)
   ;; Endeavor 124 (AD issues) A1: value-producing if / if+ / when[+] / unless[+]
   ;; and value-producing let. These bind a compound expression to V; the seed
   ;; V_adj must flow through the branches / let body (previously dropped, giving
   ;; a silent zero gradient, or erroring for the + variants).
   ((%value-if-p expr)
     (%handle-value-if-backward v expr adjoint-map emit-fn local-adj-fn
                                :hof-handler-fn hof-handler-fn :error-on-unknown error-on-unknown
                                :tensor-inputs-ht tensor-inputs-ht :scratch-tile-syms scratch-tile-syms))
   ((%value-let-p expr)
     (%handle-value-let-backward v expr adjoint-map emit-fn local-adj-fn
                                 :hof-handler-fn hof-handler-fn :error-on-unknown error-on-unknown
                                 :tensor-inputs-ht tensor-inputs-ht :scratch-tile-syms scratch-tile-syms))
   ;; Endeavor 120: gradient-inert calls.
   ;;  - *inert-functions*: user functions with no differentiable params
   ;;    (zero gradient), recorded by %generate-backward-function-ast.
   ;;  - the compile-time uniformity intrinsics, which fold to constants and
   ;;    carry no gradient.
   ((and (consp expr) (symbolp (car expr))
         (%backward-skip-fn-p (car expr)))
     nil)
   ((and (consp expr) (symbolp (car expr))
         (or (gethash (car expr) *inert-functions*)
             (member (symbol-name (car expr))
                     '("PROVABLY-UNIFORM?" "PROVABLY-DIVERGENT?" "UNIFORMITY-STATE"
                       "TO-WARP-UNIFORM" "TO-WORKGROUP-UNIFORM")
                     :test #'string=)))
     nil)
   ;; FRAGMENT-level MMA forms that no VJP claims.
   ;;
   ;; Endeavor 146: this message used to argue that a fragment backward is IMPOSSIBLE — "on a
   ;; single fragment one of the two backward GEMMs always violates the hardware shape
   ;; contract".  That claim was RETRACTED by 145 itself and is now demonstrably false:
   ;; 145/13 gradient-checks a fragment MMA on BMG (expect.A=1.2) and 145/07, which was written
   ;; as a NEGATIVE test asserting the impossibility, is now a positive one.  The retraction
   ;; routed the fragment backward through MEMORY, exactly as the tile VJP already routed dC,
   ;; and the lane-spanning reduction the old argument rested on does not arise.
   ;;
   ;; What is actually true is narrower and is about COVERAGE, not mathematics: the registry
   ;; has a VJP for `store-fragment` applied DIRECTLY to an `mma-accumulate` (the canonical
   ;; hello-mma chain), and not for other fragment shapes — an accumulator loaded by
   ;; `load-fragment-acc` and carried across a loop, for instance.
   ;;
   ;; The distinction matters because an over-broad diagnostic is how "MMA is forward-only"
   ;; became folklore in the first place: users read a claim about the hardware, believed it,
   ;; and wrote `forward-only` into kernels that did not need it.  Say what is missing, not
   ;; what is impossible.
   ((and (consp expr) (symbolp (car expr))
         (member (symbol-name (car expr))
                 '("MMA-ACCUMULATE" "LOAD-FRAGMENT-A" "LOAD-FRAGMENT-B"
                   "LOAD-FRAGMENT-ACC" "STORE-FRAGMENT" "MAKE-REGISTER-FRAGMENT")
                 :test #'string=))
     (when error-on-unknown
       (error "~A: no VJP is registered for this FRAGMENT-level MMA form.  This is a gap in COVERAGE, not a limit of the mathematics -- dA = dC.B^T and dB = A^T.dC hold at every shape, and a fragment-level backward IS supported for the canonical chain, `(store-fragment (mma-accumulate ACC A-frag B-frag) DST coords)`, which is gradient-checked on metal by 145/13.  Options: (1) express the multiply at TILE level with mma-accumulate-via-tile over a register tile -- the best-covered surface, with numeric proof in 142/01 and 145/12; (2) reshape into the covered fragment chain above; (3) if this kernel really is forward-only, use SKIP-WITH[--differentiate] or (declare forward-only).  If you need this form differentiated, the fix is to register a VJP for it, not to work around a limit that does not exist."
              (car expr))))
   ((and (consp expr) (symbolp (car expr)))
     (when error-on-unknown
           (error "Function ~A is not differentiable. Wrap the kernel in 'forward-only' if differentiation is not needed, or ensure all called functions are differentiable." (car expr))))
   (t nil)))


;;; ===================================================================
;;; Endeavor 124 (AD issues) A1: value-producing if / let backward.
;;;
;;; ANF binds compound expressions (if / if+ / when[+] / unless[+] / let) to a
;;; temp: e.g. (%t (if+ cond (let ((u (~ x))) (* u 2.0)) (~ x))). The seed %t_adj
;;; must flow through whichever branch was taken, and through the let body into
;;; its (branch-local) bindings. Previously %handle-single-value-backward dropped
;;; these (silent zero gradient for plain if; hard error for the + variants).
;;; ===================================================================

(defun %value-if-p (expr)
  "T if EXPR is a value-producing conditional: if / if+ / when / when+ /
   unless / unless+."
  (and (consp expr) (symbolp (car expr))
       (member (symbol-name (car expr))
               '("IF" "IF+" "WHEN" "WHEN+" "UNLESS" "UNLESS+")
               :test #'string=)))

(defun %value-let-p (expr)
  "T if EXPR is a value-producing LET."
  (and (consp expr) (symbolp (car expr))
       (string-equal (symbol-name (car expr)) "LET")))

(defun %forms->progn (forms)
  "NIL for no forms, the single form, else a (progn ...) wrapper."
  (cond ((null forms) nil)
        ((null (cdr forms)) (first forms))
        (t `(progn ,@forms))))

(defun %backward-value-expr (v expr adjoint-map emit-fn local-adj-fn
                             &key hof-handler-fn (error-on-unknown t)
                                  tensor-inputs-ht scratch-tile-syms)
  "Backward-AD for a VALUE expression EXPR whose result is bound to V (so V's
   adjoint is the incoming seed). Endeavor 124 A1: handles the symbol-copy and
   literal cases plus compound value exprs (if / let), recursing; leaf exprs
   (math, ~, calls, accessors) delegate to %handle-single-value-backward."
  (cond
   ;; copy: v <- s  =>  s_adj += v_adj  (skip self-copy).  ADV-007: not a keyword (an enum
   ;; literal) -- that is a constant, handled by the literal clause below.
   ((and (symbolp expr) (not (keywordp expr)))
     (unless (eq expr v)
       (funcall emit-fn `(set! ,(funcall local-adj-fn expr)
                               (+ ,(funcall local-adj-fn expr) ,(funcall local-adj-fn v))))))
   ;; literal (number / non-symbol atom): no gradient
   ((not (consp expr)) nil)
   ((%value-if-p expr)
     (%handle-value-if-backward v expr adjoint-map emit-fn local-adj-fn
                                :hof-handler-fn hof-handler-fn :error-on-unknown error-on-unknown
                                :tensor-inputs-ht tensor-inputs-ht :scratch-tile-syms scratch-tile-syms))
   ((%value-let-p expr)
     (%handle-value-let-backward v expr adjoint-map emit-fn local-adj-fn
                                 :hof-handler-fn hof-handler-fn :error-on-unknown error-on-unknown
                                 :tensor-inputs-ht tensor-inputs-ht :scratch-tile-syms scratch-tile-syms))
   (t
     (%handle-single-value-backward v expr adjoint-map emit-fn local-adj-fn
                                    :hof-handler-fn hof-handler-fn :error-on-unknown error-on-unknown
                                    :tensor-inputs-ht tensor-inputs-ht :scratch-tile-syms scratch-tile-syms))))

(defun %handle-value-if-backward (v expr adjoint-map emit-fn local-adj-fn
                                  &key hof-handler-fn (error-on-unknown t)
                                       tensor-inputs-ht scratch-tile-syms)
  "Backward for a value-producing (if[+]/when[+]/unless[+] COND THEN ELSE): the
   result adjoint V_adj flows into whichever branch was taken. Emits a plain `if`
   mirroring the forward (the uniform-ness of if+ is irrelevant to the backward),
   each arm carrying its value's chain-rule contribution into V_adj."
  (let* ((head (symbol-name (car expr)))
         (cond-form (cadr expr))
         (when-like (member head '("WHEN" "WHEN+") :test #'string=))
         (unless-like (member head '("UNLESS" "UNLESS+") :test #'string=))
         (then-expr (cond (unless-like nil) (t (caddr expr))))
         (else-expr (cond (when-like nil)
                          (unless-like (caddr expr))
                          (t (cadddr expr))))
         (then-forms nil)
         (else-forms nil))
    (flet ((rec (branch collect)
             (when branch
               (%backward-value-expr v branch adjoint-map collect local-adj-fn
                                     :hof-handler-fn hof-handler-fn :error-on-unknown error-on-unknown
                                     :tensor-inputs-ht tensor-inputs-ht :scratch-tile-syms scratch-tile-syms))))
      (rec then-expr (lambda (f) (push f then-forms)))
      (rec else-expr (lambda (f) (push f else-forms)))
      (let ((then-body (%forms->progn (nreverse then-forms)))
            (else-body (%forms->progn (nreverse else-forms))))
        ;; Only emit if some branch contributes; both-empty is a no-op.
        (when (or then-body else-body)
          (funcall emit-fn
            (if else-body
                `(if ,cond-form ,(or then-body 'nil) ,else-body)
                `(if ,cond-form ,then-body)))))))
  t)

(defun %handle-value-let-backward (v expr adjoint-map emit-fn local-adj-fn
                                   &key hof-handler-fn (error-on-unknown t)
                                        tensor-inputs-ht scratch-tile-syms)
  "Backward for a value-producing (let (BINDS) ... BODY-EXPR): the let's value is
   V. Recompute BINDS (forward), declare BRANCH-LOCAL adjoints for the bind temps,
   push V_adj through BODY-EXPR, then push each bind temp's adjoint through its rhs.
   The local adjoints are scoped to the emitted let so they don't collide with the
   global adjoint-map / top-level adjoint declarations. Endeavor 124 A1.

   NOTE: zero-inits the local adjoints with 0.0 (float). Double-chain interaction
   is deferred to the mixed-precision pass (Phase C)."
  (let* ((raw (cdr expr))
         (binds (car raw))
         (body-tail (cdr raw))
         (body-forms (remove-if (lambda (f) (and (consp f)
                                                 (symbolp (car f))
                                                 (string-equal (symbol-name (car f)) "DECLARE")))
                                body-tail))
         (body-expr (car (last body-forms)))
         (bind-pairs (remove-if-not (lambda (b) (and (consp b) (= (length b) 2) (symbolp (car b))))
                                    binds))
         (bind-syms (mapcar #'car bind-pairs))
         (pkg (or (symbol-package v) (find-package :crisp.compiler)))
         (local-map (make-hash-table :test 'eq))
         (collected nil))
    (flet ((blocal-adj (s)
             (if (member s bind-syms :test #'eq)
                 (or (gethash s local-map)
                     (setf (gethash s local-map)
                           (intern (format nil "~A_ADJ" (symbol-name s)) pkg)))
                 (funcall local-adj-fn s)))
           (bcollect (f) (push f collected)))
      ;; body value = v: push v_adj into the body expression
      (when body-expr
        (%backward-value-expr v body-expr adjoint-map #'bcollect #'blocal-adj
                              :hof-handler-fn hof-handler-fn :error-on-unknown error-on-unknown
                              :tensor-inputs-ht tensor-inputs-ht :scratch-tile-syms scratch-tile-syms))
      ;; backward of each binding in reverse: bind-temp adjoint -> rhs's vars
      (dolist (b (reverse bind-pairs))
        (%backward-value-expr (car b) (cadr b) adjoint-map #'bcollect #'blocal-adj
                              :hof-handler-fn hof-handler-fn :error-on-unknown error-on-unknown
                              :tensor-inputs-ht tensor-inputs-ht :scratch-tile-syms scratch-tile-syms))
      ;; emit: forward recompute of BINDS + local adjoint inits + backward forms
      (funcall emit-fn
        `(let (,@binds
               ,@(loop for adv being the hash-values of local-map
                       collect `(,adv ,(%ad-zero *ad-any-output-double*))))
           ,@(nreverse collected)))))
  t)


;; 107 iteration-local adjoint reset fix.
;;
;; Bug: the structure-preserving walker mirrored forward (dotimes ...) into
;; backward (dotimes ...) correctly, but did not re-zero adjoint allocas that
;; belong to variables bound INSIDE the loop body.  The chain rule emits
;; `(set! adj (+ adj ...))` (accumulate), and the adj allocas are hoisted to
;; the function entry block with a one-time store-of-zero — so across
;; iterations they accumulate stale per-iteration contributions and produce
;; wrong gradients whenever a thread executes more than one iteration of the
;; backward dotimes (e.g. any grid-stride / tensor-stride kernel run with
;; gsize < len, which is the normal case).
;;
;; Fix: at the top of the backward dotimes body, store the appropriately-
;; typed zero into every adj that corresponds to a variable bound somewhere
;; inside the iteration body.  Vars bound outside the loop (kernel params,
;; outer let* bindings) are NOT iter-local — their adjoints are real
;; gradient accumulators and must persist across iterations.
;;
;; %collect-locally-bound-vars walks a list of body forms and returns the
;; set of symbols introduced by single-/multi-value bindings, the dotimes
;; induction var, and any let bindings inside (recurses through let,
;; dotimes, if, progn).
;;
;; The DOTIMES case in process-form runs the body walk first (so chain
;; rule populates adjoint-map), then emits a `(set! adv ZERO)` for each
;; iter-local var whose adj is actually used.  any-output-double is
;; precomputed once at the top of the function (used to pick `0.0` vs
;; `(as double 0.0)`) instead of being computed only at the post-walk
;; let-wrap stage.


(defun %collect-locally-bound-vars (body-forms)
  "Returns a list of distinct symbols introduced as bindings anywhere
   inside BODY-FORMS (a list of forms).  Includes single-value bindings
   `(v expr)`, multi-value bindings `(v0 v1 ... expr)`, the induction var
   of nested DOTIMES, and the bound vars of nested LET.  Recurses through
   LET / DOTIMES / IF / PROGN / WHEN / UNLESS bodies.  SET! and DECLARE
   introduce no bindings, so they are not scanned.  Used by the AD walker
   to identify adjoint allocas that must be reset at the top of each
   backward loop iteration."
  (let ((vars nil))
    (labels ((push-var (v)
                       (when (and (symbolp v) (not (member v vars :test #'eq)))
                             (push v vars)))
             (scan (form)
                   (cond
                    ((or (null form) (symbolp form) (not (consp form))) nil)
                    ((not (symbolp (car form))) nil)
                    ((or (string-equal (symbol-name (car form)) "DECLARE")
                         (string-equal (symbol-name (car form)) "SET!")) nil)
                    ((string-equal (symbol-name (car form)) "LET")
                      (dolist (b (cadr form))
                        (when (and (consp b) (symbolp (car b)))
                              (push-var (car b))))
                      (dolist (b (cddr form)) (scan b)))
                    ((%dotimes-family-head-p (car form))
                      (let ((binding (cadr form)))
                        (when (and (consp binding) (symbolp (car binding)))
                              (push-var (car binding))))
                      (dolist (b (cddr form)) (scan b)))
                    ((string-equal (symbol-name (car form)) "IF")
                      (when (caddr form) (scan (caddr form)))
                      (when (cadddr form) (scan (cadddr form))))
                    ((or (string-equal (symbol-name (car form)) "WHEN")
                         (string-equal (symbol-name (car form)) "UNLESS"))
                      (dolist (sub (cddr form)) (scan sub)))
                    ((string-equal (symbol-name (car form)) "PROGN")
                      (dolist (sub (cdr form)) (scan sub)))
                    ;; Single-value binding: (v expr)
                    ((and (= (length form) 2) (symbolp (car form)))
                      (push-var (car form)))
                    ;; Multi-value binding: (v0 v1 ... expr) where all but last are syms
                    ((and (>= (length form) 3)
                          (every #'symbolp (butlast form)))
                      (dolist (v (butlast form)) (push-var v)))
                    (t nil))))
      (dolist (f body-forms) (scan f)))
    (nreverse vars)))



(defun %is-tensor-alias (sym)
  (and (symbolp sym)
       (let ((res (resolve-type-alias sym)))
         (and (consp res)
              (member (symbol-name (first res)) '("TENSOR" "VECTOR" "MATRIX") :test #'string-equal)))))

(defun %has-explicit-n (args)
  (and (integerp (second args))
       (not (%is-tensor-alias (first args)))))

;;; ======================================================================
;;; Endeavour 163 path (a), part 2 — the _ADJ SLM TILES accumulate in fp32 too.
;;;
;;; Promoting the kernel-boundary _GRAD slots (part 1) was necessary but NOT sufficient: the
;;; metadata showed a_grad / b_grad correctly `tensor float 2`, while the SPIR-V still declared
;;; SPV_EXT_shader_atomic_float16_add and its AtomicFAddEXT ops still had result type
;;; `TypeFloat 502 16`.  The remaining half atomics were on the OPERAND ADJOINT tiles
;;; (a-tile_adj / b-tile_adj, `tensor half 2 :local`), which accumulate gradient contributions
;;; in shared memory before the scatter.
;;;
;;; %promote-scratch-init-for-ad promoted INTEGER elements only ("ulong -> double") and passed
;;; every float element through, silently including half and bfloat16 -- the exact same omission
;;; %compute-backward-kernel-params had.  Same rule, same fix: an adjoint of a 16-bit value
;;; accumulates in fp32.
;;;
;;; WHY THIS DOES NOT UNDO DEFECT C.  An operand ADJOINT is never an MMA operand.  Per
;;; %mma-ad-adj-init's own contract, every consumer indexes it as MEMORY: the scalar lowering
;;; writes it with workgroup-stride, the MMA fast path uses it as a store-tile DESTINATION, and
;;; %load-tile-at-bwd reads it element-wise to scatter into the global gradient.  The tiles that
;;; ARE MMA operands -- dC / A^T / B^T -- are minted directly by %mma-via-tile-backward from the
;;; forward tile's element type and never pass through here, so they stay 16-bit and the backward
;;; still issues 16-bit MMA.
;;;
;;; Unchanged for every fp32/tf32 kernel: a float element is not narrow, so promoted-elem is
;;; what it always was.
;;; ======================================================================
(defun %promote-scratch-init-for-ad-base (init)
  "Promotes the type in a make-scratch-* form to its float adjoint equivalent.
   E.g., (make-scratch-vector ulong 4) -> (make-scratch-vector double 4).

   Endeavour 163 path (a): a 16-BIT FLOAT element promotes to FLOAT for the same reason an
   integer one does -- an adjoint accumulates many contributions and must not do so in fp16.
   It is also what makes the gradient scatter an fp32 atomic, which is the only kind BMG's
   SPIR-V reader will load."
  (let* ((op (car init))
         (args (cdr init))
         (canonical (%scratch-tensor-canonical-spec op args))
         (elem-type (second canonical))
         (promoted-elem (cond
                          ((%crisp-integer-scalar-type-p elem-type)
                           (%integer-scalar-to-float-scalar elem-type))
                          ((%crisp-narrow-float-scalar-p elem-type) 'float)
                          (t elem-type))))
    (cond
     ((or (string-equal (symbol-name op) "MAKE-SCRATCH-VECTOR")
          (string-equal (symbol-name op) "MAKE-SCRATCH-MATRIX"))
      (let ((size-expr (%extract-scratch-size-expr op args)))
        `(,op ,promoted-elem ,size-expr ,@(cddr args))))
     ((string-equal (symbol-name op) "MAKE-SCRATCH-TENSOR")
      (let ((size-expr (%extract-scratch-size-expr op args))
            (n (third canonical)))
        `(,op ,promoted-elem ,n ,size-expr ,@(if (%has-explicit-n args) (cdddr args) (cddr args)))))
     ((string-equal (symbol-name op) "MAKE-SCRATCH-CELL")
      `(,op ,(%promote-to-float-adjoint canonical)))
     (t init))))

;;; Endeavour 175 — a scratch CELL is not a tensor (BUG 047).

(defun %promote-scratch-init-for-ad (init)
  "MAKE-SCRATCH-CELL is handled directly; every other scratch form defers to the
   original.  A cell has no tensor spec to canonicalise (BUG 047)."
  (let ((op (car init)))
    (if (and (symbolp op) (string-equal (symbol-name op) "MAKE-SCRATCH-CELL"))
        (let* ((args (cdr init))
               (elem (first args))
               ;; Same promotion rule the tensor paths use: an adjoint accumulates many
               ;; contributions, so an integer or narrow-float element widens to a float one.
               (promoted (cond
                           ((%crisp-integer-scalar-type-p elem)
                            (%integer-scalar-to-float-scalar elem))
                           ((%crisp-narrow-float-scalar-p elem) 'float)
                           (t elem))))
          ;; Trailing arguments (e.g. :address-space :global) are preserved verbatim -- the
          ;; adjoint cell must live in the same memory the primal cell does.
          `(,op ,promoted ,@(cdr args)))
        (%promote-scratch-init-for-ad-base init))))


(defun %augment-scratch-adj-bindings (bindings kernel-pkg)
  "For each binding (var (make-scratch-X ...)), inject a paired (var_ADJ (make-scratch-X ...))
   binding right after.  For other bindings, pass through unchanged.  Promotes element type
   (e.g., ulong -> double) so gradients use correct FP precision.

   Endeavor 145 P3b: MAKE-REGISTER-TILE joins the list, so a register accumulator declared in
   a NESTED let gets its paired adjoint tile the same way a scratch tile does.  (A top-level
   register tile is handled by the scratch-adj-bindings collection in generate-backward-walk.)

   Endeavor 138 rings: the RING constructors join too.  A ring is rank+1 scratch, so its adjoint
   is simply a ring of the same shape, and (ring-get R_ADJ i) is then the adjoint of
   (ring-get R i) — see %tlc-bwd-adj-name.  Note the BARRIER ring (make-async-barrier-ring) is
   deliberately NOT here: barriers are gradient-inert scheduling objects, and a barrier argument
   reaches the backward only as a :barrier key-arg, which the load/store-tile-at clauses ignore."
  (loop for b in bindings
          if (and (consp b) (= (length b) 2) (symbolp (car b))
                  (consp (cadr b)) (symbolp (caadr b))
                  (member (symbol-name (caadr b))
                          '("MAKE-SCRATCH-VECTOR" "MAKE-SCRATCH-MATRIX"
                            "MAKE-SCRATCH-TENSOR" "MAKE-SCRATCH-CELL"
                            "MAKE-REGISTER-TILE"
                            "MAKE-SCRATCH-VECTOR-RING" "MAKE-SCRATCH-MATRIX-RING"
                            "MAKE-SCRATCH-TENSOR-RING")
                          :test #'string=))
          append (list b
                       (let* ((var (car b))
                              (var-adj (intern (format nil "~A_ADJ" (symbol-name var))
                                               (or kernel-pkg (symbol-package var)))))
                         (list var-adj (%mma-ad-adj-init (cadr b)))))
          else collect b))



;;; ======================================================================
;;; 138 pipeline rings under --differentiate.
;;;
;;; Every 138 spec carried SKIP-WITH[--differentiate], and 03-06 failed with a raw Lisp type
;;; error rather than a Crisp diagnostic:
;;;
;;;     The value (CRISP.COMPILER:RING-GET TILES 0) is not of type SYMBOL
;;;
;;; Nothing about a ring is undifferentiable.  A ring is rank+1 scratch and `ring-get` is a pure
;;; VIEW selector — endeavor 138 says so itself, in the comment above `target-form` in
;;; analyze-aref-expression: a compound tensor target is "a pure view constructor (make-view:
;;; address arithmetic, no side effects)".  The forward path was taught that; the AD path was
;;; not.  Two gaps, both mechanical:
;;;
;;;   1. %tlc-bwd-adj-name assumed its argument was a SYMBOL and called symbol-name on it, so a
;;;      `(ring-get R i)` tile argument to load-tile / store-tile blew up.
;;;   2. %augment-scratch-adj-bindings did not know the ring constructors, so no adjoint ring
;;;      was allocated even once the naming worked.
;;;
;;; THE RULE, and it is the general one: THE ADJOINT OF A VIEW IS THE SAME VIEW OF THE ADJOINT.
;;; `(ring-get TILES 0)` has adjoint `(ring-get TILES_ADJ 0)`.  This holds because ring-get is
;;; pure address arithmetic: slot i of the adjoint ring is exactly the adjoint of slot i.  It
;;; needs no new backward machinery — the existing %load-tile-at-bwd / %store-tile-at-bwd edges
;;; then apply unchanged, which is why this is a naming fix and not a chapter of its own.
;;; ======================================================================
(defun %tlc-bwd-adj-name (sym inputs outputs local-adj-fn kernel-pkg)
  "Returns the backward-pass adjoint for a forward tile argument SYM:
     - SYM in INPUTS or OUTPUTS   → <SYM>_GRAD  (kernel param)
     - other symbol (let-bound)   → <SYM>_ADJ   (direct intern; NOT via local-adj-fn, which
       would add the sym to the adjoint-map and make the wrapping let scalar-initialize it —
       wrong for a tensor adjoint.  The auto-allocated <var>_ADJ make-scratch-* binding is the
       only initializer needed.)
     - a VIEW form (ring-get R i) → the same view of R's adjoint, (ring-get <R-adj> i).

   The view case is endeavor 138's rings.  ring-get is a pure view selector — address
   arithmetic, no side effects — so slot i of the adjoint ring IS the adjoint of slot i, and
   recursing on the ring lets the ordinary %load-tile-at-bwd / %store-tile-at-bwd edges apply
   with no new machinery.  Recursion (rather than a single level) costs nothing and keeps the
   rule true for a view of a view.

   Anything else is a compound target we have no adjoint rule for.  That now raises a message
   naming the form instead of letting symbol-name signal `The value (RING-GET ...) is not of
   type SYMBOL`, which told the user nothing about what to do.

   Endeavour 196: a converted tile as a store source is refused (D-196-12)."
  (declare (ignore local-adj-fn))
  (cond
   ;; Endeavour 196 (D-196-12): a converted tile -- (to-half D), (to-bfloat16 D) -- as a store source
   ;; is refused by name until the accumulator backward sees through the conversion.
   ((%ad-widening-conversion-form-p sym)
    (error 'crisp-compiler-error
           :message (format nil "--differentiate: ~(~s~) as a store source is not differentiable yet.  Its adjoint is ~(~a~)'s (a precision cast is the identity on value), but the accumulator backward does not yet see through the conversion (endeavour 196, D-196-12).  The forward kernel compiles without --differentiate."
                            sym (second sym))
           :source-location nil))
   ;; A VIEW FORM.  Endeavor 146 generalises 138's ring case: the rule was never about rings,
   ;; it is about pure view constructors, all of which take the base storage handle first and
   ;; carry only address arithmetic after it.  So rebuild the same view over the base's
   ;; adjoint, whatever the constructor.  `(cddr sym)` rather than `(third sym)` so :strides
   ;; and friends survive — a reinterpreted view's whole point is those trailing keys.
   ((%ad-view-constructor-p sym)
     (list* (car sym)
            (%tlc-bwd-adj-name (second sym) inputs outputs nil kernel-pkg)
            (cddr sym)))
   ;; A SYMBOL BOUND TO A VIEW.  135/09 reinterprets its params up front —
   ;;     (C (make-matrix C0 float 16 8 :strides '(16 1)))
   ;; — so the tile argument is the let-bound C, not the view form.  Without this the symbol
   ;; fell to the <SYM>_ADJ branch below and produced `Unknown variable C_ADJ`: nothing
   ;; allocates an adjoint for a view, because a view owns no storage.  Recursing gives
   ;; `(make-matrix C0_GRAD float 16 8 :strides '(16 1))` — the same view of C0's gradient,
   ;; which is exactly where the caller's writes belong.
   ((and (symbolp sym) (%ad-view-constructor-p (cdr (assoc sym *ad-view-alias-map*))))
     (%tlc-bwd-adj-name (cdr (assoc sym *ad-view-alias-map*))
                        inputs outputs nil kernel-pkg))
   ((not (symbolp sym))
     (error "No adjoint rule for the tile expression ~s.  A tile argument must be a tensor symbol or a view of one (e.g. (ring-get RING slot))." sym))
   ((or (member sym inputs) (member sym outputs))
     (intern (format nil "~A_GRAD" (symbol-name sym))
             (or kernel-pkg (symbol-package sym))))
   (t
     (intern (format nil "~A_ADJ" (symbol-name sym))
             (or kernel-pkg (symbol-package sym))))))

(defun %tlc-extract-transpose-key (key-args)
  "Returns the value of :transpose in KEY-ARGS, or NIL if absent."
  (loop for (k v) on key-args by #'cddr
          when (eq k :transpose) return v
        finally (cl:return nil)))


;;;; ===========================================================================
;;;; Endeavour 178 -- BUG: a SET! of a scalar local inside a loop had NO backward.
;;;;
;;;; MEASURED on BMG (VERIFY-AUTODIFF): (let ((p 0.0)) (dotimes (i 8) (set! p (+ p (~ A i))))
;;;; (set! (~ out) p)) gave d out/dA[5] = 0.0 (FD: 1.0) -- for dotimes, for loop-vector-stride, and
;;;; through grid-reduce! (reduce-vec's whole expansion).  The SAME update outside a loop was right,
;;;; because BUG 100 versions top-level in-place writes into fresh bindings; a loop-carried variable
;;;; cannot be versioned, so its set! reached %gfw-process-set!, which handled only (set! (~ t ..) v)
;;;; and dropped (set! v x) on the floor.  The emitted backward loop body had t3 = p + t2's adjoint
;;;; rule but nothing feeding t3_adj, which is reset to zero every iteration -- a silent zero.
;;;;
;;;; THE RULE: v := x overwrites v, so  x_adj += v_adj ; v_adj := 0.
;;;;
;;;; THE LIMIT (refused, loudly): the backward replays a loop in FORWARD order and never re-runs the
;;;; loop's SET!s, so inside the backward loop a loop-carried variable holds a STALE primal.  The rule
;;;; above is exact when the body's derivatives never read that primal -- a linear fold (+, -), which
;;;; is all grid-reduce!'s VJPs accept.  A nonlinear fold (* p x, max) would read it, so
;;;; %ad-check-loop-carried-primals refuses it instead of producing a different wrong number.
;;;; ===========================================================================

(defun %ad-literal-symbol-p (sym)
  "Endeavour 178.  T if SYM is a Crisp typed literal spelled as a symbol (2ul, 1.5f, -3.0d): the CL
   reader interns those as symbols, so they must not be given an adjoint."
  (and (symbolp sym)
       (let ((name (symbol-name sym)))
         (and (> (length name) 0)
              (or (digit-char-p (cl:char name 0))
                  (and (> (length name) 1)
                       (member (cl:char name 0) '(#\- #\+ #\.))
                       (digit-char-p (cl:char name 1))))))))

(defun %ad-loop-carried-tainted (body local-vars)
  "Endeavour 178.  The variables of a loop BODY whose value depends on a LOOP-CARRIED one: every
   symbol a scalar SET! in BODY writes that is not bound inside the loop (not in LOCAL-VARS), closed
   over the body's bindings -- a binding (x e) whose E mentions a tainted symbol taints X."
  (let ((tainted '()))
    (labels ((walk-sets (f)
               (when (consp f)
                 (when (and (symbolp (car f)) (string-equal (symbol-name (car f)) "SET!")
                            (symbolp (second f)) (second f) (not (keywordp (second f)))
                            (not (member (second f) local-vars)))
                   (pushnew (second f) tainted))
                 (mapc #'walk-sets (cdr f))))
             (mentions-p (e)
               (cond ((symbolp e) (member e tainted))
                     ((consp e) (or (mentions-p (car e)) (mentions-p (cdr e))))
                     (t nil)))
             (spread (f)
               ;; returns T if it tainted something new
               (let ((changed nil))
                 (when (consp f)
                   (when (and (= (length f) 2) (symbolp (car f)) (car f)
                              (not (member (car f) tainted)) (mentions-p (second f)))
                     (push (car f) tainted) (setf changed t))
                   (when (and (symbolp (car f)) (string-equal (symbol-name (car f)) "SET!")
                              (symbolp (second f)) (not (member (second f) tainted))
                              (mentions-p (third f)))
                     (push (second f) tainted) (setf changed t))
                   (dolist (sub (if (listp (cdr f)) (cdr f) nil))
                     (when (spread sub) (setf changed t)))
                   (when (consp (car f)) (when (spread (car f)) (setf changed t))))
                 changed)))
      (mapc #'walk-sets body)
      (when tainted
        (loop while (some #'identity (mapcar #'spread body)))))
    tainted))

(defun %ad-stale-primal-reads (forms tainted)
  "Endeavour 178.  The TAINTED primal symbols the emitted backward FORMS read outside a LET binding's
   value (where the primal replay recomputes them).  Head positions are skipped: they name operators."
  (let ((found '()))
    (labels ((walk (f)
               (cond
                 ((symbolp f) (when (member f tainted) (pushnew f found)))
                 ((consp f)
                  (if (and (symbolp (car f)) (string-equal (symbol-name (car f)) "LET")
                           (listp (second f)))
                      (mapc #'walk (cddr f))             ; skip the replayed binding values
                      (mapc #'walk (if (listp (cdr f)) (cdr f) nil)))))))
      (mapc #'walk forms))
    found))

(defun %ad-check-loop-carried-primals (binding body local-vars backward-forms)
  "Endeavour 178.  Refuse a loop whose backward body reads a loop-carried primal.  The backward
   replays a loop in FORWARD order and does not re-run the loop's SET!s, so such a primal is STALE:
   the gradient would be silently wrong.  A linear fold (p := p + x) reads none and passes.
   BUG 212: the message names the user's variable, not the version symbol (p%R1) BUG 212's pass made."
  (let ((tainted (%ad-loop-carried-tainted body local-vars)))
    (when tainted
      (let ((stale (%ad-stale-primal-reads backward-forms tainted)))
        (log:debug "178: loop ~a carries ~a; backward reads ~a" binding tainted stale)
        (when stale
          (error 'crisp-compiler-error
                 :message (format nil "Cannot differentiate this loop: ~{~(~a~)~^, ~} ~:[is~;are~] updated by set! across iterations (loop ~(~a~)), and the gradient of the loop body depends on ~:[its~;their~] value at each iteration.  The backward pass replays a loop without those per-iteration values, so the gradient would be wrong.  A running sum (set! p (+ p x)) is supported; a running product, min or max is not yet."
                                  (mapcar #'%bug212-user-name stale) (cdr stale) (write-to-string binding :pretty nil) (cdr stale))
                 :source-location nil))))))

;;;; ----------------------------------------------------------------------
;;;; Endeavour 223 -- soa member places: set! and atomics on (m~ sv i ..)
;;;; See tests/spec/223-soa-vector-autodiff/soa-vector-autodiff.md.
;;;; ----------------------------------------------------------------------

(defun %223-soa-member-place-parts (place)
  "Endeavour 223 gap 2b: when PLACE is a member place (m~ sv i ...) and sv is a kernel parameter
   whose type (from *195-ad-param-types*, bound by generate-backward-walk) is a soa-vector and m
   is a member of its struct, returns (values sv accessor indices).  Otherwise NIL.  The 1-arg
   member VIEW (m~ sv) is not a place and returns NIL.
   Endeavour 224: a vector of structs (AoS, %224-aos-parts) parameter too."
  (when (and (consp place) (symbolp (car place))
             (>= (length place) 3)
             (symbolp (second place)))
    (let* ((acc (car place))
           (aname (symbol-name acc))
           (sv (second place))
           (parts (or (%soa-vector-parts (cdr (assoc sv *195-ad-param-types*)))
                      (%224-aos-parts (cdr (assoc sv *195-ad-param-types*))))))
      (when (and parts
                 (> (length aname) 1)
                 (cl:char= (cl:char aname (1- (length aname))) #\~))
        (let ((member (%soa-find-member (first parts)
                                        (intern (subseq aname 0 (1- (length aname)))
                                                (symbol-package acc)))))
          (log:debug "223: place ~s on soa-vector param ~s (struct ~s) -> member ~s"
                     acc sv (first parts) member)
          (when member
            (values sv acc (cddr place))))))))

(defun %gfw-process-set! (form emit-fn local-adj-fn inputs outputs scratch-tile-syms intermediate-zero kernel-pkg)
  "Backward of a SET! statement.
     (set! (~ OUT i..) v)      -- OUT an output: v_adj += OUT_GRAD[i..]
     (set! (~ IN i..) v)       -- IN an input: refused (only outputs may be written)
     (set! (~ TILE i..) v)     -- a scratch tile: v_adj += TILE_ADJ[i..], then TILE_ADJ[i..] := 0
     (set! (m~ SV i..) v)      -- ENDEAVOUR 223: SV a soa-vector OUTPUT: v_adj += (m~ SV_GRAD i..);
                                  SV a soa-vector INPUT: refused, as for (~ IN ..).
     (set! V x)                -- ENDEAVOUR 178: a scalar local.  x_adj += V_adj, then V_adj := 0
                                  (V is overwritten, so its adjoint before the write is zero).
   A scalar set! reaches here only where BUG 100's versioning could not turn it into a binding --
   in practice a LOOP-CARRIED variable; see %ad-check-loop-carried-primals for the limit."
  (let ((place (cadr form))
        (val (caddr form)))
    (cond
      ((and (consp place) (eq (car place) '~) (symbolp val))
       (let ((target (cadr place))
             (indices (cddr place)))
         (cond
           ((member target outputs)
            (let ((tgt-grad (intern (format nil "~A_GRAD" (symbol-name target))
                                    (symbol-package target))))
              (funcall emit-fn `(set! ,(funcall local-adj-fn val)
                                      (+ ,(funcall local-adj-fn val) (~ ,tgt-grad ,@indices))))))
           ((member target inputs)
            (error "Cannot differentiate: kernel mutates input parameter ~A via (set! (~~ ~A) ...). Only output parameters may be written."
                   target target))
           ((and scratch-tile-syms (gethash target scratch-tile-syms))
            (let ((tgt-adj (%tlc-bwd-adj-name target inputs outputs local-adj-fn kernel-pkg)))
              (funcall emit-fn `(set! ,(funcall local-adj-fn val)
                                      (+ ,(funcall local-adj-fn val) (~ ,tgt-adj ,@indices))))
              (funcall emit-fn `(set! (~ ,tgt-adj ,@indices) ,intermediate-zero))))
           (t nil))))
      ;; 223 gap 2b: (set! (m~ SV i..) v) -- a member write into a soa-vector parameter.
      ((and (consp place) (symbolp val) (%223-soa-member-place-parts place))
       (multiple-value-bind (target acc indices) (%223-soa-member-place-parts place)
         (cond
           ((member target outputs)
            (let ((tgt-grad (intern (format nil "~A_GRAD" (symbol-name target))
                                    (symbol-package target))))
              (log:debug "223: backward of (set! (~s ~s ~{~s~^ ~}) ~s) -> ~s += (~s ~s ...)"
                         acc target indices val (funcall local-adj-fn val) acc tgt-grad)
              (funcall emit-fn `(set! ,(funcall local-adj-fn val)
                                      (+ ,(funcall local-adj-fn val) (,acc ,tgt-grad ,@indices))))))
           ((member target inputs)
            (error "Cannot differentiate: kernel mutates input parameter ~A via (set! (~(~A~) ~A ...) ...). Only output parameters may be written."
                   target acc target))
           (t
            (log:debug "223: soa member write (~s ~s ...) on ~s: neither input nor output -- no adjoint"
                       acc target target)
            nil))))
      ;; 178: (set! V x) of a scalar local
      ((and place (symbolp place) (not (keywordp place)) (not (%ad-literal-symbol-p place))
            (not (member place inputs)) (not (member place outputs)))
       (unless (eq val place)                       ; (set! v v) is a no-op
         (let ((v-adj (funcall local-adj-fn place)))
           (when (and val (symbolp val) (not (keywordp val)) (not (%ad-literal-symbol-p val)))
             (let ((x-adj (funcall local-adj-fn val)))
               (log:debug "178: scalar set! ~a := ~a -> ~a += ~a ; ~a := 0" place val x-adj v-adj v-adj)
               (funcall emit-fn `(set! ,x-adj (+ ,x-adj ,v-adj)))))
           (funcall emit-fn `(set! ,v-adj ,intermediate-zero)))))
      (t nil))))


;;; ======================================================================
;;; Endeavor 147 — BUG 041: a BACKWARD kernel's compiler-allocated SLM was
;;; never zero-initialised.
;;;
;;; MEASURED, on an H100, by 147/05-cuda-scratch-tile.  Forward is
;;; C[i] = F*A[i] staged through an SLM tile, so df/dA[k] = F.  The backward
;;; returned, for F = 2 / 3 / 5:
;;;
;;;     analytical = 10.0 / 21.0 / 55.0        (FD, correctly, = 2 / 3 / 5)
;;;
;;; which is exactly (F*A[1] + 1) * F — i.e. the adjoint tile started life
;;; holding the FORWARD launch's leftover `F*A`, not zero.  Confirmed in the
;;; emitted PTX: the only `st.shared …, 0` in the module is inside the
;;; FORWARD entry (load-tile-at's out-of-bounds identity fill).  The backward
;;; entry contains no zero-store to shared at all.
;;;
;;; This is a latent COMPILER bug, not a runner bug.  No API — OpenCL, Level
;;; Zero or CUDA — guarantees that local/shared memory arrives zeroed, and
;;; NO HOST-SIDE FIX IS POSSIBLE: shared memory has no host-visible address,
;;; the launch APIs expose only a byte SIZE (cuLaunchKernel's sharedMemBytes,
;;; clSetKernelArg / zeKernelSetArgumentValue with a null pointer), and the
;;; allocation is per-BLOCK.  Even a hypothetical zero-at-launch would be
;;; insufficient: once a grid has more blocks than fit resident, block N+1
;;; inherits block N's shared memory inside the SAME launch.  Only the kernel
;;; runs per block, so only the kernel can fix it.
;;;
;;; It was masked on Intel, where each L0 kernel argument gets its own fresh
;;; SLM allocation that happens to read as zero.  Under CUDA there is ONE
;;; dynamic shared window per block, reused across launches, and the forward's
;;; tile sits at exactly the offset the backward's `_ADJ` tile is handed — so
;;; the residue lands precisely on the adjoint.
;;;
;;; THE RULE: **the compiler zeroes what the compiler allocates, in the kernel
;;; the compiler wrote.**  Every SLM scratch object bound in a BACKWARD
;;; kernel's LET is zeroed in that LET's prologue.
;;;
;;; Deliberately NOT the narrower rule "zero the things that are read before
;;; they are fully written".  That one is correct but obliges every future
;;; allocation to be classified correctly forever, and BUG 041 *is* that
;;; obligation silently going unmet since endeavor 111.  The uniform rule is
;;; checkable in one place.  It is also cheap — a workgroup-strided write pass
;;; and one barrier, against a backward that does MMA, primal replay and
;;; atomic scatter to global.  Narrowing a correct baseline later is a safe
;;; optimisation; widening a wrong one is this bug.
;;;
;;; FORWARD kernels are untouched, and that is the seam: a forward tile is
;;; user-visible, the user owns accumulator resets there via fill-tile (135's
;;; C-tile contract, BUG 036), and a blanket zero pass would land on the
;;; matmul hot path.
;;;
;;; The intent was already explicit elsewhere: %mma-ad-adj-init gives a
;;; REGISTER tile adjoint an explicit 0.0 init, with the docstring "an
;;; adjoint always starts at zero".  Scratch never got the same treatment
;;; because make-scratch-* takes no init argument.  So the zeroing has to be a
;;; body form, and `fill-tile` (endeavor 135) is exactly the right one:
;;; workgroup-collective, lowered through workgroup-stride, and already the
;;; sanctioned way to clear a scratch tile.  fill-tile inserts no barrier of
;;; its own ("the caller syncs before reading") — we are that caller, so one
;;; sync-workgroup follows the whole batch.
;;; ======================================================================

;; src/autodiff.lisp
(defparameter *ad-slm-scratch-ctors*
  '("MAKE-SCRATCH-VECTOR" "MAKE-SCRATCH-MATRIX" "MAKE-SCRATCH-TENSOR"
    ;; A ring is ONE rank-(1+N) scratch tensor whose dim 0 IS the slot (see
    ;; analyze-ring-get-expression), so it is a tensor like any other and
    ;; fill-tile describes it directly — one pass clears every slot.  An
    ;; earlier cut of this fix excluded rings on the mistaken belief that
    ;; fill-tile could not name a rank+1 object.
    "MAKE-SCRATCH-VECTOR-RING" "MAKE-SCRATCH-MATRIX-RING" "MAKE-SCRATCH-TENSOR-RING")
  "Constructors whose bindings allocate a fill-tile-able SLM TENSOR.

   A WHITELIST on purpose.  The bindings in a backward LET also include
   things that must NOT be filled: make-async-barrier / -ring bindings are
   mbarrier objects with their own initialisation, not tensors, and
   make-register-tile lives in the GRF — it already receives an explicit 0.0
   init from %mma-ad-adj-init, and after %explode-register-tiles there is no
   whole-tile symbol left for fill-tile to name.  A blacklist would silently
   swallow each new allocator as it is added; this fails closed instead.")

(defun %ad-backward-slm-zero-forms (bindings)
  "Prologue forms zeroing every compiler-allocated SLM scratch object in
   BINDINGS, followed by a single sync-workgroup.  NIL when there are none.

   EVERY such object, not only the AD-minted `<var>_ADJ` ones.  See the
   header note: the narrow rule obliges every future allocation to be
   classified correctly forever, and BUG 041 is that obligation going unmet.

   BINDINGS must be the bindings actually being EMITTED (post
   %ad-rewrite-primal-bindings), not the pre-rewrite list: a rewritten primal
   binding may no longer be an SLM allocation at all.

   Safe with respect to primal replay.  These forms run at the head of the
   LET body, before any replay stages data into a tile, and per BUG 037 a
   replayed primal reads from its ORIGINAL GLOBAL source rather than from
   inherited SLM — so nothing downstream depends on the prior contents."
  (let* ((cl-pkg (find-package :crisp-language))
         (fill-sym (intern "FILL-TILE" cl-pkg))
         (sync-sym (intern "SYNC-WORKGROUP" cl-pkg))
         (set-sym  (intern "SET!" cl-pkg))
         (aref-sym (intern "~" cl-pkg))
         (forms nil))
    (dolist (b bindings)
      (when (and (consp b) (= (length b) 2) (symbolp (car b))
                 (consp (cadr b)) (symbolp (caadr b)))
        (let* ((ctor (symbol-name (caadr b)))
               (elem (second (cadr b)))
               (zero (if (and (symbolp elem) (string-equal (symbol-name elem) "DOUBLE"))
                         (%ad-zero t)
                         (%ad-zero nil))))
          (cond
            ((member ctor *ad-slm-scratch-ctors* :test #'string=)
             (push (list fill-sym (car b) zero) forms))
            ;; A scratch CELL has the same defect and no fill-tile (which
            ;; requires a tensor); one uniform store covers it.
            ((string= ctor "MAKE-SCRATCH-CELL")
             (push (list set-sym (list aref-sym (car b)) zero) forms))))))
    (when forms
      (append (nreverse forms) (list (list sync-sym))))))


(defun %gfw-process-let (form emit-fn process-form-fn bindings augmented-bindings body)
  "BUG 037: the replayed primal bindings now read staged tiles from their ORIGINAL GLOBAL source
   instead of from the (empty) tile, and an unrecoverable primal that the backward actually uses
   is a hard error rather than a silent zero.

   BUG 041 (endeavor 147): every SLM scratch object this LET allocates is
   zeroed before the backward body runs.  See the header note above
   %ad-backward-slm-zero-forms -- shared memory is not guaranteed zero on any
   backend, and under CUDA it demonstrably is not.

   ENDEAVOUR 149: if a primal this LET could not resolve is filled by statements in
   THIS scope's forward body, re-run them here, ahead of the backward body.  The
   replay is spliced in directly and never handed to PROCESS-FORM-FN -- it is primal
   recomputation, not something to differentiate a second time.

   BUG 212: when this let binds a version %bug212-version-scalar-writes minted for a statement that
   set!s a scalar, that statement is re-run (sliced) here too, after the tile replay, so the
   backward body sees the scalar's value after it (%bug212-scope-statement-replay)."
  (declare (ignore form))
  (let ((local-forms nil)
        (inherited-replay-requests (copy-list *ad-replay-pending*)))
    (flet ((local-emit (f) (push f local-forms)))
      (dolist (b (reverse body))
        (funcall process-form-fn b #'local-emit))
      (dolist (b (reverse bindings))
        (when (and (consp b) (= (length b) 2) (symbolp (car b)))
              (funcall process-form-fn b #'local-emit))))
    (let* ((backward-body (nreverse local-forms))
           (emitted-bindings (%ad-rewrite-primal-bindings augmented-bindings))
           (zero-forms (%ad-backward-slm-zero-forms emitted-bindings)))
      (%ad-check-unresolved-primals augmented-bindings backward-body)
      (let ((replay (%ad-replay-forms-for-scope body inherited-replay-requests))
            ;; BUG 212: re-run the statement that set!s a version this let binds
            (stmt-replay (%bug212-scope-statement-replay bindings body)))
        (funcall emit-fn `(let ,emitted-bindings
                            ,@zero-forms
                            ,@replay
                            ,@stmt-replay
                            ,@backward-body))))))

(defun %gfw-process-dotimes (form emit-fn process-form-fn binding body local-vars adjoint-map intermediate-zero)
  "Unchanged except that it publishes the loop variable in *ad-loop-vars* while walking the
   body, so a VJP dispatched inside can ask what coordinate it is being evaluated at.  A
   pipelined ring operand needs this: its primal lives at the CONSUMING iteration, and the
   forward's load sites record other stages' origins.

   ENDEAVOUR 149: a tile re-staged each iteration has no single primal value, so its replay
   belongs HERE -- inside the loop body, ahead of the consumers, evaluated afresh for each
   value of the loop variable.  That falls out of emitting at this scope: the replayed
   statements close over BINDING exactly as the forward's did.

   ENDEAVOUR 172: emits the forward loop's own head (less any +), so a dec-times / by-factor /
   power-step loop replays with its own iteration sequence rather than as a dotimes.

   ENDEAVOUR 178: refuses a loop whose backward body would read a STALE loop-carried primal
   (%ad-check-loop-carried-primals) -- a nonlinear fold over a variable set! across iterations."
  ;; Endeavour 184 D5: a loop that can exit early is refused -- the backward pass replays the loop in
  ;; reverse and needs each thread's trip count, which return-from-loop makes data-dependent.
  (when (%rfl-free-in-forms-p body)
    (error 'crisp-compiler-error
      :message (format nil "--differentiate: a loop that can exit early (~(~a~) containing return-from-loop) is not differentiable yet.  The backward pass replays the loop in reverse, and to do that it needs each thread's per-thread trip count, which an early exit makes data-dependent.  Crisp refuses rather than replaying the wrong iterations.  End the loop by its bound to differentiate it."
                       (%rfl-head-name form))
      :source-location nil))
  (let ((local-forms nil)
        (inherited-replay-requests (copy-list *ad-replay-pending*))
        (*ad-loop-vars* (if (and (consp binding) (symbolp (car binding)))
                            (cons (car binding) *ad-loop-vars*)
                            *ad-loop-vars*)))
    (flet ((local-emit (f) (push f local-forms)))
      (dolist (b (reverse body))
        (funcall process-form-fn b #'local-emit)))
    (%ad-check-loop-carried-primals binding body local-vars local-forms)
    (let ((zero-resets
           (loop for v in local-vars
                 for adv = (gethash v adjoint-map)
                   when adv
                 collect `(set! ,adv ,intermediate-zero)))
          (replay (%ad-replay-forms-for-scope body inherited-replay-requests)))
      (funcall emit-fn `(,(%dotimes-backward-head (car form)) ,binding ,@zero-resets ,@replay ,@(nreverse local-forms))))))



(defun %gfw-process-if (form emit-fn process-form-fn cond-form then-form else-form)
  "Backward of (if COND THEN ELSE): each branch walked on its own, emitted under the same condition.
   BUG 212: refuses a conditional that set!s a replayed version when a branch's derivative reads the
   value before the update (%bug212-check-conditional-replay)."
  (declare (ignore form))
  (let ((then-local nil)
        (else-local nil))
    (when then-form
          (funcall process-form-fn then-form (lambda (f) (push f then-local))))
    (when (and else-form (not (null else-form)))
          (funcall process-form-fn else-form (lambda (f) (push f else-local))))
    (%bug212-check-conditional-replay then-form else-form (append then-local else-local))
    (let ((then-body (cond
                      ((null then-local) nil)
                      ((= (length then-local) 1) (first then-local))
                      (t `(progn ,@(nreverse then-local)))))
          (else-body (cond
                      ((null else-local) nil)
                      ((= (length else-local) 1) (first else-local))
                      (t `(progn ,@(nreverse else-local))))))
      (funcall emit-fn
        (if else-body
            `(if ,cond-form ,(or then-body 'nil) ,else-body)
            `(if ,cond-form ,(or then-body 'nil)))))))


;;; ===================================================================
;;; ANF NORMALIZATION FOR THE BACKWARD WALK  (endeavor 146)
;;;
;;; generate-backward-walk normalizes the flat ANF before walking it.  Every step
;;; below removes a distinction the DERIVATIVE does not care about, so that ONE
;;; VJP serves every scheduling variant of the same mathematics.
;;;
;;; WHY THIS IS A SINGLE SEAM RATHER THAN PER-RULE FIXES.  Endeavor 146 first
;;; patched each emitter that mishandled a register tile — the scalar lowering's
;;; origins, %mma-ad-transposed-stage, the %load-tile-at-bwd scatter — and a
;;; fourth site turned up immediately.  Every backward emitter reads its operands,
;;; shapes and origins from this ANF, so normalizing here fixes all of them at
;;; once, and an emitter added later is correct without knowing this exists.
;;;
;;; THE UNDERLYING FACT, which is easy to re-derive wrongly: the AD walk is a
;;; source-to-source transform that runs BEFORE semantic analysis, while
;;; %explode-register-tiles runs later from the LET analyzer.  A backward replays
;;; the forward's BINDINGS but not its STATEMENTS.  So in the backward a register
;;; tile has no binding (its symbol was replaced by per-lane fragment vars) and a
;;; staged tile is empty.  Scratch tiles keep their bindings, which is why 145's
;;; specs never hit any of this and 142's register-resident operands hit all of it.
;;;
;;; ORDER IS LOAD-BEARING — see %ad-normalize-anf-for-backward.
;;; ===================================================================

;;; ======================================================================
;;; Endeavour 163 defect D — A DEAD SHAPE TEMP REACHED THE ANALYZER AS A CALL.
;;;
;;;     The value 32 is not of type SYMBOL      (155/03)
;;;     The value 64 is not of type SYMBOL      (154/03)
;;;
;;; Both are TILE DIMENSIONS, and the backtrace named the site exactly:
;;;
;;;     0: (ANALYZE-INCOMPLETE-TYPE-ACCESSOR 32 (32 16) ...)
;;;        :CURRENT-COMPILING-FUNCTION FP16_RING_GRAD  :CURRENT-BINDING-NAME %ANF-T-27
;;;
;;; i.e. the backward contained a LET binding `(%ANF-T-27 (32 16))` and the analyzer read
;;; `(32 16)` as a function call with 32 in head position.
;;;
;;; WHY THE TEMP EXISTS.  ANF hoists a bare list argument because it cannot tell a shape from a
;;; call.  `make-register-tile` is on the ANF converter's opaque-argument list so ITS dims survive
;;; inline, but `make-register-tile-ring` is not — which is why this only ever bit RING kernels.
;;;
;;; WHY IT REACHED THE BACKWARD.  %ad-inline-literal-shape-temps substitutes the literal at every
;;; USE and deliberately leaves the binding alone, on the reasoning its own docstring records:
;;; "Leaving the now-dead binding is harmless: the backward contains only what the walk emits."
;;; **That stopped being true when endeavour 149's PRIMAL REPLAY began replaying the forward's
;;; STATEMENTS, bindings included.**  A pass and a later feature each correct alone, wrong
;;; together — and the note explaining why it was safe is exactly where the assumption was
;;; recorded, which is the argument for writing such notes down.
;;;
;;; THE FIX.  Neutralise the dead binding's VALUE to 0 rather than leaving the shape list in
;;; expression position.  The left-hand side is still not rewritten — that would produce the
;;; malformed `((32 16) (32 16))` the original comment warns about.  The binding is dead BY
;;; CONSTRUCTION: every occurrence of the symbol has just been replaced by the literal.
;;;
;;; Structurally inert for any kernel with no hoisted shape temp, which is every kernel that was
;;; already compiling.
;;; ======================================================================
(defun %ad-inline-literal-shape-temps (flat-anf)
  "Substitute every ANF temp bound to a literal list of integers with that literal.

   `(%ANF-T-1 (64 64))` makes %ANF-T-1 a SHAPE, not a value -- the AD engine's shape
   maps require literals and a backward cannot reference a forward-only temp.  A
   binding is only inlined when its value is a non-empty list of integers, which no
   call form can be (a call's head is a symbol).

   The temp's OWN binding is left intact -- rewriting its left-hand side would produce
   the malformed `((64 64) (64 64))`.  Leaving the now-dead binding is harmless: the
   backward contains only what the walk emits."
  (let ((map nil))
    (%mma-ad-walk-forms
     flat-anf
     (lambda (form)
       (when (and (= (length form) 2) (symbolp (first form)) (first form)
                  ;; `'(2 2)` reads as `(QUOTE (2 2))`, which has a BINDING's exact shape.
                  ;; Collecting it made QUOTE a map key; harmless while the binding clause
                  ;; returned the form untouched, fatal once that clause rewrites the value
                  ;; (it produced `(MAKE-TENSOR V INT (QUOTE 0) :STRIDES (QUOTE 0))`).
                  ;; A quoted literal is never an ANF shape temp, so exclude it outright.
                  (not (string-equal (symbol-name (first form)) "QUOTE"))
                  (listp (second form)) (second form)
                  (every #'integerp (second form))
                  (not (assoc (first form) map)))
         (push (cons (first form) (second form)) map))))
    (if (null map)
        flat-anf
        (labels ((walk (f)
                   (cond
                     ((and f (symbolp f))
                      (let ((e (assoc f map))) (if e (cdr e) f)))
                     ((not (consp f)) f)
                     ;; A temp's own binding.  Its left-hand side must NOT be rewritten --
                     ;; that would produce the malformed `((64 64) (64 64))` -- but the VALUE
                     ;; is neutralised to 0.  Endeavour 163 defect D: leaving the dead binding
                     ;; intact stopped being harmless when endeavour 149's PRIMAL REPLAY began
                     ;; replaying the forward's STATEMENTS, bindings included.  The dead
                     ;; `(%ANF-T-27 (32 16))` then reached the analyzer, which read `(32 16)`
                     ;; as a CALL with 32 in head position:
                     ;;     The value 32 is not of type SYMBOL
                     ;; The binding is dead BY CONSTRUCTION -- every occurrence of the symbol
                     ;; has just been substituted with the literal -- so 0 is safe and keeps
                     ;; the binding-list shape the walk expects.
                     ((and (= (length f) 2) (symbolp (first f)) (first f)
                           (assoc (first f) map))
                      (list (first f) 0))
                     (t (mapcar #'walk f)))))
          (mapcar #'walk flat-anf)))))

(defun %ad-canonicalize-wgmma (form)
  "Rewrite Hopper wgmma forms to their synchronous MMA equivalents for the backward walk.

     (V (make-wgmma-accumulator T (M N) INIT))
       -> (V (make-register-tile T (M N) INIT))

     (wgmma-accumulate-via-tile (WM WN WK) D A B ...)
       -> (mma-accumulate-via-tile (NM NN NK) D A B ...)

   where (NM NN NK) is %spv-mma-shape -- the active profile's NATIVE instruction shape.
   The wgmma argument is a WARPGROUP TILE shape and is not a legal sync-MMA instruction
   shape; substituting the native one is what makes the emitted backward compilable.
   The VJP takes Mt/Nt/Kt from the tiles' dims-map entries, never from this argument,
   so tile geometry and the derivative are unaffected.

   Trailing keys (:swizzle and friends) are preserved; the via-tile VJP destructures
   (SHAPE C A B &rest ignored).

   Structural no-op for any kernel without wgmma."
  (let* ((cl (find-package :crisp-language))
         (mrt (intern "MAKE-REGISTER-TILE" cl))
         (msm (intern "MAKE-SCRATCH-MATRIX" cl))
         (mvt (intern "MMA-ACCUMULATE-VIA-TILE" cl)))
    (labels ((head-is (f name)
               (and (consp f) (symbolp (first f))
                    (string-equal (symbol-name (first f)) name)))
             (native-shape ()
               (multiple-value-bind (m n k) (%spv-mma-shape) (list m n k)))
             (walk (f)
               (cond
                 ((not (consp f)) f)
                 ((head-is f "MAKE-WGMMA-ACCUMULATOR")
                  ;; Endeavour 163: a wgmma accumulator is WARPGROUP-wide (128 threads); a
                  ;; sync-MMA register tile is PER-WARP.  Rewriting one to the other at the SAME
                  ;; shape asks a single thread for 512 registers against a budget of 255, and
                  ;; the fit check refuses the BACKWARD (measured: the refusal fires while
                  ;; compiling WGMMA_TWO_WG_GRAD, and the accumulator symbol appears ZERO times
                  ;; in the assembled backward -- it is dead there).
                  ;;
                  ;; So when it does not fit, canonicalise to SLM instead.  The backward never
                  ;; wanted it in registers: the VJP stages dC into SLM immediately, and this is
                  ;; the same rule already applied to the ADJOINT by %mma-ad-adj-init -- both now
                  ;; ask %mma-ad-accumulator-fits-registers-p, so the two cannot disagree.
                  ;; make-scratch-matrix takes (ELEM DIMS) and no init, hence the shorter form.
                  (let* ((args (mapcar #'walk (rest f)))
                         (dims (second args)))
                    (if (%mma-ad-accumulator-fits-registers-p dims)
                        (cons mrt args)
                        (list msm (first args) dims))))
                 ((head-is f "WGMMA-ACCUMULATE-VIA-TILE")
                  (list* mvt (native-shape) (mapcar #'walk (cddr f))))
                 (t (mapcar #'walk f)))))
      (walk form))))

(defun %ad-register-ring-dims-map (flat-anf)
  "Alist SYM -> (d0 d1) for every `(make-register-tile-ring T (D0 D1) ...)` binding.

   Must be computed from the ORIGINAL anf, BEFORE %ad-canonicalize-register-rings turns
   these into scratch rings -- afterwards they are indistinguishable from rings the user
   really wrote as scratch, whose extents must be left alone."
  (let ((acc nil))
    (%mma-ad-walk-forms
     flat-anf
     (lambda (form)
       (when (and (= (length form) 2) (symbolp (first form))
                  (consp (second form)) (symbolp (first (second form)))
                  (string-equal (symbol-name (first (second form)))
                                "MAKE-REGISTER-TILE-RING")
                  (let ((d (third (second form))))
                    (and (listp d) d (every #'integerp d)))
                  (not (assoc (first form) acc)))
         (push (cons (first form) (third (second form))) acc))))
    (nreverse acc)))

(defun %ad-normalize-ring-view-extents (form ring-dims)
  "Replace `(~ (extents~ (ring-get RING I)) J)` with RING's compile-time per-slot extent J,
   emitted as `(to-ulong N)`, for every RING in RING-DIMS.

   Every slot of a ring has the ring's element shape (138), so the slot index is irrelevant
   to the answer and is not examined.  The ULONG wrap is required for the same reason as in
   %ad-normalize-register-extents: these reads sit inside `(* (to-ulong G) <extent>)`.

   No-op when RING-DIMS is empty."
  (if (null ring-dims)
      form
      (let ((tu (intern "TO-ULONG" (find-package :crisp-language))))
        (labels ((ring-base (f)
                   ;; (ring-get SYM i) -> SYM, else NIL
                   (and (consp f) (symbolp (first f))
                        (string-equal (symbol-name (first f)) "RING-GET")
                        (symbolp (second f))
                        (second f)))
                 (static-extent (f)
                   (and (consp f) (= (length f) 3)
                        (symbolp (first f))
                        (string-equal (symbol-name (first f)) "~")
                        (consp (second f))
                        (symbolp (first (second f)))
                        (string-equal (symbol-name (first (second f))) "EXTENTS~")
                        (integerp (third f))
                        (let ((base (ring-base (second (second f)))))
                          (and base
                               (nth (third f) (cdr (assoc base ring-dims)))))))
                 (walk (f)
                   (cond ((not (consp f)) f)
                         ((static-extent f) (list tu (static-extent f)))
                         (t (mapcar #'walk f)))))
          (walk form)))))

(defun %ad-canonicalize-register-rings (form)
  "Rewrite `(make-register-tile-ring T (M N) :ring-count N :operand :a)` to
   `(make-scratch-matrix-ring T (M N) :ring-count N)` for the backward walk.

   A ring of MMA operand tiles has the same adjoint requirement a single operand tile
   has (Gap 4): every consumer indexes the adjoint as memory.  A ring being rank+1
   scratch, the scratch matrix ring is that answer one dimension up, and it is a form
   the AD engine has understood since 138.

   :operand is dropped -- it picks a GRF fragment layout, which scratch has no use for.
   :ring-count is kept; it is the ring's real depth.

   The replacement symbol is resolved in :crisp.compiler, where the defmacro lives, so
   the analyzer actually macroexpands what we emit.

   Structural no-op for any kernel without register-tile rings."
  (let* ((cc (find-package :crisp.compiler))
         (msmr (or (find-symbol "MAKE-SCRATCH-MATRIX-RING" cc)
                   (intern "MAKE-SCRATCH-MATRIX-RING" cc))))
    (labels ((drop-operand (keys)
               ;; keys is a flat &key plist tail; drop the :operand pair only.
               (cond ((null keys) nil)
                     ((and (symbolp (first keys))
                           (string-equal (symbol-name (first keys)) "OPERAND"))
                      (drop-operand (cddr keys)))
                     (t (cons (first keys) (drop-operand (rest keys))))))
             (walk (f)
               (cond
                 ((not (consp f)) f)
                 ((and (symbolp (first f))
                       (string-equal (symbol-name (first f)) "MAKE-REGISTER-TILE-RING"))
                  (list* msmr (second f) (third f) (drop-operand (cdddr f))))
                 (t (mapcar #'walk f)))))
      (walk form))))

(defun %ad-register-tile-dims-map (flat-anf)
  "Alist SYM -> (d0 d1 ...) for every `(V (make-register-tile T (D0 D1) INIT ...))`
   binding anywhere in FLAT-ANF, including nested bodies.

   Deliberately NARROWER than %mma-ad-tile-dims-map: only register tiles, because only
   they lose their binding before the backward is analysed.  Scratch tiles keep their
   runtime extents~ and must be left exactly as they are."
  (let ((acc nil))
    (%mma-ad-walk-forms
     flat-anf
     (lambda (form)
       (when (and (= (length form) 2) (symbolp (first form))
                  (consp (second form)) (symbolp (first (second form)))
                  (string-equal (symbol-name (first (second form))) "MAKE-REGISTER-TILE")
                  (let ((d (third (second form))))
                    (and (listp d) d (every #'integerp d)))
                  (not (assoc (first form) acc)))
         (push (cons (first form) (third (second form))) acc))))
    (nreverse acc)))

(defun %ad-normalize-register-extents (form reg-dims)
  "Replace every `(~ (extents~ TILE) I)` where TILE is a register tile in REG-DIMS
   with its compile-time extent, emitted as `(to-ulong N)`.

   The ULONG wrap is required: extents~ yields ULONG and these reads sit inside
   `(* (to-ulong G) <extent>)`, while a Lisp integer literal reads as Crisp INT --
   a bare literal gives `Cannot operate on ULONG and INT`.

   Any form that does not match is returned structurally unchanged, so this is a
   no-op for every kernel with no register tiles."
  (if (null reg-dims)
      form
      (let ((tu (intern "TO-ULONG" (find-package :crisp-language))))
        (labels ((static-extent (f)
                   (and (consp f) (= (length f) 3)
                        (symbolp (first f))
                        (string-equal (symbol-name (first f)) "~")
                        (consp (second f))
                        (symbolp (first (second f)))
                        (string-equal (symbol-name (first (second f))) "EXTENTS~")
                        (symbolp (second (second f)))
                        (integerp (third f))
                        (nth (third f) (cdr (assoc (second (second f)) reg-dims)))))
                 (walk (f)
                   (cond ((not (consp f)) f)
                         ((static-extent f) (list tu (static-extent f)))
                         (t (mapcar #'walk f)))))
          (walk form)))))

(defun %ad-canonicalize-warp-specialization (form)
  "Rewrite every `(with-warp-specialization ...)` in FORM to the warp-id-gated let/if that
   the ANALYZER produces — by calling the analyzer's own %lower-warp-specialization rather
   than re-implementing it.

   WHY THE WALK NEEDS THIS.  with-warp-specialization is not a macro; it is handled by
   analyze-with-warp-specialization-expression, and the AD walk runs BEFORE semantic
   analysis.  So the walk sees the raw construct and reads a role block `(:consumer ...)`
   as a call to a function named CONSUMER — which is exactly the error 139/02, /05 and /06
   reported, and why they were mislabelled 'warp specialization is forward-only'.

   REUSE, NOT SUBSTITUTION — the distinction matters and the two live side by side in this
   chain.  %ad-canonicalize-wgmma SUBSTITUTES: the backward deliberately uses a different
   instruction from the forward (sync MMA rather than warpgroup-async), because a backward
   is under no obligation to schedule itself the way its forward did.  Warp specialization
   is the opposite case: the backward wants the SAME expansion the forward gets, just
   earlier.  Calling the analyzer's lowering is what keeps the two paths from drifting; a
   second hand-written copy here would eventually produce a gradient that is correct for a
   kernel nobody runs.

   Recurses into the result so a nested construct is lowered too; terminates because the
   lowered form no longer has WITH-WARP-SPECIALIZATION at its head."
  (labels ((walk (f)
             (cond
               ((not (consp f)) f)
               ((and (symbolp (first f))
                     (string-equal (symbol-name (first f)) "WITH-WARP-SPECIALIZATION"))
                ;; :gated nil — the backward does not honour the role split.  See
                ;; %lower-warp-specialization for why, and the 146 endeavor doc for the
                ;; limitation this carries.
                (walk (%lower-warp-specialization f nil :gated nil)))
               (t (mapcar #'walk f)))))
    (walk form)))

(defun %ad-normalize-anf-for-backward (flat-anf)
  "Apply every backward-walk ANF normalization, in the one order that works.

     1. literal shape temps -> inlined       (%ad-inline-literal-shape-temps)
     2. wgmma -> sync MMA                    (%ad-canonicalize-wgmma)
     3. register ring VIEW extents~ -> literals
                                             (%ad-normalize-ring-view-extents)
     4. register-tile ring -> scratch ring   (%ad-canonicalize-register-rings)
     5. register-tile extents~ -> literals   (%ad-normalize-register-extents)

   NOTE: with-warp-specialization is NOT normalized here.  It has to be lowered before
   anf-transform runs (see the call to %ad-canonicalize-warp-specialization in
   src/macros.lisp), because ANF would otherwise hoist its role bodies out and lose the
   warp gating entirely — by the time this function sees flat-anf the damage is done.

   ORDER, and why each constraint is real:

   (1) FIRST, so every shape test below sees literals rather than ANF temps.  Only
       make-register-tile is on the ANF converter's opaque-argument list, so a wgmma
       accumulator's dims arrive as `(%ANF-T-1 (64 64))` and every shape map — which
       tests `(every #'integerp dims)` — would reject them.

   (3) MUST precede (4).  Once a register-tile ring has become a scratch ring it is
       indistinguishable from one the user actually wrote, and a genuine scratch ring's
       binding DOES survive into the backward, so its runtime extents~ must be preserved.
       Devirtualizing those would change specs that pass for the right reason (138, 145/18).

   (2) precedes (5) for the mirror-image reason: a wgmma accumulator is a make-register-tile
       by then, so it must be in the register-tile map that (5) builds.

   Returns FLAT-ANF structurally unchanged for any kernel using none of these forms."
  (let* ((inlined   (%ad-inline-literal-shape-temps flat-anf))
         (canonical (%ad-canonicalize-wgmma inlined))
         (ringfixed (%ad-normalize-ring-view-extents
                     canonical
                     (%ad-register-ring-dims-map canonical)))
         (deringed  (%ad-canonicalize-register-rings ringfixed)))
    (%ad-normalize-register-extents deringed
                                    (%ad-register-tile-dims-map deringed))))

(defun %ad-ring-ctor-bindings (flat-anf)
  "Alist SYM -> CONSTRUCTOR for every ring binding in FLAT-ANF.

   Run on the CANONICALIZED anf, so register-tile rings have already become scratch
   matrix rings and only the scratch ring constructors need matching here."
  (let ((acc nil))
    (%mma-ad-walk-forms
     flat-anf
     (lambda (form)
       (when (and (= (length form) 2) (symbolp (first form))
                  (consp (second form)) (symbolp (first (second form)))
                  (member (symbol-name (first (second form)))
                          '("MAKE-SCRATCH-VECTOR-RING" "MAKE-SCRATCH-MATRIX-RING"
                            "MAKE-SCRATCH-TENSOR-RING")
                          :test #'string=)
                  (not (assoc (first form) acc)))
         (push (cons (first form) (second form)) acc))))
    (nreverse acc)))

(defun %ad-form-mentions-p (form sym)
  "T if SYM occurs anywhere in FORM."
  (cond ((eq form sym) t)
        ((not (consp form)) nil)
        (t (some (lambda (f) (%ad-form-mentions-p f sym)) form))))



;;; ----------------------------------------------------------------------
;;; BUG 041, part 2: the TOP-LEVEL adjoint allocation site.
;;;
;;; The %gfw-process-let fix above covers a tile bound in a NESTED let.  It
;;; did not fix 147/05, because ANF lifts that kernel's `(let ((tile …)))`
;;; to a top-level flat-anf form, so the adjoint is allocated by the
;;; `scratch-adj-bindings` collection inside generate-backward-walk
;;; (src/autodiff.lisp ~2056) and bound in the backward's OUTER let instead.
;;; Both sites allocate adjoints; both therefore need the zeroing.
;;;
;;; FOLD-BACK NOTE: the new fixup is hung off %ad-ensure-ring-adj-bindings
;;; only because that is the last function generate-backward-walk calls on
;;; its assembled result and is reachable from an overlay.  It does not
;;; belong to rings.  When this is folded into src/, delete the wrapper and
;;; call %ad-zero-backward-slm directly at generate-backward-walk's exit
;;; (right beside the existing %ad-ensure-ring-adj-bindings call), leaving
;;; the ring function exactly as it was in src/autodiff.lisp:1515.
;;; ----------------------------------------------------------------------

;; src/autodiff.lisp
(defun %ad-zero-backward-slm (backward)
  "Prepend SLM zeroing to BACKWARD's outer LET.  Returns BACKWARD unchanged
   when it is not a LET or allocates no SLM scratch.  See the BUG 041 header
   above."
  (if (not (and (consp backward) (symbolp (first backward))
                (string-equal (symbol-name (first backward)) "LET")))
      backward
      (let ((zero-forms (%ad-backward-slm-zero-forms (second backward))))
        (if (null zero-forms)
            backward
            (list* (first backward)
                   (second backward)
                   (append zero-forms (cddr backward)))))))

;; src/autodiff.lisp  (wrapper -- see FOLD-BACK NOTE above)
(defun %ad-ensure-ring-adj-bindings (backward flat-anf kernel-pkg)
  "Add a paired `<RING>_ADJ` binding to BACKWARD's outer LET for every ring the backward
   NAMES but does not BIND.

   Only rings actually mentioned get a binding, so a kernel whose backward never touches
   a ring is returned untouched.

   The adjoint is the forward ring's own constructor, used verbatim: a ring adjoint is a
   ring of identical shape, which is what makes `(ring-get R_ADJ i)` the adjoint of
   `(ring-get R i)` (see %tlc-bwd-adj-name).  Deliberately NOT routed through
   %mma-ad-adj-init -- its %promote-scratch-init-for-ad branch does not understand ring
   constructors and reduces them to the stub type `(TENSOR FLOAT)`.  No promotion is
   needed regardless: these rings are float already.

   BUG 041 (endeavor 147): also runs %ad-zero-backward-slm on the way out."
  (%ad-zero-backward-slm
   (if (not (and (consp backward) (symbolp (first backward))
                 (string-equal (symbol-name (first backward)) "LET")))
       backward
       (let* ((bindings (second backward))
              (bound (mapcar (lambda (b) (if (consp b) (first b) b)) bindings))
              (missing
               (loop for (sym . ctor) in (%ad-ring-ctor-bindings flat-anf)
                     for adj = (intern (format nil "~A_ADJ" (symbol-name sym))
                                       (or kernel-pkg (symbol-package sym)))
                     when (and (not (member adj bound))
                               (%ad-form-mentions-p (cddr backward) adj))
                       collect (list adj ctor))))
         (if (null missing)
             backward
             (list* (first backward)
                    (append missing bindings)
                    (cddr backward)))))))


;;; ------------------------------------------------------------------------------------------
;;; generate-backward-walk, decomposed (refactor-oct, 2026-10-16).  These were inline in its 550-line
;;; body; each is MOVED, not rewritten, and calls LOCAL-ADJ in the original order -- the final
;;; assembly iterates ADJOINT-MAP, so the order adjoints are first named is part of the output.
;;; %GBW-* build the walk's setup and its result; %GFW-* (the existing prefix for process-form's
;;; clause bodies) handle one form kind each.
;;; ------------------------------------------------------------------------------------------

(defun %gbw-record-temp-entries (flat-anf kernel-pkg)
  "Every (TEMP (%construct-struct RECORD ...)) binding in FLAT-ANF whose RECORD is a record or struct,
   as (TEMP . ((FIELD-NAME . TEMP_FIELD_ADJ) ...)) -- the per-field adjoint names of a record temp."
  (remove nil
          (loop for form in flat-anf
                  when (and (consp form) (= (length form) 2)
                            (symbolp (car form))
                            (consp (cadr form))
                            (symbolp (caadr form))
                            (string-equal (symbol-name (caadr form)) "%CONSTRUCT-STRUCT"))
                collect
                  (let* ((temp-sym (car form))
                         (expr (cadr form))
                         (record-name (second expr))
                         (pkg (or kernel-pkg (symbol-package temp-sym))))
                    (when (or (%crisp-record-type-p record-name)
                              (%crisp-struct-type-p record-name))
                          (let* ((fields (%get-record-runtime-fields record-name))
                                 (field-alist
                                  (loop for (fname ftype) in fields
                                        collect (cons (symbol-name fname)
                                                      (intern (format nil "~a_~a_ADJ"
                                                                (symbol-name temp-sym)
                                                                (symbol-name fname))
                                                              pkg)))))
                            (cons temp-sym field-alist)))))))

(defun %gbw-record-field-adjs-table (record-temp-entries)
  "*RECORD-PARAM-FIELD-ADJS* (the kernel's record PARAMETERS) merged with RECORD-TEMP-ENTRIES (its
   record TEMPS) into one fresh EQ table, or NIL when there is neither."
  (let ((ht (when (or record-temp-entries *record-param-field-adjs*)
                  (make-hash-table :test 'eq))))
    (when ht
          (when *record-param-field-adjs*
                (maphash (lambda (k v) (setf (gethash k ht) v))
                         *record-param-field-adjs*))
          (dolist (entry record-temp-entries)
            (setf (gethash (car entry) ht) (cdr entry))))
    ht))

(defun %gbw-baseptr-sources (flat-anf)
  "Endeavor 123 (FFI-AD): each pointer temp bound via (T (base-ptr~ SRC)) -> SRC, so a foreign call's
   pointer argument can route its shadow to <SRC>_GRAD."
  (let ((ht (make-hash-table :test 'eq)))
    (loop for form in flat-anf
            when (and (consp form) (= (length form) 2)
                      (symbolp (car form))
                      (consp (cadr form)) (symbolp (caadr form))
                      (string-equal (symbol-name (caadr form)) "BASE-PTR~")
                      (symbolp (second (cadr form))))
          do (setf (gethash (car form) ht) (second (cadr form))))
    ht))

(defun %gbw-float-tensor-inputs (inputs input-types)
  "The kernel inputs whose type is a float tensor, as an EQ table INPUT -> TYPE.
   Endeavour 223: a soa-vector input too.  Like a tensor input it has a <sv>_GRAD buffer (E1: the
   same view over S_ADJ), so it must never mint a SCALAR adjoint, and its member reads (m~ sv i)
   route into (m~ sv_GRAD i) -- see %223-soa-member-read-parts.
   Endeavour 224: a vector of structs (AoS) input too: <av>_GRAD is a vector of S_ADJ."
  (let ((ht (make-hash-table :test 'eq)))
    (loop for sym in inputs
          for typ in input-types
            when (or (%crisp-float-tensor-type-p typ)
                     (%soa-vector-parts typ)
                     (%224-aos-parts typ))
          do (setf (gethash sym ht) typ))
    ht))

(defun %gbw-scratch-tile-syms (flat-anf)
  "Bug 032: the symbols bound via make-scratch-vector / -matrix / -tensor / -cell anywhere in
   FLAT-ANF, as an EQ table SYM -> T, so the `~` and SET! backward cases can route indexed accesses on
   them to their _ADJ tensor instead of polluting the scalar adjoint-map."
  (let ((ht (make-hash-table :test 'eq)))
    (loop for form in flat-anf
            when (and (consp form) (= (length form) 2)
                      (symbolp (car form))
                      (consp (cadr form)) (symbolp (caadr form))
                      (member (symbol-name (caadr form))
                              '("MAKE-SCRATCH-VECTOR" "MAKE-SCRATCH-MATRIX"
                                                      "MAKE-SCRATCH-TENSOR" "MAKE-SCRATCH-CELL")
                              :test #'string=))
          do (setf (gethash (car form) ht) t))
    ht))

(defun %gfw-hof-inline-backward (fn args v adjoint-map emit-fn local-adj-fn scratch-tile-syms)
  "Differentiates a call (V := (FN ARGS...)) of a higher-order function by INLINING it: the HOF's body
   is instantiated with the concrete function argument, ANF-flattened, and walked backwards here, its
   return variables seeded with V's adjoint.  Nested HOF calls recurse with the same context."
  (let* ((hof-data (gethash fn *differentiable-hof-store*)))
    (unless hof-data
      (error "HOF ~A not found in *differentiable-hof-store*" fn))
    (let* ((param-syms (getf hof-data :param-syms))
           (fn-param-idx (getf hof-data :fn-param-idx))
           (body-forms (getf hof-data :body-forms))
           (fn-arg (nth fn-param-idx args))
           (concrete-fn (cond
                         ((and (consp fn-arg) (eq (car fn-arg) 'function))
                           (cadr fn-arg))
                         ((symbolp fn-arg) fn-arg)
                         (t nil))))
      (unless concrete-fn
        (error "Cannot inline-differentiate HOF ~A:  could not resolve concrete fn from arg ~A" fn fn-arg))
      (let* ((fn-param (nth fn-param-idx param-syms))
             (subst-alist
              (loop for p in param-syms
                    for a in args
                    for i from 0
                      unless (= i fn-param-idx)
                    collect (cons p a)))
             (subst-body (mapcar (lambda (f) (%subst-form f subst-alist)) body-forms))
             (concrete-body (mapcar (lambda (f) (%remove-funcall f fn-param concrete-fn))
                                subst-body))
             (anf-body (mapcar #'anf-transform concrete-body))
             (hof-flat (flatten-anf-body anf-body))
             (hof-flat-norm
              (let ((last-f (car (last hof-flat))))
                (if (or (symbolp last-f)
                        (and (consp last-f) (eq (first last-f) 'return)))
                    hof-flat
                    (let ((ret-sym (intern (format nil "%HOF_RET_~A" (symbol-name v))
                                           (symbol-package v))))
                      (append (butlast hof-flat)
                        (list (list ret-sym last-f) ret-sym))))))
             (return-vars (%extract-return-vars hof-flat-norm)))
        (dolist (rv return-vars)
          (setf (gethash rv adjoint-map) (funcall local-adj-fn v)))
        (dolist (hf-form (reverse hof-flat-norm))
          (when (and (consp hf-form) (= (length hf-form) 2) (symbolp (car hf-form)))
                (let ((hv (car hf-form))
                      (hexpr (cadr hf-form)))
                  (%handle-single-value-backward
                   hv hexpr adjoint-map emit-fn local-adj-fn
                   :hof-handler-fn (lambda (f a vv)
                                     (%gfw-hof-inline-backward f a vv adjoint-map emit-fn
                                                               local-adj-fn scratch-tile-syms))
                   :error-on-unknown t
                   :tensor-inputs-ht nil
                   :scratch-tile-syms scratch-tile-syms))))))))

(defun %gfw-tile-at-backward-form (bwd-name form inputs outputs local-adj-fn kernel-pkg)
  "Phase 1c: the backward of a LOAD-TILE-AT (BWD-NAME %LOAD-TILE-AT-BWD) or STORE-TILE-AT
   (%STORE-TILE-AT-BWD) statement FORM -- (BWD (adj (second FORM)) (adj (third FORM)) ORIGINS
   [:transpose V]).  The two forward forms share this shape: load is (SRC TILE ...), store is
   (TILE DEST ...), and their backwards take the two adjoints in that same order."
  (let* ((a (second form))
         (b (third form))
         (origins (fourth form))
         (key-args (nthcdr 4 form))
         (transpose-v (%tlc-extract-transpose-key key-args))
         (a-adj (%tlc-bwd-adj-name a inputs outputs local-adj-fn kernel-pkg))
         (b-adj (%tlc-bwd-adj-name b inputs outputs local-adj-fn kernel-pkg))
         (bwd-sym (intern bwd-name (find-package :crisp-language))))
    (if transpose-v
        (list bwd-sym a-adj b-adj origins :transpose transpose-v)
        (list bwd-sym a-adj b-adj origins))))

(defun %gfw-register-tile-store-backward-form (form inputs outputs local-adj-fn kernel-pkg)
  "Endeavor 145 P3b: the backward of storing a REGISTER accumulator tile -- seed the accumulator's
   adjoint from the destination's, fragment by fragment.  The origin coords are unscaled first: the
   store-tile macro multiplied the tile-ID by (~ (extents~ TILE) i), which is meaningless for a
   register tile -- the tile-ID inside is what we want."
  (let* ((tile (second form))
         (dest (third form))
         (origins (mapcar #'%mma-ad-unscale-tile-origin
                          (fourth form)))
         (tile-adj (%tlc-bwd-adj-name tile inputs outputs local-adj-fn kernel-pkg))
         (dest-adj (%tlc-bwd-adj-name dest inputs outputs local-adj-fn kernel-pkg))
         (bwd-sym (intern "%LOAD-REGISTER-TILE-ACC"
                          (find-package :crisp-language))))
    (log:debug "145 P3b register-tile store bwd: ~a <- ~a origins=~a"
               tile-adj dest-adj origins)
    (list bwd-sym tile-adj dest-adj origins)))

(defun %gfw-when-unless-as-if (form)
  "Bug 032 fix part 2: (when C B...) as (if C B' nil) and (unless C B...) as (if C nil B'), where B' is
   the body as one form (a PROGN when it has several).  WHEN and UNLESS were not handled by the AD
   walker, so any forms inside them (including the load/store-tile-at inner body's set!s after
   workgroup-stride expansion) were silently dropped; the IF case handles the rest."
  (let* ((pkg (find-package :crisp-language))
         (if-sym (intern "IF" pkg))
         (progn-sym (intern "PROGN" pkg))
         (cond-form (cadr form))
         (body (cddr form))
         (then (cond ((null body) 'nil)
                     ((= (length body) 1) (first body))
                     (t (cons progn-sym body)))))
    (if (string-equal (symbol-name (car form)) "WHEN")
        (list if-sym cond-form then 'nil)
        (list if-sym cond-form 'nil then))))

(defun %gfw-process-void-sub-fn-call (form emit-fn process-form-fn local-adj-fn)
  "BUG 038: the backward of an ordinary differentiable SUB-FUNCTION called as a VOID STATEMENT.
   Prefers INLINING the callee's body: it needs no companion, so it is immune to every way companion
   generation can quietly decline, and it gives the body's statements (load-tile above all) the same
   treatment they would get in a kernel.  Falls back to the companion when there is no body to inline
   -- notably FFI, and recursion.  Void, so there is no return seed."
  (let* ((fn (car form))
         (info (gethash fn *differentiable-functions*)))
    (log:debug "038: void sub-fn call backward for ~a" fn)
    (unless (%ad-inline-sub-fn-backward fn (cdr form)
                                        emit-fn process-form-fn)
      (%emit-sub-fn-backward fn (cdr form)
                             (getf info :bkwd-name)
                             nil
                             (getf info :n-float-params)
                             (symbol-package fn)
                             emit-fn local-adj-fn "BW"))))

(defun %gfw-process-multi-value-binding (form emit-fn local-adj-fn)
  "The backward of a multi-value binding (V1 V2 ... (FN ARGS...)) whose FN is a registered
   differentiable function: one backward call seeded with every result variable's adjoint.  A
   foreign FN (Endeavor 123, FFI-AD) routes through the shadow-aware emitter."
  (let* ((result-vars (butlast form))
         (expr (car (last form))))
    (when (and (consp expr)
               (symbolp (car expr))
               (gethash (car expr) *differentiable-functions*))
          (let* ((fn (car expr))
                 (args (cdr expr))
                 (info (gethash fn *differentiable-functions*))
                 (bkwd (getf info :bkwd-name))
                 (n-fp (getf info :n-float-params))
                 (pkg (symbol-package (car result-vars)))
                 (t-adjs (mapcar local-adj-fn result-vars)))
            (if (getf info :foreign)
                (%emit-foreign-backward fn args t-adjs pkg
                                        emit-fn local-adj-fn)
                (%emit-sub-fn-backward fn args bkwd t-adjs n-fp pkg
                                       emit-fn local-adj-fn "BW"))))))

(defun %gbw-emit-input-grad-writes (inputs input-types any-output-double kernel-pkg emit-fn local-adj-fn)
  "After the reverse walk: write each scalar / cell input's adjoint to its <INPUT>_GRAD.  Tensor (and,
   endeavour 223, soa-vector) inputs are written by the walk itself.  Endeavor 124 (AD issues) C: under ANY-OUTPUT-DOUBLE the adjoint
   runs in double, but a float/small-int input's grad cell is float -- down-cast at the write to match."
  (loop for in in inputs
        for in-type in input-types do
          (let* ((in-grad (intern (format nil "~A_GRAD" (symbol-name in))
                                  (or kernel-pkg (symbol-package in))))
                 (canon-type (canonicalize-type-specifier
                              (if (listp in-type) in-type (list in-type))))
                 (is-cell-input
                  (and (consp canon-type)
                       (string-equal (symbol-name (first canon-type)) "CELL")))
                 (is-tensor-input
                  (or (%crisp-float-tensor-type-p in-type)
                      (%crisp-integer-tensor-type-p in-type)
                      ;; Endeavour 223: a soa-vector's gradient is written by the walk itself
                      ;; ((atomic-add! (m~ sv_GRAD i) ..)), as a tensor's is -- no scalar epilogue.
                      (%soa-vector-parts in-type)
                      ;; Endeavour 224: so is a vector of structs' ((atomic-add! (m~ av_GRAD i) ..)).
                      (%224-aos-parts in-type)))
                 (is-scalar-wrapped
                  (and (not is-cell-input) (not is-tensor-input)
                       (or (%crisp-integer-scalar-type-p in-type)
                           (%crisp-float-type-p in-type)))))
            (let ((write-val
                   (if (and any-output-double
                            (not (%ad-promotes-to-double-p in-type))
                            (or is-cell-input is-scalar-wrapped))
                       `(to-float ,(funcall local-adj-fn in))
                       (funcall local-adj-fn in))))
              (cond
               (is-tensor-input nil)
               (is-cell-input (funcall emit-fn `(set! (~ ,in-grad) ,write-val)))
               (is-scalar-wrapped (funcall emit-fn `(set! (~ ,in-grad) ,write-val)))
               (t (funcall emit-fn `(set! ,in-grad ,write-val))))))))

(defun %gbw-assemble-backward (adjoint-map backward-forms flat-anf inputs input-types
                               any-output-double kernel-pkg)
  "The backward AST: one LET binding every adjoint the walk named (zeroed at its type) and the paired
   <var>_ADJ scratch for each make-scratch-* / make-register-tile binding, around BACKWARD-FORMS (which
   were pushed, so they are reversed here).  Then the Endeavour 146 ring-adjoint fixup, the
   Endeavour 149 top-level primal replay, and dead-scratch pruning.
   Endeavour 225 (BUG 209): also plans the replay of the top-level statements that fill a scratch
   tile a top-level primal binding reads (*225-top-level-replay*, %225-plan-top-level-replay)."
  (let* ((typed-zero-for
          (lambda (orig-sym)
            (let* ((idx (position orig-sym inputs))
                   (in-type (when idx (nth idx input-types))))
              ;; Endeavor 124 (AD issues) C: when ANY output promotes to
              ;; double, the whole backward chain runs in double — INCLUDING
              ;; float-input adjoints — so the adjoint accumulations don't mix
              ;; float and double. The narrower grad cell is reconciled by a
              ;; down-cast at the grad-cell write (%gbw-emit-input-grad-writes).
              (cond
               (in-type
                 (%ad-zero (or (%ad-promotes-to-double-p in-type) any-output-double)))
               (any-output-double (%ad-zero t))
               (t (%ad-zero nil))))))
         (local-bindings (loop for v being the hash-keys of adjoint-map
                               using (hash-value adv)
                               collect `(,adv ,(funcall typed-zero-for v))))
         ;; Phase 1c: auto-allocate <var>_ADJ paired scratch
         ;; tensors for each make-scratch-* binding in flat-anf.
         ;; The forward let-bindings already give us <var>; the
         ;; backward wants both <var> and <var>_ADJ.
         ;; Phase 1c initial: assumes same element-type (no
         ;; ulong→double promotion yet; defer to a sub-step).
         (scratch-adj-bindings
          (loop for form in flat-anf
                  when (and (consp form) (= (length form) 2)
                            (symbolp (car form))
                            (consp (cadr form)) (symbolp (caadr form))
                            (member (symbol-name (caadr form))
                                    '("MAKE-SCRATCH-VECTOR" "MAKE-SCRATCH-MATRIX"
                                                            "MAKE-SCRATCH-TENSOR" "MAKE-SCRATCH-CELL"
                                                            "MAKE-REGISTER-TILE")
                                    :test #'string=))
                collect (let* ((var (car form))
                               (var-adj (intern (format nil "~A_ADJ" (symbol-name var))
                                                (or kernel-pkg (symbol-package var)))))
                          (list var-adj (%mma-ad-adj-init (cadr form))))))
         (result `(let ,(append scratch-adj-bindings local-bindings)
                    ,@(nreverse backward-forms))))
    (log:debug "145: assembled backward AST:~%~s" result)
    ;; Endeavor 146: bind any ring adjoint the walk NAMED but did not BIND.
    ;; FLAT-ANF here is the normalized anf (see the setf at the top of generate-backward-walk), so
    ;; ring constructors are already in their canonical scratch-ring form.
    (let ((final (%ad-ensure-ring-adj-bindings result flat-anf kernel-pkg)))
      (log:debug "146: backward after ring-adjoint fixup:~%~s" final)
      ;; Endeavour 149: close the kernel's TOP-LEVEL statement sequence.  Every
      ;; inner scope had its chance to refill a tile as it closed (see
      ;; %gfw-process-let / %gfw-process-dotimes); this is the outermost one, so
      ;; whatever is still pending here is a primal nothing in the kernel can
      ;; rebuild, and %ad-replay-finish refuses.  Applied to FINAL rather than to
      ;; RESULT so the ring-adjoint fixup has already run: replay is spliced into
      ;; the body of the same outer LET that fixup adds bindings to.
      ;; Endeavour 225 (BUG 209): the TOP-LEVEL primal bindings that read a hand-filled scratch
      ;; tile were never checked, so nothing asked for the fill to be replayed and the replayed
      ;; read saw an empty tile.  Plan that replay now; %ad-assemble-primal-replay splices it into
      ;; the primal replay LET at the point the fill ran in the forward.
      (setf *225-top-level-replay* (%225-plan-top-level-replay flat-anf final))
      (%ad-prune-dead-scratch (%ad-replay-finish final flat-anf)))))


(defvar *195-ad-param-types* nil
  "Endeavour 195.  Alist (PARAM-SYM . TYPE-SPEC) of the kernel being differentiated, bound around
   generate-backward-walk so a VJP can ask a place's element type (the VJP context carries none).")

;;;; ----------------------------------------------------------------------
;;;; Endeavour 204 -- integer MMA has no gradient
;;;; See tests/spec/204-integer-mma/integer-mma.md.
;;;; ----------------------------------------------------------------------

(defun %refuse-integer-mma-backward (form)
  "Refuses a differentiated kernel holding an integer accumulator.  The backward of C = A.B multiplies
   float adjoints by the operands, and no hardware form takes float and int8 together, so nothing can
   lower it.  Without this PTX compiled a _grad kernel that nobody had validated, and SPIR-V died in
   llvm-spirv with only an exit code."
  (when (consp form)
    (when (and (symbolp (car form))
               (member (symbol-name (car form)) '("MAKE-REGISTER-TILE" "MAKE-WGMMA-ACCUMULATOR") :test #'string=)
               (consp (cdr form))
               (%elem-integer-p (second form)))
      (error 'crisp-compiler-error
             :message (format nil "(~(~a~) ~(~a~) ..): integer MMA has no backward.  Train in float with to-q and to-float, or mark the kernel forward-only."
                              (car form) (second form))))
    (loop for rest on form
          do (%refuse-integer-mma-backward (car rest))
          while (consp (cdr rest)))))

(defun %210-floating-transform-p (fn-form)
  "Endeavour 210 (F-210-2).  T when FN-FORM (a store's :transformF) can carry a gradient: a #'NAME
   whose registered signature returns a floating type, or anything whose signature is unknown (refused
   rather than silently mis-differentiated).  An integer function (111/08's ulong double-val) carries
   no gradient, so its store differentiates as before."
  (let* ((name (%map-elements-fn-name fn-form))
         (sigs (and name (gethash name *function-table*))))
    (log:debug "210 floating-transform-p ~a: ~d signature(s), returns ~s"
               fn-form (length sigs) (mapcar #'function-signature-return-types sigs))
    (or (null sigs)
        (some (lambda (s) (some #'%crisp-float-type-p (function-signature-return-types s))) sigs))))

(defun %210-find-store-transform (form)
  "Endeavour 210 (F-210-2).  The first (store-tile ..) / (store-tile-at ..) form inside FORM whose
   options carry a floating :transformF (%210-floating-transform-p), or NIL."
  (cond ((atom form) nil)
        ((and (symbolp (first form))
              (member (symbol-name (first form)) '("STORE-TILE" "STORE-TILE-AT") :test #'string=)
              (> (length form) 4)
              (let ((fn (%210-split-transformF (nthcdr 4 form))))
                (and fn (%210-floating-transform-p fn))))
         form)
        (t (loop for x on form
                 thereis (and (consp x) (%210-find-store-transform (car x)))))))

;;;; ----------------------------------------------------------------------
;;;; Endeavour 234 -- a differentiated kernel that sorts floats is refused (the backward walk passed over the sort)
;;;; See tests/spec/234-sort/sort.md.
;;;; ----------------------------------------------------------------------

(defun %234-sorted-element-type (vec flat-anf)
  "Endeavour 234.  The element type of the shared vector VEC (a symbol) that a sort in FLAT-ANF sorts,
   read from VEC's (make-scratch-vector TYPE ..) binding there: TYPE resolved through a def-type alias,
   the element of a (vector E ..) / (tensor E ..), or TYPE itself.  NIL when it cannot be told."
  (let ((binding (find-if (lambda (f) (and (consp f) (eq (car f) vec) (consp (cdr f)))) flat-anf)))
    (when binding
      (let ((value (second binding)))
        (when (and (consp value) (symbolp (car value))
                   (string-equal (symbol-name (car value)) "MAKE-SCRATCH-VECTOR"))
          (let* ((ty (second value))
                 (resolved (if (symbolp ty) (or (ignore-errors (resolve-type-alias ty)) ty) ty)))
            (cond ((and (consp resolved) (symbolp (second resolved))) (second resolved))
                  ((symbolp resolved) resolved)
                  (t nil))))))))

(defun %234-integer-type-p (ty)
  "Endeavour 234.  T when TY names a signed or unsigned integer Crisp type."
  (let ((info (and (symbolp ty) (gethash ty *crisp-types*))))
    (and info (member (crisp-type-category info) '(:signed-int :unsigned-int)) t)))

(defun %234-check-sorts-for-backward (flat-anf)
  "Endeavour 234.  Refuses a differentiated kernel whose FLAT-ANF sorts anything but integers with the
   workgroup sort (sort-radix / sort-bitonic, what sort-workgroup! expands to): no VJP is registered and
   the backward walk cannot follow values moved between threads through shared memory (BUG 073)."
  (labels ((walk (x)
             (when (consp x)
               (when (and (symbolp (car x))
                          (member (symbol-name (car x)) '("SORT-RADIX" "SORT-BITONIC") :test #'string=))
                 (let ((elem (and (symbolp (second x)) (%234-sorted-element-type (second x) flat-anf))))
                   (log:debug "234: backward walk meets ~a of ~a (element ~a)" (car x) (second x) elem)
                   (unless (and elem (%234-integer-type-p elem))
                     (error 'crisp-compiler-error
                            :message (format nil "sort-workgroup! has no gradient yet: it moves values between threads through shared memory, which the backward pass cannot follow, and no VJP is registered for it (~(~a~) of ~(~a~), elements ~(~a~)).  Sorting integer keys is fine.  If this kernel needs no gradient, declare it (forward-only) or give its spec SKIP-WITH[--differentiate]"
                                             (car x) (second x) (or elem "unknown"))))))
               (mapc #'walk x))))
    (walk flat-anf)))

(defun generate-backward-walk (flat-anf inputs outputs input-types output-types
                                        &key kernel-pkg)
  "Walks an ANF body backwards to accumulate adjoints.
   Phase 1c: adds LOAD-TILE-AT / STORE-TILE-AT clauses to process-form
   that emit %load-tile-at-bwd / %store-tile-at-bwd with the correct
   adjoint symbols.  Also extends the LET case to auto-allocate paired
   <var>_ADJ scratch tensors for make-scratch-* bindings.

   Bug 032 fix: SET! on a local-scratch tile (target neither input nor
   output) now emits a proper consume + reset pair so the RHS chain rule
   propagates through tile mutations.

   Endeavor 146: FLAT-ANF is normalized before anything reads it, and the assembled
   backward gets one fixup on the way out.  See %ad-normalize-anf-for-backward for what
   the normalizations are and why their order matters, and %ad-ensure-ring-adj-bindings
   for the gap the fixup covers (the top-level adjoint collection below does not know the
   ring constructors, so a ring bound at kernel top level otherwise gets no adjoint).
   Endeavour 204: refuses an integer MMA first (no gradient through integers).
   Endeavour 210 (F-210-2): a store with a floating :transformF is REFUSED first -- the
   store-tile(-at) backward never read its options, so the gradient would ignore the function.
   Endeavour 234: first refuses a workgroup sort of non-integer elements, which it would otherwise pass
   over silently (%234-check-sorts-for-backward)."
  (%234-check-sorts-for-backward flat-anf)     ; Endeavour 234
  (let ((st (%210-find-store-transform flat-anf)))
    (when st
      (error 'crisp-compiler-error
             :message (format nil "--differentiate: (~(~a~) ~(~a~) ~(~a~) ..) with :transformF ~(~s~): a store's :transformF has no backward yet (F-210-2) -- the gradient would ignore the function.  Apply it before the store, (map-elements! ~(~a~) ~(~s~)), which differentiates; or compile this kernel without --differentiate."
                              (first st) (second st) (third st)
                              (%210-split-transformF (nthcdr 4 st))
                              (%196-peel-store-conversion (second st)) (%210-split-transformF (nthcdr 4 st)))
             :source-location nil)))
  (%refuse-integer-mma-backward flat-anf)
  (setf flat-anf (%ad-normalize-anf-for-backward flat-anf))
  ;; Endeavour 170: (S C (op-sincos-approx X)) is a multi-value binding, and the multi-value clause
  ;; in process-form only differentiates REGISTERED functions -- so it would contribute NOTHING and
  ;; the gradient would be silently zero (BUG 063).  Splitting it into (S (op-sin-approx X)) and
  ;; (C (op-cos-approx X)) hands it to the ordinary per-op rules: dx = cos(x)*s_adj - sin(x)*c_adj.
  (setf flat-anf (%hw-split-sincos-bindings flat-anf))
  (let ((*ad-barrier-ring-syms* (%ad-collect-barrier-ring-syms flat-anf))
        (*ad-view-alias-map*    (%ad-collect-view-aliases flat-anf))
        ;; Endeavour 195: the kernel's parameter types, for the atomic-store! VJP (the VJP
        ;; context carries none).
        (*195-ad-param-types*   (append (mapcar #'cons inputs input-types)
                                        (mapcar #'cons outputs output-types))))
  (let* ((record-temp-entries (%gbw-record-temp-entries flat-anf kernel-pkg))
         (record-param-field-adjs-ht (%gbw-record-field-adjs-table record-temp-entries)))
    (let ((*record-param-field-adjs* record-param-field-adjs-ht)
          ;; Endeavor 123 (FFI-AD): map each pointer temp bound via
          ;; (t (base-ptr~ src)) to its source storage sym, so a foreign call's
          ;; pointer arg can route its shadow to <src>_GRAD.
          (*ffi-baseptr-src* (%gbw-baseptr-sources flat-anf)))
      (let ((backward-forms nil)
            (adjoint-map (make-hash-table :test 'equal))
            (tensor-inputs-ht (%gbw-float-tensor-inputs inputs input-types))
            ;; Bug 032: locally-bound scratch tile syms (see %gbw-scratch-tile-syms).
            (scratch-tile-syms (%gbw-scratch-tile-syms flat-anf)))
        ;; BUG 037: publish the staged-tile -> global-source map and the scratch-tile set so the
        ;; primal replay can read a staged tile's values from where they actually came from.
        (setf *ad-tile-src-map* (%mma-ad-tile-source-map flat-anf)
              *ad-scratch-syms* scratch-tile-syms)
        ;; Endeavour 149 (AD primal replay): start this kernel with no outstanding replay
        ;; requests, and publish the &out parameters.  Those are the only globals the
        ;; forward may have mutated -- inputs are read-only under --differentiate -- so a
        ;; replayed statement that READS one is rebuilding a tile from memory the backward
        ;; cannot vouch for.  %ad-replay-check-safe refuses on exactly that.
        (setf *ad-replay-pending* nil
              *ad-output-syms* outputs)
        ;; Endeavor 124 C/A2: the adjoint-typing decision now lives in one place
        ;; (%ad-promotes-to-double-p / %ad-zero) shared with the sub-fn, FFI and
        ;; value-if/let paths.
        (progn
          (let* ((any-output-double (some #'%ad-promotes-to-double-p output-types))
                 (*ad-any-output-double* any-output-double)
                 (intermediate-zero (%ad-zero any-output-double)))
            (labels ((local-adj (v)
                                (or (gethash v adjoint-map)
                                    (let ((adv (intern (format nil "~A_ADJ" (symbol-name v))
                                                       (or kernel-pkg (symbol-package v)))))
                                      (setf (gethash v adjoint-map) adv)
                                      adv)))
                     (emit (form)
                           (push form backward-forms))
                     (hof-inline-backward (fn args v)
                       (%gfw-hof-inline-backward fn args v adjoint-map #'emit #'local-adj
                                                 scratch-tile-syms))
                     (process-form (form emit-fn)
                       ;; VJP REGISTRY DISPATCH (see the registry block in this overlay).
                       ;; Runs BEFORE the hand-written clauses and DECLINES (NIL) when nothing
                       ;; applies, so an empty registry is provably a no-op and migration can
                       ;; proceed one primitive at a time.
                       (let* ((%vjp-binding (when (and (consp form) (= (length form) 2)
                                                       (symbolp (car form)) (consp (cadr form)))
                                              (car form)))
                              (%vjp-target (if %vjp-binding (cadr form) form))
                              (%vjp (%try-vjp %vjp-target
                                             (list :flat-anf flat-anf
                                                   :inputs inputs
                                                   :outputs outputs
                                                   :local-adj #'local-adj
                                                   :binding-var %vjp-binding
                                                   :kernel-pkg kernel-pkg))))
                        (if %vjp
                            (unless (eq %vjp :inert) (funcall emit-fn %vjp))
                            (cond
                                    ((and (consp form) (symbolp (car form))
                                          (string-equal (symbol-name (car form)) "DECLARE")) nil)

                                    ;; Endeavor 145 P8: a tile load/store in VALUE position.
                                    ;; ANF binds a compound form to a temp whenever it sits in
                                    ;; value position — and the epilogue of
                                    ;; matrix-multiply-tile-stride ends with
                                    ;; `(store-tile C-tile C (grid-y grid-x))`, so a
                                    ;; multi-workgroup matmul reaches the walk as
                                    ;; `(%t (store-tile-at ...))` rather than a bare statement.
                                    ;; Every tile-load/store rule below matches only the
                                    ;; STATEMENT shape, so the binding fell through to
                                    ;; %handle-single-value-backward and errored with
                                    ;; "Function STORE-TILE-AT is not differentiable".
                                    ;; These forms are void — their "value" is meaningless — so
                                    ;; unwrap the temp and re-dispatch as the statement it is.
                                    ;; Fixes the register-tile AND scratch paths uniformly.
                                    ((and (consp form) (= (length form) 2) (symbolp (car form))
                                          (consp (cadr form)) (symbolp (caadr form))
                                          (member (symbol-name (caadr form))
                                                  ;; All VOID forms.  make-register-tile is
                                                  ;; deliberately absent — that one really is a
                                                  ;; value binding and must keep its temp.
                                                  '("STORE-TILE-AT" "LOAD-TILE-AT"
                                                    "STORE-TILE" "LOAD-TILE"
                                                    "MMA-ACCUMULATE-VIA-TILE" "STORE-FRAGMENT")
                                                  :test #'string=))
                                      (process-form (cadr form) emit-fn))

                                    ;; Endeavor 145 P3b: the tile-level MMA backward.
                                    ;; C-tile += A-tile . B-tile  =>  dA = dC.B^T, dB = A^T.dC.
                                    ;; Falls through to the old silent-drop only when the
                                    ;; shapes / staging sources are not compile-time
                                    ;; recoverable, so a kernel we cannot differentiate
                                    ;; correctly is never given a bogus gradient.
                                    ((and (consp form) (symbolp (car form))
                                          (string-equal (symbol-name (car form))
                                                        "MMA-ACCUMULATE-VIA-TILE")
                                          (>= (length form) 5))
                                      (let ((bwd (%mma-via-tile-backward-logged
                                                  form
                                                  (%mma-ad-tile-dims-map flat-anf)
                                                  (%mma-ad-tile-source-map flat-anf)
                                                  inputs outputs #'local-adj kernel-pkg)))
                                        (when bwd (funcall emit-fn bwd))))

                                    ;; Phase 1c: load-tile-at forward → backward.
                                    ((and (consp form) (symbolp (car form))
                                          (string-equal (symbol-name (car form)) "LOAD-TILE-AT"))
                                      (funcall emit-fn (%gfw-tile-at-backward-form "%LOAD-TILE-AT-BWD" form inputs outputs
                                                                                   #'local-adj kernel-pkg)))

                                    ;; Endeavor 145 P3b: a REGISTER-tile store.  Must be caught
                                    ;; BEFORE the scratch-tensor rule below, which would emit
                                    ;; %STORE-TILE-AT-BWD against an adjoint whose name is about
                                    ;; to be SROA-exploded away.  The backward of "write the
                                    ;; accumulator out to C" is "seed the accumulator's adjoint
                                    ;; from C_GRAD", fragment by fragment.  The origin coords are
                                    ;; unscaled first: the store-tile macro multiplied the tile-ID
                                    ;; by (~ (extents~ TILE) i), which is meaningless for a
                                    ;; register tile — the tile-ID inside is what we want.
                                    ((and (consp form) (symbolp (car form))
                                          (or (string-equal (symbol-name (car form)) "STORE-TILE-AT")
                                              (string-equal (symbol-name (car form)) "STORE-TILE"))
                                          ;; Endeavor 146: ACCUMULATORS only.  An :operand
                                          ;; tile's adjoint is a scratch matrix (Gap 4), so
                                          ;; the register loader below does not apply to it.
                                          (%mma-ad-register-accumulator-tile-p (second form)
                                                                               flat-anf))
                                      (funcall emit-fn (%gfw-register-tile-store-backward-form form inputs outputs
                                                                                               #'local-adj kernel-pkg)))

                                    ;; Phase 1c: store-tile-at forward → backward.
                                    ((and (consp form) (symbolp (car form))
                                          (string-equal (symbol-name (car form)) "STORE-TILE-AT"))
                                      (funcall emit-fn (%gfw-tile-at-backward-form "%STORE-TILE-AT-BWD" form inputs outputs
                                                                                   #'local-adj kernel-pkg)))

                                    ((and (consp form) (symbolp (car form))
                                          (string-equal (symbol-name (car form)) "SET!"))
                                      (%gfw-process-set! form emit-fn #'local-adj inputs outputs scratch-tile-syms intermediate-zero kernel-pkg))

                                    ((and (consp form) (symbolp (car form))
                                          (string-equal (symbol-name (car form)) "LET"))
                                      (let* ((bindings (cadr form))
                                             (augmented-bindings (%augment-scratch-adj-bindings bindings kernel-pkg))
                                             (body (cddr form)))
                                        (%gfw-process-let form emit-fn #'process-form bindings augmented-bindings body)))

                                    ((and (consp form) (symbolp (car form))
                                          (%dotimes-family-head-p (car form)))
                                      (let* ((binding (cadr form))
                                             (body (cddr form))
                                             (local-vars (%collect-locally-bound-vars body)))
                                        (%gfw-process-dotimes form emit-fn #'process-form binding body local-vars adjoint-map intermediate-zero)))

                                    ((and (consp form) (symbolp (car form))
                                          (string-equal (symbol-name (car form)) "IF"))
                                      (let* ((cond-form (cadr form))
                                             (then-form (caddr form))
                                             (else-form (cadddr form)))
                                        (%gfw-process-if form emit-fn #'process-form cond-form then-form else-form)))

                                    ;; Bug 032 fix part 2: WHEN and UNLESS were not handled
                                    ;; by the AD walker, so any forms inside them (including
                                    ;; the load/store-tile-at inner body's set!s after
                                    ;; workgroup-stride expansion) were silently dropped.
                                    ;; Desugar them to IF + PROGN here and let the IF case
                                    ;; handle the rest.
                                    ((and (consp form) (symbolp (car form))
                                          (member (symbol-name (car form)) '("WHEN" "UNLESS") :test #'string-equal))
                                      (process-form (%gfw-when-unless-as-if form) emit-fn))

                                    ((and (consp form) (symbolp (car form))
                                          (string-equal (symbol-name (car form)) "PROGN"))
                                      (dolist (sub (reverse (cdr form)))
                                        (process-form sub emit-fn)))

                                    ;; Endeavor 123 (FFI-AD): a foreign function called as a
                                    ;; VOID STATEMENT (=> nil), e.g. (c_vsin n inptr outptr).
                                    ;; It is not a value binding, so it must be recognized by
                                    ;; its head being a registered foreign function — otherwise
                                    ;; it is misparsed as a multi-value binding below and
                                    ;; silently dropped. There is no return seed (void).
                                    ((and (consp form) (symbolp (car form))
                                          (let ((info (gethash (car form) *differentiable-functions*)))
                                            (and info (getf info :foreign))))
                                      (%emit-foreign-backward (car form) (cdr form) nil
                                                              (symbol-package (car form))
                                                              emit-fn #'local-adj))

                                    ;; BUG 038: an ordinary differentiable SUB-FUNCTION called as
                                    ;; a VOID STATEMENT, e.g. (stage A tile) or (scale_into A C).
                                    ;; Endeavor 123 added the clause above for the FOREIGN case
                                    ;; and for exactly this reason; the non-foreign case never
                                    ;; got one, so such a call fell through to the multi-value
                                    ;; BINDING clause below — `(STAGE A TILE)` is length 3 with an
                                    ;; all-symbol butlast, so that clause read STAGE and A as
                                    ;; bound variables and TILE as the producing expression.  TILE
                                    ;; is a symbol rather than a cons, so its body never ran and
                                    ;; the call was SILENTLY DROPPED — no gradient flowed through
                                    ;; the sub-function at all (137/04's backward had zero global
                                    ;; writes).  Statements and multi-value bindings are
                                    ;; indistinguishable by shape after ANF, which is the same
                                    ;; trap as the 145 P1 replay bug.
                                    ;;
                                    ;; Void, so there is no return seed: t-adj-forms is NIL, as in
                                    ;; the foreign case.  Handle (tensor) contributions are routed
                                    ;; by %emit-sub-fn-backward through the callee's &out
                                    ;; grad-handles, so the chain rule lands inside the sub-fn.
                                    ;; A binding never matches here: its CAR is the bound temp,
                                    ;; not a registered function.
                                    ;; The second disjunct matters: a sub-function whose companion
                                    ;; could not be built has been UNREGISTERED, so the gethash
                                    ;; alone would miss it and the call would be dropped exactly
                                    ;; as before.  A retained body is sufficient on its own.
                                    ((and (consp form) (symbolp (car form))
                                          (or (let ((info (gethash (car form) *differentiable-functions*)))
                                                (and info (not (getf info :foreign))))
                                              (%ad-sub-fn-inlinable-p (car form))))
                                      (%gfw-process-void-sub-fn-call form emit-fn #'process-form #'local-adj))

                                    ((and (listp form) (= (length form) 2) (symbolp (car form)))
                                      (%handle-single-value-backward (car form) (cadr form)
                                                                     adjoint-map emit-fn #'local-adj
                                                                     :hof-handler-fn #'hof-inline-backward
                                                                     :error-on-unknown t
                                                                     :tensor-inputs-ht tensor-inputs-ht
                                                                     :scratch-tile-syms scratch-tile-syms))

                                    ((and (listp form) (>= (length form) 3)
                                          (symbolp (car form))
                                          (every #'symbolp (butlast form)))
                                      (%gfw-process-multi-value-binding form emit-fn #'local-adj))

                                    (t nil))))))

              (let ((reversed-body (reverse flat-anf)))
                (dolist (form reversed-body)
                  (process-form form #'emit)))

              (%gbw-emit-input-grad-writes inputs input-types any-output-double kernel-pkg
                                           #'emit #'local-adj)

              (%gbw-assemble-backward adjoint-map backward-forms flat-anf inputs input-types
                                      any-output-double kernel-pkg)))))))))

;;; ----------------------------------------------------------
;;; %crisp-float-type-p
;;; ----------------------------------------------------------

(defun %crisp-float-type-p (type-spec)
  "Returns T if TYPE-SPEC (possibly a type alias) resolves to a Crisp
float-category scalar type (float, double, half, bfloat16).
Resolves def-type aliases via *crisp-type-aliases* first, then checks
*crisp-types* directly (for primitives like 'float), then falls back
to compute-base-type for derived types."
  (let* ((resolved (if (symbolp type-spec) (resolve-type-alias type-spec) type-spec))
         (direct-info (and (symbolp resolved) (gethash resolved *crisp-types*)))
         (base (if direct-info resolved (compute-base-type resolved)))
         (info (when base (gethash base *crisp-types*))))
    (and info (eq (crisp-type-category info) :float))))

;;; ----------------------------------------------------------
;;; %crisp-record-type-p
;;; ----------------------------------------------------------

(defun %crisp-record-type-p (type-spec)
  "Returns T if TYPE-SPEC names a def-record (category :record).
   Handles parameterized forms like (V-POINT :EARNESTNESS 3.0)."
  (let* ((base (if (consp type-spec) (first type-spec) type-spec))
         (info (gethash base *crisp-types*)))
    (and info (eq (crisp-type-category info) :record))))

;;; ----------------------------------------------------------
;;; %get-record-runtime-fields
;;; ----------------------------------------------------------

(defun %get-record-runtime-fields (rec-type-spec)
  "Returns a list of (FIELD-NAME RESOLVED-FIELD-TYPE) for the runtime
   (non-:c-t) members of the record type named by REC-TYPE-SPEC.
   Handles parameterised forms like (V-POINT :EARNESTNESS 3.0)."
  (let* ((base (if (consp rec-type-spec) (first rec-type-spec) rec-type-spec))
         (struct-def (or (gethash base *crisp-structs*)
                         (gethash (intern (symbol-name base) :crisp-language)
                                  *crisp-structs*))))
    (when struct-def
          (loop for m in (crisp-struct-definition-members struct-def)
                  unless (and (consp m) (eq (third m) :c-t))
                collect (list (first m)
                              (compute-base-type (second m)))))))

;;; ----------------------------------------------------------
;;; %record-accessor-system-generated-p
;;; ----------------------------------------------------------

(defun %record-accessor-system-generated-p (accessor-sym rec-type)
  "Returns T if ACCESSOR-SYM (e.g. X~) is the single system-generated
   accessor for REC-TYPE — i.e. it has NOT been user-overloaded.
   Heuristic: count *function-table* entries whose first parameter type
   matches REC-TYPE.  Exactly 1 means system-generated only."
  (let* ((sigs (gethash accessor-sym *function-table*))
         (base-name (symbol-name (if (consp rec-type) (first rec-type) rec-type)))
         (matching
          (loop for sig in sigs
                  when (let* ((params (function-signature-parameters sig))
                              (first-param (first params))
                              (first-type (and first-param
                                               (parameter-def-type first-param))))
                         (and first-type
                              (string-equal (symbol-name
                                              (if (consp first-type)
                                                  (first first-type)
                                                  first-type))
                                            base-name)))
                collect sig)))
    (= (length matching) 1)))

;;; ----------------------------------------------------------
;;; %record-field-param-sym
;;; ----------------------------------------------------------

(defun %record-field-param-sym (param-sym field-name pkg)
  "Creates the exploded scalar symbol for PARAM-SYM's FIELD-NAME.
   E.g. VP + X -> VP_X."
  (intern (format nil "~a_~a"
            (symbol-name param-sym)
            (symbol-name field-name))
          pkg))

;;; ----------------------------------------------------------
;;; %substitute-record-accessors
;;; ----------------------------------------------------------

(defun %substitute-record-accessors (form record-subs-ht record-type-ht)
  "Recursively walks FORM (a raw Crisp body S-expression) and substitutes:
     (~field~ p)  -> p_field   (always, ~field~ is non-overloadable)
     (field~  p)  -> p_field   (only when field~ is system-generated for p's type)
   RECORD-SUBS-HT maps param-sym -> alist of (field-sym . exploded-sym).
   RECORD-TYPE-HT  maps param-sym -> rec-type-spec."
  (flet ((raw-accessor-p (name-str)
                         ;; ~field~ : starts AND ends with ~, length > 2
                         (and (> (length name-str) 2)
                              (cl:char= (cl:char name-str 0) #\~)
                              (cl:char= (cl:char name-str (1- (length name-str))) #\~)))
         (regular-accessor-p (name-str)
                             ;; field~ : ends with ~ but does NOT start with ~
                             (and (> (length name-str) 1)
                                  (cl:char= (cl:char name-str (1- (length name-str))) #\~)
                                  (cl:char/= (cl:char name-str 0) #\~))))
    (cond
     ;; ---- Atom: pass through --------------------------------
     ((atom form) form)

     ;; ---- (~field~ p) : raw accessor call -------------------
     ((and (= (length form) 2)
           (symbolp (first form))
           (raw-accessor-p (symbol-name (first form))))
       (let* ((op-name (symbol-name (first form)))
              (field-name (intern (subseq op-name 1 (1- (length op-name)))
                                  (symbol-package (first form))))
              (arg (second form))
              (fld-map (gethash arg record-subs-ht)))
         (if fld-map
             (let ((hit (assoc field-name fld-map :test #'string-equal)))
               (if hit (cdr hit) form))
             ;; arg is not a record param — recurse normally
             (list (first form)
                   (%substitute-record-accessors arg record-subs-ht record-type-ht)))))

     ;; ---- (field~ p) : regular accessor call ----------------
     ((and (= (length form) 2)
           (symbolp (first form))
           (regular-accessor-p (symbol-name (first form))))
       (let* ((op (first form))
              (op-name (symbol-name op))
              (field-name (intern (subseq op-name 0 (1- (length op-name)))
                                  (symbol-package op)))
              (arg (second form))
              (fld-map (gethash arg record-subs-ht))
              (rec-type (gethash arg record-type-ht)))
         (if (and fld-map rec-type
                  (%record-accessor-system-generated-p op rec-type))
             (let ((hit (assoc field-name fld-map :test #'string-equal)))
               (if hit (cdr hit)
                   ;; field name not in this record — recurse
                   (mapcar (lambda (x) (%substitute-record-accessors x record-subs-ht record-type-ht)) form)))
             ;; not system-generated, or arg not a record param — recurse
             (mapcar (lambda (x) (%substitute-record-accessors x record-subs-ht record-type-ht)) form))))

     ;; ---- General cons: recurse on all sub-forms ------------
     (t
       (mapcar (lambda (x) (%substitute-record-accessors x record-subs-ht record-type-ht)) form)))))

;;; ----------------------------------------------------------
;;; %fix-record-grad-cell-emissions
;;; ----------------------------------------------------------

(defun %fix-record-grad-cell-emissions (form grad-cell-syms)
  "Post-processes the backward-walk output.
   For any (SET! var expr) where VAR is in GRAD-CELL-SYMS,
   rewrites to (SET! (~ var) expr), since the gradient output
   for a record field is a cell, not a plain scalar.
   GRAD-CELL-SYMS is a list of symbols that need cell-style emission."
  (flet ((grad-cell-p (sym)
                      (and (symbolp sym) (member sym grad-cell-syms :test #'eq))))
    (cond
     ((atom form) form)
     ;; (set! var expr) — var is a grad-cell sym
     ((and (consp form)
           (eq (first form) 'set!)
           (= (length form) 3)
           (grad-cell-p (second form)))
       (list 'set!
             (list '~ (second form))
             (%fix-record-grad-cell-emissions (third form) grad-cell-syms)))
     ;; recurse
     (t
       (mapcar (lambda (x) (%fix-record-grad-cell-emissions x grad-cell-syms)) form)))))

;;; ----------------------------------------------------------
;;; %expand-record-kernel-inputs
;;; ----------------------------------------------------------

(defun %expand-record-kernel-inputs (inputs input-types pkg)
  "Recursively expands record-typed inputs into their scalar fields,
   chasing through nested records.  Also handles struct kernel inputs
   per the Shadow Struct design: structs are NOT exploded; instead a
   single shadow-grad-cell is paired with each struct param.

   Returns 9 values: (flat-inputs flat-input-types reassembly-bindings
   grad-out-params grad-out-types record-subs-ht record-type-ht
   grad-cell-syms struct-shadow-info).

   The 9th value, struct-shadow-info, is an alist:
     ((STRUCT-PARAM-SYM SHADOW-GRAD-SYM SHADOW-TYPE FIELD-ADJ-ALIST) ...)
   used by %fix-struct-shadow-writes to emit the final shadow-write.

   Leaf scalar fields (float or integer) produce grad cells per 101.
   Nested-record fields produce a synthetic intermediate sym that gets
   registered in record-subs-ht/record-type-ht so the substitution
   machinery walks through it; their leaf fields are further exploded."
  (let ((flat-inputs '())
        (flat-input-types '())
        (reassembly-bindings '())
        (grad-out-params '())
        (grad-out-types '())
        (record-subs-ht (make-hash-table :test 'eq))
        (record-type-ht (make-hash-table :test 'eq))
        (grad-cell-syms '())
        (struct-shadow-info '()))
    (labels
        ((explode (p t-spec)
                  "Destructure parameter P of type T-SPEC.  Side effects push to
            the closure-captured accumulators.  Returns no useful value."
                  (cond
                   ((%crisp-record-type-p t-spec)
                     (let* ((base-type (if (consp t-spec) (first t-spec) t-spec))
                            (fields (%get-record-runtime-fields t-spec))
                            (make-sym (intern (format nil "MAKE-~a" (symbol-name base-type)) pkg))
                            (field-info-list
                             (loop for (fname ftype) in fields
                                   collect (list fname ftype
                                                 (%record-field-param-sym p fname pkg)))))
                       (setf (gethash p record-subs-ht)
                         (loop for (fname ftype fsym) in field-info-list
                               collect (cons fname fsym)))
                       (setf (gethash p record-type-ht) t-spec)
                       (loop for (fname ftype fsym) in field-info-list do
                               (cond
                                ((%crisp-record-type-p ftype)
                                  ;; Nested record: recurse.
                                  (explode fsym ftype))
                                ((%crisp-float-type-p ftype)
                                  (push fsym flat-inputs)
                                  (push ftype flat-input-types)
                                  (let ((grad-sym (intern (format nil "~a_GRAD" (symbol-name fsym)) pkg)))
                                    (push grad-sym grad-out-params)
                                    (push '(cell float :address-space :global) grad-out-types)
                                    (push grad-sym grad-cell-syms)))
                                ((%crisp-integer-scalar-type-p ftype)
                                  (push fsym flat-inputs)
                                  (push ftype flat-input-types)
                                  (let* ((grad-sym (intern (format nil "~a_GRAD" (symbol-name fsym)) pkg))
                                         (float-elem (%integer-scalar-to-float-scalar ftype)))
                                    (push grad-sym grad-out-params)
                                    (push (list 'cell float-elem :address-space :global) grad-out-types)
                                    (push grad-sym grad-cell-syms)))
                                (t
                                  ;; Other (non-diff'able) leaf: pass through as flat.
                                  (push fsym flat-inputs)
                                  (push ftype flat-input-types))))
                       ;; After children: push THIS record's reassembly.  Inner-record
                       ;; reassemblies have already been pushed by recursive `explode`
                       ;; calls; we push outer LAST so (nreverse) yields inner-first
                       ;; / outer-last — exactly what the let-binding chain needs.
                       (push (list p (cons make-sym
                                           (loop for (fname ftype fsym) in field-info-list
                                                   append (list (intern (symbol-name fname) :keyword)
                                                                fsym))))
                             reassembly-bindings)))
                   ((%crisp-struct-type-p t-spec)
                     ;; Struct kernel input: keep as struct value, pair with a single
                     ;; shadow-grad-cell.  Field-adj synth syms are allocated for
                     ;; the backward walk's accessor rule to accumulate into.
                     ;; Shadow writeout is emitted later by the postprocessor.
                     (let* ((base-type (if (consp t-spec) (first t-spec) t-spec))
                            (shadow-type (%shadow-type-name-for base-type))
                            (shadow-grad-sym (intern (format nil "~A_GRAD" (symbol-name p)) pkg))
                            (field-adj-alist
                             (%build-struct-field-adj-alist p t-spec pkg)))
                       (push p flat-inputs)
                       (push t-spec flat-input-types)
                       (push shadow-grad-sym grad-out-params)
                       (push (list 'cell shadow-type :address-space :global) grad-out-types)
                       (push (list p shadow-grad-sym shadow-type field-adj-alist)
                             struct-shadow-info)))
                   (t
                     (push p flat-inputs)
                     (push t-spec flat-input-types)))))
      (loop for p in inputs
            for t-spec in input-types
            do (explode p t-spec)))

    ;; For nested records, %compute-backward-kernel-params builds
    ;; record-exploded-syms via (mapcar #'cdr (gethash orig record-subs-ht))
    ;; — which only sees one level deep.  Without intervention, the leaf
    ;; syms (e.g. vr_top-left_x) wouldn't appear in record-exploded-syms,
    ;; and non-rec-scalar-in-grad-params would generate DUPLICATE grad
    ;; cells for them (we already produced their grad cells via the
    ;; recursive explosion).
    ;;
    ;; Fix: post-process each ORIGINAL input's record-subs-ht entry to
    ;; also include `(:%nested-leaf% . leaf-sym)` sentinels for all leaf
    ;; descendants.  The substitution machinery uses field-name keyed
    ;; lookup (assoc :test string-equal), and ":%nested-leaf%" doesn't
    ;; match any real field accessor, so these sentinels are invisible
    ;; to substitution but visible to the (mapcar #'cdr ...) consumer.
    (labels ((collect-leaves (sym)
                             (let ((children (gethash sym record-subs-ht))
                                   (acc '()))
                               (dolist (entry children)
                                 (let ((child-sym (cdr entry)))
                                   (cond
                                    ((gethash child-sym record-subs-ht)
                                      (setf acc (append acc (collect-leaves child-sym))))
                                    (t (push child-sym acc)))))
                               acc)))
      (dolist (orig inputs)
        (when (gethash orig record-subs-ht)
              (let ((leaves (collect-leaves orig)))
                (let* ((direct-syms (mapcar #'cdr (gethash orig record-subs-ht)))
                       (deep-leaves (remove-if (lambda (s) (member s direct-syms :test #'eq))
                                        leaves)))
                  (setf (gethash orig record-subs-ht)
                    (append (gethash orig record-subs-ht)
                      (mapcar (lambda (s) (cons :%nested-leaf% s))
                          deep-leaves))))))))

    (values (nreverse flat-inputs)
      (nreverse flat-input-types)
      (nreverse reassembly-bindings)
      (nreverse grad-out-params)
      (nreverse grad-out-types)
      record-subs-ht
      record-type-ht
      (nreverse grad-cell-syms)
      (nreverse struct-shadow-info))))


(defun %backward-skip-fn-p (fn-sym)
  "Returns T if FN-SYM should be silently skipped in the AD backward walk.

   Endeavor 145 P1: INNER-DIMENSION / OUTER-DIMENSIONS are gradient-inert shape queries.
   Endeavor 145 P3b: MAKE-REGISTER-TILE is an ALLOCATOR, gradient-inert like the
   make-scratch-* constructors above it — its paired adjoint tile is created by
   %mma-ad-adj-init, not by the walk.

   Endeavor 138 rings: the SCRATCH-RING constructors are allocators exactly as their non-ring
   forms are (a ring is rank+1 scratch), and their paired adjoint rings likewise come from
   %augment-scratch-adj-bindings.  The BARRIER ring is inert for a different reason: a barrier
   carries no value, only ordering.  Without these, 138/03 and 138/06 failed with

       Function MAKE-ASYNC-BARRIER-RING is not differentiable.  Wrap the kernel in
       'forward-only' if differentiation is not needed...

   which points away from the fix — the kernel IS differentiable; a scheduling object simply has
   no gradient.  MAKE-ASYNC-BARRIER is listed alongside it: the plain barrier only avoided this
   by never reaching the walk as a call, which is luck rather than design.

   Endeavor 146 Gap 2: MOD is GONE from this list, and REM never joined it.  138 put MOD here
   as \"INDEX arithmetic\" with a caveat admitting the treatment was wrong for floats — a float
   mod has derivative 1 almost everywhere, so a mod in a value position got a silent ZERO.
   Both now have real rules in %handle-math-and-trig-backward instead.

   The general point, since this list attracts shortcuts: an entry here is a claim about an
   OPERATOR, namely that it produces no value a gradient could flow through.  That is true of
   allocators, barriers and shape queries — genuine non-values.  It was never true of rem/mod.
   What actually made `(mod grid-k 2)` contribute nothing is that its OPERAND is inactive, and
   %active-scalar-vars already determines that on its own without anyone declaring anything."
  (or (let ((name (symbol-name fn-sym)))
        (member name '("MAKE-REGISTER-TILE"
                       "MAKE-SCRATCH-VECTOR-RING" "MAKE-SCRATCH-MATRIX-RING"
                       "MAKE-SCRATCH-TENSOR-RING"
                       "MAKE-ASYNC-BARRIER" "MAKE-ASYNC-BARRIER-RING")
                :test #'string=))
      (%backward-skip-fn-p-145p1 fn-sym)))

(defun %collect-record-param-info (env pkg)
  "Record/struct params + their field info, in declaration order."
  (loop for pd in env
        for resolved = (%resolve-to-base-type-for-structs-or-records (parameter-def-type pd))
          when (and (not (string-equal (symbol-name (parameter-def-name pd)) "&OUT"))
                    (not (%crisp-handle-param-type-p (parameter-def-type pd)))
                    (or (%crisp-record-type-p resolved)
                        (%crisp-struct-type-p resolved)))
        collect
          (let* ((rsym (parameter-def-name pd))
                 (fields (%get-record-runtime-fields resolved)))
            (list rsym resolved
                  (loop for field-info in fields
                        for field-name = (first field-info)
                        collect (cons field-name
                                      (intern (format nil "~a_~a_ADJ"
                                                (symbol-name rsym)
                                                (symbol-name field-name))
                                              pkg)))))))

(defun %collect-all-diff-param-syms-for-return (env record-param-info &optional active-set)
  "Full ordered list of 'differentiable param syms' used for emitting the multi-value
   return. ACTIVE-SET (A2) gates integer scalar params: an int is included only when
   active (differentiably reaches the return)."
  (let ((result nil))
    (loop for pd in env
          do (let ((sym (parameter-def-name pd)))
               (when (not (string-equal (symbol-name sym) "&OUT"))
                     (let ((rec-entry (assoc sym record-param-info :test #'eq)))
                       (cond
                        (rec-entry
                          (setf result (append result (mapcar #'cdr (third rec-entry)))))
                        ((%crisp-float-type-p (parameter-def-type pd))
                          (setf result (append result (list sym))))
                        ((> (%count-active-contributions (parameter-def-type pd) sym active-set) 0)
                          (setf result (append result (list sym)))))))))
    result))

(defun %build-record-param-field-adjs-ht (record-param-info)
  "Build the hash table record-param-field-adjs-ht."
  (when record-param-info
        (let ((ht (make-hash-table :test 'eq)))
          (dolist (info record-param-info)
            (let ((field-alist
                   (loop for (fname . fadj) in (third info)
                         collect (cons (symbol-name fname) fadj))))
              (setf (gethash (first info) ht) field-alist)))
          ht)))

(defun %collect-tensor-param-info (env pkg)
  "Handle params (tensors + cells + -- endeavour 223 -- soa-vectors) + their grad-out info, in
   declaration order.  A soa-vector's grad-out is (soa-vector S_ADJ ..)."
  (loop for pd in env
        for ptype = (parameter-def-type pd)
          when (and (not (string-equal (symbol-name (parameter-def-name pd)) "&OUT"))
                    (%crisp-handle-param-type-p ptype))
        collect
          (let* ((psym (parameter-def-name pd))
                 (grad-sym (intern (format nil "~A_GRAD" (symbol-name psym)) pkg))
                 (grad-type (cond
                             ;; Endeavour 223: a soa-vector's gradient is (soa-vector S_ADJ ..).
                             ((%soa-vector-parts ptype)
                               (%223-soa-vector-adjoint-type ptype))
                             ((%crisp-integer-tensor-type-p ptype)
                               (%integer-tensor-elem-to-float ptype))
                             ((%crisp-tensor-param-type-p ptype)
                               (%ensure-tensor-read-write ptype))
                             (t ptype))))
            (list psym ptype grad-sym grad-type))))

(defun %register-hof-differentiable-function (name env float-param-syms fn-param-entries n-return body-forms)
  "Register the HOF details for autodiff compilation."
  (let* ((fn-param-idx (car (car fn-param-entries)))
         (fn-param-sym (parameter-def-name (cdr (car fn-param-entries))))
         (clean-body (loop for f in body-forms
                             unless (and (atom f) (not (symbolp f)))
                           collect f)))
    (log:info "AUTODIFF: ~a is HOF — storing for inline backward" name)
    (setf (gethash name *differentiable-hof-store*)
      (list :param-syms (loop for pd in env collect (parameter-def-name pd))
            :fn-param-idx fn-param-idx
            :fn-param-sym fn-param-sym
            :float-param-syms float-param-syms
            :body-forms clean-body))
    (setf (gethash name *differentiable-functions*)
      (list :hof t
            :n-float-params (length float-param-syms)
            :n-return n-return))
    nil))

(defun %generate-backward-companion-ast-body (name params env declarations body-forms pkg n-float-params n-return
                                                   return-types-non-void record-param-info record-param-field-adjs-ht
                                                   all-diff-param-syms-for-return)
  "Generate backward companion def-function AST body."
  (declare (ignore declarations record-param-info))
  (let* ((bkwd-name (intern (format nil "~A_GRAD" (symbol-name name)) pkg))
         (t-grad-syms (loop for i from 0 below n-return
                            collect (intern (format nil "T_GRAD~A" i) pkg)))
         (orig-param-types (mapcar #'parameter-def-type env))
         (t-grad-types (mapcar (lambda (t-spec) (%promote-to-float-adjoint t-spec))
                           return-types-non-void))
         ;; A2/C: does this sub-fn's adjoint chain run in double? (any param or
         ;; return promotes to double: long / ulong / double).
         (any-double (or (some #'%ad-promotes-to-double-p orig-param-types)
                         (some #'%ad-promotes-to-double-p return-types-non-void)))
         ;; A2/C: the returned-gradient slot type per active param, in order —
         ;; double for a ulong/long param, float otherwise. (Record-field-adj syms
         ;; that are not params keep the float default.)
         (return-adj-types
          (loop for sym in all-diff-param-syms-for-return
                for pd = (find sym env :key #'parameter-def-name)
                collect (if pd (%ad-scalar-adjoint-type (parameter-def-type pd)) 'float)))
         (tensor-param-info (%collect-tensor-param-info env pkg))
         (tensor-grad-out-syms (mapcar #'third tensor-param-info))
         (tensor-grad-out-types (mapcar #'fourth tensor-param-info))
         (out-marker (intern "&OUT" :crisp-language))
         (bkwd-params (append params t-grad-syms
                        (when tensor-param-info (cons out-marker tensor-grad-out-syms))))
         (bkwd-fn-spec
          `(function (,@orig-param-types ,@t-grad-types
                        ,@(when tensor-param-info (cons out-marker tensor-grad-out-types))
                        => ,@return-adj-types))))

    (setf (gethash name *differentiable-functions*)
      (list :bkwd-name bkwd-name
            :n-float-params n-float-params
            :n-return n-return
            :tensor-param-indices
            (loop for pd in env
                  for i from 0
                    when (and (not (string-equal (symbol-name (parameter-def-name pd)) "&OUT"))
                              (%crisp-handle-param-type-p (parameter-def-type pd)))
                  collect i)))

    (log:info "AUTODIFF: Generating _GRAD companion ~a for ~a (n-fp=~a n-ret=~a n-tensor=~a)"
              bkwd-name name n-float-params n-return (length tensor-param-info))

    (handler-case
        (let* ((anf-body (mapcar #'anf-transform body-forms))
               (raw-flat (flatten-anf-body anf-body))
               (flat-anf
                (let ((last-f (car (last raw-flat))))
                  (if (or (symbolp last-f)
                          (and (consp last-f) (eq (first last-f) 'return)))
                      raw-flat
                      (let ((ret-sym (intern "%RET-0" pkg)))
                        (append (butlast raw-flat)
                          (list (list ret-sym last-f)
                                ret-sym))))))
               (return-vars (%extract-return-vars flat-anf))
               (tensor-inputs-ht
                (when tensor-param-info
                      (let ((ht (make-hash-table :test 'eq)))
                        (dolist (entry tensor-param-info)
                          (setf (gethash (first entry) ht) (second entry)))
                        ht)))
               (bkwd-body
                (let ((*record-param-field-adjs* record-param-field-adjs-ht))
                  (%check-fn-body-for-mutations body-forms
                                                (mapcar #'parameter-def-name env)
                                                name)
                  (%generate-backward-function-walk
                   flat-anf all-diff-param-syms-for-return t-grad-syms return-vars
                   tensor-inputs-ht any-double return-adj-types))))
          `(def-function ,bkwd-name ,bkwd-params
                         (declare #'(,@(second bkwd-fn-spec)))
                         ,bkwd-body))

      (error (e)
        (log:info "AUTODIFF: ~a — cannot generate _GRAD: ~a. Unregistering; will error if called from a differentiable kernel." name e)
        (remhash name *differentiable-functions*)
        nil))))



(defun %generate-backward-function-ast (name params declarations body-forms)
  "Generates the backward companion (def-function NAME_GRAD ...) for a differentiable user
   function.

   BUG 038: additionally RETAINS the callee's parameter symbols and body in
   *differentiable-hof-store*, so the backward walk can inline it at a call site instead of
   calling a companion.  Stored for every differentiable def-function, not just HOFs, and stored
   BEFORE the gradient-inert early return — a function can be inline-differentiable even when it
   has no companion, which is exactly the 137/04 case.  Reusing the HOF store rather than adding
   a global keeps it on the existing initialize-compiler clrhash, so a body cannot leak between
   two specs compiled in the same image (run-specs runs in-process).  The HOF reader is not
   disturbed: it is only reached when *differentiable-functions* says :hof t.
   Endeavour 234: NIL for the sort prelude's grid functions (*234-no-gradient-functions*) -- they move
   values between threads through shared memory, which a per-thread backward cannot follow (BUG 073)."
  (when (and (symbolp name)
             (member (symbol-name name) *234-no-gradient-functions* :test #'string=))
    (log:info "234: ~a has no gradient (the workgroup sort) -- no _GRAD companion" name)
    (return-from %generate-backward-function-ast nil))
  (log:debug "%%GBFA called for ~a is-system=~a" name (member '(crisp-system-generated) declarations :test #'equal))
  (when (%trivial-accessor-body-p body-forms)
        (log:info "AUTODIFF: ~a is a trivial field-extraction accessor — skipping _GRAD generation." name)
        (return-from %generate-backward-function-ast nil))
  (let* ((pkg (symbol-package name)))
    (multiple-value-bind (env return-types)
        (parse-function-declarations params declarations)
      (let* ((float-param-entries
              (loop for pd in env
                      when (and (not (string-equal (symbol-name (parameter-def-name pd)) "&OUT"))
                                (%crisp-float-type-p (parameter-def-type pd)))
                    collect pd))
             (float-param-syms (mapcar #'parameter-def-name float-param-entries))
             (record-param-info (%collect-record-param-info env pkg))
             (active-set (%active-scalar-param-set (mapcar #'parameter-def-name env) body-forms))
             (all-diff-param-syms-for-return
              (%collect-all-diff-param-syms-for-return env record-param-info active-set))
             (record-param-field-adjs-ht (%build-record-param-field-adjs-ht record-param-info))
             (n-float-params
              (loop for pd in env
                      when (not (string-equal (symbol-name (parameter-def-name pd)) "&OUT"))
                      sum (%count-active-contributions (parameter-def-type pd)
                                                       (parameter-def-name pd) active-set)))
             (return-types-non-void (remove nil return-types))
             (n-return (length return-types-non-void))
             (fn-param-entries
              (loop for pd in env for i from 0
                      when (and (not (string-equal (symbol-name (parameter-def-name pd)) "&OUT"))
                                (%crisp-function-type-p (parameter-def-type pd)))
                    collect (cons i pd)))
             (is-hof (consp fn-param-entries)))

        ;; BUG 038: retain the body for inline differentiation.  Cheap, additive, and done
        ;; before any early return.  &OUT is a marker in the parameter list rather than a
        ;; parameter, so it is dropped to keep :param-syms positionally aligned with the call
        ;; arguments the walk will substitute.
        (unless is-hof
          (setf (gethash name *differentiable-hof-store*)
                (list :param-syms (loop for pd in env
                                          unless (string-equal (symbol-name (parameter-def-name pd)) "&OUT")
                                        collect (parameter-def-name pd))
                      :body-forms body-forms
                      :inlinable t))
          (log:debug "038: retained body of ~a for inline backward (~a forms)" name (length body-forms)))

        (when (and (zerop n-float-params)
                   (not (%has-tensor-diff-param-p env)))
              (log:info "AUTODIFF: ~a has no differentiable params — skipping _GRAD generation (marking gradient-inert)." name)
              (setf (gethash name *inert-functions*) t)
              (return-from %generate-backward-function-ast nil))

        (if is-hof
            (%register-hof-differentiable-function name env float-param-syms fn-param-entries n-return body-forms)
            (%generate-backward-companion-ast-body name params env declarations body-forms pkg n-float-params n-return
                                                   return-types-non-void record-param-info record-param-field-adjs-ht all-diff-param-syms-for-return))))))


(defun %generate-backward-function-walk (flat-anf float-param-syms t-grad-syms return-vars
                                                  &optional tensor-inputs-ht any-double return-adj-types)
  "Generates the backward-pass body for a def-function.
FLAT-ANF         : flattened ANF of the forward function body.
FLOAT-PARAM-SYMS : parameter symbols whose types are float (get delta outputs).
T-GRAD-SYMS      : symbols for the incoming gradient inputs (one per return value).
RETURN-VARS      : symbols of the return variables (identified from FLAT-ANF last element).

101 extension: TENSOR-INPUTS-HT (optional hash-table mapping each tensor-sub-
fn-param symbol to its tensor type) is threaded into %handle-single-value-
backward so tensor reads inside the body emit atomic-add into the corresponding
&out grad-tensor.

Returns a (let (...) ...) form suitable as the body of the _GRAD companion function."
  (let ((backward-forms nil)
        (adjoint-map (make-hash-table :test 'equal))
        (return-var-seeds (make-hash-table :test 'eq))
        ;; A2/C: expose the double-chain flag to value-if/let inside the body.
        (*ad-any-output-double* any-double))

    (loop for rv in return-vars
          for tg in t-grad-syms do
            (setf (gethash rv return-var-seeds) tg))

    (labels ((local-adj (v)
                        (or (gethash v adjoint-map)
                            (let ((adv (intern (format nil "~A_ADJ" (symbol-name v))
                                               (symbol-package v))))
                              (setf (gethash v adjoint-map) adv)
                              adv)))
             (emit (form)
                   (push form backward-forms)))

      (let ((reversed-body (reverse flat-anf)))
        (dolist (form reversed-body)
          (cond
           ((and (listp form) (= (length form) 2) (symbolp (car form)))
             (let ((v (car form))
                   (expr (cadr form)))
               (%handle-single-value-backward v expr adjoint-map #'emit #'local-adj
                                              :error-on-unknown t
                                              :tensor-inputs-ht tensor-inputs-ht)))
           ((and (listp form) (>= (length form) 3)
                 (symbolp (car form))
                 (every #'symbolp (butlast form)))
             (let* ((result-vars (butlast form))
                    (expr (car (last form))))
               (when (and (consp expr)
                          (symbolp (car expr))
                          (gethash (car expr) *differentiable-functions*))
                     (let* ((fn (car expr))
                            (args (cdr expr))
                            (info (gethash fn *differentiable-functions*))
                            (bkwd-fn (getf info :bkwd-name))
                            (n-fp (getf info :n-float-params))
                            (n-ret (getf info :n-return))
                            (pkg (symbol-package fn)))
                       (declare (ignore n-ret))
                       (%emit-sub-fn-backward fn args bkwd-fn (mapcar #'local-adj result-vars) n-fp pkg #'emit #'local-adj "MV")))))
           (t nil))))

      ;; A2/C: return each active-param adjoint in its declared adjoint slot type.
      ;; Under a double chain (any-double) a param adjoint runs in double; if its
      ;; return slot is float (e.g. a float param in a mixed sub-fn), down-cast.
      (emit `(return
              ,@(loop for sym in float-param-syms
                      for slot in (or return-adj-types
                                      (make-list (length float-param-syms) :initial-element 'float))
                      collect (if (and any-double (eq slot 'float))
                                  `(to-float ,(local-adj sym))
                                  (local-adj sym)))))

      (let* ((forward-bindings
              (loop for form in flat-anf
                      when (and (consp form)
                                (= (length form) 2)
                                (symbolp (car form))
                                (not (gethash (car form) return-var-seeds)))
                    collect form))
             (adjoint-bindings
              (loop for v being the hash-keys of adjoint-map
                    using (hash-value adv)
                    collect (let ((seed (gethash v return-var-seeds)))
                              ;; A2/C: non-seed adjoints init to the typed zero
                              ;; (double under a double chain); seeds carry their
                              ;; already-promoted t_grad type.
                              `(,adv ,(if seed seed (%ad-zero any-double))))))
             (all-bindings (append forward-bindings adjoint-bindings)))
        `(let ,all-bindings
           ,@(nreverse backward-forms))))))


(defun %check-fn-body-for-mutations (body-forms param-names fn-name)
  "Walks BODY-FORMS looking for (set! (~ p) ...) where p is in PARAM-NAMES.
Signals a compiler error if any mutation is detected, naming FN-NAME."
  (labels ((walk (form)
                 (when (consp form)
                       (when (and (eq (first form) 'set!)
                                  (consp (second form))
                                  (eq (first (second form)) '~)
                                  (symbolp (second (second form)))
                                  (member (second (second form)) param-names :test #'string-equal))
                             (error "Cannot differentiate function ~A: it mutates parameter ~A via cell write (set! (~~ ~A) ...). This function is not valid in a differentiable kernel."
                               fn-name
                               (second (second form))
                               (second (second form))))
                       (mapc #'walk (rest form)))))
    (mapc #'walk body-forms)))


(defun %crisp-function-type-p (type-spec)
  "Returns T if TYPE-SPEC is a parsed :function-type or :function-literal specifier."
  (and (consp type-spec)
       (or (eq (first type-spec) :function-type)
           (eq (first type-spec) :function-literal))))


(defun %subst-form (form subst-alist)
  "Recursively substitute atoms in FORM according to SUBST-ALIST (list of (sym . replacement))."
  (cond
   ((null form) nil)
   ((atom form)
     (let ((pair (assoc form subst-alist)))
       (if pair (cdr pair) form)))
   (t (cons (%subst-form (car form) subst-alist)
            (%subst-form (cdr form) subst-alist)))))


(defun %remove-funcall (form fn-param-sym concrete-fn-sym)
  "Recursively replace (funcall FN-PARAM-SYM ...) or (funcall (function X) ...)
with (CONCRETE-FN-SYM ...) in FORM."
  (cond
   ((atom form) form)
   ((and (eq (car form) 'funcall) (consp (cdr form)))
     (let* ((fn-arg (cadr form))
            (call-args (mapcar (lambda (a) (%remove-funcall a fn-param-sym concrete-fn-sym))
                           (cddr form)))
            (resolved (cond
                       ((eq fn-arg fn-param-sym) concrete-fn-sym)
                       ((and (consp fn-arg) (eq (car fn-arg) 'function)) (cadr fn-arg))
                       (t nil))))
       (if resolved
           `(,resolved ,@call-args)
           `(funcall ,fn-arg ,@call-args))))
   (t (mapcar (lambda (x) (%remove-funcall x fn-param-sym concrete-fn-sym)) form))))


;;; Helper: is this function name already a _GRAD companion?
;;; Used to prevent recursive generation in the def-function macro patch.
;;; src/autodiff.lisp

(defun %fn-name-is-grad-p (name)
  "Returns T if NAME ends with the _GRAD suffix, indicating it is already
a backward companion and should not receive its own companion."
  (let ((s (symbol-name name)))
    (and (> (length s) 5)
         (string= (subseq s (- (length s) 5)) "_GRAD"))))


;;; Helper: extract return variable(s) from the last element of a flat ANF body.
;;; The last element is either a plain symbol (implicit return) or
;;; a (return v0 v1 ...) form.

(defun %extract-return-vars (flat-anf)
  "Returns the list of return-value symbols from FLAT-ANF.
Handles both implicit last-expression and explicit (return v0 v1 ...) forms."
  (let ((last-form (car (last flat-anf))))
    (cond
     ((symbolp last-form)
       (list last-form))
     ((and (consp last-form) (eq (first last-form) 'return))
       (rest last-form))
     (t
       (error "Cannot extract return vars from flat-ANF last form: ~s" last-form)))))


(defun %crisp-integer-tensor-type-p (type-spec)
  "Returns T if TYPE-SPEC resolves to a tensor whose element type is an integer
category (:signed-int or :unsigned-int). Mirrors %crisp-float-tensor-type-p."
  (let ((canonical (canonicalize-type-specifier type-spec)))
    (and (consp canonical)
         (string-equal (symbol-name (first canonical)) "TENSOR")
         (let* ((elem (second canonical))
                (info (gethash elem *crisp-types*)))
           (and info (member (crisp-type-category info)
                             '(:signed-int :unsigned-int)))))))


(defun %integer-tensor-elem-to-float (type-spec)
  "Replaces the element type of an integer tensor with its float analog:
   64-bit integers (long, ulong) → double; all others → float.
   Returns TYPE-SPEC unchanged if it is not an integer tensor."
  (if (%crisp-integer-tensor-type-p type-spec)
      (let* ((canonical (canonicalize-type-specifier type-spec))
             (elem (second canonical))
             (info (gethash elem *crisp-types*))
             (float-elem (if (and info (>= (crisp-type-size info) 64))
                             'double
                             'float)))
        ;; 6-tuple: (tensor elem N addr aln ct)
        (list (nth 0 canonical) float-elem (nth 2 canonical)
              (nth 3 canonical) (nth 4 canonical) (%get-tensor-ct canonical)))
      type-spec))

;;; ----------------------------------------------------------
;;; 101 endeavor: integer-input AD support — type promotion helpers
;;; ----------------------------------------------------------

(defun %crisp-integer-scalar-type-p (type-spec)
  "Returns T if TYPE-SPEC (possibly a type alias) resolves to an integer
scalar type (signed or unsigned).  Mirrors %crisp-float-type-p but for ints."
  (let* ((resolved (if (symbolp type-spec) (resolve-type-alias type-spec) type-spec))
         (info (and (symbolp resolved) (gethash resolved *crisp-types*))))
    (and info (member (crisp-type-category info) '(:signed-int :unsigned-int)))))

(defun %integer-scalar-to-float-scalar (type-spec)
  "Returns the float-analog scalar type for an integer scalar:
   64-bit (long, ulong) → double; smaller ints → float.  Type aliases are
   resolved.  Returns TYPE-SPEC unchanged if it is not an integer scalar."
  (if (%crisp-integer-scalar-type-p type-spec)
      (let* ((resolved (if (symbolp type-spec) (resolve-type-alias type-spec) type-spec))
             (info (gethash resolved *crisp-types*)))
        (if (and info (>= (crisp-type-size info) 64))
            'double
            'float))
      type-spec))

(defun %crisp-integer-cell-type-p (type-spec)
  "Returns T if TYPE-SPEC is a cell whose element type is an integer scalar."
  (let ((canonical (canonicalize-type-specifier type-spec)))
    (and (consp canonical)
         (symbolp (first canonical))
         (string-equal (symbol-name (first canonical)) "CELL")
         (%crisp-integer-scalar-type-p (second canonical)))))

(defun %integer-cell-elem-to-float (type-spec)
  "Replaces the element type of an integer cell with its float analog.
   Returns the keyword form (cell float-elem :address-space addr) — length 4 —
   to satisfy downstream consumers like marshall-cell that reject the canonical
   3-tuple positional form.  Returns TYPE-SPEC unchanged if it is not an
   integer cell."
  (if (%crisp-integer-cell-type-p type-spec)
      (let* ((canonical (canonicalize-type-specifier type-spec))
             (elem (second canonical))
             (addr (nth 2 canonical))
             (float-elem (%integer-scalar-to-float-scalar elem)))
        (list (nth 0 canonical) float-elem :address-space addr))
      type-spec))

;;; ADV-007 (adversarial, 2026-10-12): an enum is an i32; its adjoint slot is a float, like an int's.
(defun %ad-enum-type-p (type-spec)
  "T if TYPE-SPEC (after alias resolution) names a def-enumeration, or is a keyword
   literal's singleton type (keyword :k).  ADV-007."
  (let ((resolved (if (symbolp type-spec) (resolve-type-alias type-spec) type-spec)))
    (or (and (symbolp resolved) (gethash resolved *crisp-enums*) t)
        (and (consp resolved) (eq (first resolved) 'keyword)))))

;;;; ----------------------------------------------------------------------
;;;; Endeavour 223 -- a soa-vector's adjoint type (E1: the same view over S_ADJ)
;;;; See tests/spec/223-soa-vector-autodiff/soa-vector-autodiff.md.
;;;; ----------------------------------------------------------------------

(defun %223-soa-vector-adjoint-type (type-spec)
  "Endeavour 223 (E1): the adjoint type of a soa-vector -- the SAME view over the 101 shadow
   struct.  (soa-vector S addr align) -> (soa-vector S_ADJ addr align).  S_ADJ promotes int
   members to float (as an integer tensor's gradient is a float tensor), and is minted for every
   def-struct under --differentiate (%inject-shadow-struct-forms).  The view geometry (start,
   length, pitch, stride) is in ELEMENTS, so it carries over unchanged.  Returns NIL when
   TYPE-SPEC is not a soa-vector.
   Endeavour 224: S may be a template instance list, (complex float); its shadow is named from
   the instance symbol, COMPLEX_FLOAT -> COMPLEX_FLOAT_ADJ (%224-struct-instance-symbol)."
  (let ((parts (%soa-vector-parts type-spec)))
    (when parts
      (destructuring-bind (s0 addr aln) parts
        (let* ((s (if (consp s0) (or (%224-struct-instance-symbol s0) s0) s0))
               (adj (progn
                      (unless (symbolp s)
                        (error 'crisp.compiler:crisp-compiler-error
                               :message (format nil "The soa-vector element ~s is not a registered struct instance -- instantiate it first, e.g. (gen-~(~a~) ...)."
                                                s0 (if (consp s0) (first s0) s0))))
                      (intern (format nil "~A_ADJ" (symbol-name s)) (symbol-package s))))
               (result (append (list 'soa-vector adj)
                               (when addr (list :address-space addr))
                               (when aln (list :align aln)))))
          (when (consp s0) (log:debug "224: soa-vector element ~s -> instance ~s" s0 s))
          (log:debug "223: soa-vector adjoint type ~s -> ~s" type-spec result)
          result)))))

(defun %promote-to-float-adjoint (type-spec)
  "Generalised float-adjoint type promotion for AD output gradient slots.
   - integer scalar      → float / double scalar
   - enum scalar         → float (an enum is an i32; ADV-007)
   - integer tensor      → float / double tensor (element-type promoted)
   - integer cell        → cell of float / double
   - soa-vector of S     → soa-vector of S_ADJ, same addr / align (endeavour 223, E1)
   - vector of S (AoS)   → vector of S_ADJ, same shape (endeavour 224)
   - everything else     → unchanged (already float, or non-numeric)
   Used to produce caller-supplied _GRAD seed types and input _GRAD output
   types that mirror the input shape with float adjoint values."
  (cond
   ((%soa-vector-parts type-spec) (%223-soa-vector-adjoint-type type-spec))
   ((%224-aos-parts type-spec) (%224-aos-adjoint-type type-spec))
   ((%crisp-integer-tensor-type-p type-spec) (%integer-tensor-elem-to-float type-spec))
   ((%crisp-integer-cell-type-p type-spec) (%integer-cell-elem-to-float type-spec))
   ((%crisp-integer-scalar-type-p type-spec) (%integer-scalar-to-float-scalar type-spec))
   ((%ad-enum-type-p type-spec) 'float)
   (t type-spec)))

;;; ===================================================================
;;; Endeavor 124 (AD issues) C/A2 — the ONE source of truth for adjoint typing.
;;;
;;; An adjoint's type is %promote-to-float-adjoint of the value it shadows:
;;; float/small-int -> float, double/long/ulong -> DOUBLE. These two helpers
;;; centralize that decision (and the typed zero-init) so every backward site —
;;; the kernel walk, the sub-function walk, the FFI VJP path, and the value-if/let
;;; branch handlers — shares one rule instead of hardcoding 0.0 / 'float.
;;; ===================================================================

(defun %ad-promotes-to-double-p (type-spec)
  "T if the ADJOINT of a value of TYPE-SPEC is DOUBLE (double / long / ulong, or a
   cell/tensor thereof). Canonicalizes first, because %promote-to-float-adjoint
   leaves a non-integer type ALIAS unresolved (e.g. a (cell double) alias)."
  (let* ((promoted (%promote-to-float-adjoint type-spec))
         (canon (or (ignore-errors (canonicalize-type-specifier promoted)) promoted)))
    (or (eq promoted 'double)                    ; bare scalar double (e.g. ulong/long param)
        (eq canon 'double)
        (and (consp canon) (eq (second canon) 'double)))))

(defun %ad-zero (double-p)
  "The typed zero literal for a fresh adjoint accumulator: (as double 0.0) when
   DOUBLE-P, else 0.0."
  (if double-p '(as double 0.0) 0.0))

(defun %ad-scalar-adjoint-type (type-spec)
  "The SCALAR adjoint type ('float or 'double) for a scalar value of TYPE-SPEC."
  (if (%ad-promotes-to-double-p type-spec) 'double 'float))

(defvar *ad-any-output-double* nil
  "Dynamically bound (by the kernel walk and the sub-function walk) to T when the
   backward chain runs in double — any output/param/return promotes to double. Read
   by the value-if/let and FFI paths so their fresh adjoints get the typed zero
   (%ad-zero) too, without threading the flag through every call.")



;;; ===================================================================
;;; 101-revisit-autodiff: dynamic vars
;;; ===================================================================

(defvar *record-param-field-adjs* nil
        "Hash table: record-sym -> alist of (FIELD-NAME-STR . FIELD-ADJ-SYM)
   in declaration order.  Bound during backward walk for sub-functions
   with record params, and for kernels with record-valued ANF temps
   (constructed via make-RECORD).  Otherwise NIL.

   Consumers:
     - The accessor rule in %handle-single-value-backward routes adjoint
       flow from (FIELD~ p) to the per-field synth adj.
     - The %construct-struct case flows per-field adjs to constructor args.
     - %emit-sub-fn-backward distributes deltas per-field when an arg is
       a record-valued symbol.")

(defvar *struct-kernel-param-shadows* nil
        "Hash table: struct-kernel-param-sym -> (cons SHADOW-GRAD-SYM FIELD-ADJ-ALIST).
   FIELD-ADJ-ALIST is an alist of (FIELD-NAME-STR . FIELD-ADJ-SYM) in
   declaration order.  Bound by %generate-backward-kernel-ast around
   the backward walk when struct kernel params are present.  Used by:
     - The accessor rule in %handle-single-value-backward.
     - The shadow-write postprocessor.")


;;; ===================================================================
;;; 101-revisit-autodiff: pre-registration helpers
;;; ===================================================================
;;;
;;; Pre-registration runs BEFORE def-record / def-struct macros expand and
;;; register types in *crisp-types*.  To know a record's runtime-field count
;;; at pre-reg time, we scan the forms list ourselves and build an alist.
;;; Post-walk-code-forms paths can fall back to *crisp-types*.

(defun %scan-forms-for-record-info (forms)
  "Walks FORMS (recursing through progn / with-template-type) and returns
   an alist mapping (symbol-name TYPE-NAME) -> count of non-:c-t,
   non-brand runtime fields. Used during pre-registration when *crisp-types*
   isn't yet populated.

   Includes BOTH def-record AND def-struct (records and structs at the
   sub-function AD level both contribute their field count toward the
   differentiability gate).  Also includes derived-from-{record,struct}
   types: when (def-derived-type NEW BASE ...) is encountered and BASE is
   already in the alist, NEW is added with the same field count.

   The name `record-info` is historical; the alist now tracks structs too."
  (let ((info nil))
    (labels ((scan (forms)
                   (dolist (f forms)
                     (cond
                      ((and (consp f)
                            (or (eq (car f) 'def-record)
                                (eq (car f) 'def-struct)))
                        (let* ((name (second f))
                               (members (cddr f))
                               (rt-count
                                (count-if
                                    (lambda (m)
                                      (and (consp m)
                                           (not (eq (car m) 'brand))
                                           (not (and (consp m) (eq (third m) :c-t)))))
                                    members)))
                          (push (cons (symbol-name name) rt-count) info)))
                      ((and (consp f) (eq (car f) 'def-derived-type)
                            (>= (length f) 3)
                            (symbolp (second f))
                            (symbolp (third f)))
                        (let* ((new-name (second f))
                               (base-name (third f))
                               (base-entry (assoc (symbol-name base-name) info
                                                  :test #'string-equal)))
                          (when base-entry
                                (push (cons (symbol-name new-name) (cdr base-entry)) info))))
                      ((and (consp f) (eq (car f) 'progn))
                        (scan (rest f)))
                      ((and (consp f) (eq (car f) 'with-template-type))
                        (scan (cddr f)))))))
      (scan forms))
    info))


(defun %resolve-to-base-type-for-structs-or-records (pd-type)
  "If PD-TYPE names a derived type whose base is a struct OR a record,
   returns the base type symbol.  Otherwise returns PD-TYPE unchanged.
   Used by sub-function gate widening to accept derived-from-struct types
   in addition to derived-from-record types."
  (let* ((base (if (consp pd-type) (first pd-type) pd-type)))
    (or (cl:ignore-errors
          (cl:let ((computed (compute-base-type pd-type)))
            (cl:when (and (symbolp computed)
                          (or (%crisp-record-type-p computed)
                              (%crisp-struct-type-p computed)))
              computed)))
        base)))

(defun %count-differentiable-contributions (pd-type &optional record-info)
  "Returns the number of SCALAR-DELTA contributions this parameter type
   makes at the SUB-FUNCTION level (def-function).  Used to size the
   multi-value-return arity at the sub-fn _GRAD boundary.

   - Records / derived-from-records  -> runtime-field count (per-field deltas).
   - Structs  / derived-from-structs -> runtime-field count (same convention).
   - Float scalars                   -> 1.
   - Tensors, cells, integer scalars -> 0.  These contribute zero scalar
     deltas; tensors flow grad via &out grad-tensor params instead
     (see %has-tensor-diff-param-p and the tensor-sub-fn pipeline).

   RECORD-INFO (optional alist of (NAME-STR . FIELD-COUNT)) bridges the
   pre-registration ordering issue where *crisp-types* isn't yet
   populated. When supplied, it takes priority over the runtime registry."
  (let* ((base (if (consp pd-type) (first pd-type) pd-type))
         (name-str (and (symbolp base) (symbol-name base)))
         (info-hit (and record-info name-str
                        (assoc name-str record-info :test #'string-equal)))
         (resolved (%resolve-to-base-type-for-structs-or-records pd-type)))
    (cond
     (info-hit (cdr info-hit))
     ;; Handles (tensors AND cells) flow grad via &out, not via scalar
     ;; deltas.  0 scalar deltas.
     ((%crisp-handle-param-type-p pd-type) 0)
     ((or (%crisp-record-type-p resolved)
          (%crisp-struct-type-p resolved))
       (length (or (%get-record-runtime-fields resolved) '())))
     ((%crisp-float-type-p pd-type) 1)
     (t 0))))

;;; ===================================================================
;;; Endeavor 124 (AD issues) A2 — activity analysis for integer sub-fn params.
;;;
;;; Integer scalar sub-function params are gradient-inert by default (the sub-fn
;;; multi-value-return ABI counts float=1, int=0). Crisp differentiates integers
;;; at the KERNEL boundary but the rule was never ported to the sub-fn boundary.
;;; A blanket "count ints as 1" corrupts STRUCTURAL ints (indices / tensor
;;; metadata / tile descriptors in generated functions). So we count an int param
;;; only when it is ACTIVE — it differentiably reaches the function's return value.
;;;
;;; %active-scalar-vars is a lightweight backward-reachability pass over the SOURCE
;;; body (pure syntax — no types/semantic tree). Per-op EDGE TABLE decides which
;;; operand positions propagate activeness (the index of ~, the condition of if,
;;; and comparison results do NOT). Structural ints fall out as "inactive" for
;;; free — no special-casing.
;;; ===================================================================

(defun %asv-union (exprs env)
  "Union of %active-scalar-vars over EXPRS."
  (let ((acc nil))
    (dolist (e exprs acc)
      (setf acc (union acc (%active-scalar-vars e env) :test #'eq)))))

(defun %active-scalar-vars (expr env)
  "Set (list) of scalar symbols that DIFFERENTIABLY affect EXPR's value. ENV is an
   alist mapping a let-bound symbol to its own active-scalar-var set.
   Endeavour 223: an indexed accessor (m~ obj i ..) propagates nothing, as ~ does."
  (cond
   ((symbolp expr) (let ((e (assoc expr env))) (if e (cdr e) (list expr))))
   ((not (consp expr)) nil)                         ; numbers / other atoms
   (t
     (let ((name (and (symbolp (car expr)) (symbol-name (car expr)))))
       (cond
        ((null name) nil)
        ;; Endeavour 170: every operand of a hardware math op propagates.
        ((%hw-op-form-op expr) (%asv-union (cdr expr) env))
        ;; Endeavour 173: a shuffle propagates activeness from its VALUE operand only -- the
        ;; target lane / delta / mask is a lane coordinate and carries no gradient.
        ((%shuffle-form-op expr) (%asv-union (list (second expr)) env))
        ;; differentiable arithmetic — every operand propagates.
        ;; Endeavor 146 Gap 2: REM and MOD belong here, not in a skip list.  d(rem)/da = 1
        ;; and d(rem)/db = -trunc(a/b), so BOTH positions genuinely carry activeness.  An
        ;; integer index expression like (rem li 8) still contributes nothing, because `li`
        ;; is inactive — which is exactly the "structural ints fall out as inactive for
        ;; free" property this table is built on.
        ((member name '("+" "-" "*" "/" "REM" "MOD") :test #'string-equal)
          (%asv-union (cdr expr) env))
        ;; Endeavor 128: unary transcendentals propagate through their single arg.
        ((member name '("SIN" "COS" "SQRT" "EXP" "LOG" "LOG2" "TAN"
                        "ASIN" "ACOS" "ATAN" "TANH" "ABS") :test #'string-equal)
          (%active-scalar-vars (cadr expr) env))
        ;; Endeavor 128: binary transcendentals — both operands propagate.
        ((member name '("POW" "ATAN2") :test #'string-equal)
          (%asv-union (cdr expr) env))
        ;; numeric conversions propagate (conservative).
        ((and (>= (length name) 3) (string-equal (subseq name 0 3) "TO-"))
          (%asv-union (cdr expr) env))
        ;; tensor/cell read: no SCALAR activity (the index does not propagate; the
        ;; tensor/cell itself flows grad via its own &out grad-handle).
        ((string-equal name "~") nil)
        ;; Endeavour 223: an accessor with an object AND an index -- (x~ sv i), a soa member read --
        ;; is an element read like ~: the index is a coordinate, not a value, and the container
        ;; flows grad via its own &out handle.  Without this the fallback below marked i ACTIVE,
        ;; which gave the companion a double gradient slot for a ulong index (BUG 189's mismatch).
        ;; Only INTEGER params are gated by this analysis, so nothing differentiable is lost.
        ((and (> (length name) 1)
              (cl:char= (cl:char name (1- (length name))) #\~)
              (consp (cdr expr)) (consp (cddr expr)))
          nil)
        ;; Endeavour 193: die, the asserts and the log forms produce no value -- nothing propagates.
        ((member name '("DIE" "R-T-ASSERT" "R-T-ASSERT-0" "R-T-OUTPUT" "R-T-OUTPUT-0" "%193-LOG-MESSAGE")
                 :test #'string=)
          nil)
        ;; comparisons: 0 gradient — nothing propagates.  Endeavour 219: NOT and Crisp's "!=" too.
        ((member name '("<" ">" "<=" ">=" "=" "/=" "!=" "NOT") :test #'string-equal) nil)
        ;; conditionals: the branches propagate, the CONDITION does not.
        ((member name '("IF" "IF+") :test #'string-equal)
          (union (%active-scalar-vars (caddr expr) env)
                 (%active-scalar-vars (cadddr expr) env) :test #'eq))
        ((member name '("WHEN" "WHEN+" "UNLESS" "UNLESS+") :test #'string-equal)
          (%active-scalar-vars (caddr expr) env))
        ;; let: bind each var to its init's active set, then evaluate the body.
        ((string-equal name "LET")
          (let ((new-env env))
            (dolist (b (cadr expr))
              (when (and (consp b) (= (length b) 2) (symbolp (car b)))
                    (push (cons (car b) (%active-scalar-vars (cadr b) new-env)) new-env)))
            (%active-scalar-vars (car (last (cddr expr))) new-env)))
        ((string-equal name "RETURN") (%asv-union (cdr expr) env))
        ((string-equal name "PROGN") (%active-scalar-vars (car (last (cdr expr))) env))
        ;; sub-fn / other call: over-approximate — all args propagate. Safe (a
        ;; spuriously-active int just gets a 0-gradient slot); never runs on the
        ;; generated structural-int machinery (this pass is source-only).
        (t (%asv-union (cdr expr) env)))))))

(defun %active-scalar-param-set (params body-forms)
  "Subset of PARAMS (symbols) that are ACTIVE — differentiably affect the value of
   BODY-FORMS' final form (the function's return)."
  (when body-forms
    (intersection params (%active-scalar-vars (car (last body-forms)) nil) :test #'eq)))

(defun %count-active-contributions (pd-type sym active-set &optional record-info)
  "Like %count-differentiable-contributions, but an INTEGER scalar param counts 1
   only when SYM is in ACTIVE-SET (A2 activity analysis). Float / tensor / cell /
   record behavior is unchanged — this only ADDS active-int contributions."
  (let ((base (%count-differentiable-contributions pd-type record-info)))
    (if (and (zerop base)
             (%crisp-integer-scalar-type-p pd-type)
             (member sym active-set :test #'eq))
        1
        base)))

;;; ======================================================================
;;; BUG 038 — gradients through a VOID SUB-FUNCTION call, by INLINING.
;;;
;;; 137/04's kernel copies a 4x4 tile of A into C through a staging sub-function.  That is the
;;; identity, dA = dC, and there is nothing in it that is not differentiable — yet it returned a
;;; gradient of exactly 0.0.  Three separate silent failures stacked on the one call; see
;;; tests/spec/145-mma-autodiff/17-void-subfn-vjp-bmg.crisp for the full account.
;;;
;;; THE SHAPE OF THE FIX.  Endeavor 111 Phase 1c already put the AD splice in the right place:
;;; `load-tile-at` -> %load-tile-at-bwd and `store-tile-at` -> %store-tile-at-bwd.  The kernel's
;;; `store-tile` already produced its backward edge.  The ONLY missing edge was the `load-tile`
;;; hidden inside the sub-function, which the walk never saw.  So rather than repair the _GRAD
;;; companion path, we stop needing it: INLINE the callee's body at the call site and walk it
;;; with the ordinary statement walker.  Every per-construct rule then applies inside a
;;; sub-function exactly as it does inside a kernel, automatically and for all of them.
;;;
;;; This is the endeavor-145 lesson applied again: the previous design derived a sub-function's
;;; backward THROUGH one chosen realisation (generate a companion, thread grad-outs through its
;;; &out params, call it), and that realisation's requirements — a recognisable tensor param
;;; type, a well-formed companion, correct tensor-param indices — became de-facto conditions for
;;; a gradient existing at all.  They are conditions on the LOWERING, not on the derivative.
;;; Inlining needs none of them.  The companion path is KEPT as the fallback: it is still the
;;; right lowering for scalar math sub-functions (one copy of the code, not one per call site)
;;; and it is MANDATORY for FFI, where there is no body to inline.
;;; ======================================================================
(defun %crisp-tensor-param-type-p (pd-type)
  "Returns T if PD-TYPE is a tensor (float-element or integer-element) at the sub-function
   level.  Used to decide whether a sub-fn param contributes a tensor grad-out (vs a scalar
   delta).

   Handles four forms:
   - List form: (tensor float 1 ...) — caught by the existing helpers.
   - Mangled-template-name symbol: TENSOR_FLOAT_1_GLOBAL_COMPACT_LAST — produced by Crisp's
     template instantiation.  Detected by name prefix.
   - Plain symbol naming a registered tensor type.
   - BUG 038: a user `def-type` ALIAS of a tensor/vector/matrix type.  The docstring always
     claimed the third case was handled, but nothing resolved aliases, so

         (def-type mat-t (matrix float ...))
         (def-function stage (src tile) (declare #'(mat-t tile-t => ulong)) ...)

     looked like a function with NO differentiable parameters at all.  %generate-backward-
     function-ast then took its `(zerop n-float-params)` early return, which does not merely skip
     the companion — it marks the function gradient-INERT, so calls to it are skipped in the
     backward walk deliberately and silently, as a documented zero.  Aliasing a parameter type is
     not a semantic change, so it must not be an AD-visible one.  %is-tensor-alias already
     existed for precisely this question."
  (or (%crisp-float-tensor-type-p pd-type)
      (%crisp-integer-tensor-type-p pd-type)
      (and (symbolp pd-type)
           (let ((name (symbol-name pd-type)))
             (and (>= (length name) 7)
                  (string-equal "TENSOR_" (subseq name 0 7)))))
      (%is-tensor-alias pd-type)))

(defun %crisp-cell-param-type-p (pd-type)
  "Returns T if PD-TYPE is a cell of a SCALAR element type (float or
   integer) at the sub-function level.  Cells flow grad via &out
   grad-cell, same pattern as tensors.

   Cells of structs/records are NOT accepted here — their grad-cell
   would need to be a cell of the corresponding shadow type, and the
   chain rule for `(set! (field~ (~ c)) ...)` is structurally different
   (deferred).

   Recognizes three forms (mirrors %crisp-tensor-param-type-p):
   - List form: (cell float :address-space :global ...).
   - Mangled template name like CELL_FLOAT_GLOBAL — produced by Crisp's
     template instantiation.  Detected by name prefix + scalar element.
   - Plain symbol naming a registered cell type."
  (let ((canonical (canonicalize-type-specifier pd-type)))
    (cond
     ((and (consp canonical) (symbolp (first canonical))
           (string-equal (symbol-name (first canonical)) "CELL"))
       (let ((elem (second canonical)))
         (or (%crisp-float-type-p elem)
             (%crisp-integer-scalar-type-p elem))))
     ((and (symbolp pd-type)
           (let ((name (symbol-name pd-type)))
             (and (>= (length name) 5)
                  (string-equal "CELL_" (subseq name 0 5)))))
       (let ((name (symbol-name pd-type)))
         (let* ((after-cell (subseq name 5))
                (underscore (position #\_ after-cell))
                (elem-str (if underscore
                              (subseq after-cell 0 underscore)
                              after-cell)))
           (member elem-str '("FLOAT" "DOUBLE" "HALF" "BFLOAT16"
                                      "INT" "LONG" "SHORT" "CHAR"
                                      "UINT" "ULONG" "USHORT" "UCHAR")
                   :test #'string-equal))))
     (t nil))))

(defun %crisp-handle-param-type-p (pd-type)
  "Returns T for any sub-fn param type that flows grad via &out grad-handle:
   tensors AND cells.  Both go through the same convention — paired with
   an &out grad-handle of matching shape, body atomic-adds into it.
   Endeavour 223: soa-vectors too.  222 registers a soa-vector as a def-RECORD (its 7 ABI slots),
   so without this a soa param of a def-function was SROA'd into six scalar adjoints and its member
   reads had no rule; as a handle it pairs with an &out (soa-vector S_ADJ ..) like a tensor."
  (or (%crisp-tensor-param-type-p pd-type)
      (%crisp-cell-param-type-p pd-type)
      (and (%soa-vector-parts pd-type) t)))

(defun %has-tensor-diff-param-p (env)
  "Returns T if ENV contains at least one non-&OUT parameter that flows
   grad via a paired &out grad-handle (tensor OR cell).  Used by the
   sub-function pre-reg + _GRAD generator gates: a sub-fn with such
   params is differentiable even when its scalar-delta count is zero.

   Name is historical (originally tensor-only); now covers cells too."
  (some (lambda (pd)
          (and (not (string-equal (symbol-name (parameter-def-name pd)) "&OUT"))
               (%crisp-handle-param-type-p (parameter-def-type pd))))
      env))

(defun %trivial-accessor-body-p (body-forms)
  "Returns T if BODY-FORMS is a single (return (%extract-struct-member obj idx))
   — i.e. a trivial field-extraction accessor.  Used to detect auto-generated
   accessors that def-derived-type emits without a `(crisp-system-generated)`
   declaration (def-record's accessors ARE marked, but def-derived-type's are
   not).  These accessors don't need their own _GRAD: the kernel-side accessor
   rule handles them inline."
  (let ((real-forms (remove-if (lambda (f)
                                 (and (consp f) (member (car f) '(declare))))
                        body-forms)))
    (and (= (length real-forms) 1)
         (let ((form (first real-forms)))
           (and (consp form) (eq (car form) 'return)
                (consp (second form))
                (symbolp (caadr form))
                (string-equal (symbol-name (caadr form)) "%EXTRACT-STRUCT-MEMBER"))))))


;;; ===================================================================
;;; 101: Shadow Struct generation (Part 1 of 3)
;;; ===================================================================
;;;
;;; Per the shadow-struct-plan: every (def-struct NAME ...) at top level
;;; gets a paired (def-struct NAME_ADJ ...) injected before compile-module
;;; processes the forms.  Shadow fields have adjoint-promoted types:
;;;
;;;   - float scalar          -> same
;;;   - integer scalar        -> float (or double for long/ulong)
;;;   - nested struct         -> <INNER>_ADJ
;;;   - branded primitive     -> base type, then promote
;;;
;;; Brand declarations on the forward are NOT copied to the shadow
;;; (gradients of brands aren't meaningful).

(defun %adj-type-for-field (forward-type &optional struct-name-set)
  "Returns the adjoint type for a forward struct field's TYPE, per
   the 101 promotion rules.

   - half / bfloat16      -> float (endeavour 163: 16-bit values, 32-bit gradients; BUG 191)
   - other float scalar   -> same
   - integer scalar       -> float (or double for long/ulong)
   - branded primitive    -> base type, then promote (same rules)
   - nested struct        -> <INNER>_ADJ

   STRUCT-NAME-SET (optional hash table, symbol->T) covers struct types
   that will be defined by upcoming def-struct forms in the same
   compilation unit but haven't been registered in *crisp-types* yet.
   At shadow-injection time (before any macro expansion), this is the
   only way to know which symbols are struct types."
  (let ((result
         (cond
          ((%crisp-narrow-float-scalar-p forward-type) 'float)
          ((%crisp-float-type-p forward-type) forward-type)
          ((%crisp-integer-scalar-type-p forward-type)
            (%integer-scalar-to-float-scalar forward-type))
          ((and (symbolp forward-type)
                (is-brand-type-p forward-type))
            (let* ((brand (is-brand-type-p forward-type))
                   (base (brand-definition-base-type brand)))
              (cond
               ((%crisp-narrow-float-scalar-p base) 'float)
               ((%crisp-float-type-p base) base)
               ((%crisp-integer-scalar-type-p base)
                 (%integer-scalar-to-float-scalar base))
               (t forward-type))))
          ((and (symbolp forward-type)
                (or (let ((info (gethash forward-type *crisp-types*)))
                      (and info (eq (crisp-type-category info) :struct)))
                    (and struct-name-set
                         (gethash forward-type struct-name-set))))
            (intern (format nil "~A_ADJ" (symbol-name forward-type))
                    (symbol-package forward-type)))
          (t forward-type))))
    (log:debug "223/BUG 191: shadow member type ~s -> ~s" forward-type result)
    result))

(defun %generate-shadow-def-struct-form (def-struct-form &optional struct-name-set)
  "Given (def-struct NAME (f0 t0) (f1 t1) ... brand-decls...), returns
   the matching (def-struct NAME_ADJ (f0 adj_t0) (f1 adj_t1) ...) form.
   Brand declarations are dropped.  :c-t members are preserved (their
   value is a forward-time constant; not differentiable but harmless).
   STRUCT-NAME-SET enables recognizing nested struct field types whose
   def-struct forms appear elsewhere in the compilation unit."
  (let* ((name (second def-struct-form))
         (members (cddr def-struct-form))
         (shadow-name (intern (format nil "~A_ADJ" (symbol-name name))
                              (symbol-package name)))
         (shadow-members
          (loop for m in members
                  unless (and (consp m) (eq (car m) 'brand))
                collect (cond
                         ((and (consp m) (>= (length m) 2))
                           (list* (first m)
                             (%adj-type-for-field (second m) struct-name-set)
                             (cddr m)))
                         (t m)))))
    `(def-struct ,shadow-name ,@shadow-members)))

(defun %collect-struct-names-from-forms (forms)
  "Walks FORMS at the top level and returns a hash table mapping each
   (def-struct NAME ...) NAME (and only structs, not records) to T.
   Used by shadow-injection to recognize struct field types when
   *crisp-types* isn't yet populated."
  (let ((set (make-hash-table :test 'eq)))
    (dolist (f forms)
      (when (and (consp f) (eq (car f) 'def-struct) (symbolp (second f)))
            (setf (gethash (second f) set) t)))
    set))

(defun %inject-shadow-struct-forms (forms)
  "Walks FORMS at the top level.  After each (def-struct NAME ...) that
   defines a NON-shadow struct, appends (def-struct NAME_ADJ ...).
   Already-shadow structs (name ends with _ADJ) are passed through.
   def-record forms are left untouched (records SROA, no shadow needed).
   Other forms unchanged.

   First pass collects all struct names so the shadow generator can
   recognize nested struct field types."
  (let ((struct-names (%collect-struct-names-from-forms forms))
        (result nil))
    (dolist (f forms)
      (push f result)
      (when (and (consp f)
                 (eq (car f) 'def-struct)
                 (symbolp (second f))
                 (let ((n (symbol-name (second f))))
                   (or (< (length n) 4)
                       (not (string-equal "_ADJ" (subseq n (- (length n) 4)))))))
            (push (%generate-shadow-def-struct-form f struct-names) result)))
    (nreverse result)))


;;; ===================================================================
;;; 101: Struct kernel-param AD machinery (Shadow Struct, part 2 of 3)
;;; ===================================================================
;;;
;;; - %crisp-struct-type-p: predicate for struct-category types (not records).
;;; - %register-shadow-anf-intermediates: pre-scans flat-anf for synthetic
;;;   temps bound to nested-struct accessors, so their own accessor calls
;;;   route deeper into the shadow.
;;; - %fix-struct-shadow-writes: postprocesses the backward-walk output to
;;;   replace the default scalar input-grad-write with the correct shadow-
;;;   struct constructor write.

(defun %crisp-struct-type-p (type-spec)
  "Returns T if TYPE-SPEC names a registered def-struct (category :struct).
   Distinct from %crisp-record-type-p (which checks category :record).
   Endeavour 224: a template instance list, e.g. (complex float), is checked as its instance
   (COMPLEX_FLOAT); before, the head COMPLEX -- the template, not a type -- was looked up."
  (let* ((inst (and (consp type-spec) (%224-struct-instance-symbol type-spec)))
         (base (cond (inst inst)
                     ((consp type-spec) (first type-spec))
                     (t type-spec)))
         (info (and (symbolp base) (gethash base *crisp-types*))))
    (when inst (log:debug "224: %crisp-struct-type-p ~s -> instance ~s" type-spec inst))
    (and info (eq (crisp-type-category info) :struct))))

(defun %shadow-type-name-for (struct-type-name)
  "Returns the shadow struct's type symbol for STRUCT-TYPE-NAME."
  (intern (format nil "~A_ADJ" (symbol-name struct-type-name))
          (symbol-package struct-type-name)))

(defun %make-shadow-constructor-name-for (struct-type-name)
  "Returns the MAKE-<TYPE>_ADJ constructor symbol for STRUCT-TYPE-NAME."
  (intern (format nil "MAKE-~A_ADJ" (symbol-name struct-type-name))
          (symbol-package struct-type-name)))

(defun %nested-field-info-p (field-info)
  "T if FIELD-INFO from a struct-shadow alist refers to a nested struct
   (an alist), as opposed to a scalar leaf (a symbol)."
  (and (listp field-info)
       field-info
       (consp (first field-info))
       (stringp (caar field-info))))

(defun %register-shadow-anf-intermediates (flat-anf shadow-ht)
  "Pre-scans FLAT-ANF for bindings of the shape (TEMP (FIELD~ SHADOW-TRACKED-SYM))
   where SHADOW-TRACKED-SYM is in SHADOW-HT and the field's info is a
   nested-struct alist.  Registers TEMP in SHADOW-HT (with the nested
   alist as TEMP's field-adj-alist) so subsequent accessor calls on TEMP
   can route deeper.  Mutates SHADOW-HT in place.

   Must run BEFORE the backward walk so the accessor case can consult
   the augmented map."
  (dolist (form flat-anf)
    (when (and (consp form)
               (= (length form) 2)
               (symbolp (car form))
               (consp (cadr form))
               (symbolp (caadr form))
               (let ((fname (symbol-name (caadr form))))
                 (and (> (length fname) 1)
                      (cl:char= (cl:char fname (1- (length fname))) #\~)))
               (= (length (cadr form)) 2)
               (symbolp (cadadr form))
               (gethash (cadadr form) shadow-ht))
          (let* ((temp (car form))
                 (expr (cadr form))
                 (accessor-name (symbol-name (car expr)))
                 (field-name-str (subseq accessor-name 0 (1- (length accessor-name))))
                 (parent-sym (cadr expr))
                 (parent-entry (gethash parent-sym shadow-ht))
                 (parent-field-alist (if (and (consp parent-entry) (symbolp (car parent-entry)))
                                         (cdr parent-entry)
                                         parent-entry))
                 (field-entry (assoc field-name-str parent-field-alist :test #'string-equal))
                 (field-info (cdr field-entry)))
            (when (%nested-field-info-p field-info)
                  (setf (gethash temp shadow-ht) field-info))))))

(defun %build-struct-field-adj-alist (param-sym struct-type pkg)
  "Recursively builds a field-adj-alist for a struct kernel param of
   STRUCT-TYPE.  Each entry is (FIELD-NAME-STR . FIELD-INFO) where:

   - For scalar fields: FIELD-INFO is the per-field adj symbol
     (e.g. r_top-left_x_adj).
   - For nested struct fields: FIELD-INFO is itself an alist of the
     same shape, recursively descended.

   PARAM-SYM is the prefix used when generating leaf adj sym names
   (so leaves nested under r.top-left get names like r_top-left_x_adj)."
  (let ((fields (%get-record-runtime-fields struct-type)))
    (loop for (fname ftype) in fields
          for fname-str = (symbol-name fname)
          collect
            (cons fname-str
                  (cond
                   ((%crisp-struct-type-p ftype)
                     (let ((nested-prefix
                            (intern (format nil "~A_~A"
                                      (symbol-name param-sym)
                                      (symbol-name fname))
                                    pkg)))
                       (%build-struct-field-adj-alist nested-prefix ftype pkg)))
                   (t
                     (intern (format nil "~A_~A_ADJ"
                               (symbol-name param-sym)
                               (symbol-name fname))
                             pkg)))))))


(defun %build-shadow-ctor-form (struct-type-name field-adj-alist pkg)
  "Builds a (MAKE-<S>_ADJ :field1 val1 :field2 val2 ...) form recursively.
   For scalar leaf fields, val is wrapped in (%volatile-read SYM) — see
   IGC SROA-aliasing workaround commentary above."
  (let ((ctor (%make-shadow-constructor-name-for struct-type-name)))
    (cons ctor
          (loop for (fname-str . field-info) in field-adj-alist
                  append
                  (list (intern fname-str :keyword)
                        (cond
                         ((%nested-field-info-p field-info)
                           (let* ((fields (%get-record-runtime-fields struct-type-name))
                                  (fentry (find fname-str fields
                                            :key (lambda (f) (symbol-name (first f)))
                                            :test #'string-equal))
                                  (inner-type (when fentry (second fentry))))
                             (if (and inner-type (%crisp-struct-type-p inner-type))
                                 (%build-shadow-ctor-form inner-type field-info pkg)
                                 0)))
                         (t (list '%volatile-read field-info))))))))

(defun %collect-all-leaf-adj-syms (field-adj-alist)
  "Collects all leaf adj syms (scalars at the bottom of a nested alist)
   recursively."
  (loop for (fname-str . field-info) in field-adj-alist
          append (if (%nested-field-info-p field-info)
                     (%collect-all-leaf-adj-syms field-info)
                     (list field-info))))

(defun %ensure-leaf-adj-bindings (form leaf-adj-syms)
  "If FORM is `(let (bindings) body...)`, augments the bindings list with
   `(sym 0.0)` for each sym in LEAF-ADJ-SYMS not already bound.  Used to
   ensure that leaf adj syms referenced ONLY by the shadow-write
   postprocessor (i.e. unused in the kernel body) have valid zero-init
   bindings."
  (cond
   ((and (consp form) (eq (first form) 'let))
     (let* ((existing-bindings (second form))
            (existing-syms (mapcar (lambda (b)
                                     (if (consp b) (first b) b))
                               existing-bindings))
            (missing (remove-if (lambda (s)
                                  (member s existing-syms :test #'eq))
                         leaf-adj-syms))
            (additions (mapcar (lambda (s) (list s 0.0)) missing)))
       (if additions
           `(let ,(append existing-bindings additions)
              ,@(cddr form))
           form)))
   (t form)))

(defun %fix-struct-shadow-writes (form struct-shadow-info)
  "Postprocesses the kernel backward walk's output.  For each struct
   kernel input S in STRUCT-SHADOW-INFO, replaces the default scalar
   input-grad-write `(set! S_GRAD S_ADJ)` with the correct shadow-
   struct write `(set! (~ S_GRAD) (MAKE-<S>_ADJ ...))` — building
   the shadow constructor recursively for nested struct fields.

   STRUCT-SHADOW-INFO is the alist returned as the 9th value of
   %expand-record-kernel-inputs:
     ((STRUCT-PARAM-SYM SHADOW-GRAD-SYM SHADOW-TYPE FIELD-ADJ-ALIST) ...)

   Other (set! ...) forms are passed through unchanged."
  (labels ((rewrite (f)
                    (cond
                     ((atom f) f)
                     ((and (consp f) (eq (first f) 'set!) (= (length f) 3)
                           (symbolp (second f)))
                       (let ((entry (find (second f) struct-shadow-info
                                      :key #'second :test #'eq)))
                         (if entry
                             (let* ((shadow-type (third entry))
                                    (field-alist (fourth entry))
                                    (forward-type
                                     (intern (subseq (symbol-name shadow-type)
                                                     0 (- (length (symbol-name shadow-type)) 4))
                                             (symbol-package shadow-type))))
                               `(set! (~ ,(second f))
                                      ,(%build-shadow-ctor-form forward-type field-alist
                                                                (symbol-package (second f)))))
                             f)))
                     ((consp f) (mapcar #'rewrite f))
                     (t f))))
    (rewrite form)))

;;; ===================================================================
;;; Endeavor 145 (MMA autodiff) — P1: gradient-inert shape queries.
;;;
;;; An MMA kernel does not fail to differentiate at the MMA — it fails at the SHAPE
;;; QUERY, well before it gets there.  132/06-tiled-matmul dies with
;;;   "Function INNER-DIMENSION is not differentiable"
;;; on its very first binding.
;;;
;;; `inner-dimension` and `outer-dimensions` read K / M / N out of the operands'
;;; extents.  They depend on the matrices' SHAPE, never on their VALUES, so their
;;; gradient contribution is identically zero — exactly like extents~ / strides~ /
;;; num-rows, which are already skipped.
;;;
;;; The two forms fail DIFFERENTLY, and the difference is the whole of P1:
;;;
;;;   inner-dimension  -> single-value binding.  The backward WALK rejects it.
;;;                       Fix: %backward-skip-fn-p.
;;;   outer-dimensions -> MULTI-value binding.  The walk already ignores it
;;;                       correctly, but the backward kernel's primal REPLAY drops
;;;                       it, so the bound vars are unbound in the backward body
;;;                       ("Unknown variable M").
;;;                       Fix: %collect-forward-primal-bindings, called from
;;;                       %generate-backward-kernel-ast.
;;;
;;; Specs: tests/spec/145-mma-autodiff/01-inner-dimension-inert.crisp
;;;        tests/spec/145-mma-autodiff/02-outer-dimensions-inert.crisp
;;; ===================================================================

;; NOTE (145 P3b): this is the P1 body, renamed so the final %backward-skip-fn-p (further
;; down, which adds MAKE-REGISTER-TILE) can delegate to it instead of duplicating the list.
;; When folding back into src/, merge the two into one definition.
(defun %backward-skip-fn-p-145p1-base (fn-sym)
  "Returns T if FN-SYM should be silently skipped in the AD backward walk.

   Endeavor 145 P1: INNER-DIMENSION / OUTER-DIMENSIONS join the gradient-inert shape
   queries.  Both are pure reads of a tensor's extents — `(inner-dimension A B)` is K,
   `(outer-dimensions A B)` is (values M N) — so they carry no value dependence and
   contribute exactly zero gradient, like EXTENTS~ / STRIDES~ / NUM-ROWS above them.
   Their forward values remain available to the backward via the primal replay in
   %generate-backward-kernel-ast."
  (let ((name (symbol-name fn-sym)))
    (cl:flet ((prefix-or-mangled-p (prefix)
                                   (let ((plen (length prefix)))
                                     (or (string= name prefix)
                                         (and (> (length name) plen)
                                              (string= (subseq name 0 plen) prefix)
                                              (cl:char= (cl:char name plen) #\_))))))
      (or
       (find #\% name)
       (string= name "AS")
       (and (>= (length name) 3) (string= (subseq name 0 3) "AS-"))
       (loop for suffix in '("ULONG" "LONG" "UINT" "INT" "USHORT" "SHORT" "UCHAR" "CHAR" "BOOL")
               when (and (>= (length name) (+ 3 (length suffix)))
                         (string= (subseq name 0 3) "TO-")
                         (string= (subseq name (- (length name) (length suffix))) suffix))
               return t)
       (loop for prefix in '("NUM-ROWS" "NUM-COLS" "GET-LAYOUT" "BYTES~"
                                        "LENGTH~" "EXTENTS~" "STRIDES~" "PARENT~"
                                        "CONTIGUOUS-TERM~" "ELEMENT-TYPE~" "ADDRESS-SPACE~"
                                        "ALIGN~" "NUM-DIMS~" "OFFSET~"
                                        "MAKE-MATRIX" "MAKE-VECTOR" "MAKE-CELL" "MAKE-TENSOR"
                                        ;; 111 Phase 1c: scratch constructors are gradient-inert.
                                        "MAKE-SCRATCH-CELL" "MAKE-SCRATCH-VECTOR"
                                        "MAKE-SCRATCH-MATRIX" "MAKE-SCRATCH-TENSOR"
                                        ;; 123 (FFI-AD): handle constructor / deref and the
                                        ;; pointer/handle TYPE constructors are gradient-inert.
                                        ;; (base-ptr~ is handled by the accessor path; FFI
                                        ;; buffer gradients flow via shadow pointers routed in
                                        ;; %emit-foreign-backward.)
                                        "MAKE-C-HANDLE" "GET-POINTER" "C-POINTER" "C-HANDLE"
                                        "TRANSPOSE" "TRANSPOSE!" "ROW" "COL" "SLICE"
                                        ;; 145 P1 (MMA autodiff): the MMA shape queries are pure
                                        ;; extent reads — zero value dependence, zero gradient.
                                        "INNER-DIMENSION" "OUTER-DIMENSIONS"
                                        "GET-GLOBAL-ID" "GET-LOCAL-ID" "GET-WORKGROUP-ID"
                                        "GET-NUM-GROUPS" "GET-LOCAL-WORK-SIZE"
                                        "GET-GLOBAL-WORK-SIZE" "GET-GLOBAL-OFFSET"
                                        "GET-GLOBAL-ID-ABS" "GET-WORK-DIM"
                                        "GET-LOCAL-LINEAR-ID" "GET-LOCAL-LINEAR-SIZE"
                                        "GET-GLOBAL-LINEAR-ID" "GET-GLOBAL-LINEAR-SIZE"
                                        "GET-TOTAL-THREADS" "GET-TOTAL-GROUPS"
                                        "SYNC-WORKGROUP" "SYNC-WARP" "MEM-FENCE"
                                        ;; Endeavor 146: PREFETCH-TILE is a pure SCHEDULING
                                        ;; HINT — it warms a cache line and produces no value
                                        ;; whatsoever, so it belongs with the barriers and
                                        ;; fences above rather than being walked.  Walking it
                                        ;; was actively harmful, not merely wasteful: its
                                        ;; coordinate argument is a TUPLE, and
                                        ;; `(prefetch-tile B (prefetch-k (* grid-x 2)) ...)`
                                        ;; reads as a CALL to a function named PREFETCH-K
                                        ;; when PREFETCH-K is really a let-bound row index.
                                        ;; That is what 142/14 reported, and it is a parsing
                                        ;; artefact of descending somewhere there was never
                                        ;; anything to differentiate.
                                        "PREFETCH-TILE"
                                        ;; Endeavor 146: the WARP builtins are thread
                                        ;; coordinates exactly as GET-LOCAL-ID is — structural,
                                        ;; not functions of the kernel's inputs, so their
                                        ;; derivative is EXACTLY zero.  They arrived with the
                                        ;; 111/115 warp work and were simply never added here,
                                        ;; which is the whole reason a warp-specialised kernel
                                        ;; could not even stage its operands under AD
                                        ;; ("Function WARP-LANE is not differentiable").
                                        "WARP-ID" "WARP-LANE" "WARP-COUNT")
               when (prefix-or-mangled-p prefix) return t)))))

;;; Endeavour 175 — the 173 warp builtins join the gradient-inert coordinate queries.
;;; An EXACT-name test ahead of the base, not four more entries in the base's list: the base
;;; matches through PREFIX-OR-MANGLED-P, which did not catch these (BUG 072) even though
;;; WARP-ID / WARP-LANE / WARP-COUNT were already listed there.

(defun %backward-skip-fn-p-145p1 (fn-sym)
  "the 173 warp builtins join the gradient-inert coordinate queries."
  (or (and (symbolp fn-sym)
           (member (symbol-name fn-sym)
                   '("WARP-SIZE" "WARP-ID" "WARP-LANE" "WARP-COUNT")
                   :test #'string=)
           t)
      (%backward-skip-fn-p-145p1-base fn-sym)))

(defun %mma-ad-prelower-mmts (form)
  "Endeavor 145 P8: pre-lower matrix-multiply-tile-stride ahead of the AD pre-pass.
   When FORM is a LET, its bindings supply the register-tile dims map first."
  (if (and (consp form) (symbolp (car form))
           (member (symbol-name (car form)) '("LET" "LET*") :test #'string=)
           (listp (second form)))
      (let ((reg-map (%mmts-register-dims-map (second form))))
        `(,(first form) ,(second form)
          ,@(mapcar (lambda (f) (%mma-ad-expand-mmts-in-form f reg-map)) (cddr form))))
      (%mma-ad-expand-mmts-in-form form nil)))

;;; ===================================================================
;;; Endeavor 145 (MMA autodiff) — P3b: the tile-level backward rule.
;;;
;;; C-tile += A-tile . B-tile   =>   dA = dC . B^T   and   dB = A^T . dC
;;;
;;; Both backward GEMMs need one TRANSPOSED operand and the orientation is forced — the
;;; "transpose the output instead" reformulation fails the shape check on Intel (dA^T =
;;; B.dC^T is (Kt, Mt, Nt) and Mt=8 < N_n=16).  Rather than depend on ColumnMajor
;;; cooperative loads (BUG 035: :col-major is silently ignored on SPV), the transposed
;;; operands are STAGED into SLM explicitly, so every operand read is row-major and the
;;; emission is backend-neutral.
;;;
;;; A subtlety that shapes the whole design: the backward kernel replays the forward's
;;; BINDINGS but not its STATEMENTS, so the staged primal tiles (filled by load-tile-at)
;;; are EMPTY in the backward.  That would be fatal — dA needs B and dB needs A — except
;;; that both GEMMs need only the TRANSPOSES.  So the backward never reconstructs the
;;; primal tiles at all: it stages the transposes straight from the ORIGINAL GLOBAL source,
;;; recovered from the forward's load-tile-at forms.  Its origin expression is replayed
;;; verbatim, so a loop-dependent origin like (* kt 16) still resolves against the
;;; backward's own loop variable.
;;; ===================================================================
(defun %mma-ad-walk-forms (tree fn)
  "Endeavor 145 P3b: apply FN to every cons subform of TREE, outermost first.

   The tile maps below MUST see the whole tree, not just the top level of flat-anf.
   `flatten-anf-body` flattens LET and PROGN but leaves a DOTIMES / IF / WHEN body NESTED —
   so in a K-looped matmul (the realistic shape) the load-tile-at forms live inside the loop
   and a top-level-only scan finds nothing."
  (labels ((walk (x)
             (when (consp x)
               (funcall fn x)
               (dolist (sub x) (walk sub)))))
    (walk tree)))

(defun %mma-ad-tile-source-map (flat-anf)
  "Endeavor 145 P3b: alist TILE-SYM -> (GLOBAL-SRC ORIGIN-FORMS) for every
   `(load-tile-at SRC TILE (ORIGIN...))` anywhere in FLAT-ANF.

   This is what lets the backward stage a TRANSPOSED operand without reconstructing the
   forward's staging: it reads the original global matrix at the same origin.  The origin
   forms are carried through verbatim, so a loop-dependent origin like (* kt 16) still
   resolves against the backward's own loop variable."
  (let ((acc nil))
    (%mma-ad-walk-forms
     flat-anf
     (lambda (form)
       (when (and (>= (length form) 4) (symbolp (first form))
                  (string-equal (symbol-name (first form)) "LOAD-TILE-AT")
                  (symbolp (second form)) (symbolp (third form))
                  (listp (fourth form))
                  (not (assoc (third form) acc)))
         (push (list (third form) (second form) (fourth form)) acc))))
    (nreverse acc)))

(defun %mma-ad-transposed-stage (dst src origin rows cols)
  "Endeavor 145 P3b: a workgroup-collective TRANSPOSING copy of the ROWS x COLS block of SRC
   at ORIGIN into DST (which is COLS x ROWS).

   Plain element moves via workgroup-stride — the same collective the scratch `fill-tile`
   uses — so it costs no MMA and needs no ColumnMajor support.  Emitted as source, so it
   lowers through the ordinary analyzer path on both backends."
  (declare (ignore rows cols))
  (let* ((cl-pkg (find-package :crisp-language))
         (ws  (intern "WORKGROUP-STRIDE" cl-pkg))
         (aref (intern "~" cl-pkg))
         (set! (intern "SET!" cl-pkg))
         (plus (intern "+" cl-pkg))
         (to-int (intern "TO-INT" cl-pkg))
         (i (intern "%MMA_BW_TI" cl-pkg))
         (j (intern "%MMA_BW_TJ" cl-pkg))
         (oy (first origin))
         (ox (second origin)))
    ;; Iterate DST's index space (COLS x ROWS): dst[j][i] = src[oy+i][ox+j].
    ;; Both addends are coerced to INT: the load-tile-at origin may be a ULONG expression
    ;; (extent arithmetic) while the collective's loop variables are INT, and `+` will not
    ;; mix the two.  Tile coordinates are small, so INT is the right common type — it is
    ;; also what the `~` accessor takes.
    (list ws dst (list j i)
          (list set! (list aref dst j i)
                (list aref src
                      (list plus (list to-int oy) (list to-int i))
                      (list plus (list to-int ox) (list to-int j)))))))



(defun %mma-via-tile-backward (form dims-map src-map inputs outputs local-adj-fn kernel-pkg
                               &optional a-src-in aoy-in aox-in b-src-in boy-in box-in)
  "Endeavor 145 P3b: the backward for
   `(mma-accumulate-via-tile (M N K) C-TILE A-TILE B-TILE ...)`.

   Emits ONE nested LET holding the backward's temporaries and the two backward GEMMs:

       dC-slm (Mt x Nt) <- store-tile C-tile_ADJ      ; register accumulator -> SLM
       AT-slm (Kt x Mt) <- transposed stage of A's global source
       BT-slm (Nt x Kt) <- transposed stage of B's global source
         dA-reg (Mt x Kt) : mma-accumulate-via-tile  dA-reg  dC-slm  BT-slm
         dB-reg (Kt x Nt) : mma-accumulate-via-tile  dB-reg  AT-slm  dC-slm
       store-tile dA-reg -> A-tile_ADJ ;  store-tile dB-reg -> B-tile_ADJ

   From there the existing endeavor-111 machinery finishes the job: A-tile_ADJ / B-tile_ADJ
   are already auto-allocated, and %load-tile-at-bwd already scatters them into A_GRAD /
   B_GRAD.  Because the walk runs in reverse, this rule's emission lands BEFORE those
   scatters in the generated backward — which is the order the chain rule needs.

   ERRORS when a shape or a staging source is not compile-time recoverable.  It used to
   return NIL and let the caller fall through — but the walk's fallthrough DROPS the form,
   which hands back a silent ZERO gradient.  That is the same silent-wrong-answer class as
   the K-step bug P3a fixed, and it actually bit: a K-LOOPED matmul emitted a backward with
   no MMA in it at all, because the maps only scanned the top level of flat-anf and the
   loop body is nested.  Better to refuse to compile than to quietly return zeros.

   Endeavour 163 defect C (BUG 054): the three STAGED tiles are MMA OPERANDS, so they take the
   forward operand's ELEMENT TYPE, not a hardcoded FLOAT.  The two register accumulators stay
   FLOAT, which is correct mixed precision -- XMX and the tensor cores take 16-bit operands and
   accumulate in fp32.  When the operand element IS float the emission is byte-for-byte what it
   was, so every tf32 kernel is unaffected."
  (destructuring-bind (shape c-tile a-tile b-tile &rest ignored) (cdr form)
    (declare (ignore ignored))
    (let* ((c-dims (assoc (%ad-tile-base c-tile) dims-map))
           (a-dims (assoc (%ad-tile-base a-tile) dims-map))
           (a-src  (if a-src-in (list a-tile a-src-in (list aoy-in aox-in))
                       (assoc a-tile src-map)))
           (b-src  (if b-src-in (list b-tile b-src-in (list boy-in box-in))
                       (assoc b-tile src-map))))
      (log:debug "145 P3b via-tile bwd: c-tile=~a dims=~a | a-tile=~a dims=~a src=~a | b-tile=~a src=~a"
                 c-tile c-dims a-tile a-dims a-src b-tile b-src)
      (unless (and c-dims a-dims a-src b-src
                   (symbolp (%ad-tile-base c-tile)) (symbolp (%ad-tile-base a-tile))
                   (symbolp (%ad-tile-base b-tile)))
        (error 'crisp-compiler-error
          :message (format nil "mma-accumulate-via-tile: cannot differentiate this tile multiply — ~a.  The backward needs the accumulator tile's (Mt Nt) and the A operand's Kt as COMPILE-TIME shapes, and needs each staged operand's originating global matrix (from its load-tile-at) so it can stage the transpose.  Give the tiles literal make-register-tile / make-scratch-matrix dimensions and stage both operands with load-tile-at."
                           (cond ((not c-dims) (format nil "the accumulator tile ~a has no compile-time (M N)" c-tile))
                                 ((not a-dims) (format nil "the A operand ~a has no compile-time shape" a-tile))
                                 ((not a-src)  (format nil "the A operand ~a was not staged by a load-tile-at" a-tile))
                                 (t            (format nil "the B operand ~a was not staged by a load-tile-at" b-tile))))
          :source-location nil))
      (when (and c-dims a-dims a-src b-src
                 (symbolp (%ad-tile-base c-tile)) (symbolp (%ad-tile-base a-tile))
                   (symbolp (%ad-tile-base b-tile)))
        ;; INTERNAL INVARIANT (not a user-facing contract).  This function emits the MMA
        ;; lowering, which requires both backward accumulators (Mt x Kt and Kt x Nt) to
        ;; decompose into whole hardware fragments.  %vjp-mma-accumulate-via-tile has already
        ;; checked that via %mma-vjp-mma-admissible-p before routing here, so a violation means
        ;; the VJP dispatch is wrong, not the user's kernel.
        ;;
        ;; This USED to be a hard user-facing error called "the K-tile contract" — a claim that
        ;; a kernel with Kt=8 could not be differentiated at all.  That was wrong: dA = dC.B^T
        ;; and dB = A^T.dC hold at every shape, and only this LOWERING needs the dims to divide.
        ;; The condition now selects the scalar lowering instead.  See the retraction section in
        ;; tests/spec/145-mma-autodiff/mma-autodiff.md.
        (multiple-value-bind (sm sn sk) (%spv-mma-shape)
          (declare (ignore sk))
          (let ((mt (second c-dims)) (nt (third c-dims)) (kt (third a-dims)))
            (unless (%mma-vjp-mma-admissible-p mt nt kt)
              (error 'crisp-compiler-error
                :message (format nil "INTERNAL: MMA backward lowering reached with a tile (Mt=~a Nt=~a Kt=~a) that does not decompose on shape (~a ~a) — the VJP should have selected the scalar lowering."
                                 mt nt kt sm sn)
                :source-location nil))))
        (let* ((mt (second c-dims)) (nt (third c-dims)) (kt (third a-dims))
               (pkg (or kernel-pkg (symbol-package c-tile)))
               (cl-pkg (find-package :crisp-language))
               (nm (lambda (fmt sym) (intern (format nil fmt (symbol-name (%ad-tile-base sym))) pkg)))
               (dc-slm (funcall nm "~A_BWDC"  c-tile))
               (at-slm (funcall nm "~A_BWT"   a-tile))
               (bt-slm (funcall nm "~A_BWT"   b-tile))
               (da-reg (funcall nm "~A_BWACC" a-tile))
               (db-reg (funcall nm "~A_BWACC" b-tile))
               (c-adj (%tlc-bwd-adj-name c-tile inputs outputs local-adj-fn kernel-pkg))
               (a-adj (%tlc-bwd-adj-name a-tile inputs outputs local-adj-fn kernel-pkg))
               (b-adj (%tlc-bwd-adj-name b-tile inputs outputs local-adj-fn kernel-pkg))
               (let-sym  (intern "LET" cl-pkg))
               (msm      (intern "MAKE-SCRATCH-MATRIX" cl-pkg))
               (mrt      (intern "MAKE-REGISTER-TILE" cl-pkg))
               (float-s  (intern "FLOAT" cl-pkg))
               (op-elem  (or (fourth (assoc a-tile dims-map))
                             (fourth (assoc b-tile dims-map))
                             float-s))
               ;; Endeavour 165: the dA/dB REGISTER tiles follow the ACCUMULATOR's element type.
               ;; They were minted at FLOAT outright while the SLM operands beside them already
               ;; used op-elem, so an fp64 tile multiply emitted
               ;;   call {double,double} @llvm.nvvm.mma.m8n8k4.row.col.f64(double, double, float, float)
               ;; and llc rejected it: "Intrinsic called with incompatible signature".
               ;;
               ;; WHY THIS WAS NOT CAUGHT BY THE 165 SPECS.  Spec 03 hands GLOBAL MATRICES to
               ;; mma-accumulate-via-tile, so %mma-vjp-mma-admissible-p refuses and the SCALAR
               ;; lowering runs instead -- this function is never reached.  Only a ladder-shaped
               ;; kernel (staged operands, compile-time shapes) takes the MMA path.  An earlier
               ;; attempt at this fix was reverted precisely because it did not change spec 03;
               ;; correct at the time, and the reason was that spec 03 cannot exercise it.
               ;;
               ;; The rule is %ad-adj-elem's: an adjoint is never narrower than the value it
               ;; differentiates.  16-bit still promotes to fp32 (endeavour 163 path (a) depends
               ;; on that), float stays float, double stays double -- so every pre-165 kernel
               ;; emits exactly what it did.
               (adj-elem (%ad-adj-elem (fourth c-dims) cl-pkg))
               (adj-zero (%ad-adj-zero (fourth c-dims) cl-pkg))
               (store-t  (intern "STORE-TILE" cl-pkg))
               (via      (intern "MMA-ACCUMULATE-VIA-TILE" cl-pkg))
               (sync     (intern "SYNC-WORKGROUP" cl-pkg)))
          `(,let-sym ((,dc-slm (,msm ,op-elem (,mt ,nt)))
                      (,at-slm (,msm ,op-elem (,kt ,mt)))
                      (,bt-slm (,msm ,op-elem (,nt ,kt)))
                      (,da-reg (,mrt ,adj-elem (,mt ,kt) ,adj-zero))
                      (,db-reg (,mrt ,adj-elem (,kt ,nt) ,adj-zero)))
             ;; dC: the accumulator's adjoint, register -> SLM (so it can be an MMA operand).
             (,store-t ,c-adj ,dc-slm (0 0))
             ;; The transposed operands, staged from the ORIGINAL global sources.
             ,(%mma-ad-transposed-stage at-slm (second a-src) (third a-src) mt kt)
             ,(%mma-ad-transposed-stage bt-slm (second b-src) (third b-src) kt nt)
             (,sync)
             ;; dA = dC . B^T      (Mt, Kt, Nt)
             (,via ,shape ,da-reg ,dc-slm ,bt-slm)
             ;; dB = A^T . dC      (Kt, Nt, Mt)
             (,via ,shape ,db-reg ,at-slm ,dc-slm)
             (,sync)
             (,store-t ,da-reg ,a-adj (0 0))
             (,store-t ,db-reg ,b-adj (0 0)))))))
  )

(defun %mma-via-tile-backward-logged (form dims-map src-map inputs outputs local-adj-fn kernel-pkg)
  "Endeavor 145 P3b: %mma-via-tile-backward plus a log of the emitted backward AST.
   The tile-level backward is the most intricate emission in the AD engine, and it is
   assembled from source forms that then go through the ordinary analyzer + SROA explosion —
   so seeing the pre-analysis AST is the single most useful debugging artifact when a
   backward fails to compile.  Run the compiler with --log-level=debug to see it."
  (let ((r (%mma-via-tile-backward form dims-map src-map inputs outputs local-adj-fn kernel-pkg)))
    (log:debug "145 P3b emitted backward AST:~%~s" r)
    r))

(defun %mma-ad-register-operand-tile-p (init-form)
  "T when INIT-FORM is a make-register-tile carrying an :operand key — i.e. an MMA
   A/B operand tile (endeavor 142's register-resident load-tile overload) rather than
   an accumulator.

   Scans by symbol-name rather than comparing to a keyword object: the form is read in
   the kernel's package, and this stays correct if :operand ever arrives as a non-keyword
   symbol.  The scan starts past the dims/init positions so a literal init value can
   never be mistaken for the key."
  (and (consp init-form)
       (loop for x in (cdddr init-form)
             thereis (and (symbolp x)
                          (string-equal (symbol-name x) "OPERAND")))))

;;; ===================================================================
;;; Endeavour 165 step 3 (cont) — an ADJOINT is never narrower than what it differentiates.
;;;
;;; %mma-ad-adj-init minted every register-tile adjoint at FLOAT, and said so:
;;;   "Element type is FLOAT in both register cases: fragments are fp32."
;;; That was true of every fragment in the tree when it was written.  fp64 fragments make
;;; it false, and the failure was loud -- an fp64 forward produced
;;;   (C-TILE_ADJ (MAKE-REGISTER-TILE FLOAT (8 8) 0.0))
;;; sitting next to correctly-typed (A_ADJ (AS DOUBLE 0.0)) scalars, and the BUG 058
;;; refusal rejected it because an 8x8 FLOAT tile asks for 16x8 fragments.
;;;
;;; FOUND BY READING THE EMITTED AST, not by reasoning.  An earlier attempt patched
;;; %mma-via-tile-backward on the theory that the VJP minted it; the debug log showed that
;;; function is never even reached for this kernel.  --log-level=debug prints the assembled
;;; backward AST for exactly this purpose.
;;;
;;; THE FIX IS THE INVARIANT, NOT A CASE.  An adjoint is allocated at the WIDER of the
;;; forward element type and FLOAT: 16-bit promotes to float (deliberate -- 163 path (a)
;;; ships 16-bit weights with 32-bit gradients), float stays float, double stays double
;;; because float would silently halve a gradient. Every pre-165 kernel is byte-identical.
;;;
;;; NOTE FOR THE SRC PATCH: %ad-adj-elem and %ad-adj-zero are new (src/autodiff.lisp);
;;; %mma-ad-adj-init REPLACES src/autodiff.lisp:4379.
;;; ===================================================================

;; src/autodiff.lisp
(defun %ad-adj-elem (forward-elem cl-pkg)
  "The element type for an adjoint of a value whose forward element type is FORWARD-ELEM:
   the WIDER of FORWARD-ELEM and FLOAT.

   Endeavour 165.  half / bfloat16 promote to FLOAT -- deliberate, and endeavour 163 path (a)
   depends on it (16-bit weights, 32-bit gradients).  DOUBLE stays DOUBLE, because FLOAT there
   would be a downgrade that silently halves the precision of a gradient.  Anything unrecognised
   keeps FLOAT, the pre-165 answer."
  (if (and forward-elem (symbolp forward-elem)
           (string= (symbol-name forward-elem) "DOUBLE"))
      (intern "DOUBLE" cl-pkg)
      (intern "FLOAT" cl-pkg)))

(defun %ad-adj-zero (forward-elem cl-pkg)
  "The zero literal matching %ad-adj-elem's answer.  A bare 0.0 reads as FLOAT and will not
   match a double fragment field; `d` is Crisp's double literal suffix (docs/ideal_001.md)."
  (if (and forward-elem (symbolp forward-elem)
           (string= (symbol-name forward-elem) "DOUBLE"))
      (intern "0.0D" cl-pkg)
      0.0))

(defun %mma-ad-adj-init (init-form)
  "Endeavor 145 P3b: the adjoint allocator paired with a forward tile binding.

   Scratch tiles keep the existing behaviour (%promote-scratch-init-for-ad, which also
   promotes e.g. ulong -> double).

   Endeavor 146 Gap 4: a register tile's adjoint depends on WHICH ROLE the tile plays.

     ACCUMULATOR  (no :operand)  -> a same-shaped register tile zeroed to 0.0.
        The C adjoint is filled by %load-register-tile-acc from C_GRAD and then staged
        to SLM by the VJP itself, so registers are right for it.

     OPERAND      (:operand :a/:b) -> a same-shaped SCRATCH MATRIX.
        EVERY consumer of an operand adjoint indexes it as memory: the scalar lowering
        writes it with workgroup-stride + ~, the MMA fast path uses it as a store-tile
        DESTINATION, and %load-tile-at-bwd reads it element-wise to scatter into the
        global gradient.  A register tile cannot be written element-wise at all —
        %explode-register-tiles has replaced the whole-tile symbol with per-lane
        fragment vars by then, so `(~ TILE m k)` has no TILE to resolve.  This is not
        an AD-specific fact: the same write fails in a forward-only kernel.

   145 never hit this because its specs staged operands through make-scratch-matrix +
   load-tile-at, so operand adjoints were ALREADY scratch.  142 Phase A introduced
   register-resident operands via the load-tile overload, and this allocator had never
   learned about them.

   NOT a new derivative: dA = dC.B^T and dB = A^T.dC are unchanged and both lowerings
   already computed them correctly.  This decides only WHERE the result is allocated.

   Element type: NEVER NARROWER THAN THE VALUE IT DIFFERENTIATES, and never narrower than
   FLOAT.  Endeavour 165 replaced a hardcoded FLOAT here, whose stated reason -- that fragments
   are fp32 -- stopped being true when fp64 fragments arrived.  The rule is now the wider of the
   forward element type and FLOAT:

     half / bfloat16 -> FLOAT   a PROMOTION, and deliberate: endeavour 163 path (a) ships
                                16-bit weights with 32-bit gradients.  Unchanged.
     float           -> FLOAT   unchanged.
     double          -> DOUBLE  FLOAT would be a DOWNGRADE, silently halving the precision of
                                a gradient in the one endeavour that exists for precision.

   Stated that way it needs no further edit for a future element type, and every pre-165
   kernel emits byte-for-byte what it did."
  (cond
    ((and (consp init-form) (symbolp (car init-form))
          (string-equal (symbol-name (car init-form)) "MAKE-REGISTER-TILE"))
     (let ((cl-pkg (find-package :crisp-language)))
       (if (or (%mma-ad-register-operand-tile-p init-form)
               ;; Endeavour 163: an accumulator whose shape exceeds the per-thread register
               ;; budget gets an SLM adjoint too.  The FORWARD keeps its accumulator in
               ;; registers because that is where the speed is; the backward has no such need --
               ;; the VJP stages dC into SLM immediately either way.  A wgmma accumulator is the
               ;; case that forced this: it is WARPGROUP-wide, so canonicalising it to a
               ;; per-warp sync-MMA register tile at the SAME shape asks for 512 registers.
               (not (%mma-ad-accumulator-fits-registers-p (third init-form))))
           (list (intern "MAKE-SCRATCH-MATRIX" cl-pkg)
                 (%ad-adj-elem (second init-form) cl-pkg)
                 (third init-form))
           (list (intern "MAKE-REGISTER-TILE" cl-pkg)
                 (%ad-adj-elem (second init-form) cl-pkg)
                 (third init-form)
                 (%ad-adj-zero (second init-form) cl-pkg)))))
    ;; Endeavor 146: RING constructors pass through UNCHANGED.
    ;;
    ;; %promote-scratch-init-for-ad opens with %scratch-tensor-canonical-spec, which knows
    ;; only the four scratch TILE forms; handed a ring it yields the stub type `(TENSOR FLOAT)`
    ;; and the caller dies with `Invalid incomplete type specifier`.  A ring adjoint needs no
    ;; promotion in any case: it is a ring of the SAME shape, and these are float already.
    ;;
    ;; This was first patched locally inside %ad-ensure-ring-adj-bindings, which fixed the
    ;; top-level-ring path and left this one — %augment-scratch-adj-bindings reaches the same
    ;; allocator for a ring bound in a NESTED let, which is 142/14's shape.  Fixed at the
    ;; allocator instead, so both paths are covered by one rule.
    ((and (consp init-form) (symbolp (car init-form))
          (member (symbol-name (car init-form))
                  '("MAKE-SCRATCH-VECTOR-RING" "MAKE-SCRATCH-MATRIX-RING"
                    "MAKE-SCRATCH-TENSOR-RING" "MAKE-REGISTER-TILE-RING")
                  :test #'string=))
     init-form)
    (t (%promote-scratch-init-for-ad init-form))))

(defun %mma-ad-register-tile-p (sym flat-anf)
  "Endeavor 145 P3b: T when SYM is bound in FLAT-ANF by a make-register-tile constructor.
   Distinguishes a register accumulator tile from an SLM scratch tile, which the AD walk
   must treat completely differently at a store.

   Endeavour 163 defect A: the scan now descends into nested bodies, so a tile bound inside
   a tile-stride (or any loop / branch) body is found.  See the header above."
  (%mma-ad-register-tile-binding-exists-p sym flat-anf nil))

(defun %mma-ad-register-accumulator-tile-p (sym flat-anf)
  "T when SYM is a register tile in the ACCUMULATOR role — a make-register-tile with no
   :operand key.

   Endeavor 146: the store backward needs this narrower question, not %mma-ad-register-tile-p.
   Gap 4 split the two roles apart at the ADJOINT: an accumulator's adjoint is still a
   register tile (it is seeded from the destination's gradient by %load-register-tile-acc and
   staged to SLM by the VJP), while an OPERAND's adjoint is a scratch matrix, because every
   consumer indexes it as memory and a register tile cannot be written element-wise.

   Asking the broad question after that split emitted %load-register-tile-acc — a REGISTER
   operation — against a scratch-matrix adjoint, which the analyzer then rejected with
   `Unsupported form '%LOAD-REGISTER-TILE-ACC' found in function body`.  Operand tiles now
   fall through to the ordinary store-tile-at backward, which is the memory-shaped edge their
   memory-shaped adjoint wants.

   Endeavour 163 defect A: the scan now descends into nested bodies, so a tile bound inside
   a tile-stride (or any loop / branch) body is found.  See the header above."
  (%mma-ad-register-tile-binding-exists-p
   sym flat-anf
   (lambda (init-form)
     (and (not (%mma-ad-register-operand-tile-p init-form))
          ;; Endeavour 163: an accumulator too large for the per-thread register budget gets a
          ;; SLM adjoint (see %mma-ad-adj-init), and %load-register-tile-acc is a REGISTER
          ;; operation that cannot address one.  Answering NIL here routes the store backward to
          ;; the ordinary memory-shaped %store-tile-at-bwd, which is what an SLM adjoint wants.
          ;; The two decisions MUST agree, so both ask this one predicate.
          (%mma-ad-accumulator-fits-registers-p (third init-form))))))

(defun %mma-ad-unscale-tile-origin (origin)
  "Endeavor 145 P3b: recover the original tile-ID G from the coordinate the `store-tile`
   macro produced, `(* (to-ulong G) (~ (extents~ TILE) i))`.

   A register tile has no extents~, so that scaled coordinate is meaningless for it — but
   the tile-ID inside is exactly what the register store/load path wants.  Anything that
   does not match the shape is returned unchanged, so an already-absolute coordinate still
   works."
  (if (and (consp origin) (= (length origin) 3)
           (symbolp (first origin)) (string-equal (symbol-name (first origin)) "*")
           (consp (second origin)) (symbolp (first (second origin)))
           (string-equal (symbol-name (first (second origin))) "TO-ULONG"))
      (second (second origin))
      origin))

(defun %mma-ad-expand-mmts-in-form (form reg-map)
  "Recursively lower every matrix-multiply-tile-stride in FORM (endeavor 145 P8: the AD path
   must do this before ANF).

   THE THIRD CALLER.  %mmts-lower has three: the scratch analyzer in analysis/control.lisp,
   the register pre-lowering in mma.lisp, and this one.  All three destructure through
   %mmts-parse, so 167's sections reach all three -- but each one independently decides the
   TILE-SPEC, and this one decided it from REG-MAP alone (the enclosing let's register-tile
   bindings).  A C-tile declared in the macro's own :let is not in that map, so the spec fell
   back to the C-tile SYMBOL, which the emitted lowering then binds INSIDE the let that
   tile-stride's spec is read outside of:

     Crisp compilation failed ... Unknown variable C-TILE

   under --differentiate only, while the forward pass compiled clean.  So the :let binding is
   consulted first here, exactly as analyze-matrix-multiply-tile-stride-expression does, and
   REG-MAP remains the fallback for the pre-167 enclosing-let shape."
  (cond
    ((not (consp form)) form)
    ((%mmts-head-p form)
     (multiple-value-bind (c-form c-tile k-form k-step gy gx gk body)
         (%mmts-parse form nil)
       (let* ((entry     (assoc c-tile reg-map))
              (let-entry (%mmts-let-accumulator-entry c-tile body nil))
              (ctor      (and let-entry (second let-entry)))
              (reg-ctor  (and ctor (%register-tile-init-form-p ctor) ctor))
              (tile-spec (cond
                           ;; Declared in :let -- take the dims from the constructor.
                           ((and ctor (consp ctor) (listp (third ctor))
                                 (every #'integerp (third ctor)))
                            (third ctor))
                           ;; Pre-167: a register tile in the enclosing let.
                           (entry (second entry))
                           (t c-tile)))
              (reset-val (cond (reg-ctor (fourth reg-ctor))
                               (entry    (third entry))
                               (t        0.0))))
         (%mmts-lower c-form c-tile tile-spec k-form k-step gy gx gk
                      (mapcar (lambda (f) (%mma-ad-expand-mmts-in-form f reg-map)) body)
                      nil
                      reset-val))))
    (t (mapcar (lambda (f) (%mma-ad-expand-mmts-in-form f reg-map)) form))))

;;; ===================================================================
;;; THE VJP REGISTRY  (endeavor 145, after the P3b post-mortem)
;;;
;;; WHY.  generate-backward-walk's process-form had grown ~12 special-case clauses, and every
;;; endeavor that adds a primitive adds another.  Worse, endeavor 145 derived MMA's backward
;;; THROUGH one chosen lowering (register accumulator tiles decomposed into native fragments)
;;; and then reported that lowering's shape requirements as if they were the hardware's — the
;;; "K-tile contract".  They are not.  dA = dD.B^T and dB = A^T.dD hold at every shape; only the
;;; MMA-instruction REALISATION of them needs the shapes to divide.
;;;
;;; The registry separates those two things, which is the whole point:
;;;   - WHAT the derivative is   -> one entry per primitive, math only.
;;;   - HOW it is computed       -> chosen INSIDE that entry.
;;; A VJP may return a shape-agnostic scalar lowering by default and an MMA lowering when the
;;; shapes admit it.  The walk neither knows nor cares, so the lowering's constraints can never
;;; again leak out as a language-level contract.
;;;
;;; SCOPE: PRIMITIVES, not control flow.  let / dotimes / if / when / progn must be structurally
;;; MIRRORED by the walk and are not lookups.  The registry absorbs the leaf cases only.
;;;
;;; It is deliberately general rather than MMA-private: %backward-skip-fn-p is already a
;;; degenerate registry ("these primitives have a zero VJP"), endeavor 123's FFI user-VJP is the
;;; same concept built bespoke, and the deferred chapter-1..4 AD work (async / ring /
;;; warp-specialisation / wgmma / prefetch) will each need entries.
;;; ===================================================================
(defvar *vjp-registry* (make-hash-table :test 'equal)
  "Primitive NAME (upcased string) -> VJP function of (FORM CTX).

   CTX is a plist: :flat-anf :inputs :outputs :local-adj :kernel-pkg.

   The function returns one of:
     a FORM   -- the backward Crisp source to emit (wrap several in a progn);
     :inert   -- handled, contributes no gradient (emit nothing);
     NIL      -- DECLINE: not applicable to this particular form, so the walk's existing
                 clauses run unchanged.  Declining is what lets a VJP dispatch on a property
                 of its ARGUMENTS (e.g. store-tile on a register tile vs a scratch tile)
                 rather than on the head symbol alone.")

(defun register-vjp (name fn)
  "Register FN as the VJP for primitive NAME (a string, matched case-insensitively)."
  (setf (gethash (string-upcase name) *vjp-registry*) fn))

(defun find-vjp (head)
  "The registered VJP for form-head HEAD, or NIL."
  (and (symbolp head) (gethash (string-upcase (symbol-name head)) *vjp-registry*)))

(defun %try-vjp (form ctx)
  "Dispatch FORM to its registered VJP.  Returns the backward form, :inert, or NIL (decline).
   NIL is also returned when nothing is registered for the head, so the caller can fall
   through to the walk's own clauses."
  (when (and (consp form) (symbolp (car form)))
    (let ((fn (find-vjp (car form))))
      (when fn
        (let ((r (funcall fn form ctx)))
          (log:debug "VJP ~a -> ~a" (car form)
                     (cond ((null r) "DECLINE") ((eq r :inert) ":inert") (t (format nil "~s" r))))
          r)))))

;;; ===================================================================
;;; VJP for mma-accumulate-via-tile — SCALAR by default, MMA as a fast path.
;;;
;;; C-tile += A.B  =>  dA[m,k] += sum_n dC[m,n]*B[k,n],  dB[k,n] += sum_m A[m,k]*dC[m,n].
;;; That is true at EVERY shape.  Only the MMA realisation of it needs the tile dims to divide
;;; into whole hardware fragments, so that condition now selects a LOWERING instead of gating
;;; correctness.
;;;
;;; The scalar lowering is in some ways simpler than the MMA one: it indexes the ORIGINAL GLOBAL
;;; operands directly, so it needs none of the transposed SLM staging the MMA path requires.
;;; (It still reads the global sources rather than the staged primal tiles, because a backward
;;; kernel replays the forward's BINDINGS but not its STATEMENTS — the staged tiles are empty.)
;;; ===================================================================
;;; ======================================================================
;;; BUG 044 — AN ADJOINT MUST BELONG TO THE STAGE, NOT TO THE BUFFER.
;;;
;;; 145/19 reported analytical=84.32 against an expected 1.2.  Decomposed, that is stage 0's
;;; contribution (1.20) plus stage 2's (83.12) — the two stages that SHARE ring slot 0 — while
;;; stage 1 (42.16, the only stage on slot 1) was absent.  Every digit accounted for.
;;;
;;; WHY THE OBVIOUS FIXES DO NOT WORK, both established by measurement rather than argument:
;;;
;;;   * Routing rings to the MMA path (which OVERWRITES the operand adjoint) does not reach this
;;;     kernel.  145/19 is Mt=8 Nt=16 Kt=8, and %mma-vjp-mma-admissible-p needs
;;;     `kt mod lcm(sm sn) = 0` — on BMG that is 8 mod 16.  It takes the scalar lowering for a
;;;     SHAPE reason and would do so with no ring in the kernel at all.
;;;   * A consume-and-reset at the load site cannot work either.  The backward reverses each loop
;;;     BODY but iterates the loop in FORWARD order, and 145/19's refill is LAST in the forward
;;;     body, so the backward's scatter at iteration k would have to emit stage k+2's gradient —
;;;     two stages before it exists.  No placement of a zeroing repairs a pairing off by two.
;;;
;;; THE ACTUAL RULE.  The scalar lowering accumulated `+=` into the OPERAND ADJOINT, which is a
;;; property of the BUFFER.  When the buffer is reused, that is the wrong home for a per-stage
;;; quantity.  For a ring operand the lowering now accumulates the stage's contribution in a
;;; LOCAL and scatters it with atomic-add! straight into the GLOBAL gradient at this stage's
;;; origin — an origin %ad-reconcile-ring-origin already resolves to the CONSUMING loop variable
;;; rather than the prefetching one.  The slot adjoint is then never written, the load-site
;;; scatter contributes zero, and iteration order stops mattering.
;;;
;;; NO REVERSE-RING LOGIC.  Nothing here inverts a ring, mirrors a prologue, or models double
;;; buffering.  The derivative simply stops storing anything in a buffer whose lifetime the
;;; forward chose for reasons of latency.
;;;
;;; STRICTLY OPT-IN: both new arguments default to NIL, and NIL reproduces the previous emission
;;; exactly, so every non-ring use of the scalar lowering is byte-identical.
;;; ======================================================================
;;; ===================================================================
;;; Endeavour 165 — the fp64 MMA BACKWARD, part 2: the SCALAR VJP lowering.
;;;
;;; With the adjoint tile now DOUBLE, the scalar lowering still staged it through
;;; `(make-scratch-matrix FLOAT (mt nt))` and accumulated into a `0.0` float local, so:
;;;   Type mismatch! Expected FLOAT but inferred DOUBLE.
;;; That is BUG 057's family -- an element-type mismatch between a tile and the matrix it stages
;;; through.  There it wrote 4-byte floats into a 2-byte tile; here it would truncate a double
;;; gradient to float, which is exactly the wrong silent behaviour in the one endeavour that
;;; exists FOR precision.
;;;
;;; THIS IS THE PATH THIS KERNEL ACTUALLY TAKES.  %mma-vjp-mma-admissible-p rejects the shape, so
;;; the MMA lowering is not used -- which is why an earlier attempt to patch
;;; %mma-via-tile-backward changed nothing: --log-level=debug showed that function is never
;;; reached here.  Reading the emitted backward AST found in one step what reasoning about the
;;; call graph had got wrong twice.
;;;
;;; ACC-ELEM IS OPTIONAL AND NIL IS THE OLD BEHAVIOUR, so every non-fp64 kernel emits what it did
;;; before.  It is threaded from `(fourth c-dims)` at the call site -- the same dims-map lookup
;;; the MMA lowering already performs -- rather than re-derived.
;;;
;;; NOTE FOR THE SRC PATCH: %mma-vjp-scalar-lowering REPLACES src/autodiff.lisp:4623;
;;; %vjp-mma-accumulate-via-tile REPLACES src/autodiff.lisp:5484.
;;; ===================================================================

;; src/autodiff.lisp
(defun %mma-vjp-scalar-lowering (mt nt kt c-adj a-op b-op a-adj b-adj
                                 a-src aoy aox b-src boy box pkg
                                 &optional a-grad b-grad acc-elem)
  "The shape-agnostic scalar backward for a tile multiply.  Emitted as ordinary Crisp source,
   so it lowers through the normal path on either backend and at ANY tile shape.

   dC is materialised from the register accumulator into SLM once, then two collective loops
   accumulate into the operand adjoints.  Index arithmetic is coerced with to-int because a
   staging origin can be a ULONG extent expression while the collective's loop vars are INT."
  (declare (ignore a-op b-op kt))
  (let* ((cl (find-package :crisp-language))
         (let* (intern "LET" cl))      (msm  (intern "MAKE-SCRATCH-MATRIX" cl))
         ;; Endeavour 165: the dC staging matrix and the loop accumulator follow the
         ;; ACCUMULATOR's element type, not a hardcoded FLOAT.  ACC-ELEM nil reproduces the
         ;; previous emission byte-for-byte, so every pre-165 kernel is unaffected; only a
         ;; DOUBLE accumulator changes anything, and there FLOAT would truncate the gradient.
         (flt  (%ad-adj-elem acc-elem cl))
         (fzero (%ad-adj-zero acc-elem cl))
         (st   (intern "STORE-TILE" cl))
         (sync (intern "SYNC-WORKGROUP" cl))
         (ws   (intern "WORKGROUP-STRIDE" cl))  (dt (intern "DOTIMES" cl))
         (aref (intern "~" cl))        (set! (intern "SET!" cl))
         (plus (intern "+" cl))        (mul  (intern "*" cl))
         (ti   (intern "TO-INT" cl))
         ;; Endeavour 164: dC is staged into SLM here so it can be an MMA operand.  But since
         ;; 163 Phase 12 an accumulator that does NOT fit the register budget already HAS an SLM
         ;; adjoint — so for those, this staging buffer is a byte-for-byte duplicate of c-adj and
         ;; the store below copies SLM to SLM for nothing.  Measured on 154/03: two such copies,
         ;; 65536 B each, 131072 B of the backward's 458752.  Alias instead of copying.
         ;;
         ;; Safe because dc is READ-ONLY in the two loops below (`(~ dc m n)`); nothing writes it,
         ;; so sharing storage with c-adj cannot clobber anything.  And it asks the SAME predicate
         ;; %mma-ad-adj-init used to choose the adjoint's representation, so the two decisions
         ;; cannot drift apart -- the failure mode 146 documented when they did.
         (dc-aliases-c-adj (and (symbolp c-adj)
                                (not (%mma-ad-accumulator-fits-registers-p (list mt nt)))))
         (dc   (if dc-aliases-c-adj
                   c-adj
                   (intern (format nil "~A_VJPDC" (symbol-name c-adj)) pkg)))
         (aadd (intern "ATOMIC-ADD!" cl))  (letf (intern "LET" cl))
         (acc  (intern "%VJP_ACC" cl))
         (m (intern "%VJP_M" cl)) (n (intern "%VJP_N" cl)) (k (intern "%VJP_K" cl)))
    (flet ((ix (base off) (list plus (list ti base) (list ti off))))
      (list let* (if dc-aliases-c-adj nil (list (list dc (list msm flt (list mt nt)))))
            (if dc-aliases-c-adj (list sync) (list st c-adj dc (list 0 0)))
            (list sync)
            ;; dA[m,k] += sum_n dC[m,n] * B[k,n]
            ;; A-GRAD given => the operand is a REUSED buffer (a ring slot).  Accumulate the
            ;; stage's contribution in a LOCAL and scatter it straight into the global gradient
            ;; at this stage's origin, so nothing is ever left in the shared slot to be picked
            ;; up by another stage.  See BUG 044.
            (if a-grad
                (list ws a-adj (list m k)
                      (list letf (list (list acc fzero))
                            (list dt (list n nt)
                                  (list set! acc
                                        (list plus acc
                                              (list mul (list aref dc m n)
                                                    (list aref b-src (ix boy k) (ix box n))))))
                            (list aadd (list aref a-grad (ix aoy m) (ix aox k)) acc)))
                (list ws a-adj (list m k)
                      (list dt (list n nt)
                            (list set! (list aref a-adj m k)
                                  (list plus (list aref a-adj m k)
                                        (list mul (list aref dc m n)
                                              (list aref b-src (ix boy k) (ix box n)))))))) 
            ;; dB[k,n] += sum_m A[m,k] * dC[m,n]   (same reuse rule as dA above)
            (if b-grad
                (list ws b-adj (list k n)
                      (list letf (list (list acc fzero))
                            (list dt (list m mt)
                                  (list set! acc
                                        (list plus acc
                                              (list mul (list aref a-src (ix aoy m) (ix aox k))
                                                    (list aref dc m n)))))
                            (list aadd (list aref b-grad (ix boy k) (ix box n)) acc)))
                (list ws b-adj (list k n)
                      (list dt (list m mt)
                            (list set! (list aref b-adj k n)
                                  (list plus (list aref b-adj k n)
                                        (list mul (list aref a-src (ix aoy m) (ix aox k))
                                              (list aref dc m n)))))))
            (list sync)))))

(defun %mma-vjp-mma-admissible-p (mt nt kt)
  "T when the MMA fast path can realise the backward: both backward accumulators (Mt x Kt and
   Kt x Nt) must decompose into whole hardware accumulator fragments.  This is a PERFORMANCE
   predicate — declining it selects the scalar lowering, never an error.

   Endeavour 199: and both must FIT the per-thread register budget
   (%mma-ad-accumulator-fits-registers-p, the predicate endeavour 163 gave the dC adjoint), because
   %mma-via-tile-backward mints them as register tiles.  A 64x128 wgmma's dB (64 x 128 = 256
   registers) used to reach make-register-tile's fit check and fail the whole backward."
  (multiple-value-bind (sm sn sk) (%spv-mma-shape)
    (declare (ignore sk))
    (let ((decomposes (and (plusp sm) (plusp sn)
                           (zerop (mod kt (lcm sm sn)))
                           (zerop (mod mt sm))
                           (zerop (mod nt sn)))))
      (cl:cond
        ((not decomposes) nil)
        ((and (%mma-ad-accumulator-fits-registers-p (list mt kt))
              (%mma-ad-accumulator-fits-registers-p (list kt nt)))
         t)
        (t
         (log:info "199 MMA backward Mt=~a Nt=~a Kt=~a: dA (~ax~a) or dB (~ax~a) exceeds the register budget -> scalar lowering"
                   mt nt kt mt kt kt nt)
         nil)))))

;;; ===================================================================
;;; VJP for the FRAGMENT-level MMA chain  (133/02, 133/10, 132/02 — "hello mma")
;;;
;;; The earlier claim that no fragment-level backward exists was wrong in the same way the
;;; "K-tile contract" was: it argued from one chosen realisation (keep everything in registers,
;;; where dA's contraction over n spans lanes and needs shuffles) to a statement about the
;;; mathematics.  Route through memory instead — exactly as the tile-level VJP already routes
;;; dC — and the lane problem simply does not arise.
;;;
;;; WHY THIS IS FUSED RATHER THAN COMPOSITIONAL.  Measured from the ANF the walk actually
;;; receives:
;;;     (STORE-FRAGMENT (MMA-ACCUMULATE C-ACC A-FRAG B-FRAG) C (0 0))
;;; store-fragment is opaque to ANF, so its value argument is NOT split into its own binding —
;;; there is no intermediate variable to hang a fragment-valued adjoint on.  The whole chain
;;; arrives as one statement, so one fused VJP is the natural shape here, not a shortcut.
;;;
;;; SCOPE, stated plainly: this covers `store-fragment` applied directly to an
;;; `mma-accumulate` — the canonical hello-mma form.  An `mma-accumulate` whose result is held
;;; in a register across a loop before being stored is NOT covered and still reports its (now
;;; accurate) "no VJP registered" error.  That case wants genuine fragment-valued adjoints.
;;; ===================================================================
(defun %vjp-resolve-anf-value (sym flat-anf)
  "Resolve an ANF temp back to the literal it was bound to.

   Coordinate lists reach the walk as temps — `(%ANF-T-1 (0 0))` — because anf-normalize treats
   a bare list like `(0 0)` as a call and binds it.  (The same pathology turned
   `(GRID-Y GRID-X GRID-K)` into a call in P8.)  Returns SYM unchanged if it is not such a temp."
  (if (symbolp sym)
      (or (loop for f in flat-anf
                  when (and (consp f) (= (length f) 2) (eq (first f) sym))
                return (second f))
          sym)
      sym))

(defun %vjp-fragment-source (frag-sym flat-anf which)
  "For a fragment variable bound by (load-fragment-a/b SRC COORDS), return the list
   (SRC COORD-Y COORD-X), or NIL when FRAG-SYM was not bound that way.
   WHICH is :a or :b and only selects the expected head."
  (let ((head (ecase which (:a "LOAD-FRAGMENT-A") (:b "LOAD-FRAGMENT-B"))))
    (dolist (f flat-anf nil)
      (when (and (consp f) (= (length f) 2) (eq (first f) frag-sym)
                 (consp (second f)) (symbolp (first (second f)))
                 (string-equal (symbol-name (first (second f))) head))
        (let ((coords (%vjp-resolve-anf-value (third (second f)) flat-anf)))
          (cl:return (list (second (second f))
                           (if (consp coords) (first coords) 0)
                           (if (consp coords) (second coords) 0))))))))

(defun %vjp-store-fragment (form ctx)
  "VJP for (store-fragment (mma-accumulate C A-FRAG B-FRAG) DEST (TY TX)).

   D = A.B + C stored to DEST, so with dD read from DEST_GRAD at the store's tile:
       dA[m,k] += sum_n dD[m,n] * B[k,n]
       dB[k,n] += sum_m A[m,k] * dD[m,n]
   over one instruction-shaped block (M_n x N_n accumulator, M_n x K_n A, K_n x N_n B), reading
   the ORIGINAL global operands at their load-fragment origins and scattering with atomic-add!
   — the same collective + atomic discipline %load-tile-at-bwd uses.

   DECLINES unless the stored value is literally an mma-accumulate over two load-fragment
   results; anything else falls through to the walk's existing (accurate) error."
  (destructuring-bind (value dest tile-id &rest ignored) (cdr form)
    (declare (ignore ignored))
    (when (and (consp value) (symbolp (car value))
               (string-equal (symbol-name (car value)) "MMA-ACCUMULATE")
               (= (length value) 4))
      (let* ((flat-anf (getf ctx :flat-anf))
             (inputs (getf ctx :inputs)) (outputs (getf ctx :outputs))
             (local-adj (getf ctx :local-adj)) (kernel-pkg (getf ctx :kernel-pkg))
             (a-frag (third value)) (b-frag (fourth value)))
        (let ((ainfo (%vjp-fragment-source a-frag flat-anf :a))
              (binfo (%vjp-fragment-source b-frag flat-anf :b)))
          (when (and ainfo binfo)
            (destructuring-bind (a-src ay ak) ainfo
              (destructuring-bind (b-src bk bx) binfo
              (multiple-value-bind (sm sn sk) (%spv-mma-shape)
                (let* ((cl (find-package :crisp-language))
                       (ws (intern "WORKGROUP-STRIDE" cl)) (dt (intern "DOTIMES" cl))
                       (aref (intern "~" cl)) (aadd (intern "ATOMIC-ADD!" cl))
                       (plus (intern "+" cl)) (mul (intern "*" cl))
                       (ti (intern "TO-INT" cl)) (prog- (intern "PROGN" cl))
                       (m (intern "%FVJP_M" cl)) (n (intern "%FVJP_N" cl)) (k (intern "%FVJP_K" cl))
                       (d-adj (%tlc-bwd-adj-name dest inputs outputs local-adj kernel-pkg))
                       (a-adj (%tlc-bwd-adj-name a-src inputs outputs local-adj kernel-pkg))
                       (b-adj (%tlc-bwd-adj-name b-src inputs outputs local-adj kernel-pkg))
                       (cy (* (if (consp tile-id) (or (first tile-id) 0) 0) sm))
                       (cx (* (if (consp tile-id) (or (second tile-id) 0) 0) sn)))
                  (flet ((ix (base off) (list plus (list ti base) (list ti off))))
                    (list prog-
                          ;; dA[m,k] += sum_n dD[m,n] * B[k,n]
                          (list ws a-adj (list m k)
                                (list dt (list n sn)
                                      (list aadd (list aref a-adj (ix (* ay sm) m) (ix (* ak sk) k))
                                            (list mul
                                                  (list aref d-adj (ix cy m) (ix cx n))
                                                  (list aref b-src (ix (* bk sk) k) (ix (* bx sn) n))))))
                          ;; dB[k,n] += sum_m A[m,k] * dD[m,n]
                          (list ws b-adj (list k n)
                                (list dt (list m sm)
                                      (list aadd (list aref b-adj (ix (* bk sk) k) (ix (* bx sn) n))
                                            (list mul
                                                  (list aref a-src (ix (* ay sm) m) (ix (* ak sk) k))
                                                  (list aref d-adj (ix cy m) (ix cx n))))))))))))))))))

(register-vjp "STORE-FRAGMENT" #'%vjp-store-fragment)

(register-vjp "MAKE-REGISTER-FRAGMENT" (lambda (form ctx) (declare (ignore form ctx)) :inert))

(defun %vjp-fragment-consumed-by-fused-store-p (frag-sym flat-anf)
  "T when FRAG-SYM is an operand of an `(mma-accumulate ...)` that is stored directly by a
   `store-fragment` — i.e. the chain %vjp-store-fragment already differentiates as a unit.

   Endeavor 146: matches `(cdr v)`, not `(cddr v)` — so the ACCUMULATOR counts too, not just
   the A and B operands.  For `D = C_acc + A.B` the accumulator's partial is the IDENTITY
   (dC_acc = dD), and the fused chain stores D straight back into the same handle C_acc was
   loaded from, so the gradient that flows into that read is already the one sitting in
   C_GRAD.  Contributing it again would double-count — precisely the reason A and B are
   :inert here — so the accumulator belongs in exactly the same bucket.

   SCOPE, and it is the same scope %vjp-store-fragment has: this covers the FUSED form only.
   An mma-accumulate whose result is carried in a register across a loop before being stored
   still declines, because that needs genuine fragment-valued adjoints (store-fragment being
   opaque to ANF is what lets the fused form work without them)."
  (dolist (f flat-anf nil)
    (let ((form (if (and (consp f) (= (length f) 2) (consp (second f))) (second f) f)))
      (when (and (consp form) (symbolp (car form))
                 (string-equal (symbol-name (car form)) "STORE-FRAGMENT")
                 (>= (length form) 2)
                 (let ((v (second form)))
                   (and (consp v) (symbolp (car v))
                        (string-equal (symbol-name (car v)) "MMA-ACCUMULATE")
                        (member frag-sym (cdr v)))))
        (cl:return t)))))

(defun %vjp-load-fragment (form ctx)
  "VJP for load-fragment-a / load-fragment-b.

   Returns :inert when this fragment feeds a fused store-fragment(mma-accumulate ...) chain —
   %vjp-store-fragment has already scattered the gradient into this operand's global gradient,
   so contributing again would double-count.

   DECLINES otherwise, so an un-fused fragment use still raises the (accurate) 'no VJP
   registered' error rather than silently yielding a zero gradient.  Silently dropping a
   gradient is the failure mode this endeavor hit three times; it is not repeated here."
  (declare (ignore form))
  (let ((flat-anf (getf ctx :flat-anf))
        (bound-to (getf ctx :binding-var)))
    (when (and bound-to (%vjp-fragment-consumed-by-fused-store-p bound-to flat-anf))
      :inert)))

(register-vjp "LOAD-FRAGMENT-A" #'%vjp-load-fragment)

(register-vjp "LOAD-FRAGMENT-B" #'%vjp-load-fragment)

;; Endeavor 146: the ACCUMULATOR seed takes the same handler.  Its partial is the identity,
;; and inside a fused store-fragment(mma-accumulate ...) chain that gradient is already in
;; the destination's grad buffer — so :inert, for the same double-count reason as A and B.
;; Outside that chain %vjp-load-fragment declines, which keeps the honest "no VJP registered"
;; error rather than a silent zero.
(register-vjp "LOAD-FRAGMENT-ACC" #'%vjp-load-fragment)

;;; ===================================================================
;;; BUG 037 — the backward must read staged tiles' primals from their GLOBAL SOURCE.
;;;
;;; A backward kernel replays the forward's BINDINGS but not its STATEMENTS.
;;; `make-scratch-matrix` is a binding, so the tiles EXIST in the backward — but
;;; `load-tile-at`, which FILLS them, is a statement and is never replayed.  So a replayed
;;; primal like `(~ A-TILE i k)` read an EMPTY tile, and any gradient needing another operand's
;;; primal value came back SILENTLY ZERO.  Measured on a 4x4 scalar matmul: analytical 0.0
;;; against a correct finite difference of 0.06.
;;;
;;; Only visible when a primal is actually NEEDED: with a constant multiplier none is, which is
;;; why every pre-existing AD-over-tiles spec passed.  Bisected — overwrite, accumulate, and
;;; three-deep loops with ONE tile operand all give exact gradients; only TWO tile operands fail.
;;;
;;; FIX (option b, chosen over replaying the staging statements): rewrite the replayed primal
;;; to read the ORIGINAL GLOBAL matrix at the staging origin —
;;;     (~ A-TILE i k)  ->  (~ A (+ oy i) (+ ox k))
;;; This generalises what endeavor 145's MMA VJP already does (and which is numerically verified
;;; four ways).  It has the same coverage as replaying `load-tile-at` would, but costs no extra
;;; SLM traffic, needs no barriers in the backward, and does not touch the walk's loop structure.
;;;
;;; WHAT IT DOES NOT COVER: a tile filled by COMPUTATION has no global source, so its primal is
;;; still unavailable — e.g. `(set! (~ C i j) (* (~ C i j) (~ A i j)))`, where dA needs C's OLD
;;; value.  That case now ERRORS rather than silently returning zero (see the check below).
;;; Closing it properly means real primal recomputation / checkpointing, which is its own design.
;;; ===================================================================
(defvar *ad-tile-src-map* nil
  "Alist TILE-SYM -> (GLOBAL-SRC ORIGIN-FORMS) for tiles filled by load-tile-at in the kernel
   being differentiated.  Bound by generate-backward-walk.")

(defvar *ad-scratch-syms* nil
  "Hash of scratch-tile symbols in the kernel being differentiated.  Bound by
   generate-backward-walk.")

(defun %ad-tile-read-p (expr)
  "T when EXPR is an indexed tile read `(~ SYM idx ...)`."
  (and (consp expr) (symbolp (car expr))
       (string= (symbol-name (car expr)) "~")
       (symbolp (second expr)) (second expr)
       (cddr expr)))

(defun %ad-rewrite-primal-tile-read (expr)
  "Rewrite a staged-tile read to the equivalent read of its ORIGINAL GLOBAL source, or return
   EXPR unchanged when the tile has no recoverable source.  Indices are coerced with to-int: a
   staging origin can be a ULONG extent expression while the loop variables are INT."
  (if (not (%ad-tile-read-p expr))
      expr
      (let ((entry (assoc (second expr) *ad-tile-src-map*)))
        (if (null entry)
            expr
            (let* ((cl (find-package :crisp-language))
                   (aref (intern "~" cl)) (plus (intern "+" cl)) (ti (intern "TO-INT" cl))
                   (src (second entry)) (origin (third entry))
                   (idxs (cddr expr)))
              (if (/= (length origin) (length idxs))
                  expr
                  (list* aref src
                         (loop for o in origin
                               for i in idxs
                               collect (list plus (list ti o) (list ti i))))))))))

(defun %ad-rewrite-primal-bindings (bindings)
  "Apply %ad-rewrite-primal-tile-read to each primal binding's VALUE."
  (mapcar (lambda (b)
            (if (and (consp b) (= (length b) 2))
                (list (first b) (%ad-rewrite-primal-tile-read (second b)))
                b))
          bindings))


;; src/autodiff.lisp
(defvar *ad-replay-pending* nil
  "Endeavour 149.  Scratch-tile symbols whose PRIMAL value the backward needs but
   could not resolve -- neither from the tile (empty in the backward) nor from a
   load-tile-at source map.  Pushed by %AD-CHECK-UNRESOLVED-PRIMALS as the walk
   discovers them; drained by %AD-REPLAY-FORMS-FOR-SCOPE as enclosing scopes prove
   able to refill them.  Non-empty when the kernel's top-level sequence closes means
   nothing could fill the tile, which is the pre-149 refusal.")

;; src/autodiff.lisp
(defvar *ad-output-syms* nil
  "Endeavour 149.  The &out parameter symbols of the kernel being differentiated.
   These are the only globals the forward may have mutated (inputs are read-only
   under --differentiate), so a replayed statement that READS one of these is
   recomputing from memory whose contents the backward cannot vouch for.")

;; src/autodiff.lisp
(defun %ad-replay-op-name-p (form name)
  "T when FORM is a call to an operator whose symbol-name is NAME.  Compared by name
   because the AD walk sees symbols from :crisp-language while this code is read in
   :crisp.compiler."
  (and (consp form) (symbolp (car form))
       (string= (symbol-name (car form)) name)))

;; src/autodiff.lisp
(defun %ad-replay-barrier-p (form)
  "T when FORM is a synchronisation statement.  Barriers are carried into a replayed
   slice verbatim: staging that needed a barrier in the forward needs the same barrier
   when it is re-run, and replay must never INVENT one (a barrier synthesised inside a
   thread-dependent loop would deadlock)."
  (or (%ad-replay-op-name-p form "SYNC-WORKGROUP")
      (%ad-replay-op-name-p form "SYNC-SUBGROUP")
      (%ad-replay-op-name-p form "BARRIER")))

;; src/autodiff.lisp
(defun %ad-replay-place-sym (place)
  "The symbol a write PLACE targets: SYM for `(~ SYM i ...)`, or NIL when the place is
   not an indexed access on a symbol."
  (when (and (consp place) (symbolp (car place))
             (string= (symbol-name (car place)) "~")
             (symbolp (second place)) (second place))
    (second place)))

;; src/autodiff.lisp
(defun %ad-replay-fill-targets (form)
  "Symbols FORM writes through an INDEXED or whole-tile store, at any depth.

   These are the writes that can FILL a tile, so this drives slice selection; it is
   also what decides observability, since an indexed write to something that is not
   scratch is a write to memory somebody else can see.

   Bare `(set! SYM v)` is deliberately NOT collected here -- an ANF scalar temp is
   assigned constantly and none of it is observable.  Scalar writes are checked
   separately, and only against the &out list.
   Endeavour 234: the workgroup sort (sort-radix / sort-bitonic) is a filler of its vector(s), as
   fft! is (225)."
  (let ((acc nil))
    (labels ((walk (f)
               (when (consp f)
                 (let ((op (and (symbolp (car f)) (symbol-name (car f)))))
                   (cond
                     ((and op (member op '("SET!" "ATOMIC-ADD!" "ATOMIC-SUB!" "ATOMIC-MIN!"
                                           "ATOMIC-MAX!" "ATOMIC-EXCHANGE!" "ATOMIC-CAS!"
                                           "%ATOMIC-CAS-OK!" "ATOMIC-BINOP!" "ATOMIC-OP!"
                                           ;; Endeavour 195
                                           "ATOMIC-STORE!")
                                      :test #'string=))
                      (let ((s (%ad-replay-place-sym (second f))))
                        (when s (pushnew s acc))))
                     ;; (store-tile SRC DST ...) / (store-tile-at SRC DST ...)
                     ((and op (member op '("STORE-TILE" "STORE-TILE-AT") :test #'string=))
                      (let ((dst (third f)))
                        (cond ((symbolp dst) (when dst (pushnew dst acc)))
                              (t (let ((s (%ad-replay-place-sym dst)))
                                   (when s (pushnew s acc)))))))
                     ((and op (string= op "FILL-TILE"))
                      (let ((dst (second f)))
                        (when (symbolp dst) (pushnew dst acc))))
                     ;; Endeavour 225: a transform rewrites its tile(s) in place -- the planar form
                     ;; both of its vectors, fft! / ifft! its one tile.  Without this a replay slice
                     ;; ended at the last set! and replayed UNtransformed values.
                     ((and op (string= op "%225-FFT-PLANAR!"))
                      (dolist (s (list (second f) (third f)))
                        (when (and s (symbolp s)) (pushnew s acc))))
                     ((and op (member op '("FFT!" "IFFT!") :test #'string=))
                      (when (and (second f) (symbolp (second f))) (pushnew (second f) acc)))
                     ;; Endeavour 234: the workgroup sort rewrites its vector in place -- sort-radix
                     ;; KEYS and its TEMP, sort-bitonic KEYS.  Without this the replay ended at the
                     ;; set! that filled the keys and the backward read them UNsorted (234/30).
                     ((and op (string= op "SORT-RADIX"))
                      (dolist (s (list (second f) (third f)))
                        (when (and s (symbolp s)) (pushnew s acc))))
                     ((and op (string= op "SORT-BITONIC"))
                      (when (and (second f) (symbolp (second f))) (pushnew (second f) acc))))
                   ;; Descend into EVERY element, the head included.  Not (cdr f):
                   ;; a LET's binding list is itself a list whose CAR is the first
                   ;; binding, so skipping cars makes single-binding LETs -- which is
                   ;; what ANF produces constantly -- invisible to the walk.
                   (loop for sub = f then (cdr sub)
                         while (consp sub)
                         do (walk (car sub)))))))
      (walk form))
    acc))

;; src/autodiff.lisp
(defun %ad-replay-scalar-write-targets (form)
  "Symbols FORM assigns as a bare `(set! SYM v)`, at any depth.  Used only to catch an
   assignment to an &out parameter; ANF temps land here too and are ignored."
  (let ((acc nil))
    (labels ((walk (f)
               (when (consp f)
                 (when (and (%ad-replay-op-name-p f "SET!") (symbolp (second f)) (second f))
                   (pushnew (second f) acc))
                 ;; every element, head included -- see the note in %ad-replay-fill-targets
                 (loop for sub = f then (cdr sub)
                       while (consp sub)
                       do (walk (car sub))))))
      (walk form))
    acc))

;; src/autodiff.lisp
(defun %ad-replay-read-syms (form)
  "Symbols FORM READS, at any depth: the operand of `(~ SYM ...)` other than in a write
   place, and the SOURCE operand of load-tile / load-tile-at.

   The write place is skipped deliberately -- `(set! (~ D i) v)` reads nothing from D,
   and counting it would make every fill look like a read of its own destination."
  (let ((acc nil))
    (labels ((walk (f)
               (when (consp f)
                 (let ((op (and (symbolp (car f)) (symbol-name (car f)))))
                   (cond
                     ;; a write: skip the place, walk only the value operands
                     ((and op (member op '("SET!" "ATOMIC-ADD!" "ATOMIC-SUB!" "ATOMIC-MIN!"
                                           "ATOMIC-MAX!" "ATOMIC-EXCHANGE!" "ATOMIC-CAS!"
                                           "%ATOMIC-CAS-OK!" "ATOMIC-BINOP!" "ATOMIC-OP!"
                                           ;; Endeavour 195
                                           "ATOMIC-STORE!")
                                      :test #'string=))
                      ;; an index expression inside the place IS read; walk the place's
                      ;; subscripts but not its head symbol.
                      (when (consp (second f))
                        (dolist (idx (cddr (second f))) (walk idx)))
                      (dolist (sub (cddr f)) (walk sub)))
                     ((and op (member op '("LOAD-TILE" "LOAD-TILE-AT") :test #'string=))
                      (when (symbolp (second f)) (pushnew (second f) acc))
                      (dolist (sub (cdr f)) (walk sub)))
                     (t
                      (when (and op (string= op "~") (symbolp (second f)) (second f))
                        (pushnew (second f) acc))
                      ;; every element, head included.  This one is why rung 07 was
                      ;; missed at first: the read that made the slice unreplayable was
                      ;; `(%anf-t-N (~ D i))`, the sole binding of a LET, and a walk that
                      ;; skipped cars never saw it.  The kernel compiled, and the wrong
                      ;; gradient it would have produced was the exact silent failure the
                      ;; check exists to prevent.
                      (loop for sub = f then (cdr sub)
                            while (consp sub)
                            do (walk (car sub)))))))))
      (walk form))
    acc))

;; src/autodiff.lisp

(defun %ad-replay-slice (forms tiles)
  "The statements of FORMS that must be re-run to refill TILES, in forward order, or
   NIL when this sequence does not fill any of them.

   Taken as the SPAN from the first filling statement to the last, keeping the fillers
   and any barriers between them, plus any barriers immediately following the last
   filler.  Two reasons for a span rather than a bare filter: a barrier that sat
   between two fills was there for a reason, and the barrier that follows the staging
   is the one that makes the tile visible to the threads that read it.  Statements
   inside the span that fill nothing are dropped -- they cannot affect the tiles
   (anything that wrote them would be a filler) and dropping them keeps unrelated work
   out of the backward."
  (let ((idxs (loop for f in forms
                    for i from 0
                    when (intersection tiles (%ad-replay-fill-targets f))
                      collect i)))
    (when idxs
      (let* ((first-i (first idxs))
             (last-i (car (last idxs)))
             (span (subseq forms first-i (1+ last-i)))
             (kept (loop for f in span
                         when (or (intersection tiles (%ad-replay-fill-targets f))
                                  (%ad-replay-barrier-p f))
                           collect f))
             (trailing (loop for f in (nthcdr (1+ last-i) forms)
                             while (%ad-replay-barrier-p f)
                             collect f)))
        (append kept trailing)))))

(defun %ad-replay-check-safe (slice tiles)
  "Signals if SLICE cannot be safely re-run in the backward.  TILES is what it fills,
   used only to make the diagnostic name the value the gradient was after.

   Both refusals name the offending symbol, because a diagnostic the user cannot act
   on is barely better than a wrong answer."
  (let* ((all-fills (reduce #'append (mapcar #'%ad-replay-fill-targets slice)))
         (observable-writes
           (remove-if (lambda (s)
                        (and *ad-scratch-syms* (gethash s *ad-scratch-syms*)))
                      all-fills))
         (scalar-out-writes
           (intersection (reduce #'append (mapcar #'%ad-replay-scalar-write-targets slice))
                         *ad-output-syms*))
         (bad-writes (union observable-writes scalar-out-writes))
         (stale-reads
           (intersection (reduce #'append (mapcar #'%ad-replay-read-syms slice))
                         *ad-output-syms*)))
    (when bad-writes
      (log:debug "149: refusing replay of ~a -- observable write(s) to ~a" tiles bad-writes)
      (error 'crisp-compiler-error
             :message
             (format nil "cannot differentiate: the backward needs the PRIMAL value of ~{~a~^, ~}, which means re-running the statements that fill ~:[it~;them~] -- but ~:[that statement~;those statements~] also write~p ~{~a~^, ~}, so replaying would repeat an observable side effect (the forward's write would happen twice for one logical execution).  Move the write out of the staging block so the staging is a pure fill, or mark the kernel forward-only."
                     tiles (cdr tiles) (cdr slice) (length bad-writes) bad-writes)
             :source-location nil))
    (when stale-reads
      (log:debug "149: refusing replay of ~a -- reads &out param(s) ~a" tiles stale-reads)
      (error 'crisp-compiler-error
             :message
             (format nil "cannot differentiate: the backward needs the PRIMAL value of ~{~a~^, ~}, which means re-running the statements that fill ~:[it~;them~] -- but those statements READ ~{~a~^, ~}, ~:[which is an &out parameter~;which are &out parameters~].  The backward is a SEPARATE kernel launch, so an &out buffer no longer holds what the forward staged from, and the replay would rebuild the tile from the wrong values.  Stage from an input parameter instead, or mark the kernel forward-only."
                     tiles (cdr tiles) stale-reads (cdr stale-reads))
             :source-location nil))))

(defun %ad-replay-forms-for-scope (forms &optional inherited)
  "Replay statements this scope can contribute, or NIL.

   FORMS is the scope's FORWARD statement sequence.  Any pending tile this sequence
   fills is refilled here and struck from *AD-REPLAY-PENDING*; the rest stay pending
   for an enclosing scope.  Returns forms to splice at the HEAD of the scope's
   backward body -- ahead of every consumer, because the walk reverses each sequence.

   INHERITED is *AD-REPLAY-PENDING* as it stood when this scope STARTED walking its
   body, and it is what makes the placement correct rather than merely plausible.  A
   request already pending on entry was raised by a consumer OUTSIDE this scope, so
   satisfying it here would put the refill somewhere that does not reach that
   consumer.  The staging statement's own scope is exactly this case: it contains the
   fill, but the consumer that needs it is a sibling further along the sequence, and
   because sequences are emitted in reverse, a refill emitted inside the staging
   statement's backward runs AFTER the consumer that wanted it -- one iteration late
   in a loop, never at all outside one.  So only requests raised DURING this scope's
   own body walk are eligible; everything else travels outward to a scope that
   encloses both the fill and the consumer."
  (let ((eligible (set-difference *ad-replay-pending* inherited)))
    (when eligible
    (let* ((tiles eligible)
           (slice (%ad-replay-slice forms tiles)))
      (when slice
        (let ((filled (intersection tiles
                                    (reduce #'append (mapcar #'%ad-replay-fill-targets slice)))))
          (%ad-replay-check-safe slice filled)
          (setf *ad-replay-pending* (set-difference *ad-replay-pending* filled))
          (log:debug "149: replaying ~a statement(s) to restore primal(s) ~a; ~a still pending"
                     (length slice) filled *ad-replay-pending*)
          slice))))))

(defun %ad-replay-finish (result flat-anf)
  "Closes the kernel's top-level sequence: splices any remaining replay into the head
   of the assembled backward RESULT, and refuses if a primal is still unaccounted for.

   Called from the tail of GENERATE-BACKWARD-WALK, which owns the kernel's top-level
   statement sequence -- the one scope that has no enclosing scope to pass a request
   outward to.  Every inner scope has already had its chance as it closed.

   This is where the pre-149 refusal now lives.  Reaching it means no scope, top-level
   included, contained statements that fill the tile -- a tile built by something the
   backward genuinely cannot reconstruct.  Refusing is still strictly better than the
   alternative it replaced: a backward that reads an empty tile and returns zero."
  (let ((replay (%ad-replay-forms-for-scope flat-anf)))
    (when *ad-replay-pending*
      (error 'crisp-compiler-error
             :message (format nil "cannot differentiate: the backward needs the PRIMAL value of ~a, a scratch tile that is not filled by load-tile-at, so its contents cannot be recovered (a backward kernel replays the forward's bindings but not its statements).  Tiles staged with load-tile-at are read back from their global source automatically, and hand-staged tiles are refilled by replaying the statements that stage them -- but no statement in this kernel fills ~:*~a.  Restructure so the value the gradient needs comes from a staged or global operand, or mark the kernel forward-only.  See plan/bugs.md #037."
                               (first *ad-replay-pending*))
             :source-location nil))
    (cond
      ((null replay) result)
      ((and (consp result) (symbolp (car result))
            (string= (symbol-name (car result)) "LET"))
       (log:debug "149: splicing ~a top-level replay statement(s) into the backward"
                  (length replay))
       (list* (first result) (second result) (append replay (cddr result))))
      (t `(progn ,@replay ,result)))))




(defun %ad-check-unresolved-primals (bindings body)
  "Records a REPLAY REQUEST for each primal bound to an unresolvable scratch-tile read
   that the backward BODY actually uses as a value.

   Endeavour 149 changed this from an immediate ERROR to a request.  The error was
   correct as far as it went -- silence here is what bug 037 was, an unavailable primal
   read as zero -- but this scope cannot know whether an ENCLOSING one is able to refill
   the tile.  So it registers the need and lets the walk answer it; the refusal now
   happens at the top-level sequence, where the answer is finally known.

   A tile whose primal is never consumed (a pure accumulator like C-tile, whose old
   value matters only for its adjoint) is fine and must NOT be requested -- hence the
   usage test rather than a blanket check.

   BUG 213: 'uses' is closed over the later BINDINGS that read the tile-read binding
   (%bug213-used-binding-names): a read consumed only through a later binding of the
   same let is still needed, because the replay re-evaluates that binding."
  (let ((used (%bug213-used-binding-names bindings body)))
    (dolist (b bindings)
      (when (and (consp b) (= (length b) 2)
                 (%ad-tile-read-p (second b))
                 *ad-scratch-syms*
                 (gethash (second (second b)) *ad-scratch-syms*)
                 (null (assoc (second (second b)) *ad-tile-src-map*))
                 (member (first b) used))
        (unless (%vjp-form-mentions-any-p body (list (first b)))
          (log:debug "213: ~a is used only through a later binding; requesting replay of ~a"
                     (first b) (second (second b))))
        (log:debug "149: primal of ~a is unresolved; requesting replay" (second (second b)))
        (pushnew (second (second b)) *ad-replay-pending*)))))

(defvar *ad-inlining-fns* nil
  "Names of sub-functions currently being inlined by the backward walk, innermost last.
   Guards against unbounded expansion on a recursive or mutually-recursive call.")

(defun %ad-inline-sub-fn-backward (fn args emit-fn process-form-fn)
  "BUG 038: emits the backward for a call to differentiable sub-function FN by INLINING its body
   at the call site and walking it with PROCESS-FORM-FN, the caller's ordinary STATEMENT walker.

   Why the statement walker and not %handle-single-value-backward.  The existing inline path,
   hof-inline-backward, walks only two-element value bindings, because a HOF's inlined body is
   consumed for its VALUE.  A staging sub-function has no value worth differentiating — its
   whole gradient content is in its STATEMENTS, `load-tile` above all.  Routing through
   process-form-fn means every construct the walker already knows (load/store-tile-at, set!,
   let, dotimes, if/when, nested calls) applies inside a sub-function body for free, and stays
   applying as the walker grows.

   The body is substituted (formals -> actual call arguments), ANF-transformed and flattened
   exactly as hof-inline-backward does, so the forms handed to the walker are the same shape it
   sees for a kernel body.  Adjoints are NOT renamed: substitution has already rewritten the
   callee's parameter references to the caller's symbols, so `(~ dst i j)` becomes `(~ C i j)`
   and the walker mints C_ADJ in the caller's frame, which is where the gradient must land.

   Statements are walked in reverse, matching the PROGN clause's convention that the CALLER
   reverses.  Returns T when it emitted, NIL when FN cannot be inlined (the caller then falls
   back to the _GRAD companion path)."
  (unless (%ad-sub-fn-inlinable-p fn)
    (return-from %ad-inline-sub-fn-backward nil))
  (let* ((store (gethash fn *differentiable-hof-store*))
         (param-syms (getf store :param-syms))
         (body-forms (getf store :body-forms)))
    (when (/= (length param-syms) (length args))
      ;; Arity disagreement means the substitution would be positionally wrong, which would
      ;; produce a confidently incorrect gradient rather than a missing one.  Decline instead.
      (log:warn "038: not inlining ~a — ~a params but ~a args" fn (length param-syms) (length args))
      (return-from %ad-inline-sub-fn-backward nil))
    (let* ((*ad-inlining-fns* (cons fn *ad-inlining-fns*))
           (subst-alist (loop for p in param-syms for a in args collect (cons p a)))
           (subst-body (mapcar (lambda (f) (%subst-form f subst-alist)) body-forms))
           (anf-body (mapcar #'anf-transform subst-body))
           (flat (flatten-anf-body anf-body)))
      (log:debug "038: inlining ~a for backward — ~a body form(s) -> ~a flat form(s)"
                 fn (length body-forms) (length flat))
      (dolist (f (reverse flat))
        (funcall process-form-fn f emit-fn))
      t)))

(defun %ad-sub-fn-inlinable-p (fn)
  "Returns T if FN's body was retained and can be inlined into a backward walk.

   Keyed on the RETAINED BODY rather than on *differentiable-functions*, deliberately.  When
   %generate-backward-companion-ast-body cannot build a companion it UNREGISTERS the function:

       Cannot differentiate function SCALE_INTO: it mutates parameter DST via cell write.
       This function is not valid in a differentiable kernel.  Unregistering.

   That message overstates its case.  Writing through a tensor parameter is what a staging or
   fill sub-function is FOR, and it is not a problem for the derivative — only for the companion
   lowering, whose chain rule threads gradients through returned values and &out grad-handles
   and so has nowhere to put an in-place write.  Inlining has no such difficulty: after
   substitution the write is `(set! (~ C i j) ...)` on the CALLER's symbol, which is the same
   form %gfw-process-set! already differentiates inside a kernel.  So a failed companion must
   not veto the inline path — otherwise the more expressive lowering is disabled by the less
   expressive one's limits.

   Excluded: foreign functions (no body exists), HOFs (their own inline path is keyed on the
   function-valued parameter), functions deliberately marked gradient-inert, and anything
   already on the inline stack."
  (let ((info (gethash fn *differentiable-functions*))
        (store (gethash fn *differentiable-hof-store*)))
    (and store
         (getf store :inlinable)
         (getf store :body-forms)
         (not (getf info :foreign))
         (not (getf info :hof))
         (not (gethash fn *inert-functions*))
         (not (member fn *ad-inlining-fns* :test #'eq)))))

;;; ======================================================================
;;; Ring PIPELINING under --differentiate (138/04, 138/05).
;;;
;;; The kernel computes C = A.B.  The ring, the prologue, the two-deep prefetch and the barrier
;;; phases are SCHEDULE, not semantics.  Reverse-mode AD is determined by the function, not by
;;; how the operands were staged, so any correct matmul backward pairs with this forward.
;;;
;;; The previous refusal ("the ring is loaded from TWO sites with DIFFERENT origins, so the
;;; primal origin is ambiguous — decline") asked the wrong question.  "Which load site filled
;;; this slot?" is a question about the SCHEDULE and genuinely has two answers.  The derivative
;;; needs a different one:
;;;
;;;     what global matrix does this operand DENOTE, and at what tile coordinate is it CONSUMED?
;;;
;;; Both have exactly one answer.  A-ring is only ever loaded from A; B-ring only ever from B.
;;; And the consumption coordinate is (grid-y grid-k) — the enclosing loops the backward already
;;; mirrors.  The prefetch origin (grid-y next-k), which the whole objection was built on, belongs
;;; to a DIFFERENT PIPELINE STAGE than the one being consumed; reading it was reading the
;;; producer's bookkeeping instead of the consumer's meaning.
;;;
;;; WHAT ACTUALLY NEEDED FIXING — only the PRIMAL.  The adjoint flow was already right: a
;;; faithful reverse of the pipeline scatters slot-adjoint to A at the prefetch's origin
;;; next-k, and the slot consumed at iteration grid-k is precisely the one the prefetch of
;;; iteration grid-k-2 wrote with next-k = grid-k.  The mirror lands on the correct stage by
;;; construction.  It is the operand PRIMAL — `(~ a-src (+ aoy m) (+ aox k))` in the scalar
;;; lowering — that needs the consuming coordinate, and that is what was wrong.
;;;
;;; HOW THE CONSUMING COORDINATE IS RECOVERED, without new bookkeeping: across a ring's load
;;; sites the origin components AGREE except in the K position — A is staged at
;;; (grid-y <k>) from both sites, B at (<k> grid-x).  So the differing component IS the K index,
;;; and it is replaced by the innermost enclosing loop variable at the consuming site.  Exactly
;;; one component may differ; more than one is a genuine ambiguity and still declines.
;;; ======================================================================
(defvar *ad-loop-vars* nil
  "Loop variables enclosing the form currently being walked backward, INNERMOST FIRST.
   Bound by %gfw-process-dotimes.  Used to recover the coordinate at which a ring-staged
   operand is CONSUMED, which is not recoverable from the forward's load sites (a pipelined
   ring is filled by a prologue and a prefetch, both for other stages).")

;;; ======================================================================
;;; Endeavour 163 defect B, part 1 (B2) — %ad-tile-base did not see through an ANF TEMP.
;;;
;;; SYMPTOM.  154/03 refused with
;;;     cannot differentiate this tile multiply — the A operand %ANF-T-42 has no compile-time shape
;;; even though the operand's shape is right there in the binding:
;;;     (A1-ring (make-scratch-matrix-ring float (64 32) :ring-count 2))
;;;
;;; MEASURED CAUSE.  ANF hoists the view out of the wgmma call, so the operand reaching the VJP
;;; is not `(ring-get A1-RING SLOT)` but a temp bound to it:
;;;     (%ANF-T-42 (RING-GET A1-RING SLOT))            <- read out of the debug ANF
;;; %ad-tile-base resolves a RING-GET FORM to its ring, and returns a SYMBOL unchanged — so the
;;; temp resolved to itself, missed the dims map, and the VJP concluded "no compile-time shape".
;;;
;;; THE FIX IS ALREADY IN THE FILE, WHICH IS THE SECOND TIME THIS ENDEAVOUR.  *ad-view-alias-map*
;;; exists for exactly this hoist and documents it in its own docstring; %ad-resolve-view-alias
;;; reads it; %tlc-bwd-adj-name already consults it for ADJOINT naming.  Only the SHAPE/staging
;;; resolver did not.  Same shape as defect A: the helper existed and one consumer never called
;;; it.
;;;
;;; NOT a new derivative and not a ring rule — the ring's own dims were always recorded
;;; (%mma-ad-tile-dims-map has known MAKE-SCRATCH-MATRIX-RING since 138).  This is a lookup that
;;; failed to follow one alias.
;;;
;;; DOES NOT ADDRESS B1 (140/01, 140/02), which is a different cause in the same defect: there
;;; the operand is a flat `(make-scratch-vector float 512)` and NO 2-D shape is recorded
;;; anywhere, so there is nothing for an alias to resolve to.  That one needs the shape taken
;;; from the tile-multiply's own (M N K) instead, and is handled separately.
;;; ======================================================================
(defun %ad-tile-base (op)
  "The underlying tile SYMBOL of a tile operand: itself if a symbol, the ring if a
   `(ring-get RING i)` view.  Shape and staging questions are asked of the base — every slot of
   a ring has the ring's element shape — while ADJOINT questions keep the view (see
   %tlc-bwd-adj-name), because slot i's adjoint is slot i of the adjoint ring, not the whole
   ring.

   Endeavour 163 defect B2: a SYMBOL is first resolved through *ad-view-alias-map*, because ANF
   hoists a view into a temp — `(%ANF-T-42 (RING-GET A1-RING SLOT))` — and the operand reaching
   the VJP is then that temp.  A symbol with no alias still answers itself, so an ordinary tile
   is unaffected."
  (cond
    ((and (symbolp op) (%ad-resolve-view-alias op))
      (%ad-tile-base (%ad-resolve-view-alias op)))
    ((symbolp op) op)
    ((and (consp op) (symbolp (car op))
          (string-equal (symbol-name (car op)) "RING-GET"))
      (%ad-tile-base (second op)))
    (t nil)))

(defun %ad-ring-load-sites (flat-anf)
  "Alist RING-SYM -> list of (GLOBAL-SRC ORIGIN-FORMS), one entry per `load-tile-at` whose TILE
   argument is a `(ring-get RING i)` view.  ALL sites are kept, unlike %mma-ad-tile-source-map
   which keeps the first per tile: a pipelined ring has several, and it is their AGREEMENT that
   carries the information (see %ad-reconcile-ring-origin)."
  (let ((acc nil))
    (%mma-ad-walk-forms
     flat-anf
     (lambda (form)
       (when (and (>= (length form) 4) (symbolp (first form))
                  (string-equal (symbol-name (first form)) "LOAD-TILE-AT")
                  (symbolp (second form))
                  (listp (fourth form)))
         (let ((base (and (consp (third form)) (%ad-tile-base (third form)))))
           (when base
             (let ((entry (assoc base acc)))
               (if entry
                   (setf (cdr entry) (append (cdr entry) (list (list (second form) (fourth form)))))
                   (push (list base (list (second form) (fourth form))) acc))))))))
    (nreverse acc)))

;;; ======================================================================
;;; Endeavour 163 defect C = BUG 054 — AD MINTED TF32 TILES FOR 16-BIT OPERANDS.
;;;
;;; The tile-multiply VJP built every backward temporary with a hardcoded FLOAT:
;;;
;;;     (float-s (intern "FLOAT" cl-pkg))
;;;     ((dc-slm (make-scratch-matrix FLOAT (mt nt)))    ; an MMA OPERAND
;;;      (at-slm (make-scratch-matrix FLOAT (kt mt)))    ; an MMA OPERAND
;;;      (bt-slm (make-scratch-matrix FLOAT (nt kt)))    ; an MMA OPERAND
;;;      (da-reg (make-register-tile  FLOAT (mt kt) 0.0)) ; accumulator — correct
;;;      (db-reg (make-register-tile  FLOAT (kt nt) 0.0)))
;;;
;;; For an fp16/bf16 kernel the first three are wrong: they are the OPERANDS of the two
;;; backward GEMMs and must carry the forward's element type.  The accumulators are right as
;;; they stand — XMX and the tensor cores take 16-bit operands and accumulate in fp32.
;;;
;;; HOW IT SURFACED, and why it was reported as two different bugs.  The symptom is
;;; backend-dependent because the SPIR-V builtin is NOT type-mangled and %coop-call caches the
;;; declaration by NAME alone (src/codegen.lisp): the first emission wins the signature and
;;; every later caller reuses that function with its OWN type.  So a module holding a half
;;; FORWARD and a float BACKWARD ends up calling one symbol at two signatures:
;;;
;;;     declare ... @__spirv_CooperativeMatrixMulAddKHR(half 8x16, half 16x16, float 8x16)
;;;       forward call  -> half  8x16   (matches)
;;;       3 backward calls -> float 8x8 (TF32 native fragment — does NOT match)
;;;
;;; LLVM bitcasts the callee and llvm-spirv refuses with "FunctionPointers: Can't translate
;;; function pointer".  On PTX there is no such check, so the same defect reads the wrong bytes
;;; and returns a SILENT WRONG GRADIENT — which is how 159 filed it.  One cause, two faces.
;;;
;;; SAFETY PROPERTY.  When the operand element IS float, op-elem resolves to FLOAT and the
;;; emission is byte-for-byte identical to before.  Every tf32 kernel is therefore untouched,
;;; which is what makes this safe to land against a green 1060-spec suite.
;;;
;;; STILL OPEN, and deliberately not fixed here: %coop-call's name-only declaration cache is a
;;; latent hazard for ANY module that legitimately mixes coop-matrix element types.  Making the
;;; operands homogeneous removes today's collision but not the trap.  Noted in the endeavour doc.
;;; ======================================================================
(defun %mma-ad-tile-dims-map (flat-anf)
  "Alist SYM -> (ROWS COLS) for every compile-time-shaped tile bound anywhere in FLAT-ANF:
   `(V (make-register-tile T (M N) INIT))`, `(V (make-scratch-matrix T (R C)))`, and — endeavor
   138 — the RING constructors, whose per-slot dimensions sit in the same position.  A ring is
   keyed by its own symbol; every slot has the ring's element shape, so a `(ring-get R i)`
   operand resolves through %ad-tile-base.

   Endeavour 163 defect C: each entry now carries the tile's ELEMENT TYPE as a fourth
   element, (SYM ROWS COLS ELEM).  Every existing consumer reads only SECOND and THIRD, so
   the extension is backward compatible; the tile-multiply VJP needs it to stage its backward
   operands in the forward's element type instead of a hardcoded FLOAT."
  (let ((acc nil))
    (%mma-ad-walk-forms
     flat-anf
     (lambda (form)
       (when (and (= (length form) 2) (symbolp (first form))
                  (consp (second form)) (symbolp (first (second form)))
                  (member (symbol-name (first (second form)))
                          '("MAKE-REGISTER-TILE" "MAKE-SCRATCH-MATRIX"
                            "MAKE-SCRATCH-MATRIX-RING")
                          :test #'string=)
                  (let ((d (third (second form))))
                    (and (listp d) (= (length d) 2) (every #'integerp d)))
                  (not (assoc (first form) acc)))
         (push (list (first form)
                     (first (third (second form)))
                     (second (third (second form)))
                     (second (second form)))
               acc))))
    (nreverse acc)))

(defun %vjp-mma-accumulate-via-tile (form ctx)
  "VJP for (mma-accumulate-via-tile (M N K) C-TILE A B [(acc) BODY...]).

   Picks the LOWERING here, inside the VJP, which is the whole point of the registry: the walk
   never learns the MMA path shape requirements, so they cannot leak back out as a
   language-level contract.

   Endeavor 150: if BODY fuses an activation onto the accum binding with map-elements!, the
   chain rule needs dP = dC * f'(P).  A prefix re-stages the operands from their GLOBAL sources,
   recomputes P into a fresh register tile, and scales the C adjoint through the function's
   _GRAD twin before the existing backward runs.  The forward kernel is untouched."
  (destructuring-bind (shape c-tile a-op b-op &rest ignored) (cdr form)
    (declare (ignore ignored))
    (let* ((flat-anf  (getf ctx :flat-anf))
           (inputs    (getf ctx :inputs))
           (outputs   (getf ctx :outputs))
           (local-adj (getf ctx :local-adj))
           (kernel-pkg (getf ctx :kernel-pkg))
           (dims-map (%mma-ad-tile-dims-map flat-anf))
           (src-map  (%mma-ad-tile-source-map flat-anf))
           (ring-sites (%ad-ring-load-sites flat-anf))
           (c-dims   (assoc (%ad-tile-base c-tile) dims-map))
           (a-dims   (assoc (%ad-tile-base a-op) dims-map)))
      (when c-dims
        (multiple-value-bind (a-src aoy aox a-kind)
            (%mma-vjp-operand-ref a-op src-map dims-map inputs ring-sites)
          (multiple-value-bind (b-src boy box b-kind)
              (%mma-vjp-operand-ref b-op src-map dims-map inputs ring-sites)
            (when (and a-src b-src)
              (let* ((mt (second c-dims))
                     (nt (third c-dims))
                     (kt (if a-dims
                             (third a-dims)
                             (nth-value 2 (%spv-mma-shape))))
                     (pkg (or kernel-pkg (symbol-package (or (%ad-tile-base c-tile) c-tile))))
                     (ringp (or (eq a-kind :ring) (eq b-kind :ring)))
                     (c-adj (%tlc-bwd-adj-name c-tile inputs outputs local-adj kernel-pkg))
                     (a-adj (%tlc-bwd-adj-name a-op  inputs outputs local-adj kernel-pkg))
                     (b-adj (%tlc-bwd-adj-name b-op  inputs outputs local-adj kernel-pkg))
                     (core (if (and (not ringp) (%mma-vjp-mma-admissible-p mt nt kt))
                               (%mma-via-tile-backward form dims-map src-map inputs outputs
                                                       local-adj kernel-pkg)
                               (%mma-vjp-scalar-lowering mt nt kt c-adj a-op b-op a-adj b-adj
                                                         a-src aoy aox b-src boy box pkg
                                                         ;; BUG 044: a RING slot is reused across
                                                         ;; stages, so its adjoint cannot hold a
                                                         ;; per-stage value.  Hand the lowering
                                                         ;; the GLOBAL gradient and let it scatter
                                                         ;; each stage straight there.
                                                         (when (eq a-kind :ring)
                                                           (%tlc-bwd-adj-name a-src inputs outputs
                                                                              local-adj kernel-pkg))
                                                         (when (eq b-kind :ring)
                                                           (%tlc-bwd-adj-name b-src inputs outputs
                                                                              local-adj kernel-pkg))
                                                         ;; Endeavour 165: the accumulator's
                                                         ;; element type, so the lowering can
                                                         ;; stage a double adjoint without
                                                         ;; truncating it to float.  Same
                                                         ;; lookup the MMA lowering uses.
                                                         (fourth c-dims)))))
                (log:debug "VJP via-tile: Mt=~a Nt=~a Kt=~a a=~a(~a) b=~a(~a) ring=~a mma-path=~a"
                           mt nt kt a-op a-kind b-op b-kind ringp
                           (%mma-vjp-mma-admissible-p mt nt kt))
                (log:debug "165 acc-elem probe: c-tile=~a base=~a c-dims=~a fourth=~a"
                           c-tile (%ad-tile-base c-tile) c-dims (fourth c-dims))
                (multiple-value-bind (acc-sym fn-form) (%vjp-via-tile-body-map form)
                  (if (not acc-sym)
                      core
                      (let* ((cl    (find-package :crisp-language))
                             (grad  (%map-elements-grad-name fn-form pkg))
                             (base  (symbol-name (or (%ad-tile-base c-tile) c-tile)))
                             (p-sym  (intern (format nil "~a_PRIMAL" base) pkg))
                             (ap-sym (intern (format nil "~a_PRIMAL_A" base) pkg))
                             (bp-sym (intern (format nil "~a_PRIMAL_B" base) pkg))
                             (progn-s (intern "PROGN" cl))
                             (let-s   (intern "LET" cl))
                             (mrt-s   (intern "MAKE-REGISTER-TILE" cl))
                             (msm-s   (intern "MAKE-SCRATCH-MATRIX" cl))
                             (lta-s   (intern "LOAD-TILE-AT" cl))
                             (sync-s  (intern "SYNC-WORKGROUP" cl))
                             (flt-s   (intern "FLOAT" cl))
                             (via-s   (intern "MMA-ACCUMULATE-VIA-TILE" cl))
                             (vjp-s   (intern "%MAP-ELEMENTS-VJP!" cl))
                             (fn-s    (intern "FUNCTION" cl)))
                        (unless grad
                          (error 'crisp-compiler-error
                                 :message "map-elements! in a via-tile body: the fused function must be a #'NAME form for its gradient twin to be nameable."
                                 :source-location nil))
                        (log:debug "VJP via-tile: fused activation ~a -> dP = dC * ~a(P, dC); re-staging P from ~a / ~a"
                                   fn-form grad a-src b-src)
                        `(,progn-s
                          (,let-s ((,ap-sym (,msm-s ,flt-s (,mt ,kt)))
                                   (,bp-sym (,msm-s ,flt-s (,kt ,nt)))
                                   (,p-sym  (,mrt-s ,flt-s (,mt ,nt) 0.0)))
                                  (,lta-s ,a-src ,ap-sym (,aoy ,aox))
                                  (,lta-s ,b-src ,bp-sym (,boy ,box))
                                  (,sync-s)
                                  (,via-s ,shape ,p-sym ,ap-sym ,bp-sym)
                                  (,vjp-s ,c-adj ,p-sym (,fn-s ,grad)))
                          ,core))))))))))))

(register-vjp "MMA-ACCUMULATE-VIA-TILE" #'%vjp-mma-accumulate-via-tile)

;;; Ring pipelining, part 2 — comparing load-site origins MODULO the slot index.
;;;
;;; The first cut compared origins componentwise and found TWO differing components where there
;;; should be one.  The reason is that `load-tile` is rewritten to `load-tile-at` with PIXEL
;;; coordinates, and that rewrite embeds the tile expression itself:
;;;
;;;     (* (to-ulong grid-y) (~ (extents~ (ring-get A-ring (to-ulong i))) 0))   ; prologue
;;;     (* (to-ulong grid-y) (~ (extents~ (ring-get A-ring slot))        0))   ; steady state
;;;
;;; so the SLOT INDEX makes every component differ, including the ones that agree
;;; mathematically.  The slot is scheduling, exactly like the stage origin, so it is normalised
;;; away before comparing and substituted back afterwards from the CONSUMING operand's own
;;; index.  What remains differing is then the genuine stage coordinate, and there is one.
(defvar *ad-ring-slot-marker* '%ad-ring-slot
  "Placeholder standing in for a ring-get index while load-site origins are compared.")

(defun %ad-canon-ring-slots (form marker)
  "Rewrite every `(ring-get R <idx>)` in FORM to `(ring-get R MARKER)`.
   Two load sites of the same ring differ in their slot index by construction — that is what a
   ring IS — so the index must be normalised away before their origins can be compared."
  (cond
    ((and (consp form) (symbolp (car form))
          (string-equal (symbol-name (car form)) "RING-GET"))
      (list (car form) (%ad-canon-ring-slots (second form) marker) marker))
    ((consp form) (mapcar (lambda (f) (%ad-canon-ring-slots f marker)) form))
    (t form)))

(defun %ad-subst-ring-slot (form marker idx)
  "Inverse of %ad-canon-ring-slots: put the consuming operand's own slot index back."
  (cond
    ((and (symbolp form) (eq form marker)) idx)
    ((consp form) (mapcar (lambda (f) (%ad-subst-ring-slot f marker idx)) form))
    (t form)))

(defun %ad-form-merge (a b repl)
  "A copy of A with the ONE subtree where A and B differ replaced by REPL, or :AMBIGUOUS when
   they differ in more than one place.

   Used to turn two load sites' stage coordinates into the CONSUMING one: the sites are
   identical apart from the stage expression, so replacing exactly that with the enclosing loop
   variable yields the coordinate at which the slot is actually read."
  (cond
    ((equal a b) a)
    ((and (consp a) (consp b) (= (length a) (length b)))
      (let ((diffs (loop for x in a for y in b count (not (equal x y)))))
        (if (> diffs 1)
            :ambiguous
            (let ((merged (loop for x in a for y in b
                                collect (if (equal x y) x (%ad-form-merge x y repl)))))
              (if (find :ambiguous merged) :ambiguous merged)))))
    (t repl)))

(defun %ad-reconcile-ring-origin (sites k-var &optional slot-idx)
  "Given a ring's load SITES (each (SRC ORIGIN-FORMS)), the innermost enclosing loop variable
   K-VAR at the consuming site, and the consuming operand's own SLOT-IDX, return
   (values SRC ORIGIN) or (values NIL NIL) to decline.

   All sites must name the same GLOBAL SOURCE — that is the operand's identity, and a ring fed
   from two different matrices is genuinely ambiguous.  Origins are compared MODULO the ring
   slot index (see %ad-canon-ring-slots); components that then agree are kept verbatim, and the
   single component that still differs is the pipeline stage, replaced by K-VAR.  Zero differing
   components means an unpipelined ring whose common origin is already right."
  (let* ((marker *ad-ring-slot-marker*)
         (srcs (remove-duplicates (mapcar #'first sites)))
         (origins (mapcar (lambda (s) (%ad-canon-ring-slots (second s) marker)) sites)))
    (cond
      ((/= (length srcs) 1)
        (log:debug "ring origin: declining — ~a distinct sources ~a" (length srcs) srcs)
        (values nil nil))
      ((null origins) (values nil nil))
      ((not (apply #'= (mapcar #'length origins)))
        (log:debug "ring origin: declining — load sites disagree on rank")
        (values nil nil))
      (t
        (let* ((n (length (first origins)))
               (base (first origins))
               (diff (loop for i from 0 below n
                             unless (let ((c (mapcar (lambda (o) (nth i o)) origins)))
                                      (every (lambda (x) (equal x (first c))) c))
                           collect i)))
          (cond
            ((null diff)
              (values (first srcs) (%ad-subst-ring-slot base marker slot-idx)))
            ((> (length diff) 1)
              (log:debug "ring origin: declining — ~a components differ across sites (~a)"
                         (length diff) diff)
              (values nil nil))
            ((null k-var)
              (log:debug "ring origin: declining — no enclosing loop var for the stage component")
              (values nil nil))
            (t
              ;; Merge the differing component across every pair of sites, replacing the stage
              ;; expression with the consuming loop variable.
              (let* ((idx (first diff))
                     (variants (remove-duplicates (mapcar (lambda (o) (nth idx o)) origins)
                                                  :test #'equal))
                     (merged (reduce (lambda (acc v) (if (eq acc :ambiguous)
                                                         :ambiguous
                                                         (%ad-form-merge acc v k-var)))
                                     (rest variants) :initial-value (first variants))))
                (if (eq merged :ambiguous)
                    (progn
                      (log:debug "ring origin: declining — stage component differs in >1 place")
                      (values nil nil))
                    (values (first srcs)
                            (%ad-subst-ring-slot
                             (loop for i from 0 below n
                                   collect (if (= i idx) merged (nth i base)))
                             marker slot-idx)))))))))))

;;; ======================================================================
;;; Endeavour 163 defect B, part 2 — the operand RESOLVER did not see through an ANF alias.
;;;
;;; %mma-vjp-operand-ref already knows how to resolve a RING operand: it looks the ring up in
;;; %ad-ring-load-sites and reconciles the stage origin.  Its ring branch is gated on
;;; `(consp op)` — an actual `(ring-get R i)` FORM.  But ANF hoists the view, so in a realistic
;;; pipelined kernel the operand arriving here is a TEMP:
;;;
;;;     (%ANF-T-42 (RING-GET A1-RING SLOT))
;;;
;;; A symbol takes the non-ring branch, finds nothing, and declines — which is what made 154/03
;;; report "no compile-time shape" even though the ring's dims and every load site were recorded.
;;;
;;; THE FIX IS ONE LINE OF RESOLUTION, NOT A NEW RULE.  Canonicalise the operand through
;;; *ad-view-alias-map* on entry, so a temp bound to a view becomes that view and the EXISTING
;;; ring branch — including `(third op)` for the slot index — applies unchanged.
;;;
;;; This is the "strip the ring context" guardrail, not reverse-ring logic: nothing here teaches
;;; AD to invert a ring.  It teaches the resolver to answer the two questions it was always
;;; asking — WHAT SHAPE and FROM WHERE — for an operand whose spelling ANF happened to change.
;;; ======================================================================
(defun %mma-vjp-operand-ref (op src-map dims-map inputs &optional ring-sites)
  "Resolve an mma-accumulate-via-tile operand to (values SRC OY OX KIND).

     - STAGED  : a scratch tile filled by load-tile-at.  SRC is the ORIGINAL global matrix and
                 (OY OX) the staging origin.
     - DIRECT  : the operand IS a global matrix (a kernel parameter read straight by the
                 fragment loads, as in 132/04-mma-via-tile).  Origin (0 0).
     - :RING   : a `(ring-get R i)` view.  SRC is the single global matrix every load site names;
                 the origin is those sites' agreed components with the stage component replaced
                 by the CONSUMING loop variable (see %ad-reconcile-ring-origin).  A pipelined
                 ring's own load sites record OTHER stages' origins, which is exactly what made
                 this look undifferentiable.

   RING-SITES is the %ad-ring-load-sites alist, threaded from the caller because it needs
   flat-anf.  Absent, ring operands decline, which is the previous behaviour.

   Endeavour 163 defect B: OP is first canonicalised through *ad-view-alias-map*, because ANF
   hoists a view into a temp and the operand reaching a realistic pipelined kernel's VJP is that
   temp rather than the view.  A symbol with no alias is unchanged, so every non-ring operand
   resolves exactly as before."
  (let* ((op   (or (%ad-resolve-view-alias op) op))
         (base (%ad-tile-base op)))
    (cond
      ((and (consp op) base)
        (let ((sites (cdr (assoc base ring-sites))))
          (if (null sites)
              (values nil nil nil nil)
              (multiple-value-bind (src origin)
                  (%ad-reconcile-ring-origin sites (first *ad-loop-vars*) (third op))
                (if (and src origin (= (length origin) 2))
                    (values src (first origin) (second origin) :ring)
                    (values nil nil nil nil))))))
      (t
        (let ((entry (assoc op src-map)))
          (cond
            (entry (values (second entry) (first (third entry)) (second (third entry)) :staged))
            ((and (symbolp op) (member op inputs)) (values op 0 0 :direct))
            ((assoc op dims-map) (values op 0 0 :staged))
            (t (values nil nil nil nil))))))))

;;; ==================================================================
;;; Endeavour 163 — helpers folded in from overlays/crisp-compiler-overlay.lisp
;;; on 2026-09-06.  Appended rather than placed beside their callers; move them
;;; if a tidier home is wanted.  Function calls are late-bound, so position only
;;; affects compile-time style warnings, not behaviour.
;;; ==================================================================

;;;; overlays/crisp-compiler-overlay.lisp
;;;;
;;;; HOT-PATCH OVERLAY for CRISP.COMPILER -- append late definitions here and the build
;;;; picks them up after src/, so a fix can be made without editing src directly.
;;;;
;;;; EMPTY BY DESIGN.  Its 128 definitions were folded into src/ on 2026-08-26.
;;;;
;;;; When you fold future contents back out, two things bite:
;;;;   * VARIABLES belong in src/specials.lisp.  A `let` on a special compiled before its
;;;;     defvar is seen becomes a LEXICAL binding, silently.  Overlay variables are safe
;;;;     only because the overlay loads last; that protection disappears on the way in.
;;;;   * A definition that REPLACES one in src must overwrite it in place, not be
;;;;     appended -- otherwise both are live and ASDF order picks the winner.

(in-package :crisp.compiler)



;;; ======================================================================
;;; Endeavour 163 defect A — a register tile bound INSIDE a tile-stride body got no adjoint.
;;;
;;; SYMPTOM.  `Unknown variable C-TILE_ADJ` under --differentiate for every 155 rung, and for
;;; a tf32 twin of the same kernel — so neither an MMA defect nor a 16-bit one.  Hoisting the
;;; identical bindings to the enclosing let compiled clean.
;;;
;;; MEASURED CAUSE, not assumed.  Both role predicates scanned flat-anf with
;;;     (loop for form in flat-anf thereis ...)
;;; which sees only the TOP LEVEL of the list.  `flatten-anf-body` flattens LET and PROGN but
;;; leaves a DOTIMES / IF / WHEN body NESTED, and `tile-stride` expands to a workgroup-strided
;;; outer LOOP — so a tile bound in its body is invisible to a top-level scan.
;;;
;;; The consequence was NOT a missing binding.  The adjoint WAS minted (verified in the debug
;;; ANF: `(C-TILE_ADJ (MAKE-REGISTER-TILE FLOAT (8 16) 0.0))` present in both cases).  What
;;; changed was the DISPATCH: with the predicate answering NIL, generate-backward-walk's
;;; register-accumulator clause never fired (0 hits vs 4 when hoisted), so the store fell
;;; through to the generic %STORE-TILE-AT-BWD (42 hits vs 2) — and %explode-rewrite-body-form
;;; rewrites only %LOAD-REGISTER-TILE-ACC / FILL-TILE / LOAD-TILE / MMA-ACCUMULATE-VIA-TILE /
;;; STORE-TILE.  %STORE-TILE-AT-BWD is not on that list, so it kept the WHOLE-TILE symbol and
;;; indexed it as memory, and the name died with the SROA explosion.
;;;
;;; THE FIX IS THE ONE THIS FILE ALREADY KNOWS.  %mma-ad-walk-forms exists for precisely this
;;; blind spot and says so in its own docstring; 145 P3b applied it to the tile MAPS and left
;;; the two role PREDICATES on the flat scan.  This finishes that job.  No new derivative, no
;;; new backward machinery: a scheduling construct's nesting had hidden the math, which is the
;;; whole thesis of endeavour 163.
;;; ======================================================================
(defun %mma-ad-register-tile-binding-exists-p (sym flat-anf extra-test)
  "T when SYM has a `(SYM (make-register-tile ...))` binding ANYWHERE in FLAT-ANF -- nested
   loop and branch bodies included -- whose init form also satisfies EXTRA-TEST (NIL to
   accept any).

   Mirrors the `thereis` semantics of the flat scans it replaces: it asks whether SOME
   binding of SYM qualifies, so a symbol bound in two roles answers exactly as before."
  (and (symbolp sym)
       (let ((found nil))
         (%mma-ad-walk-forms
          flat-anf
          (lambda (form)
            (when (and (not found)
                       (consp form) (= (length form) 2)
                       (eq (first form) sym)
                       (consp (second form)) (symbolp (first (second form)))
                       (string-equal (symbol-name (first (second form)))
                                     "MAKE-REGISTER-TILE")
                       (or (null extra-test) (funcall extra-test (second form))))
              (setf found t))))
         found)))

;;;; ============================================================
;;;; Bug 028 Part 2 — diagnostic redef: verbose logging to confirm
;;;; %remove-dead-array-returning-functions is called and what it sees.
;;;; Remove once confirmed working.
;;;; ============================================================


;;; ======================================================================
;;; Endeavour 163 — 16-BIT GRADIENTS ACCUMULATE IN fp32 (the "path (a)" decision).
;;;
;;; THE PROBLEM.  A 16-bit input's _GRAD slot carried the INPUT's element type, so the gradient
;;; SCATTER was a half-typed `atomicrmw fadd`.  Two consequences, both bad:
;;;   1. BMG cannot run it at all.  The module must declare SPV_EXT_shader_atomic_float16_add,
;;;      and IGC's SPIR-V reader refuses to LOAD a module that declares it:
;;;         InvalidModule: ... uses extension 'SPV_EXT_shader_atomic_float16_add' which were
;;;         disabled by --spirv-ext option
;;;      Same shape as the bf16 gap in 155/02's header.  The tf32 twin 145/09, whose scatter is
;;;      fp32, verifies on the same box -- the ONLY difference is the atomic's element width.
;;;   2. Even where it runs, it is numerically poor: a gradient element accumulates one
;;;      contribution per (m,n) pair, and fp16 has ~3 decimal digits.  Summing hundreds of terms
;;;      into fp16 loses far more than the forward ever does.
;;;
;;; THE RULE, and it is the industry-standard one: 16-BIT WEIGHTS, 32-BIT GRADIENTS.  PyTorch's
;;; AMP keeps fp32 master gradients for fp16 forward weights for exactly these two reasons.
;;;
;;; WHERE IT LANDS.  %compute-backward-kernel-params already promoted INTEGER tensors to float
;;; ("integer-typed inputs receive float-typed _GRAD slots") and passed ANY float tensor through
;;; unchanged -- which silently included half and bfloat16.  A narrow-float clause now sits ahead
;;; of that passthrough, mirroring the integer one.  The bare-scalar branch gets the same
;;; treatment: a half scalar's gradient cell holds FLOAT.
;;;
;;; SCOPED DELIBERATELY NARROW -- this promotes the KERNEL-BOUNDARY _GRAD slots ONLY.  It does
;;; NOT touch the MMA operand staging: the tile-multiply VJP takes its staged operands' element
;;; type from the forward tile via the dims-map (endeavour 163 defect C), so dC/A^T/B^T stay
;;; 16-bit and the backward still issues 16-bit MMA.  Promoting those would have undone defect
;;; C's fix.  fp32 and tf32 kernels are unaffected: a float tensor is not narrow, so every
;;; existing signature is byte-for-byte what it was.
;;;
;;; ABI NOTE: a 16-bit kernel's backward now writes fp32 gradient buffers, so a host allocating
;;; them must size for 4 bytes/element.  That is the intended consequence, not a side effect.
;;; ======================================================================
(defun %crisp-narrow-float-scalar-p (type-spec)
  "T if TYPE-SPEC resolves to a FLOAT-category SCALAR narrower than 32 bits -- i.e. `half` or
   `bfloat16`, both registered as (16 :float) in the type registry.

   Resolves def-type aliases first, exactly as %crisp-float-type-p does, so an alias for half
   answers T."
  (let* ((resolved (if (symbolp type-spec) (resolve-type-alias type-spec) type-spec))
         (direct-info (and (symbolp resolved) (gethash resolved *crisp-types*)))
         (base (if direct-info resolved (ignore-errors (compute-base-type resolved))))
         (info (when base (gethash base *crisp-types*))))
    (and info
         (eq (crisp-type-category info) :float)
         (< (crisp-type-size info) 32))))

(defun %crisp-narrow-float-tensor-type-p (type-spec)
  "T if TYPE-SPEC resolves to a tensor whose element is a 16-bit float.  Mirrors
   %crisp-integer-tensor-type-p, which is the clause this one sits beside."
  (let ((canonical (ignore-errors (canonicalize-type-specifier type-spec))))
    (and (consp canonical)
         (symbolp (first canonical))
         (string-equal (symbol-name (first canonical)) "TENSOR")
         (%crisp-narrow-float-scalar-p (second canonical)))))

(defun %narrow-float-tensor-elem-to-float (type-spec)
  "Replaces a 16-bit float tensor's element type with FLOAT, preserving rank, address space,
   alignment and contiguous-term.  Returns TYPE-SPEC unchanged if it is not one.
   The 6-tuple rebuild mirrors %integer-tensor-elem-to-float exactly."
  (if (%crisp-narrow-float-tensor-type-p type-spec)
      (let ((canonical (canonicalize-type-specifier type-spec)))
        ;; 6-tuple: (tensor elem N addr aln ct)
        (list (nth 0 canonical) 'float (nth 2 canonical)
              (nth 3 canonical) (nth 4 canonical) (%get-tensor-ct canonical)))
      type-spec))

;;; ======================================================================
;;; Endeavour 163 — AN OVERSIZED MMA ACCUMULATOR GETS AN SLM ADJOINT, NOT A REGISTER ONE.
;;;
;;; 154/03 stopped failing on shape resolution and started failing on arithmetic:
;;;
;;;     make-register-tile: a 64x256 accumulator tile needs 512 registers/thread
;;;     (128 fragments x 4 regs), exceeding the register budget of 255
;;;
;;; %ad-canonicalize-wgmma rewrites `(make-wgmma-accumulator float (64 256) 0.0)` into a sync-MMA
;;; `(make-register-tile float (64 256) 0.0)`.  A wgmma accumulator is WARPGROUP-wide — 128
;;; threads — while a sync register tile is per-warp, so a shape that fits the forward cannot fit
;;; the backward's register model.  The adjoint inherits the shape and the fit check refuses it.
;;;
;;; THE FORWARD KEEPS ITS ACCUMULATOR IN REGISTERS BECAUSE THAT IS WHERE THE SPEED IS.  The
;;; backward has no such need: the VJP stages dC into SLM immediately in both lowerings.  The
;;; register tile existed only because the canonicalisation replicated the forward's STORAGE
;;; choice along with its math — the same replication-instead-of-abstraction that BUG 044 turned
;;; out to be, one level up at the accumulator instead of the operand.
;;;
;;; TWO DECISIONS THAT MUST AGREE, so both now ask ONE predicate:
;;;   - %mma-ad-adj-init mints the adjoint: SLM when the accumulator does not fit.
;;;   - %mma-ad-register-accumulator-tile-p gates the walk's %load-register-tile-acc seeding.
;;;     That is a REGISTER operation and cannot address an SLM adjoint — exactly the
;;;     "Unsupported form '%LOAD-REGISTER-TILE-ACC'" failure endeavour 146 documented when the
;;;     two disagreed.  Answering NIL routes the store backward to the ordinary memory-shaped
;;;     %store-tile-at-bwd, which is what an SLM adjoint wants.
;;;
;;; BLAST RADIUS IS EXACTLY THE CASE THAT WAS BROKEN.  The fit check is SKIPPED on :spirv — there
;;; the tile is opaque cooperative matrices and the driver owns residency — so every BMG spec,
;;; including all 25 on-metal gradient checks, is byte-identical.  On PTX only an accumulator
;;; that ALREADY could not be built is affected.
;;; ======================================================================
(defun %mma-ad-accumulator-fits-registers-p (dims)
  "T when an (M N) accumulator tile fits the per-thread register budget, so its ADJOINT can be a
   register tile rather than SLM.

   Mirrors %register-tile-fit-check's arithmetic — (M/16)x(N/8) fragments at 4 fp32 regs each —
   but ANSWERS rather than signals, because this is a representation choice and not a user error.
   Like that check it is vacuously true on :spirv, where the driver owns register residency.

   A non-literal or unknown shape answers T, preserving the previous behaviour for anything this
   cannot reason about."
  (or (eq *target-backend* :spirv)
      (let ((m (first dims)) (n (second dims)))
        (or (not (and (integerp m) (integerp n)))
            (<= (* (floor m 16) (floor n 8) 4)
                (or (%hp-registers-per-thread-default)
                    *default-max-registers-per-thread*))))))

;;; ======================================================================
;;; Endeavour 164 — DEAD SCRATCH BINDINGS ARE NOT ALLOCATED.
;;;
;;; MEASURED on 154/03, whose backward asked for 720896 bytes of SLM against a budget of 232448.
;;; Enumerating the allocations accounts for that total EXACTLY, and eight 64x256 buffers are 73%
;;; of it.  FOUR of the eight are dead:
;;;
;;;     (%ANF-T-36     (MAKE-SCRATCH-MATRIX FLOAT (64 256)))   <- binding
;;;     (%ANF-T-36_ADJ (MAKE-SCRATCH-MATRIX FLOAT (64 256)))   <- binding
;;;     (FILL-TILE %ANF-T-36 0.0) (FILL-TILE %ANF-T-36_ADJ 0.0)
;;;
;;; and NOTHING else in the backward mentions either symbol.  They are the forward's wgmma
;;; accumulator, hoisted into an ANF temp by `(set! D0 (make-wgmma-accumulator ...))`, carried
;;; into the backward, paired with an adjoint by %augment-scratch-adj-bindings — and never read,
;;; because the tile VJP takes dC from C_GRAD and its operands from the global sources.  That is
;;; 262144 bytes, 36% of the requirement, allocated and zeroed for nothing.
;;;
;;; THIS ALSO CORRECTS ENDEAVOUR 163 PHASE 14.  That phase made an oversized accumulator take an
;;; SLM adjoint rather than a register one, which moved these two buffers OUT of registers and
;;; INTO shared memory — turning a register-budget refusal into a shared-memory one.  Relocating
;;; dead storage is not a fix; not allocating it is.  The Phase 14 rule stays (a live oversized
;;; accumulator does belong in SLM), but it no longer has dead tenants to relocate.
;;;
;;; CONSERVATIVE BY CONSTRUCTION.  A binding is dropped only when its symbol appears NOWHERE in
;;; the backward except its own binding and `fill-tile` forms naming it.  Any read, any write,
;;; any use as an argument — including a `(ring-get R i)` naming R — keeps it.  Register tiles
;;; are left alone entirely: they are SROA-exploded later and their liveness is not decidable at
;;; this level.
;;; ======================================================================

;; src/autodiff.lisp
(defun %ad-dead-scratch-syms (form)
  "The scratch symbols in FORM that are bound but never used for anything but zeroing.

   Counts every occurrence of each candidate symbol, then subtracts the two shapes that do not
   constitute a USE: the binding `(V (make-scratch-... ...))` itself, and any `(fill-tile V ...)`.
   A symbol with nothing left over is dead."
  (let ((cands nil) (uses (make-hash-table :test #'eq)))
    (labels ((scratch-ctor-p (f)
               (and (consp f) (symbolp (car f))
                    (member (symbol-name (car f))
                            '("MAKE-SCRATCH-MATRIX" "MAKE-SCRATCH-VECTOR" "MAKE-SCRATCH-TENSOR")
                            :test #'string=)))
             (walk (f)
               (when (consp f)
                 ;; a binding (V (make-scratch-... ...))
                 (when (and (= (length f) 2) (symbolp (first f)) (first f)
                            (scratch-ctor-p (second f)))
                   (pushnew (first f) cands))
                 (dolist (sub f) (walk sub))))
             (count-uses (f)
               (cond
                 ((and f (symbolp f)) (incf (gethash f uses 0)))
                 ((not (consp f)) nil)
                 ;; the binding itself is not a use of V
                 ((and (= (length f) 2) (symbolp (first f)) (first f)
                       (scratch-ctor-p (second f)))
                  (count-uses (second f)))
                 ;; (fill-tile V x) is not a use of V
                 ((and (symbolp (car f)) (string-equal (symbol-name (car f)) "FILL-TILE")
                       (symbolp (second f)))
                  (mapc #'count-uses (cddr f)))
                 (t (mapc #'count-uses f)))))
      (walk form)
      (count-uses form)
      (remove-if (lambda (s) (plusp (gethash s uses 0))) cands))))

;; src/autodiff.lisp
(defun %ad-prune-dead-scratch (form)
  "Remove dead scratch bindings, and the fill-tile forms that zero them, from a backward FORM.

   Structural no-op when nothing is dead, which is every kernel whose backward reads everything
   it allocates.  See the header above for why 154/03's backward allocated 262144 bytes it never
   touched."
  (let ((dead (%ad-dead-scratch-syms form)))
    (if (null dead)
        form
        (labels ((prune (f)
                   (cond
                     ((not (consp f)) f)
                     ;; drop (fill-tile DEAD ...) entirely
                     ((and (symbolp (car f)) (string-equal (symbol-name (car f)) "FILL-TILE")
                           (symbolp (second f)) (member (second f) dead))
                      nil)
                     ((and (symbolp (car f)) (string-equal (symbol-name (car f)) "LET")
                           (listp (second f)))
                      (list* (first f)
                             (remove-if (lambda (b)
                                          (and (consp b) (symbolp (first b))
                                               (member (first b) dead)))
                                        (second f))
                             (remove nil (mapcar #'prune (cddr f)))))
                     (t (remove nil (mapcar #'prune f))))))
          (let ((pruned (prune form)))
            (log:debug "164: pruned ~a dead scratch binding(s): ~a" (length dead) dead)
            pruned)))))


;;;; ===========================================================================
;;;; Endeavour 175 — reductions and atomics: the backward rules.
;;;; ===========================================================================

(defun %175-broadcast-vjp-form (g value-adj idx tail width-form zero)
  "The adjoint statement for a broadcast shuffle.  See the section header for the derivation."
  (let* ((explicit-width (second tail))            ; (index [width]) -- width if written
         (w-lit (or (and (integerp explicit-width) explicit-width) (%173-warp-size)))
         (tot (intern "%RW-TOT" (find-package :crisp.compiler)))
         (st  (intern "%RW-S"   (find-package :crisp.compiler)))
         (xor-tail (when explicit-width (list explicit-width))))
    `(let ((,tot ,g))
       (dec-times-by-half+ (,st ,(floor w-lit 2))
         (set! ,tot (+ (shuffle-xor ,tot ,st ,@xor-tail) ,tot)))
       (set! ,value-adj
             (+ ,value-adj
                (if (= (rem (to-ulong (warp-lane)) (to-ulong ,width-form))
                       (rem (to-ulong ,idx) (to-ulong ,width-form)))
                    ,tot
                    ,zero))))))

(defun %175-raw-integer-literal (form)
  "The integer value of a raw literal FORM, or NIL.

   Needed because the AD walk sees RAW forms and Crisp spells a typed literal as a SUFFIXED
   SYMBOL: `2ul` is read by the CL reader as the symbol |2UL|, and only later does
   %try-parse-typed-literal (src/analysis/core.lisp) turn it into a ulong semantic-literal.  So
   (integerp (third expr)) is false for exactly the form this VJP is written for.

   Only the INTEGER suffixes are accepted.  A float-suffixed literal (2.0f, 3d) is not a legal
   lane index, so returning NIL for it is correct rather than merely conservative."
  (cond
    ((integerp form) form)
    ((symbolp form)
     (let* ((name (symbol-name form))
            (npos (or (position-if-not #'digit-char-p name) (length name))))
       (when (and (> npos 0)
                  (member (subseq name npos)
                          '("" "U" "L" "UL" "S" "US" "C" "UC")
                          :test #'string=))
         (parse-integer name :end npos))))
    (t nil)))

(defun %175-atomic-place-parts (place)
  "TARGET and INDICES of an atomic's place, or NIL if it is not a (~ t i...) form.
   Matched by symbol-name: a kernel's reader may intern ~ into its own package."
  (when (and (consp place) (symbolp (car place))
             (string= (symbol-name (car place)) "~"))
    (values (second place) (cddr place))))

(defun %175-vjp-atomic-linear (form ctx sign op-name)
  "Backward rule for an atomic that is LINEAR in its value argument.
   SIGN is +1 for add!, -1 for sub!.
   Endeavour 223: a soa-vector member place (m~ SV i..) (%223-soa-member-place-parts) is handled
   too: SV an output gives x_adj +/-= (m~ SV_GRAD i..); SV an input is refused."
  (let ((place (second form))
        (val   (third form)))
    (multiple-value-bind (sv-target acc sv-indices)
        (and (symbolp val) (%223-soa-member-place-parts place))
      (when sv-target
        (let ((inputs    (getf ctx :inputs))
              (outputs   (getf ctx :outputs))
              (local-adj (getf ctx :local-adj)))
          (when (member sv-target inputs)
            (error "Cannot differentiate: kernel mutates input parameter ~A via (~A (~(~A~) ~A ...) ...). Only output parameters may be written."
                   sv-target op-name acc sv-target))
          (return-from %175-vjp-atomic-linear
            (cl:cond
              ((member sv-target outputs)
               (let* ((tgt-grad (intern (format nil "~A_GRAD" (symbol-name sv-target))
                                        (symbol-package sv-target)))
                      (vadj (funcall local-adj val))
                      (contrib `(,acc ,tgt-grad ,@sv-indices)))
                 (log:debug "223 VJP ~a on soa member: ~a ~a= ~a" op-name vadj (if (plusp sign) "+" "-") contrib)
                 `(set! ,vadj ,(if (plusp sign)
                                   `(+ ,vadj ,contrib)
                                   `(- ,vadj ,contrib)))))
              (t
               (log:debug "223 VJP ~a: soa member place on ~s, neither input nor output -- declined"
                          op-name sv-target)
               nil))))))
    (multiple-value-bind (target indices) (%175-atomic-place-parts place)
      (cond
        ;; Not a place we understand, or a non-symbol value: decline rather than guess, and let
        ;; the walk's own clauses report it.
        ((or (null target) (not (symbolp val))) nil)
        (t
         (let* ((inputs    (getf ctx :inputs))
                (outputs   (getf ctx :outputs))
                (local-adj (getf ctx :local-adj))
                (pkg       (getf ctx :kernel-pkg)))
           (when (member target inputs)
             (error "Cannot differentiate: kernel mutates input parameter ~A via (~A (~~ ~A) ...). Only output parameters may be written."
                    target op-name target))
           (let* ((tgt-adj (if (member target outputs)
                               (intern (format nil "~A_GRAD" (symbol-name target))
                                       (symbol-package target))
                               (%tlc-bwd-adj-name target inputs outputs local-adj pkg)))
                  (vadj (funcall local-adj val))
                  (contrib `(~ ,tgt-adj ,@indices)))
             (log:debug "175 VJP ~a: ~a ~a= ~a" op-name vadj (if (plusp sign) "+" "-") contrib)
             ;; NO zeroing of the destination adjoint -- see the section header.
             `(set! ,vadj ,(if (plusp sign)
                               `(+ ,vadj ,contrib)
                               `(- ,vadj ,contrib))))))))))

(defun %175-vjp-atomic-refuse (form ctx op-name why)
  "Backward rule for an atomic Crisp cannot differentiate: refuse, with the reason."
  (declare (ignore form ctx))
  (error "~A is not differentiable.  ~A~%Crisp refuses rather than returning a gradient of zero, which is what it did before~%BUG 077: a kernel accumulating with an atomic compiled, ran, and reported an~%analytical derivative of 0.0 where the true value was 1.0, with no diagnostic.~%atomic-add! and atomic-sub! DO differentiate (they are linear in their value).~%If this kernel is genuinely forward-only, mark it SKIP-WITH[--differentiate]."
         op-name why))

(defun %175-vjp-reduce-warp (form ctx)
  "VJP for reduce-warp: a warp all-reduce is self-transposing, so the backward pass is another
   reduce-warp of the adjoint.  See the section header."
  ;; Endeavour 177: the DEPENDENT form has its own rule, through the combiner's reduction-vjp.
  (when (%dependent-reduction-form-p form)
    (return-from %175-vjp-reduce-warp (%177-vjp-dependent-reduction form ctx '(warp-lane))))
  (let* ((fn  (second form))
         (var (third form))
         (local-adj (getf ctx :local-adj)))
    (unless (and (consp fn) (symbolp (car fn))
                 (string-equal (symbol-name (car fn)) "FUNCTION")
                 (string= (symbol-name (second fn)) "+"))
      (error "reduce-warp: autodiff is supported only for the + reduction.  The transpose of a SUM all-reduce is another sum all-reduce, which is exact and needs nothing recorded from the forward pass.  min/max would route the adjoint to the lane that supplied the winning value, which requires the forward pass to stash an argmin/argmax; an arbitrary binop needs the partial derivatives of that op at every butterfly step.  Neither is recorded.  Use the + reduction, or mark the kernel with a differentiate-skip if it is forward-only."))
    (unless (and var (symbolp var))
      (return-from %175-vjp-reduce-warp nil))
    (let ((vadj (funcall local-adj var)))
      (log:debug "175 VJP reduce-warp: all-reduce of ~a" vadj)
      ;; In place, mirroring the forward.
      ;; The SUM runs WITHOUT active-threads: a padding lane holds the result too, so its output
      ;; adjoint is real and belongs in the sum.  But the sum is then every lane's INPUT adjoint,
      ;; and a padding lane's input never entered the reduction -- BUG 101: it must get zero.
      ;; (Before the gate, a padding lane read the full gradient: 16.0 where FD gives 0.0.)
      (let ((active (fifth form)))
        (if active
            `(progn
               (reduce-warp ,fn ,vadj 0.0)
               (when (>= (to-int (warp-lane)) (to-int ,active))
                 (set! ,vadj (- ,vadj ,vadj))))
            `(reduce-warp ,fn ,vadj 0.0))))))

(defun %175-vjp-reduce-workgroup (form ctx)
  "VJP for reduce-workgroup: an all-reduce is self-transposing, so the backward pass is another
   all-reduce of the adjoint.  See the section header for the derivation and spec 09 for the
   measured value (64, against 1.0 for the mechanical reversal)."
  ;; Endeavour 177: the DEPENDENT form has its own rule, through the combiner's reduction-vjp.
  (when (%dependent-reduction-form-p form)
    (return-from %175-vjp-reduce-workgroup (%177-vjp-dependent-reduction form ctx)))
  (let* ((fn         (second form))
         (var        (third form))
         (keys       (cddddr form))
         (scratch    (getf keys :local-scratch-vec))
         (return-vec (getf keys :return-vec))
         (local-adj  (getf ctx :local-adj)))
    (unless (and (consp fn) (symbolp (car fn))
                 (string-equal (symbol-name (car fn)) "FUNCTION")
                 (string= (symbol-name (second fn)) "+"))
      (error "reduce-workgroup: autodiff is supported only for the + reduction.  The transpose of a SUM reduction is another sum reduction, which is exact and needs nothing recorded from the forward pass.  min/max would route the adjoint to the winning thread, which requires the forward pass to stash an argmin/argmax; an arbitrary binop needs the partial derivatives of that op at every combining node, i.e. the whole combining tree and its intermediates.  Neither is recorded today.  Use the + reduction, or mark the kernel SKIP-WITH[--differentiate] if it is forward-only."))
    (when return-vec
      (error "reduce-workgroup: :return-vec is not differentiable yet.  The per-workgroup partial written to that vector is a SECOND output of this form, so a correct VJP must also collect whatever gradient flows back through it.  The expansion that writes it is hidden inside the analyzer, so the walk cannot see that store and the contribution would be silently dropped.  Refusing rather than returning an incomplete gradient.  Drop the key, or write the element yourself after the reduction."))
    (unless (and var (symbolp var))
      (return-from %175-vjp-reduce-workgroup nil))
    (let ((vbar (funcall local-adj var)))
      (log:debug "175 VJP reduce-workgroup: all-reduce of ~a" vbar)
      ;; In place, mirroring the forward -- the operation consumes v and produces v, so the
      ;; input adjoint REPLACES the output adjoint rather than accumulating onto it.
      `(reduce-workgroup ,fn ,vbar 0.0 :local-scratch-vec ,scratch))))

;;; ===========================================================================================
;;; Endeavour 177 Phase 1b -- AD of a DEPENDENT reduce-warp through the combiner's reduction-vjp.
;;;
;;; The user declares, on the combiner, a LOCAL VJP: (own state, result state, result adjoint) => own
;;; adjoint.  Phase 1a made the backward hold both states -- the dependent reduction is versioned like a
;;; single one, so V/W are this lane's own values and V%V1/W%V1 the result.  The VJP is then:
;;;   1. a + all-reduce of each clause variable's adjoint (the result is held by every lane, so its
;;;      adjoint is the sum of all lanes' -- padding lanes included, they hold it too);
;;;   2. one call to the user's local VJP, whose results REPLACE the variables' adjoints;
;;;   3. the active-threads gate (as BUG 101) -- the user's VJP cannot see active-threads.
;;; The copy rule (BUG 099) then carries each adjoint back to the pre-reduction variable.
;;; ===========================================================================================

(defun %177-vjp-dependent-reduction (form ctx &optional lane-form)
  "Endeavour 177.  VJP of a dependent all-reduce (reduce-warp, reduce-workgroup):
     1. a + all-reduce of each clause variable's adjoint -- the result is held by every thread, so its
        adjoint is the sum of all threads' (padding lanes included: they hold it too).  A clause's
        :local-scratch-vec, if it names one, is reused for that sum; otherwise the sum gets implicit
        scratch, as the forward did;
     2. one call to the combiner's reduction-vjp, whose results REPLACE the variables' adjoints;
     3. with LANE-FORM (reduce-warp, whose 4th element is active-threads), the active-threads gate --
        the user's VJP cannot see it (cf. BUG 101).
   The copy rule (BUG 099) then carries each adjoint back to the pre-reduction variable, which Phase 1a's
   versioning left as (V%Vn V) ahead of the reduction."
  (let* ((head      (car form))
         (vjp       (%dependent-reduction-vjp form))
         (clauses   (third form))
         (active    (and lane-form (fourth form)))
         (local-adj (getf ctx :local-adj))
         (flat      (getf ctx :flat-anf))
         (vars      (mapcar #'first clauses))
         (origins   (mapcar (lambda (nv)
                              (let ((b (find-if (lambda (f) (and (consp f) (= (length f) 2)
                                                                 (eq (first f) nv) (symbolp (second f))))
                                                flat)))
                                (and b (second b))))
                            vars))
         (adjs      (mapcar local-adj vars))
         (gs        (loop repeat (length vars) collect (gensym "RVJP-")))
         (plus      (list 'function (intern "+" (symbol-package head)))))
    (unless vjp
      (%refuse-dependent-autodiff form))
    (dolist (c clauses)
      (when (getf (cddr c) :return-vec)
        (error 'crisp-compiler-error
               :message (format nil "~(~a~): :return-vec is not differentiable yet in a dependent reduction (clause ~a) -- the per-workgroup partial it writes is a SECOND output, as for the single-variable form.  Read the result from the variable instead"
                                head (first c))
               :source-location nil)))
    (when (some #'null origins)
      (error 'crisp-compiler-error
             :message (format nil "~(~a~): the dependent reduction over ~{~a~^, ~} could not be differentiated -- the backward pass has no copy of the pre-reduction values (a clause variable is rebound later, or used in a later multi-value binding, so it was not versioned)"
                              head vars)
             :source-location nil))
    (log:debug "177 VJP dependent ~a: ~a(~{~a~^ ~} | ~{~a~^ ~} | ~{~a~^ ~})" head vjp origins vars adjs)
    `(progn
       ,@(loop for a in adjs
               for c in clauses
               for scratch = (getf (cddr c) :local-scratch-vec)
               collect (if scratch
                           `(,head ,plus ,a 0.0 :local-scratch-vec ,scratch)
                           `(,head ,plus ,a 0.0)))
       (let ((,@gs (,vjp ,@origins ,@vars ,@adjs)))
         ,@(loop for a in adjs for g in gs collect `(set! ,a ,g)))
       ,@(when active
           `((when (>= (to-int ,lane-form) (to-int ,active))
               ,@(loop for a in adjs collect `(set! ,a (- ,a ,a)))))))))

(defun %175-vjp-grid-reduce-atomic (form ctx)
  "VJP: out[0] is the sum over the whole grid, so every thread's adjoint is the output cell's
   adjoint.  One global load per thread -- no atomics, no barriers, no scratch."
  (multiple-value-bind (fn var identity return-vec scratch) (%grid-reduce-atomic-parts form)
    (declare (ignore identity scratch))
    (let ((local-adj (getf ctx :local-adj)))
      (unless (string-equal (or (%grid-atomic-op-name fn) "") "ATOMIC-ADD!")
        (error "grid-reduce-atomic!: autodiff is supported only for the + reduction.  A SUM over the grid gives d out / d x = 1 for every thread, so the adjoint is a plain broadcast of the output cell.  min/max would route the adjoint only to the thread that supplied the winning value, which needs an argmin/argmax the forward pass does not record -- the same gap atomic-min!/atomic-max! have on their own (BUG 077).  Use the + reduction, or mark the kernel SKIP-WITH[--differentiate] if it is forward-only."))
      (unless (and var (symbolp var) return-vec (symbolp return-vec))
        (return-from %175-vjp-grid-reduce-atomic nil))
      (let* ((inputs  (getf ctx :inputs))
             (outputs (getf ctx :outputs))
             (pkg     (getf ctx :kernel-pkg))
             (vadj (funcall local-adj var))
             ;; The gradient HANDLE of the output tensor, not a scalar adjoint.  local-adj alone
             ;; yields a scalar here and the emitted (~ radj 0) then fails to typecheck with
             ;; "No matching function overload found for '~' with argument types (FLOAT INT)".
             ;; Same resolution the atomic VJP uses.
             (radj (if (member return-vec outputs)
                       (intern (format nil "~A_GRAD" (symbol-name return-vec))
                               (symbol-package return-vec))
                       (%tlc-bwd-adj-name return-vec inputs outputs local-adj pkg))))
        (log:debug "175 VJP grid-reduce-atomic!: ~a := (~~ ~a 0)" vadj radj)
        ;; OVERWRITE, mirroring the forward: the construct consumes VAR (the doc says its value is
        ;; indeterminate afterwards), so the input adjoint REPLACES the output adjoint.
        `(set! ,vadj (~ ,radj 0))))))

(defun %175-vjp-grid-reduce-last-man (form ctx)
  "VJP: out[0] is the sum over the whole grid, so every thread's adjoint is the output cell's
   adjoint -- identical to grid-reduce-atomic!'s rule, because the two constructs compute the
   same function by different schedules.  A derivative depends on WHAT is computed, not on how
   the work was divided, which is worth stating: the elaborate last-man machinery leaves no trace
   in the backward pass at all."
  (multiple-value-bind (fn var identity return-vec sv gv ctr)
      (%grid-reduce-last-man-parts form)
    (declare (ignore identity sv gv ctr))
    (let ((local-adj (getf ctx :local-adj)))
      (unless (and (consp fn) (symbolp (car fn))
                   (string-equal (symbol-name (car fn)) "FUNCTION")
                   (string= (symbol-name (second fn)) "+"))
        (error "grid-reduce-last-man!: autodiff is supported only for the + reduction.  A SUM over the grid gives d out / d x = 1 for every thread, so the adjoint is a plain broadcast of the output cell.  min/max would route the adjoint only to the thread that supplied the winning value, which needs an argmin/argmax the forward pass does not record; an arbitrary binop needs the partial derivatives of that op at every combining node.  Use the + reduction, or mark the kernel with a differentiate-skip if it is forward-only."))
      (unless (and var (symbolp var) return-vec (symbolp return-vec))
        (return-from %175-vjp-grid-reduce-last-man nil))
      (let* ((inputs  (getf ctx :inputs))
             (outputs (getf ctx :outputs))
             (pkg     (getf ctx :kernel-pkg))
             (vadj (funcall local-adj var))
             (radj (if (member return-vec outputs)
                       (intern (format nil "~A_GRAD" (symbol-name return-vec))
                               (symbol-package return-vec))
                       (%tlc-bwd-adj-name return-vec inputs outputs local-adj pkg))))
        (log:debug "175 VJP grid-reduce-last-man!: ~a := (~~ ~a 0)" vadj radj)
        `(set! ,vadj (~ ,radj 0))))))

(defun %175-vjp-grid-reduce-second-stage (form ctx)
  "VJP: out[0] is the sum over in-scratch-vec, so each active lane's adjoint lands in that
   vector at the lane it read.  The reduced var is an OUTPUT of this form -- see the header --
   so its incoming adjoint is killed rather than propagated."
  (multiple-value-bind (fn var identity in-vec return-vec sv)
      (%grid-reduce-second-stage-parts form)
    (declare (ignore identity sv))
    (let ((local-adj (getf ctx :local-adj)))
      (unless (and (consp fn) (symbolp (car fn))
                   (string-equal (symbol-name (car fn)) "FUNCTION")
                   (string= (symbol-name (second fn)) "+"))
        (error "grid-reduce-second-stage!: autodiff is supported only for the + reduction.  Summing the partials gives d out / d partial = 1 for every element that was read, so the adjoint is a copy of the output cell into the lane each thread took.  min/max would route the adjoint only to the lane holding the winning partial, which needs an argmin/argmax the forward pass does not record; an arbitrary binop needs that op's partial derivatives at every combining node.  Use the + reduction, or mark the kernel with a differentiate-skip if it is forward-only."))
      (unless (and var (symbolp var) in-vec (symbolp in-vec)
                   return-vec (symbolp return-vec))
        (return-from %175-vjp-grid-reduce-second-stage nil))
      (let* ((inputs  (getf ctx :inputs))
             (outputs (getf ctx :outputs))
             (pkg     (getf ctx :kernel-pkg))
             (vadj (funcall local-adj var))
             (radj (if (member return-vec outputs)
                       (intern (format nil "~A_GRAD" (symbol-name return-vec))
                               (symbol-package return-vec))
                       (%tlc-bwd-adj-name return-vec inputs outputs local-adj pkg)))
             (iadj (%tlc-bwd-adj-name in-vec inputs outputs local-adj pkg))
             (lid  (gensym "SSB-LID"))
             (n    (gensym "SSB-N")))
        (log:debug "175 VJP grid-reduce-second-stage!: (~~ ~a lid) := (~~ ~a 0); kill ~a"
                   iadj radj vadj)
        `(progn
           (let ((,lid (to-int (get-local-linear-id)))
                 (,n   (to-int (length~ ,in-vec))))
             (when (< ,lid ,n)
               (set! (~ ,iadj ,lid) (~ ,radj 0))))
           (set! ,vadj (- ,vadj ,vadj)))))))

(defun %175-vjp-grid-reduce-cas (form ctx)
  "VJP: out[0] is the sum over the whole grid, so every thread's adjoint is the output cell's
   adjoint -- the same broadcast as grid-reduce-atomic! and grid-reduce-last-man!.

   THE FOURTH STRATEGY WITH THE SAME DERIVATIVE, which is the point rather than a coincidence: all
   four compute the same function by different schedules, and a derivative depends on WHAT is
   computed, not on how the work was divided or which memory it passed through.  None of the CAS
   apparatus -- the retry loop, the contention, the election -- leaves any trace in the backward
   pass."
  (multiple-value-bind (fn var identity return-vec sv) (%grid-reduce-cas-parts form)
    (declare (ignore identity sv))
    (let ((local-adj (getf ctx :local-adj)))
      (unless (and (consp fn) (symbolp (car fn))
                   (string-equal (symbol-name (car fn)) "FUNCTION")
                   (string= (symbol-name (second fn)) "+"))
        (error "grid-reduce-cas!: autodiff is supported only for the + reduction.  A SUM over the grid gives d out / d x = 1 for every thread, so the adjoint is a plain broadcast of the output cell.  For an arbitrary binop the adjoint would depend on the value the result cell happened to hold when this workgroup's leader won the CAS, which differs from run to run -- there is nothing stable to differentiate, not merely something unrecorded.  Use the + reduction, or mark the kernel with a differentiate-skip if it is forward-only."))
      (unless (and var (symbolp var) return-vec (symbolp return-vec))
        (return-from %175-vjp-grid-reduce-cas nil))
      (let* ((inputs  (getf ctx :inputs))
             (outputs (getf ctx :outputs))
             (pkg     (getf ctx :kernel-pkg))
             (vadj (funcall local-adj var))
             (radj (if (member return-vec outputs)
                       (intern (format nil "~A_GRAD" (symbol-name return-vec))
                               (symbol-package return-vec))
                       (%tlc-bwd-adj-name return-vec inputs outputs local-adj pkg))))
        (log:debug "175 VJP grid-reduce-cas!: ~a := (~~ ~a 0)" vadj radj)
        `(set! ,vadj (~ ,radj 0))))))

(defun %175-vjp-atomic-cas (form ctx)
  "Backward rule for atomic-cas!: refuse.  Its result is which thread won a race, which is not a
   differentiable function of the inputs -- two runs of the same kernel can legitimately return
   different values."
  (declare (ignore form ctx))
  (error "atomic-cas! is not differentiable.  Its result says which thread won a race for a memory location, and that is not a function of the program's inputs -- two identical runs can return different values, so there is no derivative to take.  Crisp refuses rather than returning a gradient of zero, which would look like a correct answer.  For a differentiable grid accumulation use atomic-add! or one of the grid-reduce-* strategies, whose VJPs are stated and measured."))

(defun %175-vjp-atomic-binop (form ctx)
  "Backward rule for atomic-binop!: the + case is atomic-add!'s rule; anything else refuses.
   Reached only because atomic-binop! is an analyzed form -- as a macro the walk would have seen
   the CAS loop instead and produced a wrong gradient without complaining."
  (multiple-value-bind (loc fn arg) (%atomic-binop-parts form)
    (unless (and (consp fn) (symbolp (car fn))
                 (string-equal (symbol-name (car fn)) "FUNCTION")
                 (string= (symbol-name (second fn)) "+"))
      (error "atomic-binop! is differentiable only for the + reduction.  Accumulating a SUM into a location gives d out / d contribution = 1, so the adjoint is the location's adjoint unchanged.  An arbitrary binop needs that operator's partial derivatives at the value the location happened to hold when this thread won the race -- which is a different value on every run, so there is nothing stable to differentiate.  Use #'+, or mark the kernel with a differentiate-skip if it is forward-only."))
    ;; Identical to atomic-add!'s rule: a linear accumulation with coefficient +1.  The helper
    ;; expects an (atomic-add! LOCATION DELTA) shape, so the form is rebuilt with ARG in the
    ;; delta slot -- atomic-binop!'s third element is the FUNCTION, and handing the helper this
    ;; form unchanged would differentiate with respect to #'+ itself.
    (%175-vjp-atomic-linear (list (first form) loc arg) ctx 1 "atomic-binop!")))

(defun %175-vjp-atomic-op (form ctx)
  "Backward rule for atomic-op!: refuse, and say why it is not a recording gap.

   Unlike atomic-binop! -- whose + case survives because a sum's derivative does not care what
   else landed first -- atomic-op! has NO value argument at all.  It transforms the location in
   place, so the only derivative on offer is d new / d old = f'(old), and OLD is the value the
   location happened to hold when this thread won the race.  Every thread applies f once, so the
   final value (f composed n times) is deterministic, but WHICH RUNG of that composition each
   thread occupied is not.  So each thread's adjoint differs from run to run on identical inputs,
   and there is nothing stable to differentiate rather than something merely unrecorded."
  (declare (ignore form ctx))
  (error "atomic-op! is not differentiable.  It has no value argument -- it transforms the location in place -- so the only derivative available is f'(old), where old is whatever the location held when this thread won the CAS race.  The final value is deterministic (every thread applies f exactly once, and composition does not care about order), but each thread's position in that composition chain is not, so the per-thread adjoint differs between identical runs.  Crisp refuses rather than returning a gradient of zero, which would be indistinguishable from a correct answer for an input that genuinely does not participate.  For a differentiable accumulation use (atomic-binop! loc #'+ x) or atomic-add!, whose VJPs are stated and measured."))


;;; Endeavour 175 — the backward rules are registered here.
;;;
;;; Each block is the overlay's verbatim, minus the FMAKUNBOUND shims it carried: those
;;; removed the REDUCE-WARP / REDUCE-WORKGROUP macros at load time, and in src there are no
;;; such macros to remove -- both constructs are analyzed forms precisely so the registry
;;; below can see them (BUG 081).

(eval-when (:load-toplevel :execute)
  (register-vjp "ATOMIC-ADD!"
                (lambda (f c) (%175-vjp-atomic-linear f c 1 "atomic-add!")))
  (register-vjp "ATOMIC-SUB!"
                (lambda (f c) (%175-vjp-atomic-linear f c -1 "atomic-sub!")))
  ;; No value argument: the increment is a constant, so zero really is the gradient.
  (register-vjp "ATOMIC-INC!" (lambda (f c) (declare (ignore f c)) :inert))
  (register-vjp "ATOMIC-DEC!" (lambda (f c) (declare (ignore f c)) :inert))
  (register-vjp "ATOMIC-MIN!"
                (lambda (f c) (%175-vjp-atomic-refuse
                               f c "atomic-min!"
                               "Its adjoint routes only to the thread that supplied the winning value, which requires the forward pass to have recorded an argmin.  Nothing records it.")))
  (register-vjp "ATOMIC-MAX!"
                (lambda (f c) (%175-vjp-atomic-refuse
                               f c "atomic-max!"
                               "Its adjoint routes only to the thread that supplied the winning value, which requires the forward pass to have recorded an argmax.  Nothing records it.")))
  (register-vjp "ATOMIC-XCHG!"
                (lambda (f c) (%175-vjp-atomic-refuse
                               f c "atomic-xchg!"
                               "It both overwrites the place and RETURNS the old value, so it has two outputs; a correct rule must account for whatever the returned value feeds.")))
  (register-vjp "ATOMIC-SET!"
                (lambda (f c) (%175-vjp-atomic-refuse
                               f c "atomic-set!"
                               "It both overwrites the place and RETURNS the old value, so it has two outputs; a correct rule must account for whatever the returned value feeds.")))
  (register-vjp "ATOMIC-CAS!"
                (lambda (f c) (%175-vjp-atomic-refuse
                               f c "atomic-cas!"
                               "The write is CONDITIONAL on a comparison, so the derivative depends on whether the swap happened -- a fact the forward pass does not record."))))

(eval-when (:load-toplevel :execute)
  (register-vjp "GRID-REDUCE-ATOMIC!" (function %175-vjp-grid-reduce-atomic)))

(eval-when (:load-toplevel :execute)
  (register-vjp "GRID-REDUCE-LAST-MAN!" (function %175-vjp-grid-reduce-last-man)))

(eval-when (:load-toplevel :execute)
  (register-vjp "GRID-REDUCE-SECOND-STAGE!" (function %175-vjp-grid-reduce-second-stage)))

(eval-when (:load-toplevel :execute)
  (register-vjp "ATOMIC-CAS!" (function %175-vjp-atomic-cas))
  (register-vjp "%ATOMIC-CAS-OK!" (function %175-vjp-atomic-cas))
  (register-vjp "ATOMIC-BINOP!" (function %175-vjp-atomic-binop)))

(eval-when (:load-toplevel :execute)
  (register-vjp "GRID-REDUCE-CAS!" (function %175-vjp-grid-reduce-cas)))

(eval-when (:load-toplevel :execute)
  (register-vjp "ATOMIC-OP!" (function %175-vjp-atomic-op)))

;;; Endeavour 175 — reduce-warp and reduce-workgroup.
;;;
;;; These two were nearly lost in the fold: in the overlay each register-vjp shared an eval-when
;;; with a shim that removed the superseded MACRO, and that shim tested (MACRO-FUNCTION sym) before
;;; unbinding.  A filter meant to drop the three package-visibility shims keyed on the same words
;;; and swallowed these blocks whole.  The symptom was exact and familiar: analytical=1.0 against a
;;; numerical 64.0 / 16.0 — BUG 081's signature, a reduction differentiating to the identity —
;;; plus errors/05's non-plus refusal silently not firing, because the refusal lives in the VJP.
(eval-when (:load-toplevel :execute)
  (register-vjp "REDUCE-WARP" (function %175-vjp-reduce-warp))
  (register-vjp "REDUCE-WORKGROUP" (function %175-vjp-reduce-workgroup)))


;;; Endeavour 195 -- atomic-load / atomic-store! backward rules (D-195-7).  The place's element
;;; type comes from *195-ad-param-types*, bound by generate-backward-walk.

(defun %195-elem-category-of-type (type-spec)
  "Endeavour 195.  :INTEGER or :FLOAT for the element of a storage-handle (or bare scalar) TYPE-SPEC,
   else NIL."
  (let* ((canonical (ignore-errors (canonicalize-type-specifier type-spec)))
         (elem (cond ((and (consp canonical) (symbolp (first canonical))
                           (member (symbol-name (first canonical)) '("TENSOR" "CELL") :test #'string-equal))
                      (second canonical))
                     ((symbolp type-spec) type-spec)))
         (info (and elem (symbolp elem)
                    (or (gethash elem *crisp-types*)
                        (let ((cc (find-symbol (symbol-name elem) :crisp.compiler)))
                          (and cc (gethash cc *crisp-types*)))))))
    (and info (case (crisp-type-category info)
                ((:signed-int :unsigned-int) :integer)
                (:float :float)))))

(defun %195-place-elem-category (place ctx)
  "Endeavour 195.  :INTEGER / :FLOAT for the element of PLACE ((~ SYM ...)), from the kernel's
   parameter types or, for scratch, the element type named by SYM's make-scratch-* binding in the
   flat ANF.  NIL when it cannot tell."
  (let ((sym (%ad-replay-place-sym place)))
    (when sym
      (let ((param (assoc sym *195-ad-param-types*)))
        (if param
            (%195-elem-category-of-type (cdr param))
            (let ((binding (find-if (lambda (b)
                                      (and (consp b) (eq (first b) sym) (consp (second b))
                                           (symbolp (first (second b)))
                                           (eql 0 (search "MAKE-SCRATCH-" (symbol-name (first (second b)))))))
                                    (getf ctx :flat-anf))))
              (and binding (%195-elem-category-of-type (second (second binding))))))))))

(defun %195-vjp-atomic-load (form ctx)
  "Backward rule for atomic-load (endeavour 195, D-195-7): refuse, for EVERY element type.

   An atomic load exists to read a value that some other thread -- or an earlier statement of this
   one -- published.  Neither reaches the backward pass.  Cross-thread dataflow has no adjoint path
   at all.  And the backward kernel is a separate launch that replays the forward's BINDINGS but not
   its STATEMENTS, so a replayed atomic-load reads whatever the memory holds by then, not what the
   forward saw.  That holds for an integer flag too, whose value can steer the float computation."
  (declare (ignore ctx))
  (log:debug "195 VJP atomic-load: refused (~s)" form)
  (error "atomic-load is not differentiable.  It reads a value that another thread, or an earlier statement, published, and neither is visible to the backward pass: cross-thread dataflow has no adjoint path, and the backward kernel is a separate launch that replays the forward's bindings but not its statements, so a re-executed atomic-load would read whatever the memory holds by then.  That is true of an integer flag as well -- its value can steer the float computation.  Crisp refuses rather than differentiate against a value it cannot reproduce.  If this kernel is genuinely forward-only, mark it SKIP-WITH[--differentiate]."))

(defun %195-vjp-atomic-store (form ctx)
  "Backward rule for atomic-store! (endeavour 195, D-195-7).  An INTEGER element: inert -- there is no
   derivative to carry, just as for atomic-inc!.  Anything else: refuse.  A float atomic-store! exists
   to hand a value to another thread, and that cross-thread dataflow is invisible to the backward walk;
   differentiating it as a plain set! would be a silently wrong gradient for whoever reads it."
  (let ((category (%195-place-elem-category (second form) ctx)))
    (log:debug "195 VJP atomic-store! into ~s: element ~s" (second form) category)
    (if (eq category :integer)
        :inert
        (error "atomic-store! of a ~a element is not differentiable.  A floating-point atomic store exists to hand a value to another thread, and that cross-thread dataflow is invisible to the backward pass -- differentiating it as a plain set! would give whoever reads it a silently wrong gradient.  (An integer atomic-store! is accepted: it carries no derivative.)  If this kernel is genuinely forward-only, mark it SKIP-WITH[--differentiate]."
               (if (eq category :float) "floating-point" "non-integer")))))

(eval-when (:load-toplevel :execute)
  (register-vjp "ATOMIC-LOAD"   (function %195-vjp-atomic-load))
  (register-vjp "ATOMIC-STORE!" (function %195-vjp-atomic-store)))

;;; Endeavour 200: an arrival sync differentiates.  sync-arrive / sync-wait stay whole through ANF (their
;;; accessors expand to a PROGN the walk cannot differentiate) and their backward rules swap roles.

(defun %200-vjp-sync-wait (form ctx)
  "Backward rule for sync-wait (endeavour 200).  An arrival sync orders the work BEFORE every arrive
   ahead of the work AFTER every wait.  The adjoints flow the other way, so in the backward the roles
   swap: at the mirror of its wait a thread SIGNALS that the adjoints of its after-wait work are
   published, and at the mirror of its arrive it WAITS for every thread's signal before running the
   adjoints of its before-arrive work.  The walk runs in reverse, so this wait's mirror is an arrive.
   Both forms are refused under divergent control, so the arriving and the waiting threads are the same
   set and the forward's count still applies.  The backward kernel replays the forward's bindings but
   not its statements, so the replayed handle is a fresh, zeroed counter."
  (declare (ignore ctx))
  (log:debug "200 VJP sync-wait ~s -> sync-arrive" (second form))
  `(sync-arrive ,(second form)))

(defun %200-vjp-sync-arrive (form ctx)
  "Backward rule for sync-arrive (endeavour 200): the mirror of an arrive is a wait -- see
   %200-vjp-sync-wait."
  (declare (ignore ctx))
  (log:debug "200 VJP sync-arrive ~s -> sync-wait" (second form))
  `(sync-wait ,(second form)))

(eval-when (:load-toplevel :execute)
  (register-vjp "SYNC-WAIT"   (function %200-vjp-sync-wait))
  (register-vjp "SYNC-ARRIVE" (function %200-vjp-sync-arrive)))

(defun %200-vjp-construct-struct (form ctx)
  "Backward rule for %construct-struct (endeavour 200): building an ARRIVAL-SYNC-HANDLE is gradient-inert.
   The handle is a scheduling object -- an integer counter cell and an integer count -- exactly as a
   barrier is.  Walked as a struct, its counter CELL was given a scalar adjoint 0.0 that shadowed the
   cell's paired scratch adjoint ('No matching function overload found for ~ with argument types
   (FLOAT)').  Every other struct DECLINES, so the walk's own constructor clauses run unchanged."
  (declare (ignore ctx))
  (when (and (symbolp (second form)) (string-equal (symbol-name (second form)) "ARRIVAL-SYNC-HANDLE"))
    (log:debug "200 VJP %construct-struct arrival-sync-handle: inert")
    :inert))

(eval-when (:load-toplevel :execute)
  (register-vjp "%CONSTRUCT-STRUCT" (function %200-vjp-construct-struct)))

;;; Endeavour 201: ordered-workgroup-id is inert; look-back-scan is inert for an integer VALUE, and its
;;; phase-1 backward rule refuses a float one by name (a scan in the opposite tile order is phase 2).

(defun %201-vjp-ordered-workgroup-id (form ctx)
  "Backward rule for ordered-workgroup-id (endeavour 201): an integer ticket carries no gradient.  The
   backward kernel replays the binding and so takes its own tickets from its own counter."
  (declare (ignore ctx))
  (log:debug "201 VJP ~s: inert" form)
  :inert)

(defun %201-vjp-look-back-scan (form ctx)
  "Backward rule for look-back-scan (endeavour 201, phase 1).  The walk sees forms, not types, so it emits
   (%look-back-scan-integer-only VALUE): a no-op for an integer VALUE (an integer scan is inert), a
   compile error naming the gap for a float one (its adjoint, a scan in the opposite tile order, is
   phase 2)."
  (declare (ignore ctx))
  (log:debug "201 VJP ~s: integer-only check on ~s" form (second form))
  `(%look-back-scan-integer-only ,(second form)))

(eval-when (:load-toplevel :execute)
  (register-vjp "ORDERED-WORKGROUP-ID" (function %201-vjp-ordered-workgroup-id))
  (register-vjp "LOOK-BACK-SCAN"       (function %201-vjp-look-back-scan)))

;;;; ----------------------------------------------------------------------
;;;; Endeavour 224 -- complex numbers (folded from the overlay, 2026-12-16)
;;;; See tests/spec/224-complex/complex.md.
;;;; ----------------------------------------------------------------------

(defun %224-struct-template-p (head)
  "Endeavour 224: T when HEAD names a with-template-type DEF-STRUCT template (not a record, not a
   function template).  Looked up by symbol, then by name, as %instantiate-template-if-needed does."
  (when (and head (symbolp head))
    (let ((templates (or (gethash head *template-registry*)
                         (block scan
                           (maphash (lambda (k v)
                                      (when (and (symbolp k)
                                                 (string-equal (symbol-name k) (symbol-name head)))
                                        (return-from scan v)))
                                    *template-registry*)
                           nil))))
      (some (lambda (td)
              (let ((body (template-data-body td)))
                (and (consp body) (symbolp (car body))
                     (string-equal (symbol-name (car body)) "DEF-STRUCT"))))
            templates))))

(defun %224-ensure-struct-instance (type)
  "Endeavour 224 (O1): when TYPE is an instance (NAME P ...) of a def-struct template, returns its
   registered instance symbol (e.g. COMPLEX_FLOAT), instantiating the template first when no use
   or gen- has done so yet.  NIL when TYPE is anything else."
  (when (and (consp type) (%224-struct-template-p (first type)))
    (or (%224-struct-instance-symbol type)
        (progn
          (log:info "224: instantiating ~s on demand for the backward kernel" type)
          (valid-parameterized-type-p type)
          (or (%224-struct-instance-symbol type)
              (error 'crisp-compiler-error
                     :message (format nil "The template struct instance ~(~s~) could not be instantiated for differentiation -- instantiate it at top level first, e.g. (gen-~(~a~) ~{~(~a~)~^ ~})"
                                      type (first type) (rest type))))))))

(defun %224-ensure-shadow-struct (struct-sym)
  "Endeavour 224 (O1): makes sure STRUCT-SYM's shadow struct STRUCT-SYM_ADJ exists.  Top-level
   def-structs get theirs from %inject-shadow-struct-forms; a template instance never passes
   through there, so its (def-struct S_ADJ ...) is generated from the registered members and
   compiled (into the module when there is one, as template instantiation does).  Returns the
   shadow symbol."
  (let ((shadow (%shadow-type-name-for struct-sym)))
    (unless (gethash shadow *crisp-structs*)
      (let* ((def (gethash struct-sym *crisp-structs*))
             (form `(def-struct ,struct-sym
                      ,@(mapcar #'copy-list (crisp-struct-definition-members def))))
             (shadow-form (%generate-shadow-def-struct-form form)))
        (log:info "224: shadow struct for instance ~s: ~s" struct-sym shadow-form)
        (if (and *compiler-session* (compiler-session-module *compiler-session*))
            (compile-toplevel-form shadow-form nil
                                   *current-module*
                                   *current-builder*
                                   *current-di-builder*
                                   *current-di-compile-unit*
                                   *current-location-map*)
            (eval shadow-form))))
    shadow))

(defun %224-canonicalize-instance-types (type)
  "Endeavour 224 (O1, O2): TYPE with every def-struct template instance replaced by its instance
   symbol -- (complex float) -> COMPLEX_FLOAT, (soa-vector (complex float) :global :compact) ->
   (soa-vector COMPLEX_FLOAT :global :compact) -- each instantiated and given its shadow on
   demand.  Records (tensor, cell, soa-vector, ...) stay lists; only their arguments are walked.
   The mangled names are the same either way, so the types are the same types."
  (if (atom type)
      type
      (let ((sym (%224-ensure-struct-instance type)))
        (if sym
            (progn (%224-ensure-shadow-struct sym) sym)
            (mapcar #'%224-canonicalize-instance-types type)))))

(defun %224-cell-of-struct-p (type-spec)
  "Endeavour 224: T when TYPE-SPEC is a cell whose element is a struct (a symbol or an instance)."
  (let ((canon (ignore-errors (canonicalize-type-specifier type-spec))))
    (and (consp canon) (symbolp (first canon)) (first canon)
         (string-equal (symbol-name (first canon)) "CELL")
         (let ((e (second canon)))
           (and e (%crisp-struct-type-p (if (consp e) (or (%224-struct-instance-symbol e) e) e)))))))

(defun %224-aos-member-accessor-p (acc struct)
  "Endeavour 224: T when ACC is m~ for a member m of STRUCT."
  (and acc (symbolp acc)
       (let ((aname (symbol-name acc)))
         (and (> (length aname) 1)
              (cl:char= (cl:char aname (1- (length aname))) #\~)
              (%soa-find-member struct (make-symbol (subseq aname 0 (1- (length aname)))))
              t))))

(defun %224-inline-aos-member-reads (form aos-params)
  "Endeavour 224: FORM with every (m~ (~ AV i)) -- AV a key of AOS-PARAMS (alist AV -> struct), m a
   member, one index -- rewritten to the member access (m~ AV i).  The same value (222 D3, 224); in
   the backward pass it is a member read or place, never a whole struct element."
  (cl:cond
    ((atom form) form)
    ((and (symbolp (car form)) (car form)
          (consp (cdr form)) (null (cddr form))
          (consp (second form))
          (let ((inner (second form)))
            (and (symbolp (car inner)) (car inner) (string= (symbol-name (car inner)) "~")
                 (consp (cdr inner)) (symbolp (second inner)) (assoc (second inner) aos-params)
                 (consp (cddr inner)) (null (cdddr inner))
                 (%224-aos-member-accessor-p (car form) (cdr (assoc (second inner) aos-params))))))
     (let ((inner (second form)))
       (log:debug "224: (~s (~~ ~s ~s)) -> (~s ~s ~s)" (car form) (second inner) (third inner)
                  (car form) (second inner) (third inner))
       (list (car form) (second inner) (%224-inline-aos-member-reads (third inner) aos-params))))
    ((null (cdr (last form)))
     (mapcar (lambda (f) (%224-inline-aos-member-reads f aos-params)) form))
    (t form)))

(defun %224-canonicalize-member-views-core (body params types)
  "Endeavour 223: the backward pass's BODY with soa member VIEWS turned back into member accesses.
   222 D3 defines (m~ sv i) as (~ (m~ sv) i); this is the inverse, in the AD path only:
       (let ((ws (w~ sv))) .. (~ ws i) ..)   ->   .. (w~ sv i) ..
   so a view read is a member read (gap 2a: atomic-add! into (w~ sv_GRAD i)) and a view write into
   a soa &out is a member write (gap 2b).  Before this the read reached %handle-tilde-backward as a
   plain symbol, fell to a SCALAR ws_ADJ, and the gradient was silently ZERO (223/04).
   PARAMS / TYPES: every kernel parameter (inputs AND outputs) and its type.
   Conservative: a view symbol is rewritten only if it is the car of exactly ONE cons in BODY (its
   binding -- so never rebound, never a loop variable), is never set!, and its soa-vector is never
   rebound.  Anything else is left alone (and logged).  The ws binding itself stays: the stride
   macros' expansions still use it for the extent.
   Endeavour 224: the src %223-canonicalize-soa-member-views, renamed (wrapped below), with the
   member views of a vector of structs (AoS) parameter rewritten too."
  (let ((soa-params (loop for p in params
                          for ty in types
                          for parts = (and p (symbolp p) (or (%soa-vector-parts ty) (%224-aos-parts ty)))
                          when parts collect (cons p (first parts)))))
    (if (null soa-params)
        body
        (let ((alias-ht (make-hash-table :test 'eq)))
          (dolist (c (%223-soa-view-candidates body soa-params))
            (destructuring-bind (sym acc sv) c
              (cl:cond
                ((/= 1 (%223-count-car sym body))
                 (log:debug "223: view ~s = (~s ~s) is bound or used as a car more than once -- not rewritten" sym acc sv))
                ((%223-set!-target-p sym body)
                 (log:debug "223: view ~s = (~s ~s) is set! -- not rewritten" sym acc sv))
                ((/= 0 (%223-count-car sv body))
                 (log:debug "223: view ~s = (~s ~s): ~s is rebound -- not rewritten" sym acc sv sv))
                (t
                 (log:debug "223: soa member view ~s = (~s ~s): (~~ ~s i) -> (~s ~s i)" sym acc sv sym acc sv)
                 (setf (gethash sym alias-ht) (list acc sv))))))
          (if (zerop (hash-table-count alias-ht))
              body
              (mapcar (lambda (f) (%223-rewrite-view-accesses f alias-ht)) body))))))

(defun %224-aos-adjoint-type (type-spec)
  "Endeavour 224: the gradient type of a vector / tensor of structs TYPE-SPEC: the same shape with
   the element S replaced by its shadow S_ADJ (made on demand for a template instance), instantiated
   through valid-parameterized-type-p -- into the module -- before any marshall can register it
   without IR.  A vector of a shadow already is its own adjoint type."
  (let* ((s (first (%224-aos-parts type-spec)))
         (form (if (consp type-spec) type-spec (unmangle-template-struct-name type-spec)))
         (canon (canonicalize-type-specifier form))
         (name (symbol-name s)))
    (if (and (> (length name) 4) (string-equal "_ADJ" (subseq name (- (length name) 4))))
        type-spec
        (let ((result (list* (first canon) (%224-ensure-shadow-struct s) (cddr canon))))
          (unless (valid-parameterized-type-p result)
            (error 'crisp-compiler-error
                   :message (format nil "cannot instantiate the gradient type ~(~s~) of ~(~s~)" result type-spec)))
          (log:debug "224: AoS adjoint type ~s -> ~s (instantiated)" type-spec result)
          result))))

(defun %224-shadow-leaf-adjs (entry)
  "Endeavour 224: the leaf field-adjoint symbols of a *struct-kernel-param-shadows* ENTRY -- (SHADOW
   . FIELD-ALIST) or a bare FIELD-ALIST, each field (NAME . ADJ-SYM) or (NAME . NESTED-ALIST) --
   flattened in declaration order, as a companion returns a struct argument's deltas."
  (let ((alist (if (and (consp entry) (symbolp (car entry))) (cdr entry) entry))
        (out nil))
    (labels ((walk (al)
               (dolist (field al)
                 (let ((info (cdr field)))
                   (cl:cond
                     ((and info (symbolp info)) (push info out))
                     ((%nested-field-info-p info) (walk info))
                     (t nil))))))
      (walk alist))
    (nreverse out)))

(defun %224-refuse-whole-struct-element-access (body params types)
  "Endeavour 224: refuses BODY (the backward pass's, after the member canonicalizations) when it
   still accesses a WHOLE struct element of a vector / tensor or a cell of structs, (~ p ...).  A
   struct element has one adjoint per member, and the walk would give it one scalar -- the members'
   adjoints summed and stored into the first member, a wrong gradient with no diagnostic (a cell
   of a struct did exactly that).  Returns BODY.
   Nothing is refused when the kernel has no inputs (*224-backward-inputs* NIL): then no gradient
   can come out wrong.  (Supersedes the copies above.)"
  (let* ((any-inputs (or (not (listp *224-backward-inputs*)) *224-backward-inputs*))
         (aos (loop for p in params for ty in types
                    when (and any-inputs p (symbolp p) (%224-aos-parts ty)) collect p))
         (cells (loop for p in params for ty in types
                      when (and any-inputs p (symbolp p) (%224-cell-of-struct-p ty)) collect p)))
    (when (or aos cells)
      (labels ((walk (x)
                 (when (consp x)
                   (when (and (symbolp (car x)) (car x) (string= (symbol-name (car x)) "~")
                              (consp (cdr x)) (symbolp (second x)))
                     (cl:cond
                       ((member (second x) aos)
                        (error 'crisp-compiler-error
                               :message (format nil "Cannot differentiate ~(~s~): it reads or writes a whole struct element of ~(~a~).  Under --differentiate an element of a vector of structs is used member by member: (m~~ ~(~a~) i) reads a member and is a set! place, and an element copy (let ((z (~~ ~(~a~) i))) ..) may be used only as (m~~ z)"
                                                x (second x) (second x) (second x))))
                       ((member (second x) cells)
                        (error 'crisp-compiler-error
                               :message (format nil "Cannot differentiate ~(~s~): ~(~a~) is a cell of a struct, and A|D does not differentiate a cell of a struct yet -- pass the struct by value, or use a vector of structs with (m~~ v i)"
                                                x (second x))))))
                   (loop for y on x while (consp y) do (walk (car y))))))
        (walk body))
      (log:debug "224: no whole struct element access left over (AoS ~s, cells ~s)" aos cells))
    body))

(defvar *224-sc-aos* nil
  "Endeavour 224 scalarizer: alist AoS parameter -> its struct instance symbol.")

(defvar *224-sc-default-t* nil
  "Endeavour 224 scalarizer: the element type T shared by the kernel's template-instance struct
   parameters, when there is exactly one -- for inlining a body whose T no argument decides (a
   make-complex of locals).  NIL otherwise.")

(defvar *224-sc-counter* 0 "Endeavour 224 scalarizer: fresh-name counter.")

(defvar *224-sc-unknown-family* :unknown
  "Endeavour 224 scalarizer: the family of a struct operand whose instance is not known.  The
   kernel's struct family is used when its parameters have exactly one (see %224-scalarize-struct-values).")

(defun %224-sc-name= (sym name)
  "Endeavour 224 scalarizer: T when SYM is a symbol named NAME (package-blind, as Crisp is)."
  (and sym (symbolp sym) (string-equal (symbol-name sym) name)))

(defun %224-sc-fresh (base)
  "Endeavour 224 scalarizer: a fresh symbol for BASE (a renamed parameter or a member scalar), named
   BASE%224%N -- a name no source can spell, so it cannot capture or be captured.  Interned in
   crisp-language, because the walk interns <name>_ADJ in a symbol's own package."
  (intern (format nil "~a%224%~d" (if (symbolp base) (symbol-name base) base) (incf *224-sc-counter*))
          :crisp-language))

(defun %224-sc-members (instance-or-head)
  "Endeavour 224 scalarizer: the member name symbols of a struct -- an instance symbol
   (COMPLEX_FLOAT), a plain struct, or a struct TEMPLATE head (COMPLEX: from its def-struct)."
  (let ((def (and (symbolp instance-or-head) (find-struct-definition-by-name instance-or-head))))
    (cl:cond
      (def (mapcar #'first (crisp-struct-definition-members def)))
      ((%224-struct-template-p instance-or-head)
       (let ((td (find-if (lambda (td) (let ((b (template-data-body td)))
                                          (and (consp b) (%224-sc-name= (car b) "DEF-STRUCT"))))
                          (gethash instance-or-head *template-registry*))))
         (and td (loop for m in (cddr (template-data-body td))
                       when (and (consp m) (symbolp (first m))) collect (first m)))))
      (t nil))))

(defun %224-sc-family (instance)
  "Endeavour 224 scalarizer: the family (template head, or the plain struct) of a struct INSTANCE."
  (let ((u (and instance (ignore-errors (unmangle-template-struct-name instance)))))
    (if (and (consp u) (symbolp (first u)) (%224-struct-template-p (first u))) (first u) instance)))

(defun %224-sc-accessor (member)
  "Endeavour 224 scalarizer: the accessor m~ of MEMBER (in MEMBER's package, where it is defined)."
  (%soa-accessor-symbol member))

(defun %224-sc-template-fn (f)
  "Endeavour 224 scalarizer: the template-data of F when F names a def-function TEMPLATE.  The first
   one: a user's with-template-type is registered again by the second compile pass, and the copies
   are the same definition."
  (when (and f (symbolp f))
    (find-if (lambda (td) (let ((b (template-data-body td)))
                            (and (consp b) (%224-sc-name= (car b) "DEF-FUNCTION"))))
             (gethash f *template-registry*))))

(defun %224-sc-fn-signature (td)
  "Endeavour 224 scalarizer: (values PARAM-TYPES RETURN-TYPE) of a def-function template TD, from
   its (declare #'(types.. => ret))."
  (let* ((body (cdddr (template-data-body td)))
         (d (find-if (lambda (f) (and (consp f) (%224-sc-name= (car f) "DECLARE"))) body))
         (spec (and d (second d)))
         (inner (and (consp spec) (member (car spec) '(function cl:function)) (second spec)))
         (arrow (and (listp inner) (position-if (lambda (x) (%224-sc-name= x "=>")) inner))))
    (if arrow
        (values (subseq inner 0 arrow) (nth (1+ arrow) inner))
        (values nil nil))))

(defun %224-sc-type-struct (type)
  "Endeavour 224 scalarizer: when TYPE (a declared param / return type, possibly with template
   params) is a struct, (values FAMILY-OR-INSTANCE MEMBERS); else NIL."
  (cl:cond
    ((and (consp type) (symbolp (first type)) (%224-struct-template-p (first type)))
     (values (first type) (%224-sc-members (first type))))
    ((and type (symbolp type) (%crisp-struct-type-p type))
     (values type (%224-sc-members type)))
    (t nil)))

(defun %224-sc-operator-fn (op nargs struct-flags)
  "Endeavour 224 scalarizer: for an operator / math function OP with NARGS operands whose struct-
   ness is STRUCT-FLAGS (a family or NIL per operand), the S-<word> function symbol, as the forward
   dispatch (%224-try-struct-operator) picks it; NIL when OP is not one or no operand is a struct."
  (let ((word (cdr (assoc (symbol-name op) *224-struct-operator-words* :test #'string=)))
        (family (find-if #'identity struct-flags)))
    (when (and word family (<= nargs 2))
      (let ((kinds (mapcar (lambda (f) (if f :struct :scalar)) struct-flags))
            (word (if (and (= nargs 1) (string= (symbol-name op) "-")) "NEG" word)))
        (nth-value 0 (%224-struct-operator-function family word kinds))))))

(defun %224-sc-kind (e env)
  "Endeavour 224 scalarizer: when expression E is struct-valued, (values MEMBERS INSTANCE) --
   INSTANCE the struct instance symbol when known (it decides T when inlining); else NIL.
   ENV: alist var -> (:members INSTANCE . ((m . sym)..)) or (:param INSTANCE).
   (BUG 208: a make-S of a template with literal members, and a template call whose T its
   arguments decide, now give their instance -- %208-sc-make-instance, %208-sc-bind-tparams.)"
  (cl:cond
    ((and e (symbolp e))
     (let ((b (cdr (assoc e env))))
       (when b (values (if (eq (first b) :members) (mapcar #'car (cddr b)) (%224-sc-members (second b)))
                       (second b)))))
    ((atom e) nil)
    ((not (symbolp (car e))) nil)
    ;; (~ av i) of an AoS parameter
    ((and (%224-sc-name= (car e) "~") (= (length e) 3) (symbolp (second e)) (assoc (second e) *224-sc-aos*))
     (let ((s (cdr (assoc (second e) *224-sc-aos*)))) (values (%224-sc-members s) s)))
    ;; (make-S :m v ..)
    ((and (> (length (symbol-name (car e))) 5) (string-equal "MAKE-" (subseq (symbol-name (car e)) 0 5)))
     (let* ((sname (subseq (symbol-name (car e)) 5))
            (s (or (find-symbol sname (symbol-package (car e))) (find-symbol sname :crisp-language))))
       (when (and s (or (%224-struct-template-p s) (%crisp-struct-type-p s)))
         (values (%224-sc-members s)
                 (if (%224-struct-template-p s) (%208-sc-make-instance s e) s)))))
    ((%224-sc-name= (car e) "IF")
     (multiple-value-bind (m s) (%224-sc-kind (third e) env)
       (if m (values m s) (%224-sc-kind (fourth e) env))))
    ((%224-sc-name= (car e) "LET")
     (%224-sc-kind (car (last e)) (%224-sc-let-env (second e) env)))
    ((not (eq (%224-sc-fold e) e)) (%224-sc-kind (%224-sc-fold e) env))
    (t
     ;; an operator on a struct, or a template function returning one
     (let* ((args (rest e))
            (kinds (mapcar (lambda (a) (multiple-value-list (%224-sc-kind a env))) args))
            (fams (mapcar (lambda (k) (and (first k) (or (and (second k) (%224-sc-family (second k))) :struct)))
                          kinds))
            (opfn (and (assoc (symbol-name (car e)) *224-struct-operator-words* :test #'string=)
                       (some #'identity fams)
                       (car e)))
            (fn (if opfn (%224-sc-operator-fn-for e kinds) (car e)))
            (td (and fn (%224-sc-template-fn fn))))
       (when td
         (multiple-value-bind (ptypes ret) (%224-sc-fn-signature td)
           (declare (ignore ptypes))
           (multiple-value-bind (fam members) (%224-sc-type-struct ret)
             (declare (ignore fam))
             (when members
               (values members
                       (or (second (find-if #'first kinds))
                           (%208-sc-instance ret (%208-sc-bind-tparams td args env))))))))))))

(defun %224-sc-operator-fn-for (e kinds)
  "Endeavour 224 scalarizer: the S-<word> function of operator form E whose operand KINDS are
   (MEMBERS INSTANCE) lists (NIL for a scalar operand)."
  (let ((fams (mapcar (lambda (k) (and (first k)
                                       (or (and (second k) (%224-sc-family (second k)))
                                           *224-sc-unknown-family*)))
                      kinds)))
    (and (notany (lambda (f) (eq f :unknown)) fams)
         (%224-sc-operator-fn (car e) (length (rest e)) fams))))

(defun %224-sc-let-env (bindings env)
  "Endeavour 224 scalarizer: ENV extended by LET BINDINGS -- each struct-valued 2-element binding
   as (:members INSTANCE . ((m . fresh)..)), the rest shadowed out (a scalar name hides a struct).
   (BUG 208: a multiple-value binding (n1 .. nk e) of a call returning struct values gives each
   struct name its own entry, %208-sc-value-kinds; its scalar names shadow.)"
  (dolist (b bindings env)
    (cl:cond
      ((and (consp b) (symbolp (first b)) (consp (cdr b)) (null (cddr b)))
       (multiple-value-bind (members inst) (%224-sc-kind (second b) env)
         (setf env (acons (first b)
                          (and members (list* :members inst
                                              (mapcar (lambda (m) (cons m (%224-sc-fresh (format nil "~a.~a" (first b) m))))
                                                      members)))
                          env))))
      ((%208-sc-multi-binding-p b)
       (let ((vk (%208-sc-value-kinds (car (last b)) env)))
         (loop for name in (butlast b)
               for k from 0
               for kind = (nth k vk)
               do (setf env (acons name
                                   (and kind (list* :members (second kind)
                                                    (mapcar (lambda (m) (cons m (%224-sc-fresh (format nil "~a.~a" name m))))
                                                            (first kind))))
                                   env))))))))

(defun %224-sc-fold (e)
  "Endeavour 224 scalarizer: an arithmetic operator form with more than two operands folded left,
   (+ a b c) -> (+ (+ a b) c), as the forward dispatch folds it; any other form unchanged."
  (if (and (consp e) (symbolp (car e))
           (member (symbol-name (car e)) '("+" "-" "*" "/") :test #'string=)
           (> (length (rest e)) 2))
      (%224-sc-fold `(,(car e) (,(car e) ,(second e) ,(third e)) ,@(cdddr e)))
      e))

(defun %224-sc-give-up (why &rest args)
  "Endeavour 224 scalarizer: abandon scalarization (the body is left unchanged)."
  (log:debug "224 scalarizer gives up: ~?" why args)
  (throw '%224-sc-give-up nil))

(defun %224-sc-inline (f args env)
  "Endeavour 224 scalarizer: (f args..) with F a def-function template, as a LET binding fresh
   parameters to ARGS around F's body -- template params T bound to the struct arguments' element
   type (or the kernel's, *224-sc-default-t*).  ARGS are not scalarized here; the LET is.
   (BUG 208: T is decided by %208-sc-bind-tparams, which also reads literal arguments.)"
  (let* ((td (%224-sc-template-fn f))
         (form (template-data-body td))
         (params (third form))
         (body (remove-if (lambda (x) (and (consp x) (%224-sc-name= (car x) "DECLARE"))) (cdddr form)))
         (tparams (template-data-parameters td))
         (tbind nil))
    (unless (= (length params) (length args))
      (%224-sc-give-up "~a takes ~d arguments, called with ~d" f (length params) (length args)))
    (setf tbind (%208-sc-bind-tparams td args env))
    (dolist (tp tparams)
      (unless (assoc tp tbind)
        (let ((d *224-sc-default-t*))
          (if d (push (cons tp d) tbind)
              (when (%223-tree-mentions-p tp body)
                (%224-sc-give-up "cannot tell ~a's ~a" f tp))))))
    (let* ((fresh (mapcar #'%224-sc-fresh params))
           (renamed (sublis (append (mapcar #'cons params fresh) tbind) body)))
      (log:debug "224 scalarizer: inline (~a ..) T=~s" f tbind)
      `(let ,(mapcar #'list fresh args) ,@renamed))))

(defun %224-sc-proj (e m env)
  "Endeavour 224 scalarizer: a scalar expression for member M of the struct-valued expression E."
  (cl:cond
    ((symbolp e)
     (let ((b (cdr (assoc e env))))
       (cl:cond
         ((eq (first b) :members)
          (or (cdr (assoc (symbol-name m) (cddr b) :key #'symbol-name :test #'string-equal))
              (%224-sc-give-up "no member ~a in ~a" m e)))
         ((eq (first b) :param) (list (%224-sc-accessor m) e))
         (t (%224-sc-give-up "~a is not a struct here" e)))))
    ((%224-sc-name= (car e) "~")
     (list (%224-sc-accessor m) (second e) (%224-sc-scal (third e) env)))
    ((%224-sc-name= (car e) "IF")
     `(,(car e) ,(%224-sc-scal (second e) env) ,(%224-sc-proj (third e) m env) ,(%224-sc-proj (fourth e) m env)))
    ((%224-sc-name= (car e) "LET")
     (let* ((env2 (%224-sc-let-env (second e) env)))
       `(,(car e) ,(%224-sc-bindings (second e) env env2)
         ,@(mapcar (lambda (f) (%224-sc-scal f env2)) (butlast (cddr e)))
         ,(%224-sc-proj (car (last e)) m env2))))
    ((and (> (length (symbol-name (car e))) 5) (string-equal "MAKE-" (subseq (symbol-name (car e)) 0 5)))
     (let ((v (loop for (k v) on (rest e) by #'cddr
                    when (and (keywordp k) (string-equal (symbol-name k) (symbol-name m))) return (list v))))
       (unless v (%224-sc-give-up "(~a ..) gives no :~a" (car e) m))
       (%224-sc-scal (first v) env)))
    ((not (eq (%224-sc-fold e) e)) (%224-sc-proj (%224-sc-fold e) m env))
    (t
     (let* ((kinds (mapcar (lambda (a) (multiple-value-list (%224-sc-kind a env))) (rest e)))
            (fn (if (assoc (symbol-name (car e)) *224-struct-operator-words* :test #'string=)
                    (%224-sc-operator-fn-for e kinds)
                    (car e))))
       (unless (and fn (%224-sc-template-fn fn))
         (%224-sc-give-up "cannot inline (~a ..)" (car e)))
       (%224-sc-proj (%224-sc-inline fn (rest e) env) m env)))))

(defun %224-sc-bindings (bindings env env2)
  "Endeavour 224 scalarizer: LET BINDINGS rewritten -- a struct-valued (v e) becomes one binding per
   member, (v.m (proj e m)), in member order; the rest are scalarized.  ENV is before the LET, ENV2
   after (%224-sc-let-env, whose fresh member names are used).  Crisp's LET is sequential, so each
   binding sees the ones before it: the projection of binding k uses the env up to k.
   (BUG 208: a multiple-value binding (n1 .. nk e) whose E returns a struct value, or takes one,
   becomes one binding per value -- per member for a struct value -- each projecting E
   (%208-sc-proj-nth); E is inlined once per binding.  Before, the whole binding was scalarized as
   if it were a call to n1.)"
  (let ((out nil) (cur env))
    (dolist (b bindings (nreverse out))
      (cl:cond
        ((and (consp b) (symbolp (first b)) (consp (cdr b)) (null (cddr b)))
         (let ((entry (assoc (first b) env2)))
           (if (and entry (eq (second entry) :members))
               (dolist (ms (cdddr entry))
                 (push (list (cdr ms) (%224-sc-proj (second b) (car ms) cur)) out))
               (push (list (first b) (%224-sc-scal (second b) cur)) out))
           (setf cur (cons entry cur))))
        ((%208-sc-multi-binding-p b)
         (let* ((names (butlast b))
                (e (car (last b)))
                (entries (mapcar (lambda (n) (assoc n env2)) names)))
           (if (or (some (lambda (en) (eq (second en) :members)) entries)
                   (and (consp e) (some (lambda (a) (%224-sc-kind a cur)) (rest e))))
               (progn
                 (log:debug "208 scalarizer: multiple-value binding ~s projected per value" names)
                 (loop for n in names
                       for en in entries
                       for k from 0
                       do (if (and en (eq (second en) :members))
                              (dolist (ms (cdddr en))
                                (push (list (cdr ms) (%208-sc-proj-nth e k (car ms) cur)) out))
                              (push (list n (%208-sc-proj-nth e k nil cur)) out))))
               (push (append names (list (%224-sc-scal e cur))) out))
           (dolist (en entries) (setf cur (cons en cur)))))
        (t (push (%224-sc-scal b cur) out))))))

(defun %224-scalarize-struct-values (body params types)
  "Endeavour 224 (D5): the backward pass's BODY with every struct value scalarized (see the section
   comment), or BODY unchanged when nothing in it is a struct value or something cannot be
   scalarized.  PARAMS / TYPES: the kernel's parameters and their (canonicalized) types; a by-value
   struct parameter stays whole (the shadow machinery owns it) and is read with (m~ z).
   (BUG 208: it also runs when no parameter is a struct but the body builds struct values --
   make-complex, (twiddle f) -- and their families join the parameters' for an operand of unknown
   instance, %208-sc-body-families.)"
  (let* ((*224-sc-aos* (loop for p in params for ty in types
                             for parts = (and p (symbolp p) (%224-aos-parts ty))
                             when parts collect (cons p (first parts))))
         (struct-params (loop for p in params for ty in types
                              when (and p (symbolp p) (symbolp ty) (%crisp-struct-type-p ty))
                                collect (cons p (list :param ty))))
         (instances (append (mapcar #'cdr *224-sc-aos*) (mapcar #'third struct-params)))
         (ts (remove-duplicates
              (loop for inst in instances
                    for u = (ignore-errors (unmangle-template-struct-name inst))
                    when (and (consp u) (%224-struct-template-p (first u)) (second u))
                      collect (second u))))
         (*224-sc-default-t* (and (= (length ts) 1) (first ts)))
         (body-families (%208-sc-body-families body))
         (families (remove-duplicates (append (mapcar #'%224-sc-family instances) body-families)))
         (*224-sc-unknown-family* (if (= (length families) 1) (first families) :unknown))
         (*224-sc-counter* 0))
    (when body-families
      (log:debug "208 scalarizer: body builds ~s; families ~s" body-families families))
    (if (and (null instances) (null body-families))
        body
        (let ((result (catch '%224-sc-give-up
                        (list (mapcar (lambda (f) (%224-sc-scal f struct-params)) body)))))
          (if result
              (progn (log:info "224: struct values scalarized for the backward pass") (first result))
              (progn
                (when (null instances)
                  (log:info "208: the body's struct values ~s could not be scalarized (debug log: why)" body-families))
                body))))))

(defun %224-sc-scal (form env)
  "Endeavour 224 scalarizer: FORM with its struct values scalarized (see the section comment).
   (Supersedes the copy above: the member of (m~ x) is named in m~'s own package -- an uninterned
   one made (m~ z) on a by-value struct parameter intern its accessor in package NIL.)"
  (cl:cond
    ((atom form)
     (when (and form (symbolp form) (eq (second (assoc form env)) :members))
       (%224-sc-give-up "struct ~a used whole" form))
     form)
    ((not (symbolp (car form))) (mapcar (lambda (f) (%224-sc-scal f env)) form))
    ((member (symbol-name (car form)) '("QUOTE" "DECLARE" "FUNCTION") :test #'string-equal) form)
    ;; (m~ x) on a struct value -> its member
    ((and (= (length form) 2)
          (let ((n (symbol-name (car form)))) (and (> (length n) 1) (cl:char= (cl:char n (1- (length n))) #\~)))
          (%224-sc-kind (second form) env))
     (%224-sc-proj (second form)
                   (intern (string-right-trim "~" (symbol-name (car form))) (symbol-package (car form)))
                   env))
    ((%224-sc-name= (car form) "LET")
     (let ((env2 (%224-sc-let-env (second form) env)))
       `(,(car form) ,(%224-sc-bindings (second form) env env2)
         ,@(mapcar (lambda (f) (%224-sc-scal f env2)) (cddr form)))))
    ;; (set! (~ av i) struct) -> one set! per member
    ((and (%224-sc-name= (car form) "SET!") (consp (second form))
          (%224-sc-name= (car (second form)) "~") (symbolp (second (second form)))
          (assoc (second (second form)) *224-sc-aos*))
     (let* ((place (second form))
            (members (%224-sc-members (cdr (assoc (second place) *224-sc-aos*)))))
       `(progn ,@(mapcar (lambda (m) `(set! (,(%224-sc-accessor m) ,(second place) ,(%224-sc-scal (third place) env))
                                            ,(%224-sc-proj (third form) m env)))
                         members))))
    ;; a call on a struct value that returns a scalar: inline it
    ((and (some (lambda (a) (%224-sc-kind a env)) (rest form))
          (not (eq (%224-sc-fold form) form)))
     (%224-sc-scal (%224-sc-fold form) env))
    ((and (some (lambda (a) (%224-sc-kind a env)) (rest form))
          (not (%224-sc-name= (car form) "SET!")))
     (let* ((kinds (mapcar (lambda (a) (multiple-value-list (%224-sc-kind a env))) (rest form)))
            (fn (if (assoc (symbol-name (car form)) *224-struct-operator-words* :test #'string=)
                    (%224-sc-operator-fn-for form kinds)
                    (car form))))
       (unless (and fn (%224-sc-template-fn fn))
         (%224-sc-give-up "a struct is passed to (~a ..), which cannot be inlined" (car form)))
       (%224-sc-scal (%224-sc-inline fn (rest form) env) env)))
    (t (cons (car form) (mapcar (lambda (f) (%224-sc-scal f env)) (rest form))))))

;;;; ----------------------------------------------------------------------
;;;; Endeavour 225 -- in-kernel FFT (folded from the overlay, 2026-12-19)
;;;; See tests/spec/225-fft/fft.md.
;;;; ----------------------------------------------------------------------

(defun %225-scratch-struct-name (type)
  "Endeavour 225 (BUGs 203, 204): the def-struct symbol a scratch tile of element TYPE holds -- TYPE
   itself when it names a struct, or the instance struct (COMPLEX_FLOAT) of a template instance
   such as (complex float), instantiated on demand (BUG 206) -- or NIL when TYPE is not a struct
   (float, ulong, :match-workgroup-size, ...)."
  (cl:cond
    ((and (symbolp type) type (not (keywordp type))
          (ignore-errors (find-struct-definition-by-name type)))
     type)
    ((and (consp type) (symbolp (first type))
          (ignore-errors (%template-struct-type-spec-p type)))
     (%225-ensure-template-struct-instantiated type)
     (let ((m (ignore-errors (mangle-template-struct-name (first type) (rest type)))))
       (and m (ignore-errors (find-struct-definition-by-name m)) m)))
    (t nil)))

(defun %225-fft-vjp (form ctx)
  "Endeavour 225 (D3): the VJP of (%225-fft-planar! RE IM :inverse INV :norm NORM) -- the same planar
   transform on the adjoint vectors RE_ADJ / IM_ADJ, with :inverse flipped and the scale kept: a
   transform s F (F the DFT matrix) has the backward s F^H, and F^H is the inverse transform without
   its 1/N.  So :backward <-> :forward swap (fft! :backward, scale 1, goes back by the unnormalized
   inverse, ifft! :forward), and :ortho / :none stay.  Linear: no primal value is needed.  The
   transform's own entry and exit barriers order it against the adjoint scatters around it."
  (declare (ignore ctx))
  (destructuring-bind (op re im &key inverse (norm :backward)) form
    (let ((adj (lambda (s) (intern (format nil "~A_ADJ" (symbol-name s)) (symbol-package s))))
          (bnorm (ecase norm (:backward :forward) (:forward :backward) (:ortho :ortho) (:none :none))))
      (log:debug "225: VJP of ~:[fft~;ifft~] ~(~a~) -> ~:[fft~;ifft~] ~(~a~) on ~a_ADJ / ~a_ADJ"
                 inverse norm (not inverse) bnorm re im)
      (list op (funcall adj re) (funcall adj im) :inverse (not inverse) :norm bnorm))))

(register-vjp "%225-FFT-PLANAR!" '%225-fft-vjp)

(defun %225-plan-top-level-replay (flat-anf backward)
  "Endeavour 225 (BUG 209): the statements of the TOP-LEVEL sequence FLAT-ANF to re-run in the primal
   replay -- those that fill a scratch tile which a top-level binding reads, whose value BACKWARD uses,
   and which has no recoverable global source (Endeavour 149's test, at the top level).  The slice
   and its safety check are 149's (%ad-replay-slice, %ad-replay-check-safe).  Returns an alist
   ((B1 B2 ...) . STATEMENT): the top-level binding symbols before STATEMENT, nearest first.
   BUG 212: also plans the top-level statements that set!s a scalar a later statement reads
   (%bug212-plan-top-level-statement-replay), in the same format.
   BUG 213: 'uses' is closed over later top-level bindings (%bug213-used-binding-names)."
  (append
  (let* ((binding-p (lambda (f) (and (consp f) (= (length f) 2) (symbolp (car f)) (car f)
                                     (not (member (symbol-name (car f)) '("FFT!" "IFFT!" "SET!")
                                                  :test #'string=)))))
         (used (%bug213-used-binding-names (remove-if-not binding-p flat-anf) backward))
         (tiles (remove-duplicates
                 (loop for f in flat-anf
                       for v = (and (funcall binding-p f) (second f))
                       when (and v (%ad-tile-read-p v)
                                 *ad-scratch-syms* (gethash (second v) *ad-scratch-syms*)
                                 (null (assoc (second v) *ad-tile-src-map*))
                                 (member (first f) used))
                         collect (second v))))
         (slice (and tiles (%ad-replay-slice flat-anf tiles))))
    (when slice
      (%ad-replay-check-safe slice tiles)
      (log:debug "225 (BUG 209): top-level primal replay of ~d statement(s) to refill ~a" (length slice) tiles)
      (loop for stmt in slice
            for pos = (position stmt flat-anf :test #'eq)
            collect (cons (loop for k from (1- pos) downto 0
                                for f = (nth k flat-anf)
                                when (funcall binding-p f) collect (car f))
                          stmt))))
   (%bug212-plan-top-level-statement-replay flat-anf)))

(defun %208-sc-literal-type (e)
  "BUG 208 scalarizer: the Crisp type of literal E -- an unsuffixed float FLOAT, an integer INT, a
   suffixed literal (1.0d, 5ul ..) its suffix's type -- or NIL when E is not a literal."
  (cl:cond
    ((floatp e) 'float)
    ((integerp e) 'int)
    ((and e (symbolp e) (not (keywordp e)) (digit-char-p (cl:char (symbol-name e) 0)))
     (let ((lit (ignore-errors (%try-parse-typed-literal e nil))))
       (and lit (semantic-literal-p lit) (semantic-literal-value-type lit))))
    ((and (consp e) (symbolp (car e)) (string= (symbol-name (car e)) "-") (= (length e) 2))
     (%208-sc-literal-type (second e)))
    (t nil)))

(defun %208-sc-fn-return-types (td)
  "BUG 208 scalarizer: every return type of def-function template TD, from its
   (declare #'(types.. => r1 r2 ..)); NIL when it declares none."
  (let* ((body (cdddr (template-data-body td)))
         (d (find-if (lambda (f) (and (consp f) (%224-sc-name= (car f) "DECLARE"))) body))
         (spec (and d (second d)))
         (inner (and (consp spec) (member (car spec) '(function cl:function)) (second spec)))
         (arrow (and (listp inner) (position-if (lambda (x) (%224-sc-name= x "=>")) inner))))
    (and arrow (subseq inner (1+ arrow)))))

(defun %208-sc-bind-tparams (td args env)
  "BUG 208 scalarizer: an alist template parameter -> type for a call of def-function template TD
   on ARGS.  A struct argument of known instance decides the parameters of its declared type
   ((complex T) against COMPLEX_FLOAT: T = float).  A parameter no such argument decides is taken
   from literal arguments when EVERY argument whose declared type mentions it is a literal of one
   type -- (twiddle 0.25): T = float, the instance the forward pass builds.  A non-literal operand
   would decide it in the forward pass (a literal takes the type of the operand it meets), so then
   it stays unbound."
  (let ((tparams (template-data-parameters td))
        (tbind nil))
    (multiple-value-bind (ptypes) (%224-sc-fn-signature td)
      (loop for pt in ptypes
            for a in args
            do (multiple-value-bind (m inst) (%224-sc-kind a env)
                 (when (and m inst (consp pt))
                   (let ((u (ignore-errors (unmangle-template-struct-name inst))))
                     (when (consp u)
                       (loop for p in (rest pt) for v in (rest u)
                             when (and (symbolp p) (member p tparams) (not (assoc p tbind)))
                               do (push (cons p v) tbind)))))))
      (dolist (tp tparams)
        (unless (assoc tp tbind)
          (let* ((uses (loop for pt in ptypes for a in args
                             when (%223-tree-mentions-p tp pt) collect (cons pt a)))
                 (lits (mapcar (lambda (u) (and (eq (car u) tp) (%208-sc-literal-type (cdr u)))) uses)))
            (when (and uses (every #'identity lits) (null (cdr (remove-duplicates lits))))
              (push (cons tp (first lits)) tbind))))))
    (log:debug "208 scalarizer: template parameters of ~a from ~s: ~s" (template-data-name td) args tbind)
    tbind))

(defun %208-sc-instance (type tbind)
  "BUG 208 scalarizer: the struct instance symbol of declared TYPE ((complex T)) once TBIND binds
   its template parameters (COMPLEX_FLOAT), instantiated on demand; NIL when TYPE is not a struct
   template instance or a parameter is unbound."
  (when (and (consp type) (symbolp (first type)) (%224-struct-template-p (first type))
             ;; every parameter bound: an unbound T must not instantiate COMPLEX_T
             (every (lambda (p) (assoc p tbind)) (rest type)))
    (let* ((concrete (sublis tbind type))
           (inst (ignore-errors (%224-canonicalize-instance-types concrete))))
      (and inst (symbolp inst) (%crisp-struct-type-p inst) inst))))

(defun %208-sc-make-instance (s e)
  "BUG 208 scalarizer: the instance of (make-S :m v ..) E for a ONE-parameter struct template S when
   every member value is a literal of one type ((make-complex :real 1.0 :imag 2.0): COMPLEX_FLOAT);
   else NIL (a non-literal member decides T in the forward pass)."
  (let* ((tds (gethash s *template-registry*))
         (td (find-if (lambda (td) (let ((b (template-data-body td)))
                                     (and (consp b) (%224-sc-name= (car b) "DEF-STRUCT"))))
                      tds))
         (vals (loop for (k v) on (rest e) by #'cddr when (keywordp k) collect v))
         (types (mapcar #'%208-sc-literal-type vals)))
    (when (and td (= (length (template-data-parameters td)) 1) vals
               (every #'identity types) (null (cdr (remove-duplicates types))))
      (%208-sc-instance (list s (first (template-data-parameters td)))
                        (list (cons (first (template-data-parameters td)) (first types)))))))

(defun %208-sc-value-kinds (e env)
  "BUG 208 scalarizer: for a call E of a template function (or struct operator) returning SEVERAL
   values, one entry per value -- (MEMBERS INSTANCE) for a struct value, NIL for a scalar; NIL when E
   is not such a call."
  (when (and (consp e) (symbolp (car e)))
    (let* ((kinds (mapcar (lambda (a) (multiple-value-list (%224-sc-kind a env))) (rest e)))
           (fn (if (and (assoc (symbol-name (car e)) *224-struct-operator-words* :test #'string=)
                        (some #'first kinds))
                   (%224-sc-operator-fn-for e kinds)
                   (car e)))
           (td (and fn (%224-sc-template-fn fn)))
           (rets (and td (%208-sc-fn-return-types td))))
      (when (cdr rets)
        (let ((tbind (%208-sc-bind-tparams td (rest e) env)))
          (mapcar (lambda (r)
                    (multiple-value-bind (fam members) (%224-sc-type-struct r)
                      (declare (ignore fam))
                      (and members (list members (%208-sc-instance r tbind)))))
                  rets))))))

(defun %208-sc-multi-binding-p (b)
  "BUG 208 scalarizer: T when LET binding B binds several names to one expression (n1 .. nk e)."
  (and (consp b) (consp (cdr b)) (consp (cddr b))
       (every #'symbolp (butlast b))))

(defun %208-sc-proj-nth (e k m env)
  "BUG 208 scalarizer: a scalar expression for value K of multiple-value expression E -- member M of
   it when M is non-NIL (a struct value), the value itself when M is NIL.  E is a (return ..), a LET
   or IF around one, or a template function / struct operator call, inlined."
  (cl:cond
    ((and (consp e) (%224-sc-name= (car e) "RETURN"))
     (let ((v (nth (1+ k) e)))
       (unless (cdr e) (%224-sc-give-up "(return) has no value ~d" k))
       (if m (%224-sc-proj v m env) (%224-sc-scal v env))))
    ((and (consp e) (%224-sc-name= (car e) "LET"))
     (let ((env2 (%224-sc-let-env (second e) env)))
       `(,(car e) ,(%224-sc-bindings (second e) env env2)
         ,@(mapcar (lambda (f) (%224-sc-scal f env2)) (butlast (cddr e)))
         ,(%208-sc-proj-nth (car (last e)) k m env2))))
    ((and (consp e) (%224-sc-name= (car e) "IF"))
     `(,(car e) ,(%224-sc-scal (second e) env) ,(%208-sc-proj-nth (third e) k m env)
       ,(%208-sc-proj-nth (fourth e) k m env)))
    ((and (consp e) (symbolp (car e)))
     (let* ((kinds (mapcar (lambda (a) (multiple-value-list (%224-sc-kind a env))) (rest e)))
            (fn (if (and (assoc (symbol-name (car e)) *224-struct-operator-words* :test #'string=)
                         (some #'first kinds))
                    (%224-sc-operator-fn-for e kinds)
                    (car e))))
       (unless (and fn (%224-sc-template-fn fn))
         (%224-sc-give-up "cannot inline (~a ..) for its value ~d" (car e) k))
       (%208-sc-proj-nth (%224-sc-inline fn (rest e) env) k m env)))
    (t (%224-sc-give-up "value ~d of ~s" k e))))

(defun %208-sc-body-families (body)
  "BUG 208 scalarizer: the struct families BODY builds values of -- S for each (make-S ..) of a
   struct or struct template, and the family of every struct a called def-function template
   returns.  The scalarizer runs when this is non-empty, and an operand of unknown instance takes
   the family when there is exactly one."
  (let ((fams nil))
    (labels ((walk (x)
               (when (and (consp x) (symbolp (car x)))
                 (let ((n (symbol-name (car x))))
                   (cl:cond
                     ((member n '("QUOTE" "DECLARE" "FUNCTION") :test #'string-equal)
                      (return-from walk nil))
                     ((and (> (length n) 5) (string-equal "MAKE-" (subseq n 0 5)))
                      (let ((s (or (find-symbol (subseq n 5) (symbol-package (car x)))
                                   (find-symbol (subseq n 5) :crisp-language))))
                        (when (and s (or (%224-struct-template-p s) (%crisp-struct-type-p s)))
                          (pushnew s fams))))
                     (t
                      (let ((td (%224-sc-template-fn (car x))))
                        (when td
                          (dolist (r (%208-sc-fn-return-types td))
                            (let ((f (%224-sc-type-struct r)))
                              (when f (pushnew (if (consp r) (first r) f) fams))))))))))
               (when (consp x)
                 (loop for y on x while (consp y) do (walk (car y))))))
      (walk body))
    fams))

;;;; ----------------------------------------------------------------------
;;;; Endeavour 226 -- working FNO (folded from the overlay, 2026-12-20)
;;;; See tests/spec/226-working-FNO/working-FNO.md.
;;;; ----------------------------------------------------------------------

(defvar *bug212-replay-vars* nil
  "BUG 212.  The version symbols %bug212-version-scalar-writes minted for a variable that a COMPOUND
   statement (a loop or a conditional) set!s and a later statement reads.  Each was bound to the
   variable's value just before that statement, so the backward must RE-RUN the statement (sliced to
   its scalar computation) right after the binding for the version to hold its post-statement value
   -- see %bug212-scope-statement-replay (nested scopes) and %bug212-plan-top-level-statement-replay (the
   kernel's top-level sequence).  Reset by %bug212-version-scalar-writes for each backward kernel.")

(defvar *bug212-version-counter* 0
  "BUG 212.  Counter for the NAME%Rn version symbols %bug212-version-scalar-writes mints; reset per
   backward kernel so the generated names are deterministic.")

(defun %bug212-name= (sym name)
  "BUG 212.  T when SYM is a symbol whose name is NAME (the AD walk sees :crisp-language symbols)."
  (and sym (symbolp sym) (string-equal (symbol-name sym) name)))

(defun %bug212-car-safe (x)
  "BUG 212.  (car X) when X is a cons, else NIL."
  (and (consp x) (car x)))

(defun %bug212-head (form)
  "BUG 212.  The upper-case operator name of FORM, or NIL when FORM is not a call on a symbol."
  (and (consp form) (car form) (symbolp (car form)) (string-upcase (symbol-name (car form)))))

(defun %bug212-conditional-head-p (form)
  "BUG 212.  T when FORM is a conditional statement: if / when / unless / cond, with or without +."
  (member (%bug212-head form) '("IF" "IF+" "WHEN" "WHEN+" "UNLESS" "UNLESS+" "COND" "COND+")
          :test #'string=))

(defun %bug212-compound-p (form)
  "BUG 212.  T when FORM is a statement that holds other statements: a counted loop, a
   conditional, a progn or a let."
  (or (and (consp form) (%dotimes-family-head-p (car form)))
      (%bug212-conditional-head-p form)
      (member (%bug212-head form) '("PROGN" "LET") :test #'string=)))

(defun %bug212-mentions-p (form sym)
  "BUG 212.  T when SYM occurs anywhere in FORM (a cheap over-approximation of 'reads SYM')."
  (cond ((eq form sym) t)
        ((consp form) (or (%bug212-mentions-p (car form) sym) (%bug212-mentions-p (cdr form) sym)))
        (t nil)))

(defun %bug212-bound-within (form)
  "BUG 212.  The symbols FORM binds anywhere inside it: let binding names and counted-loop
   variables.  A set! of one of these is local to FORM."
  (let ((acc nil))
    (labels ((walk (f)
               (when (consp f)
                 (cond
                   ((string= (or (%bug212-head f) "") "LET")
                    (dolist (b (second f))
                      (cond ((and (consp b) (symbolp (car b))) (pushnew (car b) acc))
                            ((and b (symbolp b)) (pushnew b acc))))
                    (mapc #'walk (cddr f)))
                   ((%dotimes-family-head-p (car f))
                    (when (and (consp (second f)) (symbolp (car (second f))))
                      (pushnew (car (second f)) acc))
                    (mapc #'walk (cddr f)))
                   (t (loop for sub = f then (cdr sub) while (consp sub) do (walk (car sub))))))))
      (walk form))
    acc))

(defun %bug212-set-targets (form)
  "BUG 212.  The symbols FORM assigns with a bare (set! SYM v), at any depth."
  (let ((acc nil))
    (labels ((walk (f)
               (when (consp f)
                 (when (and (%bug212-name= (car f) "SET!") (symbolp (second f)) (second f)
                            (not (keywordp (second f))))
                   (pushnew (second f) acc))
                 (loop for sub = f then (cdr sub) while (consp sub) do (walk (car sub))))))
      (walk form))
    acc))

(defun %bug212-subst (form alist)
  "BUG 212.  FORM with each variable in ALIST ((OLD . NEW) ...) replaced, respecting scope: a let
   binding (sequential -- Crisp's let is) or a counted-loop variable that rebinds OLD hides it from
   the rest of the bindings and the body.  Operator heads are never replaced."
  (cond
    ((null alist) form)
    ((symbolp form) (let ((e (assoc form alist))) (if e (cdr e) form)))
    ((atom form) form)
    ((string= (or (%bug212-head form) "") "LET")
     (let ((al alist) (new-bindings nil))
       (dolist (b (second form))
         (cond ((and (consp b) (symbolp (car b)))
                (push (cons (car b) (mapcar (lambda (x) (%bug212-subst x al)) (cdr b))) new-bindings)
                (setf al (remove (car b) al :key #'car)))
               (t (push b new-bindings))))
       (list* (car form) (nreverse new-bindings)
              (mapcar (lambda (x) (%bug212-subst x al)) (cddr form)))))
    ((and (%dotimes-family-head-p (car form)) (consp (second form)))
     (let* ((binding (second form))
            (var (car binding))
            (al (remove var alist :key #'car)))
       (list* (car form)
              (cons var (mapcar (lambda (x) (%bug212-subst x alist)) (cdr binding)))
              (mapcar (lambda (x) (%bug212-subst x al)) (cddr form)))))
    ((and (symbolp (car form)) (car form))
     (cons (car form) (mapcar (lambda (x) (%bug212-subst x alist)) (cdr form))))
    (t (mapcar (lambda (x) (%bug212-subst x alist)) form))))

(defun %bug212-fresh-version (var)
  "BUG 212.  A fresh version symbol VAR%Rn, interned beside VAR."
  (intern (format nil "~a%R~d" (symbol-name var) (incf *bug212-version-counter*))
          (or (symbol-package var) (find-package :crisp-language))))

(defun %bug212-versionable-p (var env)
  "BUG 212.  T when VAR is a scalar local this pass may version: let-bound (in ENV, an alist
   VAR -> INIT), and not a tile, scratch object or other MAKE-... allocation, nor a loop variable."
  (let ((e (assoc var env)))
    (and e
         (not (eq (cdr e) :loop))
         (let ((h (%bug212-head (cdr e))))
           (not (and h (>= (length h) 5) (string= (subseq h 0 5) "MAKE-")))))))

(defun %bug212-version-scalar-writes (body)
  "BUG 212.  The AD path's pre-ANF pass: versions every scalar set! that BUG 100's top-level
   versioning cannot reach -- inside a loop, a conditional or a nested scope -- whose variable is
   read after it (see %bug212-seq).  Before it, the backward replayed such a variable at its BINDING:
       (let ((s 0.1)) (dotimes (i 4) (set! s (+ s (* (~ w i) (~ v i))))) (set! (~ u j) (* s s)))
   gave d/dv = 2 * 0.1 * w (226/06).  Resets *bug212-replay-vars* and the version counter."
  (setf *bug212-replay-vars* nil
        *bug212-version-counter* 0)
  (let ((new (%bug212-seq body t :all nil)))
    (when *bug212-replay-vars*
      (log:debug "212: statements to replay after ~a" *bug212-replay-vars*))
    new))

(defun %bug212-replay-pure-p (value)
  "BUG 212.  T when the binding VALUE has no side effect: no store, atomic, transform or barrier."
  (and (null (%ad-replay-fill-targets value))
       (null (%bug212-set-targets value))
       (labels ((no-barrier (f) (or (atom f)
                                    (and (not (%ad-replay-barrier-p f))
                                         (every #'no-barrier (remove-if-not #'consp f))))))
         (no-barrier value))))

(defun %bug212-slice (form)
  "BUG 212.  FORM (a forward ANF statement) reduced to what recomputes its SCALAR results: let
   bindings (each must be pure, or the replay refuses), counted loops (with the backward's plain
   head), conditionals (plain heads), progn and bare (set! SYM v).  Everything else -- stores,
   atomics, transforms, barriers, calls made as statements -- is dropped: it cannot change a local
   scalar.  NIL when nothing is left."
  (let ((h (or (%bug212-head form) "")))
    (cond
      ((string= h "LET")
       (dolist (b (second form))
         (when (and (consp b) (cdr b) (not (%bug212-replay-pure-p (car (last b)))))
           (error 'crisp-compiler-error
                  :message (format nil "cannot differentiate: the backward must re-run a statement to recover a value it set!s (BUG 212), but the statement binds ~(~a~) to ~(~s~), which has a side effect, so it cannot be re-run.  Compute that value outside the loop or conditional, or mark the kernel forward-only." (car b) (car (last b)))
                  :source-location nil)))
       (list* (car form) (second form) (remove nil (mapcar #'%bug212-slice (cddr form)))))
      ((%dotimes-family-head-p (%bug212-car-safe form))
       (let ((body (remove nil (mapcar #'%bug212-slice (cddr form)))))
         (when body (list* (%dotimes-backward-head (car form)) (second form) body))))
      ((member h '("IF" "IF+") :test #'string=)
       (let ((a (and (third form) (%bug212-slice (third form))))
             (b (and (cdddr form) (fourth form) (%bug212-slice (fourth form)))))
         (when (or a b)
           (list (intern "IF" (symbol-package (car form))) (second form) a b))))
      ((member h '("WHEN" "WHEN+" "UNLESS" "UNLESS+") :test #'string=)
       (let ((body (remove nil (mapcar #'%bug212-slice (cddr form)))))
         (when body
           (list* (intern (string-right-trim "+" h) (symbol-package (car form))) (second form) body))))
      ((string= h "PROGN")
       (let ((body (remove nil (mapcar #'%bug212-slice (cdr form)))))
         (when body (cons (car form) body))))
      ((and (string= h "SET!") (symbolp (second form)) (second form))
       form)
      (t nil))))

(defun %bug212-replay-check (slice vars)
  "BUG 212.  Refuses a replay SLICE (recomputing VARS) that cannot be re-run in the backward: one
   that reads an &out parameter (the backward is a separate launch) or a hand-filled scratch tile
   (empty in the backward; not replayed for this case yet).  A tile staged by load-tile-at is read
   from its global source instead (%ad-rewrite-primal-tile-read).  Returns the slice to splice."
  (let* ((reads (%ad-replay-read-syms slice))
         (outs (intersection reads *ad-output-syms*))
         (scratch (remove-if-not (lambda (s) (and *ad-scratch-syms* (gethash s *ad-scratch-syms*)
                                                   (null (assoc s *ad-tile-src-map*))))
                                 reads)))
    (when outs
      (error 'crisp-compiler-error
             :message (format nil "cannot differentiate: the backward must re-run the statement that set!s ~{~(~a~)~^, ~} to recover ~:[its~;their~] value (BUG 212), but it reads ~{~(~a~)~^, ~}, an &out parameter, which no longer holds the forward's values in the backward launch.  Read from an input instead, or mark the kernel forward-only."
                              vars (cdr vars) outs)
             :source-location nil))
    (when scratch
      (error 'crisp-compiler-error
             :message (format nil "cannot differentiate yet: the backward must re-run the statement that set!s ~{~(~a~)~^, ~} to recover ~:[its~;their~] value (BUG 212), and it reads the scratch tile ~{~(~a~)~^, ~}, which is not rebuilt for such a replay yet.  Read the values into the variable outside the tile, or mark the kernel forward-only."
                              vars (cdr vars) scratch)
             :source-location nil))
    (labels ((rw (f)
               (cond ((atom f) f)
                     ((string= (or (%bug212-head f) "") "LET")
                      (list* (car f) (%ad-rewrite-primal-bindings (second f)) (mapcar #'rw (cddr f))))
                     (t (mapcar #'rw f)))))
      (rw slice))))

(defun %bug212-replay-for (vars forms)
  "BUG 212.  The first statement of FORMS that set!s one of VARS, sliced and checked for replay
   (%bug212-slice, %bug212-replay-check), or NIL when no statement of FORMS does."
  (let ((stmt (find-if (lambda (f) (and (consp f) (intersection vars (%bug212-set-targets f)))) forms)))
    (when stmt
      (let ((slice (%bug212-slice stmt)))
        (when slice
          (%bug212-replay-check slice (intersection vars (%bug212-set-targets stmt))))))))

(defun %bug212-scope-statement-replay (bindings body)
  "BUG 212.  For a NESTED let whose BINDINGS include versions in *bug212-replay-vars*: the statement of
   its forward BODY that set!s them, sliced, to re-run ahead of the scope's backward body (so every
   reader, all of which follow that statement, sees its result).  A list of forms, or NIL."
  (let ((vars (loop for b in bindings
                    when (and (consp b) (member (car b) *bug212-replay-vars*)) collect (car b))))
    (when vars
      (let ((r (%bug212-replay-for vars body)))
        (when r
          (log:debug "212: nested scope re-runs the statement that set!s ~a" vars)
          (list r))))))

(defun %bug212-plan-top-level-statement-replay (flat-anf)
  "BUG 212.  For the kernel's TOP-LEVEL sequence FLAT-ANF: each version in *bug212-replay-vars* bound
   there gets the first later statement that set!s it, sliced, planned for the primal replay LET in
   *225-top-level-replay*'s format ((B1 B2 ...) . STATEMENT) -- the top-level binding symbols before
   the statement, nearest first -- so %ad-assemble-primal-replay splices it just after them."
  (let ((binding-p (lambda (f) (and (consp f) (= (length f) 2) (symbolp (car f)) (car f)
                                    (not (member (symbol-name (car f)) '("FFT!" "IFFT!" "SET!")
                                                 :test #'string=)))))
        (plan nil))
    (loop for f in flat-anf
          for pos from 0
          when (and (consp f) (= (length f) 2) (member (car f) *bug212-replay-vars*))
            do (let* ((v (car f))
                      (later (nthcdr (1+ pos) flat-anf))
                      (stmt (find-if (lambda (g) (and (consp g) (not (funcall binding-p g))
                                                      (member v (%bug212-set-targets g))))
                                     later)))
                 (when stmt
                   (let* ((spos (position stmt flat-anf :test #'eq))
                          (slice (%bug212-slice stmt))
                          (checked (and slice (%bug212-replay-check slice (list v)))))
                     (when checked
                       (log:debug "212: top-level replay of the statement that set!s ~a" v)
                       (push (cons (loop for k from (1- spos) downto 0
                                         for g = (nth k flat-anf)
                                         when (funcall binding-p g) collect (car g))
                                   checked)
                             plan))))))
    ;; one statement can set! several versions: plan it once
    (nreverse (remove-duplicates plan :key #'cdr :test #'equal))))

(defun %bug212-check-conditional-replay (then-form else-form backward-forms)
  "BUG 212.  A conditional that set!s a replayed version (*bug212-replay-vars*) is re-run before its own
   backward, so inside that backward the version already holds its value AFTER the conditional.  That
   is exact when the branch's derivatives never read the version's primal (s := s + x); when they do
   (s := s * x) the gradient would be silently wrong, so refuse -- BUG 105's rule for loops, applied
   to a conditional."
  (let* ((forms (remove nil (list then-form else-form)))
         (sets (reduce #'union (mapcar #'%bug212-set-targets forms) :initial-value nil))
         (replayed (intersection sets *bug212-replay-vars*)))
    (when replayed
      (let* ((tainted (%ad-loop-carried-tainted forms (set-difference sets replayed)))
             (stale (%ad-stale-primal-reads backward-forms tainted)))
        (log:debug "212: conditional set!s replayed ~a; tainted ~a; backward reads ~a" replayed tainted stale)
        (when stale
          (error 'crisp-compiler-error
                 :message (format nil "Cannot differentiate this conditional: it updates ~{~(~a~)~^, ~} with set!, a later statement reads the result, and the gradient of the update itself depends on the value before it (as in s := s * x).  The backward pass has only the value after the conditional, so the gradient would be wrong.  An update like s := s + x is supported; to use this one, bind the new value to a fresh variable instead of set!-ing it."
                                  (mapcar (lambda (s) (let ((n (symbol-name s))) (subseq n 0 (or (search "%R" n) (length n))))) stale))
                 :source-location nil))))))

(defun %bug212-user-name (sym)
  "BUG 212.  The name the user wrote for SYM: a version symbol V%Rn minted by
   %bug212-version-scalar-writes (or a chain of them) prints as V."
  (let* ((n (symbol-name sym))
         (k (search "%R" n)))
    (if k (subseq n 0 k) n)))

(defun %bug212-interior (form top env)
  "BUG 212.  FORM with every statement sequence INSIDE it versioned (%bug212-seq).  TOP is true while
   FORM is still in the kernel's top-level sequence (which flatten-anf-body flattens and BUG 100
   versions): a let's body stays top-level, a loop's or conditional's body does not.  An atom (a
   section marker such as :epilogue) is returned as it is."
  (let ((h (or (%bug212-head form) "")))
    (cond
      ((atom form) form)               ; a section marker (:epilogue ...) or a bare symbol
      ((string= h "LET")
       (let ((env2 env) (owned nil))
         (dolist (b (second form))
           (when (and (consp b) (symbolp (car b)))
             (push (car b) owned)
             (push (cons (car b) (second b)) env2)))
         (list* (car form) (second form) (%bug212-seq (cddr form) top owned env2))))
      ((and (%dotimes-family-head-p (car form)) (consp (second form)))
       (let ((var (car (second form))))
         (list* (car form) (second form)
                (%bug212-seq (cddr form) nil (list var) (acons var :loop env)))))
      ((member h '("WHEN" "WHEN+" "UNLESS" "UNLESS+") :test #'string=)
       (list* (car form) (second form) (%bug212-seq (cddr form) nil nil env)))
      ((member h '("IF" "IF+") :test #'string=)
       (flet ((branch (b)
                (if (null b)
                    b
                    (let ((s (%bug212-seq (list b) nil nil env)))
                      (if (cdr s) (cons (intern "PROGN" (symbol-package (car form))) s) (car s))))))
         (list* (car form) (second form) (branch (third form))
                (when (cdddr form) (list (branch (fourth form)))))))
      ((member h '("COND" "COND+") :test #'string=)
       (cons (car form)
             (mapcar (lambda (clause)
                       (if (consp clause)
                           (cons (car clause) (%bug212-seq (cdr clause) nil nil env))
                           clause))
                     (cdr form))))
      ((string= h "PROGN")
       (cons (car form) (%bug212-seq (cdr form) top nil env)))
      (t form))))

(defun %bug212-seq (stmts top owned env)
  "BUG 212.  Versions the scalar writes of the statement sequence STMTS that BUG 100 cannot reach.
   A statement that set!s a let-bound scalar V which a LATER statement of STMTS reads becomes
       (set! V e) ; rest           ->  (let ((V%Rn e))  rest[V -> V%Rn]  [(set! V V%Rn)])
       S ; rest   (S compound)     ->  (let ((V%Rn V))  S[V -> V%Rn]  rest[V -> V%Rn]  [(set! V V%Rn)])
   The first is straight-line versioning -- BUG 100's rule, which BUG 100 applies only to the
   kernel's top level (TOP true here: left to it).  The second gives the backward a binding to
   re-run S after: V%Rn is pushed on *bug212-replay-vars*, and the replay hooks re-run S, sliced to
   its scalar computation, right after the binding -- so a reader after S sees S's result, and a
   reader before S still sees V.  The write-back (set! V V%Rn) is emitted when V is not bound by
   the scope that owns STMTS (OWNED): the value must still reach the enclosing scope, or the next
   iteration of an enclosing loop.  ENV is an alist VAR -> INIT of the let-bound variables in scope.
   Nothing is versioned across a section marker (a keyword statement such as :epilogue): wrapping
   the rest of the sequence would move the marker into a different let."
  (let ((out nil))
    (loop for (stmt . rest) on stmts
          do (let* ((s (%bug212-interior stmt top env))
                    ;; a section marker (:epilogue ..) later in the sequence: wrapping the rest in a
                    ;; new let would move it to another scope, so this sequence is left as it is
                    (marker (some #'keywordp rest))
                    (straight (and (not top) (not marker) (%bug212-name= (%bug212-car-safe s) "SET!")
                                   (symbolp (second s)) (second s)
                                   (%bug212-versionable-p (second s) env)
                                   (%bug212-mentions-p rest (second s))))
                    (compound (and (not straight) (not marker)
                                   (%bug212-compound-p s)
                                   (not (and top (string= (%bug212-head s) "LET")))
                                   (let ((local (%bug212-bound-within s)))
                                     (loop for v in (%bug212-set-targets s)
                                           when (and (not (member v local))
                                                     (%bug212-versionable-p v env)
                                                     (%bug212-mentions-p rest v))
                                             collect v)))))
               (when (and marker (%bug212-compound-p s) (%bug212-set-targets s))
                 (log:debug "212: not versioning across a section marker after ~a" (%bug212-head s)))
               (cond
                 (straight
                  (let* ((v (second s))
                         (nv (%bug212-fresh-version v))
                         (rest2 (%bug212-seq (%bug212-subst rest (list (cons v nv))) top
                                          (if (eq owned :all) :all (cons nv owned))
                                          (acons nv (third s) env))))
                    (log:debug "212: versioning the straight-line write of ~a as ~a" v nv)
                    (push `(,(intern "LET" (symbol-package (car s))) ((,nv ,(third s)))
                            ,@rest2
                            ,@(unless (or (eq owned :all) (member v owned))
                                `((,(car s) ,v ,nv))))
                          out)
                    (cl:return)))
                 (compound
                  (let* ((pairs (mapcar (lambda (v) (cons v (%bug212-fresh-version v))) compound))
                         (s2 (%bug212-subst s pairs))
                         (env2 (append (mapcar (lambda (p) (cons (cdr p) (car p))) pairs) env))
                         (rest2 (%bug212-seq (%bug212-subst rest pairs) top
                                          (if (eq owned :all) :all (append (mapcar #'cdr pairs) owned))
                                          env2))
                         (set-sym (find-symbol "SET!" (or (symbol-package (car s)) :crisp-language)))
                         (backs (loop for (v . nv) in pairs
                                      unless (or (eq owned :all) (member v owned))
                                        collect `(,(or set-sym (intern "SET!" :crisp-language)) ,v ,nv))))
                    (dolist (p pairs) (push (cdr p) *bug212-replay-vars*))
                    (log:debug "212: ~a set!s ~a, read after it: versioned as ~a, replayed after the binding"
                               (%bug212-head s) compound (mapcar #'cdr pairs))
                    (push `(,(intern "LET" (or (symbol-package (car s)) :crisp-language))
                            ,(mapcar (lambda (p) (list (cdr p) (car p))) pairs)
                            ,s2 ,@rest2 ,@backs)
                          out)
                    (cl:return)))
                 (t (push s out)))))
    (nreverse out)))

(defun %bug213-used-binding-names (bindings backward)
  "BUG 213.  The names among BINDINGS (two-element (NAME VALUE) forms, in forward order; other forms
   are skipped) whose PRIMAL VALUE the backward needs: those BACKWARD mentions, closed over the later
   bindings that read them.  A tile read (%anf-t-49 (~ tile__real j)) used only through a later
   binding of the same sequence, (sa (+ ... %anf-t-49)), is needed when sa is: the primal replay
   re-evaluates sa from %anf-t-49, so the tile must be refilled.  The old test asked only whether
   BACKWARD mentions %anf-t-49 itself, and it never does -- the replay read an empty tile, silently."
  (let ((needed nil))
    (dolist (b (reverse bindings) needed)
      (when (and (consp b) (= (length b) 2) (symbolp (car b)) (car b))
        (when (or (%vjp-form-mentions-any-p backward (list (car b)))
                  (some (lambda (nb) (%vjp-form-mentions-any-p (second nb) (list (car b)))) needed))
          (push b needed))))
    (let ((names (mapcar #'car needed)))
      (log:debug "213: ~d of ~d binding(s) needed by the backward (closed over later bindings)"
                 (length names) (length bindings))
      names)))

;;;; ===========================================================================================
;;;; Endeavour 228 -- the VJPs of the scans and the segmented reductions (+ only; tests/spec/228-scan/scan.md).
;;;; ===========================================================================================

(defun %228-vjp-scan (form ctx)
  "Endeavour 228.  VJP of scan-warp / scan-workgroup, + only.  For y = inclusive-scan(x),
   x_adj[j] = sum over i >= j of y_adj[i] = T - excl[j], T the total of y_adj and excl its EXCLUSIVE scan;
   for y = exclusive-scan(x), x_adj[j] = sum over i > j of y_adj[i] = T - incl[j].  So the backward is the
   OPPOSITE-mode scan of the adjoint, in place, subtracted from its total.  A :total tot = sum(x) adds
   the sum of tot's adjoints (over the warp / workgroup) to every x_adj, and zeroes tot's adjoint (the
   scan overwrote tot).  The workgroup forms reuse the forward's scratch: the scan ends with a barrier,
   so the reduction after it may write it."
  (let* ((norm (%228-normalize-scan-form form))
         (op (car norm))
         (workgroup-p (string-equal (symbol-name op) "SCAN-WORKGROUP")))
    (destructuring-bind (fn var identity &key mode total local-scratch-vec) (cdr norm)
      (declare (ignore identity))
      (unless (and (consp fn) (symbolp (car fn)) (string-equal (symbol-name (car fn)) "FUNCTION")
                   (symbolp (second fn)) (string= (symbol-name (second fn)) "+"))
        (%228-fail "~(~a~): autodiff is supported only for the + scan.  The adjoint of a sum scan is a sum scan in the opposite direction, exact and needing nothing from the forward pass; a min / max scan would route each adjoint to the lane that supplied the running extreme, which the forward pass does not record, and another binop needs its partial derivatives at every step.  Use #'+, or skip --differentiate for this kernel."
                   op))
      (unless (and var (symbolp var))
        (return-from %228-vjp-scan nil))
      (let* ((local-adj (getf ctx :local-adj))
             (vadj (funcall local-adj var))
             (tadj (and total (funcall local-adj total)))
             (pkg (or (symbol-package op) (find-package :crisp-language)))
             (red (intern (if workgroup-p "REDUCE-WORKGROUP" "REDUCE-WARP") pkg))
             (opposite (if (eq mode :exclusive) :inclusive :exclusive))
             (skeys (when workgroup-p (list :local-scratch-vec local-scratch-vec)))
             (ty (gensym "SCAN-TY"))
             (tb (gensym "SCAN-TB")))
        (log:debug "228 VJP ~a (~s): ~a <- ~s scan of ~a~@[, plus the total's adjoint ~a~]"
                   op mode vadj opposite vadj tadj)
        `(let ((,ty 0.0))
           (,op ,fn ,vadj 0.0 ,opposite :total ,ty ,@skeys)
           (set! ,vadj (- ,ty ,vadj))
           ,@(when total
               `((let ((,tb ,tadj))
                   (,red ,fn ,tb 0.0 ,@skeys)
                   (set! ,vadj (+ ,vadj ,tb))
                   (set! ,tadj 0.0)))))))))

(defun %228-vjp-scan-vec (form ctx)
  "Endeavour 228, step 3 (S4).  VJP of (scan-vec #'+ VEC IDENTITY OUT mode :reverse R), + only.  An
   inclusive scan's out[i] sums x[j] for j <= i (in scan order), so x_adj[j] sums out_adj[i] for i >= j:
   the same-mode scan of OUT_GRAD in the OTHER direction (exclusive likewise, i > j).  Emitted as
     (scan-vec #'+ OUT_GRAD 0.0 VEC_GRAD mode :reverse (not R) :%accumulate t)
   -- added into VEC_GRAD by atomic-add!, as every other read of an input adds its adjoint.  Linear:
   nothing of the forward is needed, so the backward kernel never waits on a forward look-back.
   Refused in place (VEC = OUT: the input's values are gone, and an input may not be written) and for a
   VEC that is not a kernel input or an OUT that is not an output."
  (let ((norm (%228-normalize-scan-vec-form form)))
    (destructuring-bind (op fn vec identity out &key mode reverse %accumulate) norm
      (declare (ignore identity %accumulate))
      (unless (and (consp fn) (symbolp (car fn)) (string-equal (symbol-name (car fn)) "FUNCTION")
                   (symbolp (second fn)) (string= (symbol-name (second fn)) "+"))
        (%228-fail "scan-vec: autodiff is supported only for the + scan.  The adjoint of a sum scan is a sum scan in the opposite direction, exact and needing nothing from the forward pass; a min / max scan would route each adjoint to the element that supplied the running extreme, which the forward pass does not record, and another binop needs its partial derivatives at every step.  Use #'+, or skip --differentiate for this kernel."))
      (let ((inputs (getf ctx :inputs))
            (outputs (getf ctx :outputs)))
        (log:debug "228 VJP scan-vec ~s -> ~s: inputs ~s outputs ~s" vec out inputs outputs)
        (when (eq vec out)
          (%228-fail "scan-vec: an in-place scan (~s into itself) is not differentiable.  Its input values are overwritten, and a kernel's inputs may not be written.  Scan into a separate output vector: (scan-vec #'+ ~s 0.0 out)."
                     vec vec))
        (unless (member out outputs)
          (%228-fail "scan-vec: ~s is not an output of the kernel, so its gradient is unknown.  Under --differentiate scan-vec reads a kernel input and writes a kernel output." out))
        (unless (member vec inputs)
          (log:debug "228 VJP scan-vec: ~s is not a differentiable input -- inert" vec)
          (return-from %228-vjp-scan-vec :inert))
        (let* ((pkg (or (symbol-package vec) (find-package :crisp-language)))
               (grad (lambda (s) (intern (format nil "~A_GRAD" (symbol-name s)) (or (symbol-package s) pkg))))
               (bwd `(,op ,fn ,(funcall grad out) 0.0 ,(funcall grad vec) ,mode
                          :reverse ,(not reverse) :%accumulate t)))
          (log:debug "228 VJP scan-vec: ~s" bwd)
          bwd)))))

(defun %228-vjp-reduce-segments (form ctx)
  "Endeavour 228, step 4 (R5).  VJP of (reduce-segments #'+ VALS OFFSETS IDENTITY OUT :strategy S), +
   only.  out[s] sums vals[j] over segment s, so vals_adj[j] += out_adj[s]: a BROADCAST of OUT_GRAD
   over the same segments, emitted as
     (reduce-segments #'+ OUT_GRAD OFFSETS IDENTITY VALS_GRAD :strategy S :segments K :%broadcast t)
   -- atomic-add! into VALS_GRAD, as every other read of an input adds its adjoint.  Linear: nothing of
   the forward is needed.  Refused for another FN, for an OUT that is not a kernel output, and for
   OFFSETS that are not a kernel input (computed in the kernel: the backward re-reads them but the
   forward's writes are not replayed -- measured, spec 72's first cut got 0 for 1); :inert when VALS
   is not a differentiable input."
  (let ((norm (%228-normalize-reduce-segments-form form)))
    (destructuring-bind (op fn vals offsets identity out &key strategy segments %broadcast) norm
      (declare (ignore %broadcast))
      (unless (and (consp fn) (symbolp (car fn)) (string-equal (symbol-name (car fn)) "FUNCTION")
                   (symbolp (second fn)) (string= (symbol-name (second fn)) "+"))
        (%228-fail "reduce-segments: autodiff is supported only for the + reduction.  The adjoint of a segment sum hands each element its segment's adjoint, exact and needing nothing from the forward pass; a min / max would route the adjoint to the element that supplied the extreme, which the forward pass does not record, and another binop needs its partial derivatives at every step.  Use #'+, or skip --differentiate for this kernel."))
      (let ((inputs (getf ctx :inputs))
            (outputs (getf ctx :outputs)))
        (log:debug "228 VJP reduce-segments ~s -> ~s: inputs ~s outputs ~s" vals out inputs outputs)
        (unless (member out outputs)
          (%228-fail "reduce-segments: ~s is not an output of the kernel, so its gradient is unknown.  Under --differentiate reduce-segments reads a kernel input and writes a kernel output." out))
        (unless (member vals inputs)
          (log:debug "228 VJP reduce-segments: ~s is not a differentiable input -- inert" vals)
          (return-from %228-vjp-reduce-segments :inert))
        (unless (member offsets inputs)
          (%228-fail "reduce-segments: the offsets ~s are not a kernel input, so --differentiate cannot use them.  The backward kernel reads the offsets again, but it does not replay the writes that computed them in the forward pass (workgroup scratch starts empty in every launch), so the gradient would be silently wrong.  Pass the offsets to the kernel as an argument."
                     offsets))
        (let* ((pkg (or (symbol-package vals) (find-package :crisp-language)))
               (grad (lambda (s) (intern (format nil "~A_GRAD" (symbol-name s)) (or (symbol-package s) pkg))))
               (bwd `(,op ,fn ,(funcall grad out) ,offsets ,identity ,(funcall grad vals)
                          :strategy ,strategy :segments ,segments :%broadcast t)))
          (log:debug "228 VJP reduce-segments: ~s" bwd)
          bwd)))))

(defun %228-vjp-offsets-from-flags (form ctx)
  "Endeavour 228, step 5 (F1).  offsets-from-flags reads integer flags and writes integer offsets and a
   count: nothing in it carries a gradient, so it is :inert."
  (declare (ignore ctx))
  (log:debug "228 VJP offsets-from-flags ~s: integer only -- inert" form)
  :inert)

(defun %228-vjp-reduce-segments-by-flags (form ctx)
  "Endeavour 228, step 5 (F2).  VJP of (reduce-segments-by-flags #'+ VALS FLAGS IDENTITY OUT), + only.
   out[k] sums vals[j] over segment k, so vals_adj[j] += out_adj[k]: a BROADCAST of OUT_GRAD over the
   same segments, emitted as
     (reduce-segments-by-flags #'+ OUT_GRAD FLAGS IDENTITY VALS_GRAD :%broadcast t)
   -- the same one pass, counts only, atomic-add! into VALS_GRAD.  Linear: nothing of the forward is
   needed.  Refused for another FN, for an OUT that is not a kernel output, and for FLAGS that are not
   a kernel input (BUG 216: computed in the kernel, the backward re-reads them but the forward's
   writes are not replayed); :inert when VALS is not a differentiable input.  The :count cell is an
   integer and carries no gradient."
  (let ((norm (%228-normalize-reduce-segments-by-flags-form form)))
    (destructuring-bind (op fn vals flags identity out &key count %broadcast) norm
      (declare (ignore count %broadcast))
      (unless (and (consp fn) (symbolp (car fn)) (string-equal (symbol-name (car fn)) "FUNCTION")
                   (symbolp (second fn)) (string= (symbol-name (second fn)) "+"))
        (%228-fail "reduce-segments-by-flags: autodiff is supported only for the + reduction.  The adjoint of a segment sum hands each element its segment's adjoint, exact and needing nothing from the forward pass; a min / max would route the adjoint to the element that supplied the extreme, which the forward pass does not record, and another binop needs its partial derivatives at every step.  Use #'+, or skip --differentiate for this kernel."))
      (let ((inputs (getf ctx :inputs))
            (outputs (getf ctx :outputs)))
        (log:debug "228 VJP reduce-segments-by-flags ~s -> ~s: inputs ~s outputs ~s" vals out inputs outputs)
        (unless (member out outputs)
          (%228-fail "reduce-segments-by-flags: ~s is not an output of the kernel, so its gradient is unknown.  Under --differentiate it reads a kernel input and writes a kernel output." out))
        (unless (member vals inputs)
          (log:debug "228 VJP reduce-segments-by-flags: ~s is not a differentiable input -- inert" vals)
          (return-from %228-vjp-reduce-segments-by-flags :inert))
        (unless (member flags inputs)
          (%228-fail "reduce-segments-by-flags: the flags ~s are not a kernel input, so --differentiate cannot use them.  The backward kernel reads the flags again, but it does not replay the writes that computed them in the forward pass (BUG 216: workgroup scratch starts empty in every launch), so the gradient would be silently wrong.  Pass the flags to the kernel as an argument."
                     flags))
        (let* ((pkg (or (symbol-package vals) (find-package :crisp-language)))
               (grad (lambda (s) (intern (format nil "~A_GRAD" (symbol-name s)) (or (symbol-package s) pkg))))
               (bwd `(,op ,fn ,(funcall grad out) ,flags ,identity ,(funcall grad vals) :%broadcast t)))
          (log:debug "228 VJP reduce-segments-by-flags: ~s" bwd)
          bwd)))))

(eval-when (:load-toplevel :execute)
  (register-vjp "SCAN-WARP"                (function %228-vjp-scan))
  (register-vjp "SCAN-WORKGROUP"           (function %228-vjp-scan))
  (register-vjp "SCAN-VEC"                 (function %228-vjp-scan-vec))
  (register-vjp "REDUCE-SEGMENTS"          (function %228-vjp-reduce-segments))
  (register-vjp "OFFSETS-FROM-FLAGS"       (function %228-vjp-offsets-from-flags))
  (register-vjp "REDUCE-SEGMENTS-BY-FLAGS" (function %228-vjp-reduce-segments-by-flags)))

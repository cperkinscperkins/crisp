;;;; Crisp - Lisp for Developing GPU Kernels
;;;; Copyright (c) 2025 Christopher Perkins
;;;;
;;;; Licensed under the Apache License v2.0 with LLVM Exceptions. See LICENSE file in the project root.
;;;; SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

;; src/types/hierarchy.lisp
(in-package :crisp.compiler)

;;; =========================================================
;;; Type Derivation Hierarchy (DAG)
;;; =========================================================
(defvar *type-derivation-graph* (make-hash-table)
        "Maps type-name (symbol) -> type-node for all types (real and derived).")

;;; Initialization
;;; ==============

(defun initialize-type-hierarchy ()
  "Initializes the type derivation graph.
   User-defined derived types will be added via def-derived-type.
   Built-in numeric types use the existing size-based promotion system -- except BOOL (endeavour 219,
   D-219-3): a bool widens to int / uint / long / ulong (C's rule) and nothing widens to bool, so an
   int passed to a bool parameter is a type error while a comparison passed to an int one is fine."
  (log:info "Initializing type derivation hierarchy")
  (clrhash *type-derivation-graph*)
  (setf (gethash 'bool *type-derivation-graph*)
        (make-type-node :type-name 'bool :original-type nil :base-type 'bool :subst-mode nil
                        :ancestors (list 'int 'uint 'long 'ulong) :descendants nil))
  (log:info "Type derivation graph initialized (bool -> int/uint/long/ulong; the rest by def-derived-type)"))


(defun create-numeric-hierarchy (type-names)
  "Creates a linked hierarchy of numeric types.
   type-names should be ordered from most specific to most general.
   Example: '(char short int long) creates char -> short -> int -> long."
  (unless type-names
    (return-from create-numeric-hierarchy nil))

  (let ((nodes nil))
    ;; Create all nodes first
    (dolist (type-name type-names)
      (let ((node (make-type-node :type-name type-name
                                     :original-type nil ; Real type, not derived
                                     :base-type type-name ; Base is itself
                                     :subst-mode nil
                                     :ancestors nil
                                     :descendants nil)))
        (setf (gethash type-name *type-derivation-graph*) node)
        (push node nodes)
        (log:debug "Created numeric type node: ~a" type-name)))

    (setf nodes (nreverse nodes)) ; Now in order: most specific to most general

    ;; Link them: each node's ancestor is the next node
    ;; char.ancestors = [short], short.ancestors = [int], etc.
    (loop for i from 0 below (1- (length nodes))
          for current-node = (nth i nodes)
          for next-node = (nth (1+ i) nodes)
          do (progn
              ;; Current node can substitute for next node (current is more specific)
              (setf (type-node-ancestors current-node)
                (list (type-node-type-name next-node)))

              ;; Next node has current as descendant
              (push (type-node-type-name current-node)
                    (type-node-descendants next-node))

              (log:debug "Linked ~a -> ~a (ancestor)"
                         (type-node-type-name current-node)
                         (type-node-type-name next-node))))))

;;; Query Functions
;;; ===============

(defun is-substitutable-for? (source-type target-type)
  "Returns T if SOURCE-TYPE can be used where TARGET-TYPE is expected.
   This is the fundamental 'Can I put peg A in hole B?' check.

   Algorithm:
   - If types are equal, return T
   - Walk UP from source through ancestors to find target
   - Handles cycles (from :equal relationships) via visited tracking"
  (cond
    ((eq source-type target-type) t)
    (t (has-ancestor-path? source-type target-type (make-hash-table)))))

;;; ADV-018 (adversarial, 2026-10-12): a c-t-qualified struct value (NAME :k v ...) fits where the
;;; bare, polymorphic NAME is expected (parameters via types-compatible-p, returns via types-assignable-p).
(defun %struct-has-required-ct-member-p (struct-name)
  "T if STRUCT-NAME's struct/record definition has a :c-t member with no default."
  (let ((sd (lookup-struct-definition struct-name)))
    (and sd (some (lambda (m) (and (consp m) (eq (third m) :c-t) (null (fourth m))))
                  (crisp-struct-definition-members sd))
         t)))

(defun %ct-qualified-arg-fits-bare-param-p (arg-type param-type)
  "T when ARG-TYPE is a c-t-qualified struct type (NAME :k v ...) and PARAM-TYPE resolves to
   the bare NAME of a struct with unspecified c-t members."
  (and (consp arg-type) (symbolp (car arg-type)) (symbolp param-type)
       (let ((presolved (resolve-type-alias param-type)))
         (and (symbolp presolved)
              (string= (symbol-name presolved) (symbol-name (car arg-type)))
              (%struct-has-required-ct-member-p presolved)))))

(defun types-assignable-p (source-type target-type)
  "Checks if source-type can be assigned to target-type.
   This is true if:
   1. The types feature exact equivalence (types-equivalent-p)
   2. The source type represents a derived type that is substitutable for the target (is-substitutable-for?)
   3. ADV-018: the source is a c-t-qualified struct (NAME :k v ...) and the target is the bare,
      polymorphic NAME (see %ct-qualified-arg-fits-bare-param-p)"
  (or (types-equivalent-p source-type target-type)
      (%ct-qualified-arg-fits-bare-param-p source-type target-type)
      (and (symbolp source-type)
           (symbolp target-type)
           (is-substitutable-for? source-type target-type))))

(defun has-ancestor-path? (from-type to-type visited)
  "Walk UP through ancestors from FROM-TYPE to find TO-TYPE.
   Returns T if path exists, NIL otherwise.
   VISITED hash table prevents infinite loops (from :equal cycles)."
  ;; Cycle detection
  (when (gethash from-type visited)
    (return-from has-ancestor-path? nil))

  (setf (gethash from-type visited) t)

  ;; Package-agnostic lookup
  (let* ((node-direct (gethash from-type *type-derivation-graph*))
            (node-alt (when (and (not node-direct) (symbolp from-type))
                        (gethash (intern (symbol-name from-type)
                                            (find-package :crisp-language))
                                 *type-derivation-graph*)))
            (node (or node-direct node-alt)))
    (unless node
      (log:debug "Type ~a not found in derivation graph" from-type)
      (return-from has-ancestor-path? nil))

    ;; Check each ancestor
    (dolist (ancestor (type-node-ancestors node))
      (when (or (eq ancestor to-type)
                   (has-ancestor-path? ancestor to-type visited))
        (return-from has-ancestor-path? t))))

  nil)

(defun get-type-base (type-name)
  "Returns the base 'real' type for a given type (derived or real).
   If the type is not in the derivation graph, returns the type itself."
  ;; Handle package mismatches - try both current package and CRISP-LANGUAGE
  (let* ((node-direct (gethash type-name *type-derivation-graph*))
            (node-alt (when (and (not node-direct) (symbolp type-name))
                        (gethash (intern (symbol-name type-name)
                                            (find-package :crisp-language))
                                 *type-derivation-graph*)))
            (node (or node-direct node-alt)))
    (if node
           (type-node-base-type node)
           ;; Not a derived type, return as-is
           type-name)))

(defun get-reachable-types (type-name)
  "Returns a list of all types that TYPE-NAME can substitute for (including itself).
   Uses BFS to walk up the ancestor graph, plus handles :equal relationships.
   Returns types in order from closest to farthest (BFS order)."
  (let ((reachable '())
           (visited (make-hash-table))
           (queue (list type-name)))
    (loop while queue
    do (let ((current (pop queue)))
         (unless (gethash current visited)
           (setf (gethash current visited) t)
           (push current reachable)
           ;; Get node with package-agnostic lookup
           (let* ((node-direct (gethash current *type-derivation-graph*))
                     (node-alt (when (and (not node-direct) (symbolp current))
                                 (gethash (intern (symbol-name current)
                                                  (find-package :crisp-language))
                                          *type-derivation-graph*)))
                     (node (or node-direct node-alt)))
             (when node
               ;; Add ancestors to queue
               (dolist (ancestor (type-node-ancestors node))
                 (push ancestor queue))
               ;; For :equal relationships, also add descendants
               ;; (since equal types can substitute for each other)
               (when (eq (type-node-subst-mode node) :equal)
                 (dolist (desc (type-node-descendants node))
                   (push desc queue))))))))
    (nreverse reachable)))

(defun find-common-promoted-type (type-a type-b)
  "Finds the best common type for promotion in binary operations.
   Returns the closest common type that both can substitute for.

   Algorithm:
   1. Calculate all types type-a can reach (substitute for)
   2. Calculate all types type-b can reach
   3. Find intersection
   4. Return the first common type in type-a's reachable list (closest to type-a)

   Returns NIL if no common type exists."
  (let* ((reachable-a (get-reachable-types type-a))
            (reachable-b (get-reachable-types type-b))
            ;; Find common types
            (common (intersection reachable-a reachable-b :test #'eq)))
    (cond
      ((null common) nil) ; No common type - incompatible
      ;; Return the first common type in reachable-a's order
      ;; (this is the closest to type-a in the hierarchy)
      (t (dolist (type reachable-a nil)
           (when (member type common :test #'eq)
             (cl:return type)))))))



(defun resolve-dominance (type-a type-b)
  "Determines which type dominates in arithmetic operations.
   Returns the dominant type, or NIL if the types cannot mix.

   Brand-instance rules are applied BEFORE substitutability so that a brand
   instance always wins over the plain type it descends from:
   - Same type: return it.
   - Both instances of the SAME brand (different vars): cannot mix -> NIL.
   - One brand instance, one non-brand: brand instance dominates.
   - Neither is a brand instance: standard substitutability /
     find-common-promoted-type."
  (cond
    ((eq type-a type-b) type-a)

    (t
     (let ((brand-a (and (boundp '*brand-instance-types*)
                            (gethash type-a *brand-instance-types*)))
              (brand-b (and (boundp '*brand-instance-types*)
                            (gethash type-b *brand-instance-types*))))
       (cond
         ;; Both brand instances of the SAME brand -> cannot mix
         ((and brand-a brand-b (eq brand-a brand-b))
          (log:debug "resolve-dominance: blocking cross-instance mix of ~a and ~a (both brand ~a)"
                     type-a type-b brand-a)
          nil)

         ;; A is a brand instance, B is not -> A dominates unconditionally
         ((and brand-a (not brand-b))
          (log:debug "resolve-dominance: brand instance ~a dominates non-brand ~a"
                     type-a type-b)
          type-a)

         ;; B is a brand instance, A is not -> B dominates unconditionally
         ((and brand-b (not brand-a))
          (log:debug "resolve-dominance: brand instance ~a dominates non-brand ~a"
                     type-b type-a)
          type-b)

         ;; Neither is a brand instance -> standard type rules
         ((is-substitutable-for? type-a type-b)
          (log:debug "resolve-dominance: ~a substitutable for ~a -> ~a dominates"
                     type-a type-b type-b)
          type-b)
         ((is-substitutable-for? type-b type-a)
          (log:debug "resolve-dominance: ~a substitutable for ~a -> ~a dominates"
                     type-b type-a type-a)
          type-a)
         (t
          (log:debug "resolve-dominance: find-common-promoted-type ~a ~a"
                     type-a type-b)
          (find-common-promoted-type type-a type-b)))))))

;;; Derived Type Registration
;;; =========================

(defun compute-base-type (original-type-name)
  "Walks the original-type chain to find the root 'real' type.
   Returns the base type name, or NIL if not found."
  (let ((node (gethash original-type-name *type-derivation-graph*)))
    (if node
           (if (type-node-original-type node)
                  ;; Has an original, keep walking
                  (compute-base-type (type-node-original-type node))
                  ;; No original-type means this IS the base
                  original-type-name)
           ;; Not in graph yet - could be a struct or other type
           ;; For now, assume it's a base type
           original-type-name)))

(defun %validate-derived-type-registration (new-type-name original-type-name subst-mode)
  "Checks if new-type-name is already registered identically (returns :already-registered),
   otherwise performs collisions & presence checks, raising an error if anything is invalid."
  (let ((existing-node (gethash new-type-name *type-derivation-graph*)))
    (when existing-node
      ;; If it exists, check if it's identical
      (if (and (eq (type-node-type-name existing-node) new-type-name)
               (eq (type-node-original-type existing-node) original-type-name)
               (eq (type-node-subst-mode existing-node) subst-mode))
          (progn
            (log:info "Type ~a already registered with identical definition. Skipping re-registration." new-type-name)
            (return-from %validate-derived-type-registration :already-registered))
          ;; Different definition -> Error!
          (error "Cannot define derived type ~a: type already exists with DIFFERENT definition (Original: ~a, New: ~a)."
                 new-type-name (type-node-original-type existing-node) original-type-name))))

  ;; Validate new type name does not collide with existing NON-DERIVED types
  (when (or (gethash new-type-name *crisp-types*)
            (gethash new-type-name *crisp-structs*)
            (gethash new-type-name *crisp-enums*)
            (and (boundp '*crisp-type-aliases*)
                 (gethash new-type-name *crisp-type-aliases*)))
    (error "Cannot define derived type ~a: name collides with existing type/struct/enum." new-type-name))

  ;; Validate original type exists (in derivation graph, types, structs, or aliases)
  (unless (or (gethash original-type-name *type-derivation-graph*)
              (gethash original-type-name *crisp-types*)
              (gethash original-type-name *crisp-structs*)
              (and (boundp '*crisp-type-aliases*)
                   (gethash original-type-name *crisp-type-aliases*)))
    (error "Cannot derive type ~a from ~a: original type does not exist (single-pass semantics violation)"
           new-type-name original-type-name))

  ;; Validate subst-mode
  (unless (member subst-mode '(:no :equal :descendant :ancestor))
    (error "Invalid subst-mode ~a for derived type ~a. Must be :no, :equal, :descendant, or :ancestor"
           subst-mode new-type-name))
  t)

(defun %update-derived-type-relationships (new-node new-type-name original-type-name subst-mode)
  "Updates ancestor/descendant relationships in *type-derivation-graph* based on subst-mode."
  (cond
    ;; Case 1: :descendant - new type is more specific than original
    ((eq subst-mode :descendant)
     (setf (type-node-ancestors new-node) (list original-type-name))
     ;; Update original's descendants
     (let ((orig-node (gethash original-type-name *type-derivation-graph*)))
       (push new-type-name (type-node-descendants orig-node)))
     (log:debug "~a is descendant of ~a (can substitute for original)"
                new-type-name original-type-name))

    ;; Case 2: :ancestor - new type is more general than original
    ((eq subst-mode :ancestor)
     ;; New type has no ancestors from this relationship (it's more general)
     (setf (type-node-ancestors new-node) nil)
     ;; Update original's ancestors
     (let ((orig-node (gethash original-type-name *type-derivation-graph*)))
       (push new-type-name (type-node-ancestors orig-node)))
     (log:debug "~a is ancestor of ~a (original can substitute for new)"
                new-type-name original-type-name))

    ;; Case 3: :equal - bidirectional substitution
    ((eq subst-mode :equal)
     (setf (type-node-ancestors new-node) (list original-type-name))
     (setf (type-node-descendants new-node) (list original-type-name))
     ;; Update original's descendants AND ANCESTORS
     (let ((orig-node (gethash original-type-name *type-derivation-graph*)))
       (push new-type-name (type-node-descendants orig-node))
       (push new-type-name (type-node-ancestors orig-node)))
     (log:debug "~a is equal to ~a (bidirectional substitution)"
                new-type-name original-type-name))

    ;; Case 4: :no - no substitution relationship
    ((eq subst-mode :no)
     ;; No relationships added
     (log:debug "~a has no substitution relationship with ~a"
                new-type-name original-type-name))

    (t
     (error "Unexpected subst-mode ~a" subst-mode))))

(defun %register-derived-in-crisp-types (new-type-name base-type)
  "Registers the derived type in *crisp-types* so type checking and casting work.
   Derived types have identical memory layout to their base type."
  (let ((base-crisp-type (or (gethash base-type *crisp-types*)
                             (gethash base-type *crisp-structs*))))
    (cond
      ;; Base is a built-in type (int, float, etc.)
      ((crisp-type-p base-crisp-type)
       (setf (gethash new-type-name *crisp-types*)
         (make-crisp-type :name new-type-name
                          :llvm-type-fn (crisp-type-llvm-type-fn base-crisp-type)
                          :size (crisp-type-size base-crisp-type)
                          :category (crisp-type-category base-crisp-type)))
       (log:debug "Registered ~a in *crisp-types* (base type category: ~a)"
                  new-type-name (crisp-type-category base-crisp-type)))

      ;; Base is a struct
      ((crisp-struct-definition-p base-crisp-type)
       ;; For structs, we need to create a crisp-type entry
       ;; The LLVM type function should return the struct's LLVM type
       (setf (gethash new-type-name *crisp-types*)
         (make-crisp-type :name new-type-name
                          :llvm-type-fn (lambda (module)
                                          (crisp-type-to-llvm-type base-type module))
                          :size 0 ; Structs don't have a fixed bit size
                          :category :struct))
       (log:debug "Registered ~a in *crisp-types* (struct derived from ~a)"
                  new-type-name base-type))

      (t
       (log:warn "Could not register ~a in *crisp-types*: base type ~a not found"
                 new-type-name base-type)))))

(defun register-derived-type (new-type-name original-type-name subst-mode)
  "Registers a new derived type in the type derivation graph.

   Parameters:
   - new-type-name: Symbol for the new derived type
   - original-type-name: Symbol for the type being derived from
   - subst-mode: One of :no, :equal, :descendant, :ancestor

   Validates:
   - Original type must exist (in *type-derivation-graph*, *crisp-types*, or *crisp-structs*)
   - Subst-mode must be valid

   Updates:
   - Creates new type-node with computed base-type
   - Updates ancestor/descendant relationships based on subst-mode"

  (log:debug "Registering derived type ~a from ~a with subst-mode ~a"
             new-type-name original-type-name subst-mode)

  ;; Resolve type aliases first - if original-type is an alias, resolve it
  (let ((resolved-original (resolve-type-alias original-type-name)))
    (when (not (eq resolved-original original-type-name))
      (log:debug "Resolved alias ~a to ~a" original-type-name resolved-original)
      (setf original-type-name resolved-original)))

  ;; Validate registration or handle idempotency
  (when (eq (%validate-derived-type-registration new-type-name original-type-name subst-mode)
            :already-registered)
    (return-from register-derived-type new-type-name))

  ;; Compute base type
  (let ((base-type (compute-base-type original-type-name)))
    (log:debug "Computed base type for ~a: ~a" new-type-name base-type)

    ;; Ensure original type has a node in the graph (for establishing relationships)
    ;; If it's not already there, create a basic "real type" node for it
    (unless (gethash original-type-name *type-derivation-graph*)
      (setf (gethash original-type-name *type-derivation-graph*)
        (make-type-node :type-name original-type-name
                        :original-type nil ; It's a real type
                        :base-type original-type-name ; Base is itself
                        :subst-mode nil
                        :ancestors nil
                        :descendants nil))
      (log:debug "Created implicit node for original type ~a" original-type-name))

    ;; Create new type node
    (let ((new-node (make-type-node :type-name new-type-name
                                    :original-type original-type-name
                                    :base-type base-type
                                    :subst-mode subst-mode
                                    :ancestors nil
                                    :descendants nil)))

      ;; Update relationships based on subst-mode
      (%update-derived-type-relationships new-node new-type-name original-type-name subst-mode)

      ;; Register the new node
      (setf (gethash new-type-name *type-derivation-graph*) new-node)

      ;; Register in *crisp-types*
      (%register-derived-in-crisp-types new-type-name base-type)

      (log:info "Registered derived type ~a (base: ~a, subst: ~a)"
                new-type-name base-type subst-mode)

      new-type-name)))



(defun register-set-derived (ancestor-type-name descendant-type-name)
  "Registers a set-derived relationship between two existing struct types.
   The descendant can implicitly substitute for the ancestor (like :descendant subst-mode).

   Parameters:
   - ancestor-type-name: The 'smaller' or contained type
   - descendant-type-name: The 'larger' or extension type

   Validates:
   - Both types must exist
   - Both must be structs (or derived from structs) -- not records, scalars, functions, or enums
   - Ancestor size <= Descendant size
   - Shape compatibility (flattened data members with matching types and byte offsets)
   - No cycles in the type hierarchy DAG"

  (log:info "register-set-derived: linking ~a (ancestor) -> ~a (descendant)"
            ancestor-type-name descendant-type-name)

  ;; --- Validation: Both types must exist ---
  (let* ((ancestor-base (get-type-base ancestor-type-name))
            (descendant-base (get-type-base descendant-type-name))
            (ancestor-struct (or (gethash ancestor-base *crisp-structs*)
                                 (when (symbolp ancestor-base)
                                   (gethash (intern (symbol-name ancestor-base)
                                                       (find-package :crisp-language))
                                            *crisp-structs*))))
            (descendant-struct (or (gethash descendant-base *crisp-structs*)
                                   (when (symbolp descendant-base)
                                     (gethash (intern (symbol-name descendant-base)
                                                         (find-package :crisp-language))
                                              *crisp-structs*)))))

    ;; --- Validation: No self-reference ---
    (when (eq ancestor-type-name descendant-type-name)
      (error "set-derived: a type cannot derive from itself. ~a is not amused by your attempt at recursive self-improvement."
             ancestor-type-name))

    ;; --- Validation: Both must be structs ---
    (unless ancestor-struct
      (let ((in-types (gethash ancestor-type-name *crisp-types*))
               (in-enums (gethash ancestor-type-name *crisp-enums*)))
        (cond
          (in-enums
           (error "set-derived: ancestor type ~a is an enumeration. Only structs (or types derived from structs) are permitted."
                  ancestor-type-name))
          (in-types
           (error "set-derived: ancestor type ~a is not a struct. Only structs (or types derived from structs) are permitted."
                  ancestor-type-name))
          (t
           (error "set-derived: ancestor type ~a does not exist." ancestor-type-name)))))

    (unless descendant-struct
      (let ((in-types (gethash descendant-type-name *crisp-types*))
               (in-enums (gethash descendant-type-name *crisp-enums*)))
        (cond
          (in-enums
           (error "set-derived: descendant type ~a is an enumeration. Only structs (or types derived from structs) are permitted."
                  descendant-type-name))
          (in-types
           (error "set-derived: descendant type ~a is not a struct. Only structs (or types derived from structs) are permitted."
                  descendant-type-name))
          (t
           (error "set-derived: descendant type ~a does not exist." descendant-type-name)))))

    ;; --- Validation: Must be structs, not records ---
    ;; Category is stored in *crisp-types*, not in crisp-struct-definition
    (let ((ancestor-crisp-type (or (gethash ancestor-type-name *crisp-types*)
                                      (gethash ancestor-base *crisp-types*)))
             (descendant-crisp-type (or (gethash descendant-type-name *crisp-types*)
                                        (gethash descendant-base *crisp-types*))))
      (when (and ancestor-crisp-type (eq (crisp-type-category ancestor-crisp-type) :record))
        (error "set-derived: ancestor type ~a is a record. set-derived only works with structs."
               ancestor-type-name))
      (when (and descendant-crisp-type (eq (crisp-type-category descendant-crisp-type) :record))
        (error "set-derived: descendant type ~a is a record. set-derived only works with structs."
               descendant-type-name)))

    ;; --- Validation: Ancestor size <= Descendant size ---
    (let ((ancestor-size (crisp-struct-definition-total-size ancestor-struct))
             (descendant-size (crisp-struct-definition-total-size descendant-struct)))
      (when (> ancestor-size descendant-size)
        (error "set-derived: ancestor ~a (size ~a bytes) is larger than descendant ~a (size ~a bytes). The ancestor must be smaller or equal."
               ancestor-type-name ancestor-size descendant-type-name descendant-size)))

    ;; --- Validation: Shape compatibility ---
    (validate-set-derived-shape ancestor-struct descendant-struct
                                ancestor-type-name descendant-type-name)

    ;; --- Validation: No cycles ---
    ;; Check if adding this edge would create a cycle:
    ;; descendant's ancestors will include ancestor. If ancestor can already
    ;; reach descendant by walking UP through ancestors, we have a cycle.
    (when (is-substitutable-for? ancestor-type-name descendant-type-name)
      (error "set-derived: adding ~a -> ~a would create a cycle in the type hierarchy. The compiler disapproves of your circular reasoning."
             ancestor-type-name descendant-type-name))

    ;; --- Registration: Ensure both have type-nodes ---
    (unless (gethash ancestor-type-name *type-derivation-graph*)
      (setf (gethash ancestor-type-name *type-derivation-graph*)
        (make-type-node :type-name ancestor-type-name
                        :original-type nil
                        :base-type ancestor-type-name
                        :subst-mode nil
                        :ancestors nil
                        :descendants nil))
      (log:debug "Created implicit type-node for ~a" ancestor-type-name))

    (unless (gethash descendant-type-name *type-derivation-graph*)
      (setf (gethash descendant-type-name *type-derivation-graph*)
        (make-type-node :type-name descendant-type-name
                        :original-type nil
                        :base-type descendant-type-name
                        :subst-mode nil
                        :ancestors nil
                        :descendants nil))
      (log:debug "Created implicit type-node for ~a" descendant-type-name))

    ;; --- Registration: Link ancestor <-> descendant ---
    (let ((ancestor-node (gethash ancestor-type-name *type-derivation-graph*))
             (descendant-node (gethash descendant-type-name *type-derivation-graph*)))

      ;; Add ancestor to descendant's ancestors (if not already there)
      (unless (member ancestor-type-name (type-node-ancestors descendant-node))
        (push ancestor-type-name (type-node-ancestors descendant-node)))

      ;; Add descendant to ancestor's descendants (if not already there)
      (unless (member descendant-type-name (type-node-descendants ancestor-node))
        (push descendant-type-name (type-node-descendants ancestor-node))))

    (log:info "set-derived: successfully linked ~a (ancestor) -> ~a (descendant)"
              ancestor-type-name descendant-type-name)
    descendant-type-name))


(defun flatten-struct-data-members (struct-def)
  "Recursively flattens a struct definition to its scalar data members.
   Returns a list of (type byte-offset) pairs, skipping padding fields.
   Nested structs are expanded recursively."
  (let ((members (crisp-struct-definition-padded-members struct-def))
           (result '())
           (current-offset 0))
    (dolist (member members)
      (let* ((member-name (first member))
                (member-type (second member))
                (member-name-str (symbol-name member-name))
                (is-padding (and (> (length member-name-str) 4)
                                 (string= (subseq member-name-str 0 4) "_PAD"))))
        (cond
          ;; Skip padding fields but count their size
          (is-padding
           (incf current-offset (get-native-size member-type)))

          ;; Nested struct -> recurse
          ((let* ((base (get-type-base member-type))
                     (nested (or (gethash base *crisp-structs*)
                                 (when (symbolp base)
                                   (gethash (intern (symbol-name base)
                                                       (find-package :crisp-language))
                                            *crisp-structs*)))))
             (when nested
               (let ((nested-flat (flatten-struct-data-members nested)))
                 (dolist (entry nested-flat)
                   (push (list (first entry) (+ current-offset (second entry))) result))
                 (incf current-offset (crisp-struct-definition-total-size nested))
                 t))))

          ;; Scalar data member
          (t
           (push (list member-type current-offset) result)
           (incf current-offset (get-native-size member-type))))))
    (nreverse result)))


(defun validate-set-derived-shape (ancestor-struct descendant-struct
                                   ancestor-name descendant-name)
  "Validates shape compatibility for set-derived.
   Flattens both structs and checks that each ancestor data member has a
   matching data member in the descendant with the same type and byte offset."
  (let ((ancestor-flat (flatten-struct-data-members ancestor-struct))
           (descendant-flat (flatten-struct-data-members descendant-struct)))

    (log:debug "Shape check: ~a flat=~s, ~a flat=~s"
               ancestor-name ancestor-flat descendant-name descendant-flat)

    ;; Ancestor must not have more data members than descendant
    (when (> (length ancestor-flat) (length descendant-flat))
      (error "set-derived: ancestor ~a has ~a data members but descendant ~a has only ~a. The descendant must have at least as many."
             ancestor-name (length ancestor-flat) descendant-name (length descendant-flat)))

    ;; Check each ancestor member against corresponding descendant member
    (loop for ancestor-entry in ancestor-flat
          for descendant-entry in descendant-flat
          for idx from 0
          do (let ((a-type (first ancestor-entry))
                      (a-offset (second ancestor-entry))
                      (d-type (first descendant-entry))
                      (d-offset (second descendant-entry)))
               ;; Types must match exactly (resolving aliases)
               (let ((a-resolved (resolve-type-alias a-type))
                        (d-resolved (resolve-type-alias d-type)))
                 (unless (eq a-resolved d-resolved)
                   (error "set-derived: shape mismatch at member index ~a. Ancestor ~a has type ~a but descendant ~a has type ~a. Types must match exactly."
                          idx ancestor-name a-resolved descendant-name d-resolved)))
               ;; Byte offsets must match
               (unless (= a-offset d-offset)
                 (error "set-derived: layout mismatch at member index ~a. Ancestor ~a has offset ~a but descendant ~a has offset ~a."
                        idx ancestor-name a-offset descendant-name d-offset))))))

;;;; ----------------------------------------------------------------------
;;;; Endeavour 203 -- accumulator types: (accum T), (base T), set-accum
;;;; See tests/spec/203-accum-types/accum-types.md.
;;;; ----------------------------------------------------------------------

(defun %accum-key (a b)
  "The *accum-registry* key for the operand pair A, B, after alias resolution."
  (cons (symbol-name (resolve-type-alias a)) (symbol-name (resolve-type-alias b))))

(defun %accum-numeric-parts (type-name)
  "(values CATEGORY BITS) of TYPE-NAME's underlying primitive, or NIL if it is not numeric."
  (let ((ct (and (symbolp type-name) (gethash (get-type-base (resolve-type-alias type-name)) *crisp-types*))))
    (when (and ct (member (crisp-type-category ct) '(:signed-int :unsigned-int :float)))
      (values (crisp-type-category ct) (crisp-type-size ct)))))

(defun %validate-accum-pair (a b accum)
  "Signals unless ACCUM can hold every product of A and B exactly."
  (multiple-value-bind (a-cat a-bits) (%accum-numeric-parts a)
    (multiple-value-bind (b-cat b-bits) (%accum-numeric-parts b)
      (multiple-value-bind (acc-cat acc-bits) (%accum-numeric-parts accum)
        (unless (and a-cat b-cat acc-cat)
          (error 'crisp-compiler-error
                 :message (format nil "set-accum: ~a, ~a and ~a must all be numeric types." a b accum)))
        (let ((need (+ a-bits b-bits)))
          (unless (>= acc-bits need)
            (error 'crisp-compiler-error
                   :message (format nil "set-accum: accumulator ~a must be at least ~a bits to hold a product of ~a and ~a; it is ~a."
                                    accum need a b acc-bits))))
        (when (and (or (eq a-cat :signed-int) (eq b-cat :signed-int)) (eq acc-cat :unsigned-int))
          (error 'crisp-compiler-error
                 :message (format nil "set-accum: accumulator ~a must be signed: a product involving signed ~a can be negative."
                                  accum (if (eq a-cat :signed-int) a b))))))))

(defun register-accum-type (operands accum)
  "Records ACCUM as the accumulator of OPERANDS, a type name or a list of two.  (set-accum B A) also
   makes A its own accumulator and B its base; (set-accum (B C) A) is a mixed-operand product."
  (let* ((pair-p (consp operands))
         (a (if pair-p (first operands) operands))
         (b (if pair-p (second operands) operands))
         (key (%accum-key a b)))
    (%validate-accum-pair a b accum)
    (let ((existing (gethash key *accum-registry*)))
      (when (and existing (not (eq existing accum)))
        (error 'crisp-compiler-error
               :message (format nil "set-accum: ~a already has an accumulator, ~a." operands existing))))
    (setf (gethash key *accum-registry*) accum)
    (setf (gethash (%accum-key accum accum) *accum-registry*) accum)
    (unless pair-p
      (setf (gethash (symbol-name (resolve-type-alias accum)) *accum-base-registry*) a))
    (log:debug "register-accum-type: ~a -> ~a" operands accum)
    accum))

(defun accum-type-of (a &optional (b a))
  "(accum A B).  A declared accumulator, else A itself when A and B are the same type: for the basic
   types (accum T) is T.  NIL for an undeclared pair of different types."
  (or (gethash (%accum-key a b) *accum-registry*)
      (and (string= (symbol-name (resolve-type-alias a)) (symbol-name (resolve-type-alias b)))
           (resolve-type-alias a))))

(defun base-type-of (type-name)
  "(base T): the base of a declared accumulator, else T."
  (or (gethash (symbol-name (resolve-type-alias type-name)) *accum-base-registry*)
      (resolve-type-alias type-name)))

(defun %type-accessor-form-p (spec)
  "T for the type forms (accum T), (accum A B), (base T) and (scale T).
   Endeavour 240: and a call of a def-type-function -- or of a def-constraint, to be refused as a type."
  (or (and (consp spec) (symbolp (first spec))
           (member (symbol-name (first spec)) '("ACCUM" "BASE" "SCALE") :test #'string=)
           t)
      (%240-call-form-p spec)))

(defun resolve-type-accessor (spec)
  "The type named by the accessor form SPEC.  The one registry a future def-type-function would fill.
   Endeavour 206: a microfloat block answers (accum T), (base T) and (scale T) from its own definition.
   Only a block has a scale.
   Endeavour 240: a def-type-function call is evaluated (its arguments must be known at compile time)
   and stands as the spelling of its result (%240-resolve-type)."
  ;; Endeavour 240: a def-type-function call.
  (let ((entry (and (consp spec) (first spec) (symbolp (first spec)) (%240-entry (first spec)))))
    (when entry
      (let ((result (%240-resolve-type entry spec)))
        (log:debug "resolve-type-accessor (240): ~s -> ~s" spec result)
        (return-from resolve-type-accessor result))))
  ;; Endeavour 206: a microfloat block answers from its own definition.
  (let* ((word (symbol-name (first spec)))
         (block (and (= (length spec) 2) (microfloat-block-p (parse-type-specifier (second spec))))))
    (cond (block (return-from resolve-type-accessor (getf block (intern word :keyword))))
          ((string= word "SCALE")
           (error 'crisp-compiler-error
                  :message (format nil "(scale ~{~(~a~)~^ ~}): only a microfloat block has a scale type." (rest spec))))))
  (let* ((args (mapcar #'parse-type-specifier (rest spec)))
         (result (if (string= (symbol-name (first spec)) "BASE")
                     (base-type-of (first args))
                     (apply #'accum-type-of args))))
    (unless result
      (error 'crisp-compiler-error
             :message (format nil "(accum ~{~(~a~)~^ ~}): no accumulator is declared for these types.  Use set-accum." args)))
    (log:debug "resolve-type-accessor: ~s -> ~a" spec result)
    result))

;;;; ----------------------------------------------------------------------
;;;; Endeavour 205 -- quantized integers: roles
;;;; See tests/spec/205-quantized-integers/quantized-integers-205.md.
;;;; ----------------------------------------------------------------------

(defun qint-role (type-name)
  ":base or :accum for a type made by def-qint or def-qint-product, else NIL."
  (and type-name (symbolp type-name)
       (car (gethash (symbol-name (resolve-type-alias type-name)) *qint-roles*))))

(defun %qint-set-role (type-name role)
  "Records TYPE-NAME's role."
  (setf (gethash (symbol-name (resolve-type-alias type-name)) *qint-roles*) (cons role type-name)))

(defun %qint-check-integer (type-name)
  "Refuses a quantized type built on anything but an integer."
  (unless (member (%accum-numeric-parts type-name) '(:signed-int :unsigned-int))
    (error 'crisp-compiler-error
           :message (format nil "def-qint: ~(~a~) must be an integer type at heart; it is ~(~a~).  Float codes are microfloat blocks."
                            type-name (get-type-base (resolve-type-alias type-name))))))

(defun %register-to-qint (name)
  "Points (to-NAME ..) at analyze-to-qint in both packages.  This replaces the cast def-derived-type
   registered, and *expression-analyzers* is rebuilt per compile, so it cannot outlive the type."
  (dolist (pkg (list (find-package :crisp-language) (find-package :crisp.compiler)))
    (setf (gethash (intern (format nil "TO-~a" (symbol-name name)) pkg) *expression-analyzers*)
          'analyze-to-qint)))

(defun register-qint (name accum)
  "Records NAME and ACCUM as the base and accumulator of a def-qint."
  (%qint-check-integer name)
  (%qint-check-integer accum)
  (%qint-set-role name :base)
  (%qint-set-role accum :accum)
  (%register-to-qint name)
  (log:debug "register-qint: ~a accum ~a" name accum)
  name)

(defun register-qint-product (name operands)
  "Records NAME as the accumulator of a declared product of the def-qint types OPERANDS."
  (dolist (operand operands)
    (unless (eq (qint-role operand) :base)
      (error 'crisp-compiler-error
             :message (format nil "def-qint-product: ~(~a~) is not a def-qint type." operand))))
  (%qint-set-role name :accum)
  (log:debug "register-qint-product: ~a of ~a" name operands)
  name)

;;;; Crisp - Lisp for Developing GPU Kernels
;;;; Copyright (c) 2025 Christopher Perkins
;;;;
;;;; Licensed under the Apache License v2.0 with LLVM Exceptions. See LICENSE file in the project root.
;;;; SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

(in-package :crisp.compiler)


(defun %struct-native-alignment (struct-name)
  "Returns the native scalar alignment of a struct: the maximum alignment of
   all its runtime members (recursively resolved).  This is the struct's
   own alignment requirement under native scalar layout rules."
  (let* ((def (find-struct-definition-by-name struct-name))
             (members (when def (crisp-struct-definition-members def)))
             (runtime-members (remove-if
                                (lambda (m) (and (consp m) (eq (third m) :c-t)))
                                members)))
    (if runtime-members
           (apply #'max
                  (mapcar (lambda (m) (get-native-base-alignment (second m)))
                          runtime-members))
           4))) ; default 4-byte alignment for empty structs

(defun get-native-base-alignment (type-spec)
  "Returns the base alignment (in bytes) for TYPE-SPEC under native scalar rules.
   Scalars: natural size.  Arrays: element alignment.  Structs: max member alignment."
  (let* ((alias-resolved (resolve-type-alias type-spec))
             (resolved-type (get-type-base alias-resolved)))
    (cond
      ;; (array T N) -> element alignment (compact, not vec4)
      ((%array-type-p type-spec)
       (get-native-base-alignment (second type-spec)))
      ((%array-type-p alias-resolved)
       (get-native-base-alignment (second alias-resolved)))
      ;; scalars — natural size (unchanged)
      ((or (eq resolved-type 'float) (eq resolved-type 'int) (eq resolved-type 'uint)) 4)
      ((or (eq resolved-type 'double) (eq resolved-type 'long) (eq resolved-type 'ulong)) 8)
      ((or (eq resolved-type 'char) (eq resolved-type 'uchar)) 1)
      ((or (eq resolved-type 'short) (eq resolved-type 'ushort)
           (eq resolved-type 'half) (eq resolved-type 'bfloat16)) 2)
      ((or (eq resolved-type 'bool)) 4)
      ((eq type-spec 'c-pointer) 8)
      ((and (consp type-spec) (eq (first type-spec) 'c-pointer)) 8)
      ((and (symbolp type-spec)
            (> (length (symbol-name type-spec)) 5)
            (string-equal (subseq (symbol-name type-spec) 0 5) "CELL_"))
       8)
      ;; structs — max member alignment (native scalar rule, not 16)
      ((gethash type-spec *crisp-structs*)
       (%struct-native-alignment type-spec))
      ((and (consp type-spec) (valid-type-p type-spec))
       (let ((base (first type-spec)))
         (cond
           ((string-equal (symbol-name base) "CELL") 8)
           (t
            (let ((mangled (mangle-template-struct-name
                                (first type-spec) (rest type-spec))))
              (if (gethash mangled *crisp-structs*)
                  (%struct-native-alignment mangled)
                  (error "Valid type ~a but struct def not found for alignment."
                         type-spec)))))))
      (t (error "Unknown type for alignment: ~a" type-spec)))))



(defun get-native-size (type-spec)
  "Returns the size (in bytes) of TYPE-SPEC under native scalar rules.
   Arrays: N * elem-size (compact, no per-element 16-byte padding).
   Structs: total-size as recorded (compact layout).  Scalars: natural size."
  (let* ((alias-resolved (resolve-type-alias type-spec))
             (resolved-type (get-type-base alias-resolved)))
    (cond
      ;; (array T N) -> N * elem-size, 
      ((%array-type-p type-spec)
       (let* ((elem-type (second type-spec))
                 (n         (third type-spec))
                 (elem-size (get-native-size elem-type)))
         (* n elem-size)))
      ((%array-type-p alias-resolved)
       (get-native-size alias-resolved))
      ;; scalars (unchanged)
      ((or (eq resolved-type 'float) (eq resolved-type 'int) (eq resolved-type 'uint)) 4)
      ((or (eq resolved-type 'double) (eq resolved-type 'long) (eq resolved-type 'ulong)) 8)
      ((or (eq resolved-type 'char) (eq resolved-type 'uchar)) 1)
      ((or (eq resolved-type 'short) (eq resolved-type 'ushort)
           (eq resolved-type 'half) (eq resolved-type 'bfloat16)) 2)
      ((eq resolved-type 'bool) 4)
      ((eq resolved-type 'c-pointer) 8)
      ((and (consp type-spec) (eq (first type-spec) 'c-pointer)) 8)
      ((and (symbolp type-spec)
            (> (length (symbol-name type-spec)) 5)
            (string-equal (subseq (symbol-name type-spec) 0 5) "CELL_"))
       8)
      ((gethash type-spec *crisp-structs*)
       (crisp-struct-definition-total-size (gethash type-spec *crisp-structs*)))
      ((and (consp type-spec) (valid-type-p type-spec))
       (let ((base (first type-spec)))
         (cond
           ((string-equal (symbol-name base) "CELL") 8)
           (t
            (let* ((mangled (mangle-template-struct-name
                                 (first type-spec) (rest type-spec)))
                       (struct-info (gethash mangled *crisp-structs*)))
              (if struct-info
                  (crisp-struct-definition-total-size struct-info)
                  (error "Valid type ~a but struct def not found for size."
                         type-spec)))))))
      (t (error "Unknown type for size: ~a" type-spec)))))

(defun calculate-native-padding (current-offset alignment)
  "Calculates padding needed to reach the next alignment boundary."
  (let ((remainder (mod current-offset alignment)))
    (if (zerop remainder)
        0
        (- alignment remainder))))



(defun compute-native-layout (members)
  "Computes native scalar layout for a struct.
   Members are placed at their natural alignment boundaries (same as before).
   Total struct size is padded to the struct's overall alignment, which equals
   the maximum alignment of any member — NOT to 16.
   Returns (values expanded-members total-size)."
  (let* ((runtime-members (remove-if
                               (lambda (m) (and (consp m) (eq (third m) :c-t)))
                               members))
             (current-offset 0)
             (max-alignment  1)
             (expanded-members '()))
    (dolist (member runtime-members)
      (let* ((name      (first member))
                (type      (second member))
                (alignment (get-native-base-alignment type))
                (size      (get-native-size type))
                (padding   (calculate-native-padding current-offset alignment)))
        (declare (ignore name))

        ;; Track overall struct alignment
        (when (> alignment max-alignment)
          (setf max-alignment alignment))

        ;; Insert inter-member padding if needed
        (when (> padding 0)
          (let ((pad-remaining padding)
                   (pad-idx 0)
                   (pad-current-offset current-offset))
            (loop while (> pad-remaining 0) do
              (let* ((pad-member
                          (cond
                            ((and (>= pad-remaining 8)
                                  (zerop (mod pad-current-offset 8))) (list 'double 8))
                            ((and (>= pad-remaining 4)
                                  (zerop (mod pad-current-offset 4))) (list 'int 4))
                            ((and (>= pad-remaining 2)
                                  (zerop (mod pad-current-offset 2))) (list 'short 2))
                            (t (list 'char 1))))
                         (pad-type (first pad-member))
                         (pad-size (second pad-member))
                         (pad-name (intern (format nil "_PAD_~a_~a"
                                                   current-offset pad-idx))))
                (push (list pad-name pad-type) expanded-members)
                (decf pad-remaining pad-size)
                (incf pad-current-offset pad-size)
                (incf pad-idx))))
          (incf current-offset padding))

        ;; Add the member itself
        (push member expanded-members)
        (incf current-offset size)))

    ;; Trailing padding to max-member-alignment (native scalar rule)
    (let ((final-padding (calculate-native-padding current-offset max-alignment)))
      (when (> final-padding 0)
        (let ((pad-remaining final-padding)
                 (pad-idx 0)
                 (pad-current-offset current-offset))
          (loop while (> pad-remaining 0) do
            (let* ((pad-member
                        (cond
                          ((and (>= pad-remaining 8)
                                (zerop (mod pad-current-offset 8))) (list 'double 8))
                          ((and (>= pad-remaining 4)
                                (zerop (mod pad-current-offset 4))) (list 'int 4))
                          ((and (>= pad-remaining 2)
                                (zerop (mod pad-current-offset 2))) (list 'short 2))
                          (t (list 'char 1))))
                       (pad-type (first pad-member))
                       (pad-size (second pad-member))
                       (pad-name (intern (format nil "_PAD_EA_~a" pad-idx))))
              (push (list pad-name pad-type) expanded-members)
              (decf pad-remaining pad-size)
              (incf pad-current-offset pad-size)
              (incf pad-idx)))))
      (incf current-offset final-padding))

    (values (nreverse expanded-members) current-offset)))

;; Struct Logic
;; ============

;; Global for testing isolation
(defvar *struct-name-prefix* "")
(defparameter *record-definitions* (make-hash-table))

;; Recursive / Multipass Support
;; Recursive / Multipass Support
;; (Moved globals to types.lisp to allow access from valid-type-p)

(defun ensure-struct-llvm-type (name)
  "Ensures the LLVM struct type exists for the given struct name.
   Handles forward declarations and recursion."
  (let ((name (if (consp name)
                     (crisp.compiler::mangle-template-struct-name (first name) (rest name))
                     name)))
    (log:debug "ensure-struct-llvm-type called with ~s (mangled: ~s)" name name)
    (let ((def (find-struct-definition-by-name name)))
      (unless def
        (error "Unknown struct type: ~a" name))

      ;; Return cached type if available
      (when (crisp-struct-definition-llvm-type def)
        (return-from ensure-struct-llvm-type (crisp-struct-definition-llvm-type def)))

      ;; Create the named struct (opaque first) to handle recursion
      (let* ((ctx (llvm-get-module-context *current-module*))
                (full-name (format nil "~a~a" *struct-name-prefix* (symbol-name (crisp-struct-definition-name def))))
                ;; FIX: Check if the type already exists in the module (e.g. from a previous pass or duplicate instantiation)
                (existing-type (crisp.llvm-bindings:llvm-get-type-by-name *current-module* full-name))
                (struct-type (if (and existing-type (not (cffi:null-pointer-p existing-type)))
                                 existing-type
                                 (llvm-struct-create-named ctx full-name))))
        ;; CACHE IT IMMEDIATELY
        (setf (crisp-struct-definition-llvm-type def) struct-type)

        (let ((element-types '()))
          (dolist (member-spec (crisp-struct-definition-padded-members def))
            (let* ((type-name (second member-spec))
                      (resolved-type (resolve-type-to-llvm type-name)))
              (log:info "Member ~a (type ~a) resolved to LLVM type: ~a" (first member-spec) type-name resolved-type)
              (unless resolved-type
                (error "Failed to resolve type ~a for member ~a" type-name (first member-spec)))
              (push resolved-type element-types)))

          ;; Set the body
          (log:info "Setting struct body for ~a. Element count: ~d" name (length element-types))
          (let ((types-array (cffi:foreign-alloc :pointer :count (length element-types))))
            (loop for type in (reverse element-types)
                  for i from 0
                  do (setf (cffi:mem-aref types-array :pointer i) type))
            (log:info "Calling LLVMStructSetBody...")
            (llvm-struct-set-body struct-type types-array (length element-types) nil) ; packed=nil
            (log:info "LLVMStructSetBody done.")
            (cffi:foreign-free types-array)))

        struct-type))))

(defun find-struct-definition-by-name (name-or-symbol)
  "Robustly finds a struct definition by symbol or name string, ignoring package.
   Endeavour 224: a template instance list, e.g. (complex float), finds its instance
   (COMPLEX_FLOAT) through %224-struct-instance-symbol; before, any list returned NIL."
  (when (consp name-or-symbol)
    (let ((inst (%224-struct-instance-symbol name-or-symbol)))
      (log:debug "224: find-struct-definition-by-name ~s -> instance ~s" name-or-symbol inst)
      (return-from find-struct-definition-by-name
        (and inst (find-struct-definition-by-name inst)))))
  (let ((def (gethash name-or-symbol *crisp-structs*)))
    (if def
        def
        ;; Fallback: Scan for name match
        (if (or (symbolp name-or-symbol) (stringp name-or-symbol))
            (let ((target-name (string (if (symbolp name-or-symbol) (symbol-name name-or-symbol) name-or-symbol))))
              (maphash (lambda (k v)
                         (when (string-equal (symbol-name k) target-name)
                           (return-from find-struct-definition-by-name v)))
                       *crisp-structs*)
              nil)
            nil))))


(defun compute-record-layout (members)
  "Computes layout for records (virtual, no padding)."
  (let* ((runtime-members (remove-if (lambda (m) (and (consp m) (eq (third m) :c-t))) members))
            (current-offset 0)
            (expanded-members '()))
    (dolist (member runtime-members)
      (let* ((type (second member))
                (size (get-native-size type))) ;; Calls new version
        (push member expanded-members)
        (incf current-offset size)))

    (values (nreverse expanded-members) current-offset)))

(defun lookup-struct-definition (type-name)
  "Looks up a struct definition, handling derived types and package issues.
   Returns the struct definition or NIL if not found.

   This function:
   1. Resolves derived types to their base type using get-type-base
   2. Tries package-agnostic lookup (current package, then :crisp-language)
   3. Works for both structs and records (both stored in *crisp-structs*)"
  (let* ((base-type (get-type-base type-name))
         ;; Try direct lookup with base type
         (def-direct (gethash base-type *crisp-structs*))
         ;; Try package-agnostic lookup if needed
         (def-alt (when (and (not def-direct) (symbolp base-type))
                    (gethash (intern (symbol-name base-type)
                                     (find-package :crisp-language))
                             *crisp-structs*))))
    (or def-direct def-alt)))




;;;; ----------------------------------------------------------------------
;;;; Endeavour 206 -- records that hold handles
;;;; See tests/spec/206-microfloat-blocks/microfloat-blocks.md.
;;;; ----------------------------------------------------------------------

(defun %canonicalize-record-handle-members (members)
  "206: a record member whose type is a storage handle, alias or not, gets its canonical tensor spec."
  (mapcar (lambda (m)
            (if (and (consp m) (>= (length m) 2) (%storage-handle-type-p (second m)))
                (list* (first m) (canonicalize-type-specifier (second m)) (cddr m))
                m))
          members))

(defun register-struct-definition (name members &optional (category :struct))
  "Registers a struct or record definition in the global registry.
   Extended: for records, validates that no (array T N) member has N > 16.
   Endeavour 206: a record member may be a storage handle, named by an alias or not."
  ;; Endeavour 206: a record member may be a storage handle, named by an alias or not.
  (when (eq category :record)
    (setf members (handler-case (%canonicalize-record-handle-members members) (error () members))))
  ;; Cap check: virtual arrays in records are limited to N <= 16
  (when (eq category :record)
    (dolist (m members)
      (let ((type (if (and (consp m) (>= (length m) 2)) (second m) nil)))
        (when (and type (%array-type-p type))
          (let* ((count-raw (third type))
                 (count (etypecase count-raw
                          (integer count-raw)
                          (symbol  (parse-integer (symbol-name count-raw))))))
            (when (> count 16)
              (error 'crisp-compiler-error
                     :message (format nil "Record virtual array '~a' exceeds maximum size: N=~a > 16. Use def-struct or a cell for large arrays."
                                      (first m) count))))))))
  (let ((name (if (consp name)
                     (mangle-template-struct-name (first name) (rest name))
                     name)))
    (handler-case
        (multiple-value-bind (padded-members total-size)
            (if (eq category :record)
                (compute-record-layout members)
                (compute-native-layout members))
          (let ((indices (make-hash-table :test #'eq)))
            (loop for m in padded-members
                  for i from 0
                  do (setf (gethash (car m) indices) i))
            (setf (gethash name *crisp-structs*)
              (make-crisp-struct-definition
               :name name
               :members members
               :padded-members padded-members
               :field-indices indices
               :total-size total-size))
            (setf (gethash name *crisp-types*)
              (make-crisp-type
               :name name
               :llvm-type-fn (lambda () (ensure-struct-llvm-type name))
               :size (* total-size 8)
               :category category))))
      (error (c)
        (when *defer-struct-validation*
          (log:info "Deferring struct registration for ~a. dependency missing/error: ~a" name c)
          (return-from register-struct-definition
                       (push (list name members category) *pending-struct-definitions*)))
        (error c)))))

(defun finalize-struct-definitions ()
  "Iteratively attempts to register pending structs. Errors if a cycle or unknown type persists."
  (log:info "Finalizing ~d pending struct definitions..." (length *pending-struct-definitions*))
  (let ((progress-made t))
    (loop while (and *pending-struct-definitions* progress-made) do
            (setf progress-made nil)
            (let ((current-pending (reverse *pending-struct-definitions*))
                     (still-pending '()))
              (setf *pending-struct-definitions* nil) ;; Clear global queue for this pass

              (dolist (item current-pending)
                (let ((name (first item))
                         (members (second item))
                         (category (third item)))
                  (log:debug "Retrying registration for ~a..." name)
                  (handler-case
                      (progn
                       (register-struct-definition name members category)
                       (cond
                         ;; If it ended up back in the queue, we didn't succeed (still deferred)
                         ((find name *pending-struct-definitions* :key #'first :test #'equal)
                          (push item still-pending))
                         (t
                          (setf progress-made t)
                          (log:info "Successfully registered deferred struct: ~a" name))))
                    (error (c)
                      ;; Should not happen given register-struct-definition catches errors,
                      ;; but for safety:
                      (log:warn "Unexpected error during finalize: ~a" c)
                      (push item *pending-struct-definitions*)))))

              ;; Update pending list with those that failed this pass
              ;; Note: *pending-struct-definitions* might have new items if logic changes,
              ;; but here we just restore the ones we couldn't handle.
              ;; Since register-struct-definition pushes to *pending*, we merge or verify.
              ;; Actually our register-struct-definition pushes ON ERROR. 
              ;; So if we are running inside finalize, we should probably handle the error LOCALLY
              ;; to distinguish "still waiting" vs "new error", but reusing the logic is fine.
              ;; However, we cleared *pending* at the start. So register-struct-definition will have repopulated it.
        )))

  (when *pending-struct-definitions*
    (error "Could not resolve all struct definitions. cycles or unknown types detected: ~a"
      (mapcar #'first *pending-struct-definitions*))))

(defun parse-struct-member-spec (spec)
  "Parses a struct member specification.
   Supports (name type) and (name type :c-t [value]).
   Endeavour 240: a member typed by a type function, (n (unsigned-of long)), has it resolved here
   (%240-resolve-member), so the layout, the constructor and the accessors all see the real type."
  (%240-resolve-member
   (cond
     ;; (name type)
     ((and (listp spec) (= (length spec) 2))
      spec)
     ;; (name type :c-t [value])
     ((and (listp spec) (>= (length spec) 3) (eq (third spec) :c-t))
      spec)
     (t (error "Invalid struct member spec: ~a" spec)))))

;;; ADV-018 (adversarial, 2026-10-12): a struct with a :c-t member that has no default is typed
;;; (NAME :k v ...) once constructed; these let member access and construction handle that form.
(defun %split-ct-props-args (args)
  "Splits a %construct-struct argument list at the :%ct-props marker that
   validate-and-reorder-struct-args appends for a struct whose compile-time members have no
   default (ADV-018).  Returns (values runtime-args ct-plist); CT-PLIST is NIL when absent."
  (let ((pos (position :%ct-props args)))
    (if pos
        (values (subseq args 0 pos) (subseq args (1+ pos)))
        (values args nil))))

(defun %member-access-struct-name (obj-type)
  "Returns the struct/record NAME behind OBJ-TYPE for member access: OBJ-TYPE itself when
   it is a symbol naming a struct; the head of a c-t-qualified type (NAME :k v ...); and the
   same after resolving a def-type alias, e.g. (def-type fast-cfg (my-cfg :exec :fast)).
   Returns OBJ-TYPE unchanged when none of those apply, so callers' errors still name it."
  (let ((resolved (if (symbolp obj-type) (resolve-type-alias obj-type) obj-type)))
    (cond
      ((and (symbolp obj-type) (lookup-struct-definition obj-type)) obj-type)
      ((and (symbolp resolved) (lookup-struct-definition resolved)) resolved)
      ((and (consp resolved) (symbolp (car resolved)) (lookup-struct-definition (car resolved)))
       (car resolved))
      (t obj-type))))

(defun validate-and-reorder-struct-args (struct-name defined-members args)
  "Validates and reorders keyword arguments for a struct constructor macro."
  ;; 0. Identify Runtime vs Compile-Time members
  (let* ((runtime-members (remove-if (lambda (m) (and (consp m) (eq (third m) :c-t))) defined-members))
            ;; Required CT members are those marked :c-t but have NO value (incomplete)
            (ct-required-members (remove-if-not (lambda (m) (and (consp m) (eq (third m) :c-t) (null (fourth m)))) defined-members))
            (processed-args (make-hash-table :test 'eq))
            (ordered-values '()))

    ;; 1. Parse into a hash table
    (let ((ptr args))
      (loop while ptr do
              (let ((key (first ptr))
                       (val (second ptr)))
                (unless (keywordp key)
                  (error "Struct constructor for ~a requires keyword arguments. Found: ~s" struct-name key))
                (unless (second ptr)
                  (error "Struct constructor for ~a has missing value for key: ~s" struct-name key))
                (when (gethash key processed-args)
                  (error "Struct constructor for ~a has duplicate key: ~s" struct-name key))

                (setf (gethash key processed-args) val)
                (setf ptr (cddr ptr)))))

    ;; 2. Validate and Reorder Runtime Arguments (Construction Payload)
    (loop for (member-name member-type) in runtime-members do
            (let* ((kw (intern (symbol-name member-name) :keyword))
                      (val (gethash kw processed-args)))
              (unless val
                (error "Struct constructor for ~a missing required argument: ~s" struct-name kw))
              (push val ordered-values)))

    ;; 3. Validate Compile-Time Required Arguments (Validation Only, not part of runtime payload)
    (loop for member in ct-required-members do
            (let* ((member-name (first member))
                      (kw (intern (symbol-name member-name) :keyword))
                      (val (gethash kw processed-args)))
              (unless val
                (error "Struct constructor for ~a missing required compile-time argument: ~s" struct-name kw))))

    ;; 4. Check for unknown keys (against ALL members, including compile-time ones)
    (maphash (lambda (k v)
               (declare (ignore v))
               (unless (find k defined-members :key (lambda (m) (intern (symbol-name (first m)) :keyword)))
                 (error "Struct constructor for ~a has unknown argument: ~s" struct-name k)))
             processed-args)

    ;; 5. ADV-018: carry the REQUIRED compile-time values into the construction form, so the
    ;; analyzer can type the value as (NAME :k v ...) -- a complete type -- instead of the bare,
    ;; incomplete NAME.  Encoded as trailing ATOMS, :%ct-props :k v ..., because the ANF
    ;; transform lifts any non-atomic argument (even a quoted one) into a temporary, which the AD
    ;; walk then reads as a call.  LAST, so positional consumers of the runtime args (the AD
    ;; constructor rule) never see it.  A non-atomic c-t value (a type spec, say) is not carried:
    ;; the value keeps the bare NAME, as before.  Defaulted c-t members are left out, as before.
    (let ((ct-props (loop for member in ct-required-members
                          for kw = (intern (symbol-name (first member)) :keyword)
                          append (list kw (gethash kw processed-args)))))
      (log:debug "validate-and-reorder-struct-args ~a: required c-t props ~s" struct-name ct-props)
      ;; A mangled template-instance struct (FAKE-CELL_FLOAT) keeps the bare NAME: template
      ;; inference unmangles bare names, and detect-and-register-implicit-template already treats
      ;; such names as complete (same '_' test), so qualifying them only breaks inference (037/07).
      (if (and ct-props (every #'atom ct-props)
               (not (find #\_ (symbol-name struct-name))))
          (append (nreverse ordered-values) (list :%ct-props) ct-props)
          (nreverse ordered-values)))))


;;;; ===========================================================================================
;;;; Endeavour 222 -- soa-vector.  tests/spec/222-soa-vector/soa-vector.md
;;;; ===========================================================================================

(defun %soa-member-size-align (type)
  "Endeavour 222: (values size align) in bytes of a soa-vector member TYPE.
   A small vector takes its LLVM alloc size -- the store size rounded up to a power of two
   (float3 = 16, half3 = 8) -- and is aligned to it; this is the stride view indexing uses.
   A scalar takes its native size and alignment."
  (let* ((resolved (or (ignore-errors (resolve-type-alias type)) type))
         (entry    (and (symbolp resolved) (%soa-type-entry resolved))))
    (if (and entry (eq (crisp-type-category entry) :device-vector))
        (let* ((store (ceiling (crisp-type-size entry) 8))
               (alloc (ash 1 (integer-length (1- store)))))
          (values alloc alloc))
        (values (get-native-size type) (get-native-base-alignment type)))))

(defun %soa-layout-plan (struct-name)
  "Endeavour 222 (D1): the SoA layout plan of STRUCT-NAME, one plist per runtime member in
   declaration order: (:name N :size BYTES :align BYTES :pad-p BOOL).  :pad-p is NIL when the
   member's array start is already aligned for ANY pitch -- every earlier member's size is a
   multiple of this member's alignment -- so the aligning-up arithmetic can be left out.
   The one source for %soa-field-layout (numbers) and %soa-layout-form (a Crisp form)."
  (let ((def (find-struct-definition-by-name struct-name)))
    (unless def
      (error 'crisp-compiler-error
             :message (format nil "soa-vector layout: no struct named ~(~a~)" struct-name)))
    ;; KNOWN: the largest power of two the running offset is a multiple of for any pitch
    ;; (NIL = offset is still 0: aligned for anything).
    (let ((known nil)
          (plan '()))
      (dolist (m (%soa-runtime-members def))
        (multiple-value-bind (size align) (%soa-member-size-align (second m))
          (let ((pad-p (and known (> align known))))
            (push (list :name (first m) :size size :align align :pad-p pad-p) plan)
            (let ((after-pad (if known (max known align) nil))
                  (size-bit  (logand size (- size))))
              (setf known (if after-pad (min after-pad size-bit) size-bit))))))
      (setf plan (nreverse plan))
      (log:debug "222: layout plan of ~s: ~s" struct-name plan)
      plan)))

(defun %soa-field-layout (struct-name pitch)
  "Endeavour 222 (D1, D5): the SoA layout of STRUCT-NAME for field arrays of PITCH elements.
   Returns (values FIELD-STARTS FOOTPRINT), in bytes from the (16-byte aligned) block base:
   the arrays in declaration order, each aligned up to its member's natural alignment, and the
   footprint = the end of the last array.  Numeric twin of %soa-layout-form; both read
   %soa-layout-plan, so footprint~, the (x~ sv) field view and the hoisting code agree."
  (let ((offset 0)
        (starts '()))
    (dolist (p (%soa-layout-plan struct-name))
      (incf offset (calculate-native-padding offset (getf p :align)))
      (push offset starts)
      (incf offset (* pitch (getf p :size))))
    (log:debug "222: layout ~s pitch ~d -> starts ~s footprint ~d" struct-name pitch (reverse starts) offset)
    (values (nreverse starts) offset)))

(defun %soa-ulong-literal (n)
  "Endeavour 222: the Crisp ulong literal symbol for the non-negative integer N (e.g. 4UL).
   Typed literals are parsed by symbol name, so the package does not matter; crisp.compiler is
   used so that nothing is minted in crisp-language."
  (intern (format nil "~dUL" n) :crisp.compiler))

(defun %soa-layout-form (struct-name pitch-form &optional member)
  "Endeavour 222 (D1): a Crisp form computing, in bytes from the soa block base, the start of
   MEMBER's array (a member name, compared by name) -- or, with no MEMBER, the footprint (the end
   of the last array) -- for field arrays of PITCH-FORM elements (a ulong Crisp expression).
   Each start is the previous end aligned up, (* (/ (+ end a-1) a) a), only where
   %soa-layout-plan says it is needed.  Signals crisp-compiler-error for an unknown MEMBER."
  (let ((start (%soa-ulong-literal 0))
        (end nil))
    (dolist (p (%soa-layout-plan struct-name))
      (let ((a (getf p :align)))
        (when end
          (setf start (if (getf p :pad-p)
                          `(* (/ (+ ,end ,(%soa-ulong-literal (1- a))) ,(%soa-ulong-literal a))
                              ,(%soa-ulong-literal a))
                          end)))
        (when (and member (string-equal (symbol-name (getf p :name)) (symbol-name member)))
          (log:debug "222: %soa-layout-form ~s ~s -> ~s" struct-name member start)
          (return-from %soa-layout-form start))
        (let ((bytes `(* ,pitch-form ,(%soa-ulong-literal (getf p :size)))))
          (setf end (if (and (symbolp start) (string= (symbol-name start) "0UL"))
                        bytes
                        `(+ ,start ,bytes))))))
    (when member
      (error 'crisp-compiler-error
             :message (format nil "soa-vector layout: struct ~(~a~) has no member ~(~a~)"
                              struct-name member)))
    (let ((footprint (or end (%soa-ulong-literal 0))))
      (log:debug "222: %soa-layout-form ~s footprint -> ~s" struct-name footprint)
      footprint)))

(defun %soa-find-member (struct-name member-name)
  "Endeavour 222: the runtime member spec (name type ...) of STRUCT-NAME whose name is
   MEMBER-NAME (compared by name), or NIL."
  (let ((def (find-struct-definition-by-name struct-name)))
    (and def
         (find (symbol-name member-name) (%soa-runtime-members def)
               :key (lambda (m) (symbol-name (first m))) :test #'string=))))

(defun %soa-member-view-form (sv-form struct-name addr align member-name)
  "Endeavour 222 (D2): a Crisp form building the field array of MEMBER-NAME of the soa-vector
   SV-FORM (element STRUCT-NAME, address space ADDR, align ALIGN) as a 1-D tensor view over the
   soa-vector's parent storage.  :strided stays :strided (stride = stride~); :compact and
   :compact-offset give :compact-offset.  The view's offset, in elements of the member type, is
   (offset~ + field start at pitch~) / member size + start~; extent and length are length~.
   SV-FORM is evaluated more than once: it must be free of side effects (a variable, usually)."
  (let* ((m      (%soa-find-member struct-name member-name))
         (mtype  (second m))
         (size   (nth-value 0 (%soa-member-size-align mtype)))
         (strided (eq align :strided))
         (vtype  `(tensor ,mtype 1 ,addr ,(if strided :strided :compact-offset) :last))
         (fstart (%soa-layout-form struct-name `(pitch~ ,sv-form) member-name))
         (elem-offset `(+ (/ (+ (offset~ ,sv-form) ,fstart) ,(%soa-ulong-literal size))
                          (start~ ,sv-form)))
         (form `(%marshall-tensor ,vtype
                                  (byte-size~ (parent~ ,sv-form))
                                  (address~ (parent~ ,sv-form))
                                  ,elem-offset
                                  ,(if strided `(stride~ ,sv-form) (%soa-ulong-literal 1))
                                  (length~ ,sv-form)
                                  (length~ ,sv-form))))
    (log:debug "222: view of ~s member ~s (~s, ~s) => ~s" struct-name member-name addr align form)
    form))

;;;; ----------------------------------------------------------------------
;;;; Endeavour 224 -- complex numbers (folded from the overlay, 2026-12-16)
;;;; See tests/spec/224-complex/complex.md.
;;;; ----------------------------------------------------------------------

(defun %224-instance-mangled-string (head params)
  "Endeavour 224: the name mangle-template-struct-name gives the instance HEAD PARAMS, as a
   string -- POINT (FLOAT) -> \"POINT_FLOAT\", nested instances mangled the same way.  Pure: it
   records no BUG 186 tokens and interns nothing."
  (if params
      (format nil "~a_~{~a~^_~}" head
              (mapcar (lambda (p)
                        (if (consp p) (%224-instance-mangled-string (first p) (rest p)) p))
                      params))
      (format nil "~a" head)))

(defun %224-struct-instance-symbol (type)
  "Endeavour 224: the registered struct symbol TYPE denotes.  A symbol is returned unchanged.  A
   template instance list (NAME P1 ...), e.g. (complex float), returns its mangled instance
   symbol (COMPLEX_FLOAT) when that instance is registered in *crisp-structs* (by gen- or by
   use), else NIL.  Anything else is NIL.  Pure: unlike mangle-template-struct-name it records
   no BUG 186 tokens and interns nothing, so a lookup cannot change state."
  (cond
    ((and type (symbolp type)) type)
    ((and (consp type) (first type) (symbolp (first type)) (rest type)
          (every (lambda (p) (or (symbolp p) (consp p) (integerp p))) (rest type)))
     (let* ((head (first type))
            (home (symbol-package head))
            (pkg (if (or (null home)
                         (member (package-name home) '("COMMON-LISP" "KEYWORD") :test #'string=))
                     *package*
                     home))
            (str (%224-instance-mangled-string head (rest type)))
            (sym (find-symbol str pkg))
            (hit (cond
                   ((and sym (gethash sym *crisp-structs*)) sym)
                   ;; mangle-template-struct-name interns a CL / KEYWORD head's name in the
                   ;; *package* of THAT moment, so fall back to a by-name scan of the registry.
                   (t (block scan
                        (maphash (lambda (k v)
                                   (declare (ignore v))
                                   (when (and (symbolp k) (string-equal (symbol-name k) str))
                                     (return-from scan k)))
                                 *crisp-structs*)
                        nil)))))
       (log:debug "224: struct instance ~s -> ~a -> ~s" type str hit)
       hit))
    (t nil)))

(defun %224-aos-struct-layout (struct)
  "Endeavour 224: (values ROWS SIZE) for STRUCT under natural (C) layout -- ROWS one
   (member-name type size offset) per member, SIZE the struct's size rounded up to its largest
   alignment -- when every member is a scalar (float or integer).  NIL otherwise."
  (let ((def (find-struct-definition-by-name struct))
        (off 0) (max-align 1) (rows nil))
    (when def
      (dolist (m (crisp-struct-definition-members def))
        (let ((ty (second m)))
          (unless (and (consp m) (symbolp ty) ty
                       (or (%crisp-float-type-p ty) (%crisp-integer-scalar-type-p ty)))
            (log:debug "224: AoS layout of ~s: member ~s is not a scalar" struct m)
            (return-from %224-aos-struct-layout nil))
          (multiple-value-bind (size align) (%soa-member-size-align ty)
            (setf off (* align (ceiling off align))
                  max-align (max max-align align))
            (push (list (first m) ty size off) rows)
            (incf off size))))
      (values (nreverse rows) (* max-align (ceiling off max-align))))))

(defun %224-aos-parts (type)
  "Endeavour 224: when TYPE is a vector / tensor (list form or mangled TENSOR_... name) whose
   element is a registered struct S (a symbol or a template instance list) with scalar members only,
   returns (list S ADDR RANK) -- S the struct symbol, ADDR a keyword, RANK an integer.  Else NIL."
  (let* ((form (cond
                 ((consp type) type)
                 ((and type (symbolp type) (not (keywordp type))
                       (let ((n (symbol-name type)))
                         (and (> (length n) 7) (string-equal (subseq n 0 7) "TENSOR_"))))
                  (ignore-errors (unmangle-template-struct-name type)))
                 (t nil)))
         (canon (and (consp form) (ignore-errors (canonicalize-type-specifier form)))))
    (when (and (consp canon) (symbolp (first canon)) (first canon)
               (string-equal (symbol-name (first canon)) "TENSOR"))
      (let* ((elem (second canon))
             (s (cond ((consp elem) (%224-struct-instance-symbol elem))
                      ((and elem (symbolp elem) (not (keywordp elem))) elem)
                      (t nil)))
             (rank-raw (third canon))
             (rank (cond ((integerp rank-raw) rank-raw)
                         ((symbolp rank-raw) (ignore-errors (parse-integer (symbol-name rank-raw))))
                         (t nil)))
             (addr (fourth canon)))
        (when (and s rank (%crisp-struct-type-p s) (%224-aos-struct-layout s))
          (list s (and addr (symbolp addr) (intern (string-upcase (symbol-name addr)) :keyword))
                rank))))))

(defun %224-aos-member-row (struct member-name)
  "Endeavour 224: the (member-name type size offset) layout row of MEMBER-NAME in STRUCT, by name."
  (find (symbol-name member-name) (%224-aos-struct-layout struct)
        :key (lambda (r) (symbol-name (first r))) :test #'string-equal))

(defun %224-aos-align (type)
  "Endeavour 224: the :align keyword (:compact, :compact-offset or :strided) of the vector / tensor
   TYPE (list form or mangled TENSOR_... name), or NIL when it cannot be read.  Parsed as
   %224-aos-parts parses TYPE."
  (let* ((form (cond
                 ((consp type) type)
                 ((and type (symbolp type) (not (keywordp type))
                       (let ((n (symbol-name type)))
                         (and (> (length n) 7) (string-equal (subseq n 0 7) "TENSOR_"))))
                  (ignore-errors (unmangle-template-struct-name type)))
                 (t nil)))
         (canon (and (consp form) (ignore-errors (canonicalize-type-specifier form))))
         (a (and (consp canon) (fifth canon))))
    (log:debug "224: AoS align of ~s => ~s" type a)
    (and a (symbolp a) (intern (string-upcase (symbol-name a)) :keyword))))

(defun %224-aos-member-view-form (v-form struct addr member-name &optional align)
  "Endeavour 224: a Crisp form building member MEMBER-NAME's field view of the rank-1 AoS vector
   V-FORM (element STRUCT, address space ADDR): a (tensor F 1 ADDR :strided :last) over the same
   storage, offset (offset*sizeof(S) + off(m)) / size(F) and stride stride*sizeof(S)/size(F), in
   elements of F; extent and length are V's.  V-FORM is evaluated more than once: it must be free
   of side effects (a variable, usually).
   ALIGN is V's :align.  A :compact V's offset and stride are ignored by ~ (0 and 1), so its view's
   offset and stride are LITERALS -- no index arithmetic survives -O3; :compact-offset reads V's
   offset with a literal stride; :strided (or NIL) reads both."
  (multiple-value-bind (rows ssize) (%224-aos-struct-layout struct)
    (declare (ignore rows))
    (destructuring-bind (name mtype msize moff) (%224-aos-member-row struct member-name)
      (declare (ignore name))
      (let* ((offset-form (if (eq align :compact)
                              (%soa-ulong-literal (/ moff msize))
                              `(/ (+ (* (~ (offset~ ,v-form) 0) ,(%soa-ulong-literal ssize))
                                     ,(%soa-ulong-literal moff))
                                  ,(%soa-ulong-literal msize))))
             (stride-form (if (member align '(:compact :compact-offset))
                              (%soa-ulong-literal (/ ssize msize))
                              `(* (~ (strides~ ,v-form) 0) ,(%soa-ulong-literal (/ ssize msize)))))
             (form `(%marshall-tensor (tensor ,mtype 1 ,addr :strided :last)
                                      (byte-size~ (parent~ ,v-form))
                                      (address~ (parent~ ,v-form))
                                      ,offset-form
                                      ,stride-form
                                      (~ (extents~ ,v-form) 0)
                                      (length~ ,v-form))))
        (log:debug "224: AoS view of ~s member ~s (size ~d, offset ~d, struct ~d, align ~s) => ~s"
                   struct member-name msize moff ssize align form)
        form))))

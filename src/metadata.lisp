;;;; Crisp - Lisp for Developing GPU Kernels
;;;; Copyright (c) 2025 Christopher Perkins
;;;;
;;;; Licensed under the Apache License v2.0 with LLVM Exceptions. See LICENSE file in the project root.
;;;; SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

;; src/metadata.lisp
(in-package :crisp.compiler)

;;; ---- migrated from overlays/crisp-compiler-overlay.lisp (endeavour 152) ----

(defun %module-uses-cluster-reach-p ()
  "T if anything in this module multicasts a load or declares a :mode :cluster barrier.

   Both tables are populated during analysis and cleared per module, so by serialization time
   they are a complete record of whether the module's kernels depend on peers."
  (or (plusp (hash-table-count *tma-copy-multicast*))
      (plusp (hash-table-count *cluster-barrier-bindings*))))


;;; =========================================================
;;; Metadata Generation (.metacrisp)
;;; =========================================================

;; *EMIT-METADATA* lives in src/types/registry.lisp, which crisp.asd loads 21 files EARLIER.  The
;; duplicate defvar that stood here was a silent no-op; its (better) docstring moved to registry.

;;; Validators
;;; ----------

(defun validate-metadata-def-type (metadata-path type-name target-type)
  (unless (probe-file metadata-path)
    (log:error "Metadata file not found: ~a" metadata-path)
    (return-from validate-metadata-def-type nil))

  (let ((content (uiop:read-file-forms metadata-path)))
    (let* ((aliases-form (find :aliases content :key #'car))
           (definitions (cdr aliases-form)))
      (dolist (def definitions)
        (when (and (string-equal (symbol-name (first def)) "def-type")
                   (string-equal (symbol-name (second def)) (symbol-name type-name))
                   (string-equal (symbol-name (third def)) (symbol-name target-type)))
              (return-from validate-metadata-def-type t)))

      (log:error "Metadata Validation Failed: Could not find alias ~a -> ~a" type-name target-type)
      nil)))

(defun validate-01-aliases (metadata-path)
  (validate-metadata-def-type metadata-path 'iii 'int))

(defun validate-struct-presence (metadata-path expected-structs &key (unexpected-structs nil))
  (unless (probe-file metadata-path)
    (log:error "Metadata file not found: ~a" metadata-path)
    (return-from validate-struct-presence nil))

  (let ((content (uiop:read-file-forms metadata-path)))
    (let* ((structs-form (find :structs content :key #'car))
           (definitions (cdr structs-form))
           (found-names (mapcar #'second definitions)))
      (dolist (un unexpected-structs)
        (when (member (symbol-name un) found-names :test #'string-equal :key #'symbol-name)
              (log:error "Validation Failed: Found unexpected struct ~a" un)
              (return-from validate-struct-presence nil)))

      (let ((current-ptr found-names))
        (dolist (ex expected-structs)
          (let ((pos (position (symbol-name ex) current-ptr :test #'string-equal :key #'symbol-name)))
            (unless pos
              (log:error "Validation Failed: Expected struct ~a not found (or out of order). Remaining: ~a" ex current-ptr)
              (return-from validate-struct-presence nil))
            (setf current-ptr (subseq current-ptr (1+ pos))))))
      t)))

(defun validate-04-basic-struct (metadata-path)
  (validate-struct-presence metadata-path '(point) :unexpected-structs '(skipped)))

(defun validate-06-nested-structs (metadata-path)
  (validate-struct-presence metadata-path '(point rect)))

;;; Dependency Collection
;;; ---------------------

;; Endeavour 222 -- soa-vector.
(defparameter *soa-vector-physical-width* 7
  "Endeavour 222: ABI slots of a soa-vector parameter: PTR, BYTE_SIZE, OFFSET, START, LENGTH,
   PITCH, STRIDE (the storage parent exploded, then the five ulong fields of the record).")

(defun collect-kernel-dependencies (kernel-names)
  "Returns (values used-aliases used-structs) for KERNEL-NAMES: the def-type aliases and structs their
   declared parameter types reach, for the .metacrisp.

   Endeavour 220: after the original walk, every specialization of a templated alias in a declared
   parameter type, e.g. (in-vec float :compact), is NAMED (%220-name-template-alias-applications) and the
   name marked used, so :aliases carries it.  The name's target is fully expanded, so nothing further is
   needed for it; specializations inside other aliases' targets are expanded by serialize-aliases.
   Endeavour 222: a soa-vector's own record is not collected (like storage and cell).
   Endeavour 225 (BUG 203): the kernels' implicit scratch params are walked too, so a struct used only
   as a scratch tile's element is listed."
  (let ((used-aliases (make-hash-table :test 'eq))
        (used-structs (make-hash-table :test 'eq))
        (seen-types (make-hash-table :test 'equal))
        (work-list nil))

    (dolist (k-name kernel-names)
      (let ((sigs (gethash k-name *function-table*)))
        (let ((declared-types (gethash k-name *kernel-declared-signatures*)))
          (if declared-types
              (dolist (param-pair declared-types)
                (let ((t-spec (if (consp param-pair) (cdr param-pair) param-pair)))
                  (push t-spec work-list)))
              (dolist (sig sigs)
                (dolist (param-def (function-signature-parameters sig))
                  (let ((param-type (parameter-def-type param-def)))
                    (push param-type work-list)))))))
      ;; Endeavour 225 (BUG 203): the types of the kernel's IMPLICIT scratch params too.  A struct used
      ;; only as a scratch tile's element -- (make-scratch-vector sample 4) -- reached no declared
      ;; type, so :structs omitted it and nothing on the host could size the tile.
      ;; (The signature's implicit params, the source metadata's :implicit-params is written from.)
      (dolist (sig (gethash k-name *function-table*))
        (dolist (pd (function-signature-implicit-parameters sig))
          ;; Only the tile's ELEMENT type: the tile's own tensor / storage records are not the
          ;; host's business (the hoists skip TENSOR_ / STORAGE_ records anyway), and listing them
          ;; would change the metadata of every kernel with a scratch tile.
          (let* ((ty (parameter-def-type pd))
                 (elem (and (consp ty) (second ty))))
            (when elem
              (log:debug "225: ~a implicit param ~a : element ~s -> struct collection"
                         k-name (parameter-def-name pd) elem)
              (push elem work-list))))))

    (loop while work-list do
            (let ((type-spec (pop work-list)))
              (unless (gethash type-spec seen-types)
                (setf (gethash type-spec seen-types) t)
                (when (and (symbolp type-spec) (string-equal (symbol-name type-spec) "&OUT")))
                (cond
                 ((symbolp type-spec)
                   ;; Handle type aliases (def-type)
                   (let ((target (gethash type-spec *crisp-type-aliases*)))
                     (when target
                           (setf (gethash type-spec used-aliases) t)
                           (push target work-list)))

                   ;; Resolve derived types to their base type for struct lookup
                   ;; This ensures the base struct is included in metadata, not the derived type
                   (let* ((base-type (get-type-base type-spec))
                          ;; Package-agnostic struct lookup
                          (def-direct (gethash base-type *crisp-structs*))
                          (def-alt (when (and (not def-direct) (symbolp base-type))
                                     (gethash (intern (symbol-name base-type)
                                                      (find-package :crisp-language))
                                              *crisp-structs*)))
                          (def (or def-direct def-alt))
                          ;; Use the actual key that was found
                          (struct-key (if def-direct base-type
                                        (intern (symbol-name base-type)
                                                (find-package :crisp-language)))))
                     (when def
                           ;; Register the BASE struct, not the derived type
                           (setf (gethash struct-key used-structs) t)
                           (loop for (name m-type) in (crisp-struct-definition-members def)
                                 do (push m-type work-list)))))
                 ((consp type-spec)
                   (dolist (sub (rest type-spec))
                     (push sub work-list))
                   (let* ((canon (canonicalize-type-specifier type-spec))
                          (base (first canon))
                          (args (rest canon)))
                     (when (symbolp base)
                           (let ((mangled (mangle-template-struct-name base args)))
                             (when (and (gethash mangled *crisp-structs*)
                                        (not (string-equal (symbol-name mangled) "STORAGE"))
                                        (not (alexandria:starts-with-subseq "CELL_" (symbol-name mangled)))
                                        ;; Endeavour 222: a soa-vector is a storage handle, not a user
                                        ;; record -- its element struct is reached through its arguments.
                                        (not (alexandria:starts-with-subseq "SOA-VECTOR_" (symbol-name mangled))))
                                   (push mangled work-list))))))))))
    ;; Endeavour 220: name each specialization in a declared parameter type, and mark the name used.
    (labels ((visit (spec)
               (cond
                 ((%220-template-alias-application-p spec)
                  (let ((name (%220-name-template-alias-applications spec)))
                    (log:debug "220: ~a uses specialization ~s -> ~a" kernel-names spec name)
                    (setf (gethash name used-aliases) t)))
                 ((consp spec) (mapc #'visit spec)))))
      (dolist (k-name kernel-names)
        (let ((declared-types (gethash k-name *kernel-declared-signatures*)))
          (if declared-types
              (dolist (param-pair declared-types)
                (visit (if (consp param-pair) (cdr param-pair) param-pair)))
              (dolist (sig (gethash k-name *function-table*))
                (dolist (param-def (function-signature-parameters sig))
                  (visit (parameter-def-type param-def))))))))
    (values used-aliases used-structs)))

(defun sort-structs-by-dependency (struct-names)
  (let ((sorted nil)
        (visited (make-hash-table :test 'eq))
        (temp-visited (make-hash-table :test 'eq)))

    (labels ((visit (name)
                    (cond
                     ((gethash name temp-visited)
                       (log:warn "Circular struct dependency detected involving ~a" name))
                     ((not (gethash name visited))
                       (setf (gethash name temp-visited) t)
                       (let ((def (gethash name *crisp-structs*)))
                         (when def
                               (dolist (member (crisp-struct-definition-members def))
                                 (let ((type (second member)))
                                   (let ((base-type (resolve-type-alias type)))
                                     (loop while (and (consp base-type)
                                                      (or (eq (first base-type) 'cell)
                                                          (eq (first base-type) 'vector)
                                                          (eq (first base-type) 'array)))
                                           do (setf base-type (if (consp (second base-type))
                                                                  (second base-type)
                                                                  (resolve-type-alias (second base-type)))))
                                     (when (and (symbolp base-type) (gethash base-type *crisp-structs*))
                                           (visit base-type)))))))
                       (setf (gethash name temp-visited) nil)
                       (setf (gethash name visited) t)
                       (push name sorted)))))
      (dolist (n struct-names)
        (visit n)))
    (nreverse sorted)))

;;; Serialization
;;; -------------

(defun strip-package-qualifiers (type-spec)
  "Recursively strips package qualifiers from symbols in a type specification.
   Returns the type spec with bare symbol names (no CRISP.COMPILER:: prefixes).
   
   Examples:
     CRISP.COMPILER:INT -> INT
     (CRISP.COMPILER:CELL CRISP.COMPILER:FLOAT :GLOBAL :READ-WRITE) 
       -> (CELL FLOAT :GLOBAL :READ-WRITE)
     (C-POINTER ADDRESS-SPACE GLOBAL) -> (C-POINTER ADDRESS-SPACE GLOBAL)"
  (cond
   ;; Nil/empty
   ((null type-spec) nil)

   ;; Keyword: preserve as-is (e.g. :global, :read-write, :compact)
   ((keywordp type-spec) type-spec)

   ;; Symbol: strip package, return just name as unqualified symbol
   ((symbolp type-spec)
     (intern (symbol-name type-spec) :crisp-language))

   ;; String: return as-is
   ((stringp type-spec) type-spec)

   ;; Number: return as-is
   ((numberp type-spec) type-spec)

   ;; List: recursively process each element
   ((consp type-spec)
     (mapcar #'strip-package-qualifiers type-spec))

   ;; Fallback
   (t type-spec)))

(defun print-without-packages (obj stream)
  "Prints an object to stream without any package qualifiers.
   Uses *package* context to avoid printing qualifiers."
  (let ((*package* (find-package :crisp-language))
        (*print-case* :downcase))
    (prin1 obj stream)))

;;;; ----------------------------------------------------------------------
;;;; Endeavour 220 -- named specializations of templated aliases in the .metacrisp
;;;; See tests/spec/220-in-out-xxxx/in-out-xxxx.md.
;;;; ----------------------------------------------------------------------

(defun %220-specialization-name (spec)
  "Endeavour 220.  The implicit name of the specialization SPEC: the alias name and every argument
   (flattened) joined by underscores, in the alias's package -- (in-vec float :compact) =>
   IN-VEC_FLOAT_COMPACT, (in-vec float :compact :cache (:streaming :prefetch 256)) =>
   IN-VEC_FLOAT_COMPACT_CACHE_STREAMING_PREFETCH_256.  Mirrors the POINT_INT naming of templated structs.
   Endeavour 240: the arguments' type-function calls are resolved first, so (out-vec (unsigned-of long)
   :compact) is named OUT-VEC_ULONG_COMPACT, as the program spelled with ulong names it."
  (setf spec (%240-resolve-calls spec))
  (let ((parts nil))
    (labels ((walk (x)
               (cond ((consp x) (mapc #'walk x))
                     ((null x) (push "NIL" parts))
                     ((symbolp x) (push (symbol-name x) parts))
                     ((stringp x) (push x parts))
                     (t (push (princ-to-string x) parts)))))
      (walk (rest spec)))
    (intern (format nil "~a~{_~a~}" (symbol-name (first spec)) (nreverse parts))
            (or (symbol-package (first spec)) (find-package :crisp-language)))))

(defun %220-expand-specializations (spec)
  "Endeavour 220.  SPEC with every specialization of a def-type alias replaced, recursively, by its full
   expansion (%220-expand-template-alias-application) -- no names.  (out-vec float :compact) =>
   (vector float :align :compact :address-space :global).  Used for alias TARGETS in the .metacrisp."
  (cond ((%220-template-alias-application-p spec)
         (%220-expand-specializations (%220-expand-template-alias-application spec)))
        ((consp spec) (mapcar #'%220-expand-specializations spec))
        (t spec)))

(defun %220-name-template-alias-applications (spec)
  "Endeavour 220.  SPEC with every specialization of a def-type alias replaced by a NAMED plain alias,
   e.g. (in-vec float :compact) => IN-VEC_FLOAT_COMPACT, registered in *crisp-type-aliases* /
   *crisp-template-aliases* exactly as a plain def-type would be, with its FULL expansion as the target
   (%220-expand-specializations).  Used for a parameter's :type in the .metacrisp.
   Idempotent: a name already registered with the same expansion is reused; a clash with a DIFFERENT
   expansion (a user alias that happens to carry the generated name) gets a numeric suffix."
  (cond
    ((%220-template-alias-application-p spec)
     (let* ((expanded (%220-expand-specializations spec))
            (base     (%220-specialization-name spec))
            (name     base))
       (loop for n from 2
             for existing = (gethash name *crisp-type-aliases*)
             while (and existing (not (equal existing expanded)))
             do (log:warn "220: alias name ~a is taken by a different type ~s; trying a suffix" name existing)
                (setf name (intern (format nil "~a_~d" (symbol-name base) n) (symbol-package base))))
       (unless (gethash name *crisp-type-aliases*)
         (log:debug "220: naming specialization ~s as ~a = ~s" spec name expanded)
         (setf (gethash name *crisp-type-aliases*) expanded)
         (setf (gethash name *crisp-template-aliases*) (cons nil expanded)))
       name))
    ((consp spec) (mapcar #'%220-name-template-alias-applications spec))
    (t spec)))

;;;; ----------------------------------------------------------------------
;;;; Endeavour 202 -- a derived numeric type is its primitive in metadata
;;;; See tests/spec/202-derived-through-handles/derived-through-handles.md.
;;;; ----------------------------------------------------------------------

(defun %host-visible-type (type-spec)
  "TYPE-SPEC with every derived NUMERIC type replaced by its primitive.  A hoist reads metadata alone
   and has no type registry, so `(vector q-c ..)` reached the generated C++ as an undeclared `q_c`
   (endeavour 202).  The primitive is the true host ABI.  Derived STRUCT types are left alone: their
   name is what the host's struct lookup wants.
   Endeavour 220: first, every specialization of a templated alias, e.g. (in-vec float :compact), is
   replaced by its implicit NAME (%220-name-template-alias-applications): a metacrisp reader resolves
   alias names only."
  (setf type-spec (%220-name-template-alias-applications type-spec))
  (cond ((consp type-spec) (mapcar #'%host-visible-type type-spec))
        ((and type-spec (symbolp type-spec) (not (keywordp type-spec))
              (not (eq (get-type-base type-spec) type-spec)))
         (let* ((base (get-type-base type-spec))
                (ct (gethash base *crisp-types*)))
           (if (and ct (member (crisp-type-category ct) '(:signed-int :unsigned-int :float)))
               (progn (log:debug "%host-visible-type: ~a -> ~a" type-spec base) base)
               type-spec)))
        (t type-spec)))

(defun serialize-aliases (stream aliases-hash)
  "Writes the .metacrisp (:aliases ..) section: one (def-type NAME TARGET) per alias in ALIASES-HASH,
   sorted by name, TARGET in its host-visible form (%host-visible-type).

   Endeavour 220: TARGET is written with every specialization of a templated alias fully expanded
   (%220-expand-specializations), never as a name -- the L0 hoist emits a C++ typedef for an alias whose
   target is a symbol, which is right for (def-type iii int) and wrong for a storage handle."
  (format stream "(:aliases~%")
  (let ((aliases (alexandria:hash-table-keys aliases-hash)))
    (setf aliases (sort aliases #'string< :key #'symbol-name))
    (dolist (alias aliases)
      (let ((target (gethash alias *crisp-type-aliases*)))
        (format stream "  (def-type ~a " (strip-package-qualifiers alias))
        (print-without-packages (%host-visible-type (%220-expand-specializations target)) stream)
        (format stream ")~%"))))
  (format stream "  )~%~%"))



(defun %serialize-records (stream structs-hash)
  "Emits the (:records ...) section for user-defined records found in STRUCTS-HASH.
   Only runtime members are emitted (no :c-t members). Brand types resolved to base."
  (let ((record-names
          (loop for name being the hash-keys of structs-hash
                when (let* ((type-rec (or (gethash name *crisp-types*)
                                          (gethash (intern (symbol-name name) :crisp-language)
                                                   *crisp-types*))))
                       (and type-rec (eq (crisp-type-category type-rec) :record)))
                collect name)))
    (when record-names
      (format stream "(:records~%")
      (let ((sorted-names (sort-structs-by-dependency record-names)))
        (dolist (name sorted-names)
          (let ((def (gethash name *crisp-structs*)))
            (when def
              (format stream "  (def-record ~a" (strip-package-qualifiers name))
              (dolist (m (crisp-struct-definition-members def))
                (let* ((member-name (first m))
                       (member-type (second m))
                       (member-tag  (third m)))
                  ;; Skip :c-t compile-time members
                  (unless (eq member-tag :c-t)
                    (let* ((brand-def  (is-brand-type-p member-type))
                           (final-type (if brand-def
                                           (brand-definition-base-type brand-def)
                                           member-type)))
                      (format stream " (~a ~a)"
                        (strip-package-qualifiers member-name)
                        (strip-package-qualifiers final-type))))))
              (format stream ")~%")))))
      (format stream "  )~%~%"))))





;;; -----------------------------------------------------------------------
;;; def-struct c-t members are compile-time constants, NOT part of the
;;; struct memory layout (compute-native-layout already excludes them).
;;; The metacrisp :structs section must reflect the actual runtime layout
;;; so the C++ hoist generates the correct sizeof() and field assignments.
;;; -----------------------------------------------------------------------

;; src/metadata.lisp
(defun serialize-structs (stream structs-hash)
  "Emits (:records ...) for def-records and (:structs ...) for def-structs.
   Records are split into their own section; brand and :c-t members handled.
   For def-structs: c-t members are excluded (they are compile-time constants
   not in the runtime memory layout)."
  ;; Records section first
  (%serialize-records stream structs-hash)
  ;; Then structs section (non-record types only)
  (let ((struct-names
          (loop for name being the hash-keys of structs-hash
                unless (let* ((type-rec (or (gethash name *crisp-types*)
                                            (gethash (intern (symbol-name name) :crisp-language)
                                                     *crisp-types*))))
                          (and type-rec (eq (crisp-type-category type-rec) :record)))
                collect name)))
    (format stream "(:structs~%")
    (let ((sorted-names (sort-structs-by-dependency struct-names)))
      (dolist (name sorted-names)
        (let ((def (gethash name *crisp-structs*)))
          (when def
            (format stream "  (def-struct ~a" (strip-package-qualifiers name))
            (dolist (m (crisp-struct-definition-members def))
              ;; Skip compile-time members — they are not part of the runtime layout
              (unless (and (consp m) (eq (third m) :c-t))
                (let* ((member-name (first m))
                       (member-type (second m))
                       (brand-def   (is-brand-type-p member-type))
                       (final-type  (if brand-def
                                        (brand-definition-base-type brand-def)
                                        member-type)))
                  (format stream " (~a ~a)"
                    (strip-package-qualifiers member-name)
                    (strip-package-qualifiers final-type)))))
            (format stream ")~%")))))
    (format stream "  )~%~%")))


(defun extract-defined-kernels (forms)
  (let ((names nil))
    (dolist (f forms)
      (when (and (consp f) (eq (first f) 'def-kernel))
            (push (second f) names)))
    (nreverse names)))

;;; Main Entry Point
;;; ----------------



(defun %only-forward-kernels (names)
  "Removes AD-minted backward twins from NAMES.

   A name is dropped only when it is <OTHER>_GRAD *and* <OTHER> is itself in
   NAMES -- i.e. it is the backward companion of a kernel we are already
   emitting.  This keeps the forms path and the *COMPILED-KERNELS* fallback
   producing the same set of sidecars.  See BUG 042."
  (remove-if (lambda (k)
               (let ((n (symbol-name k)))
                 (and (> (length n) 5)
                      (string= "_GRAD" (subseq n (- (length n) 5)))
                      (find (subseq n 0 (- (length n) 5)) names
                            :key #'symbol-name :test #'string=))))
             names))

(defun generate-metadata-for-file (input-path output-path &key (output-targets nil) (source-file nil) (forms nil))
  "Generates .metacrisp sidecar files for each kernel in INPUT-PATH.
   In differentiate mode (*differentiate-p*), generates metadata for the backward
   (_GRAD) kernel rather than the forward kernel, while preserving the file-name
   convention established by main.lisp (output-path already carries the _grad prefix).

   When FORMS is supplied the kernel list is read from the source forms.  When it
   is not (the --single-pass path), it falls back to *COMPILED-KERNELS* -- the
   kernels registered by the DEF-KERNEL macro -- NOT to *FUNCTION-TABLE*, which
   holds every function including compiler internals and produced one bogus
   .metacrisp per accessor.  That fallback is filtered through
   %ONLY-FORWARD-KERNELS so AD-minted K_GRAD twins do not each get a sidecar of
   their own.  See BUG 042."
  (let ((kernel-names (if forms
                          (extract-defined-kernels forms)
                          (%only-forward-kernels (reverse *compiled-kernels*))))
        (generated-files nil))

    (let ((src-path (or source-file
                        (namestring input-path))))

      (when (null kernel-names)
        (multiple-value-bind (aliases structs)
            (collect-kernel-dependencies nil)
          (declare (ignore aliases structs))
          (with-open-file (stream output-path :direction :output :if-exists :supersede)
            (format stream ";; generated by crisp-compile~%~%")))
        (push output-path generated-files))

      (dolist (k kernel-names)
        ;; In differentiate mode, look up the backward kernel (k_GRAD) for all content.
        ;; The file name still uses k, because output-path already has the _grad prefix
        ;; added by main.lisp, giving e.g. "01-multiply_grad_cell_mult.metacrisp".
        (let* ((effective-k (if *differentiate-p*
                                (intern (format nil "~a_GRAD" (symbol-name k))
                                        (symbol-package k))
                                k))
               (final-path (make-pathname
                             :name (format nil "~a_~a"
                                           (pathname-name output-path)
                                           (string-downcase (symbol-name k)))
                             :type "metacrisp"
                             :defaults output-path)))

          ;; Fix up backward kernel's declared types before serialization:
          ;; resolve aliases to inline types and correct cell access modes.
          (when *differentiate-p*
            (%bwd-fixup-declared-types effective-k))

          (multiple-value-bind (aliases structs)
              (collect-kernel-dependencies (list effective-k))
            (with-open-file (stream final-path :direction :output :if-exists :supersede)
              (format stream ";; generated by crisp-compile~%~%")
              (serialize-aliases stream aliases)
              (serialize-structs stream structs)
              ;; Endeavor 130 Phase 5: carry the ACTIVE hardware profile (only the
              ;; selected one) into the metacrisp for the hoist / runtime compilation.
              (%hp-serialize-active-profile stream)
              ;; Endeavour 230: the value each def-parameter was compiled with.
              (%230-serialize-parameters stream)
              (serialize-kernels stream (list effective-k)
                                 :source src-path
                                 :output-targets output-targets)))

          (push final-path generated-files)))

      (nreverse generated-files))))


(defun get-physical-width (type)
  "Returns the number of physical ABI slots for TYPE.
   Cell -> 3, Storage -> 2, user-defined records -> recursively counted, others -> 1.
   BUG 133 (endeavour 190): an (ARRAY ELEM N) parameter is N x ELEM's width -- codegen passes each
   element as its own kernel parameter."
  (cond
   ;; Endeavour 222: a soa-vector -- PTR, BYTE_SIZE, OFFSET, START, LENGTH, PITCH, STRIDE.
   ((%soa-vector-parts type) *soa-vector-physical-width*)
   ((%storage-handle-type-p type)
     (let* ((canonical (canonicalize-type-specifier type))
            (base (if (consp canonical) (first canonical) canonical)))
       (cond
        ((and (symbolp base) (string-equal (symbol-name base) "CELL"))
          3)
        ((and (symbolp base) (string-equal (symbol-name base) "TENSOR"))
          ;; 2 (ptr + byte-size) + 3N (offsets, strides, extents) + 1 (length) = 3N+3
          (let ((n (if (integerp (third canonical))
                       (third canonical)
                       (parse-integer (symbol-name (third canonical))))))
            (+ 3 (* 3 n))))
        (t 1))))
   ((or (and (symbolp type) (string-equal (symbol-name type) "STORAGE"))
        (and (consp type) (string-equal (symbol-name (car type)) "STORAGE")))
     2)
   ((%user-record-type-p type)
     (length (%enumerate-physical-types type)))
   ((nth-value 1 (%physical-array-split type))
     (length (%enumerate-physical-types type)))
   (t 1)))




(defun generate-physical-signature (sig-or-params)
  "Generates the physical ABI signature from kernel parameters.
   Records are flattened to primitive scalar entries.
   Fixed: tensor address-space is at (fourth canonical) in the positional 6-tuple.
   BUG 133 (endeavour 190): an (ARRAY ELEM N) parameter is flattened like a record's array member --
   one entry per element, as codegen passes them."
  (let ((params (if (typep sig-or-params 'function-signature)
                    (append (function-signature-implicit-parameters sig-or-params)
                      (function-signature-parameters sig-or-params))
                    sig-or-params))
        (physical-args nil)
        (current-index 0))
    (dolist (param params)
      (let ((type (if (typep param 'parameter-def)
                      (parameter-def-type param)
                      param)))
        (unless (and (symbolp type) (string-equal (symbol-name type) "&OUT"))
          (cond
           ;; Endeavour 222: a soa-vector, before the record branch (its mangled name is a record).
           ;; ABI: PTR, BYTE_SIZE, OFFSET, START, LENGTH, PITCH, STRIDE.
           ((%soa-vector-parts type)
             (let* ((as (or (second (%soa-vector-parts type)) :global))
                    (ptr-type (strip-package-qualifiers `(c-pointer :address-space ,as))))
               (push (list current-index ptr-type) physical-args) (incf current-index)
               (dotimes (_ (1- *soa-vector-physical-width*))
                 (push (list current-index (strip-package-qualifiers 'ulong)) physical-args) (incf current-index))))
           ((or (and (symbolp type) (string-equal (symbol-name type) "STORAGE"))
                (and (consp type) (string-equal (symbol-name (car type)) "STORAGE")))
             (push (list current-index (strip-package-qualifiers '(c-pointer address-space global))) physical-args)
             (incf current-index)
             (push (list current-index (strip-package-qualifiers 'ulong)) physical-args)
             (incf current-index))
           ((%storage-handle-type-p type)
             (let* ((canonical (canonicalize-type-specifier type))
                    (base (if (consp canonical) (first canonical) canonical)))
               (cond
                ((and (symbolp base) (string-equal (symbol-name base) "CELL"))
                  (push (list current-index (strip-package-qualifiers 'ulong)) physical-args)
                  (incf current-index)
                  (push (list current-index (strip-package-qualifiers 'voidp)) physical-args)
                  (incf current-index)
                  (push (list current-index (strip-package-qualifiers 'ulong)) physical-args)
                  (incf current-index))
                ((and (symbolp base) (string-equal (symbol-name base) "TENSOR"))
                  ;; ABI: PTR, BYTE_SIZE, OFF_0..N-1, STR_0..N-1, EXT_0..N-1, LENGTH
                  (let* ((n (if (integerp (third canonical))
                                (third canonical)
                                (parse-integer (symbol-name (third canonical)))))
                         ;; 6-tuple: (tensor elem N ADDR aln ct) — addr positionally at index 3
                         (as (or (fourth canonical) :global))
                         (ptr-type (strip-package-qualifiers `(c-pointer :address-space ,as))))
                    (push (list current-index ptr-type) physical-args) (incf current-index)
                    (push (list current-index (strip-package-qualifiers 'ulong)) physical-args) (incf current-index)
                    (dotimes (_ n)
                      (push (list current-index (strip-package-qualifiers 'ulong)) physical-args) (incf current-index))
                    (dotimes (_ n)
                      (push (list current-index (strip-package-qualifiers 'ulong)) physical-args) (incf current-index))
                    (dotimes (_ n)
                      (push (list current-index (strip-package-qualifiers 'ulong)) physical-args) (incf current-index))
                    (push (list current-index (strip-package-qualifiers 'ulong)) physical-args) (incf current-index)))
                (t
                  (push (list current-index (strip-package-qualifiers type)) physical-args)
                  (incf current-index)))))
           ((or (%user-record-type-p type)
                (nth-value 1 (%physical-array-split type)))
             (dolist (prim-type (%enumerate-physical-types type))
               (push (list current-index (strip-package-qualifiers prim-type)) physical-args)
               (incf current-index)))
           (t
             (push (list current-index (strip-package-qualifiers type)) physical-args)
             (incf current-index))))))
    (nreverse physical-args)))

(defun validate-14-physical-signature (paths)
  (let ((meta-path (find "complex_signature_kernel.metacrisp" paths :test #'search :key #'namestring)))
    (unless meta-path
      (return-from validate-14-physical-signature nil))
    (let ((content (uiop:read-file-forms meta-path)))
      (let* ((kernels (find :kernels content :key #'car))
             (k-def (block find-kernel
                      (dolist (k (cdr kernels))
                        (when (string-equal (getf k :name) "complex_signature_kernel")
                              (return-from find-kernel k))))))
        (unless k-def
          (return-from validate-14-physical-signature nil))
        (let ((phys-sig (getf k-def :physical-signature)))
          (labels ((loose-equal (a b)
                                (cond ((and (symbolp a) (symbolp b))
                                        (string-equal (symbol-name a) (symbol-name b)))
                                      ((and (consp a) (consp b))
                                        (and (loose-equal (car a) (car b))
                                             (loose-equal (cdr a) (cdr b))))
                                      (t (equal a b)))))
            (unless (and (= (length phys-sig) 7)
                         (loose-equal (nth 0 phys-sig) '(0 FLOAT))
                         (loose-equal (nth 1 phys-sig) '(1 (C-POINTER ADDRESS-SPACE GLOBAL)))
                         (loose-equal (nth 2 phys-sig) '(2 ULONG))
                         (loose-equal (nth 3 phys-sig) '(3 ULONG))
                         (loose-equal (nth 4 phys-sig) '(4 (C-POINTER ADDRESS-SPACE GLOBAL)))
                         (loose-equal (nth 5 phys-sig) '(5 ULONG))
                         (loose-equal (nth 6 phys-sig) '(6 ULONG)))
              (return-from validate-14-physical-signature nil))))
        t))))




(defun %reduction-launch-init-for (kernel-name param-name)
  "Endeavour 179.  The :launch-init plist recorded for KERNEL-NAME's parameter PARAM-NAME, or NIL."
  (gethash (cons (string-upcase (string kernel-name)) (string-downcase (string param-name)))
           *reduction-launch-init*))

(defun %208-param-block-info (type)
  "Endeavour 208 phase 4.  The block plist when the parameter TYPE is a matrix of a microfloat block."
  (let ((c (ignore-errors (canonicalize-type-specifier type))))
    (and (consp c) (symbolp (first c)) (string-equal (symbol-name (first c)) "TENSOR")
         (%208-block-info (second c)))))

(defun generate-declared-signature-base (sig &optional declared-params)
  "Generates the declared-signature plist for a kernel's metadata.
   Omits :access — storage handles are always treated as read-write by hoist code.

   Endeavour 208: generate-declared-signature (below) wraps this; it adds :microfloat to a block
   operand and its scales vector."
  (let ((declared-args nil)
        (current-phys-index 0)
        (out-mode nil)
        (params-to-use (or declared-params (function-signature-parameters sig))))

    ;; Count implicit params
    (dolist (p (function-signature-implicit-parameters sig))
      (incf current-phys-index (get-physical-width (parameter-def-type p))))

    (dolist (param-def params-to-use)
      (let* ((name (if (consp param-def) (car param-def) (parameter-def-name param-def)))
             (type (if (consp param-def) (cdr param-def) (parameter-def-type param-def))))

        (if (and (symbolp name) (string-equal (symbol-name name) "&OUT"))
            (setf out-mode t)
            (let* ((width (get-physical-width type))
                   (start current-phys-index)
                   (end (+ start (max 0 (1- width))))
                   (entry (list :name (string-downcase (symbol-name name)))))

              (setf entry (append entry (list :type (strip-package-qualifiers (%host-visible-type type)))))
              (setf entry (append entry (list :direction (if out-mode :out :in))))

              (when (%storage-handle-type-p type)
                (let* ((canonical (canonicalize-type-specifier type))
                       (base (if (consp canonical) (first canonical) canonical))
                       (is-cell   (and (symbolp base) (string-equal (symbol-name base) "CELL")))
                       (is-tensor (and (symbolp base) (string-equal (symbol-name base) "TENSOR")))
                       ;; CELL 3-tuple:   (cell elem ADDR)         — addr at index 2
                       ;; TENSOR 6-tuple: (tensor elem N ADDR aln ct) — addr at index 3
                       (as (if (and (consp canonical) is-cell (>= (length canonical) 3))
                               (nth 2 canonical)
                               (if (consp canonical)
                                   (let ((found (member :address-space canonical)))
                                     (if found (second found) :global))
                                   :global))))
                  (setf entry (append entry (list :address-space as)))
                  (when is-tensor
                    (let* ((n (if (integerp (third canonical))
                                  (third canonical)
                                  (parse-integer (symbol-name (third canonical)))))
                           ;; TENSOR 6-tuple: (tensor T N addr ALN ct) — aln at index 4
                           (alg (or (nth 4 canonical) :compact)))
                      (setf entry (append entry (list :rank n :align alg)))))))

              ;; Endeavour 222: a soa-vector carries its address space and align, like a tensor.
              (let ((soa (%soa-vector-parts type)))
                (when soa
                  (setf entry (append entry (list :address-space (or (second soa) :global)
                                                  :align (or (third soa) :compact)
                                                  ;; Endeavour 222 step 5: the layout plan, for the hoisters.
                                                  :soa-layout (%soa-layout-metadata (first soa)))))))
              ;; Endeavour 224: a vector of structs carries its element layout -- per member its
              ;; byte :start in the struct and its :step (the struct's size) -- for the runner.
              (let ((aos (ignore-errors (%224-aos-parts type))))
                (when (and aos (not (%soa-vector-parts type)))
                  (setf entry (append entry (list :aos-layout (%224-aos-layout-metadata (first aos)))))))
              (setf entry (append entry (list :range (list start end))))
              ;; 179: a reduction output the host must set to the identity before every launch.
              (let ((launch-init (%reduction-launch-init-for (function-signature-name sig) name)))
                (when launch-init
                  (setf entry (append entry (list :launch-init launch-init)))))
              (push entry declared-args)
              (incf current-phys-index width)))))
    (nreverse declared-args)))

(defun generate-declared-signature (sig &optional declared-params)
  "Endeavour 208 phase 4 wrapper.  The original entries, plus :microfloat on a parameter that holds a
   block's codes -- (:block :base :scale :vec :scales S :layout L) -- and on its scales vector --
   (:scales-of A :block .. :layout L) -- so the hoist sizes, fills and checks them (Q1 (b))."
  (let* ((entries (generate-declared-signature-base sig declared-params))
         (kname   (string-downcase (symbol-name (function-signature-name sig))))
         (decls   (gethash kname *208-scale-layouts*))
         (types   (loop for p in (or declared-params (function-signature-parameters sig))
                        for nm = (if (consp p) (car p) (parameter-def-name p))
                        unless (and (symbolp nm) (string-equal (symbol-name nm) "&OUT"))
                          collect (cons (string-downcase (symbol-name nm))
                                        (if (consp p) (cdr p) (parameter-def-type p))))))
    (if (null decls)
        entries
        (mapcar (lambda (e)
                  (let* ((nm   (getf e :name))
                         (info (%208-param-block-info (cdr (assoc nm types :test #'string=))))
                         (as-a (find nm decls :key (lambda (d) (getf d :of)) :test #'string=))
                         (as-s (find nm decls :key (lambda (d) (getf d :scales)) :test #'string=))
                         (s-of (and as-s (%208-param-block-info (cdr (assoc (getf as-s :of) types :test #'string=))))))
                    (flet ((blk (i) (list :block (string-downcase (getf i :name)) :base (string-downcase (getf i :base))
                                          :scale (string-downcase (getf i :scale)) :vec (getf i :vec))))
                      (cond ((and info as-a)
                             (append e (list :microfloat (append (blk info) (list :scales (getf as-a :scales) :layout (getf as-a :layout))))))
                            ((and as-s s-of)
                             (append e (list :microfloat (append (blk s-of) (list :scales-of (getf as-s :of) :layout (getf as-s :layout))))))
                            (t e)))))
                entries))))

(defun generate-implicit-signature (sig declared-params)
  "Generates the :implicit-params plist for metadata serialization.  Endeavor 140: the CUtensorMap
   descriptor's :swizzle now comes from *tma-resolved* (:128b for wgmma tiles) instead of hardcoded.
   Endeavour 207: a scratch entry's :type goes through %host-visible-type, as the declared
   signature's does, so a def-qint ring is sized and declared at its primitive's width.
   Endeavour 210: a :kind :tensor-map entry says how it is passed -- :address-space :param,
   :passing :by-value, :bytes 128, :align 64."
  (declare (ignore declared-params))
  (let ((implicit-args nil)
        (phys-index 0)
        (implicit-params (function-signature-implicit-parameters sig)))
    (dolist (param-def implicit-params)
      (let* ((name (parameter-def-name param-def))
             (type (parameter-def-type param-def))
             (width (get-physical-width type))
             (start phys-index)
             (end (+ phys-index width -1))
             (type-head (when (consp type) (symbol-name (first type)))))
        (cond
          ((and type-head (string-equal type-head "TENSOR-MAP"))
           (let ((info (gethash (cons (function-signature-name sig) name) *tma-resolved*)))
             ;; Endeavour 210: passed BY VALUE -- a host binds the 128-byte CUtensorMap itself
             ;; (kernelParams[i] = &map), not a device pointer to a copy.  (Key order kept from the
             ;; 210 overlay, which pushed these four onto the front.)
             (push (list :align +210-tensor-map-align+
                         :bytes +210-tensor-map-bytes+
                         :passing :by-value
                         :name (string-downcase (symbol-name name))
                         :kind :tensor-map
                         :describes (and (getf info :describes)
                                         (string-downcase (symbol-name (getf info :describes))))
                         :element-type (strip-package-qualifiers (%host-visible-type (getf info :element-type)))
                         :rank (getf info :rank)
                         :box-dims (getf info :box-dims)
                         :layout (or (getf info :layout) :row-major)
                         :swizzle (or (getf info :swizzle) :none)
                         :address-space :param
                         :range (list start end))
                   implicit-args)))
          (t
           (let ((address-space
                   (cond
                     ((and (consp type) (string-equal type-head "CELL") (>= (length type) 3))
                      (nth 2 type))
                     ((and (consp type) (member type-head '("TENSOR" "VECTOR" "MATRIX")
                                                :test #'string-equal)
                           (>= (length type) 4))
                      (nth 3 type))
                     (t :local)))
                 (size-expr (gethash name *implicit-scratch-size-expr-map*)))
             (push (list :name (string-downcase (symbol-name name))
                         :type (strip-package-qualifiers (%host-visible-type type))   ; 207
                         :size-expr size-expr
                         :address-space address-space
                         :range (list start end))
                   implicit-args))))
        (incf phys-index width)))
    (nreverse implicit-args)))


;; src/metadata.lisp  (REPLACES serialize-kernels -- 156: record the kernel's CHOSEN mma
;; lowering in the metacrisp, so a benchmark number can be attributed to a code path)
(defun %193-serialize-die-sites (stream)
  "Endeavour 193.  The (:die-sites ...) section: the record's global name and every site, oldest
   first, as (ID \"FILE\" LINE \"MESSAGE\"-or-NIL).  Nothing when the module cannot die."
  (when *die-sites*
    (format stream "(:die-sites :record \"__crisp_die_record\"~%  :sites (")
    (dolist (s (reverse *die-sites*))
      (format stream "~%    (~d ~s ~s ~s)" (first s) (or (second s) "?") (or (third s) 0) (fourth s)))
    (format stream "))~%")))

(defun %193-serialize-log-sites (stream)
  "Endeavour 193.  The (:log-sites ...) section: the log's global name, its data capacity in words,
   and every site, oldest first, as (ID \"FILE\" LINE PIECES).  Nothing when the module never logs."
  (when *log-sites*
    (format stream "(:log-sites :record \"__crisp_log\" :capacity-words ~d~%  :sites (" (%193-log-capacity-words))
    (dolist (s (reverse *log-sites*))
      (format stream "~%    (~d ~s ~s ~s)" (first s) (or (second s) "?") (or (third s) 0) (fourth s)))
    (format stream "))~%")))

(defun serialize-kernels (output-stream kernel-names &key source output-targets)
  "Emits the (:kernels ...) section of the metacrisp file.
   Extended to include :global-size, :local-size, :num-groups dispatch declarations.
   Endeavor 152: also emits :cluster-size (what the SOURCE asked for) and
   :effective-cluster-size (what codegen BUILT).  Both, deliberately -- a degraded
   cluster is otherwise indistinguishable from a working one."
  (when kernel-names
        (format output-stream "(:kernels~%")
        (dolist (k-name (sort (copy-list kernel-names) (function string<) :key (function symbol-name)))
          (let ((sigs (gethash k-name *function-table*))
                (blocks-to-emit nil))
            ;; Use only the FIRST signature (Pass 1 registered, Pass 2 updated)
            (dolist (actual-sig (list (first sigs)))
              (when actual-sig
                    (let* ((phys-sig-str (generate-physical-signature actual-sig))
                           (declared-types (gethash k-name *kernel-declared-signatures*))
                           (decl-sig-list (generate-declared-signature actual-sig declared-types))
                           (implicit-sig-list (generate-implicit-signature actual-sig declared-types))
                           (dispatch-info (gethash k-name *kernel-dispatch-declarations*))
                           (source-loc (if source source
                                           (namestring (uiop/filesystem:native-namestring (first (function-signature-source-location actual-sig)))))))

                      (push (list :name (string-downcase (symbol-name k-name))
                                  :source source-loc
                                  :output output-targets
                                  :phys phys-sig-str
                                  :decl decl-sig-list
                                  :impl implicit-sig-list
                                  :dispatch dispatch-info)
                            blocks-to-emit))))

            (setf blocks-to-emit (remove-duplicates (nreverse blocks-to-emit) :test (function equalp)))

            (dolist (blk blocks-to-emit)
              (let ((dispatch (getf blk :dispatch)))
                (format output-stream "  (:name ~s~%" (getf blk :name))
                (format output-stream "    :source ~s~%" (pathname (getf blk :source)))
                (when (getf blk :output) (format output-stream "    :output-targets ~s~%" (getf blk :output)))
                ;; Emit dispatch declarations before physical/declared signatures
                (let ((global-size-decl (getf dispatch :global-size))
                      (local-size-decl  (getf dispatch :local-size))
                      (num-groups-decl  (getf dispatch :num-groups))
                      (cluster-decl     (getf dispatch :cluster-size-decl))
                      (cluster-dims     (getf dispatch :cluster-size))
                      ;; Endeavour 156: which MMA LOWERING generated this kernel.  Recorded even
                      ;; when defaulted, so a benchmark row can be attributed to a code path -- a
                      ;; number you cannot attribute is not evidence.  Note this is the kernel's
                      ;; CHOSEN lowering, not the profile's :mma-lowerings capability list, which
                      ;; is a different thing that also appears in this file.
                      (mma-lowering     (getf dispatch :mma-lowering)))
                  (when global-size-decl
                    (format output-stream "    :global-size ")
                    (print-without-packages global-size-decl output-stream)
                    (format output-stream "~%"))
                  (when local-size-decl
                    (format output-stream "    :local-size ")
                    (print-without-packages local-size-decl output-stream)
                    (format output-stream "~%"))
                  (when num-groups-decl
                    (format output-stream "    :num-groups ")
                    (print-without-packages num-groups-decl output-stream)
                    (format output-stream "~%"))
                  (when mma-lowering
                    (format output-stream "    :mma-lowering ~s~%" mma-lowering))
                  ;; Endeavor 152.  BOTH are emitted on purpose:
                  ;;   :cluster-size            -- the declaration, as written
                  ;;   :effective-cluster-size  -- what codegen actually built
                  ;; They differ exactly when the kernel degraded, which is the one
                  ;; case a correctness test cannot see.
                  (when cluster-decl
                    (format output-stream "    :cluster-size ")
                    (print-without-packages cluster-decl output-stream)
                    (format output-stream "~%"))
                  ;; BUG 049: does this kernel actually USE its cluster's reach -- a
                  ;; multicast load or a :mode :cluster barrier?  The hoist needs to know,
                  ;; because padding the grid up to the cluster shape is safe for an ordinary
                  ;; clustered kernel (surplus blocks find no tiles and exit) and FATAL for one
                  ;; with reach: the padded blocks are still cluster members that a multicast
                  ;; addresses and a cluster barrier waits on, so they must not simply leave.
                  ;;
                  ;; Deliberately MODULE-scoped and therefore conservative: if any kernel in the
                  ;; module uses reach, every clustered kernel in it declines padding.  Precise
                  ;; per-kernel attribution would mean threading a flag through the whole
                  ;; analysis; over-refusing a kernel that gains nothing from its cluster anyway
                  ;; is the cheaper error, and it is an error in the safe direction.
                  (when (and cluster-dims (%module-uses-cluster-reach-p))
                    (format output-stream "    :cluster-reach t~%"))
                  (when cluster-dims
                    (format output-stream "    :effective-cluster-size ")
                    (print-without-packages (%effective-cluster-dims dispatch cluster-dims) output-stream)
                    (format output-stream "~%")))
                (format output-stream "    :physical-signature ~a~%" (getf blk :phys))
                (format output-stream "    :declared-signature ")
                (print-without-packages (getf blk :decl) output-stream)
                (format output-stream "~%")
                (when (getf blk :impl)
                      (format output-stream "    :implicit-params ")
                      (print-without-packages (getf blk :impl) output-stream)
                      (format output-stream "~%"))
                (format output-stream "  )~%"))))
        (format output-stream "  )~%")))
  ;; Endeavour 193: the die and log site tables (top-level sections; nothing when unused).
  (%193-serialize-die-sites output-stream)
  (%193-serialize-log-sites output-stream))


;;; =========================================================
;;; 050-differentiate-and-metadata: backward kernel metacrisp
;;; =========================================================


(defun %bwd-resolve-type (type-spec &optional new-access)
  "Resolves TYPE-SPEC alias to its inline form.
   NEW-ACCESS is accepted for signature compatibility but ignored."
  (declare (ignore new-access))
  (resolve-type-alias type-spec))

(defun %bwd-fixup-declared-types (bwd-k-name)
  "Reads BWD-K-NAME's entry in *kernel-declared-signatures*, resolves
   aliases to inline types, and updates the entry in place."
  (let ((raw-types (gethash bwd-k-name *kernel-declared-signatures*)))
    (when raw-types
      (let* ((semantic-types
              (mapcar (lambda (pair)
                        (let* ((p  (car pair))
                               (ts (cdr pair)))
                          (cond
                            ((and (symbolp p) (string-equal (symbol-name p) "&OUT"))
                             pair)
                            (t
                             (cons p (%bwd-resolve-type ts))))))
                      raw-types)))
        (setf (gethash bwd-k-name *kernel-declared-signatures*) semantic-types)
        semantic-types))))


;;;; ===========================================================================================
;;;; Endeavour 222 -- soa-vector.  tests/spec/222-soa-vector/soa-vector.md
;;;; ===========================================================================================

(defun %soa-vector-parts (type)
  "Endeavour 222: if TYPE is a soa-vector -- a list form, the canonical (soa-vector S addr align),
   or the mangled record name SOA-VECTOR_S_ADDR_ALIGN -- returns (list S ADDR ALIGN) with ADDR
   and ALIGN as keywords (NIL when unspecified).  Otherwise NIL."
  (flet ((kw (x) (and x (symbolp x) (intern (string-upcase (symbol-name x)) :keyword)))
         (soa-head-p (x) (and (consp x) (symbolp (first x)) (first x)
                              (string-equal (symbol-name (first x)) "SOA-VECTOR"))))
    (let ((form (cond
                  ((soa-head-p type)
                   (ignore-errors (expand-storage-handle-type-specifier type)))
                  ((and type (symbolp type) (not (keywordp type))
                        (let ((n (symbol-name type)))
                          (and (> (length n) 11) (string-equal (subseq n 0 11) "SOA-VECTOR_"))))
                   (ignore-errors (unmangle-template-struct-name type)))
                  (t nil))))
      (when (soa-head-p form)
        (list (second form) (kw (third form)) (kw (fourth form)))))))

(defun %soa-layout-metadata (struct-name)
  "Endeavour 222: the layout plan of STRUCT-NAME (%soa-layout-plan) for a .metacrisp declared
   entry: one plist per runtime member, (:name \"x\" :type float :size 4 :align 4 :pad-p nil),
   type symbols stripped of their package so the hoisters can read them."
  (mapcar (lambda (p)
            (let ((m (%soa-find-member struct-name (getf p :name))))
              (list :name (string-downcase (symbol-name (getf p :name)))
                    :type (strip-package-qualifiers (second m))
                    :size (getf p :size)
                    :align (getf p :align)
                    :pad-p (and (getf p :pad-p) t))))
          (%soa-layout-plan struct-name)))

;;;; ----------------------------------------------------------------------
;;;; Endeavour 224 -- complex numbers (folded from the overlay, 2026-12-16)
;;;; See tests/spec/224-complex/complex.md.
;;;; ----------------------------------------------------------------------

(defun %224-aos-layout-metadata (struct)
  "Endeavour 224: the element layout of a vector of STRUCT for a .metacrisp declared entry: one
   plist per member, (:name \"real\" :type float :size 4 :align 4 :start 0 :step 8 :pad-p nil) --
   :start its byte offset in the struct, :step the struct's size -- type symbols stripped of their
   package so the runners can read them."
  (multiple-value-bind (rows size) (%224-aos-struct-layout struct)
    (mapcar (lambda (r)
              (destructuring-bind (name type msize off) r
                (list :name (string-downcase (symbol-name name))
                      :type (strip-package-qualifiers type)
                      :size msize
                      :align msize
                      :start off
                      :step size
                      :pad-p nil)))
            rows)))
